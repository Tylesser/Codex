local addonName, ns = ...

-- Commerce module, part 6: writ, sealed writ and crate lines in item tooltips.
-- Ported from Tylesser - Commerce Authority (same author, MIT); see Modules/Commerce/Settings.lua.

local C = ns.commerce
local L = ns.L

-- Tooltip lines for Craftsman's Writs, sealed writs and Waylaid Crates. Hooked with TooltipDataProcessor
-- where it exists (every item tooltip), otherwise OnTooltipSetItem on GameTooltip and ItemRefTooltip.

local GOLD = { 1, 0.82, 0 }
local WHITE = { 1, 1, 1 }
local GREY = { 0.6, 0.6, 0.6 }
local GREEN = { 0.25, 1, 0.25 }
local TITLE = "Commerce Authority: "

local function DB()
  return C.db or C.DEFAULTS
end

-- "1g 20s" for one item, "1g 20s each, 24g for 20" for more.
local function Price(each, count)
  if count == 1 then
    return C.Money(each)
  end
  return L["%s each, %s for %d"]:format(C.Money(each), C.Money(each * count), count)
end

-- "50s (3h ago)": Codex's own auction price and when it was seen.
local function PriceList(prices, count)
  local entry = prices[1]
  if not entry then
    return ""
  end
  local text = Price(entry.price, count)
  if entry.seen and ns.Age then
    text = text .. " |cff999999(" .. ns.Age(entry.seen) .. ")|r"
  end
  return text
end

local function Lines()
  local lines = {}
  local function Add(text, color, wrap)
    lines[#lines + 1] = { text, color[1], color[2], color[3], wrap }
  end
  return lines, Add
end

local function RepText(rep, learned, tier)
  local level = C.TierName(tier and tier.name)
  if learned then
    return L["%s writ, %s reputation"]:format(level, C.Number(rep))
  end
  return L["%s writ, %s reputation (guide)"]:format(level, C.Number(rep))
end

-- Lines for a Craftsman's Writ, or nil.
function C.WritTooltipLines(writID)
  local writ = C.Writ(writID)
  if not writ then
    return nil
  end
  local lines, Add = Lines()
  local rep, learned, tier = C.WritReputation(writID)
  if rep then
    Add(TITLE .. RepText(rep, learned, tier), GOLD)
  else
    Add(TITLE .. "Craftsman's Writ", GOLD)
  end
  local itemID = C.WantedItem(writ)
  local count = C.WritCount(writID, writ)
  local name = (itemID and C.ItemName(itemID)) or writ[3]
  local needs = L["Needs %d %s"]:format(count, name)
  local profession = C.WritProfession(writID)
  if profession then
    local skill = C.PlayerProfessions()[profession]
    needs = (skill and L["Needs %d %s (%s, yours)"] or L["Needs %d %s (%s)"]):format(count, name,
      C.ProfessionName(profession))
  end
  Add("  " .. needs, WHITE)
  local prices = C.Prices(itemID)
  if C.SelfFound() then
    if itemID then
      C.SelfFoundLines(C.SelfFoundWork(itemID, count), Add)
    end
  elseif #prices > 0 then
    Add("  " .. L["AH: %s"]:format(PriceList(prices, count)), WHITE)
  else
    Add("  " .. L["No AH price yet: scan or search at the auction house."], GREY)
  end
  local craft, info = nil, nil
  if itemID then
    craft, info = C.CraftCost(itemID)
  end
  if craft then
    local who = info and not info.mine and info.name and (" |cff999999(" .. info.name .. ")|r") or ""
    Add("  " .. L["Crafting: %s"]:format(Price(craft, count)) .. who, WHITE)
  end
  local total, per100 = C.WritCost(writID)
  if total then
    local writPrice = C.Price(writID)
    Add("  " .. L["With the writ (%s): %s, %s per 100 reputation"]:format(C.Money(writPrice), C.Money(total),
      C.Money(per100)), GREEN)
  end
  local tier = C.WritTier(writID)
  if tier and tier.gold then
    Add("  " .. L["Pays up to %s when turned in"]:format(C.Money(tier.gold)), WHITE)
  end
  if C.WritDone(writID) then
    Add("  " .. L["Already turned in: each writ can be turned in only once."], GREY)
  else
    local need, can = C.WritLevel(writID)
    if not can then
      Add("  " .. L["Needs level %d to turn in."]:format(need), GREY)
    end
  end
  C.CustomerTooltipLines(writID, Add)
  return lines
end

-- Who takes the writ, and the other writs that NPC takes (so one trip delivers them all).
function C.CustomerTooltipLines(writID, Add)
  if not C.WritTier(writID) then
    return
  end
  local customer = C.WritCustomer(writID)
  if not customer then
    Add("  " .. L["Deliver to: not known yet. Use the writ and the game marks the spot on your map."], GREY, true)
    return
  end
  Add("  " .. L["Deliver to %s"]:format(C.CustomerText(customer)), WHITE)
  local others = {}
  local counts
  for _, otherID in ipairs(C.CustomerWrits(customer)) do
    if otherID ~= writID then
      counts = counts or C.BagCounts()
      local name = C.WritItemName(otherID)
      others[#others + 1] = (counts[otherID] or 0) > 0 and (name .. " |cff40ff40" .. L["(you have it)"] .. "|r") or name
    end
  end
  if #others > 0 then
    Add("  " .. L["%s also takes: %s"]:format(customer.name, table.concat(others, ", ")), GREY, true)
  end
end

-- Lines for "Sealed Expert's Writ" and the like, or nil.
function C.SealedWritTooltipLines(name)
  local tierIndex = name and C.SEALED_WRITS[name]
  if not tierIndex then
    return nil
  end
  local tier = C.WRIT_TIERS[tierIndex]
  local rep = C.TierRep(tier)
  local lines, Add = Lines()
  Add(TITLE .. L["opens into a %s writ, %s reputation"]:format(C.TierName(tier.name), C.Number(rep)), GOLD)
  return lines
end

-- Lines for a crate that doesn't say its kind yet (UNREAD_CRATES), or nil.
local function UnreadCrateLines(itemID)
  local kind = itemID and C.UNREAD_CRATES[itemID]
  if not kind then
    return nil
  end
  local lines, Add = Lines()
  if kind == "label" then
    Add(TITLE .. L["use it to read the label."], GOLD)
    Add("  " .. L["It becomes a Waylaid Crate of one kind, which then shows its Favor and what fills it."], GREY, true)
    return lines
  end
  local data = C.Collected and C.Collected()
  local ok, text = false, nil
  if data and type(data.Text) == "function" then
    ok, text = pcall(data.Text, "item", itemID)
  end
  local page = ok and type(text) == "table" and type(text.pages) == "table" and text.pages[1]
  if type(page) == "string" and page ~= "" then
    page = page:gsub("%s+", " ")
    if #page > 160 then
      page = page:sub(1, 157) .. "..."
    end
    Add(TITLE .. L["its shipping bill (players' data):"], GOLD)
    Add("  " .. page, WHITE, true)
  else
    Add(TITLE .. L["use it to read its shipping bill."], GOLD)
    Add("  " .. L["What it asks for isn't known yet."], GREY)
  end
  return lines
end

-- Lines for a Waylaid Crate (to fill) or a sealed crate (filled), or nil.
function C.CrateTooltipLines(itemID, name)
  local unread = UnreadCrateLines(itemID)
  if unread then
    return unread
  end
  local favor, learned, info = C.CrateFavor(itemID, name)
  if not favor then
    return nil
  end
  local lines, Add = Lines()
  local text
  local amount, silver = C.Number(favor), C.Money(favor * C.COPPER_PER_FAVOR)
  if learned then
    text = L["%s Merchant's Favor + %s"]:format(amount, silver)
  elseif info.guess then
    text = L["about %s Merchant's Favor + %s (a guess)"]:format(amount, silver)
  else
    text = L["about %s Merchant's Favor + %s (guide)"]:format(amount, silver)
  end
  Add(TITLE .. text, GOLD)
  if not info.filled and not (info.contents and #info.contents > 0) then
    Add("  " .. L["Fill it with one item from its list, then turn it in at the trade hub."], GREY)
  end
  if C.HasPerformanceBonus() then
    Add("  " .. L["%s: %d%% chance of %s"]:format(C.TalentName(C.PERFORMANCE_BONUS_SPELL, "Performance Bonus"),
      C.PERFORMANCE_BONUS_CHANCE * 100,
      C.Number(favor * 2)), GREY)
  end
  if not info.filled then
    local crateCost = C.Price(itemID)
    if crateCost then
      Add("  " .. L["Crate: %s"]:format(PriceList(C.Prices(itemID), 1)), WHITE)
    end
    local counts = C.BagCounts()
    local options = C.CrateFillOptions(info, counts)
    local shown = 0
    for _, option in ipairs(options) do
      if option.owned >= option.count then
        Add("  " .. L["You have %d %s: enough to fill it"]:format(option.owned, option.name), GREEN)
        break
      end
    end
    for _, option in ipairs(options) do
      if shown >= 3 then
        break
      end
      shown = shown + 1
      local text = L["Fill: %d %s"]:format(option.count, option.name)
      if option.work then
        text = text .. ": " .. C.SelfFoundText(option.work)
      elseif option.cost then
        text = L["Fill: %d %s, %s"]:format(option.count, option.name, C.Money(option.cost))
      end
      Add("  " .. text, shown == 1 and WHITE or GREY)
    end
    local cheapest = options[1] and options[1].cost
    if cheapest and crateCost then
      Add("  " .. L["Crate + fill: %s, %s per Favor"]:format(C.Money(crateCost + cheapest),
        C.Money((crateCost + cheapest) / favor)), GREEN)
    end
    -- or empty with a Forged Delivery Receipt (from Friendly; not at Exalted)
    local rep, canBuy = C.ReceiptReputation()
    if rep then
      local receipt = C.ItemName(C.FORGED_RECEIPT.item) or C.FORGED_RECEIPT.name
      local text = canBuy and L["Or empty, with a %s (%s Merchant's Favor): %s reputation"] or L["From Friendly: empty, with a %s (%s Merchant's Favor), %s reputation"]
      Add("  " .. text:format(receipt, C.Number(C.FORGED_RECEIPT.favor), C.Number(rep)), GREY, true)
    end
  end
  return lines
end

-- All lines for an item, or nil.
function C.TooltipLines(itemID)
  if not itemID then
    return nil
  end
  local db = DB()
  if db.writTooltips then
    local lines = C.WritTooltipLines(itemID)
    if lines then
      return lines
    end
    lines = C.SealedWritTooltipLines(C.ItemName(itemID))
    if lines then
      return lines
    end
  end
  if db.crateTooltips then
    return C.CrateTooltipLines(itemID)
  end
end

-- Hooks ------------------------------------------------------------------------------------------------

local added = {}   -- tooltip -> true while it shows the lines
local watched = {} -- tooltips whose OnTooltipCleared is hooked

local function IsShoppingTooltip(tooltip)
  if tooltip.IsForbidden and tooltip:IsForbidden() then
    return true
  end
  if tooltip == ShoppingTooltip1 or tooltip == ShoppingTooltip2
    or tooltip == ItemRefShoppingTooltip1 or tooltip == ItemRefShoppingTooltip2 then
    return true
  end
  local ok, name = pcall(tooltip.GetName, tooltip)
  if ok and name ~= nil and not C.Readable(name) then
    return true
  end
  return ok and type(name) == "string" and name:find("ShoppingTooltip", 1, true) ~= nil
end

-- Hidden scanning tooltips (other addons') have no anchor points; real tooltips do.
local function IsOnScreen(tooltip)
  if tooltip == GameTooltip or tooltip == ItemRefTooltip then
    return true
  end
  if tooltip:IsVisible() then
    return true
  end
  return tooltip.GetNumPoints ~= nil and tooltip:GetNumPoints() > 0
end

local function Watch(tooltip)
  if watched[tooltip] then
    return
  end
  watched[tooltip] = true
  if tooltip.HookScript then
    tooltip:HookScript("OnTooltipCleared", function(self)
      added[self] = nil
    end)
  end
end

local function ItemOf(tooltip, data)
  if data and C.Readable(data.id) and type(data.id) == "number" then
    return data.id
  end
  if tooltip.GetItem then
    local _, link = tooltip:GetItem()
    if C.Readable(link) then
      return C.ItemIDFromLink(link)
    end
  end
end

-- The game's tooltip in Codex's ink colours (a restyled tooltip may be light): the title line in the accent.
local function Ink(line)
  local theme = ns.InkTheme and ns.InkTheme()
  if theme and line[2] == GOLD[1] and line[3] == GOLD[2] and line[4] == GOLD[3] and theme.accent then
    return theme.accent[1], theme.accent[2], theme.accent[3]
  end
  return line[2], line[3], line[4]
end

local function AddLines(tooltip, data)
  if added[tooltip] or IsShoppingTooltip(tooltip) or not IsOnScreen(tooltip) then
    return
  end
  Watch(tooltip)
  local lines = C.TooltipLines(ItemOf(tooltip, data))
  if lines and #lines > 0 then
    added[tooltip] = true
    for _, line in ipairs(lines) do
      local r, g, b = Ink(line)
      tooltip:AddLine(line[1], r, g, b, line[5])
    end
    tooltip:Show()
  end
end

function C.OnItemTooltip(tooltip, data)
  local ok, err = pcall(AddLines, tooltip, data)
  if not ok and C.debug then
    geterrorhandler()(err)
  end
end

-- Once, from Enable. The options only decide whether lines are added.
function C.HookItemTooltips()
  if C.tooltipHooked then
    return
  end
  C.tooltipHooked = true
  if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, C.OnItemTooltip)
    return
  end
  for _, tooltip in ipairs({ GameTooltip, ItemRefTooltip }) do
    if tooltip and tooltip.HookScript then
      tooltip:HookScript("OnTooltipSetItem", C.OnItemTooltip)
    end
  end
end
