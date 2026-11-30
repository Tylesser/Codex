local addonName, ns = ...
local L = ns.L

-- Track the quests of your zone (the user's request, 2026-11-30: "can we automatically track the quest in current
-- zone?"): when you enter a zone, its quests in your log go on the game's watch list (so the game's tracker and
-- Codex's own show them); when you leave, the ones Codex put there come off again (`autoTrackUntrack`). Quests you
-- tracked yourself are never taken off; one you untrack by hand stays off until you change zone.
--
-- "Your zone" is QuestOrder's: the quest log header that is the zone's name (QO.ZoneNames), or the quest is on the
-- map you're on (`isOnMap`, trusted only while the quest system's map is yours). C_QuestLog.AddQuestWatch /
-- RemoveQuestWatch take a quest ID and are not protected (forever QuestLogDocumentation); the watch list holds at
-- most Constants.QuestWatchConsts.MAX_QUEST_WATCHES (25). Never in a fight (queued until it ends); 0.5 s after a
-- zone change or a new quest; its own watch changes are not taken for the player's.
--
-- Kept per character: CodexCharDB.autoTrack = { added = { [questID] = true } (the ones Codex put on the list),
-- skipped = { [questID] = zone } (untracked by hand in that zone) }.

local Q = ns.qol
local QO = ns.QuestOrder
local AT = {}
Q.autoTrack = AT

local KEY = "autoTrack"
local UNTRACK_KEY = "autoTrackUntrack"
local DELAY = 0.5

local frame
local pending, afterCombat = false, false

function AT.State()
  local char = ns.char or CodexCharDB
  if type(char) ~= "table" then
    return { added = {}, skipped = {} }
  end
  char.autoTrack = char.autoTrack or {}
  char.autoTrack.added = char.autoTrack.added or {}
  char.autoTrack.skipped = char.autoTrack.skipped or {}
  return char.autoTrack
end

-- The zone you're in, as one key (lower case), for remembering hand-untracked quests.
function AT.ZoneKey()
  local name = QO.Str(QO.Ask(GetRealZoneText)) or QO.Str(QO.Ask(GetZoneText)) or ""
  return name:lower()
end

function AT.Max()
  local consts = Constants and Constants.QuestWatchConsts
  return consts and QO.Num(consts.MAX_QUEST_WATCHES) or 25
end

-- The quests of the log that belong to your zone, in log order: { questID }.
function AT.ZoneQuests()
  local here = QO.ZoneNames()
  local poiMap = QO.Num(QO.Ask(QO.API("GetMapForQuestPOIs")))
  local myMap = C_Map and QO.Num(QO.Ask(C_Map.GetBestMapForUnit, "player"))
  local trustMap = poiMap ~= nil and myMap ~= nil and poiMap == myMap
  local list = {}
  local log = QO.LogInfo()
  local ordered = {}
  for id, info in pairs(log) do
    ordered[#ordered + 1] = { id = id, info = info }
  end
  table.sort(ordered, function(a, b) return a.info.order < b.info.order end)
  for _, entry in ipairs(ordered) do
    local zone = entry.info.header and entry.info.header:lower()
    if (zone and here[zone]) or (trustMap and entry.info.onMap) then
      list[#list + 1] = entry.id
    end
  end
  return list
end

-- Puts your zone's quests on the watch list and takes Codex's own ones of other zones off. Returns added, removed.
function AT.Apply()
  if not Q.On(KEY) then
    return 0, 0
  end
  if InCombatLockdown and InCombatLockdown() then
    afterCombat = true
    return 0, 0
  end
  local state = AT.State()
  local zoneKey = AT.ZoneKey()
  local watchedList = QO.Watched()
  local watched = {}
  for _, id in ipairs(watchedList) do
    watched[id] = true
  end
  local wanted = {}
  for _, id in ipairs(AT.ZoneQuests()) do
    wanted[id] = true
  end
  -- a hand-untracked quest is skipped only in the zone it was untracked in
  for id, zone in pairs(state.skipped) do
    if zone ~= zoneKey then
      state.skipped[id] = nil
    end
  end
  local log = QO.LogInfo()
  local added, removed = 0, 0
  local count = #watchedList
  AT.busy = true
  -- off first, so the room goes to this zone's quests
  if Q.DB()[UNTRACK_KEY] ~= false then
    for id in pairs(state.added) do
      if not log[id] then
        state.added[id] = nil -- (handed in or abandoned)
      elseif not wanted[id] and watched[id] then
        QO.Ask(QO.API("RemoveQuestWatch"), id)
        state.added[id] = nil
        watched[id] = nil
        count = count - 1
        removed = removed + 1
      end
    end
  end
  for _, id in ipairs(AT.ZoneQuests()) do
    if count >= AT.Max() then
      break
    end
    if not watched[id] and not state.skipped[id] then
      QO.Ask(QO.API("AddQuestWatch"), id)
      state.added[id] = true
      watched[id] = true
      count = count + 1
      added = added + 1
    end
  end
  AT.busy = false
  AT.lastAdded, AT.lastRemoved = added, removed
  return added, removed
end

function AT.Soon()
  if pending or not Q.On(KEY) then
    return
  end
  pending = true
  C_Timer.After(DELAY, function()
    pending = false
    AT.Apply()
  end)
end

-- A watch change that wasn't ours: a quest of Codex's untracked by hand stays off in this zone; one tracked by
-- hand is the player's from now on (never taken off).
function AT.Noted(questID, isAdded)
  local id = QO.Num(questID)
  if not id then
    return
  end
  local state = AT.State()
  if isAdded == false and state.added[id] then
    state.added[id] = nil
    state.skipped[id] = AT.ZoneKey()
  elseif isAdded == true then
    state.added[id] = nil
    state.skipped[id] = nil
  end
end

local EVENTS = { "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "ZONE_CHANGED", "ZONE_CHANGED_INDOORS",
  "QUEST_ACCEPTED", "QUEST_WATCH_LIST_CHANGED", "PLAYER_REGEN_ENABLED" }

local function OnEvent(_, event, ...)
  if event == "PLAYER_REGEN_ENABLED" then
    if afterCombat then
      afterCombat = false
      AT.Soon()
    end
    return
  end
  if event == "QUEST_WATCH_LIST_CHANGED" then
    -- ours, or Quest tracker order moving watches (it removes and adds them again in one go)
    -- (the event comes at once, inside the call: SynchronousEvent in the forever docs)
    if AT.busy or (Q.trackerSort and Q.trackerSort.busy) then
      return
    end
    AT.Noted(...)
    return
  end
  AT.Soon()
end

function AT.Start()
  if not frame then
    frame = CreateFrame("Frame")
    frame:SetScript("OnEvent", OnEvent)
  end
  for _, event in ipairs(EVENTS) do
    pcall(frame.RegisterEvent, frame, event)
  end
  AT.Soon()
end

-- Off: the quests Codex put on the list stay (they're on the list now); it only stops adding.
function AT.Stop()
  if frame then
    frame:UnregisterAllEvents()
  end
  afterCombat = false
end

Q.AddToggle({
  key = KEY,
  name = L["Track the quests of your zone"],
  desc = L["When you enter a zone, its quests in your log are tracked; when you leave, the ones Codex tracked are untracked again. Quests you track yourself stay; one you untrack stays off until you change zone. Never in a fight."],
  default = false,
  order = 34,
  Enable = function()
    if Q.On(KEY) then
      AT.Start()
    end
  end,
  Changed = function(on)
    if on then
      AT.Start()
    else
      AT.Stop()
    end
  end,
  options = {
    { key = UNTRACK_KEY, name = L["Untrack them when you leave the zone"], default = true },
  },
})
