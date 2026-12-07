local addonName, ns = ...
local L = ns.L

-- Bags module: custom categories in the windows (2026-12-06, the user's request; the data is in Data.lua, "Custom
-- categories"). Every category name in the bag, bank and guild bank windows gets an invisible button over it:
--   - drop an item on it (drag it there, or pick it up with a click and click the name) and that item always goes
--     to that category; the item goes back to its slot (ClearCursor);
--   - right-click it: New category, and for a custom one Rename, Move up, Move down, Delete (Codex's own menu).
-- While an item is on the cursor the bag window's footer shows a "New category" drop spot that asks for a name and
-- puts the item there. Names are asked in a small window of ours (never a StaticPopup: those are shared with the
-- game's protected dialogs). Nothing here touches the item buttons, so it works the same in and out of a fight.

local B = ns.bags
local UI = ns.UI

local function CursorItem()
  if not GetCursorInfo then
    return nil
  end
  local kind, itemID, link = GetCursorInfo()
  if kind == "item" and type(itemID) == "number" then
    return itemID, link
  end
  return nil
end
B.CursorItem = CursorItem

-- After any change: the windows lay out again, the page and others hear about it.
function B.CategoriesChanged()
  B.RequestRefresh()
  if B.RequestBankRefresh then
    B.RequestBankRefresh()
  end
  ns.Fire("BAGS_CHANGED", "categories")
end

-- The item on the cursor goes to categoryID; the item goes back to its slot.
function B.DropOnCategory(categoryID)
  local itemID, link = CursorItem()
  if not itemID or not B.CanTakeItems(categoryID) then
    return false
  end
  ClearCursor()
  local entry = { link = link or ("item:" .. itemID), quality = select(3, C_Item.GetItemInfo(link or itemID)) }
  if B.SetItemCategory(itemID, categoryID, entry) then
    B.CategoriesChanged()
  end
  return true
end

-- The name window ---------------------------------------------------------------------------------------------

local ask

local function BuildAsk()
  ask = CreateFrame("Frame", "CodexBagsCategoryName", UIParent)
  ask:SetSize(320, 118)
  ask:SetPoint("CENTER", UIParent, "CENTER", 0, 140)
  ask:SetFrameStrata("DIALOG")
  ask:SetToplevel(true)
  ask:EnableMouse(true)
  UI.Panel(ask)
  ask.title = UI.Text(ask, "head", 14, "titleText")
  ask.title:SetPoint("TOPLEFT", 16, -14)
  ask.title:SetPoint("RIGHT", -16, 0)
  ask.title:SetJustifyH("LEFT")
  ask.box = UI.EditBox(ask, 288, 24)
  ask.box:SetPoint("TOPLEFT", ask.title, "BOTTOMLEFT", 0, -10)
  ask.box:SetMaxLetters(40)
  ask.ok = UI.Button(ask, 130, 24, L["Save"])
  ask.ok:SetPoint("BOTTOMRIGHT", ask, "BOTTOM", -6, 14)
  ask.cancel = UI.Button(ask, 130, 24, L["Cancel"])
  ask.cancel:SetPoint("BOTTOMLEFT", ask, "BOTTOM", 6, 14)
  local function Accept()
    local done, text = ask.done, ask.box:GetText()
    ask.done = nil
    ask:Hide()
    if done then
      done(text)
    end
  end
  ask.ok:SetScript("OnClick", Accept)
  ask.box:SetScript("OnEnterPressed", Accept)
  ask.box:SetScript("OnEscapePressed", function()
    ask:Hide()
  end)
  ask.cancel:SetScript("OnClick", function()
    ask:Hide()
  end)
  ask:SetScript("OnHide", function(self)
    self.done = nil
    self.box:ClearFocus()
  end)
  table.insert(UISpecialFrames, "CodexBagsCategoryName")
  ask:Hide()
  ns.Scalable(ask, "bagCategoryName", { gamepad = "popup" }) -- Alt + drag a corner (Core.lua)
end

-- Asks for a category name; done(name) on Save or Enter.
function B.AskCategoryName(title, text, done)
  if not ask then
    BuildAsk()
  end
  ask.title:SetText(title)
  ask.box:SetText(text or "")
  ask.done = done
  ask:Show()
  ask.box:SetFocus()
  ask.box:HighlightText()
  return ask
end

-- New category, then (with an item) that item in it.
function B.NewCategory(itemID, link)
  B.AskCategoryName(L["Name of the new category"], "", function(name)
    local id = B.AddCategory(name)
    if not id then
      return
    end
    if itemID then
      B.SetItemCategory(itemID, id, { link = link or ("item:" .. itemID) })
    end
    B.CategoriesChanged()
  end)
end

-- The right-click menu of a category name.
function B.ShowCategoryMenu(anchor, categoryID)
  local category = B.FindCategory(categoryID)
  local items = { { text = category and category.name or "", title = true } }
  items[#items + 1] = { text = L["New category"], func = function()
    B.NewCategory()
  end }
  if category and category.custom then
    local list = B.DB().customCategories
    local first, last = list[1] and list[1].id == categoryID, list[#list] and list[#list].id == categoryID
    items[#items + 1] = { text = L["Rename"], func = function()
      B.AskCategoryName(L["Rename category"], category.name, function(name)
        if B.RenameCategory(categoryID, name) then
          B.CategoriesChanged()
        end
      end)
    end }
    items[#items + 1] = { text = L["Move up"], disabled = first, func = function()
      if B.MoveCategory(categoryID, -1) then
        B.CategoriesChanged()
      end
    end }
    items[#items + 1] = { text = L["Move down"], disabled = last, func = function()
      if B.MoveCategory(categoryID, 1) then
        B.CategoriesChanged()
      end
    end }
    items[#items + 1] = { text = L["Delete"], func = function()
      if B.DeleteCategory(categoryID) then
        B.CategoriesChanged()
      end
    end }
  end
  UI.ShowMenu(anchor, items)
end

-- Buttons over the category names (from B.PlaceBlocks) -----------------------------------------------------------

local function DropTooltip(self)
  GameTooltip:SetOwner(self, "ANCHOR_TOP")
  GameTooltip:AddLine(self.categoryName or "")
  if CursorItem() then
    GameTooltip:AddLine(L["Drop the item here: it always goes to this category."], 0.8, 0.8, 0.8, true)
  else
    GameTooltip:AddLine(L["Drag an item here to keep it in this category."], 0.8, 0.8, 0.8, true)
    GameTooltip:AddLine(L["Right-click: new category, rename, move or delete."], 0.8, 0.8, 0.8, true)
  end
  GameTooltip:Show()
end

local function DropButton(pool, content, index)
  pool.drops = pool.drops or {}
  local button = pool.drops[index]
  if not button then
    button = CreateFrame("Button", nil, content)
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button.glow = button:CreateTexture(nil, "BACKGROUND")
    button.glow:SetAllPoints()
    UI.SetColor(button.glow, { 1, 0.82, 0.2 }, 0.12)
    button.glow:Hide()
    button:SetScript("OnReceiveDrag", function(self)
      B.DropOnCategory(self.categoryID)
    end)
    button:SetScript("OnClick", function(self, mouse)
      if mouse == "RightButton" then
        B.ShowCategoryMenu(self, self.categoryID)
      elseif CursorItem() then
        B.DropOnCategory(self.categoryID)
      end
    end)
    button:SetScript("OnEnter", function(self)
      self.glow:SetShown(CursorItem() ~= nil)
      DropTooltip(self)
    end)
    button:SetScript("OnLeave", function(self)
      self.glow:Hide()
      GameTooltip_Hide()
    end)
    pool.drops[index] = button
  end
  return button
end

-- Called by B.PlaceBlocks for each shown heading.
function B.PlaceHeadingDrop(pool, content, index, heading, section)
  if not B.CanTakeItems(section.id) then
    if pool.drops and pool.drops[index] then
      pool.drops[index]:Hide()
    end
    return
  end
  local button = DropButton(pool, content, index)
  button.categoryID, button.categoryName = section.id, section.name
  button:ClearAllPoints()
  button:SetPoint("TOPLEFT", heading, "TOPLEFT", -2, 2)
  button:SetPoint("BOTTOMRIGHT", heading, "BOTTOMRIGHT", 2, -3)
  button:Show()
end

function B.HideHeadingDrops(pool, from)
  for index = from, #(pool.drops or {}) do
    pool.drops[index]:Hide()
  end
end

-- The "New category" drop spot in the bag window's footer, while an item is on the cursor -----------------------

local spot

local function UpdateSpot()
  if not spot then
    return
  end
  spot:SetShown(CursorItem() ~= nil and B.DB().categories ~= false)
end
B.UpdateNewCategorySpot = UpdateSpot

function B.MakeNewCategorySpot(win)
  if spot or not win or not win.band then
    return spot
  end
  -- over the whole footer while an item is on the cursor: a big target, and the money can wait
  spot = UI.Button(win.band, 150, 22, "+ " .. L["New category"])
  spot:ClearAllPoints()
  spot:SetPoint("TOPLEFT", win.band, "TOPLEFT", 4, -4)
  spot:SetPoint("BOTTOMRIGHT", win.band, "BOTTOMRIGHT", -4, 4)
  spot:SetFrameLevel(win.band:GetFrameLevel() + 5)
  local function Drop()
    local itemID, link = CursorItem()
    if itemID then
      ClearCursor()
      B.NewCategory(itemID, link)
    end
  end
  spot:SetScript("OnReceiveDrag", Drop)
  spot:SetScript("OnClick", Drop)
  spot:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:AddLine(L["New category"])
    GameTooltip:AddLine(L["Drop the item here to make a new category for it."], 0.8, 0.8, 0.8, true)
    GameTooltip:Show()
  end)
  spot:SetScript("OnLeave", GameTooltip_Hide)
  spot:Hide()
  local watch = CreateFrame("Frame", nil, win)
  for _, event in ipairs({ "CURSOR_CHANGED", "CURSOR_UPDATE" }) do
    pcall(watch.RegisterEvent, watch, event)
  end
  watch:SetScript("OnEvent", UpdateSpot)
  B.newCategorySpot = spot
  return spot
end
