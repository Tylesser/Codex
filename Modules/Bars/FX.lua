local addonName, ns = ...
local L = ns.L

-- Cast bar looks, part 2 (shared by Codex and Spellweave, see Styles.lua): drawing a look on any horizontal StatusBar. Everything is anchored to the
-- bar and to the right end of its own fill texture (GetStatusBarTexture), so the bar keeps its logic, place and
-- size; our layers lie over it (an opaque track and fill, so the bar's own fill never shows through). One driver
-- frame moves every shown look each frame: the fill's two gradient halves, the scrolling pattern (SetTexCoord on
-- a "REPEAT" texture), the edge pictures and the particles, the tick marks of a channel, the pushback mark, the
-- finish flash and the interrupt shake. Widths are read only from the player's own bar (plain numbers); enemy
-- bars get only the interrupt glow / stripes (CB.Enemy), which never read anything.

local CB = ns.castbars
local MEDIA = CB.MEDIA
local WHITE = "Interface\\Buttons\\WHITE8X8"
local TAU = math.pi * 2
local TRACK = { 0.043, 0.035, 0.055, 0.94 }
local RED = { { 0.27, 0.04, 0.04 }, { 0.73, 0.11, 0.11 } }
local LATENCY = { 0.86, 0.15, 0.15, 0.35 }
local PUSH = { 0.94, 0.27, 0.27, 0.6 }

local active = {} -- [fx] = true while its bar shows
CB.active = active
local driver

local function Num(v)
  v = CB.Readable(v)
  return type(v) == "number" and v or nil
end

local function Tint(texture, color, alpha)
  if color then
    texture:SetVertexColor(color[1], color[2], color[3], alpha or 1)
  else
    texture:SetVertexColor(1, 1, 1, alpha or 1)
  end
end

local function Gradient(texture, orientation, from, to)
  texture:SetColorTexture(1, 1, 1, 1)
  if texture.SetGradient and CreateColor then
    local ok = pcall(texture.SetGradient, texture, orientation, CreateColor(from[1], from[2], from[3], 1),
      CreateColor(to[1], to[2], to[3], 1))
    if ok then
      return
    end
  end
  texture:SetColorTexture(to[1], to[2], to[3], 1)
end

local function Blend(texture, add)
  if texture.SetBlendMode then
    texture:SetBlendMode(add and "ADD" or "BLEND")
  end
end

-- The theme look's colours: the accent, darker towards the start, lighter at the edge.
local function ThemeFill()
  local r, g, b = 0.94, 0.76, 0.31
  if CB.Accent then
    r, g, b = CB.Accent()
  end
  return { { r * 0.4, g * 0.4, b * 0.4 }, { r * 0.8, g * 0.8, b * 0.8 },
    { r + (1 - r) * 0.35, g + (1 - g) * 0.35, b + (1 - b) * 0.35 } }
end
CB.ThemeFill = ThemeFill

-- Random numbers of our own (math.random is shared with the game and other addons).
local seed = 12345
local function Rand()
  seed = (seed * 9301 + 49297) % 233280
  return seed / 233280
end
CB.Rand = Rand

local function Range(pair)
  return pair[1] + Rand() * (pair[2] - pair[1])
end

-- Building ------------------------------------------------------------------------------------------------------

local function Texture(frame, layer, sublevel, file)
  local t = frame:CreateTexture(nil, layer, nil, sublevel)
  if file then
    t:SetTexture(file)
  end
  return t
end

local function Lines(frame, color, inset, size, layer)
  local list = {}
  for i = 1, 4 do
    local t = Texture(frame, layer or "BACKGROUND", -6)
    t:SetColorTexture(color[1], color[2], color[3], color[4] or 1)
    list[i] = t
  end
  return list
end

local function PlaceLines(list, bar, inset, size)
  local top, bottom, left, right = list[1], list[2], list[3], list[4]
  top:ClearAllPoints()
  top:SetPoint("BOTTOMLEFT", bar, "TOPLEFT", -inset, inset - size)
  top:SetPoint("BOTTOMRIGHT", bar, "TOPRIGHT", inset, inset - size)
  top:SetHeight(size)
  bottom:ClearAllPoints()
  bottom:SetPoint("TOPLEFT", bar, "BOTTOMLEFT", -inset, -inset + size)
  bottom:SetPoint("TOPRIGHT", bar, "BOTTOMRIGHT", inset, -inset + size)
  bottom:SetHeight(size)
  left:ClearAllPoints()
  left:SetPoint("TOPRIGHT", bar, "TOPLEFT", -inset + size, inset)
  left:SetPoint("BOTTOMRIGHT", bar, "BOTTOMLEFT", -inset + size, -inset)
  left:SetWidth(size)
  right:ClearAllPoints()
  right:SetPoint("TOPLEFT", bar, "TOPRIGHT", inset - size, inset)
  right:SetPoint("BOTTOMLEFT", bar, "BOTTOMRIGHT", inset - size, -inset)
  right:SetWidth(size)
end

local function ShowList(list, shown)
  for _, t in ipairs(list) do
    t:SetShown(shown)
  end
end

local function Pool(fx, key, frame, layer, sublevel)
  local pool = fx[key]
  if not pool then
    pool = { frame = frame, layer = layer, sublevel = sublevel, used = 0 }
    fx[key] = pool
  end
  return pool
end

local function Take(pool)
  pool.used = pool.used + 1
  local t = pool[pool.used]
  if not t then
    t = Texture(pool.frame, pool.layer, pool.sublevel)
    pool[pool.used] = t
  end
  t:Show()
  return t
end

local function Release(pool)
  if not pool then
    return
  end
  for i = 1, #pool do
    pool[i]:Hide()
  end
  pool.used = 0
end

-- The bar's fill texture: our anchor for the moving edge.
local function Edge(fx)
  local texture = fx.bar.GetStatusBarTexture and fx.bar:GetStatusBarTexture()
  return texture or fx.bar
end

-- A look on a bar. opts: { preview = true (the page's sample: always moves) }.
function CB.NewFX(bar, opts)
  local fx = { bar = bar, opts = opts or {}, sprites = {}, parts = {}, ticks = {} }
  local level = bar:GetFrameLevel() or 1
  local root = CreateFrame("Frame", nil, bar)
  root:SetAllPoints(bar)
  root:SetFrameLevel(level + 2)
  fx.root = root
  fx.track = Texture(root, "BACKGROUND", -2)
  fx.track:SetAllPoints(root)
  fx.track:SetColorTexture(TRACK[1], TRACK[2], TRACK[3], TRACK[4])
  fx.decor = Pool(fx, "decorPool", root, "BORDER", 0)
  local fill = Edge(fx)
  fx.fillA = Texture(root, "ARTWORK", 0)
  fx.fillA:SetPoint("TOPLEFT", root, "TOPLEFT", 0, 0)
  fx.fillA:SetPoint("BOTTOMLEFT", root, "BOTTOMLEFT", 0, 0)
  fx.fillB = Texture(root, "ARTWORK", 0)
  fx.fillB:SetPoint("TOPLEFT", fx.fillA, "TOPRIGHT", 0, 0)
  fx.fillB:SetPoint("BOTTOMLEFT", fx.fillA, "BOTTOMRIGHT", 0, 0)
  fx.fillB:SetPoint("RIGHT", fill, "RIGHT", 0, 0)
  fx.pattern = Texture(root, "ARTWORK", 2)
  fx.vine = Texture(root, "ARTWORK", 3)
  fx.vine:SetTexture(WHITE)
  fx.red = Texture(root, "ARTWORK", 7)
  fx.red:SetPoint("TOPLEFT", root, "TOPLEFT", 0, 0)
  fx.red:SetPoint("BOTTOMLEFT", root, "BOTTOMLEFT", 0, 0)
  fx.red:SetPoint("RIGHT", fill, "RIGHT", 0, 0)
  Gradient(fx.red, "HORIZONTAL", RED[1], RED[2])
  fx.red:Hide()
  fx.latency = Texture(root, "ARTWORK", 5)
  fx.latency:SetColorTexture(LATENCY[1], LATENCY[2], LATENCY[3], LATENCY[4])
  fx.latency:SetPoint("TOPRIGHT", root, "TOPRIGHT", 0, 0)
  fx.latency:SetPoint("BOTTOMRIGHT", root, "BOTTOMRIGHT", 0, 0)
  fx.latency:Hide()
  fx.latencyEdge = Texture(root, "ARTWORK", 6)
  fx.latencyEdge:SetColorTexture(0.97, 0.44, 0.44, 0.9)
  fx.latencyEdge:SetPoint("TOPRIGHT", fx.latency, "TOPLEFT", 1, 0)
  fx.latencyEdge:SetPoint("BOTTOMRIGHT", fx.latency, "BOTTOMLEFT", 1, 0)
  fx.latencyEdge:SetWidth(1)
  fx.latencyEdge:Hide()
  fx.push = Texture(root, "ARTWORK", 6)
  fx.push:SetTexture(MEDIA .. "pat_stripes", "REPEAT", "REPEAT")
  Tint(fx.push, PUSH, PUSH[4])
  fx.push:Hide()
  fx.ticksPool = Pool(fx, "tickPool", root, "OVERLAY", 1)
  fx.line = Texture(root, "OVERLAY", 2)
  fx.line:SetTexture(WHITE)
  fx.line:SetPoint("TOP", fill, "TOPRIGHT", 0, 2)
  fx.line:SetPoint("BOTTOM", fill, "BOTTOMRIGHT", 0, -2)
  fx.line:Hide()
  -- ornate: ring, glow, caps (outside the bar)
  fx.outer = Lines(root, { 0, 0, 0, 1 })
  PlaceLines(fx.outer, root, 4, 1)
  fx.ring = Lines(root, { 1, 1, 1, 1 })
  PlaceLines(fx.ring, root, 3, 3)
  fx.glow = Texture(root, "BACKGROUND", -8, MEDIA .. "spr_glow")
  fx.glow:SetPoint("TOPLEFT", root, "TOPLEFT", -16, 12)
  fx.glow:SetPoint("BOTTOMRIGHT", root, "BOTTOMRIGHT", 16, -12)
  Blend(fx.glow, true)
  fx.capL = Texture(root, "BORDER", 2)
  fx.capR = Texture(root, "BORDER", 2)
  fx.capR:SetTexCoord(1, 0, 0, 1)
  ShowList(fx.outer, false)
  ShowList(fx.ring, false)
  fx.glow:Hide()
  fx.capL:Hide()
  fx.capR:Hide()
  -- the moving edge and its particles
  local edge = CreateFrame("Frame", nil, root)
  edge:SetSize(1, 1)
  edge:SetPoint("CENTER", fill, "RIGHT", 0, 0)
  edge:SetFrameLevel(level + 3)
  fx.edge = edge
  fx.spritePool = Pool(fx, "spritePool", edge, "OVERLAY", 3)
  fx.edgeParts = Pool(fx, "edgePartPool", edge, "OVERLAY", 4)
  fx.fillParts = Pool(fx, "fillPartPool", root, "OVERLAY", 0)
  -- finish flash
  local flash = CreateFrame("Frame", nil, bar)
  flash:SetAllPoints(bar)
  flash:SetFrameLevel(level + 4)
  fx.flash = Texture(flash, "OVERLAY", 7, MEDIA .. "spr_glow")
  fx.flash:SetPoint("TOPLEFT", bar, "TOPLEFT", -10, 8)
  fx.flash:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", 10, -8)
  Blend(fx.flash, true)
  fx.flash:SetAlpha(0)
  fx.flashFrame = flash
  -- text over everything (the bar's own name and time, when they are the bar's own regions)
  local text = CreateFrame("Frame", nil, bar)
  text:SetAllPoints(bar)
  text:SetFrameLevel(level + 6)
  fx.textFrame = text
  fx.delay = text:CreateFontString(nil, "OVERLAY")
  if CB.Font then
    CB.Font(fx.delay, 10)
  else
    fx.delay:SetFontObject(GameFontNormalSmall)
  end
  fx.delay:SetTextColor(0.99, 0.65, 0.65)
  fx.delay:SetPoint("RIGHT", bar, "RIGHT", -32, 0)
  fx.delay:Hide()
  -- the queue strip under a craft
  local queue = CreateFrame("Frame", nil, bar)
  queue:SetPoint("TOPLEFT", bar, "BOTTOMLEFT", 0, -4)
  queue:SetPoint("TOPRIGHT", bar, "BOTTOMRIGHT", 0, -4)
  queue:SetHeight(3)
  queue:Hide()
  fx.queue = queue
  fx.queuePool = Pool(fx, "queuePool", queue, "ARTWORK", 0)
  root:SetScript("OnShow", function()
    CB.Wake(fx)
  end)
  root:SetScript("OnHide", function()
    active[fx] = nil
  end)
  root:Hide()
  return fx
end

-- Moves a bar's own name and time over our layers (when they are its own regions, not Skins' frames).
function CB.LiftText(fx, regions)
  for _, region in ipairs(regions) do
    if type(region) == "table" and region.GetParent and region:GetParent() == fx.bar and region.SetParent then
      region:SetParent(fx.textFrame)
      if region.SetDrawLayer then
        region:SetDrawLayer("OVERLAY", 7)
      end
    end
  end
end

-- The look's size: drawn for a 22 px bar, scaled to the bar's height (never under 60 %).
local function Scale(fx)
  local h = Num(fx.bar:GetHeight()) or 22
  return math.max(0.6, math.min(1.4, h / 22))
end

local MOTIONS -- below

-- A particle with its random start (rolled again on every loop).
local function Roll(p)
  local s = p.spec
  p.size = Range(s.size) * p.scale
  p.ratio = s.ratio or 1
  p.u = Rand() * 0.96
  p.jx, p.jy = Rand(), Rand()
  local colors = s.colors
  local c = colors and colors[math.floor(Rand() * #colors) + 1]
  Tint(p.tex, c, s.alpha or 1)
  p.tex:SetSize(p.size, p.size * p.ratio)
end

local function AddParticles(fx, spec, scale)
  local pool
  if spec.where == "edge" then
    pool = fx.edgeParts
  else
    pool = fx.fillParts
  end
  for i = 1, spec.count do
    local tex = Take(pool)
    tex:SetTexture(spec.file)
    Blend(tex, spec.add or spec.glow)
    local p = { tex = tex, spec = spec, scale = scale, index = i, count = spec.count, period = Range(spec.period),
      offset = Rand() }
    Roll(p)
    fx.parts[#fx.parts + 1] = p
  end
end

local function PatternFile(file)
  return MEDIA .. file
end

-- Shows a look (a key of CB.STYLES; nil = none of ours: the bar as it was). opts.frame / opts.particles from the
-- page: false leaves those out.
function CB.SetLook(fx, key, opts)
  opts = opts or fx.lookOpts or {}
  fx.lookOpts = opts
  local style = key and CB.STYLES[key]
  fx.key = style and key or nil
  fx.style = style
  Release(fx.spritePool)
  Release(fx.edgeParts)
  Release(fx.fillParts)
  Release(fx.decor)
  fx.sprites, fx.parts = {}, {}
  if not (style and style.real) then
    CB.RealHide(fx)
  end
  if not style then
    fx.root:Hide()
    fx.flash:SetAlpha(0)
    active[fx] = nil
    return
  end
  if style.real then
    CB.RealShow(fx, key, style, opts)
    return
  end
  local scale = Scale(fx)
  fx.scale = scale
  local colors = style.theme and ThemeFill() or style.fill
  fx.colors = colors
  if style.vertical then
    Gradient(fx.fillA, "VERTICAL", colors[3], colors[1])
    fx.fillB:Hide()
    fx.vertical = true
  else
    Gradient(fx.fillA, "HORIZONTAL", colors[1], colors[2])
    Gradient(fx.fillB, "HORIZONTAL", colors[2], colors[3])
    fx.fillB:Show()
    fx.vertical = false
  end
  -- pattern
  local pat = style.pattern
  fx.pat = pat
  if pat then
    fx.pattern:SetTexture(PatternFile(pat.file), "REPEAT", "REPEAT")
    if fx.pattern.SetHorizTile then
      fx.pattern:SetHorizTile(false)
      fx.pattern:SetVertTile(false)
    end
    Blend(fx.pattern, pat.add)
    Tint(fx.pattern, pat.color, pat.alpha or 1)
    fx.pattern:ClearAllPoints()
    local band = pat.band and pat.band * scale
    if band then
      local top = (pat.top and pat.top * scale) or nil
      if top then
        fx.pattern:SetPoint("TOPLEFT", fx.root, "TOPLEFT", 0, -top)
        fx.pattern:SetPoint("RIGHT", Edge(fx), "RIGHT", 0, 0)
      else
        fx.pattern:SetPoint("LEFT", fx.root, "LEFT", 0, 0)
        fx.pattern:SetPoint("RIGHT", Edge(fx), "RIGHT", 0, 0)
      end
      fx.pattern:SetHeight(band)
    else
      fx.pattern:SetPoint("TOPLEFT", fx.root, "TOPLEFT", 0, 0)
      fx.pattern:SetPoint("BOTTOMLEFT", fx.root, "BOTTOMLEFT", 0, 0)
      fx.pattern:SetPoint("RIGHT", Edge(fx), "RIGHT", 0, 0)
    end
    fx.pattern:Show()
  else
    fx.pattern:Hide()
  end
  -- vine (Wildgrowth): along the top of the fill
  if style.vine then
    fx.vine:ClearAllPoints()
    fx.vine:SetPoint("BOTTOMLEFT", fx.root, "TOPLEFT", 0, 1)
    fx.vine:SetPoint("RIGHT", Edge(fx), "RIGHT", 0, 0)
    fx.vine:SetHeight(math.max(2, 3 * scale))
    fx.vine:SetVertexColor(style.vine[1], style.vine[2], style.vine[3], 1)
    fx.vine:Show()
  else
    fx.vine:Hide()
  end
  -- the bright line at the edge
  if style.line then
    fx.line:SetWidth(math.max(1, (style.lineWidth or 2) * scale))
    fx.line:SetVertexColor(style.line[1], style.line[2], style.line[3], 1)
    fx.line:Show()
  else
    fx.line:Hide()
  end
  -- marks on the bar (Opening) and pictures on the empty track (Hearthstone's house)
  if style.marks then
    for _, at in ipairs(style.marks) do
      local t = Take(fx.decor)
      t:SetTexture(WHITE)
      t:SetDrawLayer("ARTWORK", 4)
      local c = style.markColor
      t:SetVertexColor(c[1], c[2], c[3], 0.6)
      t:ClearAllPoints()
      t:SetWidth(math.max(1, 2 * scale))
      t:SetPoint("TOP", fx.root, "TOPLEFT", 0, 0)
      t:SetPoint("BOTTOM", fx.root, "BOTTOMLEFT", 0, 0)
      t.codexAt = at
    end
  end
  for _, spec in ipairs(style.track or {}) do
    local t = Take(fx.decor)
    t:SetTexture(spec.file)
    t:SetDrawLayer("BORDER", 1)
    Tint(t, spec.color, spec.alpha or 1)
    t:ClearAllPoints()
    t:SetSize(spec.w * scale, spec.h * scale)
    t:SetPoint("RIGHT", fx.root, "RIGHT", -(spec.right or 4) * scale, 0)
    t.codexAt = nil
  end
  -- the edge's pictures
  if opts.particles ~= false then
    for _, spec in ipairs(style.edge or {}) do
      local t = Take(fx.spritePool)
      t:SetTexture(spec.file)
      Blend(t, spec.add)
      if spec.tinted == false then
        t:SetVertexColor(1, 1, 1, spec.alpha or 1)
      else
        Tint(t, spec.color, spec.alpha or 1)
      end
      t:SetRotation(0)
      t:ClearAllPoints()
      t:SetSize(spec.w * scale, spec.h * scale)
      t:SetPoint("CENTER", fx.edge, "CENTER", (spec.x or 0) * scale, (spec.y or 0) * scale)
      fx.sprites[#fx.sprites + 1] = { tex = t, spec = spec, phase = spec.phase or Rand() }
    end
    for _, spec in ipairs(style.particles or {}) do
      AddParticles(fx, spec, scale)
    end
  end
  -- ornate frame
  local frame = opts.frame ~= false and style.frame
  ShowList(fx.outer, frame and true or false)
  ShowList(fx.ring, frame and true or false)
  if frame then
    for _, t in ipairs(fx.ring) do
      t:SetColorTexture(frame.ring[1], frame.ring[2], frame.ring[3], 1)
    end
    Tint(fx.glow, frame.glow, 0.55)
    fx.glow:Show()
    local capH = math.max(16, (Num(fx.bar:GetHeight()) or 14) * 1.7)
    local capW = capH * 2 / 3
    for side, cap in pairs({ L = fx.capL, R = fx.capR }) do
      cap:SetTexture(MEDIA .. frame.caps)
      if frame.capColor then
        Tint(cap, frame.capColor, 1)
      else
        cap:SetVertexColor(1, 1, 1, 1)
      end
      cap:ClearAllPoints()
      cap:SetSize(capW, capH)
      if side == "L" then
        cap:SetPoint("RIGHT", fx.root, "LEFT", 2, 0)
      else
        cap:SetPoint("LEFT", fx.root, "RIGHT", -2, 0)
      end
      cap:Show()
    end
  else
    fx.glow:Hide()
    fx.capL:Hide()
    fx.capR:Hide()
  end
  Tint(fx.flash, style.light or { 1, 1, 1 }, 1)
  fx.flash:SetAlpha(0)
  fx.root:Show()
  CB.Wake(fx)
end

-- States ---------------------------------------------------------------------------------------------------------

-- A new cast: no red, no pushback, no flash; ticks / latency / queue set by the caller.
function CB.Reset(fx)
  fx.failed, fx.shakeAt, fx.flashAt = nil, nil, nil
  fx.red:Hide()
  fx.push:Hide()
  fx.pushFrom, fx.pushTo = nil, nil
  fx.delay:Hide()
  fx.latency:Hide()
  fx.latencyEdge:Hide()
  fx.latencyFrac = nil
  Release(fx.ticksPool)
  fx.ticks = {}
  fx.queue:Hide()
  fx.flash:SetAlpha(0)
  if fx.root then
    fx.root:ClearAllPoints()
    fx.root:SetAllPoints(fx.bar)
  end
end

-- Tick marks: n ticks over the channel (marks between them, from the left).
function CB.SetTicks(fx, n)
  Release(fx.ticksPool)
  fx.ticks = {}
  if type(n) ~= "number" or n < 2 or n > 30 then
    return
  end
  for k = 1, n - 1 do
    local t = Take(fx.ticksPool)
    t:SetTexture(WHITE)
    t:SetVertexColor(1, 1, 1, 0.8)
    t:ClearAllPoints()
    t:SetWidth(2)
    t:SetPoint("TOP", fx.root, "TOPLEFT", 0, 3)
    t:SetPoint("BOTTOM", fx.root, "BOTTOMLEFT", 0, -3)
    fx.ticks[#fx.ticks + 1] = { tex = t, at = k / n }
  end
end

-- The latency zone: frac of the bar at its right end (nil = none).
function CB.SetLatency(fx, frac)
  fx.latencyFrac = (type(frac) == "number" and frac > 0) and math.min(0.4, frac) or nil
  fx.latency:SetShown(fx.latencyFrac ~= nil)
  fx.latencyEdge:SetShown(fx.latencyFrac ~= nil)
end

-- Pushback: the part lost between `from` (where the edge was) and `to` (where it is now), and the time added.
function CB.SetPush(fx, from, to, seconds)
  if type(from) ~= "number" or type(to) ~= "number" or from <= to then
    return
  end
  fx.pushFrom, fx.pushTo = math.min(1, from), math.max(0, to)
  fx.push:Show()
  if type(seconds) == "number" and seconds > 0 then
    fx.delay:SetFormattedText("+%.1f", seconds)
    fx.delay:Show()
  end
end

function CB.Fail(fx, shake)
  fx.failed = true
  fx.red:Show()
  local S = fx.real
  if S and S.on and S.st == "cast" then
    S.st, S.st0 = "fail", GetTime()
    S.B.on = false
    if S.look.fail and S.particles then
      S.look.fail(S, S.st0)
    end
  end
  fx.shakeAt = shake and GetTime() or nil
  CB.Wake(fx)
end

function CB.Flash(fx)
  if not fx.style then
    return
  end
  CB.Finish(fx)
  fx.flashAt = GetTime()
  CB.Wake(fx)
end

-- A cast finished: a realistic look plays its finish (with or without the flash).
function CB.Finish(fx)
  local S = fx.real
  if S and S.on and S.st == "cast" then
    S.st, S.st0 = "done", GetTime()
    S.B.on = false
    if S.look.finish and S.particles then
      S.look.finish(S, S.st0)
    end
    S.flashAt = S.st0
  end
end

-- A craft queue: done of total under the bar (total under 2: none).
function CB.SetQueue(fx, done, total)
  Release(fx.queuePool)
  if type(total) ~= "number" or total < 2 then
    fx.queue:Hide()
    return
  end
  local shown = math.min(total, 40)
  local width = Num(fx.queue:GetWidth()) or Num(fx.bar:GetWidth()) or 200
  local step = width / shown
  for i = 1, shown do
    local t = Take(fx.queuePool)
    t:SetTexture(WHITE)
    local lit = i <= math.floor(done / total * shown + 0.5)
    if lit then
      t:SetVertexColor(0.94, 0.76, 0.31, 1)
    else
      t:SetVertexColor(0.23, 0.19, 0.25, 1)
    end
    t:ClearAllPoints()
    t:SetPoint("TOPLEFT", fx.queue, "TOPLEFT", (i - 1) * step, 0)
    t:SetSize(math.max(1, step - 2), 3)
  end
  fx.queue:Show()
end

-- Moving it ------------------------------------------------------------------------------------------------------

-- Particle motions: x, y (offsets from the particle's home), alpha, scale, rotation; f = 0..1 through its loop.
MOTIONS = {
  rise = function(p, f, s)
    local a = f < 0.15 and f / 0.15 or 1 - (f - 0.15) / 0.85
    return -p.jx * 16 * s - 14 * f * s, (p.jy - 0.5) * 16 * s + 30 * f * s, a, 1 - 0.7 * f
  end,
  fall = function(p, f, s)
    local a = f < 0.2 and f / 0.2 or 1 - (f - 0.2) / 0.8
    return 0, 14 * s - 40 * f * s, a, 1, f * math.pi
  end,
  drift = function(p, f, s)
    local a = (f < 0.3 and f / 0.3 or 1 - (f - 0.3) / 0.7) * 0.8
    return -4 * s - 44 * f * s, (p.jy - 0.5) * 8 * s, a, 0.6 + 1.1 * f
  end,
  suck = function(p, f, s)
    local sx, sy = -26 - p.jx * 8, (p.index % 2 == 0 and 1 or -1) * (10 + p.jy * 6)
    local a = f < 0.3 and f / 0.3 or 1
    return sx * (1 - f) * s, sy * (1 - f) * s, a * (1 - f * 0.4), 1
  end,
  twinkle = function(p, f)
    local v = math.sin(f * math.pi)
    return 0, 0, v, math.max(0.05, v)
  end,
  bubble = function(p, f, s)
    local a = f < 0.2 and f / 0.2 * 0.9 or 0.9 * (1 - (f - 0.2) / 0.8)
    return 0, -8 * s + 20 * f * s, a, 1
  end,
  drip = function(p, f, s)
    return 0, -18 * f * s, 1 - f, 0.6 + 0.7 * f
  end,
  sway = function(p, f)
    return 0, 0, 1, 1, math.sin(f * TAU) * 0.45
  end,
  burst = function(p, f, s)
    local angle = p.jx * TAU
    local d = 14 * f * s
    return math.cos(angle) * d - 3 * s, math.sin(angle) * d, 1 - f, 1 - 0.5 * f
  end,
  tumble = function(p, f, s)
    local a = f < 0.15 and f / 0.15 or 1 - (f - 0.15) / 0.85
    return -p.jx * 30 * s - 6 * f * s, 10 * s - 36 * f * s, a, 1, f * math.pi * 2
  end,
}
CB.MOTIONS = MOTIONS

local function Wave(t, speed, phase)
  return math.sin((t * speed + phase) * TAU)
end

local function MoveSprite(sprite, now, scale)
  local spec, tex = sprite.spec, sprite.tex
  local m, speed, phase = spec.motion, spec.speed or 1, sprite.phase
  local w, h = spec.w * scale, spec.h * scale
  local x, y = (spec.x or 0) * scale, (spec.y or 0) * scale
  local alpha = spec.alpha or 1
  if m == "flicker" then
    local k = 1 + 0.15 * Wave(now, speed, phase) + 0.1 * Wave(now, speed * 1.7, phase * 2)
    tex:SetSize(w * (2 - k) ^ 0.3, h * k)
    tex:SetAlpha(alpha * (0.85 + 0.15 * Wave(now, speed * 1.3, phase)))
    y = y + (h * k - h) / 2
  elseif m == "spin" then
    tex:SetRotation((now * speed + phase) * TAU % TAU)
  elseif m == "pulse" then
    tex:SetAlpha(alpha * (0.55 + 0.45 * (0.5 + 0.5 * Wave(now, speed, phase))))
  elseif m == "bob" then
    y = y + 2.5 * scale * Wave(now, speed, phase)
  elseif m == "sway" then
    tex:SetRotation(0.35 * Wave(now, speed, phase))
  elseif m == "puff" then
    local f = (now * speed + phase) % 1
    tex:SetSize(w * (0.4 + f), h * (0.4 + f))
    tex:SetAlpha(alpha * 0.9 * (1 - f))
  elseif m == "zap" then
    local f = (now * speed + phase) % 1
    tex:SetAlpha(alpha * (((f > 0.08 and f < 0.16) or (f > 0.24 and f < 0.3)) and 1 or 0))
  elseif m == "orbit" then
    local a = (now * speed + phase) * TAU
    local r = (spec.radius or 12) * scale
    x, y = x + math.cos(a) * r, y + math.sin(a) * r * 0.5
  end
  tex:ClearAllPoints()
  tex:SetPoint("CENTER", sprite.tex:GetParent(), "CENTER", x, y)
end

local function MoveParticle(fx, p, now, fillWidth, s)
  local f = ((now / p.period) + p.offset) % 1
  if p.last and f < p.last then
    Roll(p)
  end
  p.last = f
  local x, y, alpha, size, rot = MOTIONS[p.spec.motion](p, f, s)
  local tex = p.tex
  tex:SetAlpha(math.max(0, math.min(1, alpha or 1)) * (p.spec.alpha or 1))
  local z = math.max(0.05, size or 1)
  tex:SetSize(p.size * z, p.size * p.ratio * z)
  if rot and tex.SetRotation then
    tex:SetRotation(rot)
  end
  tex:ClearAllPoints()
  local where = p.spec.where
  if where == "edge" then
    tex:SetPoint("CENTER", fx.edge, "CENTER", x, y)
  elseif where == "below" then
    tex:SetPoint("TOP", fx.root, "BOTTOMLEFT", p.u * fillWidth + x, 1 + y)
  elseif where == "vine" then
    local at = (0.04 + (p.index - 1) * (0.92 / math.max(1, p.count - 1))) * fillWidth
    tex:SetPoint("BOTTOMLEFT", fx.root, "TOPLEFT", at, 0)
  else
    local h = Num(fx.root:GetHeight()) or 14
    tex:SetPoint("CENTER", fx.root, "LEFT", p.u * fillWidth + x, (p.jy - 0.5) * h * 0.7 + y)
  end
  -- a fill particle past the fill's end hides
  if where ~= "edge" and where ~= "vine" and p.u * fillWidth > fillWidth - 2 then
    tex:SetAlpha(0)
  end
end

local function Update(fx, now)
  local bar = fx.bar
  local width = Num(bar:GetWidth()) or 0
  local texture = Edge(fx)
  local fillWidth = texture ~= bar and Num(texture:GetWidth()) or width
  if fx.opts.fillWidth then
    fillWidth = fx.opts.fillWidth()
  end
  if not fillWidth or width <= 0 then
    return
  end
  local frac = math.max(0, math.min(1, fillWidth / width))
  fx.frac = frac
  local show = fillWidth >= 1
  if fx.real and fx.real.on then
    CB.RealUpdate(fx, now, fillWidth, width)
  end
  -- the two gradient halves
  if fx.real and fx.real.on then
    fx.fillA:Hide()
    fx.fillB:Hide()
  elseif fx.vertical then
    fx.fillA:SetWidth(math.max(0.01, fillWidth))
  else
    fx.fillA:SetWidth(math.max(0.01, fillWidth * 0.6))
  end
  if not (fx.real and fx.real.on) then
    fx.fillA:SetShown(show)
    fx.fillB:SetShown(show and not fx.vertical)
  end
  -- the pattern scrolls
  local pat = fx.pat
  if pat and show then
    local s = fx.scale
    local tw, th = pat.tile[1] * s, pat.tile[2] * s
    local u0 = -((pat.scroll or 0) * now / tw) % 1
    local v0 = ((pat.rise or 0) * now / th) % 1
    local ph = pat.band and pat.band * s or (Num(fx.root:GetHeight()) or 14)
    fx.pattern:SetTexCoord(u0, u0 + fillWidth / tw, v0, v0 + ph / th)
    local alpha = pat.alpha or 1
    if pat.pulse then
      alpha = alpha * (0.55 + 0.45 * (0.5 + 0.5 * Wave(now, 0.55, 0)))
    elseif pat.flicker then
      local f = (now * 0.75) % 1
      alpha = alpha * (((f > 0.08 and f < 0.24) or (f > 0.5 and f < 0.56)) and 1 or 0.15)
    end
    fx.pattern:SetAlpha(alpha)
    fx.pattern:Show()
  elseif pat then
    fx.pattern:Hide()
  end
  if fx.style and fx.style.linePulse then
    fx.line:SetAlpha(0.6 + 0.4 * Wave(now, 1.8, 0))
  end
  fx.line:SetShown(fx.style and fx.style.line and show and true or false)
  fx.edge:SetShown(show)
  -- marks at fixed places
  for i = 1, fx.decor.used do
    local t = fx.decor[i]
    if t.codexAt then
      t:ClearAllPoints()
      t:SetPoint("TOP", fx.root, "TOPLEFT", t.codexAt * width, 0)
      t:SetPoint("BOTTOM", fx.root, "BOTTOMLEFT", t.codexAt * width, 0)
    end
  end
  -- sprites and particles
  local s = fx.scale or 1
  for _, sprite in ipairs(fx.sprites) do
    MoveSprite(sprite, now, s)
  end
  for _, p in ipairs(fx.parts) do
    MoveParticle(fx, p, now, fillWidth, s)
  end
  -- ticks: bright while still to come (the fill not yet past them), a flash as one lands
  for _, tick in ipairs(fx.ticks) do
    tick.tex:ClearAllPoints()
    tick.tex:SetPoint("TOP", fx.root, "TOPLEFT", tick.at * width, 3)
    tick.tex:SetPoint("BOTTOM", fx.root, "BOTTOMLEFT", tick.at * width, -3)
    local ahead = tick.at < frac
    if tick.ahead and not ahead then
      tick.landed = now
    end
    tick.ahead = ahead
    local alpha = ahead and 0.85 or 0.25
    if tick.landed and now - tick.landed < 0.4 then
      alpha = 1 - (now - tick.landed) / 0.4 * 0.75
    end
    tick.tex:SetAlpha(alpha)
  end
  -- latency and pushback
  if fx.latencyFrac then
    fx.latency:SetWidth(math.max(1, fx.latencyFrac * width))
  end
  if fx.pushFrom then
    fx.push:ClearAllPoints()
    fx.push:SetPoint("TOPLEFT", fx.root, "TOPLEFT", fx.pushTo * width, 0)
    fx.push:SetPoint("BOTTOMLEFT", fx.root, "BOTTOMLEFT", fx.pushTo * width, 0)
    local pw = math.max(1, (fx.pushFrom - fx.pushTo) * width)
    fx.push:SetWidth(pw)
    local h = Num(fx.root:GetHeight()) or 14
    fx.push:SetTexCoord(0, pw / 8, 0, h / 8)
  end
  -- finish flash: swells and fades in half a second
  if fx.flashAt then
    local t = (now - fx.flashAt) / 0.5
    if t >= 1 then
      fx.flashAt = nil
      fx.flash:SetAlpha(0)
    else
      fx.flash:SetAlpha(1 - t)
      fx.flash:ClearAllPoints()
      local grow = 8 + 18 * t
      fx.flash:SetPoint("TOPLEFT", bar, "TOPLEFT", -10, grow)
      fx.flash:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", 10, -grow)
    end
  end
  -- interrupt shake: 0.35 s
  if fx.shakeAt then
    local t = now - fx.shakeAt
    fx.root:ClearAllPoints()
    if t >= 0.35 then
      fx.shakeAt = nil
      fx.root:SetAllPoints(bar)
    else
      local dx = math.sin(t * 60) * 4 * (1 - t / 0.35)
      fx.root:SetPoint("TOPLEFT", bar, "TOPLEFT", dx, 0)
      fx.root:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", dx, 0)
    end
  end
end
CB.Update = Update

local function OnUpdate()
  local now = GetTime()
  local any = false
  for fx in pairs(active) do
    if fx.root:IsVisible() and fx.style then
      any = true
      local ok, err = pcall(Update, fx, now)
      if not ok then
        active[fx] = nil
        geterrorhandler()(err)
      end
    else
      active[fx] = nil
    end
  end
  if not any then
    driver:SetScript("OnUpdate", nil)
  end
end

function CB.Wake(fx)
  if not fx.style then
    return
  end
  active[fx] = true
  if not driver then
    driver = CreateFrame("Frame")
    CB.driver = driver
  end
  driver:SetScript("OnUpdate", OnUpdate)
end

-- Realistic looks ------------------------------------------------------------------------------------------------
-- (Styles.lua group "real", RealCast.lua, the engine Real.lua): a fill texture baked from the gallery that tiles
-- and moves, a second one over it, shading, a light at the moving edge, the look's frame in three pieces, and three
-- drawing hosts: behind the bar, clipped to the fill, in front. fx.real (S) is the look's state (RealCast.lua's
-- header). Built the first time a bar shows a realistic look.

local RL = ns.barsreal
local UNITS = 22

local function GradientA(texture, orientation, color, from, to)
  texture:SetColorTexture(1, 1, 1, 1)
  if texture.SetGradient and CreateColor then
    local ok = pcall(texture.SetGradient, texture, orientation, CreateColor(color[1], color[2], color[3], from),
      CreateColor(color[1], color[2], color[3], to))
    if ok then
      return
    end
  end
  texture:SetColorTexture(color[1], color[2], color[3], (from + to) / 2)
end

local function RealParts(fx)
  if fx.rp then
    return fx.rp
  end
  local root, bar = fx.root, fx.bar
  local level = bar:GetFrameLevel() or 1
  local edge = Edge(fx)
  local rp = {}
  rp.fill = Texture(root, "ARTWORK", 0)
  rp.fill2 = Texture(root, "ARTWORK", 1)
  rp.shadeTop = Texture(root, "ARTWORK", 4)
  rp.shadeBottom = Texture(root, "ARTWORK", 4)
  for _, t in ipairs({ rp.fill, rp.fill2 }) do
    t:SetPoint("TOPLEFT", root, "TOPLEFT", 0, 0)
    t:SetPoint("BOTTOMLEFT", root, "BOTTOMLEFT", 0, 0)
    t:SetPoint("RIGHT", edge, "RIGHT", 0, 0)
  end
  rp.shadeTop:SetPoint("TOPLEFT", root, "TOPLEFT", 0, 0)
  rp.shadeTop:SetPoint("RIGHT", edge, "RIGHT", 0, 0)
  GradientA(rp.shadeTop, "VERTICAL", { 1, 1, 1 }, 0, 0.3)
  rp.shadeBottom:SetPoint("BOTTOMLEFT", root, "BOTTOMLEFT", 0, 0)
  rp.shadeBottom:SetPoint("RIGHT", edge, "RIGHT", 0, 0)
  GradientA(rp.shadeBottom, "VERTICAL", { 0, 0, 0 }, 0.45, 0)
  rp.edgeLight = Texture(root, "ARTWORK", 5)
  rp.edgeLight:SetPoint("TOPRIGHT", edge, "TOPRIGHT", 0, 0)
  rp.edgeLight:SetPoint("BOTTOMRIGHT", edge, "BOTTOMRIGHT", 0, 0)
  rp.bloom = Texture(root, "BACKGROUND", -7, RL.DIR .. "soft")
  Blend(rp.bloom, true)
  rp.inset = Texture(root, "BACKGROUND", -1)
  rp.inset:SetPoint("TOPLEFT", root, "TOPLEFT", 0, 0)
  rp.inset:SetPoint("TOPRIGHT", root, "TOPRIGHT", 0, 0)
  GradientA(rp.inset, "VERTICAL", { 0, 0, 0 }, 0, 0.65)
  rp.frame = { Texture(root, "OVERLAY", -8), Texture(root, "OVERLAY", -8), Texture(root, "OVERLAY", -8) }
  rp.back = CreateFrame("Frame", nil, bar)
  rp.back:SetAllPoints(bar)
  rp.back:SetFrameLevel(level + 1)
  rp.clip = CreateFrame("Frame", nil, root)
  rp.clip:SetPoint("TOPLEFT", root, "TOPLEFT", 0, 0)
  rp.clip:SetPoint("BOTTOMLEFT", root, "BOTTOMLEFT", 0, 0)
  rp.clip:SetPoint("RIGHT", edge, "RIGHT", 0, 0)
  rp.clip:SetFrameLevel(level + 3)
  if rp.clip.SetClipsChildren then
    rp.clip:SetClipsChildren(true)
  end
  rp.front = CreateFrame("Frame", nil, root)
  rp.front:SetAllPoints(root)
  rp.front:SetFrameLevel(level + 5)
  rp.views = { RL.NewView(rp.back), RL.NewView(rp.clip), RL.NewView(rp.front) }
  rp.all = { rp.fill, rp.fill2, rp.shadeTop, rp.shadeBottom, rp.edgeLight, rp.bloom, rp.inset, rp.frame[1], rp.frame[2], rp.frame[3] }
  fx.rp = rp
  return rp
end

-- The bar in units (22 tall) from its size in px.
local function Geometry(S, width, height, fillWidth)
  local k = (height and height > 0 and height or UNITS) / UNITS
  local B = S.B
  B.x1, B.ex, B.k = (width or 0) / k, (fillWidth or 0) / k, k
  return k
end

function CB.RealShow(fx, key, style, opts)
  local rp = RealParts(fx)
  fx.pat = nil
  fx.pattern:Hide()
  fx.vine:Hide()
  ShowList(fx.outer, false)
  ShowList(fx.ring, false)
  fx.glow:Hide()
  fx.capL:Hide()
  fx.capR:Hide()
  fx.fillA:Hide()
  fx.fillB:Hide()
  fx.vertical = false
  fx.scale = Scale(fx)
  fx.colors = { style.trackColor, style.glowColor, style.light }
  if style.line then
    fx.line:SetWidth(math.max(1, 1.5 * fx.scale))
    fx.line:SetVertexColor(style.line[1], style.line[2], style.line[3], 1)
    fx.line:Show()
  else
    fx.line:Hide()
  end
  rp.fill:SetTexture(RL.DIR .. "fill_" .. style.tex, "REPEAT", "CLAMP")
  rp.fill:SetVertexColor(1, 1, 1, 1)
  if style.tex2 then
    rp.fill2:SetTexture(RL.DIR .. "fill_" .. style.tex2, "REPEAT", "CLAMP")
    Blend(rp.fill2, true)
  end
  local tc, gc = style.trackColor, style.glowColor
  fx.track:SetColorTexture(tc[1], tc[2], tc[3], 0.96)
  rp.bloom:SetVertexColor(gc[1], gc[2], gc[3], 0.35)
  GradientA(rp.edgeLight, "HORIZONTAL", gc, 0, 0.55)
  Blend(rp.edgeLight, true)
  for _, t in ipairs(rp.all) do
    t:Show()
  end
  rp.fill2:SetShown(style.tex2 ~= nil)
  local S = fx.real or {}
  fx.real = S
  S.frame = opts.frame ~= false and style.realFrame or nil
  S.frameKey = nil
  for _, t in ipairs(rp.frame) do
    t:SetShown(S.frame ~= nil)
  end
  local look = CB.REAL[style.real] or {}
  local particles = opts.particles ~= false
  if S.key ~= key or S.particles ~= particles then
    for _, view in ipairs(rp.views) do
      RL.Clear(view)
    end
    S.key, S.look, S.style, S.particles = key, look, style, particles
    S.B = { x0 = 0, x1 = 200, y0 = 0, y1 = UNITS, h = UNITS, yc = UNITS / 2, ex = 0, on = true }
    S.sys = particles and look.sys and look.sys(S) or {}
    S.fxl = {}
  end
  S.on, S.st, S.st0, S.flashAt, S.last = true, "cast", GetTime(), nil, nil
  S.B.on = true
  S.data = {}
  local width = Num(fx.bar:GetWidth()) or 0
  Geometry(S, width, Num(fx.bar:GetHeight()), 0)
  S.inited = width > 0
  if S.inited and particles and look.init then
    look.init(S)
  end
  S.k = nil
  Tint(fx.flash, style.light or { 1, 1, 1 }, 1)
  fx.flash:SetAlpha(0)
  fx.root:Show()
  CB.Wake(fx)
end

function CB.RealHide(fx)
  local rp, S = fx.rp, fx.real
  if S then
    S.on, S.key = false, nil
  end
  if not rp then
    return
  end
  for _, t in ipairs(rp.all) do
    t:Hide()
  end
  for _, view in ipairs(rp.views) do
    RL.Clear(view)
  end
  fx.track:SetColorTexture(TRACK[1], TRACK[2], TRACK[3], TRACK[4])
end

local function Tex2Alpha(style, now)
  if style.tex2Flicker then
    return 0.25 + 0.2 * math.sin(now * 7) * math.sin(now * 3.1)
  elseif style.tex2Pulse then
    return 0.35 + 0.3 * (0.5 + 0.5 * math.sin(now * 2.3))
  end
  return style.tex2Alpha or 0.4
end

function CB.RealUpdate(fx, now, fillWidth, width)
  local S, rp = fx.real, fx.rp
  local style = S.style
  local h = Num(fx.bar:GetHeight()) or UNITS
  local k = Geometry(S, width, h, fillWidth)
  local B = S.B
  B.on = S.st == "cast"
  if not S.inited and width > 0 then
    S.inited = true
    if S.particles and S.look.init then
      S.look.init(S)
    end
  end
  local show = fillWidth >= 1
  RL.FillCoords(rp.fill, fillWidth, h, UNITS, now * (style.scroll or 0))
  rp.fill:SetShown(show)
  if style.tex2 then
    RL.FillCoords(rp.fill2, fillWidth, h, UNITS, now * (style.scroll2 or 0) + 97)
    rp.fill2:SetAlpha(math.max(0, Tex2Alpha(style, now)))
    rp.fill2:SetShown(show)
  end
  rp.shadeTop:SetHeight(h * 0.4)
  rp.shadeBottom:SetHeight(h * 0.55)
  rp.shadeTop:SetShown(show)
  rp.shadeBottom:SetShown(show)
  rp.edgeLight:SetWidth(math.max(0.01, math.min(fillWidth, 60 * k)))
  rp.edgeLight:SetAlpha(B.on and 1 or 0.3)
  rp.edgeLight:SetShown(show)
  rp.bloom:SetShown(show)
  if S.k ~= k then
    S.k = k
    rp.bloom:ClearAllPoints()
    rp.bloom:SetPoint("TOPLEFT", fx.root, "TOPLEFT", 0, 14 * k)
    rp.bloom:SetPoint("BOTTOMRIGHT", Edge(fx), "BOTTOMRIGHT", 0, -14 * k)
    rp.inset:SetHeight(7 * k)
  end
  if S.frame then
    local key = S.frame .. ":" .. math.floor(width + 0.5) .. ":" .. math.floor(h * 10 + 0.5)
    if S.frameKey ~= key then
      S.frameKey = key
      RL.PlaceFrame(rp.frame, fx.root, "frame_" .. S.frame, UNITS, width, h)
    end
  end
  if not S.particles then
    return
  end
  local dt = S.last and math.min(0.1, math.max(0, now - S.last)) or 0.016
  S.last = now
  local look = S.look
  if look.tick then
    look.tick(S, dt, now)
  end
  for _, sys in ipairs(S.sys) do
    sys:update(dt, now)
  end
  local back, clip, front = rp.views[1], rp.views[2], rp.views[3]
  for _, view in ipairs(rp.views) do
    view.k = k
    RL.Begin(view)
  end
  for _, sys in ipairs(S.sys) do
    if sys.o.layer == "back" then
      sys:draw(back, -4)
    end
  end
  if look.fill and show then
    look.fill(clip, S, now, dt)
  end
  if look.over then
    look.over(front, S, now)
  end
  for _, sys in ipairs(S.sys) do
    if sys.o.layer ~= "back" then
      sys:draw(front, 0)
    end
  end
  if look.top then
    look.top(front, S, now)
  end
  RL.Effects(S.fxl, front, now, 6)
  for _, view in ipairs(rp.views) do
    RL.Finish(view)
  end
end

-- Enemy casts ------------------------------------------------------------------------------------------------------
-- Over an enemy's cast bar (nameplates, target, focus, Codex's own unit frames): a pulsing gold glow while the cast
-- can be interrupted, grey stripes and a shield while it can't. The flag may be secret: the textures take their
-- alpha from it (SetAlphaFromBoolean), nothing reads it.

local ENEMY_GLOW = { 1, 0.84, 0.35 }

function CB.EnemyDecor(bar)
  local decor = bar.codexEnemy
  if decor then
    return decor
  end
  decor = CreateFrame("Frame", nil, bar)
  decor:SetAllPoints(bar)
  decor:SetFrameLevel((bar:GetFrameLevel() or 1) + 3)
  local pulse = CreateFrame("Frame", nil, decor)
  pulse:SetAllPoints(decor)
  decor.pulse = pulse
  local glow = pulse:CreateTexture(nil, "BACKGROUND", nil, -7)
  glow:SetTexture(MEDIA .. "spr_glow")
  glow:SetPoint("TOPLEFT", decor, "TOPLEFT", -10, 8)
  glow:SetPoint("BOTTOMRIGHT", decor, "BOTTOMRIGHT", 10, -8)
  glow:SetVertexColor(ENEMY_GLOW[1], ENEMY_GLOW[2], ENEMY_GLOW[3], 1)
  Blend(glow, true)
  decor.glow = glow
  local ring = Lines(pulse, { ENEMY_GLOW[1], ENEMY_GLOW[2], ENEMY_GLOW[3], 1 }, nil, nil, "OVERLAY")
  PlaceLines(ring, decor, 2, 1)
  decor.ring = ring
  if pulse.CreateAnimationGroup then
    local group = pulse:CreateAnimationGroup()
    group:SetLooping("BOUNCE")
    local fade = group:CreateAnimation("Alpha")
    fade:SetFromAlpha(1)
    fade:SetToAlpha(0.35)
    fade:SetDuration(0.45)
    group:Play()
    decor.group = group
  end
  local stripes = decor:CreateTexture(nil, "OVERLAY", nil, 1)
  stripes:SetTexture(MEDIA .. "pat_stripes", "REPEAT", "REPEAT")
  stripes:SetAllPoints(decor)
  stripes:SetVertexColor(0.85, 0.85, 0.9, 1)
  decor.stripes = stripes
  local shield = decor:CreateTexture(nil, "OVERLAY", nil, 2)
  shield:SetTexture(MEDIA .. "spr_shield")
  shield:SetSize(12, 12)
  shield:SetPoint("CENTER", decor, "LEFT", 0, 0)
  shield:SetVertexColor(0.85, 0.85, 0.9, 1)
  decor.shield = shield
  decor:SetScript("OnSizeChanged", function(self, w, h)
    w, h = Num(w), Num(h)
    if w and h and h > 0 then
      stripes:SetTexCoord(0, w / 10, 0, h / 10)
      shield:SetSize(math.max(10, h * 1.2), math.max(10, h * 1.2))
    end
  end)
  decor:Hide()
  bar.codexEnemy = decor
  return decor
end

local function AlphaFrom(region, flag, yes, no)
  if CB.Readable(flag) ~= nil or flag == nil then
    region:SetAlpha(flag and yes or no)
  elseif region.SetAlphaFromBoolean then
    pcall(region.SetAlphaFromBoolean, region, flag, yes, no)
  else
    region:SetAlpha(0)
  end
end

-- locked: the cast can't be interrupted (true / false / secret). glow, stripes: the page's two options.
function CB.Enemy(bar, locked, glow, stripes)
  if not bar then
    return
  end
  if not glow and not stripes then
    if bar.codexEnemy then
      bar.codexEnemy:Hide()
    end
    return
  end
  local decor = CB.EnemyDecor(bar)
  local shownGlow, shownStripes = glow and 1 or 0, stripes and 0.4 or 0
  AlphaFrom(decor.glow, locked, 0, shownGlow * 0.8)
  for _, line in ipairs(decor.ring) do
    AlphaFrom(line, locked, 0, shownGlow)
  end
  AlphaFrom(decor.stripes, locked, shownStripes, 0)
  AlphaFrom(decor.shield, locked, stripes and 1 or 0, 0)
  decor:Show()
end

function CB.EnemyClear(bar)
  if bar and bar.codexEnemy then
    bar.codexEnemy:Hide()
  end
end
