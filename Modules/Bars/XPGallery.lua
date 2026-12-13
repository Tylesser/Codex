local addonName, ns = ...
local L = ns.L

-- The experience bar, the gallery (2026-12-13, the user's "add show arts button to Brimful settings page too"): a
-- window with every liquid filling side by side. Each tube gains in steps and sloshes on its own spring, pours to
-- the end, flashes and starts again; Standing Colours walks through the standings. Plain liquids are drawn as the
-- bar draws them (their colours, bubbles), realistic ones with the bar's own renderer (X.NewLiquid). Looking only:
-- the liquid is still picked on the options page. One OnUpdate, only while the window shows.
-- Shared byte for byte by Codex and Tylesser - Brimful; loaded after Liquids.lua. From the host: GALLERY_NAME,
-- NewWindow(name, title) -> frame (frame.contentTop) and Text(parent, size, kind), as Spellweave's / Codex's cast
-- bar gallery.

local X = ns.xpbar
local RL = ns.barsreal

local COLS, CELL_W, CELL_H = 2, 430, 40
local BAR_W, BAR_H = 384, 15 -- (long and slim like the bar itself: its default is 520 x 14)
local QUEST, REST = 0.05, 0.2 -- the quest part and the rested band ahead of the liquid, of the tube
local HEADING_H = 28
local GAIN = { 0.06, 0.16 } -- one gain, of the tube
local WAIT = { 0.5, 1.3 } -- seconds between gains

local function Rand(a, b)
  return a + math.random() * (b - a)
end

local function Tex(frame, layer, sublevel)
  local t = frame:CreateTexture(nil, layer, nil, sublevel)
  t:SetTexture("Interface\\Buttons\\WHITE8X8")
  return t
end

-- One gallery tube: a holder, the clipping fill, a frame over it, the name.
local function NewCell(parent, look, index)
  local cell = CreateFrame("Frame", nil, parent)
  cell:SetSize(CELL_W, CELL_H)
  local holder = CreateFrame("Frame", nil, cell)
  holder:SetSize(BAR_W, BAR_H)
  holder:SetPoint("CENTER", cell, "CENTER", 0, -2)
  local fill = CreateFrame("Frame", nil, holder)
  fill:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, 0)
  fill:SetPoint("BOTTOMLEFT", holder, "BOTTOMLEFT", 0, 0)
  fill:SetWidth(1)
  if fill.SetClipsChildren then
    fill:SetClipsChildren(true)
  end
  local top = CreateFrame("Frame", nil, holder)
  top:SetAllPoints(holder)
  top:SetFrameLevel(holder:GetFrameLevel() + 4)
  cell.holder, cell.fill, cell.top, cell.look = holder, fill, top, look
  if look.real then
    cell.liquid = X.NewLiquid(holder, fill, top)
    X.PaintLiquid(cell.liquid, look)
  else -- a plain liquid: the bar's colours on a dark track, a thin frame, bubbles
    local colors = X.LookColor(look.key)
    cell.track = Tex(holder, "BACKGROUND", -8)
    cell.track:SetAllPoints(holder)
    cell.track:SetVertexColor(0.04, 0.03, 0.05, 0.92)
    cell.body = Tex(fill, "ARTWORK", 0)
    cell.body:SetAllPoints(fill)
    X.GradientA(cell.body, "VERTICAL", { 1, 1, 1 }, 1, 1)
    if cell.body.SetGradient and CreateColor then
      pcall(cell.body.SetGradient, cell.body, "VERTICAL", CreateColor(colors[1][1], colors[1][2], colors[1][3], 1),
        CreateColor(colors[2][1], colors[2][2], colors[2][3], 1))
    end
    cell.surface = Tex(fill, "ARTWORK", 2)
    cell.surface:SetPoint("TOPLEFT", fill, "TOPLEFT", 0, -2)
    cell.surface:SetPoint("TOPRIGHT", fill, "TOPRIGHT", 0, -2)
    cell.surface:SetHeight(2)
    cell.surface:SetVertexColor(colors[3][1], colors[3][2], colors[3][3], 0.55)
    cell.lines = {}
    for i = 1, 4 do
      local line = Tex(top, "BORDER", 0)
      line:SetVertexColor(0, 0, 0, 1)
      cell.lines[i] = line
    end
    cell.lines[1]:SetPoint("BOTTOMLEFT", holder, "TOPLEFT", -1, 0)
    cell.lines[1]:SetPoint("BOTTOMRIGHT", holder, "TOPRIGHT", 1, 0)
    cell.lines[2]:SetPoint("TOPLEFT", holder, "BOTTOMLEFT", -1, 0)
    cell.lines[2]:SetPoint("TOPRIGHT", holder, "BOTTOMRIGHT", 1, 0)
    cell.lines[3]:SetPoint("TOPRIGHT", holder, "TOPLEFT", 0, 1)
    cell.lines[3]:SetPoint("BOTTOMRIGHT", holder, "BOTTOMLEFT", 0, -1)
    cell.lines[4]:SetPoint("TOPLEFT", holder, "TOPRIGHT", 0, 1)
    cell.lines[4]:SetPoint("BOTTOMLEFT", holder, "BOTTOMRIGHT", 0, -1)
    for i = 1, 4 do
      if i <= 2 then
        cell.lines[i]:SetHeight(1)
      else
        cell.lines[i]:SetWidth(1)
      end
    end
    cell.colors = colors
    cell.view = RL.NewView(fill)
    cell.bubbles = {}
    for i = 1, 6 do
      cell.bubbles[i] = { u = math.random(), v = math.random(), s = Rand(0.5, 1.2), r = Rand(0.6, 1.3) }
    end
  end
  -- completed quests (orange stripes) and rested experience (a pale mist) ahead of the liquid, as on the bar
  cell.quest = Tex(holder, "BACKGROUND", 1)
  cell.quest:SetTexture(X.MEDIA .. "pat_stripes", "REPEAT", "REPEAT")
  cell.quest:SetVertexColor(0.96, 0.62, 0.04, 0.85)
  cell.rest = Tex(holder, "BACKGROUND", 0)
  cell.rest:SetTexture(RL.DIR .. "fill_mist", "REPEAT", "CLAMP")
  cell.rest:SetBlendMode("ADD")
  cell.rest:SetVertexColor(0.45, 0.62, 1, 0.4)
  if cell.rest.SetGradient and CreateColor then -- (a mist that thins out towards its end, as the preview's)
    pcall(cell.rest.SetGradient, cell.rest, "HORIZONTAL", CreateColor(0.45, 0.62, 1, 0.4), CreateColor(0.45, 0.62, 1, 0))
  end
  cell.flash = Tex(top, "OVERLAY", 2)
  cell.flash:SetAllPoints(holder)
  cell.flash:SetBlendMode("ADD")
  cell.flash:SetAlpha(0)
  local name = X.GalleryText(top, 10, "bright")
  name:SetPoint("LEFT", holder, "LEFT", 6, 0)
  name:SetText(look.name)
  cell.shown, cell.target, cell.vel = Rand(0.1, 0.6), 0, 0
  cell.target = cell.shown
  cell.nextAt, cell.standing = 0, 4 + index % 4
  return cell
end

local function Gain(cell, now)
  cell.target = cell.target + Rand(GAIN[1], GAIN[2])
  cell.nextAt = now + Rand(WAIT[1], WAIT[2])
end

local function StepCell(cell, now, dt)
  local look = cell.look
  if now >= cell.nextAt then
    Gain(cell, now)
  end
  local spring = look.spring
  local k, damping = spring and spring[1] or 70, spring and spring[2] or 9
  cell.vel = (cell.vel + (cell.target - cell.shown) * k * dt) * math.exp(-damping * dt)
  cell.shown = cell.shown + cell.vel * dt
  if cell.target >= 1 and cell.shown >= 0.99 then -- a level up: flash, start again with what was left over
    cell.flashAt = now
    cell.target = math.max(0, cell.target - 1)
    cell.shown, cell.vel = 0, 0
    cell.nextAt = now + 0.6
    if look.tint == "standing" then
      cell.standing = cell.standing % 8 + 1
      X.PaintLiquid(cell.liquid, look, X.StandingColor(cell.standing)[2])
    end
  end
  local shown = math.max(0, math.min(1, cell.shown))
  local w, h = BAR_W, BAR_H
  local fillW = shown * w
  cell.fill:SetWidth(math.max(0.01, fillW))
  cell.fill:SetShown(fillW >= 0.5)
  local questW = math.min(QUEST, 1 - shown) * w
  cell.quest:ClearAllPoints()
  cell.quest:SetPoint("TOPLEFT", cell.holder, "TOPLEFT", fillW, 0)
  cell.quest:SetPoint("BOTTOMLEFT", cell.holder, "BOTTOMLEFT", fillW, 0)
  cell.quest:SetWidth(math.max(0.01, questW))
  cell.quest:SetShown(questW >= 1)
  local u0 = -(now * 2) % 1
  cell.quest:SetTexCoord(u0, u0 + questW / 12, 0, h / 12)
  local restW = math.max(0, math.min(REST, 1 - shown - QUEST)) * w
  cell.rest:ClearAllPoints()
  cell.rest:SetPoint("TOPLEFT", cell.holder, "TOPLEFT", fillW + questW, 0)
  cell.rest:SetPoint("BOTTOMLEFT", cell.holder, "BOTTOMLEFT", fillW + questW, 0)
  cell.rest:SetWidth(math.max(0.01, restW))
  cell.rest:SetShown(restW >= 1)
  RL.FillCoords(cell.rest, restW, h, 20, now * 6)
  if cell.liquid then
    X.StepLiquid(cell.liquid, now, dt, fillW, w, h, cell.vel, { bubbles = true, sparkles = true, glass = true })
  else
    local view = cell.view
    view.k = h / 20
    RL.Begin(view)
    local c = cell.colors[3]
    for _, b in ipairs(cell.bubbles) do
      b.v = b.v - b.s * dt
      if b.v < -0.1 then
        b.v, b.u = 1.1, math.random()
      end
      RL.Sprite(view, 2, "bubble", "BLEND", b.u * fillW / view.k, b.v * 20, b.r * 2.6, b.r * 2.6, 0, c[1], c[2], c[3], 0.7)
    end
    RL.Finish(view)
  end
  if cell.flashAt then
    local t = (now - cell.flashAt) / 0.6
    if t >= 1 then
      cell.flashAt = nil
      cell.flash:SetAlpha(0)
    else
      cell.flash:SetAlpha(0.4 * (1 - t))
    end
  end
end

local function OnUpdate(frame)
  local now = GetTime()
  local dt = frame.last and math.min(0.1, now - frame.last) or 0.016
  frame.last = now
  for _, cell in ipairs(frame.cells) do
    StepCell(cell, now, dt)
  end
end

local function Build()
  local frame = X.NewGalleryWindow(X.GALLERY_NAME, L["Experience bar liquids"])
  local backing = frame:CreateTexture(nil, "BACKGROUND", nil, -8) -- (opaque under a see-through theme's panel)
  backing:SetPoint("TOPLEFT", frame, "TOPLEFT", 4, -4)
  backing:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -4, 4)
  backing:SetColorTexture(0.035, 0.03, 0.045, 0.94)
  local top = frame.contentTop or 40
  local note = X.GalleryText(frame, 11, "muted")
  note:SetPoint("TOPLEFT", frame, "TOPLEFT", 16, -top)
  note:SetPoint("RIGHT", frame, "RIGHT", -16, 0)
  note:SetJustifyH("LEFT")
  note:SetText(L["Every liquid filling side by side; each level up flashes and starts again."])
  local y = top + 22
  frame.cells = {}
  local groups = { { title = L["Colours##liquid"], looks = {} }, { title = L["Realistic"], looks = {} } }
  for _, look in ipairs(X.LOOKS) do
    if look.key then
      local list = look.real and groups[2].looks or groups[1].looks
      list[#list + 1] = look
    end
  end
  for _, group in ipairs(groups) do
    local heading = X.GalleryText(frame, 13, "accent")
    heading:SetPoint("TOPLEFT", frame, "TOPLEFT", 16, -y - 6)
    heading:SetText(group.title)
    y = y + HEADING_H
    for count, look in ipairs(group.looks) do
      local cell = NewCell(frame, look, #frame.cells + 1)
      cell:SetPoint("TOPLEFT", frame, "TOPLEFT", 16 + ((count - 1) % COLS) * CELL_W, -y - math.floor((count - 1) / COLS) * CELL_H)
      frame.cells[#frame.cells + 1] = cell
    end
    y = y + math.ceil(#group.looks / COLS) * CELL_H + 4
  end
  frame:SetSize(COLS * CELL_W + 32, y + 12)
  frame:HookScript("OnShow", function(self)
    self.last = nil
    self:SetScript("OnUpdate", OnUpdate)
  end)
  frame:HookScript("OnHide", function(self)
    self:SetScript("OnUpdate", nil)
  end)
  return frame
end

-- Opens the gallery, or closes it when it is open.
function X.Gallery()
  local frame = X.gallery
  if not frame then
    frame = Build()
    frame:Hide()
    X.gallery = frame
  end
  frame:SetShown(not frame:IsShown())
  if frame:IsShown() then
    OnUpdate(frame)
  end
  return frame
end
