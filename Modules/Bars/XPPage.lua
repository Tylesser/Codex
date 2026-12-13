local addonName, ns = ...
local L = ns.L

-- The experience bar, part 2: the module's page (what it shows, place and size, look, texts, the liquid's
-- effects) and its registration.

local X = ns.xpbar
local UI = ns.UI
local view = { checks = {}, steppers = {}, pickers = {} }
X.pageView = view -- (for the test)

local ICON = "Interface\\Icons\\INV_Potion_93"
local COLUMN_GAP, ROW = 30, 26

local CHECKS = {
  { key = "quests", name = L["Completed quests ahead of the fill"] },
  { key = "trackedOnly", name = L["Only tracked quests"], indent = true },
  { key = "rested", name = L["Rested experience"] },
  { key = "segments", name = L["20 segments"] },
  { key = "glass", name = L["Glass shine"] },
  { key = "bubbles", name = L["Bubbles"] },
  { key = "sparkles", name = L["Sparkles"] },
  { key = "gains", name = L["Gains float up over the bar"] },
  { key = "hideCombat", name = L["Hide in combat"] },
}
X.PAGE_CHECKS = CHECKS

local function NameOf(list, key)
  for _, item in ipairs(list) do
    if item.key == key then
      return item.name
    end
  end
  return list[1].name
end

function X.StatusText()
  local state = ns.ModuleState("xpbar")
  if state == "standalone" then
    return L["Tylesser - Brimful is doing this (it is loaded)."]
  end
  if state ~= "on" then
    return L["Off: switch it on at the top of this section (then reload)."]
  end
  if not X.running then
    return L["On after a reload."]
  end
  local kind = X.Kind()
  if kind == "rep" then
    return L["Showing your watched faction."]
  elseif kind == "played" then
    return L["Showing your time played."]
  elseif kind == "xp" then
    return L["Showing your experience."]
  end
  return L["Nothing to show now (highest level, no faction watched)."]
end

function X.RefreshPage()
  if not view.page then
    return
  end
  local db = X.DB()
  view.status:SetText(X.StatusText())
  for _, check in ipairs(view.checks) do
    check:SetChecked(db[check.key] and true or false)
    if check.indent then
      check:SetEnabled(db.quests and true or false)
    end
  end
  for _, picker in ipairs(view.pickers) do
    picker:SetText(NameOf(picker.list, db[picker.key]))
  end
  local own = db.place == "own"
  for _, stepper in ipairs(view.steppers) do
    local value, range = X.Size(stepper.key), X.SIZES[stepper.key]
    stepper.value:SetText(tostring(value))
    stepper.less:SetEnabled(own and value > range[1])
    stepper.more:SetEnabled(own and value < range[2])
    stepper.label:SetAlpha(own and 1 or 0.5)
  end
end

function X.BuildPage(page)
  X.DB()
  view.page = page
  local width = ns.PAGE_WIDTH or 672
  local columnWidth = math.floor((width - COLUMN_GAP) / 2)

  local icon = page:CreateTexture(nil, "ARTWORK")
  icon:SetSize(36, 36)
  icon:SetPoint("TOPLEFT")
  icon:SetTexture(ICON)
  icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  local heading = UI.Heading(page, L["Experience bar"], 22)
  heading:SetPoint("TOPLEFT", icon, "TOPRIGHT", 12, -1)
  view.status = UI.Text(page, "body", 13, "muted")
  view.status:SetPoint("TOPLEFT", heading, "BOTTOMLEFT", 0, -4)
  view.status:SetPoint("RIGHT", 0, 0)
  view.status:SetJustifyH("LEFT")

  local about = UI.Text(page, "body", 13, "text")
  about:SetPoint("TOPLEFT", icon, "BOTTOMLEFT", 0, -12)
  about:SetPoint("RIGHT", 0, 0)
  about:SetJustifyH("LEFT")
  about:SetSpacing(2)
  about:SetText(L["Experience poured like a liquid: it sloshes in as you earn it, completed quests wait as an orange striped part, rested experience shows as a pale band, and a level up pours to the end and flashes. At the highest level it can follow your watched faction in its standing's colour. Hover it for this session's numbers."])

  -- left: what, where, look, texts
  local what = UI.Section(page, L["Bar"])
  what:SetPoint("TOPLEFT", about, "BOTTOMLEFT", 0, -16)
  local LABEL, LINE = 92, 30
  local function Label(line, text)
    local label = UI.Text(page, "body", 13, "text")
    label:SetPoint("TOPLEFT", what, "BOTTOMLEFT", 0, -12 - line * LINE)
    label:SetText(text)
    return label
  end
  local function Picker(line, text, list, key)
    local label = Label(line, text)
    local picker = UI.Picker(page, columnWidth - LABEL, 24)
    picker:SetPoint("LEFT", label, "LEFT", LABEL, 0)
    picker.list, picker.key = list, key
    picker:SetScript("OnClick", function(self)
      local items = {}
      for _, item in ipairs(list) do
        if item.title then
          items[#items + 1] = { text = item.name, title = true }
        else
          items[#items + 1] = { text = item.name, checked = X.DB()[key] == item.key, func = function()
            X.Set(key, item.key)
          end }
        end
      end
      UI.ShowMenu(self, items)
    end)
    view.pickers[#view.pickers + 1] = picker
    return picker
  end
  local function Stepper(line, text, key)
    local label = Label(line, text)
    local stepper = UI.Stepper(page, 48)
    stepper:SetPoint("LEFT", label, "LEFT", LABEL, 0)
    stepper.key, stepper.label = key, label
    local step = X.SIZES[key][3]
    stepper.less:SetScript("OnClick", function()
      X.Set(key, X.Size(key) - step)
    end)
    stepper.more:SetScript("OnClick", function()
      X.Set(key, X.Size(key) + step)
    end)
    view.steppers[#view.steppers + 1] = stepper
  end
  Picker(0, L["Show"], X.SHOW_MODES, "show")
  Picker(1, L["At max level"], X.MAX_MODES, "maxLevel")
  Picker(2, L["Place"], X.PLACES, "place")
  Stepper(3, L["Width"], "width")
  Stepper(4, L["Height"], "height")
  Picker(5, L["Liquid"], X.LOOKS, "look")
  Picker(6, L["Left text"], X.TEXTS, "left")
  Picker(7, L["Middle text"], X.TEXTS, "middle")
  Picker(8, L["Right text"], X.TEXTS, "right")
  Picker(9, L["While idle"], X.IDLE_MODES, "idle")
  Picker(10, L["Idle after"], X.IDLE_DELAYS, "idleTime")
  local reset = UI.Button(page, 150, 24, L["Reset position"])
  reset:SetPoint("TOPLEFT", what, "BOTTOMLEFT", 0, -12 - 11 * LINE - 4)
  reset:SetScript("OnClick", function()
    X.ResetPosition()
  end)
  local note = UI.Text(page, "body", 12, "muted")
  note:SetPoint("TOPLEFT", reset, "BOTTOMLEFT", 0, -6)
  note:SetWidth(columnWidth)
  note:SetJustifyH("LEFT")
  note:SetText(L["Its own bar moves in Edit Mode: drag the box over it, right-click puts it back; each layout keeps its own place. Over the game's bar it takes that bar's place and size. Reputation texts show the faction, its numbers and this session's gain. A faded or hidden bar comes back when something changes or you point at its place."])

  -- right: the liquid
  local liquid = UI.Section(page, L["Effects"])
  liquid:SetPoint("TOPLEFT", about, "BOTTOMLEFT", columnWidth + COLUMN_GAP, -16)
  for index, spec in ipairs(CHECKS) do
    local check = UI.Check(page, spec.name)
    check.key, check.indent = spec.key, spec.indent
    check:SetPoint("TOPLEFT", liquid, "BOTTOMLEFT", (spec.indent and 22 or 0) - 2, -6 - (index - 1) * ROW)
    check:SetScript("OnClick", function(self)
      X.Set(spec.key, self:GetChecked() and true or false)
    end)
    view.checks[#view.checks + 1] = check
  end
  local spacer = CreateFrame("Frame", nil, page) -- (the body's height: under the last line of either column)
  spacer:SetSize(1, 1)
  spacer:SetPoint("TOPLEFT", note, "BOTTOMLEFT", 0, -8)
  local played = UI.Text(page, "body", 12, "muted")
  played:SetPoint("TOPLEFT", liquid, "BOTTOMLEFT", 0, -12 - #CHECKS * ROW)
  played:SetWidth(columnWidth)
  played:SetJustifyH("LEFT")
  played:SetText(L["Time at this level and in total show in the tooltip once you have typed /played (Codex never asks the game for it by itself, so nothing new appears in your chat)."])
  view.gallery = UI.Button(page, 170, 24, L["Show all liquids"])
  view.gallery:SetPoint("TOPLEFT", played, "BOTTOMLEFT", 0, -10)
  view.gallery:SetScript("OnClick", function()
    X.Gallery()
  end)
  UI.Describe(view.gallery, L["A window with every liquid filling side by side."])

  ns.On("XPBAR_CHANGED", function()
    if view.page:IsVisible() then
      X.RefreshPage()
    end
  end)
  X.RefreshPage()
end

ns.RegisterModule({
  id = "xpbar",
  name = L["Experience bar"],
  standalone = "Brimful",
  area = "info", sectionOrder = 20, folded = false, pageEstimate = 470,
  icon = ICON,
  desc = L["A liquid experience bar with quests, rested experience, reputation and this session's numbers."],
  default = false,
  order = 97,
  Enable = function()
    X.Enable()
  end,
  BuildPage = function(_, page)
    X.BuildPage(page)
  end,
  ShowPage = function()
    X.RefreshPage()
  end,
  Status = function()
    return X.StatusText()
  end,
})
