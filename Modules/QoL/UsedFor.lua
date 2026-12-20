local addonName, ns = ...
local L = ns.L

-- "Used for" in item tooltips (2026-12-20, the user's "do all" of the competitor ideas: Keep or Toss): what an item
-- is still good for, from data Codex already has, as one line at the end of item tooltips:
--   Used for: 3 of your recipes, 1 of your alts' recipes, 1 writ, 2 crates, 1 quest
-- Shift lists the names under it (the recipes with the alt that knows them, the writs and crates with "(in your
-- bags)" when you carry one, the quests). Sources, each one optional (an option each, and skipped while its module is
-- off):
--   recipes  Professions' recipe records (CodexDB.professions.characters[key].recipes[product] = { { name, reagents =
--            { { itemID, alternatives } } } }, every character's own profession window), indexed by reagent; rebuilt
--            when a character's profession scan time changes (char.profs)
--   writs    Commerce's Forever writs (C.WRITS[writ] = { wanted item, count, ... }) and the Waylaid Crates it fills
--            (C.CRATE_ITEMS[crate] = { level, category } -> C.CRATE_CONTENTS[category][level]); bag counts from
--            C.BagCounts(), read again after BAG_UPDATE_DELAYED
--   quests   ns.qol.QuestsForItem (Quests.lua: the quest log's objectives, a quest's usable item); only while Quest
--            info in tooltips is off or idle (Questie), since that toggle already lists the quests under the item
-- Names come from the game (writ and crate items by ID) or from the records (recipe names as the profession window
-- gave them). The item post call is added only while the toggle is on; shopping (compare) tooltips are skipped.

local Q = ns.qol
local KEY = "usedForTooltips"
local U = {}
Q.usedFor = U

U.COLOR = { 0.55, 0.85, 0.75 }
U.NAMES_COLOR = { 0.85, 0.85, 0.85 }
U.MAX_NAMES = 6 -- per kind under Shift

local function Readable(value)
  return value ~= nil and (not canaccessvalue or canaccessvalue(value))
end

local function Running(id)
  local module = ns.modules and ns.modules[id]
  return module and module.running and true or false
end

local function ItemName(itemID)
  local item = C_Item
  if item and item.GetItemNameByID then
    local ok, name = pcall(item.GetItemNameByID, itemID)
    if ok and Readable(name) and type(name) == "string" and name ~= "" then
      return name
    end
    if item.RequestLoadItemDataByID then
      pcall(item.RequestLoadItemDataByID, itemID)
    end
  end
  return nil
end

-- Recipes -------------------------------------------------------------------------------------------------------

local recipeIndex, recipeSignature = {}, nil

-- Changes whenever a character's recipes are scanned again (P.RememberRecipes stamps char.profs) or one is added.
local function Signature(characters)
  local parts = 0
  local stamp = 0
  for key, char in pairs(characters) do
    parts = parts + 1
    for _, at in pairs(type(char) == "table" and char.profs or {}) do
      stamp = stamp + (tonumber(at) or 0)
    end
  end
  return parts .. ":" .. stamp
end

-- { [reagent itemID] = { { name, key, mine }, ... } } over every character's recipes.
function U.RecipeIndex()
  local P = ns.professions
  local db = P and P.DB and P.DB()
  if not (db and type(db.characters) == "table") then
    return {}
  end
  local signature = Signature(db.characters)
  if signature == recipeSignature then
    return recipeIndex
  end
  recipeSignature = signature
  recipeIndex = {}
  local mine = P.PlayerKey and P.PlayerKey()
  for key, char in pairs(db.characters) do
    for _, list in pairs(type(char) == "table" and char.recipes or {}) do
      for _, record in ipairs(list) do
        for _, reagent in ipairs(record.reagents or {}) do
          local ids = reagent.alternatives or { reagent.itemID }
          for _, id in ipairs(ids) do
            if id then
              recipeIndex[id] = recipeIndex[id] or {}
              table.insert(recipeIndex[id], { name = record.name, key = key, mine = key == mine,
                who = ns.CharacterDisplayName and ns.CharacterDisplayName(char, key) or key })
            end
          end
        end
      end
    end
  end
  return recipeIndex
end

-- The recipes using an item: mine = { name, ... }, alts = { { name, who }, ... } (a recipe this character knows is
-- never listed again for an alt), sorted by name.
function U.Recipes(itemID)
  local list = U.RecipeIndex()[itemID]
  if not list then
    return nil
  end
  local mine, alts, seenMine, seenAlt = {}, {}, {}, {}
  for _, entry in ipairs(list) do
    if entry.mine and entry.name and not seenMine[entry.name] then
      seenMine[entry.name] = true
      mine[#mine + 1] = entry.name
    end
  end
  for _, entry in ipairs(list) do
    if not entry.mine and entry.name and not seenMine[entry.name] and not seenAlt[entry.name] then
      seenAlt[entry.name] = true
      alts[#alts + 1] = { name = entry.name, who = entry.who }
    end
  end
  table.sort(mine)
  table.sort(alts, function(a, b)
    return a.name < b.name
  end)
  if not mine[1] and not alts[1] then
    return nil
  end
  return { mine = mine, alts = alts }
end

-- Commerce Authority --------------------------------------------------------------------------------------------

local writIndex, crateIndex
local bagCounts, bagWatch

local function BuildCommerce()
  local C = ns.commerce
  writIndex, crateIndex = {}, {}
  if not C then
    return
  end
  local first, last = C.FOREVER_WRIT_FIRST or 0, C.FOREVER_WRIT_LAST or 0
  for writID, writ in pairs(C.WRITS or {}) do
    if writID >= first and writID <= last and writ[1] then
      writIndex[writ[1]] = writIndex[writ[1]] or {}
      table.insert(writIndex[writ[1]], writID)
    end
  end
  for crateID, kind in pairs(C.CRATE_ITEMS or {}) do
    local byLevel = C.CRATE_CONTENTS and C.CRATE_CONTENTS[kind[2]]
    for _, fill in ipairs(byLevel and byLevel[kind[1]] or {}) do
      crateIndex[fill[1]] = crateIndex[fill[1]] or {}
      table.insert(crateIndex[fill[1]], { crate = crateID, count = fill[2] })
    end
  end
end

function U.BagCounts()
  if not bagCounts then
    local C = ns.commerce
    local ok, counts = pcall(C and C.BagCounts or function() return {} end)
    counts = ok and type(counts) == "table" and counts or {}
    if not bagWatch then
      return counts -- (no watcher: read each time)
    end
    bagCounts = counts
  end
  return bagCounts
end

-- The writs asking for an item and the crates it fills: { writs = { { id, bags } }, crates = { { id, count, bags } } },
-- the ones in your bags first, or nil.
function U.Commerce(itemID)
  if not writIndex then
    BuildCommerce()
  end
  local writs, crates = writIndex[itemID], crateIndex[itemID]
  if not writs and not crates then
    return nil
  end
  local counts = U.BagCounts()
  local out = { writs = {}, crates = {} }
  for _, writID in ipairs(writs or {}) do
    out.writs[#out.writs + 1] = { id = writID, bags = (counts[writID] or 0) > 0 }
  end
  for _, fill in ipairs(crates or {}) do
    out.crates[#out.crates + 1] = { id = fill.crate, count = fill.count, bags = (counts[fill.crate] or 0) > 0 }
  end
  local function Order(a, b)
    if a.bags ~= b.bags then
      return a.bags
    end
    return a.id < b.id
  end
  table.sort(out.writs, Order)
  table.sort(out.crates, Order)
  return out
end

-- The bag watcher is made when the toggle hooks (never at load: no frames or events before Enable).
function U.Watching()
  return bagWatch ~= nil
end

function U.WatchBags()
  if bagWatch or not CreateFrame then
    return
  end
  bagWatch = CreateFrame("Frame")
  bagWatch:SetScript("OnEvent", function()
    bagCounts = nil
  end)
  bagWatch:RegisterEvent("BAG_UPDATE_DELAYED")
end

-- The lines ------------------------------------------------------------------------------------------------------

local function Count(n, one, many)
  return n == 1 and one or many:format(n)
end

-- Everything an item is used for: { recipes, commerce, quests } (each nil when there is none or its source is off).
function U.Sources(itemID, name)
  local db = Q.DB()
  local out = {}
  if db.usedForRecipes and Running("professions") then
    out.recipes = U.Recipes(itemID)
  end
  if db.usedForCommerce and Running("commerce") then
    out.commerce = U.Commerce(itemID)
  end
  if db.usedForQuests and Q.QuestsForItem and not Q.On("questTooltips") then
    out.quests = Q.QuestsForItem(itemID, name)
  end
  return out
end

-- The compact line ("Used for: 3 of your recipes, 1 writ"), or nil.
function U.Summary(sources)
  local parts = {}
  local recipes = sources.recipes
  if recipes and #recipes.mine > 0 then
    parts[#parts + 1] = L["%d of your recipes"]:format(#recipes.mine)
  end
  if recipes and #recipes.alts > 0 then
    parts[#parts + 1] = L["%d of your alts' recipes"]:format(#recipes.alts)
  end
  local commerce = sources.commerce
  if commerce and #commerce.writs > 0 then
    parts[#parts + 1] = Count(#commerce.writs, L["1 writ"], L["%d writs"])
  end
  if commerce and #commerce.crates > 0 then
    parts[#parts + 1] = Count(#commerce.crates, L["1 crate"], L["%d crates"])
  end
  if sources.quests and #sources.quests > 0 then
    parts[#parts + 1] = Count(#sources.quests, L["1 quest"], L["%d quests"])
  end
  if not parts[1] then
    return nil
  end
  return L["Used for: %s"]:format(table.concat(parts, ", "))
end

-- The names under Shift: { text, ... }.
function U.Details(sources)
  local lines = {}
  local function List(entries, Text)
    for i, entry in ipairs(entries) do
      if i > U.MAX_NAMES then
        lines[#lines + 1] = "  " .. L["and %d more"]:format(#entries - U.MAX_NAMES)
        break
      end
      lines[#lines + 1] = "  " .. Text(entry)
    end
  end
  local recipes = sources.recipes
  if recipes then
    List(recipes.mine, function(name)
      return L["Recipe: %s"]:format(name)
    end)
    List(recipes.alts, function(entry)
      return L["Recipe: %s (%s)"]:format(entry.name, entry.who or "?")
    end)
  end
  local commerce = sources.commerce
  if commerce then
    local function Bags(text, bags)
      return bags and L["%s (in your bags)"]:format(text) or text
    end
    List(commerce.writs, function(entry)
      return Bags(L["Writ: %s"]:format(ItemName(entry.id) or L["item %d"]:format(entry.id)), entry.bags)
    end)
    List(commerce.crates, function(entry)
      local text = L["Crate: %s"]:format(ItemName(entry.id) or L["item %d"]:format(entry.id))
      return Bags(("%s x%d"):format(text, entry.count), entry.bags)
    end)
  end
  if sources.quests then
    List(sources.quests, function(quest)
      return L["Quest: %s"]:format(quest.title or "?")
    end)
  end
  return lines
end

-- Tooltips -------------------------------------------------------------------------------------------------------

local added = setmetatable({}, { __mode = "k" }) -- [tooltip] = what it shows since it was last cleared
local hookedTips = setmetatable({}, { __mode = "k" })

local function Usable(tooltip)
  if tooltip.IsForbidden and tooltip:IsForbidden() then
    return false
  end
  local name = tooltip.GetName and tooltip:GetName()
  if name ~= nil and (not Readable(name) or name:find("ShoppingTooltip", 1, true)) then
    return false
  end
  return true
end

local function ItemOf(tooltip, data)
  local id = type(data) == "table" and data.id
  if Readable(id) and type(id) == "number" then
    return id
  end
  if tooltip.GetItem then
    local ok, _, link = pcall(tooltip.GetItem, tooltip)
    if ok and Readable(link) and type(link) == "string" then
      return tonumber(link:match("item:(%d+)"))
    end
  end
  return nil
end

local function Shift()
  return IsShiftKeyDown and IsShiftKeyDown() and true or false
end

function U.OnItem(tooltip, data)
  if not Q.On(KEY) or type(tooltip) ~= "table" or not tooltip.AddLine or not Usable(tooltip) then
    return
  end
  local id = ItemOf(tooltip, data)
  if not id then
    return
  end
  local shift = Shift()
  local key = id .. (shift and ":shift" or "")
  if added[tooltip] == key then
    return
  end
  local sources = U.Sources(id, ItemName(id))
  local summary = U.Summary(sources)
  if not summary then
    return
  end
  if not hookedTips[tooltip] and tooltip.HookScript then
    hookedTips[tooltip] = true
    tooltip:HookScript("OnTooltipCleared", function(self)
      added[self] = nil
    end)
  end
  added[tooltip] = key
  tooltip:AddLine(summary, U.COLOR[1], U.COLOR[2], U.COLOR[3], true)
  if shift then
    for _, text in ipairs(U.Details(sources)) do
      tooltip:AddLine(text, U.NAMES_COLOR[1], U.NAMES_COLOR[2], U.NAMES_COLOR[3])
    end
  end
  if tooltip.Show and tooltip.IsShown and tooltip:IsShown() then
    tooltip:Show() -- resize
  end
end

local hooked
function U.Hook()
  if hooked then
    return
  end
  if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
    hooked = true
    U.WatchBags()
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tooltip, data)
      local ok, err = pcall(U.OnItem, tooltip, data)
      if not ok then
        geterrorhandler()(err)
      end
    end)
    -- Shift rebuilds the hovered item's tooltip (the Auction module's watcher: one for all of Codex)
    if ns.auction and ns.auction.WatchShift then
      ns.auction.WatchShift()
    end
  end
end

Q.AddToggle({
  key = KEY,
  name = L["What items are used for"],
  desc = L["Item tooltips say what the item is still good for: reagent of recipes you or your other characters know, wanted by a Commerce Authority writ or crate, needed by a quest in your log (\"Used for: 3 of your recipes, 1 writ\"). Hold Shift for the names."],
  default = true,
  order = 33,
  Enable = function()
    if Q.On(KEY) then
      U.Hook()
    end
  end,
  Changed = function(on)
    if on then
      U.Hook()
    end
  end,
  options = {
    { key = "usedForRecipes", name = L["Recipes (Professions module)"] },
    { key = "usedForCommerce", name = L["Writs and crates (Commerce Authority module)"] },
    { key = "usedForQuests", name = L["Quests in your log"] },
  },
})
