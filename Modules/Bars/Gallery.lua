local addonName, ns = ...
local L = ns.L

-- Cast bar looks, part 4 (shared by Codex and Spellweave, see Styles.lua): the gallery, a window with every look
-- casting side by side (2026-12-13, the user's "add a panel like show art in ProcGlow so player can see all castbar
-- animations"). Each bar casts again and again with every effect on: ticks on the channels (they drain), a latency
-- zone on the casts, the finish flash; the starts are staggered so the flashes don't all come at once. Looking
-- only: the look is still picked on the options page.
-- From the host: GALLERY_NAME (the window's global name), NewWindow(name, title) -> frame (a movable panel with a
-- close button, Escape, Alt-scaling and gamepad; frame.contentTop = where the content starts, from the top) and
-- Text(parent, size, kind) -> font string (kind "bright", "muted" or "accent").

local CB = ns.castbars

local COLS, CELL_W, CELL_H = 4, 210, 44
local BAR_W, BAR_H = 150, 18
local HEADING_H = 28
local CAST_TIME, CHANNEL_TIME, REST = 2.4, 3, 0.7

local GROUP_NAMES = { school = L["Spell schools"], activity = L["What you are doing"], ornate = L["Ornate"],
  real = L["Realistic"] }
local GROUP_ORDER = { "school", "activity", "ornate", "real" }

local function IsChannel(key)
  return key == "fishing" or key == "firstaid" or key == "tide"
end

-- One gallery bar: its own StatusBar with a look on it.
local function NewCell(parent, key, index)
  local style = CB.STYLES[key]
  local cell = CreateFrame("Frame", nil, parent)
  cell:SetSize(CELL_W, CELL_H)
  local bar = CreateFrame("StatusBar", nil, cell)
  bar:SetSize(BAR_W, BAR_H)
  bar:SetPoint("CENTER", cell, "CENTER", 0, 0)
  bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
  bar:SetMinMaxValues(0, 1)
  bar:SetValue(0)
  local text = CB.Text(bar, 11, "bright")
  text:SetPoint("LEFT", bar, "LEFT", 6, 0)
  text:SetPoint("RIGHT", bar, "RIGHT", -6, 0)
  text:SetJustifyH("LEFT")
  text:SetWordWrap(false)
  text:SetText(style.name)
  cell.bar, cell.key, cell.channel = bar, key, IsChannel(key)
  cell.fx = CB.NewFX(bar, { preview = true })
  CB.LiftText(cell.fx, { text })
  cell.phase = ((index - 1) * 0.37) % (cell.channel and CHANNEL_TIME or CAST_TIME) -- (staggered: each starts part way)
  return cell
end

local function StartCell(cell, now)
  local fx = cell.fx
  CB.Reset(fx)
  CB.SetLook(fx, cell.key, { particles = true, frame = true })
  if cell.channel then
    CB.SetTicks(fx, 5)
  else
    CB.SetLatency(fx, 0.08)
  end
  cell.start, cell.flashed = now, false
end

local function StepCell(cell, now)
  local length = cell.channel and CHANNEL_TIME or CAST_TIME
  local t = (now - cell.start) / length
  if t >= 1 + REST / length then
    StartCell(cell, now)
    t = 0
  end
  local f = math.max(0, math.min(1, t))
  cell.bar:SetValue(cell.channel and 1 - f or f)
  if t >= 1 and not cell.flashed then
    cell.flashed = true
    CB.Flash(cell.fx)
  end
end

local function OnUpdate(frame)
  local now = GetTime()
  for _, cell in ipairs(frame.cells) do
    StepCell(cell, now)
  end
end

local function Build()
  local frame = CB.NewWindow(CB.GALLERY_NAME, L["Cast bar looks"])
  local backing = frame:CreateTexture(nil, "BACKGROUND", nil, -8) -- (opaque under a see-through theme's panel)
  backing:SetPoint("TOPLEFT", frame, "TOPLEFT", 4, -4)
  backing:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -4, 4)
  backing:SetColorTexture(0.035, 0.03, 0.045, 0.94)
  local top = frame.contentTop or 40
  local note = CB.Text(frame, 11, "muted")
  note:SetPoint("TOPLEFT", frame, "TOPLEFT", 16, -top)
  note:SetPoint("RIGHT", frame, "RIGHT", -16, 0)
  note:SetJustifyH("LEFT")
  note:SetText(L["Every look with every effect on. Channels drain from full."])
  local y = top + 22
  frame.cells = {}
  for _, group in ipairs(GROUP_ORDER) do
    local heading = CB.Text(frame, 13, "accent")
    heading:SetPoint("TOPLEFT", frame, "TOPLEFT", 16, -y - 6)
    heading:SetText(GROUP_NAMES[group])
    y = y + HEADING_H
    local count = 0
    for _, key in ipairs(CB.ORDER) do
      if CB.STYLES[key].group == group then
        local cell = NewCell(frame, key, #frame.cells + 1)
        cell:SetPoint("TOPLEFT", frame, "TOPLEFT", 16 + (count % COLS) * CELL_W, -y - math.floor(count / COLS) * CELL_H)
        frame.cells[#frame.cells + 1] = cell
        count = count + 1
      end
    end
    y = y + math.ceil(count / COLS) * CELL_H + 4
  end
  frame:SetSize(COLS * CELL_W + 32, y + 12)
  frame:HookScript("OnShow", function(self)
    local now = GetTime()
    for _, cell in ipairs(self.cells) do
      StartCell(cell, now - cell.phase)
      StepCell(cell, now)
    end
    self:SetScript("OnUpdate", OnUpdate)
    if ns.barsreal then
      ns.barsreal.detail = 0.5 -- (sixteen realistic bars at once: half their particles)
    end
  end)
  frame:HookScript("OnHide", function(self)
    self:SetScript("OnUpdate", nil)
    if ns.barsreal then
      ns.barsreal.detail = 1
    end
  end)
  return frame
end

-- Opens the gallery, or closes it when it is open.
function CB.Gallery()
  local frame = CB.gallery
  if not frame then
    frame = Build()
    frame:Hide()
    CB.gallery = frame
  end
  frame:SetShown(not frame:IsShown())
  return frame
end
