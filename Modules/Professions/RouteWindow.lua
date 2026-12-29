local addonName, ns = ...
local L = ns.L

-- Professions module: the leveling route window ("cheapest way to skill X", Route.lua's R.Plan), as Profit Sort's
-- RouteWindow.lua on Codex widgets: a button per profession you have, your skill, a target (25 points up or the cap
-- by default), the steps with their skill range and cost, the total, and a button that queues every craft and writes
-- the reagents to the Codex shopping list. Opened from the map button in the profit list's title bar and
-- /codex route. Alt + drag scales it and the controller reaches it (ns.Scalable "professionRoute").

local P = ns.professions
local UI = ns.UI
local RW = {}
P.RouteWindow = RW

local WIDTH, HEIGHT, PAD = 500, 500, 14
local COLUMNS = { name = 280, skill = 70, cost = 92 }
local COLORS = {
  optimal = { 1, 0.5, 0.25 }, medium = { 1, 1, 0 }, easy = { 0.25, 0.75, 0.25 }, trivial = { 0.5, 0.5, 0.5 },
}

local frame
local plan
local line -- the profession shown

local function Profession()
  for _, prof in ipairs(P.Route.Professions()) do
    if prof.line == line then
      return prof
    end
  end
  return nil
end

-- The saved target (25 points up or the cap by default), never past the profession's cap.
local function Target(prof)
  local saved = P.db.routeTarget and P.db.routeTarget[prof.line]
  local target = (saved and saved > prof.skill) and saved or P.Route.DefaultTarget(prof.skill, prof.max)
  if prof.max > prof.skill then
    target = math.min(target, prof.max)
  end
  return target
end

local function RowOnEnter(self)
  local step = self.item
  if not step then
    return
  end
  GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
  GameTooltip:SetText(step.name, 1, 1, 1)
  GameTooltip:AddLine(L["Skill %d to %d: about %d crafts"]:format(step.from, step.to, step.crafts), 1, 0.82, 0)
  if step.trainer then
    local recipe = P.Route.Recipe(step.spellID)
    if step.train then
      GameTooltip:AddLine(L["Learn it at a trainer (skill %d) for %s."]:format(recipe.learn or 0,
        P.PlainMoney(step.train)), 0.4, 0.73, 1, true)
    else
      GameTooltip:AddLine(L["Learn it at a trainer (skill %d)."]:format(recipe.learn or 0), 0.4, 0.73, 1, true)
    end
  end
  GameTooltip:AddLine(" ")
  GameTooltip:AddLine(L["Reagents"], 1, 0.82, 0)
  for _, reagent in ipairs(step.entry.reagents) do
    local name = P.ItemName(reagent.chosenItemID or reagent.itemID) or ("item:" .. tostring(reagent.itemID))
    local price = reagent.unitPrice and ns.Money(reagent.unitPrice * reagent.count * step.crafts)
      or ("|cffff5050" .. L["no price"] .. "|r")
    GameTooltip:AddDoubleLine(("%dx %s"):format(reagent.count * step.crafts, name), price, 1, 1, 1, 1, 1, 1)
  end
  if step.missing then
    GameTooltip:AddLine(L["Some reagents have no price, so the cost is too low"], 1, 0.5, 0)
  end
  GameTooltip:Show()
end

local function CreateRow(row)
  row.icon = row:CreateTexture(nil, "ARTWORK")
  row.icon:SetSize(16, 16)
  row.icon:SetPoint("LEFT", 4, 0)
  row.name = UI.Text(row, "body", 12, "text")
  row.name:SetPoint("LEFT", 26, 0)
  row.name:SetWidth(COLUMNS.name - 26)
  row.name:SetWordWrap(false)
  row.skill = UI.Text(row, "body", 12, "text")
  row.skill:SetPoint("LEFT", COLUMNS.name + 4, 0)
  row.skill:SetWidth(COLUMNS.skill)
  row.skill:SetJustifyH("RIGHT")
  row.cost = UI.Text(row, "body", 12, "text")
  row.cost:SetPoint("LEFT", COLUMNS.name + COLUMNS.skill + 8, 0)
  row.cost:SetWidth(COLUMNS.cost)
  row.cost:SetJustifyH("RIGHT")
  row:SetScript("OnEnter", RowOnEnter)
  row:SetScript("OnLeave", GameTooltip_Hide)
end

local function UpdateRow(row, step)
  row.icon:SetTexture(step.icon)
  local color = COLORS[step.color] or COLORS.trivial
  local name = L["%d x %s"]:format(step.crafts, step.name)
  if step.trainer then
    name = name .. " |cff66bbff" .. L["(trainer)"] .. "|r"
  end
  row.name:SetText(name)
  row.name:SetTextColor(color[1], color[2], color[3])
  row.skill:SetText(("%d-%d"):format(step.from, step.to))
  row.cost:SetText("~" .. P.ShortMoney(step.cost + (step.train or 0)) .. (step.missing and "|cffff8000*|r" or ""))
end

local function UpdateTabs()
  for i, tab in ipairs(frame.tabs) do
    local prof = P.Route.Professions()[i]
    tab.prof = prof
    if prof then
      tab:SetText(prof.name or "?")
      tab:SetWidth(math.ceil(tab.label:GetStringWidth()) + 24)
      local color = ns.Theme()[prof.line == line and "accent" or "muted"]
      tab.label:SetTextColor(color[1], color[2], color[3])
      tab:Show()
    else
      tab:Hide()
    end
  end
end

local function Draw()
  local professions = P.Route.Professions()
  if not Profession() then
    line = P.Route.OpenLine() or (professions[1] and professions[1].line)
    if line and not Profession() then
      line = professions[1] and professions[1].line
    end
  end
  UpdateTabs()
  local prof = Profession()
  if not prof then
    plan = nil
    frame.skill:SetText("")
    frame.total:SetText(L["None of your professions has recipes to level with."])
    frame.hint:SetText("")
    frame.shop:Disable()
    frame.list:SetItems({})
    return
  end
  local target = Target(prof)
  frame.skill:SetText(L["Skill %d, target"]:format(prof.skill))
  if not frame.target:HasFocus() then
    frame.target:SetText(tostring(target))
  end
  if prof.max > 0 and prof.skill >= prof.max then
    -- at the rank's cap no recipe gives a point: the next rank comes from a trainer
    plan = nil
    frame.total:SetText("")
    frame.hint:SetText("|cffff8000" .. L["Skill %d is this rank's cap: learn the next rank at a trainer first."]:format(prof.max) .. "|r")
    frame.shop:Disable()
    frame.list:SetItems({})
    return
  end
  plan = P.Route.Plan(prof.line, prof.skill, target)
  local total = L["Total about %s"]:format(P.PlainMoney(plan.total))
  if plan.train > 0 then
    total = total .. "  |cff66bbff" .. L["(training %s)"]:format(P.PlainMoney(plan.train)) .. "|r"
  end
  frame.total:SetText(total)
  local hint
  if plan.gap then
    hint = "|cffff8000" .. L["No recipe you know or can learn at a trainer gives points from skill %d."]:format(plan.gap) .. "|r"
  elseif not plan.known then
    hint = "|cffff8000" .. L["Open this profession's window once so the route knows your recipes."] .. "|r"
  else
    hint = L["Skill-up chances are estimates: certain while orange, then falling to nothing at grey."]
  end
  frame.hint:SetText(hint)
  frame.shop:SetEnabled(#plan.steps > 0)
  frame.list:SetItems(plan.steps)
end

function RW.Refresh()
  if not (frame and frame:IsShown() and P.db) then
    return
  end
  local started = P.Rescan.Start()
  Draw()
  P.Rescan.Done(started)
end

local function ApplyTarget(box)
  local prof = Profession()
  local value = tonumber(box:GetText() or "")
  if prof then
    -- an empty box (or no number) goes back to the default target
    P.db.routeTarget = P.db.routeTarget or {}
    P.db.routeTarget[prof.line] = (value and math.floor(value) > prof.skill) and math.floor(value) or nil
  end
  box:ClearFocus()
  RW.Refresh()
end

local function Create()
  frame = CreateFrame("Frame", "CodexRouteWindow", UIParent)
  frame:SetSize(WIDTH, HEIGHT)
  frame:SetToplevel(true)
  frame:SetClampedToScreen(true)
  frame:EnableMouse(true)
  frame:SetMovable(true)
  frame:RegisterForDrag("LeftButton")
  frame:SetScript("OnDragStart", frame.StartMoving)
  frame:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    self:SetUserPlaced(false)
    local point, _, relativePoint, x, y = self:GetPoint(1)
    P.db.routePosition = { point, relativePoint, x, y }
  end)
  local pos = P.db.routePosition
  if pos then
    frame:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4])
  else
    frame:SetPoint("CENTER")
  end
  frame:SetScript("OnShow", RW.Refresh)
  frame:Hide()
  UI.Panel(frame, { cornerSize = 14 })
  frame.title = UI.Heading(frame, L["Leveling route"], 16)
  frame.title:SetPoint("TOPLEFT", PAD + 4, -PAD - 2)
  local close = UI.CloseButton(frame)
  close:SetPoint("TOPRIGHT", -PAD + 2, -PAD + 4)
  frame.closeButton = close -- B in gamepad mode clicks it (Tylesser.lua)
  if UISpecialFrames then
    table.insert(UISpecialFrames, "CodexRouteWindow") -- Escape closes it
  end
  ns.Scalable(frame, "professionRoute")

  frame.tabs = {}
  for i = 1, 4 do
    local tab = UI.Button(frame, 90, 22, "")
    tab:SetScript("OnClick", function(self)
      if self.prof then
        line = self.prof.line
        RW.Refresh()
      end
    end)
    if i == 1 then
      tab:SetPoint("TOPLEFT", PAD, -PAD - 30)
    else
      tab:SetPoint("LEFT", frame.tabs[i - 1], "RIGHT", 6, 0)
    end
    frame.tabs[i] = tab
  end

  frame.skill = UI.Text(frame, "body", 13, "bright")
  frame.skill:SetPoint("TOPLEFT", PAD + 2, -PAD - 66)
  local box = UI.EditBox(frame, 52, 22)
  box:SetNumeric(true)
  box:SetMaxLetters(4)
  box:SetPoint("LEFT", frame.skill, "RIGHT", 10, 0)
  box:SetScript("OnEnterPressed", ApplyTarget)
  box:SetScript("OnEscapePressed", function(self)
    self:ClearFocus()
    RW.Refresh()
  end)
  box:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText(L["Target skill"], 1, 0.82, 0)
    GameTooltip:AddLine(L["Type the skill you want to reach, then press Enter. Empty: 25 points up, at most the cap."], 1, 1, 1, true)
    GameTooltip:Show()
  end)
  box:SetScript("OnLeave", GameTooltip_Hide)
  frame.target = box

  local headerY = -PAD - 98
  local function Header(text, x, width, justify)
    local header = UI.Text(frame, "body", 11, "muted")
    header:SetPoint("TOPLEFT", x, headerY)
    header:SetWidth(width)
    header:SetJustifyH(justify)
    header:SetText(text)
  end
  Header(L["Recipe"], PAD + 28, COLUMNS.name - 26, "LEFT")
  Header(L["Skill"], PAD + 2 + COLUMNS.name + 4, COLUMNS.skill, "RIGHT")
  Header(L["Cost"], PAD + 2 + COLUMNS.name + COLUMNS.skill + 8, COLUMNS.cost, "RIGHT")

  frame.list = UI.List(frame, { rowHeight = 20, CreateRow = CreateRow, UpdateRow = UpdateRow })
  frame.list:SetPoint("TOPLEFT", PAD, headerY - 16)
  frame.list:SetPoint("BOTTOMRIGHT", -PAD, PAD + 64)

  frame.total = UI.Text(frame, "body", 13, "bright")
  frame.total:SetPoint("BOTTOMLEFT", PAD + 2, PAD + 40)
  frame.hint = UI.Text(frame, "body", 11, "muted")
  frame.hint:SetPoint("BOTTOMLEFT", PAD + 2, PAD + 4)
  frame.hint:SetWidth(WIDTH - 2 * PAD - 170)
  frame.hint:SetJustifyH("LEFT")

  frame.shop = UI.Button(frame, 150, 26, L["Shopping list"])
  frame.shop:SetPoint("BOTTOMRIGHT", -PAD, PAD + 2)
  frame.shop:SetScript("OnClick", function()
    P.Route.Shop(plan)
  end)
  frame.shop:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText(L["Codex shopping list"], 1, 0.82, 0)
    GameTooltip:AddLine(L["Queues every craft of the route and makes the list '%s' with the reagents you still need."]:format(P.LIST_NAME), 1, 1, 1, true)
    GameTooltip:Show()
  end)
  frame.shop:SetScript("OnLeave", GameTooltip_Hide)
end

function RW.Toggle()
  if not P.DB() then
    return
  end
  if not frame then
    Create()
  end
  frame:SetShown(not frame:IsShown())
end

-- The plan shown (nil at a rank's cap or without a profession), and typing a target in the box (an empty one = the
-- default): for /commands and tests.
function RW.Plan()
  return plan
end

function RW.SetTarget(text)
  if frame.target then
    frame.target:SetText(text or "")
    ApplyTarget(frame.target)
  end
end

function RW.IsShown()
  return frame ~= nil and frame:IsShown()
end

function RW.Frame()
  return frame
end
