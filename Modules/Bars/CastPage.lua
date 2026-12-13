local addonName, ns = ...
local L = ns.L

-- Cast bar looks, part 4: the module's page (which looks, the effects, enemy casts) with a sample bar that casts
-- in the chosen look, and the module's registration.

local CB = ns.castbars
local UI = ns.UI
local view = { checks = {} }
CB.pageView = view -- (for the test)

local ICON = "Interface\\Icons\\Spell_Fire_Fireball02"
local COLUMN_GAP, ROW = 30, 26

CB.MODES = {
  { key = "simple", name = L["Match the spell"] },
  { key = "ornate", name = L["Match the spell, ornate"] },
  { key = "real", name = L["Match the spell, realistic"] },
  { key = "plain", name = L["Codex's plain bar"] },
}

local CHECKS = {
  { key = "particles", name = L["Moving edge and particles"] },
  { key = "frame", name = L["Frame and end caps (ornate looks)"] },
  { key = "ticks", name = L["Tick marks on channels"] },
  { key = "latency", name = L["Latency zone at the end"] },
  { key = "pushback", name = L["Mark the time lost to pushback"] },
  { key = "shake", name = L["Shake when interrupted"] },
  { key = "flash", name = L["Flash when a cast finishes"] },
  { key = "queue", name = L["Count crafts in a queue"] },
  { key = "enemyGlow", name = L["Enemy casts: glow while you can interrupt"] },
  { key = "enemyStripes", name = L["Enemy casts: stripes when you can't"] },
}
CB.PAGE_CHECKS = CHECKS

local GROUPS = { school = L["Spell schools"], activity = L["What you are doing"], ornate = L["Ornate"], real = L["Realistic"] }

function CB.StatusText()
  local state = ns.ModuleState("castbars")
  if state == "standalone" then
    return L["Tylesser - Spellweave is doing this (it is loaded)."]
  end
  if state ~= "on" then
    return L["Off: switch it on at the top of this section (then reload)."]
  end
  if not CB.running then
    return L["On after a reload."]
  end
  return L["Your cast bar takes the look of what you cast."]
end

local function ModeName(mode)
  for _, item in ipairs(CB.MODES) do
    if item.key == mode then
      return item.name
    end
  end
  local style = CB.STYLES[mode]
  return style and L["Always: %s"]:format(style.name) or CB.MODES[1].name
end

-- The sample's look: the chosen one, or under "match the spell" the sample picker's.
local function SampleKey()
  local mode = CB.DB().mode
  if CB.STYLES[mode] then
    return mode
  end
  local sample = view.sample or "fire"
  if mode == "ornate" then
    return CB.ORNATE_OF[sample] or sample
  end
  if mode == "real" then
    local ornate = CB.ORNATE_OF[sample]
    return (ornate and CB.REAL_OF[ornate]) or CB.REAL_OF[sample] or ornate or sample
  end
  if mode == "plain" then
    return nil
  end
  return sample
end

local SAMPLE_TIME = 2.6

local function SampleCast()
  local bar = view.bar
  if not bar then
    return
  end
  local key = SampleKey()
  local style = key and CB.STYLES[key]
  view.channel = key == "fishing" or key == "firstaid" or key == "tide"
  bar.text:SetText(style and style.name or L["Codex's plain bar"])
  CB.Reset(view.fx)
  CB.SetLook(view.fx, key, { particles = CB.Opt("particles"), frame = CB.Opt("frame") })
  if key and view.channel and CB.Opt("ticks") then
    CB.SetTicks(view.fx, 5)
  elseif key and CB.Opt("latency") then
    CB.SetLatency(view.fx, 0.08)
  end
  view.start = GetTime()
end

local function SampleUpdate()
  local bar = view.bar
  if not bar or not view.start then
    return
  end
  local t = (GetTime() - view.start) / SAMPLE_TIME
  if t >= 1.25 then
    SampleCast()
    return
  end
  local f = math.min(1, t)
  bar:SetValue(view.channel and 1 - f or f)
  if t >= 1 and not view.flashed then
    view.flashed = true
    if CB.Opt("flash") then
      CB.Flash(view.fx)
    end
  elseif t < 1 then
    view.flashed = false
  end
end

function CB.RefreshPage()
  if not view.page then
    return
  end
  local db = CB.DB()
  view.status:SetText(CB.StatusText())
  for _, check in ipairs(view.checks) do
    check:SetChecked(db[check.key] and true or false)
  end
  view.mode:SetText(ModeName(db.mode))
  local matching = db.mode == "simple" or db.mode == "ornate" or db.mode == "real"
  view.samplePicker:SetEnabled(matching)
  view.samplePicker:SetAlpha(matching and 1 or 0.5)
  view.samplePicker:SetText(CB.STYLES[view.sample or "fire"].name)
  SampleCast()
end

function CB.BuildPage(page)
  CB.DB()
  view.page = page
  local width = ns.PAGE_WIDTH or 672
  local columnWidth = math.floor((width - COLUMN_GAP) / 2)

  local icon = page:CreateTexture(nil, "ARTWORK")
  icon:SetSize(36, 36)
  icon:SetPoint("TOPLEFT")
  icon:SetTexture(ICON)
  icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  local heading = UI.Heading(page, L["Cast bars"], 22)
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
  about:SetText(L["Your cast bar takes the look of what you cast: fire, frost, shadow and the other schools, or what you are doing (your hearthstone, a mount, fishing, crafting, gathering, opening a lock, a bandage). The ornate looks add a frame, end caps and particles. Spells are known by their ID, in every language."]
    .. " " .. L["The realistic looks add simulated fire, smoke, ice, lightning and water, and a frame of their own."])

  -- left: the look and the sample
  local look = UI.Section(page, L["Look"])
  look:SetPoint("TOPLEFT", about, "BOTTOMLEFT", 0, -16)
  local LABEL = 92
  local function Label(y, text)
    local label = UI.Text(page, "body", 13, "text")
    label:SetPoint("TOPLEFT", look, "BOTTOMLEFT", 0, y)
    label:SetText(text)
    return label
  end
  local modeLabel = Label(-12, L["Look"])
  view.mode = UI.Picker(page, columnWidth - LABEL, 24)
  view.mode:SetPoint("LEFT", modeLabel, "LEFT", LABEL, 0)
  view.mode:SetScript("OnClick", function(self)
    local items = {}
    for _, item in ipairs(CB.MODES) do
      items[#items + 1] = { text = item.name, checked = CB.DB().mode == item.key, func = function()
        CB.Set("mode", item.key)
      end }
    end
    local group
    for _, key in ipairs(CB.ORDER) do
      local style = CB.STYLES[key]
      if style.group ~= group then
        group = style.group
        items[#items + 1] = { text = GROUPS[group], title = true }
      end
      items[#items + 1] = { text = L["Always: %s"]:format(style.name), checked = CB.DB().mode == key, func = function()
        CB.Set("mode", key)
      end }
    end
    UI.ShowMenu(self, items)
  end)
  local sampleLabel = Label(-44, L["Sample"])
  view.samplePicker = UI.Picker(page, columnWidth - LABEL, 24)
  view.samplePicker:SetPoint("LEFT", sampleLabel, "LEFT", LABEL, 0)
  view.samplePicker:SetScript("OnClick", function(self)
    local items = {}
    for _, key in ipairs(CB.ORDER) do
      local style = CB.STYLES[key]
      if style.group ~= "ornate" and style.group ~= "real" then
        items[#items + 1] = { text = style.name, checked = (view.sample or "fire") == key, func = function()
          view.sample = key
          CB.RefreshPage()
        end }
      end
    end
    UI.ShowMenu(self, items)
  end)
  UI.Describe(view.samplePicker, L["Which kind of cast the sample bar shows while the look matches the spell."])

  -- the sample: a bar of our own that casts again and again
  local holder = CreateFrame("Frame", nil, page)
  holder:SetPoint("TOPLEFT", look, "BOTTOMLEFT", 26, -92)
  holder:SetSize(columnWidth - 52, 20)
  local bar = CreateFrame("StatusBar", nil, holder)
  bar:SetAllPoints(holder)
  bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
  bar:SetMinMaxValues(0, 1)
  bar:SetValue(0)
  local text = bar:CreateFontString(nil, "OVERLAY")
  UI.Font(text, "body", 11, "bright")
  text:SetPoint("LEFT", bar, "LEFT", 6, 0)
  bar.text = text
  view.bar = bar
  view.fx = CB.NewFX(bar, { preview = true })
  CB.LiftText(view.fx, { text })
  holder:SetScript("OnUpdate", SampleUpdate)
  local note = UI.Text(page, "body", 12, "muted")
  note:SetPoint("TOPLEFT", look, "BOTTOMLEFT", 0, -136)
  note:SetWidth(columnWidth)
  note:SetJustifyH("LEFT")
  note:SetText(L["The bar keeps its place and size: move it in Edit Mode (Cast Bar). Casts no list knows take your theme's colour."])
  view.gallery = UI.Button(page, 170, 24, L["Show all looks"])
  view.gallery:SetPoint("TOPLEFT", note, "BOTTOMLEFT", 0, -12)
  view.gallery:SetScript("OnClick", function()
    CB.Gallery()
  end)
  UI.Describe(view.gallery, L["A window with every look casting side by side."])

  -- right: the effects
  local effects = UI.Section(page, L["Effects"])
  effects:SetPoint("TOPLEFT", about, "BOTTOMLEFT", columnWidth + COLUMN_GAP, -16)
  for index, spec in ipairs(CHECKS) do
    local check = UI.Check(page, spec.name)
    check.key = spec.key
    check:SetPoint("TOPLEFT", effects, "BOTTOMLEFT", -2, -6 - (index - 1) * ROW)
    check:SetScript("OnClick", function(self)
      CB.Set(spec.key, self:GetChecked() and true or false)
    end)
    view.checks[#view.checks + 1] = check
  end

  local spacer = CreateFrame("Frame", nil, page) -- (the body's height: under the last check)
  spacer:SetSize(1, 1)
  spacer:SetPoint("TOPLEFT", effects, "BOTTOMLEFT", 0, -10 - #CHECKS * ROW - 8)

  ns.On("CASTBARS_CHANGED", function()
    if view.page:IsVisible() then
      CB.RefreshPage()
    end
  end)
  CB.RefreshPage()
end

ns.RegisterModule({
  id = "castbars",
  name = L["Cast bars"],
  standalone = "Spellweave",
  area = "units", sectionOrder = 45, folded = true, pageEstimate = 420,
  icon = ICON,
  desc = L["Cast bars in the look of what you cast, with ticks, latency, pushback and enemy interrupt marks."],
  default = false,
  order = 95,
  Enable = function()
    CB.Enable()
  end,
  BuildPage = function(_, page)
    CB.BuildPage(page)
  end,
  ShowPage = function()
    CB.RefreshPage()
  end,
  Status = function()
    return CB.StatusText()
  end,
})
