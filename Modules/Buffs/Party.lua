local addonName, codex = ...
local L = codex.L
local ns = codex.buffs

-- Buttons next to the party frames (in a raid: small, in a corner of the raid frames) for group
-- buffs a member is missing. Clicking one casts the buff on that member. They are secure buttons:
-- the game doesn't let addons show, hide, move or change them in combat, so all of that happens
-- out of combat. In combat party buttons keep working as they were, and a buff that lands on the
-- member only dims its button. Raid buttons sit on a secure holder that the game itself hides in
-- combat (a state driver), so they never catch a click meant for healing. Buttons are made only
-- when first needed (out of combat), as each one costs memory.
-- Dispel buttons follow the buff buttons in a member's row (see Dispel.lua), so the buff buttons
-- never move under the mouse when those come and go. In combat, when no button can appear, a
-- debuff gets a plain icon in the same place instead ("Combat icons" below).

local SIZE = 24
local RAID_MIN_SIZE, RAID_MAX_SIZE = 12, 14 -- buttons in a raid frame's corner
local RAID_WIDTH_SHARE = 1 / 3 -- they take at most about this much of the raid frame's width
local GAP = 2
local MAX_PER_UNIT = 10 -- dispels, group buffs and, with "every blessing", up to six blessings
local REFRESH_SECONDS = 1
local RAID_DIRTY_SECONDS = 0.5 -- in a raid, events come often: lay out at most this often
local RAID_FULL_SCAN_SECONDS = 5 -- in a raid, buffs are read on UNIT_AURA, and all of them this often
local PARTY_UNITS = { "player", "party1", "party2", "party3", "party4" }
local RAID_UNITS = {}
for i = 1, 40 do
  RAID_UNITS[i] = "raid" .. i
end
local NO_MANA = { WARRIOR = true, ROGUE = true, DEATHKNIGHT = true, DEMONHUNTER = true }
-- How often to look through all frames for a member whose frame wasn't found. Each search that
-- finds nothing doubles the wait, up to the maximum; group changes start again at the minimum.
local SEARCH_SECONDS, SEARCH_MAX_SECONDS = 3, 60

-- "Also show buffs that end within": the choices, in seconds. The first one larger than the
-- current value is next when the button is clicked.
ns.REFRESH_CHOICES = { 10, 30, 60, 120, 300 }
ns.DEFAULT_REFRESH_SECONDS = 60

function ns.FormatSeconds(seconds)
  if seconds >= 60 and seconds % 60 == 0 then
    return L["%d min"]:format(seconds / 60)
  end
  return L["%d sec"]:format(seconds)
end

-- "Hide when farther than": the choices, in yards.
ns.RANGE_CHOICES = { 30, 40, 60, 80, 100 }
ns.DEFAULT_RANGE_YARDS = 60
-- "Warn when reagents drop to": the choices; 0 is off.
ns.REAGENT_CHOICES = { 0, 1, 3, 5, 10, 20 }
ns.DEFAULT_REAGENT_WARN = 5

local SIGHT_YARDS = 100 -- about how far the game shows other players: farther, UnitIsVisible is false
local UNIT_IN_RANGE_YARDS = 40 -- about what UnitInRange checks

-- Yards between you and the unit, or nil when the game doesn't tell (in instances, on another
-- map, or when positions are hidden from addons).
-- Run with pcall: positions can be hidden from addons (secret values), and comparing or adding
-- those raises an error.
local function DistanceOrError(unit)
  local y1, x1, _, map1 = UnitPosition("player")
  local y2, x2, _, map2 = UnitPosition(unit)
  if not (y1 and y2) or map1 ~= map2 then
    return nil
  end
  return math.sqrt((x2 - x1) ^ 2 + (y2 - y1) ^ 2)
end

local function Distance(unit)
  if not UnitPosition then
    return nil
  end
  local ok, distance = pcall(DistanceOrError, unit)
  return ok and distance or nil
end

-- Without a position: whether UnitIsVisible or UnitInRange prove the unit is past the limit.
local function FarBySight(unit, limit)
  if limit <= SIGHT_YARDS and UnitIsVisible and not UnitIsVisible(unit) then
    return true
  end
  if limit <= UNIT_IN_RANGE_YARDS and UnitInRange then
    local inRange, checked = UnitInRange(unit)
    return checked and not inRange
  end
  return false
end

-- Whether the unit is past the distance limit. Without a position the game only tells whether
-- they're out of sight (about 100 yards) or out of UnitInRange (about 40 yards), so a member is
-- hidden only when one of those proves they're too far.
local function TooFar(unit)
  local party = ns.db.party
  if not party.range or ns.SameUnit(unit, "player") == true then
    return false
  end
  local limit = party.rangeYards
  local distance = Distance(unit)
  if distance then
    return distance > limit
  end
  local ok, far = pcall(FarBySight, unit, limit)
  return ok and far or false
end

-- Seconds left below which a buff counts as ending soon; nil when that option is off.
local function RefreshSeconds()
  local party = ns.db.party
  return party.refresh and party.refreshSeconds or nil
end

local function EndsSoon(remaining)
  local seconds = RefreshSeconds()
  return seconds ~= nil and remaining < seconds
end

-- Reagent item IDs differ per game version (interface number from GetBuildInfo). Classic Era and
-- WoW Forever: Arcane Powder, Sacred/Holy Candle, Wild Thornroot/Berries, Symbol of Kings. TBC: Gift
-- of the Wild takes Wild Quillvine. Wrath: Wild Spineleaf, and Devout Candle for the Prayers. MoP
-- and later: these spells take no reagents.
local INTERFACE = select(4, GetBuildInfo()) or 0
local REAGENTS = {
  powder = { 17020 }, candles = { 17029, 17028 }, sacred = { 17029 }, wild = { 17026, 17021 }, symbol = { 21177 },
}
if INTERFACE >= 50000 then
  REAGENTS = {}
elseif INTERFACE >= 30000 then
  REAGENTS.candles, REAGENTS.sacred, REAGENTS.wild = { 44615 }, { 44615 }, { 44605 }
elseif INTERFACE >= 20000 then
  REAGENTS.wild = { 22148 }
end

-- Buffs you can give your group. The first spell is preferred; when it can't be cast (usually a
-- missing reagent) the next one is used. Any of the spells counts as having the buff. `group` = the group spell,
-- cast only in a raid (Skipped below).
-- English spell names; reagent item IDs are only for the tooltip and the low reagent warning.
ns.GROUP_BUFFS = {
  { key = "intellect", manaOnly = true, spells = {
    { name = "Arcane Brilliance", reagents = REAGENTS.powder, group = true }, { name = "Arcane Intellect" } } },
  { key = "fortitude", spells = {
    { name = "Prayer of Fortitude", reagents = REAGENTS.candles, group = true }, { name = "Power Word: Fortitude" } } },
  { key = "spirit", manaOnly = true, spells = {
    { name = "Prayer of Spirit", reagents = REAGENTS.sacred, group = true }, { name = "Divine Spirit" } } },
  { key = "shadow", spells = {
    { name = "Prayer of Shadow Protection", reagents = REAGENTS.sacred, group = true }, { name = "Shadow Protection" } } },
  { key = "wild", spells = {
    { name = "Gift of the Wild", reagents = REAGENTS.wild, group = true }, { name = "Mark of the Wild" } } },
}

-- Paladin blessings: one per member, chosen by class or per member in the options.
ns.BLESSINGS = {}
-- label: shown in the options (the spells keep their English names here; ns.LocalSpell gives the client's)
local BLESSING_LABELS = { Might = L["Might"], Wisdom = L["Wisdom"], Kings = L["Kings"], Salvation = L["Salvation"],
  Light = L["Light"], Sanctuary = L["Sanctuary"] }
for _, blessing in ipairs({ "Might", "Wisdom", "Kings", "Salvation", "Light", "Sanctuary" }) do
  table.insert(ns.BLESSINGS, { key = blessing:lower(), label = BLESSING_LABELS[blessing], blessing = true, spells = {
    { name = "Greater Blessing of " .. blessing, reagents = REAGENTS.symbol, greater = true },
    { name = "Blessing of " .. blessing } } })
end
-- WoW Forever's camp buffs (Camping: a profession's feature at a campfire) don't stack with the class buff of the
-- same kind (the Forever wiki's Camping page, 2026-11-22), so a member with one already has that buff: no button
-- offers a cast that would do nothing. By spell ID from Forever's spell tables: two different camp buffs are both
-- called "Boosted Stats". (Strength of Earth Totem and Moonkin Aura have camp twins too, but aren't cast here.)
ns.CAMP_BUFFS = {
  [1230124] = "fortitude", -- Boosted Stamina (First Aid Kit)
  [1229513] = "intellect", -- Boosted Intellect (Incense Candle)
  [1229718] = "spirit", -- Boosted Spirit (Faction Banner)
  [1230653] = "wild", -- Boosted Stats: all stats, armor, resistances (Enchanted Lute)
  [1230098] = "kings", -- Boosted Stats: 8% stats (Fish Bowl)
  [1230164] = "might", -- Boosted Attack Power (Lodestone)
  [1230587] = "wisdom", -- Boosted Mana Regeneration (Mana Well)
}

ns.DEFAULT_BLESSINGS = {
  WARRIOR = "might", ROGUE = "might", HUNTER = "might", DEATHKNIGHT = "might",
  PALADIN = "wisdom", PRIEST = "wisdom", MAGE = "wisdom", WARLOCK = "wisdom", DRUID = "wisdom", SHAMAN = "wisdom",
}

ns.FAMILY = {}
for _, family in ipairs(ns.GROUP_BUFFS) do
  ns.FAMILY[family.key] = family
end
for _, family in ipairs(ns.BLESSINGS) do
  ns.FAMILY[family.key] = family
end

-- Spells the character knows, by lower-case name.
ns.known = {}

-- A spell not in the spell book list (profession abilities like Find Minerals sit elsewhere on Forever):
-- asked by its ID, once per name per refresh.
local askedKnown = {}
local function KnownByID(name)
  local key = name:lower()
  if askedKnown[key] ~= nil then
    return askedKnown[key]
  end
  local id
  if C_Spell and C_Spell.GetSpellInfo then
    local ok, info = pcall(C_Spell.GetSpellInfo, name)
    id = ok and type(info) == "table" and info.spellID or nil
  end
  if not id and GetSpellInfo then
    local ok, _, _, _, _, _, _, spellID = pcall(GetSpellInfo, name)
    id = ok and spellID or nil
  end
  local known = false
  if type(id) == "number" then
    -- (a list with a hole in it would stop ipairs early: each is looked at by position)
    local checks = { C_SpellBook and C_SpellBook.IsSpellKnown or false, IsPlayerSpell or false, IsSpellKnown or false }
    for index = 1, #checks do
      local check = checks[index]
      if type(check) == "function" then
        local ok, result = pcall(check, id)
        if ok and result then
          known = true
          break
        end
      end
    end
  end
  askedKnown[key] = known
  return known
end

function ns.KnowsSpell(name)
  if ns.known[name:lower()] then
    return true
  end
  return KnownByID(name)
end

-- One spell ID for each name in these lists (and the class basics), from the game's own tables (Forever's and
-- Retail's SpellName / SkillLineAbility on wago.tools; TBC/Wrath-era spells by their usual IDs; a list = the first
-- one the client knows: Forever's rune spell, then TBC's), so a client in
-- another language uses its own names (2026-11-27: an audit found the party buff and dispel buttons matched only
-- English names, so on a German client none showed). On English clients the names stay as written.
ns.SPELL_IDS = {
  ["Arcane Brilliance"] = 23028, ["Arcane Intellect"] = 1459, ["Prayer of Fortitude"] = 21562,
  ["Power Word: Fortitude"] = 1243, ["Prayer of Spirit"] = 27681, ["Divine Spirit"] = 14752,
  ["Prayer of Shadow Protection"] = 27683, ["Shadow Protection"] = 976, ["Gift of the Wild"] = 21849,
  ["Mark of the Wild"] = 1126,
  ["Greater Blessing of Might"] = 25782, ["Greater Blessing of Wisdom"] = 25894, ["Greater Blessing of Kings"] = 25898,
  ["Greater Blessing of Salvation"] = 25895, ["Greater Blessing of Light"] = 25890,
  ["Greater Blessing of Sanctuary"] = 25899,
  ["Blessing of Might"] = 19740, ["Blessing of Wisdom"] = 19742, ["Blessing of Kings"] = 20217,
  ["Blessing of Salvation"] = 1038, ["Blessing of Light"] = 19977, ["Blessing of Sanctuary"] = 20911,
  ["Cleanse"] = 4987, ["Purify"] = 1152, ["Dispel Magic"] = 527, ["Abolish Disease"] = 552, ["Cure Disease"] = 528,
  ["Cleanse Spirit"] = 51886, ["Cure Toxins"] = 526, ["Remove Curse"] = 2782, ["Remove Lesser Curse"] = 475,
  ["Abolish Poison"] = 2893, ["Cure Poison"] = 526,
  ["Cleanse Toxins"] = 213644, ["Purify Disease"] = 213634, ["Nature's Cure"] = 88423, ["Remove Corruption"] = 2782,
  ["Purify Spirit"] = 77130, ["Detox"] = 115450, ["Naturalize"] = 360823, ["Cauterizing Flame"] = 374251,
  ["Expunge"] = 365585,
  ["Molten Armor"] = { 428741, 30482 }, ["Mage Armor"] = 6117, ["Ice Armor"] = 7302, ["Frost Armor"] = 168, ["Inner Fire"] = 588,
  ["Thorns"] = 467, ["Fel Armor"] = { 403619, 28176 }, ["Demon Armor"] = 706, ["Demon Skin"] = 687, ["Battle Shout"] = 5242,
  ["Trueshot Aura"] = 19506, ["Aspect of the Dragonhawk"] = 61846, ["Aspect of the Hawk"] = 13165,
  ["Water Shield"] = { 408510, 24398 }, ["Lightning Shield"] = 324, ["Devotion Aura"] = 465, ["Horn of Winter"] = 57330,
}
local ENGLISH_CLIENTS = { enUS = true, enGB = true }

local function SpellNameOf(id)
  if C_Spell and C_Spell.GetSpellName then
    local ok, name = pcall(C_Spell.GetSpellName, id)
    if ok and type(name) == "string" and name ~= "" then
      return name
    end
  end
  if GetSpellInfo then
    local ok, name = pcall(GetSpellInfo, id)
    if ok and type(name) == "string" and name ~= "" then
      return name
    end
  end
end

-- The client's own name for an English name of these lists (the name itself on English clients, or when the game
-- doesn't know the spell).
function ns.LocalSpell(name)
  if type(name) ~= "string" then
    return name
  end
  local locale = GetLocale and GetLocale()
  if not locale or ENGLISH_CLIENTS[locale] then
    return name
  end
  local ids = ns.SPELL_IDS[name]
  for _, id in ipairs(type(ids) == "table" and ids or { ids }) do
    local own = SpellNameOf(id)
    if own then
      return own
    end
  end
  return name
end

-- The other buffs that count as `name` (2026-12-10, the user's screenshot: a ready check said "missing Blessing of
-- Kings" with Greater Blessing of Kings on): the other spells of its family in GROUP_BUFFS / BLESSINGS (a blessing and
-- its Greater Blessing; a buff and its party or raid version: Arcane Intellect / Brilliance, Power Word: Fortitude /
-- Prayer of Fortitude, ...), lower case, English and the client's names. nil when it has none. Names come from the
-- game by spell ID (ns.LocalSpell); kept once every client name is known.
local siblings
function ns.BuffSiblings(name)
  if type(name) ~= "string" then
    return nil
  end
  if not siblings then
    local built, complete = {}, true
    local locale = GetLocale and GetLocale()
    local english = not locale or ENGLISH_CLIENTS[locale]
    for _, list in ipairs({ ns.GROUP_BUFFS, ns.BLESSINGS }) do
      for _, family in ipairs(list) do
        local names = {}
        for _, spell in ipairs(family.spells) do
          local base = spell.english or spell.name
          local own = ns.LocalSpell(base)
          names[#names + 1] = base:lower()
          if own ~= base then
            names[#names + 1] = own:lower()
          elseif not english then
            complete = false -- (the game hasn't loaded the spell's name yet: build again next time)
          end
        end
        for _, key in ipairs(names) do
          local others = {}
          for _, other in ipairs(names) do
            if other ~= key then
              others[#others + 1] = other
            end
          end
          built[key] = others
        end
      end
    end
    if not complete then
      return built[name:lower()]
    end
    siblings = built
  end
  return siblings[name:lower()]
end

-- Every spell of the buff and dispel lists gets its client name (`english` keeps the list's own).
function ns.LocalizeSpellNames()
  local function Each(spell)
    spell.english = spell.english or spell.name
    spell.name = ns.LocalSpell(spell.english)
  end
  for _, list in ipairs({ ns.GROUP_BUFFS, ns.BLESSINGS }) do
    for _, family in ipairs(list) do
      for _, spell in ipairs(family.spells) do
        Each(spell)
      end
    end
  end
  for _, spell in ipairs(ns.DISPELS or {}) do
    Each(spell)
  end
end

function ns.RefreshKnown()
  ns.LocalizeSpellNames()
  askedKnown = {}
  local known = {}
  for _, spell in ipairs(ns.GetSpellbook()) do
    known[spell.name:lower()] = true
  end
  ns.known = known
end



function ns.KnowsFamily(family)
  for _, spell in ipairs(family.spells) do
    if ns.KnowsSpell(spell.name) then
      return true
    end
  end
  return false
end

function ns.KnownBlessings()
  local list = {}
  for _, family in ipairs(ns.BLESSINGS) do
    if ns.KnowsFamily(family) then
      list[#list + 1] = family
    end
  end
  return list
end

function ns.FamilyEnabled(family)
  return not ns.db.party.off[family.key]
end

-- Blessing family key for a unit, or nil. A member's own choice wins over their class.
function ns.BlessingFor(unit)
  local party = ns.db.party
  local name = GetUnitName(unit, true)
  local key = name and party.members[name]
  if not key then
    local _, class = UnitClass(unit)
    key = class and (party.classes[class] or ns.DEFAULT_BLESSINGS[class])
  end
  if key == "none" then
    return nil
  end
  return key
end

local function IsUsable(name)
  if C_Spell and C_Spell.IsSpellUsable then
    return C_Spell.IsSpellUsable(name)
  end
  return IsUsableSpell(name)
end

local function ItemCount(id)
  local GetCount = (C_Item and C_Item.GetItemCount) or GetItemCount
  return GetCount(id) or 0
end

local function ItemName(id)
  if C_Item and C_Item.GetItemNameByID then
    return C_Item.GetItemNameByID(id)
  end
  return (GetItemInfo(id))
end

function ns.ReagentCount(spell)
  local count = 0
  for _, id in ipairs(spell.reagents or {}) do
    count = count + ItemCount(id)
  end
  return count
end

function ns.ReagentName(spell)
  local id = spell.reagents and spell.reagents[1]
  return id and ItemName(id) or nil
end

-- Whether none is left, yet the game says the spell can be cast: then our item IDs are wrong for
-- this client (or the spell needs no reagent here), and nothing should be flagged.
local function CastsWithout(spell, count)
  return count == 0 and IsUsable(spell.name) and true or false
end

-- Whether the spell's reagent count is at or below the warning level (off: never).
function ns.ReagentLow(spell)
  local limit = ns.db.party.reagentWarn or 0
  if not spell.reagents or limit <= 0 then
    return false
  end
  local count = ns.ReagentCount(spell)
  return count <= limit and not CastsWithout(spell, count)
end

-- Low reagent warning: one chat line each time a reagent you use drops to a new lower count at or
-- below the limit. The first count seen is only remembered, so logging in with few doesn't warn.
-- Watched per item ID, so a candle used by three Prayers is one line.
local reagentSeen = {} -- item ID -> last count

local function WatchedReagents()
  local list, byID = {}, {}
  local function Watch(families)
    for _, family in ipairs(families) do
      for _, spell in ipairs(family.spells) do
        if spell.reagents and ns.FamilyEnabled(family) and ns.KnowsSpell(spell.name) then
          for _, id in ipairs(spell.reagents) do
            local watched = byID[id]
            if not watched then
              watched = { id = id, spells = {} }
              byID[id] = watched
              list[#list + 1] = watched
            end
            watched.spells[#watched.spells + 1] = spell
          end
        end
      end
    end
  end
  Watch(ns.GROUP_BUFFS)
  Watch(ns.BLESSINGS)
  return list
end

function ns.CheckReagents()
  local limit = ns.db.party.reagentWarn or 0
  for _, watched in ipairs(WatchedReagents()) do
    local count = ItemCount(watched.id)
    local last = reagentSeen[watched.id]
    if last and count < last and limit > 0 and count <= limit then
      local castsAnyway = false
      for _, spell in ipairs(watched.spells) do
        castsAnyway = castsAnyway or CastsWithout(spell, count)
      end
      if not castsAnyway then
        print(ns.PREFIX .. L["%d %s left."]:format(count, ItemName(watched.id) or L["item %s"]:format(watched.id)))
      end
    end
    reagentSeen[watched.id] = count
  end
end

local function SpellIcon(name)
  if C_Spell and C_Spell.GetSpellTexture then
    return C_Spell.GetSpellTexture(name)
  end
  return GetSpellTexture(name)
end

local function InRange(name, unit)
  local result
  if C_Spell and C_Spell.IsSpellInRange then
    result = C_Spell.IsSpellInRange(name, unit)
  elseif IsSpellInRange then
    result = IsSpellInRange(name, unit)
  end
  return result ~= false and result ~= 0
end

-- Group spells only in a raid (the user's choice: Greater Blessings 2026-11-21, the other group buffs 2026-12-02):
-- in a party, or alone, the buttons cast the single-target spell and keep the reagent. A group spell still counts
-- as having the buff. Only when you know a later spell of the family (MoP's Arcane Brilliance has no single one).
local function Skipped(family, spell)
  if not (spell.greater or spell.group) or (IsInRaid and IsInRaid()) then
    return false
  end
  local after = false
  for _, other in ipairs(family.spells) do
    if after and ns.KnowsSpell(other.name) then
      return true
    end
    after = after or other == spell
  end
  return false
end
ns.SkippedSpell = Skipped

-- The spell to cast for a buff: the first known one that can be cast. Being low on mana doesn't
-- count, as the cheaper spell wouldn't fix that. Returns the spell and whether it's a fallback.
function ns.ChooseSpell(family)
  local firstKnown
  for _, spell in ipairs(family.spells) do
    if ns.KnowsSpell(spell.name) and not Skipped(family, spell) then
      firstKnown = firstKnown or spell
      local usable, noMana = IsUsable(spell.name)
      if usable or noMana then
        return spell, spell ~= firstKnown
      end
    end
  end
  return firstKnown, false
end

-- Buffs read per unit: lower-case name -> expiration time (0 = no timer). nil = not read yet.
local auras = {}
-- Who cast those buffs, when it may be you: lower-case name -> true (you), or "unknown" (the game
-- doesn't say). Buffs from someone else are left out.
local fromMe = {}
-- [unit] = { [family key] = expires } for camp buffs (ns.CAMP_BUFFS) on the unit
local camps = {}
-- Debuffs you can remove, per unit: { [dispel spell] = { debuff, ... } } (ns.RemovableDebuffs).
local removable = {}

-- Dispel buttons and combat icons: when on and you know a dispel (party and raid).
local function DispelsOn()
  return ns.db.dispel.party and #ns.DispelSpells() > 0
end

-- Resurrection (the user's request, 2026-11-21): a dead group member (dead, not released: a spirit can't be raised by
-- a spell) gets one button with your class's resurrection spell, the first you know, in place of the buff and
-- dispel buttons they can't take while dead. Out of combat, as every party button (a druid's Rebirth button made
-- before a fight still works in it). Option `party.res` (default on).
ns.RES_SPELLS = { "Resurrection", "Redemption", "Ancestral Spirit", "Revive", "Resuscitate", "Return", "Raise Ally",
  "Rebirth" }

function ns.ResSpell()
  for _, name in ipairs(ns.RES_SPELLS) do
    if ns.KnowsSpell(name) then
      return { name = name }
    end
  end
  return nil
end

local function Plain(value)
  if value == nil or (issecretvalue and issecretvalue(value)) then
    return nil
  end
  return value
end

-- Dead and still in their body (UnitIsDead true, UnitIsGhost not), online; unreadable = no.
function ns.NeedsRes(unit)
  if not (UnitExists(unit) and UnitIsConnected(unit)) or ns.SameUnit(unit, "player") == true then
    return false
  end
  local dead = Plain(UnitIsDead and UnitIsDead(unit))
  local ghost = Plain(UnitIsGhost and UnitIsGhost(unit))
  return dead == true and ghost ~= true
end

local function ResOn()
  return ns.db.party.res ~= false and ns.ResSpell() ~= nil
end

-- Someone is already raising them (a resurrection cast on them, or one waiting for them to accept).
local function ResComing(unit)
  return Plain(UnitHasIncomingResurrection and UnitHasIncomingResurrection(unit)) == true
end

local function ScanUnit(unit)
  if DispelsOn() then
    removable[unit] = ns.RemovableDebuffs(ns.ReadDebuffs(unit, ns.DISPEL_FILTER))
  else
    removable[unit] = nil
  end
  local buffs, complete = ns.ReadBuffs(unit)
  if not complete and auras[unit] then
    return -- hidden right now: keep what we knew
  end
  local found, mine, camp = {}, {}, {}
  for _, buff in ipairs(buffs) do
    found[buff.name:lower()] = buff.expires
    local campKey = buff.spellId and ns.CAMP_BUFFS[buff.spellId]
    if campKey then
      camp[campKey] = buff.expires
    end
    if buff.mine == true then
      mine[buff.name:lower()] = true
    elseif buff.mine == nil and not mine[buff.name:lower()] then
      mine[buff.name:lower()] = "unknown"
    end
  end
  auras[unit] = complete and found or nil
  fromMe[unit] = complete and mine or nil
  camps[unit] = complete and camp or nil
end

-- Seconds left on any spell of the family, or on a camp buff that takes its place (unless noCamp); nil when the
-- unit doesn't have it.
local function Remaining(unit, family, noCamp)
  local found = auras[unit]
  local best
  for _, spell in ipairs(family.spells) do
    local expires = found[spell.name:lower()]
    if expires then
      if expires == 0 then
        return math.huge
      end
      best = math.max(best or 0, expires - GetTime())
    end
  end
  local camp = not noCamp and camps[unit] and family.key and camps[unit][family.key]
  if camp then
    if camp == 0 then
      return math.huge
    end
    best = math.max(best or 0, camp - GetTime())
  end
  return best
end

-- The blessing family the unit has from you, or nil; with how = "unknown" instead the first one
-- whose caster the game doesn't give. Blessings from other paladins never count: each paladin
-- keeps one blessing of their own on a member (Greater Blessing of X counts as X).
local function MyBlessing(unit, how)
  local mine = fromMe[unit]
  if not mine then
    return nil
  end
  how = how or true
  for _, family in ipairs(ns.BLESSINGS) do
    for _, spell in ipairs(family.spells) do
      if mine[spell.name:lower()] == how then
        return family
      end
    end
  end
  return nil
end

local function HasMyBlessing(unit)
  return MyBlessing(unit) ~= nil
end

-- Whether a blessing on the unit may be yours: yours, or its caster unknown.
local function MayHaveMyBlessing(unit)
  return MyBlessing(unit) ~= nil or MyBlessing(unit, "unknown") ~= nil
end

local function HasAnyBlessing(unit)
  for _, family in ipairs(ns.BLESSINGS) do
    if Remaining(unit, family, true) then -- a camp buff isn't a paladin's blessing
      return true
    end
  end
  return false
end

-- The blessings to offer the unit: the chosen one, or with "every blessing" on, each known
-- blessing they're missing when they have none at all or another paladin gave them the chosen
-- one. extra[family] marks the blessings shown only because of that. With it on, a blessing
-- from you counts as done even when it isn't the chosen one.
local function BlessingsFor(unit)
  local chosen = ns.FAMILY[ns.BlessingFor(unit) or ""]
  if not (chosen and ns.KnowsFamily(chosen)) then
    return {}, {} -- "None", or a blessing you don't know
  end
  if not ns.db.party.allBlessings then
    return { chosen }, {}
  end
  local myBlessing = MyBlessing(unit)
  if myBlessing then
    -- any blessing from you will do, as you can keep only one on each member; yours stays in the
    -- list so it can still be refreshed when it ends soon (never another paladin's: casting that
    -- would replace yours)
    return { myBlessing }, {}
  end
  if MyBlessing(unit, "unknown") then
    -- the game doesn't say who cast a blessing on them: it may be yours, so only the chosen one
    -- (as with "every blessing" off), never extras that would replace it
    return { chosen }, {}
  end
  local chosenTaken = Remaining(unit, chosen) ~= nil
  -- another paladin who shares their choices (Share.lua) is assigned the same one: the one whose name sorts
  -- first keeps it, the other offers the rest
  local chosenTheirs = ns.TakenByOther(unit, chosen.key, true)
  if not chosenTaken and not chosenTheirs and HasAnyBlessing(unit) then
    return { chosen }, {}
  end
  local list, extra = {}, {}
  if not chosenTaken and not chosenTheirs then
    list[1] = chosen
  end
  for _, family in ipairs(ns.KnownBlessings()) do
    -- (never one another sharing paladin is assigned to give them)
    if family ~= chosen and Remaining(unit, family) == nil and not ns.TakenByOther(unit, family.key) then
      list[#list + 1] = family
      extra[family] = true
    end
  end
  return list, extra
end

-- The buff families to offer the unit, and which blessings are extras (see BlessingsFor).
local function FamiliesFor(unit)
  local list = {}
  local _, class = UnitClass(unit)
  for _, family in ipairs(ns.GROUP_BUFFS) do
    if ns.FamilyEnabled(family) and ns.KnowsFamily(family) and not (family.manaOnly and NO_MANA[class]) then
      list[#list + 1] = family
    end
  end
  local blessings, extra = BlessingsFor(unit)
  for _, family in ipairs(blessings) do
    list[#list + 1] = family
  end
  return list, extra
end

-- Party frames ---------------------------------------------------------------------------------

local function FrameUnit(frame)
  local unit = frame.unit or frame.displayedUnit
  if not unit and frame.GetAttribute then
    unit = frame:GetAttribute("unit")
  end
  return type(unit) == "string" and unit or nil
end

-- Frames of addons we know by name, checked first: Blizzard's party frames, raid-style party
-- frames, raid frames (your own group), ElvUI and FlareUI. Any other unit frame addon is found by
-- the search further down. The player's own PlayerFrame isn't used: the icon row covers your own
-- buffs.
-- The frame names, built once: in the order they're checked, party first.
local PARTY_FRAME_NAMES, RAID_FRAME_NAMES = {}, {}
-- Codex's own party frames (Codex_Skins, part "partyframes") first: found at once, no search delay
for i = 1, 4 do
  PARTY_FRAME_NAMES[#PARTY_FRAME_NAMES + 1] = "CodexParty" .. i .. "Frame"
end
for i = 1, 5 do
  PARTY_FRAME_NAMES[#PARTY_FRAME_NAMES + 1] = "CompactPartyFrameMember" .. i
end
for i = 1, 4 do
  PARTY_FRAME_NAMES[#PARTY_FRAME_NAMES + 1] = "PartyMemberFrame" .. i
end
local POOL_SLOT = #PARTY_FRAME_NAMES -- Blizzard's party frame pool comes after these
for i = 1, 5 do
  PARTY_FRAME_NAMES[#PARTY_FRAME_NAMES + 1] = "ElvUF_PartyGroup1UnitButton" .. i
end
for i = 0, 4 do
  PARTY_FRAME_NAMES[#PARTY_FRAME_NAMES + 1] = "FlareUI_Party" .. i
end
for group = 1, 8 do
  for member = 1, 5 do
    PARTY_FRAME_NAMES[#PARTY_FRAME_NAMES + 1] = "CompactRaidGroup" .. group .. "Member" .. member
  end
end
for i = 1, 40 do
  PARTY_FRAME_NAMES[#PARTY_FRAME_NAMES + 1] = "CompactRaidFrame" .. i
end
for group = 1, 8 do
  for member = 1, 5 do
    for _, prefix in ipairs({ "ElvUF_Raid1Group", "ElvUF_Raid2Group", "ElvUF_Raid3Group", "ElvUF_RaidGroup" }) do
      RAID_FRAME_NAMES[#RAID_FRAME_NAMES + 1] = prefix .. group .. "UnitButton" .. member
    end
  end
end

local function AddPool(list)
  local pool = PartyFrame and PartyFrame.PartyMemberFramePool
  if pool and pool.EnumerateActive then
    pcall(function()
      for frame in pool:EnumerateActive() do
        list[#list + 1] = frame
      end
    end)
  end
end

local function CandidateFrames(raid)
  local list = {}
  local function AddNames(names)
    for index, name in ipairs(names) do
      local frame = _G[name]
      if type(frame) == "table" and frame.IsVisible then
        list[#list + 1] = frame
      end
      if names == PARTY_FRAME_NAMES and index == POOL_SLOT then
        AddPool(list)
      end
    end
  end
  AddNames(PARTY_FRAME_NAMES)
  if raid then
    AddNames(RAID_FRAME_NAMES)
  end
  return list
end

local ownButtons = {} -- our own buttons have a unit too: never anchor to them
local found = {}       -- group unit -> frame found by the search
local nextSearch, searchWait = 0, SEARCH_SECONDS

local function ResetSearch()
  nextSearch, searchWait = 0, SEARCH_SECONDS
end

-- Whether a frame can be a party member's frame: a visible, frame-sized frame whose "unit"
-- attribute is exactly that member, or in a raid the raid unit of the same person.
local function SearchMatch(frame, unit)
  local frameUnit = frame:GetAttribute("unit")
  if type(frameUnit) ~= "string" or ownButtons[frame] then
    return false
  end
  if frameUnit ~= unit and not (frameUnit:find("^raid%d+$") and ns.SameUnit(frameUnit, unit) == true) then
    return false
  end
  if (frame.IsForbidden and frame:IsForbidden()) or not frame:IsVisible() then
    return false
  end
  local width, height = frame:GetSize()
  return width >= 30 and height >= 12
end

local function IsMatch(frame, unit)
  local ok, match = pcall(SearchMatch, frame, unit)
  return ok and match
end

-- Looks through every frame for the members not found yet. That's slow, so it waits between
-- searches, and a frame found is kept for as long as it still shows that member. In a party, a
-- raid-style frame may show a member as raidN; in a raid every member is raidN already.
local function SearchFrames(missing, raid)
  if not EnumerateFrames or GetTime() < nextSearch then
    return
  end
  local foundAny = false
  local frame = EnumerateFrames()
  while frame do
    if frame.GetAttribute and not ownButtons[frame] then
      local ok, frameUnit = pcall(frame.GetAttribute, frame, "unit")
      if ok and type(frameUnit) == "string" then
        if missing[frameUnit] then
          if not found[frameUnit] and IsMatch(frame, frameUnit) then
            found[frameUnit] = frame
            foundAny = true
          end
        elseif not raid and frameUnit:find("^raid%d+$") then
          for unit in pairs(missing) do
            if not found[unit] and IsMatch(frame, unit) then
              found[unit] = frame
              foundAny = true
            end
          end
        end
      end
    end
    frame = EnumerateFrames(frame)
  end
  searchWait = foundAny and SEARCH_SECONDS or math.min(searchWait * 2, SEARCH_MAX_SECONDS)
  nextSearch = GetTime() + searchWait
end

-- units: the group's unit IDs (GroupUnits). Returns unit -> frame.
local function FindFrames(units, raid)
  local frames, wanted = {}, {}
  for _, unit in ipairs(units) do
    if UnitExists(unit) then
      wanted[unit] = true
    end
  end
  for _, frame in ipairs(CandidateFrames(raid)) do
    if frame:IsVisible() then
      local frameUnit = FrameUnit(frame)
      if frameUnit and UnitExists(frameUnit) then
        if wanted[frameUnit] then
          frames[frameUnit] = frames[frameUnit] or frame
        else
          -- the frame shows the person by another unit ID (raidN in a party, partyN in a raid)
          for _, unit in ipairs(units) do
            if wanted[unit] and not frames[unit] and ns.SameUnit(frameUnit, unit) == true then
              frames[unit] = frame
            end
          end
        end
      end
    end
  end

  -- Any other unit frame addon: members only, your own frame is left out.
  local missing = {}
  for _, unit in ipairs(units) do
    if wanted[unit] and not frames[unit] and unit ~= "player" and ns.SameUnit(unit, "player") ~= true then
      local frame = found[unit]
      if frame and IsMatch(frame, unit) then
        frames[unit] = frame
      else
        found[unit] = nil
        missing[unit] = true
      end
    end
  end
  if next(missing) then
    SearchFrames(missing, raid)
    for unit in pairs(missing) do
      frames[unit] = found[unit]
    end
  end
  return frames
end

-- Buttons --------------------------------------------------------------------------------------

local buttons = {} -- buttons[unit][slot], made when first needed
local raidHolder   -- parent of the raid buttons, hidden by the game in combat
local ready = false
local dirty, sinceRefresh, sinceFullScan = true, 0, 0
local stale, rescanAll = {}, true -- in a raid: units whose buffs changed since the last read

-- The group's unit IDs: player and party1-4, or in a raid raid1 to raidN. Also whether it's a raid.
local function GroupUnits()
  if IsInRaid and IsInRaid() then
    local list = {}
    local count = math.min(GetNumGroupMembers and GetNumGroupMembers() or 0, #RAID_UNITS)
    for i = 1, count do
      list[i] = RAID_UNITS[i]
    end
    return list, true
  end
  return PARTY_UNITS, false
end
ns.GroupUnits = GroupUnits -- (the group's consumables, Group.lua)

local function ShowTooltip(self)
  if self.res then
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine(self.spell.name)
    local who = GetUnitName(self.unit, false) or self.unit
    if ResComing(self.unit) then
      GameTooltip:AddLine(L["%s is already being resurrected."]:format(who), 0.6, 0.6, 0.6)
    else
      GameTooltip:AddLine(L["%s is dead: click to resurrect."]:format(who), 1, 0.3, 0.3)
    end
    GameTooltip:Show()
    return
  end
  if self.dispel then
    if self:GetAlpha() == 0 then
      return -- an empty spot in combat
    end
    local list = removable[self.unit] and removable[self.unit][self.dispel]
    ns.DispelTooltip(self, self.dispel, GetUnitName(self.unit, false) or self.unit, list)
    return
  end
  if not self.family then
    return
  end
  GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
  GameTooltip:AddLine(self.spell.name)
  local who = GetUnitName(self.unit, false) or self.unit
  local remaining = auras[self.unit] and Remaining(self.unit, self.family)
  if remaining then
    if remaining == math.huge then
      GameTooltip:AddLine(L["%s has it now."]:format(who), 0.6, 0.6, 0.6)
    else
      GameTooltip:AddLine(L["Ends on %s in %d sec."]:format(who, math.ceil(remaining)), 1, 1, 1)
    end
  else
    GameTooltip:AddLine(L["Missing on %s."]:format(who), 1, 0.3, 0.3)
  end
  if self.spell.reagents then
    local line = (ns.ReagentName(self.spell) or L["Reagent"]) .. ": " .. ns.ReagentCount(self.spell)
    if ns.ReagentLow(self.spell) then
      GameTooltip:AddLine(L["%s (running low)"]:format(line), 1, 0.6, 0.2)
    else
      GameTooltip:AddLine(line, 1, 1, 1)
    end
  end
  if self.fellBack then
    local preferred = self.family.spells[1]
    GameTooltip:AddLine(L["Can't cast %s, so this casts %s."]:format(preferred.name, self.spell.name),
      1, 0.6, 0.2, true)
  end
  if self.extra then
    GameTooltip:AddLine(L["%s has no blessing from you, so every blessing they're missing is shown."]:format(who),
      0.6, 0.6, 0.6, true)
  end
  if self.family.blessing then
    GameTooltip:AddLine(L["Change blessings: %s"]:format("/codex buffs party"), 0.6, 0.6, 0.6)
  end
  GameTooltip:AddLine(L["Click to cast."], 0.6, 0.6, 0.6)

  GameTooltip:Show()
end

-- Out of combat only. A secure frame whose visibility the game sets itself: hidden in combat,
-- shown otherwise. Raid buttons cover part of the raid frames, and a healer clicking there in
-- combat must reach the raid frame, not cast a buff.
local function RaidHolder()
  if not raidHolder then
    raidHolder = CreateFrame("Frame", nil, UIParent, "SecureHandlerStateTemplate")
    raidHolder:SetAllPoints(UIParent)
    RegisterStateDriver(raidHolder, "visibility", "[combat] hide; show")
  end
  return raidHolder
end

-- The theme's slot look of a button or icon (ns.StyleSlot, Display.lua), the art inset.
local function Dress(frame)
  local backdrop, inset = ns.StyleSlot(frame)
  frame.icon = frame:CreateTexture(nil, "ARTWORK")
  frame.icon:SetPoint("TOPLEFT", inset, -inset)
  frame.icon:SetPoint("BOTTOMRIGHT", -inset, inset)
  frame.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  frame.roundParts = { frame.icon, backdrop }
end

-- A secure button in the theme's slot look (also used for your own dispel buttons in Dispel.lua).
-- Hidden; out of combat only.
function ns.NewSecureButton(parent)
  local button = CreateFrame("Button", nil, parent, "SecureActionButtonTemplate")
  button:SetSize(SIZE, SIZE)
  -- Newer clients run secure clicks on key down or up depending on a setting; they need both.
  local useKeyDown = C_CVar and C_CVar.GetCVar and C_CVar.GetCVar("ActionButtonUseKeyDown") ~= nil
  if useKeyDown then
    button:RegisterForClicks("AnyUp", "AnyDown")
  else
    button:RegisterForClicks("AnyUp")
  end
  button:SetAttribute("type", "spell")
  Dress(button)
  button:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
  button:Hide()
  return button
end

-- A plain icon with the same look, for combat (see "Combat icons" below; also your own row in
-- Dispel.lua). Not a button: the mouse goes through it to whatever is under it. Hidden. Plain
-- frames may be made, shown, hidden and moved in combat.
function ns.NewDispelIcon()
  local icon = CreateFrame("Frame", nil, UIParent)
  icon:SetSize(SIZE, SIZE)
  icon:EnableMouse(false)
  Dress(icon)
  icon.count = icon:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
  icon.count:SetPoint("BOTTOMRIGHT", -2, 2)
  icon.combatDispel = true
  icon:Hide()
  return icon
end

local function CreateButton(parent)
  local button = ns.NewSecureButton(parent)
  button:SetScript("OnEnter", ShowTooltip)
  button:SetScript("OnLeave", function()
    GameTooltip:Hide()
  end)
  ownButtons[button] = true
  return button
end

-- Out of combat only: makes the unit's buttons up to slot.
local function GetButton(unit, slot)
  local row = buttons[unit]
  if not row then
    row = {}
    buttons[unit] = row
  end
  local parent = unit:find("^raid") and RaidHolder() or UIParent
  for index = #row + 1, slot do
    row[index] = CreateButton(parent)
    row[index].slot = index
  end
  return row[slot]
end

function ns.SetupParty()
  local party = ns.db.party or {}
  ns.db.party = party
  if party.enabled == nil then
    party.enabled = true
  end
  if party.refresh == nil then
    party.refresh = true
  end
  party.refreshSeconds = party.refreshSeconds or ns.DEFAULT_REFRESH_SECONDS
  if party.range == nil then
    party.range = true
  end
  if party.allBlessings == nil then
    party.allBlessings = true
  end
  party.rangeYards = party.rangeYards or ns.DEFAULT_RANGE_YARDS
  party.soon = nil -- 1.0.0: replaced by refresh, now on by default
  party.off = party.off or {}
  party.classes = party.classes or {}
  party.members = party.members or {}
  party.reagentWarn = party.reagentWarn or ns.DEFAULT_REAGENT_WARN
  if party.raid == nil then
    party.raid = true
  end
  ready = true
  ns.RefreshKnown()
end

-- Whether a secure group frame now shows someone else (they can reshuffle in combat).
local function FrameMoved(button)
  local frameUnit = button.frame and FrameUnit(button.frame)
  -- unknown (secret) = not moved: nothing changes on a guess
  return frameUnit ~= nil and frameUnit ~= button.unit and ns.SameUnit(frameUnit, button.unit) == false
end

-- A dispel button: the icon of the first debuff it removes, in that debuff type's color.
-- Invisible (alpha 0) while there's nothing to remove: only in combat, when it can't be hidden.
local function DispelLooks(button)
  local unit, spell = button.unit, button.dispel
  local list = removable[unit] and removable[unit][spell]
  if not list or TooFar(unit) or not UnitIsConnected(unit) or UnitIsDeadOrGhost(unit) then
    button:SetAlpha(0)
    return
  end
  local debuff = list[1]
  local moved = FrameMoved(button)
  button.icon:SetTexture(debuff.icon or SpellIcon(spell.name) or ns.DEFAULT_ICON)
  button.icon:SetDesaturated(moved)
  if moved then
    button:SetAlpha(0.25)
    ns.SetFrameColor(button, ns.GREY)
  else
    button:SetAlpha(1)
    ns.SetFrameColor(button, ns.DebuffColor(debuff.type))
  end
  local _, noMana = IsUsable(spell.name)
  if not InRange(spell.name, unit) then
    button.icon:SetVertexColor(1, 0.3, 0.3)
  elseif noMana then
    button.icon:SetVertexColor(0.4, 0.4, 1)
  else
    button.icon:SetVertexColor(1, 1, 1)
  end
end

-- Colors only: allowed in combat.
local function UpdateLooks()
  for _, row in pairs(buttons) do
    for _, button in ipairs(row) do
      if button:IsShown() and button.res then
        -- a resurrection: dimmed while someone is already raising them, red when out of range
        local coming = ResComing(button.unit)
        local reachable = InRange(button.spell.name, button.unit)
        local _, noMana = IsUsable(button.spell.name)
        button.icon:SetDesaturated(coming)
        button:SetAlpha(coming and 0.4 or 1)
        ns.SetFrameColor(button, coming and ns.GREY or nil) -- nil = the theme's own border
        if not reachable then
          button.icon:SetVertexColor(1, 0.3, 0.3)
        elseif noMana then
          button.icon:SetVertexColor(0.4, 0.4, 1)
        else
          button.icon:SetVertexColor(1, 1, 1)
        end
      elseif button:IsShown() and button.dispel then
        DispelLooks(button)
      elseif button:IsShown() and button.family then
        local unit, spell = button.unit, button.spell
        local has = auras[unit] and Remaining(unit, button.family)
        local done = has and not EndsSoon(has)
        if button.family.blessing and not has and ns.db.party.allBlessings
          and (HasMyBlessing(unit) or (button.everyBlessing and MayHaveMyBlessing(unit))) then
          -- you blessed them in combat: the other choices are no longer needed (a blessing of unknown
          -- caster counts only in a row of every blessing, laid out while they had none)
          done = true
        end
        local _, noMana = IsUsable(spell.name)
        local reachable = UnitIsConnected(unit) and not UnitIsDeadOrGhost(unit) and InRange(spell.name, unit)
        -- secure group frames can reshuffle in combat: the frame may now show someone else
        local moved = FrameMoved(button)
        button.icon:SetDesaturated(done or moved or false)
        if TooFar(unit) then
          -- only in combat, when the button can't be hidden: invisible until they come back
          button:SetAlpha(0)
        elseif moved then
          button:SetAlpha(0.25)
          ns.SetFrameColor(button, ns.GREY)
        elseif done then
          button:SetAlpha(0.4)
          ns.SetFrameColor(button, ns.GREY)
        else
          button:SetAlpha(1)
          ns.SetFrameColor(button, nil) -- the theme's own border
        end
        if not reachable then
          button.icon:SetVertexColor(1, 0.3, 0.3)
        elseif noMana then
          button.icon:SetVertexColor(0.4, 0.4, 1)
        else
          button.icon:SetVertexColor(1, 1, 1)
        end
      end
    end
  end
end

-- Size of the buttons in a raid frame's corner, and how many fit in about a third of its width.
local function InsideFit(frame)
  local ok, width, height = pcall(frame.GetSize, frame)
  width, height = ok and width or 0, ok and height or 0
  local size = math.min(math.max(math.floor(height * 0.35), RAID_MIN_SIZE), RAID_MAX_SIZE)
  local fits = math.floor((width * RAID_WIDTH_SHARE + GAP) / (size + GAP))
  return size, math.max(math.min(fits, MAX_PER_UNIT), 1)
end

-- Where a unit's buttons go: beside the frame, on the side facing the middle of the screen
-- ("left"/"right"), or in a raid frame's top right corner ("corner", frames sit side by side).
local function SideOf(frame, raid)
  if raid then
    return "corner"
  end
  local frameX = (frame:GetCenter() or 0) * frame:GetEffectiveScale()
  local screenX = UIParent:GetCenter() * UIParent:GetEffectiveScale()
  return frameX < screenX and "right" or "left"
end

-- Puts region (a button or a combat icon) at the frame, or after the previous one in the row.
local function Place(region, previous, frame, side, size)
  region:SetSize(size, size)
  region:ClearAllPoints()
  if side == "corner" then
    if previous then
      region:SetPoint("RIGHT", previous, "LEFT", -1, 0)
    else
      region:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -1, -1)
    end
  elseif side == "right" then
    region:SetPoint("LEFT", previous or frame, "RIGHT", GAP, 0)
  else
    region:SetPoint("RIGHT", previous or frame, "LEFT", -GAP, 0)
  end
  region:SetFrameStrata(frame:GetFrameStrata())
  region:SetFrameLevel(frame:GetFrameLevel() + 10)
end

local function PlaceButton(row, slot, frame, side, size)
  Place(row[slot], slot > 1 and row[slot - 1] or nil, frame, side, size)
end

-- Combat icons ---------------------------------------------------------------------------------
-- In combat the game doesn't let addons add, show or move clickable buttons, yet that is when
-- dispels matter. So a debuff that shows up in combat gets a plain icon (ns.NewDispelIcon) in the
-- place its button would take: after the member's row in a party, in the raid frame's corner in a
-- raid (the holder hides the raid buttons in combat). A dispel button made before combat still
-- works and shows its debuff itself (DispelLooks), so it gets no icon. The icons hide when the
-- debuff goes and when combat ends, and are made only when first needed. Option dispel.combat.

local combatIcons = {} -- combatIcons[unit][slot]

local function GetCombatIcon(unit, slot)
  local row = combatIcons[unit]
  if not row then
    row = {}
    combatIcons[unit] = row
  end
  for index = #row + 1, slot do
    row[index] = ns.NewDispelIcon()
  end
  return row[slot]
end

-- The last shown button of the unit's row at this frame, which the icons follow. nil in a raid,
-- where the buttons are hidden with their holder.
local function RowEnd(unit, frame, raid)
  if raid then
    return nil
  end
  local last
  for _, button in ipairs(buttons[unit] or {}) do
    if button:IsShown() and button.frame == frame then
      last = button
    end
  end
  return last
end

-- Whether a dispel button made before combat shows this spell for the unit already.
local function HasDispelButton(unit, spell, frame, raid)
  if raid then
    return false
  end
  for _, button in ipairs(buttons[unit] or {}) do
    if button:IsShown() and button.dispel == spell and button.frame == frame and not FrameMoved(button) then
      return true
    end
  end
  return false
end

local function CombatIconLooks(icon, unit, spell, list)
  local debuff = list[1]
  local cast = ns.DispelSpellFor(spell) -- (a hidden debuff with several dispels: range and mana of your first)
  icon.icon:SetTexture(debuff.icon or SpellIcon(cast.name) or ns.DEFAULT_ICON)
  ns.SetFrameColor(icon, ns.DebuffColor(debuff.type))
  local _, noMana = IsUsable(cast.name)
  if not InRange(cast.name, unit) then
    icon.icon:SetVertexColor(1, 0.3, 0.3)
  elseif noMana then
    icon.icon:SetVertexColor(0.4, 0.4, 1)
  else
    icon.icon:SetVertexColor(1, 1, 1)
  end
  icon.count:SetText(#list > 1 and tostring(#list) or "")
end

-- Hides every combat icon, or with used (unit -> count) those past the ones in use.
local function HideCombatIcons(used)
  for unit, row in pairs(combatIcons) do
    for slot = (used and used[unit] or 0) + 1, #row do
      if row[slot]:IsShown() then
        row[slot]:Hide()
      end
    end
  end
end

-- In combat: an icon for each dispel a member needs now. Points are set only when something
-- changed, as with the buttons.
local function UpdateCombatIcons(units, raid)
  if not (InCombatLockdown() and ns.db.dispel.combat and DispelsOn()) then
    HideCombatIcons()
    return
  end
  local frames = FindFrames(units, raid)
  local spells = ns.DispelSpells()
  local used = {}
  for _, unit in ipairs(units) do
    local frame, list = frames[unit], removable[unit]
    if frame and list and next(list) and UnitIsConnected(unit) and not UnitIsDeadOrGhost(unit) and not TooFar(unit) then
      local size, limit = SIZE, MAX_PER_UNIT
      if raid then
        size, limit = InsideFit(frame)
      end
      local side = SideOf(frame, raid)
      local previous = RowEnd(unit, frame, raid)
      local count = 0
      local order = spells
      if list[ns.ANY_DISPEL] then
        -- debuffs hidden in the fight that one of several dispels removes: an icon after the others
        order = {}
        for index, spell in ipairs(spells) do
          order[index] = spell
        end
        order[#order + 1] = ns.ANY_DISPEL
      end
      for _, spell in ipairs(order) do
        if list[spell] and count < limit and not HasDispelButton(unit, spell, frame, raid) then
          count = count + 1
          local icon = GetCombatIcon(unit, count)
          icon.unit, icon.spell = unit, spell
          if not (icon:IsShown() and icon.frame == frame and icon.previous == previous and icon.size == size
            and icon.side == side) then
            icon.frame, icon.previous, icon.size, icon.side = frame, previous, size, side
            Place(icon, previous, frame, side, size)
            icon:Show()
          end
          ns.ApplyShape(icon, ns.IsRound())
          CombatIconLooks(icon, unit, spell, list[spell])
          previous = icon
        end
      end
      used[unit] = count
    end
  end
  HideCombatIcons(used)
end

-- Shown combat icons of a unit (for /codex buffs debug).
local function CombatIconCount(unit)
  local count = 0
  for _, icon in ipairs(combatIcons[unit] or {}) do
    if icon:IsShown() then
      count = count + 1
    end
  end
  return count
end

function ns.UpdateParty()
  if not (ns.db and ready) then
    return
  end
  dirty, sinceRefresh = false, 0
  local units, raid = GroupUnits()
  local inGroup = {}
  -- In a party every member is read each time. In a raid only those with new buffs, and every
  -- member now and then.
  if sinceFullScan >= RAID_FULL_SCAN_SECONDS then
    rescanAll, sinceFullScan = true, 0
  end
  for _, unit in ipairs(units) do
    inGroup[unit] = true
    if not UnitExists(unit) then
      auras[unit] = nil
      camps[unit] = nil
    elseif not raid or rescanAll or stale[unit] or not auras[unit] then
      ScanUnit(unit)
    end
  end
  for unit in pairs(removable) do
    if not inGroup[unit] or not UnitExists(unit) then
      removable[unit] = nil
    end
  end
  for unit in pairs(auras) do
    if not inGroup[unit] then
      auras[unit], fromMe[unit], camps[unit] = nil, nil, nil
    end
  end
  stale, rescanAll = {}, false
  if InCombatLockdown() then
    -- PLAYER_REGEN_ENABLED lays out again when combat ends
    UpdateLooks()
    UpdateCombatIcons(units, raid)
    return
  end
  HideCombatIcons()

  local party = ns.db.party
  local wantBuffs = party.enabled and (party.raid or not raid)
  local wantDispels = DispelsOn()
  local wantRes = ResOn()
  local show = IsInGroup() and (wantBuffs or wantDispels or wantRes)
  local frames = show and FindFrames(units, raid) or {}
  local needsOf, placeOf = {}, {}
  for _, unit in ipairs(units) do
    local needs = {}
    local frame = frames[unit]
    local size, limit = SIZE, MAX_PER_UNIT
    if frame and raid then
      size, limit = InsideFit(frame)
    end
    local reachable = frame and UnitIsConnected(unit) and not UnitIsDeadOrGhost(unit) and not TooFar(unit)
    if frame and wantRes and ns.NeedsRes(unit) and not TooFar(unit) then
      needs[1] = { res = true, spell = ns.ResSpell() }
    end
    if reachable and wantBuffs and auras[unit] then
      local families, extra = FamiliesFor(unit)
      for _, family in ipairs(families) do
        local remaining = Remaining(unit, family)
        if remaining == nil or (EndsSoon(remaining) and not extra[family]) then
          local spell, fellBack = ns.ChooseSpell(family)
          if spell and #needs < limit then
            needs[#needs + 1] = { family = family, spell = spell, fellBack = fellBack, extra = extra[family],
              everyBlessing = next(extra) ~= nil }
          end
        end
      end
    end
    if frame and wantDispels and reachable then
      local list = removable[unit] or {}
      for _, spell in ipairs(ns.DispelSpells()) do
        if list[spell] then
          needs[#needs + 1] = { dispel = spell, spell = spell }
        end
      end
    end
    if #needs > 0 then
      GetButton(unit, #needs) -- made here, in group order
      placeOf[unit] = { frame = frame, size = size, side = SideOf(frame, raid) }
    end
    needsOf[unit] = needs
  end
  -- Every row, also those of units no longer in the group (their buttons hide). Attributes and
  -- points are set only when something changed: unit, spell, frame, size or side.
  for unit, row in pairs(buttons) do
    local needs, place = needsOf[unit] or {}, placeOf[unit]
    for slot, button in ipairs(row) do
      local need = needs[slot]
      if need then
        button.family, button.fellBack, button.extra = need.family, need.fellBack, need.extra
        button.everyBlessing = need.everyBlessing
        button.dispel = need.dispel
        button.res = need.res
        ns.ApplyShape(button, ns.IsRound())
        if not (button:IsShown() and button.unit == unit and button.spell == need.spell and button.frame == place.frame
          and button.size == place.size and button.side == place.side) then
          button.unit, button.spell, button.frame = unit, need.spell, place.frame
          button.size, button.side = place.size, place.side
          button:SetAttribute("unit", unit)
          button:SetAttribute("spell", need.spell.name)
          button.icon:SetTexture(SpellIcon(need.spell.name) or ns.DEFAULT_ICON)
          PlaceButton(row, slot, place.frame, place.side, place.size)
          button:Show()
        end
      else
        button.family, button.frame, button.dispel, button.res = nil, nil, nil, nil
        if button:IsShown() then
          button:Hide()
        end
      end
    end
  end
  UpdateLooks()
end

function ns.PartyChanged()
  dirty = true
  ResetSearch()
  ns.RefreshPartyOptions()
  ns.ShareChanged() -- the other paladins hear of a new blessing choice (Share.lua)
end

-- Another paladin's choices arrived (Share.lua): lay out again, without a new frame search.
function ns.PartyDirty()
  dirty = true
  ns.RefreshPartyOptions()
end

local function IsGroupUnit(unit)
  return type(unit) == "string" and (unit == "player" or unit:find("^party%d$") or unit:find("^raid%d+$")) ~= nil
end

-- In a raid, buffs are read again only for members with UNIT_AURA. An event for "player" or
-- partyN marks that person's raidN too, from a map made once per roster change.
local raidOf = {}
local rosterSize

local function MapRaidUnits()
  raidOf = {}
  if not (IsInRaid and IsInRaid()) then
    return
  end
  local count = math.min(GetNumGroupMembers and GetNumGroupMembers() or 0, #RAID_UNITS)
  for _, unit in ipairs(PARTY_UNITS) do
    if UnitExists(unit) then
      for i = 1, count do
        if ns.SameUnit(RAID_UNITS[i], unit) == true then
          raidOf[unit] = RAID_UNITS[i]
          break
        end
      end
    end
  end
end

local function MarkStale(unit)
  stale[unit] = true
  local raidUnit = raidOf[unit]
  if raidUnit then
    stale[raidUnit] = true
  end
end

local function OnPartyEvent(_, event, unit)
  if not ns.db then
    return
  end
  if event == "UNIT_AURA" or event == "UNIT_CONNECTION" or event == "UNIT_FLAGS"
    or event == "INCOMING_RESURRECT_CHANGED" then
    if not IsGroupUnit(unit) then
      return
    end
    if event == "UNIT_AURA" then
      MarkStale(unit)
    end
  end
  if event == "SPELLS_CHANGED" then
    ns.RefreshKnown()
  end
  if event == "SPELLS_CHANGED" or event == "BAG_UPDATE_DELAYED" then
    ns.CheckReagents()
  end
  dirty = true
  if event == "GROUP_ROSTER_UPDATE" or event == "PLAYER_ENTERING_WORLD" or event == "PLAYER_REGEN_ENABLED" then
    rescanAll = true
  end
  if event == "GROUP_ROSTER_UPDATE" or event == "PLAYER_ENTERING_WORLD" then
    MapRaidUnits()
    -- In a raid the roster changes often (people move between groups): the slow frame search
    -- keeps its growing wait unless the raid got bigger or smaller.
    local size = GetNumGroupMembers and GetNumGroupMembers() or 0
    if event == "PLAYER_ENTERING_WORLD" or not (IsInRaid and IsInRaid()) or size ~= rosterSize then
      ResetSearch()
    end
    rosterSize = size
  end
  if event == "GROUP_ROSTER_UPDATE" then
    ns.RefreshPartyOptions()
  end
end

-- The party event frame. Made in Enable (Module.lua), never while the file loads.
function ns.CreatePartyEvents()
  local eventFrame = CreateFrame("Frame")
  for _, event in ipairs({
    "GROUP_ROSTER_UPDATE", "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED",
    "SPELLS_CHANGED",
    "BAG_UPDATE_DELAYED", "UNIT_AURA", "UNIT_CONNECTION", "UNIT_FLAGS", "INCOMING_RESURRECT_CHANGED",
  }) do
    pcall(eventFrame.RegisterEvent, eventFrame, event)
  end
  eventFrame:SetScript("OnEvent", OnPartyEvent)
  ns.partyEvents = eventFrame
end

-- Called from the main tick: refreshes after events, and every second for timers, range and
-- frames that moved. In combat only once a second, except with dispels: then right after events
-- (in a raid at most every half second), so a debuff gets its icon at once.
function ns.PartyTick(elapsed)
  sinceRefresh = sinceRefresh + elapsed
  sinceFullScan = sinceFullScan + elapsed
  local raid = IsInRaid and IsInRaid()
  local soon = not InCombatLockdown() or DispelsOn()
  if raid then
    soon = soon and sinceRefresh >= RAID_DIRTY_SECONDS
  end
  if (dirty and soon) or sinceRefresh >= REFRESH_SECONDS then
    ns.UpdateParty()
  end
end

-- /codex buffs debug: what the party buttons see, for bug reports.
function ns.PartyDebug()
  local function Say(text)
    print(ns.PREFIX .. text)
  end
  local function FrameName(frame)
    if not frame then
      return "none"
    end
    local ok, name = pcall(frame.GetName, frame)
    name = ok and name or "unnamed"
    local okSize, width, height = pcall(frame.GetSize, frame)
    if okSize and width then
      name = string.format("%s (%dx%d)", name, math.floor(width), math.floor(height))
    end
    return name
  end
  local party = ns.db.party
  Say(string.format("party buttons %s, in group %s, in combat %s",
    party.enabled and "on" or "off", tostring(IsInGroup()), tostring(InCombatLockdown())))
  local known = {}
  for _, family in ipairs(ns.GROUP_BUFFS) do
    if ns.KnowsFamily(family) then
      known[#known + 1] = family.key .. (ns.FamilyEnabled(family) and "" or " (off)")
    end
  end
  for _, family in ipairs(ns.KnownBlessings()) do
    known[#known + 1] = family.key
  end
  Say("buffs you can give: " .. (#known > 0 and table.concat(known, ", ") or "none"))
  local dispels = {}
  for _, spell in ipairs(ns.DispelSpells()) do
    dispels[#dispels + 1] = spell.name .. " (" .. table.concat(spell.typeList, ", ") .. ")"
  end
  Say(string.format("dispels you know: %s; party buttons %s, yours %s",
    #dispels > 0 and table.concat(dispels, ", ") or "none", ns.db.dispel.party and "on" or "off",
    ns.db.dispel.self and "on" or "off"))
  local selfShown, selfNames = ns.SelfDispelDebug()
  Say(string.format("on you: %s (%d buttons)", #selfNames > 0 and table.concat(selfNames, ", ") or "nothing to remove",
    selfShown))
  for i = 0, 4 do
    local frame = _G["FlareUI_Party" .. i]
    if frame then
      local ok, unit = pcall(frame.GetAttribute, frame, "unit")
      Say(string.format("FlareUI_Party%d: unit %s, visible %s", i, tostring(ok and unit), tostring(frame:IsVisible())))
    end
  end
  local units, raid = GroupUnits()
  local frames = FindFrames(units, raid)
  for _, unit in ipairs(units) do
    if UnitExists(unit) then
      local needs = {}
      for _, family in ipairs(FamiliesFor(unit)) do
        local remaining = auras[unit] and Remaining(unit, family)
        needs[#needs + 1] = family.key .. "=" .. (remaining == nil and "missing"
          or remaining == math.huge and "has" or string.format("%ds", math.floor(remaining)))
      end
      local shown = 0
      for _, button in ipairs(buttons[unit] or {}) do
        if button:IsShown() then
          shown = shown + 1
        end
      end
      local distance = Distance(unit)
      local debuffs = {}
      for spell, list in pairs(removable[unit] or {}) do
        for _, debuff in ipairs(list) do
          debuffs[#debuffs + 1] = (debuff.name or "hidden") .. " (" .. (debuff.type or "?") .. ", " .. spell.name .. ")"
        end
      end
      table.sort(debuffs)
      Say(string.format("%s %s: frame %s, buffs read %s, %s, blessing from you %s, to remove %s, buttons %d, "
        .. "combat icons %d, distance %s%s", unit, GetUnitName(unit, false) or "?", FrameName(frames[unit]),
        auras[unit] and "yes" or "no", #needs > 0 and table.concat(needs, " ") or "nothing to give",
        HasMyBlessing(unit) and "yes" or MayHaveMyBlessing(unit) and "unknown" or "no", #debuffs > 0 and table.concat(debuffs, ", ") or "nothing", shown,
        CombatIconCount(unit), distance and string.format("%d yd", math.floor(distance)) or "unknown",
        TooFar(unit) and " (too far)" or ""))
    end
  end
end
