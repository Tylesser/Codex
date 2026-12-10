local addonName, ns = ...
local L = ns.L

-- "Drops from" in item tooltips (2026-12-03): what players' Tylesser - Collector files saw drop the item, from
-- Tylesser - Data (load on demand, if installed; its one global TylesserData). One line at the end of item tooltips:
-- "Drops from: Defias Pillager (12%), Defias Looter (3%), Fishing in Westfall (1%)", the three likeliest sources
-- that were looted at least the chosen number of times. Kinds (TylesserData.lua API.Drops): "npc" (name from
-- API.NPC), "object" (chests, nodes: API.Object), "fishing" (id = uiMapID: the zone from C_Map.GetMapInfo), "item"
-- (containers you open: the item's name from the game), "encounter" (2026-12-10, the raids opened: a boss's loot from
-- the game's boss banner, Collector 1.6.0; the boss as recorded, its raid or dungeon from the game by map ID with
-- GetRealZoneText, the chance per kill: "Onyxia (Onyxia's Lair, 12%)"; the boss's own creature line, its corpse loot,
-- is left out then). API.Drops scans every loot record, so each item's line is
-- worked out once per session (D.cache). The post call is added only while the toggle is on and Tylesser - Data is
-- installed; the data is loaded the first time an item tooltip shows, never in a fight.

local Q = ns.qol
local KEY = "dropTooltips"
local D = {}
Q.drops = D

D.TOP = 3
D.MINIMUMS = {}
for _, count in ipairs({ 1, 3, 5, 10, 20, 50 }) do
  D.MINIMUMS[#D.MINIMUMS + 1] = { count, tostring(count) }
end
D.COLOR = { 0.62, 0.72, 0.84 }

local cache = {} -- [itemID] = line text, or false (nothing to show)
D.cache = cache

local function Readable(value)
  return value ~= nil and (not canaccessvalue or canaccessvalue(value))
end

local function InCombat()
  return InCombatLockdown and InCombatLockdown() or false
end

-- Is Tylesser - Data there (loaded, or loadable on demand)?
function D.Installed()
  if type(TylesserData) == "table" then
    return true
  end
  local addons = C_AddOns
  if addons and addons.DoesAddOnExist then
    local ok, exists = pcall(addons.DoesAddOnExist, "TylesserData")
    return ok and exists == true
  end
  return false
end

-- The TylesserData API, loading it the first time (out of combat), or nil.
local tried
function D.Data()
  if type(TylesserData) == "table" and type(TylesserData.Drops) == "function" then
    return TylesserData
  end
  if tried or InCombat() then
    return nil
  end
  tried = true
  local load = C_AddOns and C_AddOns.LoadAddOn or LoadAddOn
  if load then
    pcall(load, "TylesserData")
  end
  if type(TylesserData) == "table" and type(TylesserData.Drops) == "function" then
    return TylesserData
  end
  return nil
end

local function Str(value)
  return type(value) == "string" and Readable(value) and value ~= "" and value or nil
end

-- fn(...)'s first result, or nil when it fails
local function Ask(fn, ...)
  if type(fn) ~= "function" then
    return nil
  end
  local ok, value = pcall(fn, ...)
  return ok and value or nil
end

-- A source's name: the creature / object as recorded, the zone for fishing, the container item from the game.
function D.SourceName(data, kind, id)
  if kind == "npc" and data.NPC then
    local npc = data.NPC(id)
    return type(npc) == "table" and Str(npc.name) or nil
  elseif kind == "object" and data.Object then
    local object = data.Object(id)
    return type(object) == "table" and Str(object.name) or nil
  elseif kind == "fishing" then
    local info = C_Map and Ask(C_Map.GetMapInfo, id)
    local zone = type(info) == "table" and Str(info.name)
    return zone and L["Fishing in %s"]:format(zone) or nil
  elseif kind == "item" then
    local name = C_Item and Ask(C_Item.GetItemNameByID, id)
    return Str(name)
  elseif kind == "encounter" and data.Encounter then
    local encounter = data.Encounter(id)
    return type(encounter) == "table" and Str(encounter.name) or nil, D.PlaceName(data, encounter)
  end
  return nil
end

-- An encounter's raid or dungeon: the game's own name for its map (the client's language), else the recorded one.
function D.PlaceName(data, encounter)
  local instanceID = type(encounter) == "table" and tonumber(encounter.instance)
  if not instanceID then
    return nil
  end
  local name = GetRealZoneText and Str(Ask(GetRealZoneText, instanceID))
  if name then
    return name
  end
  local instance = data.Instance and data.Instance(instanceID)
  return type(instance) == "table" and Str(instance.name) or nil
end

local function Percent(chance)
  local percent = math.floor((tonumber(chance) or 0) * 100 + 0.5)
  if percent < 1 then
    return "<1%"
  end
  return ("%d%%"):format(percent)
end

-- The line for an item, or nil (no data, no source seen often enough, Tylesser - Data not loaded yet).
function D.Line(itemID)
  local known = cache[itemID]
  if known ~= nil then
    return known or nil
  end
  local data = D.Data()
  if not data then
    return nil -- (not cached: it may load later)
  end
  local ok, list = pcall(data.Drops, itemID)
  list = ok and type(list) == "table" and list or {}
  local minimum = tonumber(Q.DB().dropTooltipsMin) or 5
  -- a boss's creature whose encounter is in the list too: its corpse loot is the same drop
  local bosses = {}
  for _, source in ipairs(list) do
    if source.kind == "encounter" then
      bosses[source.id] = true
    end
  end
  local parts = {}
  for _, source in ipairs(list) do
    local npc = source.kind == "npc" and next(bosses) and data.NPC and data.NPC(source.id)
    local sameBoss = type(npc) == "table" and npc.encounter and bosses[npc.encounter]
    if not sameBoss and (tonumber(source.opened) or 0) >= minimum then
      local name, place = D.SourceName(data, source.kind, source.id)
      if name and place then
        parts[#parts + 1] = ("%s (%s, %s)"):format(name, place, Percent(source.chance))
      elseif name then
        parts[#parts + 1] = ("%s (%s)"):format(name, Percent(source.chance))
        if #parts >= D.TOP then
          break
        end
      end
    end
  end
  local line = #parts > 0 and L["Drops from: %s"]:format(table.concat(parts, ", ")) or false
  cache[itemID] = line
  return line or nil
end

function D.ClearCache()
  for key in pairs(cache) do
    cache[key] = nil
  end
end

local added = setmetatable({}, { __mode = "k" }) -- tooltip -> item ID whose line it has
local hookedTips = setmetatable({}, { __mode = "k" })

local function ItemOf(tooltip, data)
  local id = type(data) == "table" and data.id
  if type(id) == "number" and Readable(id) then
    return id
  end
  if tooltip.GetItem then
    local ok, _, link = pcall(tooltip.GetItem, tooltip)
    if ok and type(link) == "string" and Readable(link) then
      return tonumber(link:match("item:(%d+)"))
    end
  end
  return nil
end

function D.OnItem(tooltip, data)
  if not Q.On(KEY) or type(tooltip) ~= "table" or not tooltip.AddLine then
    return
  end
  local id = ItemOf(tooltip, data)
  if not id or added[tooltip] == id then
    return
  end
  local line = D.Line(id)
  if not line then
    return
  end
  if not hookedTips[tooltip] and tooltip.HookScript then
    hookedTips[tooltip] = true
    tooltip:HookScript("OnTooltipCleared", function(self)
      added[self] = nil
    end)
  end
  added[tooltip] = id
  tooltip:AddLine(line, D.COLOR[1], D.COLOR[2], D.COLOR[3], true)
  if tooltip.Show and tooltip.IsShown and tooltip:IsShown() then
    tooltip:Show() -- resize
  end
end

local hooked
function D.Hook()
  if hooked or not D.Installed() then
    return
  end
  if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
    hooked = true
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tooltip, data)
      local ok, err = pcall(D.OnItem, tooltip, data)
      if not ok then
        geterrorhandler()(err)
      end
    end)
  end
end

Q.AddToggle({
  key = KEY,
  name = L["Drop sources in tooltips"],
  desc = L["Item tooltips name the three likeliest creatures, bosses (with their raid or dungeon), chests or fishing waters that drop the item, with the chance, from what players recorded with Tylesser - Collector. Needs Tylesser - Data."],
  default = true,
  order = 32,
  Enable = function()
    if Q.On(KEY) then
      D.Hook()
    end
  end,
  Changed = function(on)
    if on then
      D.Hook()
    end
  end,
  options = {
    { key = "dropTooltipsMin", kind = "stepper", name = L["Looted at least"], default = 5, values = D.MINIMUMS,
      Changed = D.ClearCache },
    { key = "dropTooltipsNote", kind = "custom", Build = function(body, last, sub)
      sub.note = ns.UI.Text(body, "body", 11, "muted")
      sub.note:SetPoint("TOPLEFT", last, "BOTTOMLEFT", 0, -6)
      sub.note:SetPoint("RIGHT", 0, 0)
      sub.note:SetJustifyH("LEFT")
      return sub.note
    end, Refresh = function(sub)
      sub.note:SetText(D.Installed() and "" or L["Tylesser - Data is not installed: install it to see where items drop."])
    end },
  },
})
