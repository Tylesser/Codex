local addonName, ns = ...
local L = ns.L

-- Professions module, part 3: what Codex adds to the profession window.
--  * the block: reagent cost, AH value and profit of the selected recipe, inside the recipe page under the
--    reagents (hover it for the price of each reagent; click it to show or hide the profit list);
--  * the profit list: every recipe sorted by profit, cost, value, margin or cost per skill point, docked to
--    the right of the window (ported from Profit Sort). Right-click recipes to queue them for the shopping list.
-- Both are Codex frames parented to the game's window, so they close with it. Nothing is written to the
-- game's frames; the selection is followed with hooksecurefunc (Providers.lua).

local P = ns.professions
local UI = ns.UI

local block, panel
local hooked = {}
P.all, P.byKey, P.shown = {}, {}, {}

-- Refresh ---------------------------------------------------------------------------------------------------

-- One refresh for everything that changed, as soon as the last one's cost allows (P.Rescan, Data.lua).
local refreshPending, readCooldowns = false, false
local function Refresh(itemsOnly)
  -- (the material tabs also stand alone: /codex herb; so does the leveling route, RouteWindow.lua)
  if not (P.active or P.standalone or P.RouteWindow.IsShown()) then
    return
  end
  readCooldowns = readCooldowns or not itemsOnly -- an item that loaded changes no cooldown
  if refreshPending then
    return
  end
  refreshPending = true
  C_Timer.After(P.Rescan.Delay(0.2), function()
    local cooldowns = readCooldowns
    refreshPending, readCooldowns = false, false
    if P.active or P.standalone then
      P.Refresh(not cooldowns)
    end
    P.RouteWindow.Refresh()
  end)
end

function P.RequestRefresh()
  Refresh(false)
end

-- GET_ITEM_INFO_RECEIVED fires for every item any addon or the game loads, and for one that failed to load.
function P.ItemReceived(itemID, success)
  if P.Rescan.ItemLoaded(itemID, success) then
    Refresh(true)
  end
end

-- How often the recipe's item is up for sale: on how many of the last P.LISTED_DAYS days Codex saw it at the
-- auction house, of the days Codex scanned at all (Auction History.lua A.DaysListed). nil without the module.
P.LISTED_DAYS = 14
function P.ListedDays(entry)
  local A = ns.auction
  if not (A and A.DaysListed and entry and entry.itemID) then
    return nil
  end
  local ok, listed, scanned = pcall(A.DaysListed, entry.itemID, P.LISTED_DAYS)
  if not ok then
    return nil
  end
  return listed, scanned
end

-- "Up for sale on 9 of the 12 days Codex scanned (last 14 days)" for a tooltip; nil before any scan.
function P.ListedText(entry)
  local listed, scanned = P.ListedDays(entry)
  if not scanned or scanned == 0 then
    return nil
  end
  return L["Up for sale on %d of the %d days Codex scanned (last %d days)"]:format(listed, scanned, P.LISTED_DAYS)
end

-- "Often listed": seen on at least half the scanned days. With fewer than 3 scanned days there is nothing to go
-- by, so every recipe stays.
function P.ListedOften(entry)
  local listed, scanned = P.ListedDays(entry)
  if not scanned or scanned < 3 then
    return true
  end
  return listed * 2 >= scanned
end

local function RefreshAll(itemsOnly)
  local provider = P.active
  if not provider then
    if P.standalone then
      P.UpdatePanel() -- the material tabs without a profession window
    end
    return
  end
  local db = P.db
  local all, complete = provider.Scan()
  P.Rescan.Want(all, provider == P.Providers.Professions)
  local title = provider.GetTitle()
  if provider.IsOwn() then
    P.RememberRecipes(all, title, complete)
    if not itemsOnly then
      P.RecordCooldowns(provider)
    end
    if provider == P.Providers.Professions then
      P.Route.RememberKnown(all, P.Route.OpenLine()) -- the recipes this character knows (the leveling route)
    end
  end
  local crafts = db.craftReagents and P.BuildCraftIndex(all) or nil
  local byKey, shown, priced = {}, {}, 0
  local minHidden, minTotal = 0, 0 -- recipes Min profit hides, of all the other filters keep
  -- recipes left out, per reason: the status line says how many, its tooltip why (2026-12-09, a Profit Sort player
  -- on CurseForge: "the fire protection potion doesn't show up, but I can still craft it")
  local hidden = { window = 0, craftable = 0, priced = 0, raid = 0, often = 0, min = 0, total = 0 }
  for _, entry in ipairs(all) do
    P.Evaluate(entry, db.ownedFree, crafts)
    byKey[entry.key] = entry
    if entry.value then
      priced = priced + 1
    end
    local keep, why = entry.visible ~= false, nil
    if not keep then
      why = "window"
    end
    if keep and db.craftableOnly and entry.numAvailable <= 0 then
      keep, why = false, "craftable"
    end
    if keep and db.hideUnpriced and entry.value == nil then
      keep, why = false, "priced"
    end
    if keep and db.raidOnly and not P.RaidKind(entry.itemID) then
      keep, why = false, "raid"
    end
    if keep and db.listedOften and not P.ListedOften(entry) then
      keep, why = false, "often"
    end
    if keep then
      minTotal = minTotal + 1
      local profit = P.BestProfit(entry)
      if db.minProfitOn and not (profit and profit > 0 and profit >= db.minProfit) then
        keep, why = false, "min"
        minHidden = minHidden + 1
      end
    end
    if why then
      hidden[why] = hidden[why] + 1
      hidden.total = hidden.total + 1
    end
    if keep then
      shown[#shown + 1] = entry
    end
  end
  P.minHidden, P.minTotal, P.hidden = minHidden, minTotal, hidden
  P.SortEntries(shown, db.sortKey, db.ascending)
  P.all, P.byKey, P.shown, P.priced, P.title = all, byKey, shown, priced, title
  P.UpdatePanel()
  P.UpdateBlock()
  P.RowTags.UpdateVisible() -- the profit tags on the profession window's own rows
end

-- Rescans the open window: remembers its recipes, prices every recipe, then redraws the block and list. itemsOnly:
-- only item data came in, the cooldowns stay as read.
function P.Refresh(itemsOnly)
  local started = P.Rescan.Start()
  RefreshAll(itemsOnly)
  P.Rescan.Done(started)
end

-- The block ------------------------------------------------------------------------------------------------

-- Round-2 design (R2-Professions board): the "Codex profit" box has 10px padding, a heading row (title left,
-- "after 5% AH cut" right), three label/value rows, and at the auction house a row of two equal buttons
-- (magnifier + Search / Reagents) 8px apart under them.
local BOX_PAD, ROW_STEP, BUTTON_H = 10, 16, 22

-- Box look. Design tokens: fill = slotBg (the theme's bright colour at 7%), laid over the inset fill so the
-- text stays readable on the recipe page's art; line = the theme's inset line.
local function SlotBox(frame)
  local theme = UI.ThemeOf(frame)
  local under = frame:CreateTexture(nil, "BACKGROUND", nil, -7)
  under:SetAllPoints()
  UI.SetColor(under, theme.inset.fill)
  local tint = frame:CreateTexture(nil, "BACKGROUND", nil, -6)
  tint:SetAllPoints()
  UI.SetColor(tint, theme.bright, 0.07)
  local lines = ns.T.Outline(frame, 0, theme.inset.line, 1, "BORDER")
  ns.T.ColorLines(lines, theme.inset.line, theme.inset.line[4])
end

local function Line(parent, y)
  local left = UI.Text(parent, "body", 12, "muted")
  left:SetPoint("TOPLEFT", BOX_PAD, y)
  local right = UI.Text(parent, "body", 12, "bright")
  right:SetPoint("TOPRIGHT", -BOX_PAD, y)
  right:SetJustifyH("RIGHT")
  return left, right
end

local function ReagentLine(reagent)
  local itemID = reagent.chosenItemID or reagent.itemID
  local name = reagent.name or P.ItemName(itemID) or ("item:" .. tostring(itemID))
  local right
  if reagent.source == "craft" then
    right = "|cff909090" .. L["crafted"] .. "|r " .. ns.Money(reagent.unitPrice * reagent.count)
  elseif reagent.unitPrice then
    right = ns.Money(reagent.unitPrice * reagent.count)
    if reagent.source == "vendor" then
      right = "|cff909090" .. L["vendor"] .. "|r " .. right
    end
  else
    right = "|cffff5050" .. L["no price"] .. "|r"
  end
  return ("%dx %s"):format(reagent.count, name), right
end
P.ReagentLine = ReagentLine

-- What the craft gives when you disenchant it, and by how much that beats selling it (entry.de*: P.Evaluate).
local function AddDisenchantLines(entry)
  if not entry.deValue then
    return
  end
  GameTooltip:AddDoubleLine(L["Disenchanted (after %g%% cut)"]:format(P.db.ahCut), ns.Money(entry.deValue), 1, 1, 1, 1, 1, 1)
  if entry.deGain then
    GameTooltip:AddDoubleLine(L["Profit when disenchanted"], P.Money(entry.deProfit, true), 1, 1, 1, 1, 1, 1)
    GameTooltip:AddLine(L["Earns %s more disenchanted than sold (needs an enchanter)."]:format(ns.Money(entry.deGain)), 0.75, 0.6, 0.95, true)
  end
end

local function BlockOnEnter(self)
  local entry = self.entry
  if not entry then
    return
  end
  GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
  GameTooltip:SetText(entry.name, 1, 0.82, 0)
  for _, reagent in ipairs(entry.reagents) do
    local left, right = ReagentLine(reagent)
    GameTooltip:AddDoubleLine(left, right, 1, 1, 1, 1, 1, 1)
    if reagent.source == "craft" then
      GameTooltip:AddDoubleLine("   |cff909090" .. L["made with %s"]:format(reagent.craftRecipe or "?") .. "|r",
        "|cff909090" .. L["buy:"] .. "|r " .. P.Money(reagent.buyPrice and reagent.buyPrice * reagent.count), 1, 1, 1, 1, 1, 1)
    end
  end
  GameTooltip:AddLine(" ")
  if entry.unitAH then
    GameTooltip:AddDoubleLine(L["Auction price each"], ns.Money(entry.unitAH) .. " |cff999999(" .. ns.Age(entry.seen) .. ")|r",
      1, 1, 1, 1, 1, 1)
  else
    GameTooltip:AddLine(L["No auction price for the item yet: scan at the auction house."], 1, 0.5, 0.25, true)
  end
  AddDisenchantLines(entry)
  local listed = P.ListedText(entry)
  if listed then
    GameTooltip:AddLine(listed, 0.6, 0.6, 0.6, true)
  end
  if entry.fullCostMissing then
    GameTooltip:AddLine(L["Some reagents have no price, so the cost is too low"], 1, 0.5, 0, true)
  end
  GameTooltip:AddLine(P.db.panel and L["Click to hide the profit list."] or L["Click to show the profit list."], 0.6, 0.6, 0.6)
  GameTooltip:Show()
end

-- Auction house searches ----------------------------------------------------------------------------------
-- While the auction house is open the block gets two buttons: Search (the recipe's item) and Reagents (every
-- reagent of the recipe, whether you have it or not: the user's request, 2026-11-24). They run the Auction House module's
-- shopping search on a temporary list (not saved), so the results show in the Codex auction panel, where a
-- click opens the game's own buy view. Codex never buys.

function P.AuctionOpen()
  local A = ns.auction
  return (A and A.running and A.open and A.IsModern and A.IsModern()) and true or false
end

-- Searches the auction house for each name (exact; quantities[name] = how many to buy, put in the game's buy view
-- when that result is opened). Returns true when the search started.
function P.SearchAuction(listName, names, quantities)
  local A = ns.auction
  if InCombatLockdown() then
    ns.Say(L["auction searches wait until the fight is over."])
    return false
  end
  if not (A and A.SearchList) or #names == 0 then
    return false
  end
  local list = { name = listName, terms = {} }
  for _, name in ipairs(names) do
    list.terms[#list.terms + 1] = { text = name, exact = true, quantity = quantities and quantities[name] or nil }
  end
  local ok, why = A.SearchList(list)
  if not ok then
    ns.Say(why or L["the search could not start."])
    return false
  end
  if A.ShowPanel then
    A.ShowPanel()
  end
  return true
end

function P.SearchItem(entry)
  local name = P.ItemName(entry.itemID) or entry.name
  return P.SearchAuction(L["Recipe: %s"]:format(entry.name), { name })
end

-- How many crafts the recipe window's count box asks for (forever Blizzard_ProfessionsCrafting.xml:
-- CraftingPage.CreateMultipleInputBox, a NumericInputSpinner), at least one.
function P.CraftCount()
  local page = type(ProfessionsFrame) == "table" and ProfessionsFrame.CraftingPage
  local box = type(page) == "table" and page.CreateMultipleInputBox
  local ok, value = false, nil
  if type(box) == "table" and type(box.GetValue) == "function" then
    ok, value = pcall(box.GetValue, box)
  end
  value = ok and tonumber(value) or nil
  return value and value >= 1 and math.floor(value) or 1
end

-- Every reagent of one craft (the ones you have too, so you can compare prices), how many names haven't loaded,
-- and how many of each to buy (2026-11-24, the user's "set the quantity to what the recipe requires"): what the
-- crafts in the count box need minus what you have, or all of it when you have enough.
function P.ReagentNames(entry)
  local all, unnamed, quantities = {}, 0, {}
  local crafts = P.CraftCount()
  for _, reagent in ipairs(entry.reagents) do
    local itemID = reagent.chosenItemID or reagent.itemID
    if reagent.source == "craft" then
      itemID = reagent.itemID -- you would buy the reagent itself, not what it is crafted from
    end
    local name = reagent.name or P.ItemName(itemID)
    if name then
      all[#all + 1] = name
      local need = (tonumber(reagent.count) or 1) * crafts
      local missing = need - (P.OwnedCount(itemID) or 0)
      quantities[name] = (quantities[name] or 0) + (missing > 0 and missing or need)
    else
      unnamed = unnamed + 1
    end
  end
  return all, unnamed, quantities
end

function P.SearchReagents(entry)
  local names, unnamed, quantities = P.ReagentNames(entry)
  if unnamed > 0 then
    ns.Say(L["%d reagent name(s) haven't loaded yet; try again in a moment."]:format(unnamed))
  end
  return P.SearchAuction(L["Reagents: %s"]:format(entry.name), names, quantities)
end

local SEARCH_ICON = "Interface\\Common\\UI-Searchbox-Icon"

-- A board button: magnifier + label, centred together.
local function SearchButton(text, tip, onClick)
  local width = math.floor((block:GetWidth() - 2 * BOX_PAD - 8) / 2)
  local button = UI.Button(block, width, BUTTON_H, text)
  UI.Font(button.label, "body", 12, UI.ThemeOf(block).button.text)
  button.label:ClearAllPoints()
  button.label:SetPoint("CENTER", 8, 0)
  button.icon = button:CreateTexture(nil, "ARTWORK")
  button.icon:SetTexture(SEARCH_ICON)
  button.icon:SetSize(12, 12)
  button.icon:SetPoint("RIGHT", button.label, "LEFT", -5, 0)
  button.icon:SetVertexColor(UI.Unpack(UI.ThemeOf(block).button.text))
  button:SetScript("OnClick", function()
    if block.entry then
      onClick(block.entry)
    end
  end)
  button:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText(tip, 1, 1, 1, 1, true)
    GameTooltip:Show()
  end)
  button:SetScript("OnLeave", GameTooltip_Hide)
  button.codexProfRow = true
  button:Hide()
  return button
end

local BLOCK_W = 236
local BLOCK_H = BOX_PAD + 14 + 4 * ROW_STEP + BOX_PAD - 2 -- heading + three rows + the craft time

local function CreateBlock(parent)
  -- inside the game's profession window (it carries the game's own text and art): ink surfaces (Dawn)
  block = UI.Ink(CreateFrame("Button", nil, parent))
  block:SetSize(BLOCK_W, BLOCK_H)
  SlotBox(block)
  block.title = UI.Text(block, "head", 11, "accent")
  block.title:SetPoint("TOPLEFT", BOX_PAD, -BOX_PAD + 1)
  block.title:SetText(L["CODEX PROFIT"])
  block.cut = UI.Text(block, "body", 11, "muted")
  block.cut:SetPoint("TOPRIGHT", -BOX_PAD, -BOX_PAD + 1)
  block.cut:SetJustifyH("RIGHT")
  local top = -BOX_PAD - 16
  block.costLabel, block.cost = Line(block, top)
  block.valueLabel, block.value = Line(block, top - ROW_STEP)
  block.profitLabel, block.profit = Line(block, top - 2 * ROW_STEP)
  block.timeLabel, block.time = Line(block, top - 3 * ROW_STEP)
  block.costLabel:SetText(L["Reagent cost"])
  block.profitLabel:SetText(L["Profit"])
  block.timeLabel:SetText(L["Craft time"])
  block.note = UI.Text(block, "body", 12, "warn")
  block.note:SetPoint("TOPLEFT", block.valueLabel, "TOPLEFT", 0, 0)
  block.note:SetPoint("RIGHT", -BOX_PAD, 0)
  block.note:SetWordWrap(true)
  block:SetScript("OnEnter", BlockOnEnter)
  block:SetScript("OnLeave", GameTooltip_Hide)
  block:SetScript("OnClick", function()
    P.db.panel = not P.db.panel
    P.UpdatePanel()
    if GameTooltip:GetOwner() == block then
      BlockOnEnter(block)
    end
  end)
  block.codexProfRow = true
  block.searchButton = SearchButton(L["Search"], L["Search the auction house for this recipe's item. Results show in the Codex auction panel."], P.SearchItem)
  block.searchButton:SetPoint("BOTTOMLEFT", BOX_PAD, BOX_PAD - 2)
  block.reagentsButton = SearchButton(L["Reagents"], L["Search the auction house for every reagent of this recipe, also the ones you have. Results show in the Codex auction panel; opening one puts in the amount the recipe needs."], P.SearchReagents)
  block.reagentsButton:SetPoint("BOTTOMRIGHT", -BOX_PAD, BOX_PAD - 2)
  return block
end

-- Craft time (2026-11-29, the user's request): a recipe is a spell, and its cast time (C_Spell.GetSpellInfo
-- castTime, ms, no secret flag on Forever) is how long one craft takes. Seconds, or nil (instant, or not known).
function P.CraftTime(entry)
  local id = entry and entry.spellID
  if not id then
    return nil
  end
  local ms
  if C_Spell and C_Spell.GetSpellInfo then
    local ok, info = pcall(C_Spell.GetSpellInfo, id)
    ms = ok and type(info) == "table" and info.castTime or nil
  elseif GetSpellInfo then
    local ok, _, _, _, castTime = pcall(GetSpellInfo, id)
    ms = ok and castTime or nil
  end
  if type(ms) ~= "number" or (issecretvalue and issecretvalue(ms)) or ms <= 0 then
    return nil
  end
  return ms / 1000
end

-- "30 s", "2.5 s", "1:30", "1:02:05".
function P.TimeText(seconds)
  if seconds < 60 then
    local whole = math.floor(seconds + 0.5)
    local shown = math.abs(seconds - whole) < 0.05 and tostring(whole) or ("%.1f"):format(seconds)
    return shown .. " " .. L["s"]
  end
  local total = math.floor(seconds + 0.5)
  local hours, minutes, secs = math.floor(total / 3600), math.floor(total / 60) % 60, total % 60
  if hours > 0 then
    return ("%d:%02d:%02d"):format(hours, minutes, secs)
  end
  return ("%d:%02d"):format(minutes, secs)
end

-- The block's craft time: one craft, and all you can make now (the game's Create All count).
function P.CraftTimeText(entry)
  local seconds = P.CraftTime(entry)
  if not seconds then
    return nil
  end
  local count = tonumber(entry.numAvailable) or 0
  if count > 1 then
    return L["%s, all %d: %s"]:format(P.TimeText(seconds), count, P.TimeText(seconds * count))
  end
  return P.TimeText(seconds)
end

-- Shows the selected recipe's figures (full reagent cost, without Owned free).
function P.UpdateBlock()
  local provider = P.active
  if not block then
    return
  end
  local entry = provider and P.byKey[provider.GetSelectedKey()]
  if not (provider and P.db.block and entry) then
    block.entry = nil
    block:Hide()
    return
  end
  block.entry = entry
  block.cut:SetText(L["after %g%% AH cut"]:format(P.db.ahCut))
  -- at the auction house the box grows a row of search buttons
  local auction = P.AuctionOpen()
  local timeText = P.CraftTimeText(entry)
  block.time:SetText(timeText or "")
  block.timeLabel:SetShown(timeText ~= nil)
  block.time:SetShown(timeText ~= nil)
  local height = timeText and BLOCK_H or (BLOCK_H - ROW_STEP) -- (instant: no craft time row)
  block:SetHeight(auction and height + BUTTON_H + 6 or height)
  block.reagentsButton:SetShown(auction)
  block.searchButton:SetShown(auction)
  block.searchButton:SetEnabled(entry.itemID ~= nil)
  local cost = entry.fullCost
  local costText = (cost > 0 or not entry.fullCostMissing) and ns.Money(cost) or "|cff808080--|r"
  block.cost:SetText(costText .. (entry.fullCostMissing and "|cffff8000*|r" or ""))
  if entry.value then
    local made = entry.numMade ~= 1 and (" x%g"):format(entry.numMade) or ""
    block.valueLabel:SetText((entry.valueSource == "vendor" and L["Vendor value"] or L["AH value"]) .. made)
    block.value:SetText(ns.Money(entry.value))
    local profit = entry.value - cost
    local margin = cost > 0 and profit / cost or nil
    block.profit:SetText(P.Money(profit, true) .. (margin and ("  " .. P.Margin(margin)) or ""))
    block.note:Hide()
    for _, region in ipairs({ block.valueLabel, block.value, block.profitLabel, block.profit }) do
      region:Show()
    end
  else
    for _, region in ipairs({ block.valueLabel, block.value, block.profitLabel, block.profit }) do
      region:Hide()
    end
    block.note:SetText(L["No price yet - scan at the auction house."])
    block.note:Show()
  end
  -- under whatever the recipe shows (optional reagents, an enchant's item slot): placed again each time
  local parent = block:GetParent()
  if provider.PlaceBlock and parent then
    block:ClearAllPoints()
    provider.PlaceBlock(block, parent)
  end
  block:Show()
end

-- The profit list --------------------------------------------------------------------------------------------

-- Round-2 design: panel 564 wide (7px frame padding), a 40px title bar with a line under it, the table in one
-- inset box (8px below the title bar, 4px in) with a 24px header row whose sorted column is in the accent
-- colour, 20px rows, the filter row, and a 40px footer with "x / y priced" and the Shopping list button.
local COLUMNS = {
  { key = "name", label = L["Recipe"], width = 190, justify = "LEFT" },
  { key = "cost", label = L["Cost"], width = 66, justify = "RIGHT" },
  { key = "value", label = L["AH value"], width = 66, justify = "RIGHT" },
  { key = "profit", label = L["Profit"], width = 64, justify = "RIGHT" },
  { key = "margin", label = L["Margin"], width = 50, justify = "RIGHT" },
  { key = "skillCost", label = L["Per skill"], width = 56, justify = "RIGHT" },
}
-- The material tabs (Materials.lua: herbs, metal & stone, cloth, leather): the same width as the recipe columns.
local MATERIAL_COLUMNS = {
  { key = "name", label = L["Item"], width = 236, justify = "LEFT" },
  { key = "value", label = L["AH value"], width = 70, justify = "RIGHT" },
  { key = "vendor", label = L["Vendor"], width = 66, justify = "RIGHT" },
  { key = "owned", label = L["Owned"], width = 54, justify = "RIGHT" },
  { key = "worth", label = L["Worth"], width = 72, justify = "RIGHT" },
}
-- The Darkmoon tab (Darkmoon.lua): per deck its AH value, its eight cards bought one by one, the gain, how many
-- cards you have and what the missing ones cost.
local DARKMOON_COLUMNS = {
  { key = "name", label = L["Deck"], width = 168, justify = "LEFT" },
  { key = "value", label = L["AH value"], width = 66, justify = "RIGHT" },
  { key = "cards", label = L["Cards"], width = 66, justify = "RIGHT" },
  { key = "gain", label = L["Gain"], width = 64, justify = "RIGHT" },
  { key = "have", label = L["Have"], width = 50, justify = "RIGHT" },
  { key = "missing", label = L["To finish"], width = 78, justify = "RIGHT" },
}
-- every column key once: headers and row cells exist for all of them and are laid out per tab
local ALL_COLUMNS = {}
do
  local seen = {}
  for _, list in ipairs({ COLUMNS, MATERIAL_COLUMNS, DARKMOON_COLUMNS }) do
    for _, column in ipairs(list) do
      if not seen[column.key] then
        seen[column.key] = true
        ALL_COLUMNS[#ALL_COLUMNS + 1] = column
      end
    end
  end
end
local GAP, ICON, LEFTPAD = 6, 24, 4 -- ICON: the 16px row icon plus an 8px gap before the name
-- FILTER_H: two rows over the footer, the three filter checks and under them Min profit
local WIDTH, PAD, TITLE_H, HEADER_H, ROW_H, FOOTER_H, FILTER_H = 564, 7, 40, 24, 20, 40, 60
local FILTER_ROW = 26
local TAB_H = 26 -- the tab row under the title bar (UI.Tabs): Recipes, then the material kinds
local STANDALONE_H = 600 -- the list's height without a profession window (/codex herb)

-- The material kind of the open tab, or nil on the Recipes tab. Without a profession window only the material
-- tabs work, so the Recipes tab shows the first kind.
function P.MaterialKind()
  local kind = P.Materials.byKey[P.db and P.db.tab or ""]
  if kind or P.active then
    return kind
  end
  return P.Materials.KINDS[1]
end

local function SetSort(key)
  local db = P.db
  -- the material tabs keep a sort of their own
  local sortField, ascendingField = "sortKey", "ascending"
  if P.MaterialKind() then
    sortField, ascendingField = "materialSort", "materialAscending"
  end
  if db[sortField] == key then
    db[ascendingField] = not db[ascendingField]
  else
    db[sortField] = key
    db[ascendingField] = key == "name" or key == "skillCost" -- names and cost per point read best A / cheapest first
  end
  P.Refresh()
end

-- A row of a material tab: the item, then what it sells for and what yours are worth.
local function MaterialOnEnter(self, entry)
  GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
  if entry.link then
    GameTooltip:SetHyperlink(entry.link)
  elseif GameTooltip.SetItemByID then
    GameTooltip:SetItemByID(entry.itemID)
  else
    GameTooltip:SetText(entry.name, 1, 0.82, 0)
  end
  GameTooltip:AddLine(" ")
  if entry.value then
    GameTooltip:AddDoubleLine(L["AH value%s (after %g%% cut)"]:format("", P.db.ahCut), ns.Money(entry.value),
      1, 1, 1, 1, 1, 1)
    if entry.seen then
      GameTooltip:AddLine(L["Price seen %s ago"]:format(ns.Age(entry.seen)), 0.6, 0.6, 0.6)
    end
  else
    GameTooltip:AddLine(L["No auction price for the item yet"], 1, 0.5, 0.25)
  end
  if entry.vendor then
    GameTooltip:AddDoubleLine(L["Sells to a vendor for"], ns.Money(entry.vendor), 1, 1, 1, 1, 1, 1)
    if not entry.value or entry.vendor >= entry.value then
      GameTooltip:AddLine(L["A vendor pays more than the auction house"], 1, 0.82, 0, true)
    end
  end
  if entry.owned > 0 then
    GameTooltip:AddDoubleLine(L["Owned"], entry.owned, 1, 1, 1, 1, 1, 1)
    if entry.alts then
      GameTooltip:AddLine("   |cff909090" .. L["on your other characters: %s"]:format(P.AltText(entry.alts)) .. "|r",
        1, 1, 1, true)
    end
    if entry.worth then
      GameTooltip:AddDoubleLine(L["Worth"], ns.Money(entry.worth), 1, 1, 1, 1, 1, 1)
    end
  end
  GameTooltip:AddLine(L["Shift-click to link"], 0.5, 0.5, 0.5)
  GameTooltip:Show()
end

-- A deck of the Darkmoon tab: its value against its cards, each card with its price and how many you have, and
-- the trinket the Darkmoon Faire gives for it.
local function DarkmoonOnEnter(self, entry)
  GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
  if entry.link then
    GameTooltip:SetHyperlink(entry.link)
  elseif GameTooltip.SetItemByID then
    GameTooltip:SetItemByID(entry.itemID)
  else
    GameTooltip:SetText(entry.name, 1, 0.82, 0)
  end
  GameTooltip:AddLine(" ")
  if entry.value then
    GameTooltip:AddDoubleLine(L["AH value%s (after %g%% cut)"]:format("", P.db.ahCut), ns.Money(entry.value),
      1, 1, 1, 1, 1, 1)
    if entry.seen then
      GameTooltip:AddLine(L["Price seen %s ago"]:format(ns.Age(entry.seen)), 0.6, 0.6, 0.6)
    end
  else
    GameTooltip:AddLine(L["No auction price for the item yet"], 1, 0.5, 0.25)
  end
  GameTooltip:AddDoubleLine(L["The eight cards bought one by one"], P.Money(entry.cards), 1, 1, 1, 1, 1, 1)
  if entry.gain then
    GameTooltip:AddDoubleLine(L["Gain"], P.Money(entry.gain, true), 1, 1, 1, 1, 1, 1)
    if entry.gain < 0 then
      GameTooltip:AddLine(L["The cards cost more than the deck sells for."], 1, 0.82, 0, true)
    end
  end
  if entry.decks > 0 then
    GameTooltip:AddDoubleLine(L["Decks owned"], entry.decks, 1, 1, 1, 1, 1, 1)
    if entry.deckAlts then
      GameTooltip:AddLine("   |cff909090" .. L["on your other characters: %s"]:format(P.AltText(entry.deckAlts)) .. "|r",
        1, 1, 1, true)
    end
  end
  GameTooltip:AddLine(" ")
  GameTooltip:AddLine(L["Cards"], 1, 0.82, 0)
  for _, card in ipairs(entry.cardList) do
    local left = card.name
    local color = card.quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[card.quality]
    if color and color.hex then
      left = color.hex .. left .. "|r"
    end
    if card.owned > 0 then
      left = left .. " |cff40ff40" .. L["(have %d)"]:format(card.owned) .. "|r"
    end
    local right = card.auction and ns.Money(card.auction) or ("|cffff5050" .. L["no price"] .. "|r")
    GameTooltip:AddDoubleLine(left, right, 1, 1, 1, 1, 1, 1)
    if card.alts then
      GameTooltip:AddLine("   |cff909090" .. L["on your other characters: %s"]:format(P.AltText(card.alts)) .. "|r",
        1, 1, 1, true)
    end
  end
  GameTooltip:AddLine(" ")
  if entry.missingCount > 0 then
    GameTooltip:AddDoubleLine(L["To finish: %d card(s)"]:format(entry.missingCount), P.Money(entry.missing),
      1, 1, 1, 1, 1, 1)
    if entry.missingPartial then
      GameTooltip:AddLine(L["Some cards have no price, so the cost is too low"], 1, 0.5, 0, true)
    end
  else
    GameTooltip:AddLine(L["You have all eight cards: use the Ace to make the deck."], 0.25, 1, 0.25, true)
  end
  GameTooltip:AddLine(" ")
  GameTooltip:AddLine(L["The Darkmoon Faire gives for the deck:"], 1, 0.82, 0)
  local trinket = entry.trinket
  local trinketName = trinket.name
  local trinketColor = trinket.quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[trinket.quality]
  if trinketColor and trinketColor.hex then
    trinketName = trinketColor.hex .. trinketName .. "|r"
  end
  GameTooltip:AddDoubleLine(trinketName, trinket.value and ns.Money(trinket.value) or "", 1, 1, 1, 1, 1, 1)
  GameTooltip:AddLine(L["Shift-click to link"], 0.5, 0.5, 0.5)
  GameTooltip:Show()
end

local function RowOnClick(self, button)
  local entry = self.item
  if not entry then
    return
  end
  if entry.material then
    local insert = ChatEdit_InsertLink or (ChatFrameUtil and ChatFrameUtil.InsertLink)
    if button == "LeftButton" and IsModifiedClick and IsModifiedClick("CHATLINK") and entry.link and insert then
      insert(entry.link)
    end
    return
  end
  if button == "RightButton" then
    P.ChangeQueue(entry, IsShiftKeyDown() and -1 or 1)
    P.UpdatePanel()
    return
  end
  if IsModifiedClick and IsModifiedClick("CHATLINK") and entry.link then
    local insert = ChatEdit_InsertLink or (ChatFrameUtil and ChatFrameUtil.InsertLink)
    if insert and insert(entry.link) then
      return
    end
  end
  P.selectedKey = entry.key
  if P.active then
    P.active.Select(entry)
  end
  P.UpdatePanel()
end

local function RowOnEnter(self)
  local entry = self.item
  if not entry then
    return
  end
  if entry.darkmoon then
    DarkmoonOnEnter(self, entry)
    return
  end
  if entry.material then
    MaterialOnEnter(self, entry)
    return
  end
  GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
  GameTooltip:SetText(entry.name, 1, 0.82, 0)
  local raid = P.RaidKind(entry.itemID)
  if raid then
    GameTooltip:AddLine(raid == 2 and L["Raid supplies: fire resistance"] or L["Raid supplies"], 1, 0.5, 0.25)
  end
  for _, reagent in ipairs(entry.reagents) do
    local left, right = ReagentLine(reagent)
    if reagent.owned and reagent.owned > 0 then
      left = left .. " |cff40ff40" .. L["(have %d)"]:format(reagent.owned) .. "|r"
    end
    GameTooltip:AddDoubleLine(left, right, 1, 1, 1, 1, 1, 1)
    if reagent.ownedAlts then
      GameTooltip:AddLine("   |cff909090" .. L["on your other characters: %s"]:format(P.AltText(reagent.ownedAlts)) .. "|r",
        1, 1, 1, true)
    end
  end
  GameTooltip:AddLine(" ")
  GameTooltip:AddDoubleLine(entry.ownedFree and L["Cost to buy what you lack"] or L["Reagent cost"], P.Money(entry.cost),
    1, 1, 1, 1, 1, 1)
  if entry.valueSource == "vendor" then
    -- vendor mode: what a vendor pays for what one craft makes
    if entry.value then
      GameTooltip:AddDoubleLine(L["Vendor value"], ns.Money(entry.value), 1, 1, 1, 1, 1, 1)
      GameTooltip:AddDoubleLine(L["Profit"], P.Money(entry.profit, true), 1, 1, 1, 1, 1, 1)
    else
      GameTooltip:AddLine(L["A vendor doesn't buy the crafted item"], 1, 0.5, 0.25)
    end
  elseif entry.unitAH then
    local made = entry.numMade ~= 1 and (" x%g"):format(entry.numMade) or ""
    GameTooltip:AddDoubleLine(L["AH value%s (after %g%% cut)"]:format(made, P.db.ahCut), ns.Money(entry.value),
      1, 1, 1, 1, 1, 1)
    GameTooltip:AddDoubleLine(L["Profit"], P.Money(entry.profit, true), 1, 1, 1, 1, 1, 1)
    GameTooltip:AddLine(L["Price seen %s ago"]:format(ns.Age(entry.seen)), 0.6, 0.6, 0.6)
  else
    GameTooltip:AddLine(L["No auction price for the item yet"], 1, 0.5, 0.25)
  end
  AddDisenchantLines(entry)
  local listed = P.ListedText(entry)
  if listed then
    GameTooltip:AddLine(listed, 0.6, 0.6, 0.6, true)
  end
  if entry.missingReagents then
    GameTooltip:AddLine(L["Some reagents have no price, so the cost is too low"], 1, 0.5, 0)
  end
  if entry.skillChance then
    if entry.skillCost then
      GameTooltip:AddDoubleLine(L["Skill-up chance ~%d%%%s"]:format(entry.skillChance * 100, ""),
        P.Money(entry.skillCost) .. " " .. L["per point"], 1, 1, 1, 1, 1, 1)
    else
      GameTooltip:AddLine(L["Gray recipe: no more skill points"], 0.6, 0.6, 0.6)
    end
  end
  local queued = P.QueuedCount(entry)
  if queued > 0 then
    GameTooltip:AddLine((L["Queued: %d for the shopping list"]):format(queued), 0.4, 0.73, 1)
  end
  GameTooltip:AddLine(L["Click to select, Shift-click to link"], 0.5, 0.5, 0.5)
  GameTooltip:AddLine(L["Right-click to queue, Shift-right-click to unqueue"], 0.5, 0.5, 0.5)
  GameTooltip:Show()
end

-- Place a row's cells for a column list; the cells of the other list are hidden.
local function LayoutRow(row, columns)
  row.columns = columns
  local used = {}
  local x = LEFTPAD
  for index, column in ipairs(columns) do
    local cell = row.cells[column.key]
    used[column.key] = true
    cell:ClearAllPoints()
    if index == 1 then
      cell:SetPoint("LEFT", x + ICON, 0)
      cell:SetWidth(column.width - ICON)
      row.nameWidth = column.width - ICON
      row.badge:ClearAllPoints()
      row.badge:SetPoint("RIGHT", row, "LEFT", x + column.width, 0)
    else
      cell:SetPoint("LEFT", x, 0)
      cell:SetWidth(column.width)
    end
    cell:Show()
    x = x + column.width + GAP
  end
  for key, cell in pairs(row.cells) do
    if not used[key] then
      cell:Hide()
    end
  end
end

local function CreateRow(row)
  row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  row.codexProfRow = true -- Tooltip.lua leaves these alone
  row.icon = row:CreateTexture(nil, "ARTWORK")
  row.icon:SetSize(16, 16)
  row.icon:SetPoint("LEFT", LEFTPAD, 0)
  row.cells = {} -- one per column key; LayoutRow places them for the recipe or material columns
  for _, column in ipairs(ALL_COLUMNS) do
    local cell = UI.Text(row, "body", 12, "text")
    cell:SetJustifyH(column.justify)
    cell:SetWordWrap(false)
    row.cells[column.key] = cell
  end
  -- "[3] Q2" (craftable now, queued) at the right end of the name column, so a long name never pushes it out
  row.badge = UI.Text(row, "body", 12, "text")
  row.badge:SetJustifyH("RIGHT")
  row.badge:SetWordWrap(false)
  row.badge:Hide()
  LayoutRow(row, COLUMNS)
  row:SetScript("OnClick", RowOnClick)
  row:SetScript("OnEnter", RowOnEnter)
  row:SetScript("OnLeave", GameTooltip_Hide)
end

-- The badge beside the name ("[3] Q2"), or none; the name gets the rest of the column and is cut there.
local function SetNameBadge(row, text)
  local name, badge = row.cells.name, row.badge
  local width = row.nameWidth or name:GetWidth()
  if not text then
    badge:SetText("")
    badge:Hide()
    name:SetWidth(width)
    return
  end
  badge:SetText(text)
  badge:Show()
  local used = badge:GetStringWidth() or 0
  if used <= 0 then -- not drawn yet: about 6 px a character at this size
    used = #text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") * 6
  end
  name:SetWidth(math.max(20, width - used - 4))
end

local function UpdateMaterialRow(row, entry)
  SetNameBadge(row, nil)
  row.icon:SetTexture(entry.icon)
  row.cells.name:SetText(entry.name)
  -- the item's quality colour, kept readable on a light theme (Dawn); else the theme's bright
  local theme = ns.UI.ThemeOf(row)
  local quality = entry.quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[entry.quality]
  local color = quality and { quality.r, quality.g, quality.b } or theme.bright
  if theme.light then
    color = ns.ReadableColor(color, ns.Ground(theme))
  end
  row.cells.name:SetTextColor(color[1], color[2], color[3])
  row.cells.value:SetText(P.ShortMoney(entry.value))
  row.cells.vendor:SetText(P.ShortMoney(entry.vendor))
  row.cells.owned:SetText(entry.owned > 0 and entry.owned or "")
  row.cells.worth:SetText(entry.worth and P.ShortMoney(entry.worth) or "")
  row.selected:Hide()
end

-- "*" after an amount that leaves out cards without a price
local PARTIAL = "|cffff8000*|r"

local function UpdateDarkmoonRow(row, entry)
  SetNameBadge(row, nil)
  row.icon:SetTexture(entry.icon)
  row.cells.name:SetText(entry.name)
  local theme = ns.UI.ThemeOf(row)
  local quality = entry.quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[entry.quality]
  local color = quality and { quality.r, quality.g, quality.b } or theme.bright
  if theme.light then
    color = ns.ReadableColor(color, ns.Ground(theme))
  end
  row.cells.name:SetTextColor(color[1], color[2], color[3])
  row.cells.value:SetText(P.ShortMoney(entry.value))
  row.cells.cards:SetText(P.ShortMoney(entry.cards) .. (entry.cardsPartial and PARTIAL or ""))
  row.cells.gain:SetText(P.ShortMoney(entry.gain))
  row.cells.have:SetText((entry.have == 8 and "|cff40ff40%d/8|r" or "%d/8"):format(entry.have))
  if entry.missingCount == 0 then
    row.cells.missing:SetText("|cff40ff40" .. L["Ready##deck"] .. "|r")
  else
    row.cells.missing:SetText(P.ShortMoney(entry.missing) .. (entry.missingPartial and PARTIAL or ""))
  end
  row.selected:Hide()
end

local function UpdateRow(row, entry)
  local columns = entry.darkmoon and DARKMOON_COLUMNS or (entry.material and MATERIAL_COLUMNS or COLUMNS)
  if row.columns ~= columns then
    LayoutRow(row, columns)
  end
  if entry.darkmoon then
    UpdateDarkmoonRow(row, entry)
    return
  end
  if entry.material then
    UpdateMaterialRow(row, entry)
    return
  end
  row.icon:SetTexture(entry.icon)
  local badge = {}
  if entry.numAvailable > 0 then
    badge[#badge + 1] = "|cff80ff80[" .. entry.numAvailable .. "]|r"
  end
  local queued = P.QueuedCount(entry)
  if queued > 0 then
    badge[#badge + 1] = "|cff66bbffQ" .. queued .. "|r"
  end
  if entry.deGain then
    badge[#badge + 1] = "|cffbf99f2" .. L["DE##disenchant"] .. "|r"
  end
  SetNameBadge(row, #badge > 0 and table.concat(badge, " ") or nil)
  row.cells.name:SetText(entry.name)
  -- the recipe's difficulty colour (the game's), kept readable on a light theme (Dawn); else the theme's bright
  local theme = ns.UI.ThemeOf(row)
  local color = entry.color and { entry.color.r, entry.color.g, entry.color.b } or theme.bright
  if theme.light then
    color = ns.ReadableColor(color, ns.Ground(theme))
  end
  row.cells.name:SetTextColor(color[1], color[2], color[3])
  local warning = entry.missingReagents and "|cffff8000*|r" or ""
  -- compact money here ("1g 17s", "94s 72c"); the row tooltip has the full amounts
  row.cells.cost:SetText(P.ShortMoney(entry.cost) .. warning)
  row.cells.value:SetText(P.ShortMoney(entry.value))
  row.cells.profit:SetText(P.ShortMoney(entry.profit))
  row.cells.margin:SetText(P.Margin(entry.margin))
  row.cells.skillCost:SetText(entry.skillCost and (P.ShortMoney(entry.skillCost) .. warning) or P.ShortMoney(nil))
  row.selected:SetShown(entry.key == (P.selectedKey or (P.active and P.active.GetSelectedKey())))
end

local function Check(parent, label, key, tip)
  local check = UI.Check(parent, label)
  check:SetHitRectInsets(0, -(check.label:GetStringWidth() + 4), 0, 0)
  check.key = key
  check:SetScript("OnClick", function(self)
    P.db[key] = self:GetChecked() and true or false
    P.Refresh()
  end)
  check:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOPLEFT")
    GameTooltip:SetText(tip, 1, 1, 1, 1, true)
    GameTooltip:Show()
  end)
  check:SetScript("OnLeave", GameTooltip_Hide)
  return check
end

local MIN_TIP = L["Hide recipes that earn less than this per craft (after the auction house cut), every recipe that loses money, and recipes without an auction price."]
  .. " " .. L["At 0 only losses and break-even recipes are hidden."]

-- The Min profit box: Enter or clicking elsewhere applies the amount (and turns the filter on), Escape undoes.
local function ApplyMinProfit(box)
  local db = P.db
  local amount = P.ParseMoney(box:GetText())
  if box.edited and amount and (amount ~= db.minProfit or not db.minProfitOn) then
    db.minProfit, db.minProfitOn = amount, true
    P.Refresh()
  end
  box.edited = false
  box:SetText(P.PlainMoney(db.minProfit))
end

local function CreatePanel(parent)
  local theme = ns.Theme()
  panel = CreateFrame("Frame", nil, parent)
  panel:SetWidth(WIDTH)
  panel:EnableMouse(true)
  UI.Panel(panel, { cornerSize = 14 })

  panel.title = UI.Heading(panel, L["Profit"], 16)
  panel.title:SetPoint("LEFT", panel, "TOPLEFT", PAD + 12, -PAD - TITLE_H / 2)
  local close = UI.CloseButton(panel)
  close:SetSize(24, 24)
  close:SetPoint("RIGHT", panel, "TOPRIGHT", -PAD - 6, -PAD - TITLE_H / 2)
  close:SetScript("OnClick", function()
    if P.active then
      P.db.panel = false
    end
    P.standalone = false
    P.UpdatePanel()
  end)
  panel.close = close
  -- standing alone (no profession window) the list moves with its holder window (P.ShowMaterials)
  panel:RegisterForDrag("LeftButton")
  panel:SetScript("OnDragStart", function()
    local holder = panel:GetParent()
    if P.standalone and holder and holder.codexMaterials then
      holder:StartMoving()
    end
  end)
  panel:SetScript("OnDragStop", function()
    local holder = panel:GetParent()
    if holder and holder.codexMaterials then
      holder:GetScript("OnDragStop")(holder)
    end
  end)
  -- crafting cooldowns of all your characters (Cooldowns.lua): hover for the list, click to print it
  local clock = CreateFrame("Button", nil, panel)
  clock:SetSize(20, 20)
  clock:SetPoint("RIGHT", close, "LEFT", -8, 0)
  clock.icon = clock:CreateTexture(nil, "ARTWORK")
  clock.icon:SetAllPoints()
  clock.icon:SetTexture("Interface\\Icons\\INV_Misc_PocketWatch_01")
  clock.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  clock:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
  clock.count = UI.Text(clock, "body", 11, "good")
  clock.count:SetPoint("BOTTOMRIGHT", 3, -3)
  clock:SetScript("OnClick", P.PrintCooldowns)
  clock:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOMRIGHT")
    GameTooltip:SetText(L["Crafting cooldowns"], 1, 0.82, 0)
    P.AddCooldownLines(GameTooltip)
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine(L["Click to print the list in chat (also /codex cooldowns)."], 0.5, 0.5, 0.5, true)
    GameTooltip:Show()
  end)
  clock:SetScript("OnLeave", GameTooltip_Hide)
  clock.codexProfRow = true
  panel.clock = clock
  -- the leveling route (RouteWindow.lua): the cheapest way to raise a profession's skill
  local route = CreateFrame("Button", nil, panel)
  route:SetSize(20, 20)
  route:SetPoint("RIGHT", clock, "LEFT", -8, 0)
  route.icon = route:CreateTexture(nil, "ARTWORK")
  route.icon:SetAllPoints()
  route.icon:SetTexture("Interface\\Icons\\INV_Misc_Map_01")
  route.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  route:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
  route:SetScript("OnClick", function()
    P.RouteWindow.Toggle()
  end)
  route:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOMRIGHT")
    GameTooltip:SetText(L["Leveling route"], 1, 0.82, 0)
    GameTooltip:AddLine(L["The cheapest way to raise a profession's skill with recipes you know or can learn at a trainer."], 1, 1, 1, true)
    GameTooltip:AddLine(L["Click to open (also /codex route)."], 0.5, 0.5, 0.5, true)
    GameTooltip:Show()
  end)
  route:SetScript("OnLeave", GameTooltip_Hide)
  panel.route = route
  local titleLine = UI.Divider(panel)
  titleLine:SetPoint("TOPLEFT", PAD, -PAD - TITLE_H)
  titleLine:SetPoint("TOPRIGHT", -PAD, -PAD - TITLE_H)
  UI.SetColor(titleLine, theme.inset.line) -- design token: line

  -- tabs: Recipes (needs a profession window), then each material kind by the game's own name
  local tabList = { { id = "recipes", text = L["Recipes"] } }
  for _, kind in ipairs(P.Materials.KINDS) do
    tabList[#tabList + 1] = { id = kind.key, text = P.Materials.KindName(kind) }
  end
  tabList[#tabList + 1] = { id = "darkmoon", text = P.Materials.KindName(P.Darkmoon.KIND) }
  panel.tabs = UI.Tabs(panel, tabList, function(id)
    if panel.selectingTab then
      return
    end
    if id ~= "recipes" or P.active then
      P.db.tab = id
    end
    P.Refresh()
  end)
  panel.tabs:SetPoint("TOPLEFT", PAD + 4, -PAD - TITLE_H - 4)
  panel.tabs:SetPoint("TOPRIGHT", -PAD - 4, -PAD - TITLE_H - 4)
  local materialTip = L["What each one sells for at the auction house and at a vendor, and what yours are worth. No crafting needed."]
  for id, button in pairs(panel.tabs.buttons) do
    button:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_TOP")
      GameTooltip:SetText(self.label:GetText(), 1, 0.82, 0)
      if id == "recipes" then
        GameTooltip:AddLine(L["The recipes of the open profession window, sorted by profit."], 1, 1, 1, true)
        if not P.active then
          GameTooltip:AddLine(L["Open a profession window to see its recipes."], 1, 0.5, 0.25, true)
        end
      elseif id == "darkmoon" then
        GameTooltip:AddLine(L["Darkmoon Faire decks: what a deck sells for against its eight cards bought one by one, the cards you have and what the missing ones cost."],
          1, 1, 1, true)
      else
        GameTooltip:AddLine(materialTip, 1, 1, 1, true)
      end
      GameTooltip:Show()
    end)
    button:SetScript("OnLeave", GameTooltip_Hide)
  end

  -- the table: one box with the header row on top and the list under it
  local box = CreateFrame("Frame", nil, panel)
  box:SetPoint("TOPLEFT", PAD + 4, -PAD - TITLE_H - 8 - TAB_H)
  box:SetPoint("BOTTOMRIGHT", -PAD - 4, PAD + FOOTER_H + FILTER_H)
  local headerFill = box:CreateTexture(nil, "BACKGROUND", nil, -6)
  headerFill:SetPoint("TOPLEFT")
  headerFill:SetPoint("TOPRIGHT")
  headerFill:SetHeight(HEADER_H)
  UI.SetColor(headerFill, theme.inset.fill)
  local boxLines = ns.T.Outline(box, 0, theme.inset.line, 1, "BORDER")
  ns.T.ColorLines(boxLines, theme.inset.line, theme.inset.line[4])
  panel.box = box

  panel.headers = {} -- by column key; LayoutHeaders places the recipe or the material ones
  for _, column in ipairs(ALL_COLUMNS) do
    local header = CreateFrame("Button", nil, box)
    header:SetHeight(HEADER_H)
    header.key, header.justify = column.key, column.justify
    header.label = UI.Text(header, "body", 11, "muted")
    header.label:SetJustifyH(column.justify)
    header.label:SetPoint("TOPLEFT", column.key == "name" and (ICON + LEFTPAD) or 0, 0)
    header.label:SetPoint("BOTTOMRIGHT", column.justify == "RIGHT" and -11 or 0, 0)
    header.arrow = header:CreateTexture(nil, "OVERLAY")
    header.arrow:SetTexture("Interface\\Buttons\\UI-SortArrow")
    header.arrow:SetSize(9, 8)
    if column.justify ~= "LEFT" then
      header.arrow:SetPoint("RIGHT")
    end
    header:SetScript("OnClick", function(self)
      SetSort(self.key)
    end)
    panel.headers[column.key] = header
  end

  panel.list = UI.List(box, { rowHeight = ROW_H, CreateRow = CreateRow, UpdateRow = UpdateRow })
  panel.list:SetPoint("TOPLEFT", 0, -HEADER_H)
  panel.list:SetPoint("BOTTOMRIGHT", 0, 0)

  panel.craftable = Check(panel, L["Craftable now"], "craftableOnly", L["Only show recipes you have the reagents for right now."])
  panel.craftable:SetPoint("BOTTOMLEFT", PAD + 6, PAD + FOOTER_H + 6 + FILTER_ROW)
  panel.priced = Check(panel, L["Has AH price"], "hideUnpriced", L["Hide recipes whose item has no Codex auction price."])
  panel.priced:SetPoint("LEFT", panel.craftable.label, "RIGHT", 22, 0)
  local ownedTip = L["Count reagents already in your bags and bank as free, so Cost and Profit show what crafting from your own stock earns."]
  panel.owned = Check(panel, L["Owned free"], "ownedFree", ownedTip)
  panel.owned:SetPoint("LEFT", panel.priced.label, "RIGHT", 22, 0)
  panel.raid = Check(panel, L["Raid"], "raidOnly",
    L["Only recipes that make raid supplies: flasks, elixirs, potions, food that makes you well fed, weapon stones and oils, armor kits, bombs, bandages, and gear with fire resistance."])
  panel.raid:SetPoint("LEFT", panel.owned.label, "RIGHT", 22, 0)
  panel.owned:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOPLEFT")
    GameTooltip:SetText(ownedTip, 1, 1, 1, 1, true)
    if P.db.ownedAlts then
      local source = P.AltSource()
      if source == "bags" then
        GameTooltip:AddLine(L["Also counts your other characters' bags and bank (from Codex's bag records)."], 0.6, 0.6, 0.6, true)
      elseif source == "syndicator" then
        GameTooltip:AddLine(L["Also counts your other characters' bags, bank and mail (from Syndicator)."], 0.6, 0.6, 0.6, true)
      else
        GameTooltip:AddLine(L["Your other characters are counted with the Bags module on, or with Syndicator."], 1, 0.5, 0.25, true)
      end
    end
    GameTooltip:Show()
  end)

  panel.minProfit = Check(panel, L["Min profit"], "minProfitOn", MIN_TIP)
  panel.minProfit:SetPoint("BOTTOMLEFT", PAD + 6, PAD + FOOTER_H + 6)
  panel.minProfit:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOPLEFT")
    GameTooltip:SetText(MIN_TIP, 1, 1, 1, 1, true)
    if P.db.minProfitOn then
      GameTooltip:AddLine((L["Hides %d of %d recipes."]):format(P.minHidden or 0, P.minTotal or 0), 0.25, 1, 0.25, true)
    end
    GameTooltip:Show()
  end)
  local box = UI.EditBox(panel, 76, 20)
  box:SetMaxLetters(16)
  box:SetPoint("LEFT", panel.minProfit.label, "RIGHT", 10, 0)
  box:SetScript("OnTextChanged", function(self, userInput)
    if userInput then
      self.edited = true
    end
  end)
  box:SetScript("OnEnterPressed", function(self)
    ApplyMinProfit(self)
    self:ClearFocus()
  end)
  box:SetScript("OnEditFocusLost", ApplyMinProfit)
  box:SetScript("OnEscapePressed", function(self)
    self.edited = false
    self:ClearFocus()
  end)
  box:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOPLEFT")
    GameTooltip:SetText(L["Min profit per craft"], 1, 0.82, 0)
    GameTooltip:AddLine(L["Type an amount like 50s, 1g or 1g 50s (a plain number is silver), then press Enter."],
      1, 1, 1, true)
    GameTooltip:Show()
  end)
  box:SetScript("OnLeave", GameTooltip_Hide)
  panel.minBox = box

  panel.often = Check(panel, L["Often listed"], "listedOften",
    L["Only recipes whose item Codex saw up for sale on at least half the days it scanned in the last 14 (every recipe stays until Codex has scanned on 3 days). Codex sees listings, not sales."])
  panel.often:SetPoint("LEFT", box, "RIGHT", 22, 0)
  -- vendor mode: value = what a vendor pays (the game's sell price) instead of the auction house
  panel.vendor = Check(panel, L["Vendor"], "vendorMode",
    L["Value crafted items at what a vendor pays for them instead of their auction price. The list, its sort and the profession window's profit tags follow it."])
  panel.vendor:SetPoint("LEFT", panel.often.label, "RIGHT", 22, 0)

  -- the material tabs' filter
  panel.ownedOnly = Check(panel, L["Owned only"], "materialsOwnedOnly",
    L["Only show items in your bags and bank (and on your other characters when Owned free counts them)."])
  panel.ownedOnly:SetPoint("BOTTOMLEFT", PAD + 6, PAD + FOOTER_H + 6 + FILTER_ROW)

  panel.shopping = UI.Button(panel, 150, 26, L["Shopping list"])
  panel.shopping:SetPoint("BOTTOMRIGHT", -PAD - 4, PAD + 7)
  panel.shopping:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  panel.shopping:SetScript("OnClick", function(_, button)
    if button == "RightButton" then
      P.ClearQueue()
    else
      P.CreateShoppingList()
    end
    P.UpdatePanel()
  end)
  panel.shopping:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText(L["Codex shopping list"], 1, 0.82, 0)
    GameTooltip:AddLine(L["Right-click recipes to queue crafts, then click here."], 1, 1, 1, true)
    GameTooltip:AddLine(L["Writes the reagents you still need (minus your bags and bank) to the Codex shopping list \"%s\". At the auction house, click it in the Codex panel to search."]:format(P.LIST_NAME), 1, 1, 1, true)
    local toBuy, toCraft = P.ReagentsToBuy()
    if #toBuy > 0 then
      GameTooltip:AddLine(" ")
      for _, reagent in ipairs(toBuy) do
        GameTooltip:AddDoubleLine(reagent.name or ("item:" .. tostring(reagent.itemID)), reagent.count, 1, 1, 1, 1, 1, 1)
      end
    end
    if #toCraft > 0 then
      GameTooltip:AddLine(" ")
      GameTooltip:AddLine(L["Craft first (their reagents are in the list):"], 1, 0.82, 0)
      for _, reagent in ipairs(toCraft) do
        GameTooltip:AddDoubleLine(reagent.name or ("item:" .. tostring(reagent.itemID)),
          ("%dx %s"):format(reagent.count, reagent.recipe or "?"), 1, 1, 1, 0.6, 0.6, 0.6)
      end
    end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine(L["Right-click to clear the queue"], 0.6, 0.6, 0.6)
    GameTooltip:Show()
  end)
  panel.shopping:SetScript("OnLeave", GameTooltip_Hide)

  panel.status = UI.Text(panel, "body", 12, "muted")
  panel.status:SetPoint("LEFT", panel, "BOTTOMLEFT", PAD + 8, PAD + FOOTER_H / 2)
  panel.status:SetPoint("RIGHT", panel.shopping, "LEFT", -8, 0)
  -- hovering the status line: which filters hide how many recipes
  local statusHover = CreateFrame("Frame", nil, panel)
  statusHover:SetAllPoints(panel.status)
  statusHover:EnableMouse(true)
  statusHover:SetScript("OnEnter", function(self)
    local hidden = P.hidden
    if not (hidden and hidden.total > 0 and not P.MaterialKind()) then
      return
    end
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:AddLine(L["Recipes your filters hide"])
    for _, reason in ipairs({ { "window", L["The profession window's search or filters"] }, { "craftable", L["Craftable now"] },
      { "priced", L["Has AH price"] }, { "raid", L["Raid"] }, { "often", L["Often listed"] }, { "min", L["Min profit"] } }) do
      if hidden[reason[1]] > 0 then
        GameTooltip:AddDoubleLine(reason[2], hidden[reason[1]], 1, 1, 1, 1, 0.82, 0)
      end
    end
    GameTooltip:Show()
  end)
  statusHover:SetScript("OnLeave", function()
    GameTooltip:Hide()
  end)
  panel.statusHover = statusHover
  panel.recipeControls = { panel.craftable, panel.priced, panel.owned, panel.raid, panel.minProfit, panel.minBox,
    panel.often, panel.vendor, panel.shopping }
  return panel
end

-- Place the headers of a column list (recipe or material); the others are hidden.
local function LayoutHeaders(columns)
  if panel.columns == columns then
    return
  end
  panel.columns = columns
  local used = {}
  local x = 2 + LEFTPAD -- the list's rows start 2px in
  for _, column in ipairs(columns) do
    local header = panel.headers[column.key]
    used[column.key] = true
    header:ClearAllPoints()
    header:SetPoint("TOPLEFT", column.key == "name" and (x - LEFTPAD) or x, 0)
    header:SetWidth(column.width)
    header.label:SetText(column.label)
    if column.justify == "LEFT" then
      header.arrow:ClearAllPoints()
      header.arrow:SetPoint("LEFT", header, "LEFT", ICON + LEFTPAD + header.label:GetStringWidth() + 3, 0)
    end
    header:Show()
    x = x + column.width + GAP
  end
  for key, header in pairs(panel.headers) do
    if not used[key] then
      header:Hide()
    end
  end
end

local function ShowSort(sortKey, ascending)
  for _, header in pairs(panel.headers) do
    local sorted = header.key == sortKey
    header.label:SetTextColor(UI.Unpack(ns.Theme()[sorted and "accent" or "muted"]))
    if header.justify == "RIGHT" then
      -- flush with the numbers under it; the sorted column makes room for its arrow
      header.label:SetPoint("BOTTOMRIGHT", sorted and -11 or 0, 0)
    end
    if sorted then
      header.arrow:SetTexCoord(0, 0.5625, ascending and 1 or 0, ascending and 0 or 1)
      header.arrow:SetVertexColor(UI.Unpack(ns.Theme().accent))
      header.arrow:Show()
    else
      header.arrow:Hide()
    end
  end
end

-- While the game's item list is read (once per game build): the share read so far, then the full list.
local function OnMaterialScan()
  if not (panel and panel:IsShown() and P.MaterialKind()) then
    return
  end
  local progress = P.Materials.Progress()
  if progress then
    panel.status:SetText(L["Reading the game's item list... %d%%"]:format(math.floor(progress * 100)))
  else
    P.UpdatePanel()
  end
end

-- The Darkmoon tab: one row per deck (Darkmoon.lua), always all of them unless Owned only is on.
local function UpdateDarkmoon()
  local db = P.db
  local all, shown, priced = P.Darkmoon.Entries(), {}, 0
  for _, entry in ipairs(all) do
    if entry.value then
      priced = priced + 1
    end
    if not db.materialsOwnedOnly or entry.owned > 0 then
      shown[#shown + 1] = entry
    end
  end
  P.Materials.Sort(shown, db.materialSort, db.materialAscending)
  panel.list:SetItems(shown)
  if priced == 0 then
    panel.status:SetText("|cffff8000" .. L["No price yet - scan at the auction house."] .. "|r")
  else
    panel.status:SetText(L["%d / %d priced"]:format(priced, #all))
  end
end

local function UpdateMaterials(kind)
  local db = P.db
  local M = P.Materials
  panel.title:SetText(L["Profit · %s"]:format(M.KindName(kind)))
  panel.ownedOnly:SetChecked(db.materialsOwnedOnly)
  ShowSort(db.materialSort, db.materialAscending)
  if kind.darkmoon then
    UpdateDarkmoon()
    return
  end
  if not M.Ready() then
    M.Scan(OnMaterialScan)
    local progress = M.Progress()
    panel.status:SetText(progress and L["Reading the game's item list... %d%%"]:format(math.floor(progress * 100)) or "")
    panel.list:SetItems({})
    return
  end
  local all, shown, priced = M.Entries(kind), {}, 0
  for _, entry in ipairs(all) do
    if entry.value then
      priced = priced + 1
    end
    if not db.materialsOwnedOnly or entry.owned > 0 then
      shown[#shown + 1] = entry
    end
  end
  M.Sort(shown, db.materialSort, db.materialAscending)
  panel.list:SetItems(shown)
  if priced == 0 then
    panel.status:SetText("|cffff8000" .. L["No price yet - scan at the auction house."] .. "|r")
  else
    panel.status:SetText(L["%d / %d priced"]:format(priced, #all))
  end
end

function P.UpdatePanel()
  if not panel then
    return
  end
  local db = P.db
  -- the list's own window (no profession window) closes with the list
  local window = P.MaterialsWindow()
  if window and window:IsShown() and not P.standalone then
    window:Hide()
  end
  if not ((P.active and db.panel) or P.standalone) then
    panel:Hide()
    return
  end
  panel:Show()
  local kind = P.MaterialKind()
  panel.selectingTab = true
  panel.tabs:Select(kind and kind.key or "recipes")
  panel.selectingTab = false
  panel.tabs.buttons.recipes:SetAlpha(P.active and 1 or 0.45)
  for _, control in ipairs(panel.recipeControls) do
    control:SetShown(not kind)
  end
  panel.ownedOnly:SetShown(kind ~= nil)
  LayoutHeaders(kind and (kind.darkmoon and DARKMOON_COLUMNS or MATERIAL_COLUMNS) or COLUMNS)
  local ready = P.ReadyCooldowns()
  panel.clock.count:SetText(ready > 0 and ready or "")
  if kind then
    UpdateMaterials(kind)
    return
  end
  panel.title:SetText(L["Profit · %s"]:format(P.title or L["Profession"])) -- "Profit · Blacksmithing"
  panel.craftable:SetChecked(db.craftableOnly)
  panel.priced:SetChecked(db.hideUnpriced)
  panel.owned:SetChecked(db.ownedFree)
  panel.raid:SetChecked(db.raidOnly)
  panel.minProfit:SetChecked(db.minProfitOn)
  panel.often:SetChecked(db.listedOften)
  panel.vendor:SetChecked(db.vendorMode)
  panel.headers.value.label:SetText(db.vendorMode and L["Vendor value"] or L["AH value"])
  if not panel.minBox:HasFocus() then
    panel.minBox:SetText(P.PlainMoney(db.minProfit))
  end
  ShowSort(db.sortKey, db.ascending)
  panel.list:SetItems(P.shown)
  if #P.all > 0 and (P.priced or 0) == 0 and db.vendorMode then
    panel.status:SetText("|cffff8000" .. L["No vendor prices yet"] .. "|r")
  elseif #P.all > 0 and (P.priced or 0) == 0 then
    panel.status:SetText("|cffff8000" .. L["No price yet - scan at the auction house."] .. "|r")
  else
    panel.status:SetText(L["%d / %d priced"]:format(P.priced or 0, #P.all))
  end
  if P.hidden and P.hidden.total > 0 then
    panel.status:SetText(panel.status:GetText() .. "  |cffffd100" .. L["%d hidden"]:format(P.hidden.total) .. "|r")
  end
  local total = P.QueueTotal()
  panel.shopping:SetText(total > 0 and (L["Shopping list (%d)"]):format(total) or L["Shopping list"])
end

-- Docking --------------------------------------------------------------------------------------------------
-- Forever's profession window has round profession tabs sticking out of its right edge. The list docks to
-- the right of whatever the window shows there (its children and grandchildren that reach past its right
-- edge); with no room on the right it docks on the left of the window instead.

local function Number(fn, frame)
  local ok, value = pcall(fn, frame)
  if ok and type(value) == "number" and P.Readable(value) then
    return value
  end
end

-- How far the window's own parts (side tabs) reach past its right edge, in the window's coordinates.
function P.RightOverhang(frame)
  local right = frame.GetRight and Number(frame.GetRight, frame)
  if not right then
    return 0
  end
  local reach = right
  local function Walk(parent, depth)
    if not parent.GetChildren then
      return
    end
    for _, child in ipairs({ parent:GetChildren() }) do
      if child ~= panel and child.IsShown and child:IsShown() then
        local childRight = Number(child.GetRight, child)
        local childLeft = Number(child.GetLeft, child)
        -- a part that starts inside or just at the edge (not a separate window docked further away)
        if childRight and childLeft and childRight > reach and childLeft < right + 40 then
          local scale = (Number(child.GetEffectiveScale, child) or 1) / (Number(frame.GetEffectiveScale, frame) or 1)
          reach = math.max(reach, childRight * scale)
        end
        if depth < 2 then
          Walk(child, depth + 1)
        end
      end
    end
  end
  Walk(frame, 1)
  -- Forever's side tabs by name (as other Forever addons find them): the overview tab, one tab per
  -- profession, and the side bar some of them sit on
  if frame == ProfessionsFrame then
    local tabs = { frame.ProfessionsOverviewTab }
    for _, tab in ipairs(type(frame.rightProfessionTabs) == "table" and frame.rightProfessionTabs or {}) do
      tabs[#tabs + 1] = tab
    end
    local sideBar = ProfessionsFrameTabSideBar
    if type(sideBar) == "table" and sideBar.GetChildren then
      tabs[#tabs + 1] = sideBar
      Walk(sideBar, 2)
    end
    for _, tab in ipairs(tabs) do
      if type(tab) == "table" and tab.IsShown and tab:IsShown() then
        local tabRight = Number(tab.GetRight, tab)
        if tabRight then
          local scale = (Number(tab.GetEffectiveScale, tab) or 1) / (Number(frame.GetEffectiveScale, frame) or 1)
          reach = math.max(reach, tabRight * scale)
        end
      end
    end
  end
  return math.max(0, math.ceil(reach - right))
end

function P.PlacePanel(provider)
  if not panel then
    return
  end
  local frame = provider.GetFrame()
  local x = provider.dockX + P.RightOverhang(frame)
  local bottom = provider.dockY == 0 and 0 or 72
  local right = Number(frame.GetRight, frame)
  local left = Number(frame.GetLeft, frame)
  local screen = UIParent and Number(UIParent.GetRight, UIParent)
  local scale = (Number(frame.GetEffectiveScale, frame) or 1) / ((UIParent and Number(UIParent.GetEffectiveScale, UIParent)) or 1)
  panel:ClearAllPoints()
  if right and left and screen and (right + x + panel:GetWidth()) * scale > screen and left * scale > panel:GetWidth() * scale then
    -- no room on the right: dock on the left of the window
    panel:SetPoint("TOPRIGHT", frame, "TOPLEFT", -2, provider.dockY)
    panel:SetPoint("BOTTOMRIGHT", frame, "BOTTOMLEFT", -2, bottom)
    P.panelSide = "left"
  else
    panel:SetPoint("TOPLEFT", frame, "TOPRIGHT", x, provider.dockY)
    panel:SetPoint("BOTTOMLEFT", frame, "BOTTOMRIGHT", x, bottom)
    P.panelSide = "right"
  end
  panel:SetClampedToScreen(true)
end

-- Attaching to a window ---------------------------------------------------------------------------------------

local function Attach(provider)
  local frame = provider.GetFrame()
  if not hooked[provider] then
    -- false while the window's parts aren't there yet: tried again next time
    hooked[provider] = provider.Hook(function()
      if P.active == provider then
        P.selectedKey = nil
        P.UpdateBlock()
        if panel and panel:IsShown() then
          panel.list:Refresh()
        end
      end
    end)
  end
  if not hooked[frame] then
    hooked[frame] = true
    frame:HookScript("OnHide", function()
      P.Deactivate(provider)
    end)
  end

  local blockParent = provider.BlockParent()
  if blockParent then
    if not block then
      CreateBlock(blockParent)
    end
    block:SetParent(blockParent)
    block:ClearAllPoints()
    provider.PlaceBlock(block, blockParent)
    pcall(function()
      block:SetFrameLevel((blockParent:GetFrameLevel() or 1) + 20)
    end)
  end

  if not panel then
    CreatePanel(frame)
  end
  P.standalone = false
  if P.MaterialsWindow() then
    P.MaterialsWindow():Hide()
  end
  panel:SetParent(frame)
  P.PlacePanel(provider)
  -- the window may add its side tabs a moment after it shows
  C_Timer.After(0.5, function()
    if P.active == provider then
      P.PlacePanel(provider)
    end
  end)
end

function P.Activate(provider)
  if not provider or not provider.IsAvailable() or not provider.GetFrame() then
    return false
  end
  P.active = provider
  P.selectedKey = nil
  Attach(provider)
  P.Refresh()
  return true
end

function P.Deactivate(provider)
  if P.active ~= provider then
    return
  end
  P.active = nil
  P.Rescan.Forget()
  P.all, P.byKey, P.shown = {}, {}, {}
  if block then
    block:Hide()
  end
  if panel then
    panel:Hide()
  end
  -- another profession window (Enchanting next to Tailoring in the old clients) may still be open
  for _, other in pairs(P.Providers) do
    if other ~= provider and other.IsAvailable() then
      local frame = other.GetFrame()
      if frame and frame:IsShown() then
        P.Activate(other)
        return
      end
    end
  end
end

local function DetectTradeSkill()
  local providers = P.Providers
  if ProfessionsFrame and ProfessionsFrame:IsShown() and providers.Professions.IsAvailable() then
    return providers.Professions
  end
  if TradeSkillFrame and TradeSkillFrame:IsShown() and providers.TradeSkill.IsAvailable() then
    return providers.TradeSkill
  end
end

-- The game shows its window from its own TRADE_SKILL_SHOW handler, which may run after ours.
function P.ActivateTradeSkill(retries)
  local provider = DetectTradeSkill()
  if provider then
    P.Activate(provider)
  elseif retries > 0 then
    C_Timer.After(0.2, function()
      P.ActivateTradeSkill(retries - 1)
    end)
  end
end

function P.ActivateCraft(retries)
  if CraftFrame and CraftFrame:IsShown() then
    P.Activate(P.Providers.Craft)
  elseif retries > 0 then
    C_Timer.After(0.2, function()
      P.ActivateCraft(retries - 1)
    end)
  end
end

-- Without a profession window (/codex herb, /codex ore, /codex cloth, /codex leather): the material tabs in a window of their own.
-- The list stands in a holder frame that is a real window: Alt + drag scaling, gamepad mode (B clicks the list's
-- close button), Escape, and its place in materialsPosition. A profession window takes the list back.
local holder

function P.MaterialsWindow()
  return holder
end

local function Holder()
  if holder then
    return holder
  end
  holder = CreateFrame("Frame", "CodexMaterialsWindow", UIParent)
  holder.codexMaterials = true
  holder:SetSize(WIDTH, STANDALONE_H)
  holder:SetMovable(true)
  holder:SetClampedToScreen(true)
  holder:SetToplevel(true)
  holder:Hide()
  local pos = P.db.materialsPosition
  if pos then
    holder:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4])
  else
    holder:SetPoint("CENTER")
  end
  holder:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    self:SetUserPlaced(false)
    local point, _, relativePoint, x, y = self:GetPoint(1)
    P.db.materialsPosition = { point, relativePoint, x, y }
  end)
  holder:SetScript("OnHide", function()
    if P.standalone then
      P.standalone = false
      P.UpdatePanel()
    end
  end)
  holder.closeButton = panel.close -- B in gamepad mode clicks it (Tylesser.lua)
  ns.Scalable(holder, "professionMaterials")
  if UISpecialFrames then
    table.insert(UISpecialFrames, "CodexMaterialsWindow") -- Escape closes it
  end
  return holder
end

-- Open a material tab (kindKey "herb", "ore", "cloth", "leather" or "darkmoon"), or with no kind open or close the list. With a
-- profession window open this is its docked list.
function P.ShowMaterials(kindKey)
  if not P.DB() then
    return
  end
  if kindKey then
    P.db.tab = kindKey
  end
  if P.active then
    P.db.panel = kindKey and true or not P.db.panel
    P.Refresh()
    return
  end
  if not panel then
    CreatePanel(UIParent)
  end
  local window = Holder()
  P.standalone = kindKey and true or not P.standalone
  P.Rescan.Forget()
  if P.standalone then
    panel:SetParent(window)
    panel:ClearAllPoints()
    panel:SetAllPoints(window)
    window:Show()
  else
    window:Hide()
  end
  P.UpdatePanel()
end

function P.Block()
  return block
end

function P.Panel()
  return panel
end
