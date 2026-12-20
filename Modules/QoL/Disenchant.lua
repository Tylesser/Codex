local addonName, ns = ...
local L = ns.L

-- Disenchant value in item tooltips (2026-12-20, the user's "do all" of the competitor ideas: Disenchant Buddy,
-- Disenchantry). Gear you could disenchant gets two lines at the end of its tooltip:
--   Disenchant: 1g 20s (vendor 35s)
--     1.4 x Vision Dust (90%), 0.2 x Greater Mystic Essence (15%), 0.1 x Large Glowing Shard (5%) (39 seen)
-- Which items: armor and weapons (class 4 / 2) of uncommon to epic quality whose item level falls in one of the game's
-- disenchant brackets (DisenchantData.lua: Forever's ItemDisenchantLoot table) and that the game doesn't flag as never
-- disenchanted (ITEM_FLAG_NO_DISENCHANT in ItemSparse; items the client's ItemSparse lacks count as disenchantable).
-- What a bracket gives is not in the game's files (the loot is server side), so the materials are what players
-- recorded with Tylesser - Collector (Tylesser - Data's "disenchant:<item>" loot records, found through API.Drops of
-- each enchanting material and read with API.Loot), summed over every recorded item of the same bracket: the expected
-- count per disenchant and how often each material came. No records for the bracket = no line; nothing is guessed.
-- Value = expected counts x Codex's auction prices (ns.auction.GetPrice); vendor = the game's sell price.
-- Only for characters that can disenchant (C_SpellBook.ContainsAnyDisenchantSpell) unless "always" is on.
-- The records are gathered once per session, out of combat, the first time a disenchantable item shows; recorded
-- items the client hasn't loaded yet are asked for and added on a later tooltip (DE.TRIES tries, then left out).

local Q = ns.qol
local KEY = "disenchantTooltips"
local DE = {}
Q.disenchant = DE

DE.COLOR = { 0.75, 0.6, 0.95 }
DE.MAT_COLOR = { 0.7, 0.7, 0.75 }
DE.DISENCHANT_SPELL = 13262
DE.RETRY = 2 -- seconds between tries for recorded items the client hadn't loaded
DE.TRIES = 3 -- tries per such item before it is left out for the session

local function Readable(value)
  return value ~= nil and (not canaccessvalue or canaccessvalue(value))
end

local function Num(value)
  return type(value) == "number" and Readable(value) and value or nil
end

local function InCombat()
  return InCombatLockdown and InCombatLockdown() or false
end

-- The game's tables -----------------------------------------------------------------------------------------------

local noDisenchant
function DE.NeverDisenchanted(itemID)
  if not noDisenchant then
    noDisenchant = {}
    for _, id in ipairs(Q.DISENCHANT_DATA and Q.DISENCHANT_DATA.noDisenchant or {}) do
      noDisenchant[id] = true
    end
  end
  return noDisenchant[itemID] == true
end

-- The bracket ID of an item (class 2 weapon / 4 armor, quality, item level), or nil.
function DE.Bracket(classID, quality, level)
  for _, b in ipairs(Q.DISENCHANT_DATA and Q.DISENCHANT_DATA.brackets or {}) do
    if b[1] == classID and b[2] == quality and level >= b[3] and level <= b[4] then
      return b[5]
    end
  end
  return nil
end

-- classID, quality, item level, sell price of an item (link or ID), or nil while the client doesn't have it.
local function Info(item)
  local get = C_Item and C_Item.GetItemInfo or GetItemInfo
  if not get then
    return nil
  end
  local ok, name, _, quality, level, _, _, _, _, _, _, sell, classID = pcall(get, item)
  if not ok or name == nil then
    if type(item) == "number" and C_Item and C_Item.RequestLoadItemDataByID then
      pcall(C_Item.RequestLoadItemDataByID, item)
    end
    return nil
  end
  return Num(classID), Num(quality), Num(level), Num(sell)
end

-- The bracket of a disenchantable item, or nil (not gear, wrong quality, outside the brackets, flagged).
function DE.ItemBracket(itemID, link)
  if DE.NeverDisenchanted(itemID) then
    return nil
  end
  local classID, quality, level, sell = Info(link or itemID)
  if not (classID and quality and level) or (classID ~= 2 and classID ~= 4) or quality < 2 or quality > 4 then
    return nil
  end
  return DE.Bracket(classID, quality, level), sell
end

-- Players' records ----------------------------------------------------------------------------------------------

local evidence = { byBracket = {}, pending = {}, done = {}, tries = {} }
local gathered, lastTry = false, nil
DE.evidence = evidence

local function Data()
  return Q.drops and Q.drops.Data and Q.drops.Data() or nil
end

local function Now()
  return GetTime and GetTime() or 0
end

-- Adds one recorded item's disenchants to its bracket; false while the client doesn't know the item yet.
local function AddSource(data, sourceID)
  local classID, quality, level = Info(sourceID)
  if not (classID and quality and level) then
    return false
  end
  evidence.done[sourceID] = true
  local bracket = DE.Bracket(classID, quality, level)
  local ok, record = pcall(data.Loot, "disenchant", sourceID)
  if not (bracket and ok and type(record) == "table" and (tonumber(record.opened) or 0) > 0) then
    return true
  end
  local entry = evidence.byBracket[bracket]
  if not entry then
    entry = { opened = 0, mats = {} }
    evidence.byBracket[bracket] = entry
  end
  entry.opened = entry.opened + record.opened
  for _, item in ipairs(record.items or {}) do
    local times = tonumber(item.times) or 0
    local mat = entry.mats[item.item]
    if not mat then
      mat = { times = 0, quantity = 0 }
      entry.mats[item.item] = mat
    end
    mat.times = mat.times + times
    mat.quantity = mat.quantity + times * (tonumber(item.average) or 1)
  end
  return true
end

-- { [bracket] = { opened, mats = { [itemID] = { times, quantity } } } }, gathered once (nil: no Tylesser - Data, or
-- not loaded yet).
function DE.Evidence()
  if InCombat() then
    return gathered and evidence.byBracket or nil
  end
  local data = Data()
  if not (data and type(data.Drops) == "function" and type(data.Loot) == "function") then
    return nil
  end
  if not gathered then
    gathered = true
    lastTry = Now()
    local seen = {}
    for _, material in ipairs(Q.DISENCHANT_DATA and Q.DISENCHANT_DATA.materials or {}) do
      local ok, list = pcall(data.Drops, material)
      for _, source in ipairs(ok and type(list) == "table" and list or {}) do
        if source.kind == "disenchant" and source.id and not seen[source.id] then
          seen[source.id] = true
          if not AddSource(data, source.id) then
            evidence.pending[#evidence.pending + 1] = source.id
          end
        end
      end
    end
  elseif #evidence.pending > 0 and Now() - (lastTry or 0) >= DE.RETRY then
    lastTry = Now()
    local still = {}
    for _, id in ipairs(evidence.pending) do
      if not AddSource(data, id) then
        evidence.tries[id] = (evidence.tries[id] or 1) + 1
        if evidence.tries[id] < DE.TRIES then
          still[#still + 1] = id -- (else dropped: the client never loaded it)
        end
      end
    end
    evidence.pending = still
  end
  return evidence.byBracket
end

-- Starts over (tests; a new data build needs a reload anyway).
function DE.Reset()
  evidence.byBracket, evidence.pending, evidence.done, evidence.tries = {}, {}, {}, {}
  gathered, lastTry = false, nil
end

-- What a bracket gives: { opened, value (copper, nil when nothing has a price), mats = { { id, each, chance }, ... }
-- most likely first }, or nil.
function DE.Outcome(bracket)
  local byBracket = DE.Evidence()
  local entry = byBracket and byBracket[bracket]
  if not entry or entry.opened <= 0 then
    return nil
  end
  local mats, value = {}, nil
  for id, mat in pairs(entry.mats) do
    local each = mat.quantity / entry.opened
    mats[#mats + 1] = { id = id, each = each, chance = math.min(1, mat.times / entry.opened) }
    local price = ns.auction and ns.auction.GetPrice and select(2, pcall(ns.auction.GetPrice, id))
    if type(price) == "number" then
      value = (value or 0) + price * each
    end
  end
  if not mats[1] then
    return nil
  end
  table.sort(mats, function(a, b)
    if a.chance ~= b.chance then
      return a.chance > b.chance
    end
    return a.id < b.id
  end)
  return { opened = entry.opened, value = value, mats = mats }
end

-- Can this character disenchant?
function DE.IsEnchanter()
  local book = C_SpellBook
  if book and book.ContainsAnyDisenchantSpell then
    local ok, known = pcall(book.ContainsAnyDisenchantSpell)
    if ok and Readable(known) then
      return known == true
    end
  end
  if IsPlayerSpell then
    local ok, known = pcall(IsPlayerSpell, DE.DISENCHANT_SPELL)
    return ok and Readable(known) and known == true
  end
  return false
end

-- The two lines for an item, or nil.
function DE.Lines(itemID, link)
  local bracket, sell = DE.ItemBracket(itemID, link)
  if not bracket then
    return nil
  end
  local outcome = DE.Outcome(bracket)
  if not outcome then
    return nil
  end
  local worth = outcome.value and ns.Money(outcome.value) or L["no price yet"]
  local first
  if sell and sell > 0 then
    first = L["Disenchant: %s (vendor %s)"]:format(worth, ns.Money(sell))
  else
    first = L["Disenchant: %s"]:format(worth)
  end
  local parts = {}
  for _, mat in ipairs(outcome.mats) do
    local name = C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(mat.id)
    if not (Readable(name) and type(name) == "string" and name ~= "") then
      name = L["item %d"]:format(mat.id)
    end
    parts[#parts + 1] = ((mat.each < 0.1 and "%.2f" or "%.1f") .. " x %s (%d%%)"):format(mat.each, name,
      math.floor(mat.chance * 100 + 0.5))
  end
  local second = "  " .. table.concat(parts, ", ") .. " " .. L["(%d seen)"]:format(outcome.opened)
  return first, second
end

-- Tooltips -------------------------------------------------------------------------------------------------------

local added = setmetatable({}, { __mode = "k" })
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
  local link
  if tooltip.GetItem then
    local ok, _, itemLink = pcall(tooltip.GetItem, tooltip)
    if ok and Readable(itemLink) and type(itemLink) == "string" then
      link = itemLink
    end
  end
  local id = type(data) == "table" and data.id
  if Readable(id) and type(id) == "number" then
    return id, link
  end
  return link and tonumber(link:match("item:(%d+)")), link
end

function DE.Wanted()
  return Q.On(KEY) and (Q.DB().disenchantAlways or DE.IsEnchanter())
end

function DE.OnItem(tooltip, data)
  if type(tooltip) ~= "table" or not tooltip.AddLine or not DE.Wanted() or not Usable(tooltip) then
    return
  end
  local id, link = ItemOf(tooltip, data)
  if not id or added[tooltip] == id then
    return
  end
  local first, second = DE.Lines(id, link)
  if not first then
    return
  end
  if not hookedTips[tooltip] and tooltip.HookScript then
    hookedTips[tooltip] = true
    tooltip:HookScript("OnTooltipCleared", function(self)
      added[self] = nil
    end)
  end
  added[tooltip] = id
  tooltip:AddLine(first, DE.COLOR[1], DE.COLOR[2], DE.COLOR[3])
  tooltip:AddLine(second, DE.MAT_COLOR[1], DE.MAT_COLOR[2], DE.MAT_COLOR[3], true)
  if tooltip.Show and tooltip.IsShown and tooltip:IsShown() then
    tooltip:Show() -- resize
  end
end

local hooked
function DE.Hook()
  if hooked then
    return
  end
  if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
    hooked = true
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tooltip, data)
      local ok, err = pcall(DE.OnItem, tooltip, data)
      if not ok then
        geterrorhandler()(err)
      end
    end)
  end
end

Q.AddToggle({
  key = KEY,
  name = L["Disenchant value in tooltips"],
  desc = L["Gear you can disenchant shows what disenchanting it gives (the materials, how many on average and how often) and what that is worth at the auction house, next to its vendor price. The game's brackets decide which items; the materials come from what players recorded with Tylesser - Collector. Needs Tylesser - Data."],
  default = true,
  order = 34,
  Enable = function()
    if Q.On(KEY) then
      DE.Hook()
    end
  end,
  Changed = function(on)
    if on then
      DE.Hook()
    end
  end,
  options = {
    { key = "disenchantAlways", name = L["Also for characters who can't disenchant"], default = false },
    { key = "disenchantNote", kind = "custom", Build = function(body, last, sub)
      sub.note = ns.UI.Text(body, "body", 11, "muted")
      sub.note:SetPoint("TOPLEFT", last, "BOTTOMLEFT", 0, -6)
      sub.note:SetPoint("RIGHT", 0, 0)
      sub.note:SetJustifyH("LEFT")
      return sub.note
    end, Refresh = function(sub)
      local installed = Q.drops and Q.drops.Installed and Q.drops.Installed()
      sub.note:SetText(installed and "" or L["Tylesser - Data is not installed: install it to see what disenchanting gives."])
    end },
  },
})
