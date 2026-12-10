local _, root = ...
-- Buff Tracker's ns, or Codex's codex.buffs (its `codex` field is Codex's ns): this file is the same in both
local inCodex = type(root.buffs) == "table" and root.buffs.codex == root
local ns = inCodex and root.buffs or root
local L = root.L

-- Items (2026-12-03, the user's request: "add usable items currently in players bag. Also add special conditions to
-- certain items like Arcane Censer in dungeons, Argent Dawn Commission for Plaguelands and certain dungeons").
--
-- The "Add a buff" list offers the usable items in your bags: picking one tracks the buff its use spell gives (the
-- game's own name for it), with the item attached, so a click on the icon uses it. Food, drink and bandages are left
-- out (their spell is the eating, not a buff), weapon oils and stones too (the weapon entries track those), and
-- so are items you wear, except the ones in ns.ITEM_RULES.
--
-- ns.ITEM_RULES: items with rules of their own, by item ID (IDs, spells and enchants from Forever's ItemSparse /
-- ItemEffect / SpellEffect tables on wago.tools, build 1.60.1; the user asked for all of them on 2026-12-03):
--   aura   = the spell ID of the buff the item gives (its name comes from the game, so every language works)
--   kind   = how the entry's state is read (`ns.ItemEntryState`; nil = the buff by name, as any tracked buff):
--            "worn"  = on while the item is equipped (Argent Dawn Commission, Lichbane)
--            "stock" = on while you carry some (battleground rations and bandages: "use these here")
--            "aura"  = on while the buff with exactly that spell ID is (two Well Fed foods; Forever names the
--                      Swiftness flask's buff "Flask of Natural Accuracy" too). Its entry is named after the item.
--   wear   = true: a worn item takes a trinket's place: worn where its rules say no it shows "remove", and the click
--            puts back the item it replaced (`ns.db.swapBack[itemID] = { slot, item }`, PLAYER_EQUIPMENT_CHANGED).
--   weapon / enchant = a weapon coating: a weapon slot entry (16) that counts only that enchant
--            (GetWeaponEnchantInfo's enchant ID; SpellItemEnchantment IDs from the item spell's effect 54).
--   mode   = the entry's mode (default "missing"; "active" for stock: shown while you have some)
--   places / zones = the entry's own rules when it is added (Conditions.lua: places false = hidden there; zones =
--            only there, "m<uiMapID>" outdoors or "i<instance map ID>", with an English name for when the game
--            can't name it).
-- The Natural flasks' bonus works in Mount Hyjal, Hyjal Summit and the Barrow Deeps (the flasks' own spell text,
-- Forever's Spell table, build 1.60.1.71346; the two raids' instance IDs from its Map table, opened 2026-12-09).

local SCOURGE = { -- the Scourge's lands and dungeons (Naxxramas: Forever has a raid, 533, and a five-player one, 2921)
  m1423 = "Eastern Plaguelands", m1422 = "Western Plaguelands",
  i329 = "Stratholme", i289 = "Scholomance", i533 = "Naxxramas", i2921 = "Naxxramas",
}
local NAXXRAMAS = { i533 = "Naxxramas", i2921 = "Naxxramas" }
local HYJAL = { m2482 = "Mount Hyjal" }
local HYJAL_FLASK = { m2482 = "Mount Hyjal", i2981 = "Hyjal Summit", i3052 = "The Barrow Deeps" }
local DUNGEONS_ONLY = { world = false, rest = false, raid = false, pvp = false }
local PVP_ONLY = { world = false, rest = false, dungeon = false, raid = false }

ns.ITEM_RULES = {
  -- worn against the Scourge
  [12846] = { aura = 17670, kind = "worn", wear = true, zones = SCOURGE }, -- Argent Dawn Commission
  [275347] = { kind = "worn", wear = true, zones = SCOURGE }, -- Lichbane (stuns undead)
  [20620] = { aura = 24833, zones = SCOURGE }, -- Holy Mightstone
  [23122] = { aura = 28891, weapon = 16, enchant = 2684, zones = SCOURGE }, -- Consecrated Sharpening Stone
  [23123] = { aura = 28898, weapon = 16, enchant = 2685, zones = SCOURGE }, -- Blessed Wizard Oil
  -- Motes of Unstable Magic in dungeons
  [275730] = { aura = 1297774, places = DUNGEONS_ONLY }, -- Arcane Censer
  [281371] = { aura = 1297774, places = DUNGEONS_ONLY }, -- Elemental Attractor
  -- Forever's flasks: their extra bonus only in Mount Hyjal, Hyjal Summit and the Barrow Deeps
  [274273] = { aura = 1293740, kind = "aura", zones = HYJAL_FLASK }, -- Flask of Natural Accuracy
  [274274] = { aura = 1293741, kind = "aura", zones = HYJAL_FLASK }, -- Flask of Natural Aggression
  [274275] = { aura = 1293742, kind = "aura", zones = HYJAL_FLASK }, -- Flask of Natural Precision
  [274276] = { aura = 1293743, kind = "aura", zones = HYJAL_FLASK }, -- Flask of Natural Swiftness
  -- zone foods and toys
  [733] = { aura = 1248688, kind = "aura", zones = { m1436 = "Westfall" } }, -- Westfall Stew (faster in Westfall)
  [267341] = { aura = 1294007, kind = "aura", zones = HYJAL }, -- Sweetpaw Jam (faster in Mount Hyjal)
  [269902] = { aura = 1286814, zones = { m1443 = "Desolace" } }, -- Hoof-Shaped Foot Pedal (lasts in Desolace)
}
-- Seal of the Dawn (each tier and role its own item and spell, one name): only inside Naxxramas
for _, id in ipairs({ 236354, 236355, 236356, 236357, 236382, 236383, 236384, 236385, 236393, 236394, 236395, 236396 }) do
  ns.ITEM_RULES[id] = { aura = 1219539, zones = NAXXRAMAS }
end
-- battleground supplies, usable only there: shown while you carry some, in that battleground
local function Stock(ids, rule)
  for _, id in ipairs(ids) do
    ns.ITEM_RULES[id] = { kind = "stock", mode = "active", zones = rule.zones, places = rule.places }
  end
end
Stock({ 20062, 20063, 20064, 20065, 20066, 20067, 20222, 20223, 20224, 20225, 20226, 20227, 20232, 20234, 20235,
  20237, 20243, 20244 }, { zones = { i529 = "Arathi Basin" } })
Stock({ 19060, 19061, 19062, 19066, 19067, 19068 }, { zones = { i489 = "Warsong Gulch" } })
Stock({ 272053, 272054, 272055, 272056, 272057, 272058 }, { zones = { i2997 = "Darkspear Islands" } })
Stock({ 17348, 17349, 17351, 17352, 18606, 18607 }, { places = PVP_ONLY }) -- draughts, battle standards: any battleground

ns.TRINKET_SLOTS = { 13, 14 }

local function SpellName(id)
  if C_Spell and C_Spell.GetSpellName then
    local ok, name = pcall(C_Spell.GetSpellName, id)
    if ok and type(name) == "string" then
      return name
    end
  end
  if GetSpellInfo then
    local ok, name = pcall(GetSpellInfo, id)
    if ok and type(name) == "string" then
      return name
    end
  end
end

local function ItemSpell(id)
  local get = (C_Item and C_Item.GetItemSpell) or GetItemSpell
  if not get then
    return nil
  end
  local ok, name = pcall(get, id)
  return ok and type(name) == "string" and name or nil
end

local function ItemClass(id)
  local instant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
  if not instant then
    return nil
  end
  local ok, _, _, _, _, _, classID, subclassID = pcall(instant, id)
  if ok then
    return classID, subclassID
  end
end

local function Worn(id)
  local equipped = (C_Item and C_Item.IsEquippedItem) or IsEquippedItem
  if equipped then
    local ok, on = pcall(equipped, id)
    if ok and on == true then
      return true
    end
  end
  for _, slot in ipairs(ns.TRINKET_SLOTS) do
    if GetInventoryItemID and GetInventoryItemID("player", slot) == id then
      return true
    end
  end
  return false
end
ns.ItemWorn = Worn

-- The buff an item gives: its rule's aura, else its use spell. nil when the game doesn't know yet.
-- (stock, exact-aura and worn-without-aura entries are named after the item)
function ns.ItemBuff(id)
  local rule = ns.ITEM_RULES[id]
  if rule and rule.kind and (rule.kind ~= "worn" or not rule.aura) then
    return ns.ItemName(id)
  end
  if rule and rule.aura then
    return SpellName(rule.aura)
  end
  return ItemSpell(id)
end

-- Left out (Forever's Item table, ClassID / SubclassID): food and drink (consumable 5) and bandages (7), whose spell
-- is the eating or the healing; oils, poisons and sharpening stones (8): weapon enchants, tracked by the weapon
-- entries; recipes (9); companion pets and mounts (miscellaneous 2 and 5).
local SKIP = { [0] = { [5] = true, [7] = true, [8] = true }, [15] = { [2] = true, [5] = true } }
local function Skipped(id)
  local classID, subclassID = ItemClass(id)
  if classID == 9 then
    return true
  end
  return classID ~= nil and SKIP[classID] ~= nil and SKIP[classID][subclassID] == true
end

-- The items the "Add a buff" list offers: { id, name, buff, icon, rule }, items with rules first, then by name.
-- Items with rules count while you carry or wear them; others are the usable bag items (Core.lua ns.BagItems).
function ns.ItemChoices()
  local out, seen = {}, {}
  local function Add(id, name)
    if seen[id] then
      return
    end
    seen[id] = true
    local buff = ns.ItemBuff(id)
    if not buff then
      return
    end
    out[#out + 1] = {
      id = id, name = name or ns.ItemName(id) or buff, buff = buff, icon = ns.ItemIcon(id), rule = ns.ITEM_RULES[id],
    }
  end
  local ids = {}
  for id in pairs(ns.ITEM_RULES) do
    ids[#ids + 1] = id
  end
  table.sort(ids)
  for _, id in ipairs(ids) do
    if (ns.ItemCount and ns.ItemCount(id) or 0) > 0 or Worn(id) then
      Add(id)
    end
  end
  for _, item in ipairs(ns.BagItems()) do
    if not Skipped(item.id) then
      Add(item.id, item.name)
    end
  end
  return out
end

-- An item rule's conditions, as a fresh set (Conditions.lua's shape).
function ns.RuleConditions(rule)
  local conditions = ns.CopyConditions(nil)
  for key, value in pairs(rule.places or {}) do
    conditions.places[key] = value
  end
  if rule.zones then
    conditions.zones = {}
    for key, name in pairs(rule.zones) do
      conditions.zones[key] = name
    end
  end
  return conditions
end

-- Tracks the buff an item gives, with the item attached (and its rules, when it has some). Returns the entry, or
-- nil and the reason.
function ns.AddItem(id)
  local buff = ns.ItemBuff(id)
  if not buff then
    return nil, L["the game hasn't sent this item's details yet. Try again in a moment."]
  end
  if ns.IsTracked(buff) then
    return nil, L["%s is already tracked."]:format(buff)
  end
  local rule = ns.ITEM_RULES[id]
  local entry = { name = buff, icon = ns.ItemIcon(id), mode = rule and rule.mode or "missing", item = id }
  if rule then
    entry.wear = rule.wear or nil
    entry.kind = rule.kind
    entry.aura = rule.kind == "aura" and rule.aura or nil
    entry.slot = rule.weapon
    entry.enchant = rule.enchant
    if rule.places or rule.zones then
      entry.conditions = ns.RuleConditions(rule)
    end
  end
  table.insert(ns.db.tracked, entry)
  ns.Changed()
  return entry
end

-- The state of an entry with a `kind` (Core.lua ns.Scan): active, count, expires; nil = can't tell now.
function ns.ItemEntryState(entry, buffs, complete)
  if entry.kind == "worn" then
    return Worn(entry.item), 0, 0
  elseif entry.kind == "stock" then
    local count = ns.ItemCount and ns.ItemCount(entry.item) or 0
    return count > 0, count, 0
  elseif entry.kind == "flask" or entry.kind == "food" then
    return ns.ConsumableState(entry.kind, buffs, complete)
  elseif entry.kind == "aura" then
    local unread = false
    for _, buff in ipairs(buffs or {}) do
      if buff.spellId == entry.aura then
        return true, buff.count or 0, buff.expires or 0
      end
      unread = unread or buff.spellId == nil
    end
    if complete and not unread then
      return false, 0, 0
    end
  end
  return nil
end

-- Raid buffs ---------------------------------------------------------------------------------------------------
-- (2026-12-10: WoW Forever's raids opened on 2026-12-09.) "Add raid buffs" (the options page, /btrack raid,
-- /codex buffs raid) tracks, each shown only inside the raids, by instance map ID (Forever's Map table, build
-- 1.60.1.71346: Onyxia's Lair 249, Hyjal Summit 2981, The Barrow Deeps 3052):
--   - a flask or elixir and a food buff (entries of kind "flask" / "food": on while any buff of Group.lua's
--     ns.FLASK_SPELLS / ns.FOOD_SPELLS is, by spell ID; their saved names are the English keys of ns.KIND_KEYS,
--     shown as ns.KIND_LABELS), in all three raids;
--   - Fire Protection in Onyxia's Lair (Greater Fire Protection Potion 13457 gives spell 17543, Fire Protection
--     Potion 6049 gives 7233, both named "Fire Protection": tracked by the game's name for 17543, so either potion
--     counts, and a click uses the one you carry, Core.lua's ItemFor);
--   - Fire Resistance Aura (19891) in Onyxia's Lair, for paladins who know it.
-- (IDs: Forever's ItemSparse / ItemXItemEffect / ItemEffect / SpellName tables on wago.tools, build 1.60.1.71346.)
-- A raid entry already tracked is left as it is; a flask or food entry with zones gets the raids it lacks.
local ONYXIA = { i249 = "Onyxia's Lair" }
ns.RAID_ZONES = { i249 = "Onyxia's Lair", i2981 = "Hyjal Summit", i3052 = "The Barrow Deeps" }
ns.KIND_KEYS = { flask = "Flask or elixir", food = "Food buff" }
ns.KIND_LABELS = { flask = L["Flask or elixir"], food = L["Food buff"] }
local KIND_ICONS = { flask = { item = 13510, path = "Interface\\Icons\\INV_Potion_62" }, -- Flask of the Titans
  food = { spell = 19705, path = "Interface\\Icons\\Spell_Misc_Food" } } -- Well Fed
ns.RAID_LIST = {
  { kind = "flask", zones = ns.RAID_ZONES },
  { kind = "food", zones = ns.RAID_ZONES },
  { spell = 17543, zones = ONYXIA }, -- Fire Protection
  { spell = 19891, known = true, zones = ONYXIA }, -- Fire Resistance Aura
}

local function SpellIcon(id)
  if C_Spell and C_Spell.GetSpellTexture then
    local ok, icon = pcall(C_Spell.GetSpellTexture, id)
    if ok and icon then
      return icon
    end
  end
  if GetSpellTexture then
    local ok, icon = pcall(GetSpellTexture, id)
    if ok and icon then
      return icon
    end
  end
end

local function KindIcon(kind)
  local art = KIND_ICONS[kind]
  return (art.item and ns.ItemIcon(art.item)) or (art.spell and SpellIcon(art.spell)) or art.path
end
ns.KindIcon = KindIcon

-- The raid list's items with their name now: { item = RAID_LIST row, name }, nil names left out (the game hasn't
-- named the spell yet) and paladin auras only when known.
local function RaidRows()
  local rows = {}
  for _, item in ipairs(ns.RAID_LIST) do
    local name = item.kind and ns.KIND_KEYS[item.kind] or SpellName(item.spell)
    if name and not (item.known and not (ns.KnowsSpell and ns.KnowsSpell(name))) then
      rows[#rows + 1] = { item = item, name = name }
    end
  end
  return rows
end

-- The raid list's buffs not tracked yet, as shown names (for the button's tooltip and whether it can add any).
function ns.RaidBuffsToAdd()
  local names = {}
  for _, row in ipairs(RaidRows()) do
    if not ns.IsTracked(row.name) then
      names[#names + 1] = row.item.kind and ns.KIND_LABELS[row.item.kind] or row.name
    end
  end
  return names
end

-- Fire Protection in the client's language (the English name only if the game can't name it).
function ns.RaidFireName()
  local name = SpellName(17543)
  return type(name) == "string" and name ~= "" and name or "Fire Protection"
end

-- The raids' names (the game's, else the English ones), sorted.
function ns.RaidNames()
  return ns.ZoneNames(ns.RAID_ZONES)
end

-- Adds the raid list's buffs you don't track yet. Returns the shown names of those added.
function ns.AddRaidList()
  local added = {}
  for _, row in ipairs(RaidRows()) do
    local existing = ns.FindTracked(row.name)
    if existing then
      local zones = existing.kind and ns.KIND_KEYS[existing.kind] and existing.conditions and existing.conditions.zones
      if type(zones) == "table" and next(zones) then
        for key, name in pairs(row.item.zones) do
          zones[key] = zones[key] or name
        end
      end
    else
      local entry
      if row.item.kind then
        entry = { name = row.name, icon = KindIcon(row.item.kind), mode = "missing", kind = row.item.kind }
        table.insert(ns.db.tracked, entry)
      else
        entry = ns.AddBuff(tostring(row.item.spell))
      end
      if entry then
        entry.conditions = ns.RuleConditions({ zones = row.item.zones })
        added[#added + 1] = ns.EntryName(entry)
      end
    end
  end
  ns.Changed()
  if #added > 0 then
    print(ns.PREFIX .. L["added %s."]:format(table.concat(added, ", ")))
  else
    print(ns.PREFIX .. L["nothing to add: you already track the raid buffs."])
  end
  return added
end

-- What a worn item replaced: { slot, item } or nil.
function ns.SwapBack(entry)
  local swap = entry and entry.item and type(ns.db.swapBack) == "table" and ns.db.swapBack[entry.item]
  if type(swap) == "table" and swap.slot and swap.item then
    return swap
  end
end

-- Remembers what an item with a wear rule replaced, from the trinket slots before and after a change.
local wornBefore = {}
local function NoteSlots()
  for _, slot in ipairs(ns.TRINKET_SLOTS) do
    wornBefore[slot] = GetInventoryItemID and GetInventoryItemID("player", slot) or nil
  end
end

function ns.EquipmentChanged(slot)
  if wornBefore[slot] == nil and next(wornBefore) == nil then
    NoteSlots()
    return
  end
  local now = GetInventoryItemID and GetInventoryItemID("player", slot) or nil
  local before = wornBefore[slot]
  local rule = now and ns.ITEM_RULES[now]
  if rule and rule.wear and before and before ~= now and not (ns.ITEM_RULES[before] and ns.ITEM_RULES[before].wear) then
    ns.db.swapBack = ns.db.swapBack or {}
    ns.db.swapBack[now] = { slot = slot, item = before }
  end
  wornBefore[slot] = now
end
ns.NoteSlots = NoteSlots

-- Events for the host to register (Buff Tracker's Events.lua, Codex's Module.lua once the module is on).
ns.ITEM_EVENTS = { "PLAYER_ENTERING_WORLD", "PLAYER_EQUIPMENT_CHANGED" }

function ns.ItemEvent(event, slot)
  if not ns.db then
    return
  end
  if event == "PLAYER_ENTERING_WORLD" then
    NoteSlots()
  elseif event == "PLAYER_EQUIPMENT_CHANGED" and (slot == 13 or slot == 14) then
    ns.EquipmentChanged(slot)
  end
end
