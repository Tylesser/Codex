local addonName, ns = ...
local L = ns.L

-- Dungeon and raid runs (2026-12-20, the user's "do all" of the competitor ideas: Nova Instance Tracker, OneForAll's
-- dungeon tracker; shared byte for byte with Codex's Modules/Raid). Every entry into a dungeon or raid is a run of
-- the character: the instance (name, difficulty and size from GetInstanceInfo, in the client's language), entered /
-- left, your deaths, the XP and money you gained inside, the bosses killed (ENCOUNTER_END success, the event's own
-- names) and your own loot (CHAT_MSG_LOOT lines of your own, read with patterns made from the client's
-- LOOT_ITEM_SELF* strings, as Codex's loot text does). The newest C.RUNS_KEPT runs are kept, account-wide.
--
-- One run per instance copy. GetInstanceInfo has no copy ID (its instanceID is the map ID), so:
-- * another map, or more than C.RUN_GAP since you were last inside, is a new run;
-- * the "%s has been reset." system line (INSTANCE_RESET_SUCCESS, the client's own text, the name the game's) ends
--   that instance's last run: going back in is a new run;
-- * coming back into the same map soon (a corpse run, a hearth back) continues the run, unless the first creature
--   you see belongs to another copy: a creature's GUID holds the copy ("Creature-0-<server>-<map>-<copy>-<npc>-
--   <spawn>"); UnitGUID is SecretWhenUnitIdentityRestricted on Forever, so only a readable GUID of the current map
--   is used, out of combat.
--
-- Instances this hour: Classic games limit how many new instances an account may enter per hour; the game's own
-- text says only "You have entered too many instances recently." (TRANSFER_ABORT_TOO_MANY_INSTANCES, read
-- 2026-12-20 on wago.tools GlobalStrings for wowf), no number. So the count stays neutral: new instances entered in
-- the last hour by this account's characters, and when the oldest leaves the hour. When the game refuses one, the
-- count at that moment is kept and shown.
--
-- Money: what you gain inside, never while a merchant, the mailbox, a trade or the auction house is open (selling and
-- repairs are not the run's). The live panel (C.FRAME .. "Run") shows the run while you are inside.

local C = ns.raid
local Str, Num, Ask, Now = C.Str, C.Num, C.Ask, C.Now

C.RUNS_KEPT = 200
C.RUN_GAP = 3600 -- out for longer than this: a new run
C.HOUR = 3600
C.RUN_MIN = 120 -- shorter runs (in and out again) stay out of best and average times
C.LOOT_KEPT = 30 -- notable items kept per run
C.RUN_KINDS = { party = true, raid = true }

-- Data ---------------------------------------------------------------------------------------------------------------

-- data.runs = { list = { run, ... } (newest first), hour = { { at, char, map, name } }, refused = { at, count } }
-- run = { id, char, class, map, name, kind, diff, diffName, size, start, stop (nil while inside), last, deaths, xp,
--   money, bosses = { { id, name, at } }, loot = { { link, count } }, items, zone, reset }
function C.Runs()
  local data = C.Data()
  local runs = type(data.runs) == "table" and data.runs or {}
  data.runs = runs
  runs.list = type(runs.list) == "table" and runs.list or {}
  runs.hour = type(runs.hour) == "table" and runs.hour or {}
  return runs
end

local state = { money = nil, xp = nil, windows = {} }
C.runState = state

-- The open run of this character (you are inside it), or nil.
function C.CurrentRun()
  local me = C.CharKey()
  for index = 1, math.min(#C.Runs().list, 10) do
    local run = C.Runs().list[index]
    if type(run) == "table" and run.char == me and not run.stop then
      return run
    end
  end
end

local function Touch(run)
  if run then
    run.last = Now()
  end
end

local function ReadMoney()
  return Num(Ask(GetMoney))
end

local function ReadXP()
  local xp, max, level = Num(Ask(UnitXP, "player")), Num(Ask(UnitXPMax, "player")), Num(Ask(UnitLevel, "player"))
  if xp and max and level then
    return { xp = xp, max = max, level = level }
  end
end

-- Where you are: { map, name, kind, diff, diffName, size } inside a dungeon or raid, else nil.
function C.InstanceNow()
  local name, kind, diff, diffName, size, _, _, mapID = Ask(GetInstanceInfo)
  kind, mapID = Str(kind), Num(mapID)
  if not (kind and C.RUN_KINDS[kind] and mapID) then
    return nil
  end
  return { map = mapID, name = Str(name), kind = kind, diff = Num(diff), diffName = Str(diffName), size = Num(size) }
end

-- The instances entered in the last hour: the list (oldest first), how many, seconds until the oldest leaves.
function C.HourEntries()
  local runs, now = C.Runs(), Now()
  local kept = {}
  for _, entry in ipairs(runs.hour) do
    if type(entry) == "table" and type(entry.at) == "number" and now - entry.at < C.HOUR then
      kept[#kept + 1] = entry
    end
  end
  table.sort(kept, function(a, b)
    return a.at < b.at
  end)
  runs.hour = kept
  local oldest = kept[1]
  state.hourCache = { count = #kept, expires = oldest and (oldest.at + C.HOUR) or nil }
  return kept, #kept, oldest and (oldest.at + C.HOUR - now) or nil
end

-- The count alone, kept until a new run or until the oldest entry leaves the hour (the live panel asks twice a
-- second).
function C.HourCount()
  local cache = state.hourCache
  if not cache or (cache.expires and Now() >= cache.expires) then
    local _, count = C.HourEntries()
    return count
  end
  return cache.count
end

function C.HourText()
  local _, count, left = C.HourEntries()
  if count == 0 then
    return L["No new instances in the last hour."]
  end
  return L["Instances in the last hour: %d (the oldest leaves the count in %s)."]:format(count, C.Clock(left))
end

local function CloseRun(run, at)
  if run and not run.stop then
    run.stop = math.max(run.start or 0, at or run.last or Now())
  end
end

local function Trim(list)
  for index = #list, C.RUNS_KEPT + 1, -1 do
    table.remove(list, index)
  end
end

-- A new run from `at` (now). `quiet`: switched on inside, so maybe not a new instance: kept out of the hour count.
function C.NewRun(info, at, quiet)
  at = at or Now()
  local runs = C.Runs()
  local me = C.Me()
  local run = { id = ("%d-%d"):format(at, math.random(1000, 9999)), char = C.CharKey(), class = me.class,
    map = info.map, name = info.name, kind = info.kind, diff = info.diff, diffName = info.diffName, size = info.size,
    start = at, last = Now(), deaths = 0, xp = 0, money = 0, bosses = {}, loot = {}, items = 0 }
  table.insert(runs.list, 1, run)
  Trim(runs.list)
  if not quiet then
    runs.hour[#runs.hour + 1] = { at = at, char = run.char, map = run.map, name = run.name }
    state.hourCache = nil
  end
  state.money, state.xp = ReadMoney(), ReadXP()
  state.checkZone = true -- the run's copy: the first readable creature GUID
  if C.Settings().hourLine and not quiet then
    C.Say(C.HourText())
  end
  return run
end

-- PLAYER_ENTERING_WORLD / ZONE_CHANGED_NEW_AREA (and the start): opens, continues or closes runs. `switched`: the
-- options' switch, not an entry (a run it opens inside isn't counted as a new instance).
function C.CheckRun(switched)
  local runs, now, me = C.Runs(), Now(), C.CharKey()
  if not C.Settings().runs then
    -- switched off: an open run of yours ends now, nothing more is counted
    for index = 1, math.min(#runs.list, 10) do
      local run = runs.list[index]
      if type(run) == "table" and not run.stop and run.char == me then
        CloseRun(run, now)
      end
    end
    state.checkZone = nil
    C.UpdateRunPanel()
    return nil
  end
  local here = C.InstanceNow()
  local current
  for index = 1, math.min(#runs.list, 10) do
    local run = runs.list[index]
    if type(run) == "table" and not run.stop then
      local fresh = now - (run.last or run.start or 0) <= C.RUN_GAP
      if here and run.char == me and run.map == here.map and fresh and not current then
        current = run -- a /reload or a login inside
      elseif run.char == me or not fresh then
        CloseRun(run, fresh and now or run.last) -- you just left it; a stale one ended when you were last seen
      end
    end
  end
  if not here then
    state.checkZone = nil -- (no creature GUID read inside: nothing to look for out here)
    C.UpdateRunPanel()
    return nil
  end
  if not current then
    -- back into the instance you left a moment ago (no reset since): the same run
    for index = 1, math.min(#runs.list, 10) do
      local run = runs.list[index]
      if type(run) == "table" and run.char == me then
        if run.map == here.map and run.stop and not run.reset and now - run.stop <= C.RUN_GAP then
          current = run
          run.leftAt, run.stop, run.entryAt = run.stop, nil, now
          state.checkZone = true
        end
        break
      end
    end
  end
  if current then
    state.money, state.xp = ReadMoney(), ReadXP() -- what changed outside isn't the run's
    if not current.zone then
      state.checkZone = true -- (a /reload before the copy was seen)
    end
    Touch(current)
  else
    current = C.NewRun(here, now, switched)
  end
  C.UpdateRunPanel()
  return current
end

-- A creature's GUID: its copy ("zone UID") and map, when it can be read.
function C.ZoneOf(guid)
  guid = Str(guid)
  if not guid then
    return nil
  end
  local kind, map, zone = guid:match("^(%a+)%-%d+%-%d+%-(%d+)%-(%d+)%-%d+%-")
  if kind ~= "Creature" and kind ~= "Vehicle" then
    return nil
  end
  return tonumber(zone), tonumber(map)
end

-- A unit you see inside: the first one says which copy you are in.
function C.SeeUnit(unit)
  local run = C.CurrentRun()
  if not (run and state.checkZone) or C.InCombat() then
    return nil
  end
  local zone, map = C.ZoneOf(Ask(UnitGUID, unit))
  if not zone or map ~= run.map then
    return nil
  end
  state.checkZone = nil
  if not run.zone then
    run.zone = zone
    return "set"
  elseif run.zone == zone then
    return "same"
  end
  -- another copy of the same instance: the old run ended when you left it, a new one began when you came in
  local entered = run.entryAt or Now()
  run.stop = run.leftAt or run.last or entered
  run.entryAt, run.leftAt = nil, nil
  local here = C.InstanceNow() or run
  local new = C.NewRun({ map = run.map, name = here.name or run.name, kind = here.kind or run.kind,
    diff = here.diff or run.diff, diffName = here.diffName or run.diffName, size = here.size or run.size }, entered)
  new.zone = zone
  state.checkZone = nil
  C.UpdateRunPanel()
  return "new"
end

-- Patterns from the client's own strings: "You receive loot: %sx%d." -> "^You receive loot: (.-)x(%-?%d+)%.$"
function C.Pattern(format)
  if type(format) ~= "string" or format == "" then
    return nil
  end
  local out, index = { "^" }, 1
  while index <= #format do
    local spec = format:match("^%%%d*%$?[%-%d%.]*[sdfi%%]", index)
    if spec then
      local kind = spec:sub(-1)
      if kind == "s" then
        out[#out + 1] = "(.-)"
      elseif kind == "d" or kind == "i" then
        out[#out + 1] = "(%-?%d+)"
      elseif kind == "f" then
        out[#out + 1] = "(%-?[%d%.]+)"
      else
        out[#out + 1] = "%%"
      end
      index = index + #spec
    else
      local char = format:sub(index, index)
      if char:find("[%^%$%(%)%%%.%[%]%*%+%-%?]") then
        char = "%" .. char
      end
      out[#out + 1] = char
      index = index + 1
    end
  end
  out[#out + 1] = "$"
  return table.concat(out)
end

-- English fallbacks only when the client lacks a string.
local LOOT_STRINGS = {
  { "LOOT_ITEM_SELF_MULTIPLE", "You receive loot: %sx%d.", true },
  { "LOOT_ITEM_SELF", "You receive loot: %s." },
  { "LOOT_ITEM_PUSHED_SELF_MULTIPLE", "You receive item: %sx%d.", true },
  { "LOOT_ITEM_PUSHED_SELF", "You receive item: %s." },
}
local lootPatterns
-- Your own loot line -> item link, count; anyone else's -> nil.
function C.ParseSelfLoot(text)
  text = Str(text)
  if not text then
    return nil
  end
  if not lootPatterns then
    lootPatterns = {}
    for _, spec in ipairs(LOOT_STRINGS) do
      local pattern = C.Pattern(Str(_G[spec[1]]) or spec[2])
      if pattern then
        lootPatterns[#lootPatterns + 1] = { pattern = pattern, multiple = spec[3] }
      end
    end
  end
  for _, spec in ipairs(lootPatterns) do
    local link, count = text:match(spec.pattern)
    if link and link:find("|H", 1, true) then
      return link, spec.multiple and tonumber(count) or 1
    end
  end
end

local function Quality(link)
  local item = C_Item
  local quality = item and item.GetItemQualityByID and Num(Ask(item.GetItemQualityByID, link))
  if not quality and type(GetItemInfo) == "function" then
    local _, _, q = Ask(GetItemInfo, link)
    quality = Num(q)
  end
  return quality
end

local function OnLoot(run, text)
  local link, count = C.ParseSelfLoot(text)
  if not link then
    return nil
  end
  run.items = (run.items or 0) + (count or 1)
  local quality = Quality(link)
  if quality == nil or quality >= 2 then -- grey and white items are counted, not listed
    run.loot = type(run.loot) == "table" and run.loot or {}
    if #run.loot < C.LOOT_KEPT then
      run.loot[#run.loot + 1] = { link = link, count = count or 1 }
    end
  end
  return link
end

local function MoneyWindowOpen()
  for _, open in pairs(state.windows) do
    if open then
      return true
    end
  end
  for _, name in ipairs({ "MerchantFrame", "MailFrame", "TradeFrame", "AuctionHouseFrame" }) do
    local frame = _G[name]
    if type(frame) == "table" and frame.IsShown and frame:IsShown() then
      return true
    end
  end
  return false
end

local function OnMoney(run)
  local money = ReadMoney()
  if not money then
    return
  end
  local last = state.money
  state.money = money
  if last and money > last and not MoneyWindowOpen() then
    run.money = (run.money or 0) + (money - last)
  end
end

local function OnXP(run)
  local now = ReadXP()
  if not now then
    return
  end
  local last = state.xp
  state.xp = now
  if not last then
    return
  end
  local gain
  if now.level == last.level then
    gain = now.xp - last.xp
  elseif now.level > last.level then
    gain = (last.max - last.xp) + now.xp
  end
  if gain and gain > 0 then
    run.xp = (run.xp or 0) + gain
  end
end

-- The "%s has been reset." line: that instance's last run of this character is over.
local resetPattern
function C.OnResetText(text)
  text = Str(text)
  if not text then
    return nil
  end
  resetPattern = resetPattern or C.Pattern(Str(_G.INSTANCE_RESET_SUCCESS) or "%s has been reset.")
  local name = resetPattern and text:match(resetPattern)
  if not name then
    return nil
  end
  local me = C.CharKey()
  for _, run in ipairs(C.Runs().list) do
    if type(run) == "table" and run.char == me and run.name == name then
      run.reset = true
      return run
    end
  end
  return true
end

-- The game refused a new instance ("You have entered too many instances recently."): keep the count of that moment.
function C.OnRefusedText(text)
  text = Str(text)
  local refused = Str(_G.TRANSFER_ABORT_TOO_MANY_INSTANCES)
  if not (text and refused and text == refused) then
    return nil
  end
  local _, count = C.HourEntries()
  C.Runs().refused = { at = Now(), count = count }
  if C.Settings().hourLine then
    C.Say(C.HourText())
  end
  return count
end

local MONEY_WINDOWS = { MERCHANT_SHOW = "merchant", MERCHANT_CLOSED = "merchant", MAIL_SHOW = "mail",
  MAIL_CLOSED = "mail", TRADE_SHOW = "trade", TRADE_CLOSED = "trade", AUCTION_HOUSE_SHOW = "auction",
  AUCTION_HOUSE_CLOSED = "auction" }

C.RUN_EVENTS = { "PLAYER_DEAD", "PLAYER_MONEY", "PLAYER_XP_UPDATE", "CHAT_MSG_LOOT", "CHAT_MSG_SYSTEM",
  "UI_ERROR_MESSAGE", "PLAYER_TARGET_CHANGED", "UPDATE_MOUSEOVER_UNIT", "NAME_PLATE_UNIT_ADDED", "PLAYER_LEAVING_WORLD",
  "MERCHANT_SHOW", "MERCHANT_CLOSED", "MAIL_SHOW", "MAIL_CLOSED", "TRADE_SHOW", "TRADE_CLOSED", "AUCTION_HOUSE_SHOW",
  "AUCTION_HOUSE_CLOSED" }
for _, event in ipairs(C.RUN_EVENTS) do
  C.EVENTS[#C.EVENTS + 1] = event
end
local OWN = {}
for _, event in ipairs(C.RUN_EVENTS) do
  OWN[event] = true
end

-- Raid.lua's C.OnEvent hands every event here first. Returns true when the event was only ours.
function C.OnRunEvent(event, ...)
  if event == "PLAYER_ENTERING_WORLD" or event == "ZONE_CHANGED_NEW_AREA" then
    C.CheckRun()
    return nil
  end
  if not OWN[event] then
    if event == "ENCOUNTER_END" and C.Settings().runs then
      local id, name, _, _, success = ...
      local run = C.CurrentRun()
      id = Num(id)
      if run and id and Num(success) == 1 then
        run.bosses = type(run.bosses) == "table" and run.bosses or {}
        for _, boss in ipairs(run.bosses) do
          if boss.id == id then
            return nil
          end
        end
        run.bosses[#run.bosses + 1] = { id = id, name = Str(name) or C.BossName(id), at = Now() }
        Touch(run)
      end
    end
    return nil
  end
  if MONEY_WINDOWS[event] then
    state.windows[MONEY_WINDOWS[event]] = event:find("_SHOW$") ~= nil
    return true
  end
  if not C.Settings().runs then
    return true -- recording is off (C.CheckRun closed the open run)
  end
  if event == "CHAT_MSG_SYSTEM" then
    if not C.OnResetText(...) then
      C.OnRefusedText(...)
    end
    return true
  elseif event == "UI_ERROR_MESSAGE" then
    local _, text = ...
    C.OnRefusedText(text)
    return true
  end
  if (event == "PLAYER_TARGET_CHANGED" or event == "UPDATE_MOUSEOVER_UNIT" or event == "NAME_PLATE_UNIT_ADDED")
    and not state.checkZone then
    return true -- (the copy is known: nothing to read)
  end
  local run = C.CurrentRun()
  if not run then
    return true
  end
  if event == "PLAYER_DEAD" then
    run.deaths = (run.deaths or 0) + 1
  elseif event == "PLAYER_MONEY" then
    OnMoney(run)
  elseif event == "PLAYER_XP_UPDATE" then
    OnXP(run)
  elseif event == "CHAT_MSG_LOOT" then
    OnLoot(run, ...)
  elseif event == "PLAYER_TARGET_CHANGED" then
    C.SeeUnit("target")
  elseif event == "UPDATE_MOUSEOVER_UNIT" then
    C.SeeUnit("mouseover")
  elseif event == "NAME_PLATE_UNIT_ADDED" then
    C.SeeUnit(...)
  end
  Touch(run)
  return true
end

-- Numbers ------------------------------------------------------------------------------------------------------------

-- "12:05", "1:02:09"
function C.Duration(seconds)
  seconds = math.max(0, math.floor(seconds or 0))
  local hours, minutes, rest = math.floor(seconds / 3600), math.floor(seconds % 3600 / 60), seconds % 60
  if hours > 0 then
    return ("%d:%02d:%02d"):format(hours, minutes, rest)
  end
  return ("%d:%02d"):format(minutes, rest)
end

function C.RunLength(run)
  return math.max(0, (run.stop or Now()) - (run.start or Now()))
end

-- Money in the game's own coin text.
function C.Coins(copper)
  copper = math.floor(copper or 0)
  if type(GetMoneyString) == "function" then
    local text = Ask(GetMoneyString, copper, true)
    if Str(text) then
      return text
    end
  end
  return ("%dg %ds %dc"):format(math.floor(copper / 10000), math.floor(copper % 10000 / 100), copper % 100)
end

-- How many bosses the run's instance has, when known: a raid's count, else the bosses learned there.
function C.RunBossTotal(run)
  local raid = C.RAID_BY_MAP[run.map]
  if raid then
    return raid.bosses
  end
  local learned = #C.BossesOf(run.map)
  local killed = type(run.bosses) == "table" and #run.bosses or 0
  return learned > 0 and math.max(learned, killed) or nil
end

function C.RunBossText(run)
  local killed = type(run.bosses) == "table" and #run.bosses or 0
  local total = C.RunBossTotal(run)
  return total and ("%d/%d"):format(killed, total) or tostring(killed)
end

-- The day and time of a moment ("12/20/26 14:05" in the game's short date format).
function C.WhenText(at)
  local parts = type(date) == "function" and Ask(date, "*t", at)
  if type(parts) ~= "table" then
    return ""
  end
  local day = C.TuneDate({ day = parts.day, month = parts.month, year = parts.year })
  return ("%s %02d:%02d"):format(day, parts.hour or 0, parts.min or 0)
end

-- Runs of one character (or every one, char == nil): per instance (best / average of the runs with the most
-- bosses), and totals.
function C.RunStats(char)
  local per, order, totals = {}, {}, { runs = 0, time = 0, deaths = 0, xp = 0, money = 0, bosses = 0, items = 0 }
  for _, run in ipairs(C.Runs().list) do
    if type(run) == "table" and (not char or run.char == char) then
      local key = run.map or run.name or "?"
      local entry = per[key]
      if not entry then
        entry = { map = run.map, name = run.name or "?", runs = {}, most = 0 }
        per[key] = entry
        order[#order + 1] = entry
      end
      entry.runs[#entry.runs + 1] = run
      local kills = type(run.bosses) == "table" and #run.bosses or 0
      entry.most = math.max(entry.most, kills)
      totals.runs = totals.runs + 1
      totals.time = totals.time + C.RunLength(run)
      totals.deaths = totals.deaths + (run.deaths or 0)
      totals.xp = totals.xp + (run.xp or 0)
      totals.money = totals.money + (run.money or 0)
      totals.bosses = totals.bosses + kills
      totals.items = totals.items + (run.items or 0)
    end
  end
  for _, entry in ipairs(order) do
    local sum, count = 0, 0
    for _, run in ipairs(entry.runs) do
      local kills = type(run.bosses) == "table" and #run.bosses or 0
      if run.stop and kills == entry.most and C.RunLength(run) >= C.RUN_MIN then
        local length = C.RunLength(run)
        sum, count = sum + length, count + 1
        entry.best = entry.best and math.min(entry.best, length) or length
      end
    end
    entry.average = count > 0 and sum / count or nil
    entry.counted = count
  end
  table.sort(order, function(a, b)
    if #a.runs ~= #b.runs then
      return #a.runs > #b.runs
    end
    return a.name < b.name
  end)
  return order, totals
end

function C.RemoveRun(run)
  local list = C.Runs().list
  for index, other in ipairs(list) do
    if other == run then
      table.remove(list, index)
      return true
    end
  end
  return false
end

-- The live panel -----------------------------------------------------------------------------------------------------

local panel
local LINES = { "time", "bosses", "deaths", "xp", "money", "hour" }
local LABELS = { time = L["Time"], bosses = L["Bosses"], deaths = L["Deaths"], xp = L["XP"], money = L["Money##run"],
  hour = L["This hour"] }

local function BuildPanel()
  panel = CreateFrame("Frame", C.FRAME .. "Run", UIParent)
  panel:Hide()
  panel:SetSize(200, 40 + #LINES * 16)
  panel:SetFrameStrata("MEDIUM")
  panel:SetClampedToScreen(true)
  panel:EnableMouse(true)
  panel:SetMovable(true)
  panel:RegisterForDrag("LeftButton")
  panel:SetScript("OnDragStart", panel.StartMoving)
  panel:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local point, _, relative, x, y = self:GetPoint(1)
    C.Data().runPos = { point = point, relative = relative, x = x, y = y }
  end)
  C.Panel(panel)
  panel.title = C.Heading(panel, "", 13)
  panel.title:SetPoint("TOPLEFT", 10, -9)
  panel.title:SetPoint("RIGHT", -30, 0)
  panel.title:SetJustifyH("LEFT")
  panel.title:SetWordWrap(false)
  panel.close = C.CloseButton(panel)
  panel.close:SetPoint("TOPRIGHT", -4, -4)
  panel.close:HookScript("OnClick", function()
    local run = C.CurrentRun()
    if run then
      run.panelHidden = true -- for this run only
    end
  end)
  panel.labels, panel.values = {}, {}
  for index, key in ipairs(LINES) do
    local label = C.Text(panel, 11, "muted")
    label:SetPoint("TOPLEFT", 10, -12 - index * 16)
    label:SetText(LABELS[key])
    local value = C.Text(panel, 11, "bright")
    value:SetPoint("TOPRIGHT", -10, -12 - index * 16)
    value:SetJustifyH("RIGHT")
    panel.labels[key], panel.values[key] = label, value
  end
  local pos = C.Data().runPos
  if type(pos) == "table" and pos.point then
    panel:SetPoint(pos.point, UIParent, pos.relative or pos.point, pos.x or 0, pos.y or 0)
  else
    panel:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -220, -220)
  end
  local elapsed = 0
  panel:SetScript("OnUpdate", function(_, delta)
    elapsed = elapsed + (delta or 0)
    if elapsed >= 0.5 then
      elapsed = 0
      C.FillRunPanel()
    end
  end)
  C.Scalable(panel, "raidRun", { gamepad = false })
  return panel
end

function C.FillRunPanel()
  local run = C.CurrentRun()
  if not (panel and run) then
    return
  end
  local title = run.name or "?"
  if run.diffName then
    title = ("%s (%s)"):format(title, run.diffName)
  end
  panel.title:SetText(title)
  local count = C.HourCount()
  local values = { time = C.Duration(C.RunLength(run)), bosses = C.RunBossText(run), deaths = tostring(run.deaths or 0),
    xp = C.Number(run.xp or 0), money = C.Coins(run.money or 0), hour = tostring(count) }
  for key, text in pairs(values) do
    panel.values[key]:SetText(text)
  end
end

-- Shows the panel while you are in a run (and the setting is on), else hides it.
function C.UpdateRunPanel()
  local run = C.CurrentRun()
  local settings = C.Settings()
  local show = run and settings.runs and settings.runPanel and not run.panelHidden
  if show then
    if not panel then
      BuildPanel()
    end
    C.FillRunPanel()
    panel:Show()
  elseif panel then
    panel:Hide()
  end
  return show and panel or nil
end

function C.RunPanel()
  return panel
end

-- The window's Runs tab ----------------------------------------------------------------------------------------------

local showAll = false
function C.RunsShowAll(value)
  if value ~= nil then
    showAll = value and true or false
  end
  return showAll
end

local function RunTip(run)
  return function()
    local lines = { run.name or "?" }
    local char = C.Chars()[run.char]
    lines[#lines + 1] = L["Character: %s"]:format(type(char) == "table" and char.name or run.char or "?")
    if run.diffName then
      lines[#lines + 1] = L["Difficulty: %s"]:format(run.diffName)
    end
    lines[#lines + 1] = L["Entered: %s"]:format(C.WhenText(run.start))
    if run.stop then
      lines[#lines + 1] = L["Left: %s"]:format(C.WhenText(run.stop))
    end
    lines[#lines + 1] = L["Time: %s"]:format(C.Duration(C.RunLength(run)))
    lines[#lines + 1] = L["Deaths: %d"]:format(run.deaths or 0)
    lines[#lines + 1] = L["XP: %s"]:format(C.Number(run.xp or 0))
    lines[#lines + 1] = L["Money: %s"]:format(C.Coins(run.money or 0))
    local bosses = type(run.bosses) == "table" and run.bosses or {}
    lines[#lines + 1] = L["Bosses: %s"]:format(C.RunBossText(run))
    for _, boss in ipairs(bosses) do
      lines[#lines + 1] = "|cff40c040" .. (boss.name or "?") .. "|r"
    end
    lines[#lines + 1] = L["Items looted: %d"]:format(run.items or 0)
    for index, item in ipairs(type(run.loot) == "table" and run.loot or {}) do
      if index > 12 then
        break
      end
      lines[#lines + 1] = (item.count or 1) > 1 and ("%s x%d"):format(item.link, item.count) or item.link
    end
    if run.stop then
      lines[#lines + 1] = L["Right-click: remove this run."]
    end
    return lines
  end
end

function C.RunSpecs(specs, Heading)
  local me = C.CharKey()
  local char = not showAll and me or nil
  -- this hour
  local hour, count, left = C.HourEntries()
  Heading(specs, L["Instances this hour"], tostring(count))
  specs[#specs + 1] = { text = C.HourText(), color = count > 0 and "text" or "muted",
    tip = { L["Instances this hour"], L["New instances this account's characters entered in the last hour. The game limits how many new instances you may enter in a while; going back into the same one doesn't count."] } }
  for index = #hour, 1, -1 do
    local entry = hour[index]
    local who = C.Chars()[entry.char]
    specs[#specs + 1] = { text = entry.name or "?", indent = 14, color = "muted",
      cells = { { type(who) == "table" and who.name or entry.char or "?", "muted" },
        { L["%s ago"]:format(C.Clock(Now() - entry.at)), "muted" } } }
  end
  local refused = C.Runs().refused
  if type(refused) == "table" and refused.count then
    specs[#specs + 1] = { text = L["The game last refused a new instance with %d counted here."]:format(refused.count),
      color = "warn", indent = 14 }
  end
  -- now
  local run = C.CurrentRun()
  if run then
    Heading(specs, L["This run"], C.Duration(C.RunLength(run)))
    specs[#specs + 1] = { text = run.name or "?", color = "bright",
      cells = { { L["Bosses %s"]:format(C.RunBossText(run)), "text" }, { L["Deaths %d"]:format(run.deaths or 0), "text" },
        { C.Coins(run.money or 0), "text" } }, cellWidth = 110, tip = RunTip(run) }
  end
  -- per instance
  local order, totals = C.RunStats(char)
  local whose = showAll and L["All characters"] or L["This character"]
  specs[#specs + 1] = { text = L["Best and average time"], heading = true, gap = 10,
    cells = { { whose, "accent" } },
    click = function()
      showAll = not showAll
      if C.RefreshWindow then
        C.RefreshWindow()
      end
    end,
    tip = { L["Best and average time"], L["Of the runs with the most bosses down in that instance (at least 2 minutes long)."], L["Click: this character or all characters."] } }
  if #order == 0 then
    specs[#specs + 1] = { text = L["No runs yet: go into a dungeon or raid and it is recorded here."], color = "muted" }
  end
  for _, entry in ipairs(order) do
    specs[#specs + 1] = { text = entry.name, color = "text",
      cells = { { L["%d runs"]:format(#entry.runs), "muted" },
        { entry.best and C.Duration(entry.best) or "-", "good" },
        { entry.average and C.Duration(entry.average) or "-", "bright" } },
      tip = { entry.name, L["Runs: %d"]:format(#entry.runs), L["Most bosses in one run: %d"]:format(entry.most),
        L["Best: %s##time"]:format(entry.best and C.Duration(entry.best) or "-"),
        L["Average: %s"]:format(entry.average and C.Duration(entry.average) or "-") } }
  end
  -- totals
  if totals.runs > 0 then
    Heading(specs, L["Totals"], whose)
    specs[#specs + 1] = { text = L["Runs: %d"]:format(totals.runs),
      cells = { { L["Time: %s"]:format(C.Duration(totals.time)), "text" }, { L["Bosses: %s"]:format(totals.bosses), "text" },
        { L["Deaths: %d"]:format(totals.deaths), "text" } }, cellWidth = 120 }
    specs[#specs + 1] = { text = L["XP: %s"]:format(C.Number(totals.xp)),
      cells = { { L["Items looted: %d"]:format(totals.items), "text" }, { L["Money: %s"]:format(C.Coins(totals.money)), "text" } },
      cellWidth = 170 }
  end
  -- history
  Heading(specs, L["History"], L["time / bosses / money"])
  local shown = 0
  for _, past in ipairs(C.Runs().list) do
    if type(past) == "table" and (showAll or past.char == me) then
      shown = shown + 1
      local who = C.Chars()[past.char]
      local text = past.name or "?"
      if showAll and type(who) == "table" and who.name then
        text = ("%s - %s"):format(text, who.name)
      end
      specs[#specs + 1] = { text = text, class = showAll and past.class or nil, color = past.stop and "text" or "good",
        cells = { { past.stop and L["%s ago"]:format(C.Clock(Now() - past.stop)) or L["now##run"], "muted" },
          { C.Duration(C.RunLength(past)), "bright" }, { C.RunBossText(past), "text" }, { C.Coins(past.money or 0), "text" } },
        cellWidth = 84, tip = RunTip(past),
        click = function(button)
          if button == "RightButton" and past.stop then
            C.RemoveRun(past)
            if C.RefreshWindow then
              C.RefreshWindow()
            end
          end
        end }
    end
  end
  if shown == 0 then
    specs[#specs + 1] = { text = L["No runs yet: go into a dungeon or raid and it is recorded here."], color = "muted" }
  end
  if not C.Settings().runs then
    specs[#specs + 1] = { text = L["Recording runs is off in the options."], color = "warn", gap = 6 }
  end
end
