local addonName, ns = ...
local L = ns.L

-- Raids (2026-12-10, the user's "do all" of the raid ideas after Forever's raids opened on 2026-12-09). Shared byte
-- for byte between Codex (Modules/Raid) and Tylesser - Raid Ready; the host (Host.lua) gives C.Settings, C.Data,
-- C.Say and the look (C.Panel, C.Text, C.Button, ...). This file: the raids, every character's lockouts and Onyxia
-- attunement, the message at the raid's door, and your damage / healing per boss and week from the game's own damage
-- meter. RaidNotes.lua: boss notes; RaidCheck.lua: the raid check; RaidBags.lua: what you carry per raid;
-- RaidLoot.lua: the loot wish list; RaidTimers.lua: pull and break timers; RaidRuns.lua: dungeon and raid runs;
-- RaidWindow.lua: the window.
--
-- Forever facts (forever branch of Gethe/wow-ui-source, read 2026-12-10):
-- * Lockouts: GetNumSavedInstances / GetSavedInstanceInfo(i) -> name, lockoutID, reset (seconds), difficulty,
--   locked, extended, idMostSig, isRaid, maxPlayers, difficultyName, numEncounters, encounterProgress,
--   extendDisabled, instanceID (= the map ID); GetSavedInstanceEncounterInfo(i, e) -> bossName, fileDataID, isKilled.
--   RequestRaidInfo() asks the server, UPDATE_INSTANCE_INFO answers (Blizzard_RaidFrame RaidInfoFrameSocialView).
--   A saved dungeon is the same list with isRaid false (Blizzard's raid info window lists both). Hardcore (opens
--   2027-02-04/05) has "at least a 24-hour lockout timer for players below level 60" on every dungeon
--   (worldofwarcraft.blizzard.com 24319210): Blizzard says neither when it starts nor that this list has it, so
--   ReadLocks takes what the game reports, and MaybeLocked only names dungeons you entered in that time.
-- * C_GameRules.IsHardcoreActive() -> bool (GameRulesDocumentation).
-- * Damage meter (Blizzard_APIDocumentationGenerated DamageMeterDocumentation): C_DamageMeter.GetCombatSessionFromType
--   (Enum.DamageMeterSessionType.Current, Enum.DamageMeterType.Dps / .Hps) is SecretWhenInCombat: read only after
--   the fight (PLAYER_REGEN_ENABLED), each value checked with canaccessvalue; the source with isLocalPlayer is you.
-- * ENCOUNTER_START (encounterID, name, difficultyID, groupSize) / ENCOUNTER_END (+ success 1 / 0): not secret.
-- * The new raids' bosses aren't in the game's public tables yet (DungeonEncounter on wago.tools has only Onyxia,
--   1084): bosses are learned from ENCOUNTER_START.

local C = ns.raid

-- The raids open on Forever: map IDs from wago.tools' Map table (build 1.60.1.71346), sizes and boss counts from
-- Blizzard's raid post (news.blizzard.com 24320506). `name` is only the fallback while the game has no name.
C.RAIDS = {
  { map = 3052, size = 10, bosses = 8, name = "The Barrow Deeps", short = L["Barrow"] },
  { map = 2981, size = 20, bosses = 13, name = "Hyjal Summit", short = L["Hyjal"] },
  { map = 249, size = 40, bosses = 1, name = "Onyxia's Lair", short = L["Onyxia"], fire = true },
}
C.RAID_BY_MAP = {}
for _, raid in ipairs(C.RAIDS) do
  C.RAID_BY_MAP[raid.map] = raid
end
C.KNOWN_BOSSES = { [1084] = { name = "Onyxia", map = 249 } }

-- Onyxia's attunement: the quest chain to the Drakefire Amulet (item 16309), per faction. Quest IDs, titles and
-- zones (uiMap) from Polestar_QuestDB (the user's game folder, its data licence). A step is a quest ID, or a list
-- (any one of them: Forever's second copy of The Great Masquerade; `all` = every one: the four Tests of Skulls).
C.ATTUNE_ITEM = 16309
C.ATTUNE = {
  Alliance = {
    { 4182, "Dragonkin Menace", 1428 }, { 4183, "The True Masters", 1428 }, { 4184, "The True Masters", 1433 },
    { 4185, "The True Masters", 1453 }, { 4186, "The True Masters", 1453 }, { 4223, "The True Masters", 1433 },
    { 4224, "The True Masters", 1428 }, { 4241, "Marshal Windsor", 1428 }, { 4242, "Abandoned Hope", 1428 },
    { 4264, "A Crumpled Up Note", 242 }, { 4282, "A Shred of Hope", 242 }, { 4322, "Jail Break!", 1428 },
    { 6402, "Stormwind Rendezvous", 1428 }, { { 6403, 99435 }, "The Great Masquerade", 1453 },
    { 6501, "The Dragon's Eye", 1453 }, { 6502, "Drakefire Amulet", 1452 },
  },
  Horde = {
    { 98325, "Blood and Thunder", 1418 }, { 4903, "Warlord's Command", 1418 }, { 4941, "Eitrigg's Wisdom", 1418 },
    { 4974, "For The Horde!", 1454 }, { 6566, "What the Wind Carries", 1454 },
    { 6567, "The Champion of the Horde", 1454 }, { 6568, "The Testament of Rexxar", 1442 },
    { 6569, "Oculus Illusions", 1422 }, { 6570, "Emberstrife", 1422 },
    { { 6582, 6583, 6584, 6585, all = true }, "The Test of Skulls", 1445 }, { 6601, "Ascension...", 1445 },
    { 6602, "Blood of the Black Dragon Champion", 1442 },
  },
}

C.WEEKS_KEPT = 6

-- Blizzard's tuning of a raid, per map: the hotfix days from the running WoW: Forever hotfix post
-- (news.blizzard.com article 24315281). Numbers from before and after such a day don't compare, so the results
-- mark them. at = Unix time (the day's US morning), day / month / year for the game's own date text.
C.TUNING = {
  [3052] = { -- Barrow Deeps
    { at = 1796914800, day = 10, month = 12, year = 2026 }, -- enemy melee 25% less, bosses 10-20% less health and damage
    { at = 1797346800, day = 15, month = 12, year = 2026 }, -- other enemies 15% less health, bosses 9-15% less damage
    { at = 1797433200, day = 16, month = 12, year = 2026 }, -- bosses 10-40% less health and melee, most spells 20-50% less
  },
  [2981] = { -- Hyjal Summit
    { at = 1796914800, day = 10, month = 12, year = 2026 }, -- the same as Barrow Deeps
    { at = 1797001200, day = 11, month = 12, year = 2026 }, -- Anara Chillwind: 35% less damage from most spells
    { at = 1797346800, day = 15, month = 12, year = 2026 }, -- other enemies 15% less health, bosses 10-33% less damage
    { at = 1797433200, day = 16, month = 12, year = 2026 }, -- bosses 10-40% less health, melee 12-30% less, spells 20-60% less
    { at = 1797519600, day = 17, month = 12, year = 2026 }, -- The Wild King 40% less health (not 60%), Nythus' Brambles change undone
  },
  [249] = { -- Onyxia's Lair
    { at = 1797433200, day = 16, month = 12, year = 2026 }, -- Onyxia 33% less health, her guards and whelps 30% less
  },
}

-- Reading the game ---------------------------------------------------------------------------------------------------

local function Readable(value)
  return value ~= nil and (not canaccessvalue or canaccessvalue(value)) and not (issecretvalue and issecretvalue(value))
end
C.Readable = Readable

local function Num(value)
  return type(value) == "number" and Readable(value) and value or nil
end
C.Num = Num

local function Str(value)
  return type(value) == "string" and Readable(value) and value ~= "" and value or nil
end
C.Str = Str

local function Pass(ok, ...)
  if ok then
    return ...
  end
end

local function Ask(fn, ...)
  if type(fn) ~= "function" then
    return nil
  end
  return Pass(pcall(fn, ...))
end
C.Ask = Ask

local function Now()
  return Num(Ask(time)) or 0
end
C.Now = Now

-- Character keys: "Name-Realm" (no spaces in the realm), "Name" while no realm was ever known. Since the hotfix of
-- 2026-11-20 Forever's GetRealmName() can return "", so the last realm seen stands in for it, and what was saved
-- under "Name" in the meantime joins the character's "Name-Realm" (2026-12-22).

local function RealmText(value)
  value = Str(value)
  value = value and value:gsub("%s", "") or ""
  return value ~= "" and value ~= "?" and value or nil
end

-- First name and realm (nil when unknown) of a key.
local function SplitKey(key)
  if type(key) ~= "string" then
    return nil, nil
  end
  local name, realm = key:match("^([^%-]+)%-(.*)$")
  name = name or key
  return name:match("^%S+") or name, RealmText(realm)
end

-- The realm, or nil when the game gives none and none was seen before: the last one seen (the host's
-- C.HostRealm, optional, or data.lastRealm), else that of the character seen last.
function C.Realm()
  local data = C.Data()
  local realm = RealmText(Ask(GetRealmName))
  if not realm and C.HostRealm then
    realm = RealmText(Ask(C.HostRealm))
  end
  realm = realm or RealmText(data.lastRealm)
  if not realm then
    local when
    for key, char in pairs(type(data.chars) == "table" and data.chars or {}) do
      local _, known = SplitKey(key)
      local seen = known and type(char) == "table" and (Num(char.seen) or 0)
      if seen and (not when or seen > when) then
        realm, when = known, seen
      end
    end
  end
  data.lastRealm = realm or data.lastRealm
  return realm
end

local function Fill(into, from)
  for field, value in pairs(from) do
    if into[field] == nil then
      into[field] = value
    end
  end
  return into
end

-- Two records of one character: the one seen last, with the lockouts read last.
local function JoinChars(a, b)
  if (Num(b.seen) or 0) > (Num(a.seen) or 0) then
    a, b = b, a
  end
  if type(b.locks) == "table" and (Num(b.locksRead) or 0) > (Num(a.locksRead) or 0) then
    a.locks, a.dungeons, a.locksRead = b.locks, b.dungeons, b.locksRead
  end
  return Fill(a, b)
end

local function Most(into, from, field)
  local a, b = Num(into[field]), Num(from[field])
  into[field] = a and b and math.max(a, b) or a or b
end

-- Two result tables of one character: every boss and week of both. Each fight was counted in one of them, so kills
-- and wipes of the same week add up; the numbers are the best ones.
local function JoinResults(into, from)
  for id, boss in pairs(from) do
    local mine = into[id]
    if type(mine) ~= "table" then
      into[id] = boss
    elseif type(boss) == "table" then
      mine.weeks = type(mine.weeks) == "table" and mine.weeks or {}
      mine.best = type(mine.best) == "table" and mine.best or {}
      for week, entry in pairs(type(boss.weeks) == "table" and boss.weeks or {}) do
        local same = mine.weeks[week]
        if type(same) ~= "table" then
          mine.weeks[week] = entry
        elseif type(entry) == "table" then
          for _, field in ipairs({ "kills", "wipes" }) do
            if same[field] or entry[field] then
              same[field] = (Num(same[field]) or 0) + (Num(entry[field]) or 0)
            end
          end
          Most(same, entry, "dps")
          Most(same, entry, "hps")
        end
      end
      if type(boss.best) == "table" then
        Most(mine.best, boss.best, "dps")
        Most(mine.best, boss.best, "hps")
      end
    end
  end
  return into
end

-- The key an old key's data belongs under, or nil to leave it alone: a key without a realm goes to the one
-- character of that name (and class) whose realm is known; with none or several nothing is guessed.
local function TargetKey(chars, key, mine, class)
  local name, realm = SplitKey(key)
  local myName, myRealm = SplitKey(mine)
  if not name or key == mine then
    return nil
  elseif realm then
    return realm == myRealm and name == myName and mine or nil -- your own key with the surname in it
  elseif name == myName and not myRealm then
    return mine
  end
  local own = type(chars[key]) == "table" and chars[key].class or nil
  local found, count = nil, 0
  local function Try(other, otherClass)
    if not own or not otherClass or own == otherClass then
      found, count = other, count + 1
    end
  end
  if name == myName then
    Try(mine, class)
  end
  for other, char in pairs(chars) do
    if other ~= mine and type(char) == "table" then
      local otherName, otherRealm = SplitKey(other)
      if otherRealm and otherName == name then
        Try(other, char.class)
      end
    end
  end
  return count == 1 and found or nil
end

-- Joins what one character has under several keys: chars, results, and the runs and entries of the hour. Returns
-- how many keys were joined to another.
function C.MergeChars(mine, class)
  local data = C.Data()
  local chars = type(data.chars) == "table" and data.chars or {}
  local results = type(data.results) == "table" and data.results or {}
  local runs = type(data.runs) == "table" and data.runs or {}
  local entries = {}
  for _, list in ipairs({ runs.list or false, runs.hour or false }) do
    for _, entry in ipairs(type(list) == "table" and list or {}) do
      if type(entry) == "table" and type(entry.char) == "string" then
        entries[#entries + 1] = entry
      end
    end
  end
  local joined = 0
  -- your own keys with a surname first, so they don't count as a second character of the name below
  for pass = 1, 2 do
    local keys = {}
    local function Add(key)
      local _, realm = SplitKey(key)
      if (realm ~= nil) == (pass == 1) then
        keys[key] = true
      end
    end
    for key in pairs(chars) do Add(key) end
    for key in pairs(results) do Add(key) end
    for _, entry in ipairs(entries) do Add(entry.char) end
    for key in pairs(keys) do
      local target = TargetKey(chars, key, mine, class)
      if target then
        if type(chars[key]) == "table" then
          chars[target] = type(chars[target]) == "table" and JoinChars(chars[target], chars[key]) or chars[key]
          chars[key] = nil
        end
        if type(results[key]) == "table" then
          results[target] = type(results[target]) == "table" and JoinResults(results[target], results[key])
            or results[key]
          results[key] = nil
        end
        for _, entry in ipairs(entries) do
          if entry.char == key then
            entry.char = target
          end
        end
        joined = joined + 1
      end
    end
  end
  return joined
end

local mergedKey, mergedIn -- the key and the table the merge last ran for

-- This character's key.
function C.CharKey()
  local name = Str(Ask(UnitName, "player")) or "?"
  name = name:match("^%S+") or name
  local realm = C.Realm()
  local key = realm and (name .. "-" .. realm) or name
  local chars = C.Data().chars
  if name ~= "?" and (key ~= mergedKey or chars ~= mergedIn) then
    mergedKey, mergedIn = key, chars
    local _, class = Ask(UnitClass, "player")
    C.MergeChars(key, Str(class))
  end
  return key
end

function C.Faction()
  local faction = Str(Ask(UnitFactionGroup, "player"))
  return (faction == "Alliance" or faction == "Horde") and faction or nil
end

-- The raid's name in the client's language (GetRealZoneText takes an instance's map ID), else the English one.
function C.RaidName(raid)
  return Str(Ask(GetRealZoneText, raid.map)) or raid.name
end

-- Seconds until the weekly raid reset, or nil.
function C.ResetIn()
  local dt = C_DateAndTime
  return dt and Num(Ask(dt.GetSecondsUntilWeeklyReset)) or nil
end

-- The week a moment belongs to: the hour of the reset that ends it (stays the same all week).
-- Last week's key is this one - 168.
function C.WeekKey()
  local left = C.ResetIn()
  if not left then
    return nil
  end
  return math.floor((Now() + left) / 3600 + 0.5)
end

-- The newest tuning of the raid on `map` that falls in week `week` or the week before it (the two weeks the
-- results compare), or nil.
function C.TunedAround(map, week)
  local list = map and C.TUNING[map]
  if type(list) ~= "table" or type(week) ~= "number" then
    return nil
  end
  local found
  for _, tune in ipairs(list) do
    local hour = tune.at / 3600
    if hour > week - 336 and hour <= week and (not found or tune.at > found.at) then
      found = tune
    end
  end
  return found
end

-- The same for the raid a boss belongs to (this week unless `week` is given).
function C.BossTuned(id, week)
  local boss = C.Bosses()[id]
  return C.TunedAround(type(boss) == "table" and boss.map or nil, week or C.WeekKey())
end

-- A tuning's day in the game's own short date format.
function C.TuneDate(tune)
  if type(FormatShortDate) == "function" then
    local text = Ask(FormatShortDate, tune.day, tune.month, tune.year)
    if type(text) == "string" and text ~= "" then
      return text
    end
  end
  return ("%04d-%02d-%02d"):format(tune.year, tune.month, tune.day)
end

function C.TuneText(tune)
  return L["Blizzard tuned this raid on %s: compare with care."]:format(C.TuneDate(tune))
end

-- "3 d 4 h", "5 h 10 m", "12 m"
function C.Clock(seconds)
  seconds = math.max(0, math.floor(seconds or 0))
  local days, hours, minutes = math.floor(seconds / 86400), math.floor(seconds % 86400 / 3600), math.floor(seconds % 3600 / 60)
  if days > 0 then
    return L["%d d %d h"]:format(days, hours)
  elseif hours > 0 then
    return L["%d h %d m"]:format(hours, minutes)
  end
  return L["%d m"]:format(math.max(minutes, 1))
end

-- "12,345" (out of combat only: never on a secret)
function C.Number(value)
  value = math.floor((value or 0) + 0.5)
  local text = tostring(value)
  local sep = Str(_G.LARGE_NUMBER_SEPARATOR) or ","
  local out = text:reverse():gsub("(%d%d%d)", "%1" .. sep):reverse()
  if out:sub(1, #sep) == sep then
    out = out:sub(#sep + 1)
  end
  return out
end

-- Characters ---------------------------------------------------------------------------------------------------------

function C.Chars()
  local data = C.Data()
  data.chars = type(data.chars) == "table" and data.chars or {}
  return data.chars
end

function C.Me()
  local chars = C.Chars()
  local key = C.CharKey()
  local me = type(chars[key]) == "table" and chars[key] or {}
  chars[key] = me
  me.name = Str(Ask(UnitName, "player")) or me.name or "?"
  local _, class = Ask(UnitClass, "player")
  me.class = Str(class) or me.class
  me.level = Num(Ask(UnitLevel, "player")) or me.level
  me.faction = C.Faction() or me.faction
  local hardcore = Ask(C_GameRules and C_GameRules.IsHardcoreActive)
  if Readable(hardcore) then
    me.hardcore = hardcore == true or nil
  end
  me.seen = Now()
  return me, key
end

-- The characters, this one first, then by level and name.
function C.CharList()
  local list, mine = {}, C.CharKey()
  for key, char in pairs(C.Chars()) do
    if type(char) == "table" then
      list[#list + 1] = { key = key, char = char, me = key == mine }
    end
  end
  table.sort(list, function(a, b)
    if a.me ~= b.me then
      return a.me
    end
    if (a.char.level or 0) ~= (b.char.level or 0) then
      return (a.char.level or 0) > (b.char.level or 0)
    end
    return a.key < b.key
  end)
  return list
end

-- Lockouts -----------------------------------------------------------------------------------------------------------

-- Reads this character's raid and dungeon lockouts (UPDATE_INSTANCE_INFO): me.locks, me.dungeons.
function C.ReadLocks()
  local count = Num(Ask(GetNumSavedInstances)) or 0
  local now = Now()
  local locks, dungeons = {}, {}
  for index = 1, count do
    local name, _, reset, _, locked, _, _, isRaid, _, diffName, numEncounters, progress, _, mapID = Ask(GetSavedInstanceInfo, index)
    reset, numEncounters, progress, mapID = Num(reset), Num(numEncounters), Num(progress), Num(mapID)
    if Readable(locked) and locked == true and type(isRaid) == "boolean" and Readable(isRaid) and reset and reset > 0 then
      local lock = { map = mapID, name = Str(name), killed = progress or 0, total = numEncounters or 0,
        reset = now + reset, bosses = {} }
      for boss = 1, lock.total do
        local bossName, _, isKilled = Ask(GetSavedInstanceEncounterInfo, index, boss)
        bossName = Str(bossName)
        if bossName then
          lock.bosses[#lock.bosses + 1] = { name = bossName, killed = isKilled == true }
        end
      end
      if isRaid then
        locks[#locks + 1] = lock
      else
        lock.diffName = Str(diffName)
        dungeons[#dungeons + 1] = lock
      end
    end
  end
  local me = C.Me()
  me.locks = locks
  me.dungeons = dungeons
  me.locksRead = now
  return locks
end

-- A character's lockout for `raid` this week, or nil (an expired one counts as none).
function C.LockOf(char, raid)
  if type(char) ~= "table" or type(char.locks) ~= "table" then
    return nil
  end
  local now = Now()
  for _, lock in ipairs(char.locks) do
    if (lock.reset or 0) > now and (lock.map == raid.map or (not lock.map and lock.name == C.RaidName(raid))) then
      return lock
    end
  end
end

-- A character's dungeon lockouts that still run, the first to open again first.
function C.DungeonLocks(char)
  local list, now = {}, Now()
  for _, lock in ipairs(type(char) == "table" and type(char.dungeons) == "table" and char.dungeons or {}) do
    if type(lock) == "table" and (Num(lock.reset) or 0) > now then
      list[#list + 1] = lock
    end
  end
  table.sort(list, function(a, b)
    if a.reset ~= b.reset then
      return a.reset < b.reset
    end
    return (a.name or "") < (b.name or "")
  end)
  return list
end

-- Dungeons a Hardcore character below 60 entered in the last 24 hours (the recorded runs) that the game lists no
-- lockout for: { map, name, at }, the newest entry of each. Not lockouts: see the header.
C.HARDCORE_LOCK, C.HARDCORE_LEVEL = 86400, 60
function C.MaybeLocked(key, char)
  local list, seen, now = {}, {}, Now()
  if type(char) ~= "table" or not char.hardcore or (Num(char.level) or 0) >= C.HARDCORE_LEVEL then
    return list
  end
  for _, lock in ipairs(C.DungeonLocks(char)) do
    seen[lock.map or lock.name or "?"] = true
  end
  for _, run in ipairs(C.Runs().list) do
    if type(run) == "table" and run.char == key and run.kind == "party" then
      local id, at = run.map or run.name or "?", Num(run.start)
      if at and now - at < C.HARDCORE_LOCK and not seen[id] then
        seen[id] = true
        list[#list + 1] = { map = run.map, name = run.name, at = at }
      end
    end
  end
  return list
end

function C.DungeonName(entry)
  return entry.map and Str(Ask(GetRealZoneText, entry.map)) or entry.name or "?"
end

-- "3/8", "-" (not saved), with a colour key.
function C.LockText(char, raid)
  local lock = C.LockOf(char, raid)
  if not lock then
    return "-", "muted"
  end
  local total = lock.total > 0 and lock.total or raid.bosses
  return ("%d/%d"):format(lock.killed, total), lock.killed >= total and "good" or "warn"
end

-- Attunement ---------------------------------------------------------------------------------------------------------

local function Done(questID)
  local log = C_QuestLog
  return log and Ask(log.IsQuestFlaggedCompleted, questID) == true or false
end

local function InLog(questID)
  local log = C_QuestLog
  local index = log and Num(Ask(log.GetLogIndexForQuestID, questID))
  return index ~= nil and index > 0
end

local function StepIDs(step)
  return type(step[1]) == "table" and step[1] or { step[1] }
end

local function StepDone(step)
  local ids = StepIDs(step)
  local all = ids.all
  for _, id in ipairs(ids) do
    local done = Done(id)
    if all and not done then
      return false
    elseif not all and done then
      return true
    end
  end
  return all and true or false
end

-- The quest of `step` you have in the log (the first of a list), or nil.
local function StepInLog(step)
  for _, id in ipairs(StepIDs(step)) do
    if InLog(id) and not Done(id) then
      return id
    end
  end
end

function C.HasAmulet()
  local count = Num(Ask(C_Item and C_Item.GetItemCount or GetItemCount, C.ATTUNE_ITEM, true))
  return count ~= nil and count > 0
end

-- This character's attunement: { attuned, done = steps done, total, next = step index, inLog = quest ID }.
function C.ReadAttune()
  local me = C.Me()
  local chain = me.faction and C.ATTUNE[me.faction]
  if not chain then
    return nil
  end
  local state = { total = #chain, done = 0 }
  for index = #chain, 1, -1 do
    if StepDone(chain[index]) then
      state.done = index
      break
    end
  end
  if state.done >= #chain or C.HasAmulet() then
    state.attuned, state.done = true, #chain
  else
    state.next = state.done + 1
    state.inLog = StepInLog(chain[state.next])
  end
  me.attune = state
  return state
end

-- The step's quest title in the client's language (C_QuestLog.GetTitleForQuestID: known once the game has the
-- quest; asked for with RequestLoadQuestByID), else the English title.
function C.StepTitle(faction, index)
  local step = C.ATTUNE[faction] and C.ATTUNE[faction][index]
  if not step then
    return nil
  end
  local id = StepIDs(step)[1]
  local log = C_QuestLog
  local title = log and Str(Ask(log.GetTitleForQuestID, id))
  if not title and log and log.RequestLoadQuestByID then
    Ask(log.RequestLoadQuestByID, id)
  end
  return title or step[2]
end

function C.StepZone(faction, index)
  local step = C.ATTUNE[faction] and C.ATTUNE[faction][index]
  local info = step and C_Map and Ask(C_Map.GetMapInfo, step[3])
  return type(info) == "table" and Str(info.name) or nil
end

-- "Attuned", "Step 6 of 16", "Not started", with a colour key.
function C.AttuneText(char)
  local state = type(char) == "table" and char.attune
  if type(state) ~= "table" then
    return L["Not seen yet"], "muted"
  elseif state.attuned then
    return L["Attuned"], "good"
  elseif (state.done or 0) == 0 and not state.inLog then
    return L["Not started"], "muted"
  end
  return L["Step %d of %d"]:format(state.next or 1, state.total or 0), "warn"
end

-- Puts the next attunement quest on your tracker (only one already in your log).
function C.TrackNext()
  local state = C.ReadAttune()
  if state and state.inLog and C_QuestLog and C_QuestLog.AddQuestWatch then
    Ask(C_QuestLog.AddQuestWatch, state.inLog)
    return true
  end
  return false
end

-- Bosses -------------------------------------------------------------------------------------------------------------

function C.Bosses()
  local data = C.Data()
  data.bosses = type(data.bosses) == "table" and data.bosses or {}
  for id, boss in pairs(C.KNOWN_BOSSES) do
    if type(data.bosses[id]) ~= "table" then
      data.bosses[id] = { name = boss.name, map = boss.map }
    end
  end
  return data.bosses
end

function C.CurrentRaid()
  local _, kind, _, _, _, _, _, mapID = Ask(GetInstanceInfo)
  mapID = Num(mapID)
  return mapID and C.RAID_BY_MAP[mapID] or nil, mapID, kind
end

function C.LearnBoss(id, name)
  id = Num(id)
  if not id then
    return
  end
  local bosses = C.Bosses()
  local boss = type(bosses[id]) == "table" and bosses[id] or {}
  bosses[id] = boss
  boss.name = Str(name) or boss.name
  local _, mapID = C.CurrentRaid()
  boss.map = mapID or boss.map
  return boss
end

function C.BossName(id)
  local boss = C.Bosses()[id]
  return boss and boss.name or ("#" .. tostring(id))
end

-- The bosses of `map` (known ones), by name.
function C.BossesOf(map)
  local list = {}
  for id, boss in pairs(C.Bosses()) do
    if type(boss) == "table" and boss.map == map then
      list[#list + 1] = { id = id, name = boss.name or ("#" .. id) }
    end
  end
  table.sort(list, function(a, b)
    return a.name < b.name
  end)
  return list
end

-- Results ------------------------------------------------------------------------------------------------------------

-- results[charKey][encounterID] = { weeks = { [weekKey] = { dps, hps, kills, wipes } }, best = { dps, hps } }
function C.Results(key)
  local data = C.Data()
  data.results = type(data.results) == "table" and data.results or {}
  key = key or C.CharKey()
  data.results[key] = type(data.results[key]) == "table" and data.results[key] or {}
  return data.results[key]
end

local function Week(id, week)
  local results = C.Results()
  local boss = type(results[id]) == "table" and results[id] or { weeks = {}, best = {} }
  results[id] = boss
  boss.weeks = type(boss.weeks) == "table" and boss.weeks or {}
  boss.best = type(boss.best) == "table" and boss.best or {}
  local entry = type(boss.weeks[week]) == "table" and boss.weeks[week] or {}
  boss.weeks[week] = entry
  -- keep the newest weeks only
  local keys = {}
  for key in pairs(boss.weeks) do
    keys[#keys + 1] = key
  end
  table.sort(keys, function(a, b)
    return a > b
  end)
  for index = C.WEEKS_KEPT + 1, #keys do
    boss.weeks[keys[index]] = nil
  end
  return entry, boss
end

-- Your damage and healing per second in the last fight from the game's damage meter (nil, nil while it can't say).
function C.MeterRead()
  local meter = C_DamageMeter
  local enum = Enum and Enum.DamageMeterType
  local session = Enum and Enum.DamageMeterSessionType
  if not (meter and enum and session and meter.GetCombatSessionFromType) then
    return nil, nil
  end
  local function Mine(kind)
    local data = Ask(meter.GetCombatSessionFromType, session.Current, kind)
    if type(data) ~= "table" or type(data.combatSources) ~= "table" then
      return nil
    end
    for _, source in ipairs(data.combatSources) do
      if type(source) == "table" and source.isLocalPlayer == true then
        return Num(source.amountPerSecond)
      end
    end
  end
  return Mine(enum.Dps), Mine(enum.Hps)
end

local fight -- { id, name, start } while a boss fight runs
local pending -- a won fight whose numbers wait for the end of combat
C.state = { door = nil }

function C.FightStarted(id, name)
  id = Num(id)
  if not id then
    return
  end
  C.LearnBoss(id, name)
  fight = { id = id, name = Str(name), start = Num(Ask(GetTime)) or 0 }
  if C.ShowNoteFor then
    C.ShowNoteFor(id)
  end
end

function C.FightEnded(id, name, success)
  id = Num(id)
  if not id then
    return
  end
  C.LearnBoss(id, name)
  local week = C.WeekKey()
  if week then
    local entry = Week(id, week)
    if Num(success) == 1 then
      entry.kills = (entry.kills or 0) + 1
      pending = { id = id, week = week }
      C.ReadResultSoon()
    else
      entry.wipes = (entry.wipes or 0) + 1
    end
  end
  fight = nil
  if C.HideNoteSoon then
    C.HideNoteSoon(id)
  end
  Ask(RequestRaidInfo)
end

function C.InCombat()
  return Ask(InCombatLockdown) == true or Ask(UnitAffectingCombat, "player") == true
end

function C.ReadResultSoon()
  if not pending or C.InCombat() then
    return -- PLAYER_REGEN_ENABLED calls again
  end
  if C_Timer and C_Timer.After then
    C_Timer.After(1, C.ReadResult)
  else
    C.ReadResult()
  end
end

-- After a won fight: your numbers into this week's entry, the best kept, and one chat line.
function C.ReadResult()
  local done = pending
  if not done or C.InCombat() then
    return
  end
  pending = nil
  local dps, hps = C.MeterRead()
  if not dps and not hps then
    return
  end
  local entry, boss = Week(done.id, done.week)
  local kind = (hps or 0) > (dps or 0) and "hps" or "dps"
  local value = kind == "hps" and hps or dps
  local before = boss.best[kind]
  entry.dps = math.max(entry.dps or 0, dps or 0)
  entry.hps = math.max(entry.hps or 0, hps or 0)
  boss.best.dps = math.max(boss.best.dps or 0, dps or 0)
  boss.best.hps = math.max(boss.best.hps or 0, hps or 0)
  if not C.Settings().results then
    return value
  end
  local last = boss.weeks[done.week - 168]
  last = type(last) == "table" and last[kind] or nil
  local name = C.BossName(done.id)
  local amount = C.Number(value)
  local text
  if kind == "dps" then
    if last and last > 0 then
      text = L["%s: %s damage per second (last week %s)."]:format(name, amount, C.Number(last))
    elseif before and value > before then
      text = L["%s: %s damage per second, your best so far."]:format(name, amount)
    else
      text = L["%s: %s damage per second."]:format(name, amount)
    end
  else
    if last and last > 0 then
      text = L["%s: %s healing per second (last week %s)."]:format(name, amount, C.Number(last))
    elseif before and value > before then
      text = L["%s: %s healing per second, your best so far."]:format(name, amount)
    else
      text = L["%s: %s healing per second."]:format(name, amount)
    end
  end
  local tune = last and last > 0 and C.BossTuned(done.id, done.week)
  if tune then
    text = text .. " " .. C.TuneText(tune)
  end
  C.Say(text)
  return value
end

-- This week's and last week's numbers for a boss (your bigger one of damage and healing), and which it is.
function C.ResultText(id)
  local boss = C.Results()[id]
  local week = C.WeekKey()
  if type(boss) ~= "table" or type(boss.weeks) ~= "table" or not week then
    return nil
  end
  local now, last = boss.weeks[week] or {}, boss.weeks[week - 168] or {}
  local best = boss.best or {}
  local kind = (best.hps or 0) > (best.dps or 0) and "hps" or "dps"
  local function Show(value)
    return value and value > 0 and C.Number(value) or "-"
  end
  return Show(now[kind]), Show(last[kind]), kind, now, last, best
end

-- The door ----------------------------------------------------------------------------------------------------------

-- Inside one of the raids for the first time since you came in: what you are saved to, your fire resistance in
-- Onyxia's Lair, and the raid's own note.
function C.CheckDoor()
  local raid, mapID = C.CurrentRaid()
  if not raid then
    C.state.door = nil
    return nil
  end
  if C.state.door == mapID then
    return nil
  end
  C.state.door = mapID
  Ask(RequestRaidInfo)
  if not C.Settings().door then
    return nil
  end
  local name = C.RaidName(raid)
  local lock = C.LockOf(C.Me(), raid)
  local lines = {}
  if lock then
    lines[#lines + 1] = L["%s: saved this week, %d of %d bosses down."]:format(name, lock.killed,
      lock.total > 0 and lock.total or raid.bosses)
  else
    lines[#lines + 1] = L["%s: not saved this week."]:format(name)
  end
  if raid.fire then
    local _, total = Ask(UnitResistance, "player", 2)
    total = Num(total)
    if total then
      lines[#lines + 1] = L["Your fire resistance: %d."]:format(total)
    end
  end
  local short = C.BagDoorLine and C.BagDoorLine(mapID)
  if short then
    lines[#lines + 1] = short
  end
  for _, line in ipairs(lines) do
    C.Say(line)
  end
  if C.ShowNoteFor then
    C.ShowNoteFor("m" .. mapID)
  end
  return lines
end

-- Events -------------------------------------------------------------------------------------------------------------

C.EVENTS = { "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "UPDATE_INSTANCE_INFO", "ENCOUNTER_START",
  "ENCOUNTER_END", "PLAYER_REGEN_ENABLED", "QUEST_TURNED_IN", "QUEST_ACCEPTED", "BAG_UPDATE_DELAYED",
  "CHAT_MSG_ADDON", "GROUP_ROSTER_UPDATE", "READY_CHECK", "START_LOOT_ROLL", "LOOT_OPENED" }

local doorTimer
function C.OnEvent(event, ...)
  if C.OnRunEvent and C.OnRunEvent(event, ...) then
    return -- the runs' own events (RaidRuns.lua)
  end
  if event == "PLAYER_ENTERING_WORLD" or event == "ZONE_CHANGED_NEW_AREA" then
    if event == "PLAYER_ENTERING_WORLD" then
      C.Me()
      Ask(RequestRaidInfo)
      C.ReadAttune()
    end
    if not doorTimer and C_Timer and C_Timer.After then
      doorTimer = true
      C_Timer.After(2, function()
        doorTimer = nil
        C.CheckDoor()
      end)
    elseif not C_Timer then
      C.CheckDoor()
    end
  elseif event == "UPDATE_INSTANCE_INFO" then
    C.ReadLocks()
  elseif event == "ENCOUNTER_START" then
    C.FightStarted(...)
  elseif event == "ENCOUNTER_END" then
    local id, name, _, _, success = ...
    C.FightEnded(id, name, success)
  elseif event == "PLAYER_REGEN_ENABLED" then
    C.ReadResultSoon()
    for _, fn in ipairs({ C.SendPending, C.SendCheckPending, C.SendBreakPending }) do
      fn()
    end
  elseif event == "QUEST_TURNED_IN" or event == "QUEST_ACCEPTED" or event == "BAG_UPDATE_DELAYED" then
    C.ReadAttune()
    if event == "BAG_UPDATE_DELAYED" then
      C.CheckGot()
    end
  elseif event == "READY_CHECK" then
    if C.Settings().share and C.GroupChannel() then
      C.SendStatus()
    end
  elseif event == "START_LOOT_ROLL" then
    C.OnLootRoll(...)
    return
  elseif event == "LOOT_OPENED" then
    C.OnLootOpened()
    return
  elseif event == "CHAT_MSG_ADDON" then
    if C.OnAddonMessage then
      C.OnAddonMessage(...)
    end
    return
  end
  if C.RefreshWindow then
    C.RefreshWindow()
  end
end

function C.Start()
  if C.started then
    return
  end
  C.started = true
  if C.RegisterPrefix then
    C.RegisterPrefix()
  end
  local frame = CreateFrame("Frame")
  C.eventFrame = frame
  for _, event in ipairs(C.EVENTS) do
    pcall(frame.RegisterEvent, frame, event)
  end
  frame:SetScript("OnEvent", function(_, event, ...)
    C.OnEvent(event, ...)
  end)
  C.Me()
  C.HookWishTooltip()
  C.HookWishClicks()
  if C.CheckRun then
    C.CheckRun()
  end
end

-- One line for an info bar or a status: bosses down this week in the open raids, and the reset.
function C.StatusText()
  local me = C.Me()
  local killed, total = 0, 0
  for _, raid in ipairs(C.RAIDS) do
    local lock = C.LockOf(me, raid)
    killed = killed + (lock and lock.killed or 0)
    total = total + raid.bosses
  end
  local reset = C.ResetIn()
  if reset then
    return L["%d of %d bosses this week, reset in %s."]:format(killed, total, C.Clock(reset))
  end
  return L["%d of %d bosses this week."]:format(killed, total)
end
