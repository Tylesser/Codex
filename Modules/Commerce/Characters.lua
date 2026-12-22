local addonName, ns = ...

-- Commerce module: every character at a glance. Ported from Tylesser - Commerce Authority's Characters.lua
-- (CodexDB.commerce.characters; "characters" tables are data, kept out of profiles).

local C = ns.commerce
local L = ns.L

-- Every character at a glance (2026-11-28, the user's request): each character's Commerce Authority standing,
-- Merchant's Favor and the writs and crates in its bags, saved account-wide in CodexDB.commerce.characters
-- ["Realm-Name"] when it logs in and as they change (at most every 2 s), shown on the window's Characters tab.
-- Characters with nothing to show (no reputation, no Favor, no writs or crates) are not saved.

local SAVE_DELAY = 2

local function Readable(value)
  return value ~= nil and not (issecretvalue and issecretvalue(value))
end

-- A name the game gave, or nil for a missing, empty, unknown ("?") or secret one.
local function Plain(text)
  if type(text) ~= "string" or (issecretvalue and issecretvalue(text)) or text == "" or text == "?" then
    return nil
  end
  return text
end

-- One record per character (2026-12-22): since the hotfix of 2026-11-20 Forever's GetRealmName() can return "", so
-- the same character was saved as "-Name" next to its "Realm-Name". A key without its realm is joined to the one
-- character of that name (and class) whose realm is known; with none or several it stays as it is (nothing is
-- guessed) until that character logs in. Of two records the newer one is kept and takes what it lacks from the
-- older; a goal comes from the newer side too. C.CharacterKey runs this once per session, and again when the key
-- changes (the game names the realm later on).

-- realm (nil when unknown) and first name of a key
local function SplitKey(key)
  if type(key) ~= "string" then
    return nil, nil
  end
  local realm, name = key:match("^(.*)%-(.-)$")
  if not name or name == "" then
    return nil, nil
  end
  return Plain(realm), name:match("^%S+") or name
end

local function ClassOf(records, key)
  local record = records[key]
  return type(record) == "table" and record.class or nil
end

-- The key an old key's data belongs under, or nil to leave it alone. mine, class = the character you play.
local function TargetKey(records, key, mine, class)
  local realm, name = SplitKey(key)
  local myRealm, myName = SplitKey(mine)
  if not name or key == mine then
    return nil
  elseif realm then
    -- your own older key with the surname in it
    return realm == myRealm and name == myName and mine or nil
  elseif name == myName and not myRealm then
    return mine
  end
  local own = ClassOf(records, key)
  local found, count = nil, 0
  local function Try(other, otherClass)
    if not own or not otherClass or own == otherClass then
      found, count = other, count + 1
    end
  end
  if name == myName then
    Try(mine, class)
  end
  for other, record in pairs(records) do
    if other ~= mine and type(record) == "table" then
      local otherRealm, otherName = SplitKey(other)
      if otherRealm and otherName == name then
        Try(other, record.class)
      end
    end
  end
  return count == 1 and found or nil
end

local function Join(records, goals, from, to)
  local old, new = records[from], records[to]
  old, new = type(old) == "table" and old or nil, type(new) == "table" and new or nil
  local oldIsNewer = (old and tonumber(old.time) or 0) >= (new and tonumber(new.time) or 0)
  if old then
    local keep, other = old, new
    if new and not oldIsNewer then
      keep, other = new, old
    end
    for field, value in pairs(other or {}) do
      if keep[field] == nil then
        keep[field] = value
      end
    end
    local realm, name = SplitKey(to)
    keep.realm, keep.name = realm, name
    records[to], records[from] = keep, nil
  end
  local oldGoals = goals[from]
  if type(oldGoals) == "table" then
    local newGoals = type(goals[to]) == "table" and goals[to] or {}
    for kind, goal in pairs(oldGoals) do
      if newGoals[kind] == nil or oldIsNewer then
        newGoals[kind] = goal
      end
    end
    goals[to] = newGoals
  end
  goals[from] = nil
end

-- Returns how many keys were joined to another.
function C.MergeCharacters(db, mine, class)
  local records = type(db.characters) == "table" and db.characters or {}
  local goals = type(db.goals) == "table" and type(db.goals.characters) == "table" and db.goals.characters or {}
  local joined = 0
  -- your own keys with a surname first, so they don't count as a second character of the name below
  for pass = 1, 2 do
    local keys = {}
    for _, list in ipairs({ records, goals }) do
      for key in pairs(list) do
        if (SplitKey(key) ~= nil) == (pass == 1) then
          keys[key] = true
        end
      end
    end
    for key in pairs(keys) do
      local target = TargetKey(records, key, mine, class)
      if target then
        Join(records, goals, key, target)
        joined = joined + 1
      end
    end
  end
  return joined
end

local mergedKey, mergedIn -- the key and the table the merge last ran for

-- "Realm-Name" of the character you play (its first name; "?-Name" while no realm was ever known), its name and its
-- realm (nil while unknown), or nil before the game knows the character.
function C.CharacterKey()
  local name = Plain(ns.PlayerName())
  if not name or name == (UNKNOWNOBJECT or ""):match("^%S+") then
    return nil
  end
  local realm = ns.RealmName()
  local key = realm .. "-" .. name
  local db = C.DB()
  if db and (key ~= mergedKey or db.characters ~= mergedIn) then
    mergedKey, mergedIn = key, db.characters
    local class = UnitClass and select(2, UnitClass("player"))
    C.MergeCharacters(db, key, Readable(class) and class or nil)
  end
  return key, name, Plain(realm)
end

-- The realm to show after another character's name: nil on your own realm, or while either realm is unknown.
function C.OtherRealm(record)
  local realm, mine = Plain(record.realm), Plain(ns.RealmName())
  return realm and mine and realm ~= mine and realm or nil
end

-- This character's entry as saved (nil when it has nothing to show).
function C.CharacterRecord(counts)
  local key, name, realm = C.CharacterKey()
  if not key then
    return nil
  end
  local faction = C.Faction()
  local favor = C.Favor()
  local summary = C.BagSummary(counts or C.BagCounts())
  local bagThings = summary.writs + summary.sealedWrits + summary.crates + summary.toFill
  if not faction and (favor or 0) == 0 and bagThings == 0 then
    return nil
  end
  local class = UnitClass and select(2, UnitClass("player"))
  return {
    name = name, realm = realm, class = Readable(class) and class or nil, side = C.Side(),
    standingID = faction and faction.standingID, value = faction and faction.value, min = faction and faction.min,
    max = faction and faction.max, favor = favor,
    writs = summary.writs, writRep = summary.writRep, sealedWrits = summary.sealedWrits,
    crates = summary.crates, crateFavor = summary.crateFavor, toFill = summary.toFill,
    time = time and time() or 0,
  }
end

function C.SaveCharacter(counts)
  local db = C.DB()
  if not db then
    return nil
  end
  db.characters = db.characters or {}
  local key = C.CharacterKey()
  local record = key and C.CharacterRecord(counts)
  if record then
    db.characters[key] = record
  end
  return record
end

-- Saves this character a little later (events come in bursts: bags, currency, reputation).
local pending = false
function C.RequestSaveCharacter()
  if not (C_Timer and C_Timer.After) then
    C.SaveCharacter()
    return
  end
  if pending then
    return
  end
  pending = true
  C_Timer.After(SAVE_DELAY, function()
    pending = false
    C.SaveCharacter()
  end)
end

function C.ForgetCharacter(key)
  local db = C.DB()
  if db and db.characters and key ~= C.CharacterKey() then
    db.characters[key] = nil
    return true
  end
  return false
end

-- The saved characters: { { key, record, current }, ... }, the one you play first, then by standing and
-- reputation, then by name.
function C.Characters()
  local list = {}
  local db = C.DB()
  local current = C.CharacterKey()
  for key, record in pairs(db and db.characters or {}) do
    if type(record) == "table" and record.name then
      list[#list + 1] = { key = key, record = record, current = key == current }
    end
  end
  table.sort(list, function(a, b)
    if a.current ~= b.current then
      return a.current
    end
    local sa, sb = a.record.standingID or 0, b.record.standingID or 0
    if sa ~= sb then
      return sa > sb
    end
    local va, vb = a.record.value or 0, b.record.value or 0
    if va ~= vb then
      return va > vb
    end
    return a.key < b.key
  end)
  return list
end

-- What every saved character holds together: { favor, writs, writRep, crates, toFill }.
function C.CharacterTotals(list)
  local totals = { favor = 0, writs = 0, writRep = 0, crates = 0, toFill = 0 }
  for _, entry in ipairs(list or C.Characters()) do
    local record = entry.record
    totals.favor = totals.favor + (record.favor or 0)
    totals.writs = totals.writs + (record.writs or 0) + (record.sealedWrits or 0)
    totals.writRep = totals.writRep + (record.writRep or 0)
    totals.crates = totals.crates + (record.crates or 0)
    totals.toFill = totals.toFill + (record.toFill or 0)
  end
  return totals
end

-- "today", "yesterday", "5 days ago"
function C.SeenText(when)
  local now = time and time() or 0
  local days = math.floor(math.max(now - (when or now), 0) / 86400)
  if days < 1 then
    return L["today"]
  elseif days == 1 then
    return L["yesterday"]
  end
  return L["%d days ago"]:format(days)
end

-- The two lines of a character's row: "Honored 1,234 / 12,000" and "3 writs (375 rep), 2 crates, 1 to fill".
function C.CharacterLines(record)
  local standing
  if record.standingID then
    local span = math.max((record.max or 0) - (record.min or 0), 0)
    local done = math.max((record.value or 0) - (record.min or 0), 0)
    standing = record.standingID >= 8 and C.StandingName(record.standingID)
      or ("%s %s / %s"):format(C.StandingName(record.standingID), C.Number(done), C.Number(span))
  else
    standing = L["no reputation yet"]
  end
  local parts = {}
  local writs = (record.writs or 0) + (record.sealedWrits or 0)
  if writs > 0 then
    parts[#parts + 1] = (writs == 1 and L["1 writ"] or L["%d writs"]:format(writs))
      .. ((record.writRep or 0) > 0 and (" " .. L["(%s rep)"]:format(C.Number(record.writRep))) or "")
  end
  if (record.crates or 0) > 0 then
    parts[#parts + 1] = record.crates == 1 and L["1 filled crate"] or L["%d filled crates"]:format(record.crates)
  end
  if (record.toFill or 0) > 0 then
    parts[#parts + 1] = L["%d to fill"]:format(record.toFill)
  end
  return standing, #parts > 0 and table.concat(parts, ", ") or L["nothing in the bags"]
end
