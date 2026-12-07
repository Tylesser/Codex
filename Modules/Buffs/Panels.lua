local addonName, codex = ...
local L = codex.L
local ns = codex.buffs
local UI = codex.UI

-- The small windows of Group.lua, Restock.lua and ListShare.lua (the same files as Buff Tracker's) on Codex's
-- widgets: the ready check note under the icon row, the group's consumables, the restock panel beside the merchant
-- window and the list export / import window. All plain frames of ours, made the first time they are needed (never
-- while loading): nothing secure, nothing of Blizzard's changed (the restock panel is only anchored to MerchantFrame).

local NOTE_SECONDS = 10

local function Hide()
  GameTooltip:Hide()
end

local function Color(text, token)
  local theme = codex.Theme()
  local color = theme[token] or theme.text
  text:SetTextColor(color[1], color[2], color[3])
end

local function Window(name, width, height, title)
  local window = CreateFrame("Frame", name, UIParent)
  window:SetSize(width, height)
  window:SetFrameStrata("DIALOG")
  window:SetToplevel(true)
  window:SetClampedToScreen(true)
  window:EnableMouse(true)
  window:SetMovable(true)
  window:RegisterForDrag("LeftButton")
  window:SetScript("OnDragStart", window.StartMoving)
  window:SetScript("OnDragStop", window.StopMovingOrSizing)
  UI.Panel(window)
  window.title = UI.Text(window, "head", 15, "accent")
  window.title:SetPoint("TOPLEFT", 16, -14)
  window.title:SetPoint("RIGHT", -44, 0)
  window.title:SetWordWrap(false)
  window.title:SetText(title)
  window.close = UI.CloseButton(window)
  window.close:SetPoint("TOPRIGHT", -10, -10)
  if name and UISpecialFrames then
    table.insert(UISpecialFrames, name) -- Escape closes it
  end
  window:Hide()
  return window
end

-- Ready check note ----------------------------------------------------------------------------------------------

local note

function ns.ShowReadyNote(text, allSet)
  local anchor = ns.RowAnchor and ns.RowAnchor()
  if not anchor then
    return
  end
  if not note then
    note = CreateFrame("Frame", nil, UIParent)
    note:SetSize(380, 40)
    note:SetFrameStrata("HIGH")
    note:SetClampedToScreen(true)
    note:EnableMouse(false) -- (clicks go through to whatever is under it)
    UI.Panel(note)
    note.text = UI.Text(note, "body", 12, "text")
    note.text:SetPoint("TOPLEFT", 12, -10)
    note.text:SetWidth(356)
    note:SetScript("OnUpdate", function(self, elapsed)
      self.left = (self.left or 0) - elapsed
      if self.left <= 0 then
        self:Hide()
      end
    end)
  end
  note:ClearAllPoints()
  note:SetPoint("TOP", anchor, "BOTTOM", 0, -26)
  note.text:SetText(text)
  Color(note.text, allSet and "good" or "warn")
  note:SetHeight(math.max(note.text:GetStringHeight() or 14, 14) + 20)
  note.left = NOTE_SECONDS
  note:Show()
end

function ns.ReadyNoteFrame()
  return note
end

-- Group consumables ---------------------------------------------------------------------------------------------

local group
local MARK = {
  [true] = READY_CHECK_READY_TEXTURE or "UI-LFG-ReadyMark",
  [false] = READY_CHECK_NOT_READY_TEXTURE or "UI-LFG-DeclineMark",
  unknown = READY_CHECK_WAITING_TEXTURE or "UI-LFG-PendingMark",
}

local function SetMark(texture, value)
  texture:SetAtlas(value == nil and MARK.unknown or MARK[value])
  texture:Show()
end

local function CreateGroupRow(row)
  row.name = UI.Text(row, "body", 12, "text")
  row.name:SetPoint("LEFT", 6, 0)
  row.name:SetWidth(168)
  row.name:SetWordWrap(false)
  row.flask = row:CreateTexture(nil, "ARTWORK")
  row.flask:SetSize(14, 14)
  row.flask:SetPoint("LEFT", 200, 0)
  row.food = row:CreateTexture(nil, "ARTWORK")
  row.food:SetSize(14, 14)
  row.food:SetPoint("LEFT", 268, 0)
  row.offline = UI.Text(row, "body", 11, "muted")
  row.offline:SetPoint("LEFT", 190, 0)
  row.offline:SetText(L["offline"])
end

local function UpdateGroupRow(row, data)
  if data.hasName then
    row.name:SetText(data.name) -- (maybe secret: never tested)
  else
    row.name:SetText(data.unit)
  end
  local color = data.class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[data.class]
  if color then
    row.name:SetTextColor(color.r, color.g, color.b)
  else
    Color(row.name, "text")
  end
  row.offline:SetShown(data.offline or false)
  if data.offline then
    row.flask:Hide()
    row.food:Hide()
  else
    SetMark(row.flask, data.flask)
    SetMark(row.food, data.food)
  end
end

function ns.RefreshGroupPanel()
  if not (group and group:IsShown()) then
    return
  end
  local rows = ns.GroupConsumables()
  group.list:SetItems(rows)
  group.summary:SetText(ns.ConsumablesSummary(rows))
  group.data = rows
end

local function CreateGroupPanel()
  group = Window("CodexGroupConsumables", 340, 440, L["Group consumables"])
  group:SetPoint("CENTER", 0, 60)
  local flaskHead = UI.Text(group, "body", 11, "muted")
  flaskHead:SetPoint("TOPLEFT", 160, -44)
  flaskHead:SetWidth(84)
  flaskHead:SetText(L["Flask or elixir"])
  local foodHead = UI.Text(group, "body", 11, "muted")
  foodHead:SetPoint("TOPLEFT", 246, -44)
  foodHead:SetWidth(80)
  foodHead:SetText(L["Food buff"])
  group.list = UI.List(group, { rowHeight = 20, CreateRow = CreateGroupRow, UpdateRow = UpdateGroupRow })
  group.list:SetPoint("TOPLEFT", 12, -64)
  group.list:SetSize(316, 272) -- (a size of its own: the list counts its rows from its height)
  group.summary = UI.Text(group, "body", 12, "text")
  group.summary:SetPoint("BOTTOMLEFT", 16, 72)
  group.summary:SetWidth(308)
  local help = ns.HelpText(group, L["Out of combat only. Known: WoW Forever's flasks, battle and guardian elixirs, and Well Fed foods. ? = the game hides that member's buffs."], 308)
  help:SetPoint("TOPLEFT", group.summary, "BOTTOMLEFT", 0, -6)
  local since = 0
  group:SetScript("OnUpdate", function(self, elapsed)
    if InCombatLockdown() then
      self:Hide() -- (out of combat only: the group's buffs are read again after the fight)
      return
    end
    since = since + elapsed
    if since >= 2 then
      since = 0
      ns.RefreshGroupPanel()
    end
  end)
  group:SetScript("OnShow", ns.RefreshGroupPanel)
  codex.Scalable(group, "groupConsumables") -- Alt + drag a corner (Core.lua)
end

-- /codex buffs group and the Party buff buttons section's button.
function ns.ToggleGroupPanel()
  if InCombatLockdown() then
    print(ns.PREFIX .. L["the group's consumables can only be read out of combat."])
    return
  end
  if not group then
    CreateGroupPanel()
  end
  if group:IsShown() then
    group:Hide()
  else
    group:Show()
    ns.RefreshGroupPanel()
  end
end

function ns.GroupPanel()
  return group
end

-- Restock panel -------------------------------------------------------------------------------------------------

local restock
local RESTOCK_ROW = 30

local function BuyTooltip(self)
  local data = self:GetParent().data
  if not data then
    return
  end
  GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
  GameTooltip:AddLine(data.name or "")
  GameTooltip:AddLine(L["Buys up to the target you set with - and +, in whole lots, as far as your money allows."], 1, 1, 1, true)
  GameTooltip:AddLine(L["Right-click: back to the default target."], 0.6, 0.6, 0.6, true)
  GameTooltip:Show()
end

local function RestockRow(index)
  local row = restock.rows[index]
  if row then
    return row
  end
  row = CreateFrame("Frame", nil, restock)
  row:SetSize(282, RESTOCK_ROW)
  row:SetPoint("TOPLEFT", 10, -40 - (index - 1) * RESTOCK_ROW)
  row.icon = row:CreateTexture(nil, "ARTWORK")
  row.icon:SetSize(22, 22)
  row.icon:SetPoint("LEFT", 2, 0)
  row.name = UI.Text(row, "body", 11, "text")
  row.name:SetPoint("TOPLEFT", row.icon, "TOPRIGHT", 6, 1)
  row.name:SetWidth(108)
  row.name:SetWordWrap(false)
  row.count = UI.Text(row, "body", 10, "muted")
  row.count:SetPoint("BOTTOMLEFT", row.icon, "BOTTOMRIGHT", 6, -1)
  row.count:SetWidth(108)
  row.less = UI.Button(row, 20, 20, "-")
  row.less:SetPoint("LEFT", 140, 0)
  row.less:SetScript("OnClick", function(self)
    local data = self:GetParent().data
    ns.StepRestockTarget(data.id, data.kind, -1)
    ns.RefreshRestock()
  end)
  row.more = UI.Button(row, 20, 20, "+")
  row.more:SetPoint("LEFT", row.less, "RIGHT", 2, 0)
  row.more:SetScript("OnClick", function(self)
    local data = self:GetParent().data
    ns.StepRestockTarget(data.id, data.kind, 1)
    ns.RefreshRestock()
  end)
  row.buy = UI.Button(row, 74, 20)
  row.buy:SetPoint("LEFT", row.more, "RIGHT", 4, 0)
  row.buy:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  row.buy:SetScript("OnClick", function(self, button)
    local data = self:GetParent().data
    if button == "RightButton" then
      ns.SetRestockTarget(data.id, nil)
    else
      ns.RestockBuy(data) -- (a hardware event: the click itself)
    end
    ns.RefreshRestock()
  end)
  row.buy:SetScript("OnEnter", BuyTooltip)
  row.buy:SetScript("OnLeave", Hide)
  restock.rows[index] = row
  return row
end

function ns.RefreshRestock()
  if not restock then
    return
  end
  if not (ns.merchantOpen and ns.db.restock) then
    restock:Hide()
    return
  end
  local rows = ns.RestockRows()
  local money = GetMoney and GetMoney() or 0
  for index, data in ipairs(rows) do
    local row = RestockRow(index)
    row.data = data
    row.icon:SetTexture(data.icon or ns.DEFAULT_ICON)
    row.name:SetText(data.name or L["item %s"]:format(data.id))
    row.count:SetText(L["%d of %d"]:format(data.have, data.target))
    row.buy:SetText(ns.RestockButtonText(data, money))
    row.buy:SetEnabled(data.need > 0 and ns.RestockPlan(data, money) > 0)
    row:Show()
  end
  for index = #rows + 1, #restock.rows do
    restock.rows[index]:Hide()
    restock.rows[index].data = nil
  end
  restock:SetHeight(50 + math.max(#rows, 1) * RESTOCK_ROW)
  restock:SetShown(#rows > 0)
end

local function CreateRestock()
  restock = Window(nil, 300, 120, L["Restock"])
  restock.rows = {}
  local since = 0
  restock:SetScript("OnUpdate", function(_, elapsed)
    since = since + elapsed
    if since >= 0.5 then
      since = 0
      ns.RefreshRestock()
    end
  end)
  codex.Scalable(restock, "restock", { gamepad = "side" }) -- Alt + drag a corner (Core.lua); placed beside the vendor window at each visit
end

-- MERCHANT_SHOW (Restock.lua): beside the merchant window when it sells something your tracking uses.
function ns.ShowRestock()
  if not restock then
    -- made only the first time a vendor sells something your tracking uses (no frames at other vendors)
    local rows = ns.RestockRows and ns.RestockRows()
    if type(rows) ~= "table" or #rows == 0 then
      return
    end
    CreateRestock()
  end
  restock:ClearAllPoints()
  if MerchantFrame then
    restock:SetPoint("TOPLEFT", MerchantFrame, "TOPRIGHT", 4, 0)
  else
    restock:SetPoint("CENTER", 300, 0)
  end
  restock:Show() -- (RefreshRestock hides it again when nothing is sold here)
  ns.RefreshRestock()
end

function ns.HideRestock()
  if restock then
    restock:Hide()
  end
end

function ns.RestockPanel()
  return restock
end

-- List export / import ------------------------------------------------------------------------------------------

local share

local function CreateShare()
  share = Window("CodexListShare", 480, 320, L["Share the tracked list"])
  share:SetPoint("CENTER", 0, 80)
  share.text = ns.HelpText(share, nil, 448)
  share.text:SetPoint("TOPLEFT", 16, -40)
  local area = UI.Inset(share)
  area:SetPoint("TOPLEFT", 16, -76)
  area:SetPoint("BOTTOMRIGHT", -16, 76)
  -- the edit box is the scroll child itself: one frame further down it drew no text on Forever (UI.ScrollArea)
  local scroll, box = UI.ScrollArea(area, "EditBox")
  scroll:SetPoint("TOPLEFT", 8, -6)
  scroll:SetPoint("BOTTOMRIGHT", -6, 6)
  box:SetMultiLine(true)
  box:SetAutoFocus(false)
  box:SetMaxLetters(0)
  box:SetWidth(420)
  UI.Font(box, "body", 11, "text")
  box:SetScript("OnEscapePressed", function()
    share:Hide()
  end)
  box:SetScript("OnTextChanged", function(self, userInput)
    if userInput and share.mode == "export" then
      self:SetText(share.exported or "") -- read only
      self:HighlightText()
    end
  end)
  area:EnableMouse(true)
  area:SetScript("OnMouseDown", function()
    box:SetFocus()
  end)
  share.scroll, share.box = scroll, box

  share.status = UI.Text(share, "body", 12, "text")
  share.status:SetPoint("BOTTOMLEFT", 16, 48)
  share.status:SetWidth(448)

  local function Import(mode)
    local added, skipped = ns.ImportList(box:GetText(), mode)
    if not added then
      Color(share.status, "warn")
      share.status:SetText(skipped)
      return
    end
    Color(share.status, "good")
    share.status:SetText(L["Added %d, already tracked %d."]:format(added, skipped))
    print(ns.PREFIX .. L["Added %d, already tracked %d."]:format(added, skipped))
  end
  share.replace = UI.Button(share, 150, 24, L["Replace my list"])
  share.replace:SetPoint("BOTTOMLEFT", 16, 16)
  share.replace:SetScript("OnClick", function()
    Import("replace")
  end)
  share.merge = UI.Button(share, 150, 24, L["Add to my list"])
  share.merge:SetPoint("LEFT", share.replace, "RIGHT", 8, 0)
  share.merge:SetScript("OnClick", function()
    Import("merge")
  end)
  codex.Scalable(share, "listShare") -- Alt + drag a corner (Core.lua)
end

-- mode "export" (the string, selected for Ctrl+C) or "import" (an empty box and the two import buttons).
function ns.OpenListShare(mode)
  if not share then
    CreateShare()
  end
  share.mode = mode
  share.status:SetText("")
  if mode == "export" then
    local text, count = ns.ExportList()
    share.exported = text or ""
    share.text:SetText(L["Your tracked list (%d buffs). Press Ctrl+C to copy it, then paste it into Buff Tracker or Codex on another character."]:format(count or 0))
    share.box:SetText(share.exported)
  else
    share.exported = nil
    share.text:SetText(L["Paste a tracked list (BTL1:...) with Ctrl+V, then replace your list with it or add the buffs you don't track yet."])
    share.box:SetText("")
  end
  share.replace:SetShown(mode ~= "export")
  share.merge:SetShown(mode ~= "export")
  share:Show()
  -- the scroll area's width is 0 until the game has laid the window out: the box gets the width the window gives
  local measured = share.scroll:GetWidth()
  if type(measured) == "number" and measured > 100 then
    share.box:SetWidth(measured - 10)
  end
  share.box:SetFocus()
  if mode == "export" then
    share.box:HighlightText()
  end
end

function ns.ListShareWindow()
  return share
end
