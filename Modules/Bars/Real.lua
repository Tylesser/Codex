local addonName, ns = ...

-- Realistic bar looks, the engine (2026-12-13, the user's "add all" after the gallery
-- https://claude.ai/artifact/CS8zAcdnuA9wXFwiNxkpsN, sources in tools/bars-gallery): particles, sprites, lines and
-- lightning drawn on a bar, the way the gallery draws them. Shared byte for byte by Codex (Modules/Bars), Tylesser -
-- Spellweave and Tylesser - Brimful: change one, copy it to the others. The host sets ns.castbars.MEDIA or
-- ns.xpbar.MEDIA first (the textures are in its "Real" folder, written by tools/bars-gallery/export/write_bars.py).
--
-- Units: a bar is 22 units tall (the gallery's), x to the right from its left end, y down from its top; a view maps
-- them onto a host frame at k pixels per unit (k = the bar's height / 22). Colours 0-255.
-- A particle system (RL.Sys) is the gallery's Sys: emit(p, t) sets x, y, vx, vy, life, size; rate (per second or
-- function(t)), grav, buoy, drag, turb (+ turbScale, turbSpeed), attract / swirl { x, y, force }, step(p, dt, t)
-- (false = the particle ends); drawn as soft sprites coloured by age (ramp), streaks (lines along the speed) or by
-- drawP(view, p, k). Everything is plain textures and lines on frames of ours: nothing secure, fine in combat.

local RL = {}
ns.barsreal = RL
local host = ns.castbars or ns.xpbar
RL.DIR = assert(host and host.MEDIA, "realistic bars: the host sets its MEDIA first") .. "Real\\"
RL.UNITS = 22
RL.detail = 1 -- particle rates (the gallery window draws many bars at once: less)

local TAU = math.pi * 2
local sin, cos, floor, sqrt, abs, min, max = math.sin, math.cos, math.floor, math.sqrt, math.abs, math.min, math.max
local random = math.random
local function rnd(a, b)
  return a + random() * (b - a)
end
local function clamp01(v)
  return v < 0 and 0 or (v > 1 and 1 or v)
end
local function lerp(a, b, t)
  return a + (b - a) * t
end
RL.rnd, RL.clamp01, RL.lerp, RL.TAU = rnd, clamp01, lerp, TAU

function RL.H(i, k)
  local s = sin(i * 12.9898 + (k or 0) * 78.233) * 43758.5453
  return s - floor(s)
end

RL.EASE = {
  out3 = function(k)
    return 1 - (1 - k) ^ 3
  end,
  back = function(k)
    local c = 2.2
    return 1 + (c + 1) * (k - 1) ^ 3 + c * (k - 1) ^ 2
  end,
}

-- Perlin noise (the gallery's n2 / n3)
local PERM = {}
do
  local p = {}
  for i = 0, 255 do
    p[i] = i
  end
  local s = 1337
  for i = 255, 1, -1 do
    s = (s * 16807) % 2147483647
    local j = s % (i + 1)
    p[i], p[j] = p[j], p[i]
  end
  for i = 0, 511 do
    PERM[i] = p[i % 256]
  end
end
local function grad(h, a, b)
  return ((h % 2 == 1) and -a or a) + ((floor(h / 2) % 2 == 1) and -b or b)
end
local function n2(x, y)
  local fx, fy = floor(x), floor(y)
  local X0, Y0 = fx % 256, fy % 256
  x, y = x - fx, y - fy
  local u, v = x * x * (3 - 2 * x), y * y * (3 - 2 * y)
  local aa, ab = PERM[PERM[X0] + Y0], PERM[PERM[X0] + Y0 + 1]
  local ba, bb = PERM[PERM[X0 + 1] + Y0], PERM[PERM[X0 + 1] + Y0 + 1]
  return lerp(lerp(grad(aa, x, y), grad(ba, x - 1, y), u), lerp(grad(ab, x, y - 1), grad(bb, x - 1, y - 1), u), v) * 0.7
end
local function n3(x, y, z)
  return n2(x + z * 0.71, y + z * 1.13) * 0.65 + n2(x * 1.9 - z * 0.9, y * 1.9 + z * 0.4) * 0.35
end
RL.n3 = n3

local W3, K0 = { 255, 255, 255 }, { 0, 0, 0 }
local function mix(a, b, t)
  return { a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, a[3] + (b[3] - a[3]) * t }
end
RL.W3, RL.K0, RL.mix = W3, K0, mix

-- A colour ramp over a particle's life: { r = {}, g = {}, b = {}, a = {} } 0-1, RAMP_N steps.
local RAMP_N = 20
local function Ramp(stops)
  local out = { r = {}, g = {}, b = {}, a = {} }
  for i = 0, RAMP_N - 1 do
    local k = i / (RAMP_N - 1)
    local c, a = stops[#stops][2], stops[#stops][3]
    for s = 2, #stops do
      if k <= stops[s][1] then
        local k0, c0, a0 = stops[s - 1][1], stops[s - 1][2], stops[s - 1][3]
        local k1, c1, a1 = stops[s][1], stops[s][2], stops[s][3]
        local t = (k - k0) / ((k1 - k0) ~= 0 and (k1 - k0) or 1)
        c, a = mix(c0, c1, t), lerp(a0, a1, t)
        break
      end
    end
    out.r[i], out.g[i], out.b[i], out.a[i] = c[1] / 255, c[2] / 255, c[3] / 255, a
  end
  return out
end
RL.Ramp = Ramp
local FIRE = { 255, 128, 34 }
RL.R = {
  fire = function(col)
    col = col or FIRE
    return Ramp({ { 0, mix(col, W3, 0.8), 0 }, { 0.06, mix(col, W3, 0.7), 0.5 }, { 0.2, mix(col, W3, 0.35), 0.45 },
      { 0.42, col, 0.34 }, { 0.68, mix(col, K0, 0.35), 0.16 }, { 1, mix(col, K0, 0.75), 0 } })
  end,
  smoke = function(tint, finish, a)
    tint, finish, a = tint or { 38, 34, 42 }, finish or { 96, 92, 104 }, a or 0.42
    return Ramp({ { 0, tint, 0 }, { 0.15, tint, a }, { 0.55, mix(tint, finish, 0.5), a * 0.55 }, { 1, finish, 0 } })
  end,
  spark = function(col)
    col = col or FIRE
    return Ramp({ { 0, W3, 1 }, { 0.15, mix(col, W3, 0.65), 1 }, { 0.6, col, 0.85 }, { 1, mix(col, K0, 0.5), 0 } })
  end,
  glow = function(col)
    return Ramp({ { 0, W3, 0 }, { 0.08, mix(col, W3, 0.6), 0.9 }, { 0.55, col, 0.5 }, { 1, col, 0 } })
  end,
  mist = function(col, a)
    a = a or 0.22
    return Ramp({ { 0, col, 0 }, { 0.2, col, a }, { 1, mix(col, W3, 0.3), 0 } })
  end,
  dust = function(col)
    col = col or { 120, 100, 80 }
    return Ramp({ { 0, col, 0 }, { 0.1, col, 0.45 }, { 1, mix(col, W3, 0.2), 0 } })
  end,
}

-- Views ------------------------------------------------------------------------------------------------------------
-- A view draws on one host frame: pooled textures and lines, each remembering what it last had.

function RL.NewView(frame)
  return { host = frame, tex = {}, lines = {}, nt = 0, nl = 0, k = 1 }
end

local function Prep(region, file, blend, sub)
  if region.cFile ~= file then
    region.cFile = file
    if file == "color" then
      region:SetColorTexture(1, 1, 1, 1)
    else
      region:SetTexture(RL.DIR .. file)
    end
  end
  if region.cBlend ~= blend and region.SetBlendMode then
    region.cBlend = blend
    region:SetBlendMode(blend)
  end
  if region.cSub ~= sub and region.SetDrawLayer then
    region.cSub = sub
    region:SetDrawLayer("ARTWORK", sub)
  end
end

function RL.Begin(view)
  view.nt, view.nl = 0, 0
end

function RL.Finish(view)
  for i = view.nt + 1, #view.tex do
    local t = view.tex[i]
    if t:IsShown() then
      t:Hide()
    end
  end
  for i = view.nl + 1, #view.lines do
    local l = view.lines[i]
    if l:IsShown() then
      l:Hide()
    end
  end
end

function RL.Clear(view)
  if view then
    RL.Begin(view)
    RL.Finish(view)
  end
end

-- A sprite: `file` (Real/), centre (x, y) and size (w, h) in units, `rot` degrees clockwise, colour 0-1, alpha.
-- sub: the draw sublevel (-8..7, later on top).
function RL.Sprite(view, sub, file, blend, x, y, w, h, rot, r, g, b, a)
  if a <= 0.004 or w <= 0.05 or h <= 0.05 then
    return
  end
  view.nt = view.nt + 1
  local t = view.tex[view.nt]
  if not t then
    t = view.host:CreateTexture(nil, "ARTWORK")
    view.tex[view.nt] = t
  end
  Prep(t, file, blend, sub)
  local k = view.k
  t:ClearAllPoints()
  t:SetPoint("CENTER", view.host, "TOPLEFT", x * k, -y * k)
  t:SetSize(w * k, h * k)
  local rad = -math.rad(rot or 0)
  if t.cRot ~= rad and t.SetRotation then
    t.cRot = rad
    t:SetRotation(rad)
  end
  t:SetVertexColor(r, g, b, min(1, a))
  if not t:IsShown() then
    t:Show()
  end
end

-- A line from (x1, y1) to (x2, y2), `thick` units wide (the "streak" texture: soft across, along the line).
function RL.Line(view, sub, x1, y1, x2, y2, thick, r, g, b, a, blend)
  if a <= 0.004 or not view.host.CreateLine then
    return
  end
  view.nl = view.nl + 1
  local l = view.lines[view.nl]
  if not l then
    l = view.host:CreateLine(nil, "ARTWORK")
    if not l then
      view.nl = view.nl - 1
      return
    end
    view.lines[view.nl] = l
  end
  Prep(l, "streak", blend or "ADD", sub)
  local k = view.k
  if abs(x1 - x2) + abs(y1 - y2) < 0.05 then
    x2 = x2 + 0.05
  end
  l:SetStartPoint("TOPLEFT", view.host, x1 * k, -y1 * k)
  l:SetEndPoint("TOPLEFT", view.host, x2 * k, -y2 * k)
  l:SetThickness(max(0.6, thick * k))
  l:SetVertexColor(r, g, b, min(1, a))
  if not l:IsShown() then
    l:Show()
  end
end

-- A soft dot (the gallery's dot()).
function RL.Dot(view, sub, x, y, radius, col, a)
  RL.Sprite(view, sub, "glow", "ADD", x, y, radius * 2, radius * 2, 0, col[1] / 255, col[2] / 255, col[3] / 255, a or 1)
end

-- A four-pointed sparkle (the gallery's star4()).
function RL.Star(view, sub, x, y, radius, col, a)
  local s = radius * 3.4
  RL.Sprite(view, sub, "star", "ADD", x, y, s, s, 0, col[1] / 255, col[2] / 255, col[3] / 255, a or 1)
end

-- Particle systems -----------------------------------------------------------------------------------------------

local Sys = {}
Sys.__index = Sys
function RL.Sys(o)
  return setmetatable({ o = o, p = {}, acc = 0, t = 0 }, Sys)
end
local PUFFS = { "puff0", "puff1", "puff2", "puff3" }

function Sys:spawn(n, emit)
  local o = self.o
  emit = emit or o.emit
  for _ = 1, n do
    if #self.p >= (o.max or 300) then
      return
    end
    local p = { age = 0, v = random(1, 4), a = 1, x = 0, y = 0, vx = 0, vy = 0, life = 1, size = 4, rot = rnd(0, TAU), vr = 0, i = random() }
    emit(p, self.t, self)
    self.p[#self.p + 1] = p
  end
end

function Sys:clear()
  self.p, self.acc = {}, 0
end

function Sys:update(dt, t)
  local o = self.o
  self.t = t
  local rate = type(o.rate) == "function" and o.rate(t) or (o.rate or 0)
  if rate > 0 and o.emit then
    self.acc = self.acc + rate * dt * RL.detail
    while self.acc >= 1 do
      self:spawn(1)
      self.acc = self.acc - 1
    end
  else
    self.acc = 0
  end
  local list, n = self.p, #self.p
  local ts, tsp = o.turbScale or 0.022, o.turbSpeed or 0.8
  local grav = (o.grav or 0) - (o.buoy or 0)
  local drag = max(0, 1 - (o.drag or 0) * dt)
  local i = 1
  while i <= n do
    local p = list[i]
    p.age = p.age + dt
    local alive = p.age < p.life
    if alive then
      if o.turb then
        p.vx = p.vx + n3(p.x * ts, p.y * ts, t * tsp) * o.turb * dt
        p.vy = p.vy + n3(p.x * ts + 31.4, p.y * ts - 17.2, t * tsp) * o.turb * dt
      end
      if o.attract then
        local dx, dy = o.attract[1] - p.x, o.attract[2] - p.y
        local d = sqrt(dx * dx + dy * dy) + 1
        p.vx, p.vy = p.vx + dx / d * o.attract[3] * dt, p.vy + dy / d * o.attract[3] * dt
      end
      if o.swirl then
        local dx, dy = p.x - o.swirl[1], p.y - o.swirl[2]
        local d = sqrt(dx * dx + dy * dy) + 1
        p.vx, p.vy = p.vx - dy / d * o.swirl[3] * dt, p.vy + dx / d * o.swirl[3] * dt
      end
      p.vy = p.vy + grav * dt
      p.vx, p.vy = p.vx * drag, p.vy * drag
      p.x, p.y = p.x + p.vx * dt, p.y + p.vy * dt
      p.rot = p.rot + p.vr * dt
      if o.step and o.step(p, dt, t) == false then
        alive = false
      end
    end
    if alive then
      i = i + 1
    else
      list[i] = list[n]
      list[n] = nil
      n = n - 1
    end
  end
end

function Sys:draw(view, sub)
  local o = self.o
  local R = o.ramp
  local blend = o.blend or "ADD"
  if o.drawP then
    for _, p in ipairs(self.p) do
      o.drawP(view, p, p.age / p.life, sub)
    end
    return
  end
  for _, p in ipairs(self.p) do
    local k = p.age / p.life
    local idx = min(RAMP_N - 1, floor(k * (RAMP_N - 1)))
    local r, g, b, a = R.r[idx], R.g[idx], R.b[idx], R.a[idx] * p.a
    if o.streak then
      local len = o.len or 0.035
      RL.Line(view, sub, p.x - p.vx * len, p.y - p.vy * len, p.x, p.y, (p.w or o.width or 1.3) * (1 - k * 0.5) * 1.6, r, g, b, a)
    elseif a > 0.005 then
      local s = o.size and o.size(k, p) or p.size
      local st = o.stretch or 1
      local file = o.file or (o.puffs and PUFFS[p.v]) or "soft"
      RL.Sprite(view, sub, file, blend, p.x, p.y - s * (st - 1) * 0.8, s * 2, s * 2 * st, 0, r, g, b, a)
    end
  end
end

-- Lightning: jagged and branching, made again a few times a second. o: path(t) -> x0, y0, x1, y1 (or nil), col,
-- disp, depth, branch.
local function Segs(x0, y0, x1, y1, disp, depth, out, w, branch)
  if depth == 0 then
    out[#out + 1] = { x0, y0, x1, y1, w }
    return
  end
  local dx, dy = x1 - x0, y1 - y0
  local L = sqrt(dx * dx + dy * dy)
  L = L > 0 and L or 1
  local o = (random() - 0.5) * disp
  local mx, my = (x0 + x1) / 2 - dy / L * o, (y0 + y1) / 2 + dx / L * o
  Segs(x0, y0, mx, my, disp / 2, depth - 1, out, w, branch)
  Segs(mx, my, x1, y1, disp / 2, depth - 1, out, w, branch)
  if depth > 2 and random() < branch then
    local a = math.atan2 and math.atan2(dy, dx) or math.atan(dy, dx)
    a = a + (random() - 0.5) * 1.5
    local l = L * 0.45
    Segs(mx, my, mx + cos(a) * l, my + sin(a) * l, disp / 2, depth - 2, out, w * 0.55, 0)
  end
end
local Bolt = {}
Bolt.__index = Bolt
function RL.Bolt(o)
  return setmetatable({ o = o, segs = {}, nextAt = 0 }, Bolt)
end
function Bolt:update(t)
  if t < self.nextAt then
    return
  end
  self.segs = {}
  local x0, y0, x1, y1 = self.o.path(t)
  if x0 then
    Segs(x0, y0, x1, y1, self.o.disp or 12, self.o.depth or 5, self.segs, 1, self.o.branch or 0.3)
  end
  self.nextAt = t + rnd(0.04, 0.09)
end
function Bolt:draw(view, sub, a, width)
  if a <= 0.02 then
    return
  end
  width = width or 1
  local c = self.o.col
  local lr, lg, lb = (c[1] + (255 - c[1]) * 0.4) / 255, (c[2] + (255 - c[2]) * 0.4) / 255, (c[3] + (255 - c[3]) * 0.4) / 255
  for _, s in ipairs(self.segs) do
    RL.Line(view, sub, s[1], s[2], s[3], s[4], 7 * width * s[5], c[1] / 255, c[2] / 255, c[3] / 255, 0.13 * a)
    RL.Line(view, sub, s[1], s[2], s[3], s[4], 2.6 * width * s[5], lr, lg, lb, 0.5 * a)
    RL.Line(view, sub, s[1], s[2], s[3], s[4], 1.1 * width * s[5], 1, 1, 1, a)
  end
end

-- One-shot effects (the gallery card's flash, ring, rays, starburst, column): { t0, dur, draw(view, k, sub) }.
function RL.Effects(list, view, t, sub)
  local i = 1
  while i <= #list do
    local e = list[i]
    local k = (t - e.t0) / e.dur
    if k >= 1 then
      table.remove(list, i)
    else
      if k >= 0 then
        e.draw(view, k, sub)
      end
      i = i + 1
    end
  end
end
function RL.FlashAt(list, t, x, y, col, radius, dur)
  radius = radius or 50
  list[#list + 1] = { t0 = t, dur = dur or 0.35, draw = function(view, k, sub)
    local s = radius * (0.55 + 0.45 * RL.EASE.out3(k)) * 2
    local c = mix(col, W3, 0.35)
    RL.Sprite(view, sub, "glow", "ADD", x, y, s, s, 0, c[1] / 255, c[2] / 255, c[3] / 255, 1 - k)
  end }
end
function RL.Ring(list, t, x, y, col, radius, flat)
  list[#list + 1] = { t0 = t, dur = 0.6, draw = function(view, k, sub)
    local s = (4 + (radius or 40) * RL.EASE.out3(k)) * 2.2
    local c = mix(col, W3, 0.4)
    RL.Sprite(view, sub, "ring", "ADD", x, y, s, s * (flat or 0.7), 0, c[1] / 255, c[2] / 255, c[3] / 255, 0.85 * (1 - k))
  end }
end
function RL.Rays(list, t, x, y, col)
  list[#list + 1] = { t0 = t, dur = 0.9, draw = function(view, k, sub)
    local s = (30 + 60 * RL.EASE.out3(k)) * 2
    for turn = 0, 1 do
      RL.Sprite(view, sub, "rays", "ADD", x, y, s, s, turn * 180 + k * 20, col[1] / 255, col[2] / 255, col[3] / 255, 1 - k)
    end
  end }
  RL.FlashAt(list, t, x, y, col, 60, 0.5)
end
function RL.Starburst(list, t, x, y, col)
  list[#list + 1] = { t0 = t, dur = 0.7, draw = function(view, k, sub)
    local s = (10 + 40 * RL.EASE.out3(k)) * 2
    RL.Sprite(view, sub, "star", "ADD", x, y, s, s, k * 35, col[1] / 255, col[2] / 255, col[3] / 255, 1 - k)
    RL.Sprite(view, sub, "star", "ADD", x, y, s * 0.6, s * 0.6, 45 + k * 35, col[1] / 255, col[2] / 255, col[3] / 255, 0.8 * (1 - k))
  end }
  RL.FlashAt(list, t, x, y, col, 40, 0.4)
end
function RL.Column(list, t, x, y, col)
  list[#list + 1] = { t0 = t, dur = 0.9, draw = function(view, k, sub)
    local a = k < 0.2 and k / 0.2 or 1 - (k - 0.2) / 0.8
    local w = 10 + 8 * k
    local c = mix(col, W3, 0.6)
    RL.Sprite(view, sub, "soft", "ADD", x, y - 40, w * 2, 100, 0, c[1] / 255, c[2] / 255, c[3] / 255, 0.85 * a)
  end }
  RL.FlashAt(list, t, x, y, col, 50, 0.5)
end

-- Frames and housings: three pieces (Real/<name>_l, _m, _r) round a bar. Each piece's art is 64 units tall with the
-- bar's opening in the middle (22 units; a tube 20); the end pieces reach 32 units past the bar's ends, the middle
-- tiles every 128 units. pieces = { l, m, r } textures, made by the caller; w, h = the bar's size in px.
function RL.PlaceFrame(pieces, bar, name, opening, w, h)
  if not h or h <= 0 then
    return false
  end
  local k = h / (opening or RL.UNITS)
  local side, tall = 32 * k, 64 * k
  w = w or 0
  local l, m, r = pieces[1], pieces[2], pieces[3]
  l:SetTexture(RL.DIR .. name .. "_l")
  r:SetTexture(RL.DIR .. name .. "_r")
  m:SetTexture(RL.DIR .. name .. "_m", "REPEAT", "CLAMP")
  if m.SetHorizTile then
    m:SetHorizTile(false)
    m:SetVertTile(false)
  end
  l:ClearAllPoints()
  l:SetPoint("LEFT", bar, "LEFT", -side, 0)
  l:SetSize(side * 2, tall)
  r:ClearAllPoints()
  r:SetPoint("RIGHT", bar, "RIGHT", side, 0)
  r:SetSize(side * 2, tall)
  m:ClearAllPoints()
  m:SetPoint("LEFT", bar, "LEFT", side, 0)
  m:SetPoint("RIGHT", bar, "RIGHT", -side, 0)
  m:SetHeight(tall)
  m:SetTexCoord(0, math.max(0.01, (w - side * 2) / (128 * k)), 0, 1)
  for _, t in ipairs(pieces) do
    t:SetVertexColor(1, 1, 1, 1)
    t:SetShown(w > side * 2)
  end
  return true
end

-- A fill texture (Real/fill_<name>, 256 units wide, tiling along X) over `width` px of a bar `h` px tall, moved
-- `shift` units to the right.
function RL.FillCoords(texture, width, h, units, shift)
  local k = h / (units or RL.UNITS)
  local tile = 256 * k
  local u0 = -(shift or 0) / 256 % 1
  texture:SetTexCoord(u0, u0 + math.max(0.001, width) / tile, 0, 1)
end
