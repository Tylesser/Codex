local addonName, ns = ...

-- Commerce module, part 5: writ quests, who takes each writ, the writs you hold, waypoints.
-- Ported from Tylesser - Commerce Authority (same author, MIT); see Modules/Commerce/Settings.lua.

local C = ns.commerce
local L = ns.L

-- Writ quests in your quest log, who takes each writ (its "customer", an NPC somewhere in the world), the
-- writs you hold grouped by customer so one trip delivers them all, and waypoints (TomTom when installed,
-- else the game's own map pin).


local function IsComplete(questID, fallback)
  if C_QuestLog and C_QuestLog.IsComplete then
    local ok, complete = pcall(C_QuestLog.IsComplete, questID)
    if ok then
      return complete and true or false
    end
  end
  return fallback and true or false
end

-- { { questID, writID, title, complete }, ... } for the WoW Forever writ quests you have.
function C.ActiveWrits()
  local list = {}
  local function Add(questID, title, complete)
    local writID = C.WritForQuest(questID)
    if writID and C.WritTier(writID) then
      list[#list + 1] = { questID = questID, writID = writID, title = title, complete = IsComplete(questID, complete) }
    end
  end
  if C_QuestLog and C_QuestLog.GetNumQuestLogEntries and C_QuestLog.GetInfo then
    for index = 1, C_QuestLog.GetNumQuestLogEntries() or 0 do
      local info = C_QuestLog.GetInfo(index)
      if info and not info.isHeader and info.questID then
        Add(info.questID, info.title)
      end
    end
  elseif GetNumQuestLogEntries and GetQuestLogTitle then
    for index = 1, GetNumQuestLogEntries() or 0 do
      local title, _, _, isHeader, _, isComplete, _, questID = GetQuestLogTitle(index)
      if not isHeader and questID then
        Add(questID, title, isComplete == 1 or isComplete == true)
      end
    end
  end
  return list
end

-- Where a quest's delivery spot is: mapID, x, y (0-1), or nil.
function C.QuestLocation(questID)
  if C_QuestLog and C_QuestLog.GetNextWaypoint then
    local ok, mapID, x, y = pcall(C_QuestLog.GetNextWaypoint, questID)
    if ok and mapID and x and y then
      return mapID, x, y
    end
  end
  -- The quest's pin on your map, or on the maps above it (zone, continent).
  if C_Map and C_Map.GetBestMapForUnit and C_QuestLog and C_QuestLog.GetQuestsOnMap then
    local mapID = C_Map.GetBestMapForUnit("player")
    local guard = 0
    while mapID and mapID > 0 and guard < 6 do
      guard = guard + 1
      local ok, quests = pcall(C_QuestLog.GetQuestsOnMap, mapID)
      for _, quest in ipairs(ok and quests or {}) do
        if quest.questID == questID and quest.x and quest.y then
          return mapID, quest.x, quest.y
        end
      end
      local info = C_Map.GetMapInfo and C_Map.GetMapInfo(mapID)
      mapID = info and info.parentMapID
    end
  end
end

function C.MapName(mapID)
  local info = mapID and C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(mapID)
  return info and info.name or "?"
end

-- Puts a waypoint on mapID at x, y (0-1). Returns true when one was set. `quiet`: no chat line (the delivery
-- route says one line for all its stops).
local function Waypoint(mapID, x, y, title, quiet)
  local where = ("%s %.1f, %.1f"):format(C.MapName(mapID), x * 100, y * 100)
  if TomTom and TomTom.AddWaypoint then
    TomTom:AddWaypoint(mapID, x, y, { title = title, from = "Commerce Authority" })
  elseif C_Map and C_Map.SetUserWaypoint and UiMapPoint and UiMapPoint.CreateFromCoordinates then
    C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(mapID, x, y))
    if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then
      C_SuperTrack.SetSuperTrackedUserWaypoint(true)
    end
  else
    if not quiet then
      ns.Say(("%s: %s"):format(title or L["the writ"], where))
    end
    return false
  end
  if not quiet then
    ns.Say(L["waypoint for %s: %s"]:format(title or L["the writ"], where))
  end
  return true
end
C.SetWaypoint = Waypoint

-- Puts a waypoint on a writ's delivery spot. Without a known spot, focuses the quest (the map shows it). Never
-- opens the world map itself (2026-11-28): Blizzard's quest pins made while addon code drove the map stay
-- tainted, and the game blocks them each time the map opens in combat.
function C.SetWritWaypoint(questID, title)
  local mapID, x, y = C.QuestLocation(questID)
  if mapID then
    Waypoint(mapID, x, y, title)
    return true
  end
  if C_SuperTrack and C_SuperTrack.SetSuperTrackedQuestID then
    pcall(C_SuperTrack.SetSuperTrackedQuestID, questID)
  end
  ns.Say(L["the delivery spot for %s is marked on your world map."]:format(title or L["this writ"]))
  return false
end

-- Customers -----------------------------------------------------------------------------------------

local function LearnedCustomers()
  local db = C.db
  return db and db.learned and db.learned.customers or {}
end

-- Who takes a writ from players' recorded turn-ins (Tylesser - Data, when installed): the NPC that ends the writ's
-- quest and its most seen spot. Asked once per writ.
local collectedCustomers = {}
local function CollectedCustomer(writID)
  if collectedCustomers[writID] ~= nil then
    return collectedCustomers[writID] or nil
  end
  local data = C.Collected()
  if not data then
    return nil -- not installed, or in a fight: asked again later
  end
  local found = false
  local ok, quest = pcall(data.Quest, C.WritQuestID(writID))
  local ids = ok and type(quest) == "table" and type(quest.ends) == "table" and quest.ends.npc
  local npcID = type(ids) == "table" and ids[1]
  local okNPC, npc = false, nil
  if npcID and type(data.NPC) == "function" then
    okNPC, npc = pcall(data.NPC, npcID)
  end
  local spot = okNPC and type(npc) == "table" and type(npc.spots) == "table" and npc.spots[1]
  if spot and type(npc.name) == "string" and spot.map and spot.x and spot.y then
    found = { name = npc.name, mapID = spot.map, x = spot.x, y = spot.y, collected = true }
  end
  collectedCustomers[writID] = found
  return found or nil
end

-- Who takes a writ: { name, mapID, x, y (0-100), learned or collected }, or nil while not known. What you saw at a
-- turn-in wins over the built-in list, and that over players' recorded turn-ins.
function C.WritCustomer(writID)
  local seen = writID and LearnedCustomers()[writID]
  local known = writID and C.WRIT_CUSTOMERS[writID]
  if type(seen) == "table" and seen[1] and seen[2] then
    -- grouped under the built-in (English) name when the list has one: a turn-in on another client saw the NPC's
    -- name in that language, and the same NPC showed as two (2026-11-27 audit)
    return { name = seen[1], mapID = seen[2], x = seen[3] or 0, y = seen[4] or 0, learned = true,
      key = known and known[2] == seen[2] and known[1] or nil }
  end
  if known then
    return { name = known[1], mapID = known[2], x = known[3], y = known[4] }
  end
  return writID and CollectedCustomer(writID) or nil
end

-- The same NPC on the same map is one customer, whichever writ it was found through.
function C.CustomerKey(customer)
  return (customer.key or customer.name) .. "@" .. tostring(customer.mapID)
end

-- "Kzixx, Duskwood (81.8, 19.8)"
function C.CustomerText(customer)
  return ("%s, %s (%.1f, %.1f)"):format(customer.name, C.MapName(customer.mapID), customer.x, customer.y)
end

-- Every writ a customer takes, Journeyman first.
function C.CustomerWrits(customer)
  local key = C.CustomerKey(customer)
  local list = {}
  for writID = C.FOREVER_WRIT_FIRST, C.FOREVER_WRIT_LAST do
    local other = C.WritCustomer(writID)
    if other and C.CustomerKey(other) == key then
      list[#list + 1] = writID
    end
  end
  return list
end

function C.SetCustomerWaypoint(customer, quiet)
  return Waypoint(customer.mapID, customer.x / 100, customer.y / 100, customer.name, quiet)
end

-- The NPC whose quest dialog is open and where you stand: { name, mapID, x, y (0-100) }, or nil (no NPC, or
-- no map position, as in instances).
local function Secret(value)
  return value ~= nil and issecretvalue ~= nil and issecretvalue(value) == true
end

function C.CurrentCustomer()
  local name = UnitName and UnitName("npc")
  -- the NPC's name can be secret (the user's error at a writ hand-in, 2026-11-21): test before any comparison
  if name == nil or Secret(name) or name == "" then
    return nil
  end
  local mapID = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
  local position = mapID and C_Map.GetPlayerMapPosition and C_Map.GetPlayerMapPosition(mapID, "player")
  local x, y
  if position then
    if position.GetXY then
      x, y = position:GetXY()
    else
      x, y = position.x, position.y
    end
  end
  if not (x and y) or Secret(x) or Secret(y) or (x == 0 and y == 0) then
    return nil
  end
  return { name, mapID, math.floor(x * 1000 + 0.5) / 10, math.floor(y * 1000 + 0.5) / 10 }
end

-- Remembers who took a writ (called at its turn-in).
function C.LearnCustomer(writID, seen)
  local db = C.db
  if writID and seen and db and db.learned then
    db.learned.customers = db.learned.customers or {}
    db.learned.customers[writID] = seen
  end
end

-- The writs you hold, in your bags or as quests, grouped by who takes them:
-- { { customer (nil while not known), ready = n, writs = { { writID, questID, ready }, ... } }, ... }.
-- A writ is ready when its quest is complete or, not opened yet, your bags hold what it asks for. Writs with
-- an unknown customer each get their own group. Customers with the most writs come first.
-- The Forever writs you hold: [writID] = { writID, questID (when started), title, ready }. Ready = its quest
-- is complete or, not opened yet, your bags hold what it asks for.
function C.HeldWrits(counts)
  counts = counts or C.BagCounts()
  local held = {}
  for _, quest in ipairs(C.ActiveWrits()) do
    held[quest.writID] = { writID = quest.writID, questID = quest.questID, title = quest.title,
      ready = quest.complete }
  end
  for itemID in pairs(counts) do
    if not held[itemID] and C.WritTier(itemID) then
      local writ = C.Writ(itemID)
      local wanted = writ and C.WantedItem(writ)
      local need = writ and C.WritCount(itemID, writ) or 1
      held[itemID] = { writID = itemID, ready = wanted and (counts[wanted] or 0) >= need or false }
    end
  end
  return held
end

function C.Deliveries(counts)
  local held = C.HeldWrits(counts)
  local groups, byKey = {}, {}
  for writID, entry in pairs(held) do
    local customer = C.WritCustomer(writID)
    local group = customer and byKey[C.CustomerKey(customer)]
    if not group then
      group = { customer = customer, writs = {}, ready = 0 }
      groups[#groups + 1] = group
      if customer then
        byKey[C.CustomerKey(customer)] = group
      end
    end
    group.writs[#group.writs + 1] = entry
    if entry.ready then
      group.ready = group.ready + 1
    end
  end
  for _, group in ipairs(groups) do
    table.sort(group.writs, function(a, b)
      return a.writID < b.writID
    end)
  end
  table.sort(groups, function(a, b)
    if (a.customer ~= nil) ~= (b.customer ~= nil) then
      return a.customer ~= nil
    end
    if #a.writs ~= #b.writs then
      return #a.writs > #b.writs
    end
    if a.ready ~= b.ready then
      return a.ready > b.ready
    end
    return a.writs[1].writID < b.writs[1].writID
  end)
  return groups
end

-- Every NPC who takes writs, with all its writs, grouped by zone, and the writs whose NPC isn't known yet:
-- { zones = { { mapID, name, npcs = { NPC groups }, held, writs, cost, unpriced }, ... }, npcs = { { customer,
-- writs = { writID, ... }, held = n, zone, cost, unpriced }, ... }, unknown = { writID, ... }, held }. cost =
-- what buying the writs you don't hold costs on the auction house (writ + item; `unpriced` have no price yet). Zones (and NPCs in them) where you hold
-- writs come first, then by name.
-- `search` (lower case) keeps NPCs whose name or zone matches, or their matching writs. NPCs you hold writs
-- for come first (most first), then by zone and name.
-- Whether you turned the writ in: every writ is a one-time quest since Blizzard's hotfix of 2026-12-08 (they were
-- daily), flagged completed for good once turned in.
function C.WritDone(writID)
  local questID = C.WritQuestID(writID)
  local flagged = C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted
  if not (questID and flagged) then
    return false
  end
  local ok, done = pcall(flagged, questID)
  return ok and done == true
end

C.WritDoneToday = C.WritDone -- (the old name)

-- How many writs you have turned in: one-time quests since the hotfix of 2026-12-08, so every flagged one counts
-- (Special Deliveries counts writs fulfilled since the hotfix).
function C.WritsTurnedIn()
  local count = 0
  for writID = C.FOREVER_WRIT_FIRST, C.FOREVER_WRIT_LAST do
    if C.WRITS[writID] and C.WritDone(writID) then
      count = count + 1
    end
  end
  return count
end

local function Flagged(questID)
  local flagged = C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted
  if not (questID and flagged) then
    return false
  end
  local ok, done = pcall(flagged, questID)
  return ok and done == true
end

local function InLog(questID)
  local index = questID and C_QuestLog and C_QuestLog.GetLogIndexForQuestID
  if not index then
    return false
  end
  local ok, logIndex = pcall(index, questID)
  return ok and type(logIndex) == "number" and logIndex > 0
end

-- The NPC ID of a unit, or nil (its GUID can be secret).
local function NpcID(unit)
  local guid = UnitGUID and UnitGUID(unit)
  if guid == nil or Secret(guid) then
    return nil
  end
  local kind, _, _, _, _, id = strsplit("-", guid)
  if kind ~= "Creature" then
    return nil
  end
  return tonumber(id)
end

-- learned.hubQuests[Alliance/Horde] = { hired = questID, deliveries = questID }
local function HubStore()
  local db = C.db
  if not (db and db.learned) then
    return nil
  end
  db.learned.hubQuests = db.learned.hubQuests or {}
  local faction = UnitFactionGroup and UnitFactionGroup("player")
  if type(faction) ~= "string" or Secret(faction) or faction == "" then
    faction = "any"
  end
  local store = db.learned.hubQuests[faction] or {}
  db.learned.hubQuests[faction] = store
  for key, questID in pairs(C.HUB_QUEST_IDS[faction] or {}) do
    store[key] = store[key] or questID
  end
  return store
end

-- How much of a quest's first objective is done while it is in your log ("1/3 Waylaid Crates delivered"), or nil.
local function Fulfilled(questID)
  local objectives = questID and C_QuestLog and C_QuestLog.GetQuestObjectives
  if not objectives then
    return nil
  end
  local ok, list = pcall(objectives, questID)
  local first = ok and type(list) == "table" and list[1]
  local done = first and first.numFulfilled
  if type(done) ~= "number" or Secret(done) then
    return nil
  end
  return done
end
C.HubStore = HubStore

-- QUEST_DETAIL / QUEST_COMPLETE: a quest the trade hub's quest givers show that isn't Shipping Label or a writ is one
-- of the two new ones; the one offering a choice of rewards (three Sealed Writs) is Special Deliveries.
function C.NoteHubQuest()
  if not C.HUB_QUEST_GIVERS[NpcID("npc") or 0] then
    return
  end
  local questID = GetQuestID and GetQuestID()
  if type(questID) ~= "number" or Secret(questID) or questID <= 0 then
    return
  end
  for _, label in ipairs(C.SHIPPING_LABEL_QUESTS) do
    if label == questID then
      return
    end
  end
  if C.WRITS[C.WritForQuest(questID) or 0] then
    return
  end
  local store = HubStore()
  if not store or store.hired == questID or store.deliveries == questID then
    return
  end
  local choices = GetNumQuestChoices and GetNumQuestChoices() or 0
  if type(choices) == "number" and not Secret(choices) and choices > 1 then
    store.deliveries = store.deliveries or questID
  else
    store.hired = store.hired or questID
  end
end

-- The trade hub quest to tell you about next: nil (Shipping Label not done, or both done), else { key, info, questID,
-- active (in your quest log), known (its quest ID learned), have (Special Deliveries: writs counted so far) }.
function C.NextHubQuest()
  local labelDone = false
  for _, label in ipairs(C.SHIPPING_LABEL_QUESTS) do
    labelDone = labelDone or Flagged(label)
  end
  if not labelDone then
    return nil
  end
  local store = HubStore() or {}
  if store.deliveries and Flagged(store.deliveries) then
    return nil
  end
  -- You're Hired! is done when the game says so; with its ID unknown, Special Deliveries (which needs it) known,
  -- in the log or done counts as done
  local hiredDone = (store.hired and Flagged(store.hired))
    or (store.deliveries and (InLog(store.deliveries) or Flagged(store.deliveries)))
    or (not store.hired and store.deliveries ~= nil)
  if not hiredDone then
    local active = InLog(store.hired)
    return { key = "hired", info = C.HUB_QUESTS.hired, questID = store.hired, active = active,
      known = store.hired ~= nil, have = active and Fulfilled(store.hired) or 0 }
  end
  local info = C.HUB_QUESTS.deliveries
  local active = InLog(store.deliveries)
  local have = active and Fulfilled(store.deliveries) or C.WritsTurnedIn()
  return { key = "deliveries", info = info, questID = store.deliveries, active = active,
    known = store.deliveries ~= nil, have = math.min(have, info.need) }
end

-- One line for the window: "You're Hired!: stock 3 more crates, +3,000 reputation and 25 Favor" (the title from the
-- game once the quest ID is known), nil when there is nothing to tell.
function C.HubQuestText()
  local quest = C.NextHubQuest()
  if not quest then
    return nil
  end
  local title = quest.questID and C_QuestLog and C_QuestLog.GetTitleForQuestID
    and C_QuestLog.GetTitleForQuestID(quest.questID)
  if type(title) ~= "string" or Secret(title) or title == "" then
    title = L["Trade hub quest"]
  end
  local text
  if quest.key == "hired" then
    text = L["%s: stock %d more crates, +%s reputation and %d Favor"]:format(title,
      math.max(quest.info.need - quest.have, 0),
      C.Number(quest.info.rep), quest.info.favor)
  else
    text = L["%s: %d of %d writs, +%s reputation and %d Favor"]:format(title, quest.have, quest.info.need,
      C.Number(quest.info.rep), quest.info.favor)
  end
  if not quest.known then
    text = text .. " " .. L["(if not done yet)"]
  end
  return text
end

-- The level a writ needs to be turned in (its tier's, since the hotfix of 2026-12-08), and whether you have it.
function C.WritLevel(writID)
  local tier = C.WritTier(writID)
  local need = tier and tier.level or 1
  local ok, level = pcall(UnitLevel, "player")
  local have = ok and type(level) == "number" and level or nil
  return need, have == nil or have >= need
end

-- `options` (the Writ NPCs window's filters): { tier = "Journeyman" / "Expert" / "Artisan" (nil: every level),
-- mine = true (only writs your crafting professions make), notDone = true (only writs not turned in yet) }.
-- The continent a zone lies on: its map ID and name (the Writ NPCs window groups its zones under them, the user's
-- request 2026-11-24). Walks C_Map.GetMapInfo's parents up to the continent (Enum.UIMapType.Continent); the
-- classic zones' continents are known too while the map data isn't there.
C.CONTINENTS = { [1414] = "Kalimdor", [1415] = "Eastern Kingdoms" }
C.ZONE_CONTINENT = { [2548] = 1415 } -- Forever's own zones (the game's UiMap table): Riverglades
function C.ContinentOf(mapID)
  local id, steps = mapID, 0
  local continent = Enum and Enum.UIMapType and Enum.UIMapType.Continent or 2
  while id and steps < 8 and C_Map and C_Map.GetMapInfo do
    local ok, info = pcall(C_Map.GetMapInfo, id)
    if not ok or type(info) ~= "table" then
      break
    end
    if info.mapType == continent then
      return id, info.name or C.CONTINENTS[id] or "?"
    end
    id, steps = info.parentMapID, steps + 1
  end
  if C.ZONE_CONTINENT[mapID] then
    local id = C.ZONE_CONTINENT[mapID]
    return id, C.CONTINENTS[id]
  elseif type(mapID) == "number" and mapID >= 1416 and mapID <= 1437 then
    return 1415, C.CONTINENTS[1415]
  elseif type(mapID) == "number" and mapID >= 1438 and mapID <= 1452 then
    return 1414, C.CONTINENTS[1414]
  end
  return 0, L["Other zones"]
end

function C.CustomerDirectory(counts, search, options)
  local held = C.HeldWrits(counts)
  local mine = options and options.mine and C.PlayerProfessions() or nil
  local function Wanted(writID)
    local tier = C.WritTier(writID)
    if options and options.tier and not (tier and tier.name == options.tier) then
      return false
    end
    if options and options.notDone and C.WritDone(writID) then
      return false
    end
    return not mine or mine[C.WritProfession(writID) or ""] ~= nil
  end
  if search == "" then
    search = nil
  end
  local function Matches(text)
    return text and text:lower():find(search, 1, true) ~= nil
  end
  -- a writ matches by the client's item name or the English one
  local function MatchesWrit(writID)
    local writ = C.WRITS[writID]
    return writ and (Matches(C.WritItemName(writID, writ)) or Matches(writ[3])) or false
  end
  local npcs, byKey, unknown = {}, {}, {}
  for writID = C.FOREVER_WRIT_FIRST, C.FOREVER_WRIT_LAST do
    local customer = C.WritCustomer(writID)
    if not Wanted(writID) then
      -- filtered out (level or profession)
    elseif customer then
      local key = C.CustomerKey(customer)
      local group = byKey[key]
      if not group then
        group = { customer = customer, writs = {}, held = 0, zone = C.MapName(customer.mapID),
          matched = not search or Matches(customer.name) or Matches(C.MapName(customer.mapID)) }
        byKey[key] = group
        npcs[#npcs + 1] = group
      end
      group.writs[#group.writs + 1] = writID
      group.writMatched = group.writMatched or (search and MatchesWrit(writID))
      if held[writID] then
        group.held = group.held + 1
      end
    elseif not search or MatchesWrit(writID) then
      unknown[#unknown + 1] = writID
    end
  end
  local result = {}
  -- what buying the listed writs you don't hold costs (cost: the priced ones; unpriced: how many have no price)
  local function Cost(group)
    group.cost, group.unpriced = 0, 0
    for _, writID in ipairs(group.writs) do
      if not held[writID] then
        local total = C.WritCost(writID)
        if total then
          group.cost = group.cost + total
        else
          group.unpriced = group.unpriced + 1
        end
      end
    end
  end
  for _, group in ipairs(npcs) do
    if group.matched then
      result[#result + 1] = group
    elseif group.writMatched then
      local only = {}
      for _, writID in ipairs(group.writs) do
        if MatchesWrit(writID) then
          only[#only + 1] = writID
        end
      end
      group.writs = only
      result[#result + 1] = group
    end
  end
  table.sort(result, function(a, b)
    if a.held ~= b.held then
      return a.held > b.held
    end
    if a.zone ~= b.zone then
      return a.zone < b.zone
    end
    return a.customer.name < b.customer.name
  end)
  local zones, byMap = {}, {}
  for _, group in ipairs(result) do
    Cost(group)
    local mapID = group.customer.mapID
    local zone = byMap[mapID]
    if not zone then
      zone = { mapID = mapID, name = group.zone, npcs = {}, held = 0, writs = 0, cost = 0, unpriced = 0 }
      byMap[mapID] = zone
      zones[#zones + 1] = zone
    end
    zone.npcs[#zone.npcs + 1] = group
    zone.held = zone.held + group.held
    zone.writs = zone.writs + #group.writs
    zone.cost = zone.cost + group.cost
    zone.unpriced = zone.unpriced + group.unpriced
  end
  table.sort(zones, function(a, b)
    if a.held ~= b.held then
      return a.held > b.held
    end
    return a.name < b.name
  end)
  return { zones = zones, npcs = result, unknown = unknown, held = held }
end

-- Waypoints on every NPC of a zone (a zone from C.CheapestZones) with TomTom; the game's own map pin holds only
-- one, so without TomTom the first (cheapest) NPC gets it and the others are listed in chat.
function C.SetZoneWaypoints(zone)
  if not (zone and zone.npcs[1]) then
    return false
  end
  if TomTom and TomTom.AddWaypoint then
    for _, group in ipairs(zone.npcs) do
      C.SetCustomerWaypoint(group.customer)
    end
    return true
  end
  C.SetCustomerWaypoint(zone.npcs[1].customer)
  if #zone.npcs > 1 then
    local others = {}
    for index = 2, #zone.npcs do
      local customer = zone.npcs[index].customer
      others[#others + 1] = ("%s %.1f, %.1f"):format(customer.name, customer.x, customer.y)
    end
    ns.Say(L["also in %s: %s"]:format(zone.name, table.concat(others, "; ")))
  end
  return true
end
