local _, root = ...
-- Buff Tracker's ns, or Codex's codex.buffs (its `codex` field is Codex's ns): this file is the same in both
local inCodex = type(root.buffs) == "table" and root.buffs.codex == root
local ns = inCodex and root.buffs or root
local L = root.L

-- Return the favour (2026-12-20, the user's "do all" of the CurseForge suggestions; Manners does this): when another
-- player puts a class buff on you (a spell of ns.GROUP_BUFFS / ns.BLESSINGS, freshly cast: it came or its timer
-- went up), they are remembered, and while nothing of yours is missing the next buff key (NextBuff.lua) gives one of
-- your own buffs back: the first of your known, enabled group buff families (single-target spell) that isn't the one
-- they gave and that they don't have, else the blessing you chose for their class / name. A group member is cast on
-- by unit (type spell, unit partyN / raidN, found by GUID at each layout); anyone else through a macro: /cleartarget,
-- /targetexact <Name-Realm>, /cast [@target,help,nodead] <spell> (forever SlashCommands.lua: /targetexact =
-- TargetUnit(name, true); the cleared target makes the cast do nothing when they aren't found, so it never lands on
-- someone else). They stay your target after it: no /targetlasttarget, as a macro can't know whether you had a
-- target before (with none it would keep them anyway), so the end is always the same. Who cast a buff comes only
-- from a readable aura sourceUnit (ReadBuffs' `source`): group members, and others only while the game has a unit
-- for them (target, mouseover, nameplate). UnitName / UnitGUID / UnitClass answers are dropped when secret.
-- A person is forgotten after FAVOUR_SECONDS, when out of reach (not visible), or once given: the key's click, then
-- UNIT_SPELLCAST_SENT of that spell at their name (its target name; unreadable = not counted) and that cast's
-- UNIT_SPELLCAST_SUCCEEDED (same castGUID).
-- Chat says it once per person. Secure attributes change out of combat only (NextBuff.lua). Option `favour` (off).

ns.FAVOUR_SECONDS = 120
local CONFIRM_SECONDS = 5 -- a cast of the spell this soon after the key's click counts as given
local CHECK_SECONDS = 1
ns.FAVOUR_EVENTS = { "UNIT_SPELLCAST_SENT", "UNIT_SPELLCAST_SUCCEEDED" } -- (unit events, the player's)
ns.FAVOUR_EVENT = { UNIT_SPELLCAST_SENT = true, UNIT_SPELLCAST_SUCCEEDED = true }

local NO_MANA = { WARRIOR = true, ROGUE = true, DEATHKNIGHT = true, DEMONHUNTER = true }

ns.favours = {} -- [guid] = { guid, name, full, class, family, at, clickedAt }
local thanked = {} -- guid -> true: chat named them once this session
local seen -- lower buff name -> expires, from the last scan (nil until the first: buffs already on aren't new)
local sinceCheck = 0

local function Plain(value)
  if value == nil or (issecretvalue and issecretvalue(value)) then
    return nil
  end
  return value
end

local function Call(fn, ...)
  if type(fn) ~= "function" then
    return nil
  end
  local ok, a, b = pcall(fn, ...)
  if not ok then
    return nil
  end
  return Plain(a), Plain(b)
end

-- The family of a buff name (any spell of it, English or the client's name), or nil.
local function FamilyOf(name)
  if type(name) ~= "string" then
    return nil
  end
  local key = name:lower()
  for _, list in ipairs({ ns.GROUP_BUFFS, ns.BLESSINGS }) do
    for _, family in ipairs(list) do
      for _, spell in ipairs(family.spells) do
        if spell.name:lower() == key or (spell.english and spell.english:lower() == key) then
          return family
        end
      end
    end
  end
  return nil
end

local function Enabled()
  return ns.db and ns.db.favour == true
end

-- Someone else's fresh buff on you, cast by `source` (a unit token).
local function Note(source, family)
  if ns.SameUnit(source, "player") ~= false then
    return -- yours, or the game doesn't say
  end
  if Call(UnitIsPlayer, source) ~= true then
    return
  end
  local guid = Call(UnitGUID, source)
  local name, realm = Call(UnitName, source)
  if type(guid) ~= "string" or type(name) ~= "string" or name == "" then
    return
  end
  local _, class = Call(UnitClass, source)
  local full = (type(realm) == "string" and realm ~= "") and (name .. "-" .. realm) or name
  ns.favours[guid] = { guid = guid, name = name, full = full, class = type(class) == "string" and class or nil,
    family = family.key, at = GetTime() }
end

-- From Core.lua's Scan: the player's buffs as ReadBuffs gave them.
function ns.NoteFavours(buffs, complete)
  if not Enabled() then
    seen = nil
    return
  end
  local current = {}
  for _, buff in ipairs(buffs or {}) do
    local family = FamilyOf(buff.name)
    if family then
      local key = buff.name:lower()
      local expires = buff.expires or 0
      current[key] = expires
      local before = seen and seen[key]
      local fresh = seen ~= nil and (before == nil or (expires > 0 and expires > before + 1))
      if fresh and type(buff.source) == "string" then
        Note(buff.source, family)
      end
    end
  end
  if complete or not seen then
    seen = current
  else
    for key, expires in pairs(current) do -- (hidden buffs aren't gone: keep what was seen)
      seen[key] = expires
    end
  end
end

-- A group member's unit token for a GUID (never you), or nil.
local function GroupUnit(guid)
  local units = ns.GroupUnits and ns.GroupUnits() or {}
  for _, unit in ipairs(units) do
    if unit ~= "player" and Call(UnitGUID, unit) == guid then
      return unit
    end
  end
  return nil
end

-- The families the unit has now ({} when its buffs can't be read): one read per person and layout.
local function FamiliesOn(unit)
  local has = {}
  if unit then
    for _, buff in ipairs(ns.ReadBuffs(unit)) do
      local family = FamilyOf(buff.name)
      if family then
        has[family] = true
      end
    end
  end
  return has
end

-- The single-target spell of a family you know (a family with only a group spell: that one).
local function SingleSpell(family)
  local fallback
  for _, spell in ipairs(family.spells) do
    if ns.KnowsSpell(spell.name) then
      if not (spell.group or spell.greater) then
        return spell
      end
      fallback = fallback or spell
    end
  end
  return fallback
end

-- The spell to give back to a remembered person (unit: their group unit, or nil), or nil.
function ns.FavourSpell(favour, unit)
  local has = FamiliesOn(unit)
  for _, family in ipairs(ns.GROUP_BUFFS) do
    if family.key ~= favour.family and ns.FamilyEnabled(family) and ns.KnowsFamily(family)
      and not (family.manaOnly and NO_MANA[favour.class or ""]) and not has[family] then
      local spell = SingleSpell(family)
      if spell then
        return spell.name
      end
    end
  end
  local party = ns.db.party
  local key = party.members[favour.full] or party.members[favour.name]
    or (favour.class and (party.classes[favour.class] or ns.DEFAULT_BLESSINGS[favour.class]))
  local family = key and key ~= "none" and ns.FAMILY[key]
  if family and family.key ~= favour.family and ns.KnowsFamily(family) and not has[family] then
    local spell = SingleSpell(family)
    return spell and spell.name or nil
  end
  return nil
end

local function Forget(guid)
  ns.favours[guid] = nil
end

-- Out of reach: their unit (group, or any token the game has for them) is no longer visible.
local function OutOfReach(favour, unit)
  unit = unit or Call(UnitTokenFromGUID, favour.guid)
  if type(unit) ~= "string" then
    return false -- no token (not targeted, no nameplate): only the time limit
  end
  if Call(UnitIsConnected, unit) == false then
    return true
  end
  return Call(UnitIsVisible, unit) == false
end

-- Drops the old, the far and the given. Returns whether anyone was dropped.
function ns.PruneFavours()
  local now, dropped = GetTime(), false
  for guid, favour in pairs(ns.favours) do
    if now - favour.at > ns.FAVOUR_SECONDS or OutOfReach(favour, GroupUnit(guid)) then
      Forget(guid)
      dropped = true
    end
  end
  return dropped
end

-- For the next buff key, when nothing of yours is missing: the action and the person, or nil.
-- { spell, unit } for a group member, { spell, macro } for anyone else.
function ns.FavourAction()
  if not Enabled() or next(ns.favours) == nil then
    return nil
  end
  ns.PruneFavours()
  local list = {}
  for _, favour in pairs(ns.favours) do
    list[#list + 1] = favour
  end
  table.sort(list, function(a, b)
    return a.at < b.at
  end)
  for _, favour in ipairs(list) do
    local unit = GroupUnit(favour.guid)
    local spell = ns.FavourSpell(favour, unit)
    if spell then
      favour.spell = spell
      if unit then
        return { spell = spell, unit = unit }, favour
      end
      return { spell = spell, macro = ("/cleartarget\n/targetexact %s\n/cast [@target,help,nodead] %s")
        :format(favour.full, spell) }, favour
    end
  end
  return nil
end

-- The chat line, once per person (NextBuff.lua, when the key starts giving it back).
function ns.FavourShown(favour)
  if thanked[favour.guid] then
    return
  end
  thanked[favour.guid] = true
  local key = ns.db.nextKey
  if key then
    print(ns.PREFIX .. L["Press %s to give %s back to %s."]:format(key, favour.spell, favour.name))
  else
    print(ns.PREFIX .. L["%s buffed you: set a key for the next missing buff in the options to give %s back."]
      :format(favour.name, favour.spell))
  end
end

-- The key was pressed while it gave a buff back (the next buff button's PostClick).
function ns.FavourClicked()
  local favour = ns.nextFavour
  if favour and ns.favours[favour.guid] == favour then
    favour.clickedAt = GetTime()
  end
end

local function CastName(spellID)
  spellID = Plain(spellID)
  if type(spellID) ~= "number" then
    return nil
  end
  local name
  if C_Spell and C_Spell.GetSpellName then
    name = Call(C_Spell.GetSpellName, spellID)
  end
  if not name and GetSpellInfo then
    name = Call(GetSpellInfo, spellID)
  end
  return type(name) == "string" and name:lower() or nil
end

-- Whether a cast's target name (UNIT_SPELLCAST_SENT: "Name" or "Name-Realm") is this person.
local function IsThem(target, favour)
  local key = target:lower()
  return key == favour.name:lower() or key == favour.full:lower()
end

-- The host's frame sends ns.FAVOUR_EVENTS here (the player's): a spell sent at the person after the key's click,
-- then that same cast succeeding, means given. Unreadable target names or cast IDs never count.
function ns.FavourEvent(event, unit, ...)
  if unit ~= "player" or not Enabled() then
    return
  end
  local now = GetTime()
  if event == "UNIT_SPELLCAST_SENT" then
    local target, castGUID, spellID = ...
    target, castGUID = Plain(target), Plain(castGUID)
    local name = CastName(spellID)
    if type(target) ~= "string" or target == "" or not castGUID or not name then
      return
    end
    for _, favour in pairs(ns.favours) do
      if favour.clickedAt and now - favour.clickedAt <= CONFIRM_SECONDS and favour.spell
        and favour.spell:lower() == name and IsThem(target, favour) then
        favour.castGUID = castGUID
      end
    end
  elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
    local castGUID = Plain((...))
    if not castGUID then
      return
    end
    local given = false
    for guid, favour in pairs(ns.favours) do
      if favour.castGUID ~= nil and favour.castGUID == castGUID then
        Forget(guid)
        given = true
      end
    end
    if given then
      ns.UpdateDisplay() -- (the key moves on; out of combat only, NextBuff.lua checks)
    end
  end
end

-- The host's tick (every 0.2 s): once a second, forget the old and the far.
function ns.FavourTick(elapsed)
  if next(ns.favours) == nil then
    return
  end
  sinceCheck = sinceCheck + (elapsed or 0)
  if sinceCheck < CHECK_SECONDS then
    return
  end
  sinceCheck = 0
  if ns.PruneFavours() then
    ns.UpdateDisplay()
  end
end

function ns.SetFavour(on)
  ns.db.favour = on and true or false
  if not on then
    ns.favours = {}
    seen = nil
  end
  ns.UpdateDisplay()
end
