local _, root = ...
-- Buff Tracker's ns, or Codex's codex.buffs (its `codex` field is Codex's ns): this file is the same in both
local inCodex = type(root.buffs) == "table" and root.buffs.codex == root
local ns = inCodex and root.buffs or root
local L = root.L

-- Ready checks and the group's consumables (2026-12-03, the user's request).
--
-- Ready check: when a ready check starts (READY_CHECK; its payload, the initiator's name and the time left, is
-- SecretInChatMessagingLockdown in forever's PartyInfoDocumentation, so it is never read), chat names the tracked
-- buffs you're missing where their rules apply ("When missing" and "Always" entries known to be off), and the
-- ones that are on but end within ns.READY_SOON_SECONDS; nothing missing = one "all set" line. The host shows the
-- same lines for a few seconds under the icon row (ns.ShowReadyNote, a plain frame: nothing secure, so a ready
-- check in a fight changes nothing that the game locks). Option `readyCheck` (default on).
--
-- Group consumables: who in the group has a flask or elixir and a food buff, read with ns.ReadBuffs (its secret
-- checks) out of combat only. Matched by spell ID, never by English name: ns.FLASK_SPELLS / ns.FOOD_SPELLS are the
-- buffs of WoW Forever's flasks (Item ClassID 0 SubclassID 3) and battle / guardian elixirs (SubclassID 2, the
-- utility draughts left out) by their ItemEffect spell, and every spell named "Well Fed" plus the classic foods'
-- own buffs (Forever's Item / ItemXItemEffect / ItemEffect / SpellName tables, build 1.60.1.71139). A buff whose
-- spell ID the game hides counts as food only by the client's own name of Well Fed (C_Spell.GetSpellName(19705));
-- flasks and elixirs need the ID (their names, like "Agility", are shared with scrolls). Members whose buffs can't
-- all be read show "?" where nothing was found. Scrolls, other foods' buffs and potions are not counted.

ns.READY_SOON_SECONDS = 300

local function IsSecret(value)
  return issecretvalue and issecretvalue(value) or false
end

local function Plain(value)
  if IsSecret(value) then
    return nil
  end
  return value
end

-- Ready check -------------------------------------------------------------------------------------------------

-- { missing = { entry... }, ending = { { entry, left }... }, unknown = n } for the tracked entries whose rules apply
-- here. now: GetTime() (tests pass their own).
function ns.ReadyCheckReport(now)
  now = now or GetTime()
  local report = { missing = {}, ending = {}, unknown = 0 }
  for _, entry in ipairs(ns.db.tracked) do
    if ns.ConditionsMet(ns.EntryConditions(entry)) then
      local state = ns.StateOf(entry)
      local remind = entry.mode ~= "active" -- ("When active" entries are shown while on: being off is fine)
      if state and state.known and state.active then
        local expires = state.expires or 0
        if expires > now and expires - now <= ns.READY_SOON_SECONDS then
          report.ending[#report.ending + 1] = { entry = entry, left = expires - now }
        end
      elseif state and state.known then
        if remind then
          report.missing[#report.missing + 1] = entry
        end
      elseif remind then
        report.unknown = report.unknown + 1
      end
    end
  end
  return report
end

local function Minutes(seconds)
  return L["%dm"]:format(math.max(1, math.ceil(seconds / 60)))
end

-- The report as chat lines (without the prefix), and whether all is set.
function ns.ReadyCheckLines(report)
  local lines = {}
  if #report.missing > 0 then
    local names = {}
    for index, entry in ipairs(report.missing) do
      names[index] = ns.EntryName(entry)
    end
    lines[#lines + 1] = L["Ready check: missing %s."]:format(table.concat(names, ", "))
  end
  if #report.ending > 0 then
    local names = {}
    for index, item in ipairs(report.ending) do
      names[index] = ns.EntryName(item.entry) .. " " .. Minutes(item.left)
    end
    lines[#lines + 1] = L["Ready check: ending soon: %s."]:format(table.concat(names, ", "))
  end
  if report.unknown > 0 then
    lines[#lines + 1] = L["Ready check: the game hides some of your buffs right now, so this may be incomplete."]
  end
  if #lines == 0 then
    lines[1] = L["Ready check: all set."]
    return lines, true
  end
  return lines, false
end

-- READY_CHECK (and /btrack ready, /codex buffs ready). force: run even with the option off.
function ns.ReadyCheck(force)
  if not ns.db or not (force or ns.db.readyCheck) then
    return
  end
  pcall(ns.Scan) -- read the buffs now (only reads: nothing secure)
  local lines, allSet = ns.ReadyCheckLines(ns.ReadyCheckReport())
  for _, line in ipairs(lines) do
    print(ns.PREFIX .. line)
  end
  if ns.ShowReadyNote then
    ns.ShowReadyNote(table.concat(lines, "\n"), allSet)
  end
  return lines, allSet
end

-- Consumables -------------------------------------------------------------------------------------------------

ns.FLASK_SPELLS = {}
for _, id in ipairs({
  -- flasks
  17624, 17626, 17627, 17628, 17629, 1293740, 1293741, 1293742, 1293743,
  -- battle and guardian elixirs (and Winterfall Firewater, Gift of Arthas)
  2367, 2374, 2378, 3219, 3166, 3222, 3220, 3160, 3164, 3593, 3223, 673, 7844, 11328, 11349, 11371, 11390, 11396,
  11334, 11405, 11474, 17038, 11348, 17535, 17538, 17537, 17539, 21920, 24361, 24363, 1310077, 439959, 1245244,
  1245249, 1250918, 1250920, 1250922, 1250924, 1250925, 1250926, 1250928, 1250931, 1250932, 1250940, 1250941,
  1250942, 1250944, 1250948, 1250971, 1250972, 1250974, 1250976, 1250978, 1250979, 1250981, 1250984, 1250985,
  1250986, 1250988, 1250989, 1327736, 1327737, 1327738, 1327751, 1327753, 1328032, 1328118,
}) do
  ns.FLASK_SPELLS[id] = true
end

ns.WELL_FED_SPELL = 19705
ns.FOOD_SPELLS = {}
for _, id in ipairs({
  -- "Well Fed"
  19705, 19706, 19708, 19709, 19710, 19711, 24799, 24870, 25694, 25941, 1225778, 1225779, 1225780, 1225782, 1248406,
  1248420, 1248421, 1248422, 1248688, 1249519, 1249520, 1249521, 1249523, 1249907, 1249926, 1249927, 1283082,
  1294007, 1302064, 1319310,
  -- foods with a buff of their own: Increased Agility / Intellect / Stamina, Mana Regeneration, Blessed Sunfruit (Juice)
  18192, 22730, 25661, 18194, 18125, 18141,
}) do
  ns.FOOD_SPELLS[id] = true
end

local wellFedName
local function WellFedName()
  if wellFedName == nil and C_Spell and C_Spell.GetSpellName then
    local ok, name = pcall(C_Spell.GetSpellName, ns.WELL_FED_SPELL)
    if ok and type(name) == "string" and not IsSecret(name) and name ~= "" then
      wellFedName = name
    end
  end
  return wellFedName
end

-- flask, food for a unit: true (has one), false (has none), nil (can't tell: some buffs are hidden), and whether
-- every buff could be read.
function ns.ConsumablesOf(unit)
  local ok, buffs, complete = pcall(ns.ReadBuffs, unit)
  if not ok then
    return nil, nil, false
  end
  local flask, food, noID = false, false, false
  local wellFed = WellFedName()
  for _, buff in ipairs(buffs or {}) do
    local id = buff.spellId
    if id ~= nil and ns.FLASK_SPELLS[id] then
      flask = true
    end
    if (id ~= nil and ns.FOOD_SPELLS[id]) or (wellFed and buff.name == wellFed) then
      food = true
    end
    noID = noID or id == nil -- (a readable name without its ID: a flask can't be told apart)
  end
  if not complete then
    return flask or nil, food or nil, false
  end
  if flask or not noID then
    return flask, food, not noID
  end
  return nil, food, false -- (Lua: `x and false or nil` is always nil, so spelled out)
end

-- An entry of kind "flask" / "food" (Items.lua's raid buffs) from the player's buffs: active, count, expires; nil =
-- can't tell (a flask needs the spell ID: a buff read without it may be one).
function ns.ConsumableState(kind, buffs, complete)
  local list = kind == "flask" and ns.FLASK_SPELLS or ns.FOOD_SPELLS
  local wellFed = kind == "food" and WellFedName() or nil
  local unread = false
  for _, buff in ipairs(buffs or {}) do
    local id = buff.spellId
    if (id ~= nil and list[id]) or (wellFed and buff.name == wellFed) then
      return true, buff.count or 0, buff.expires or 0
    end
    unread = unread or id == nil
  end
  if complete and (kind == "food" or not unread) then
    return false, 0, 0
  end
  return nil
end

local function Ask(fn, ...)
  if type(fn) ~= "function" then
    return nil
  end
  local ok, value = pcall(fn, ...)
  if ok then
    return Plain(value)
  end
end

-- One row per group member: { unit, name, hasName (false: show the unit), class, offline, flask, food }. The name
-- may be a secret value: pass it to SetText as it is, never test it.
function ns.GroupConsumables()
  local units = ns.GroupUnits and ns.GroupUnits() or { "player" }
  local rows = {}
  for _, unit in ipairs(units) do
    if Ask(UnitExists, unit) then
      local row = { unit = unit }
      if GetUnitName then
        local ok, name = pcall(GetUnitName, unit, false)
        if ok then
          -- shown with SetText only: a secret name is never tested, compared or joined
          row.hasName = IsSecret(name) or (type(name) == "string" and name ~= "")
          row.name = name
        end
      end
      if UnitClass then
        local okClass, _, token = pcall(UnitClass, unit)
        row.class = okClass and Plain(token) or nil
      end
      if Ask(UnitIsConnected, unit) == false then
        row.offline = true
      else
        row.flask, row.food = ns.ConsumablesOf(unit)
      end
      rows[#rows + 1] = row
    end
  end
  return rows
end

-- "Flask or elixir: 3 of 5. Food buff: 4 of 5." for the panel.
function ns.ConsumablesSummary(rows)
  local flasks, foods, total = 0, 0, 0
  for _, row in ipairs(rows) do
    if not row.offline then
      total = total + 1
      flasks = flasks + (row.flask and 1 or 0)
      foods = foods + (row.food and 1 or 0)
    end
  end
  return L["Flask or elixir: %d of %d. Food buff: %d of %d."]:format(flasks, total, foods, total)
end

-- Events for the host to register (Buff Tracker's Events.lua, Codex's Module.lua once the module is on) --------
ns.GROUP_EVENTS = { "READY_CHECK", "MERCHANT_SHOW", "MERCHANT_CLOSED" }

function ns.GroupEvent(event)
  if not ns.db then
    return
  end
  if event == "READY_CHECK" then
    ns.ReadyCheck()
  elseif ns.RestockEvent then
    ns.RestockEvent(event)
  end
end
