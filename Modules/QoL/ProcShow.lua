local addonName, ns = ...

-- Proc art, part 3: the "shows" (2026-12-08, the user's "implement all" of the three galleries in
-- tools/procart-gallery). Two kinds, drawn by this engine on the art's own places (ProcArt.lua's pieces):
--   * arc pieces (ProcShowArcs.lua): twelve moving arc styles for any proc and two arc designs (A, B) for each proc
--     with Codex art. Layers baked from the gallery (ProcArt/Show/a*.tga, ProcShowTex.lua) move as the gallery moved
--     them, in the side file's own coordinates (128 x 256, the arc round (230, 128) with radius 190), so they follow a
--     place's mirroring and turning like the Codex pieces' moving parts; sparks and streaks are drawn here.
--   * realistic shows (ProcShowFx.lua): fourteen for any proc and one per proc with Codex art. Each plays an
--     entrance when its proc lights, then keeps moving: fire, smoke, sparks, mist and motes are particles (soft
--     white sprites coloured by their age), lightning is regenerated lines, weapons and objects are baked shaded
--     textures with a tinted aura. They live in a "zone" (440 x 500 units, origin in the middle, y down) centred
--     on the art's place: the left place as drawn, the right one mirrored, top and bottom upright.
-- An instance per shown proc keeps its own clock (entrance from 0) and steps every frame from one driver frame
-- (no OnUpdate while nothing shows). Stacking procs: the instance's stage (1-3) starts later tracks; a stage starts
-- when the stacks reach it. A def whose `staged` is a number has that many stages (Arcane Blast: 4, one per stack). Textures and lines come from a pool per place, reused frame to frame. Plain textures
-- on frames of ours on UIParent: nothing secure, works in combat.

local Q = ns.qol
local P = Q and Q.procglow
local A = P and P.art
if not A then
  return
end
local X = {}
A.fx = X
X.DIR = A.CODEX_DIR .. "Show\\"
-- Detail (option procShowDetail): 1 = the gallery's particle rates and bursts, its soft glow (a halo behind each
-- glowing particle group, a faint wide copy of each spark) and motion blur on flying weapons; 0.6 = a lighter copy
-- for slower computers (fewer, slightly bigger particles, no glow copies or blur). Each particle is a texture.
function X.Detail()
  local db = Q.DB and Q.DB()
  local value = db and tonumber(db.procShowDetail)
  return (value and value > 0 and value <= 1) and value or 1
end
X.MAX_PARTICLES = 500 -- per particle system (full detail; the lighter one keeps about half)
X.TRAIL_N, X.TRAIL_STEP = 12, 3 -- a trail remembers 12 frames and is drawn in segments of 3 (the gallery's fading paint)
X.ZONE_W, X.ZONE_H = 440, 500
X.UNIT = 0.532 -- px per zone unit at art size 1 (the gallery's stage, mapped onto the game's art box)
X.EX, X.EY, X.ES = 70, 128, 1.3 -- the arc pieces' emblem middle and scale (as the gallery and proc-codex-art.py)
X.ACX, X.ACY, X.AR, X.A0, X.A1 = 230, 128, 190, math.pi - 0.72, math.pi + 0.72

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
X.rnd, X.clamp01, X.lerp = rnd, clamp01, lerp
-- (the game's Lua has math.atan2; Lua 5.3 takes two arguments in math.atan)
X.atan2 = math.atan2 or function(y, x)
  return math.atan(y, x)
end

-- a stable pseudo-random number for (i, k), as the gallery's H()
function X.H(i, k)
  local s = sin(i * 12.9898 + (k or 0) * 78.233) * 43758.5453
  return s - floor(s)
end

X.EASE = {
  out3 = function(k)
    return 1 - (1 - k) ^ 3
  end,
  back = function(k)
    local c = 2
    return 1 + (c + 1) * (k - 1) ^ 3 + c * (k - 1) ^ 2
  end,
  bounce = function(k)
    local n, d = 7.5625, 2.75
    if k < 1 / d then
      return n * k * k
    elseif k < 2 / d then
      k = k - 1.5 / d
      return n * k * k + 0.75
    elseif k < 2.5 / d then
      k = k - 2.25 / d
      return n * k * k + 0.9375
    end
    k = k - 2.625 / d
    return n * k * k + 0.984375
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
  local x = (h % 2 == 1) and -a or a
  local y = (floor(h / 2) % 2 == 1) and -b or b
  return x + y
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
X.n3 = n3

-- colours 0-255 { r, g, b }
local W3, K0 = { 255, 255, 255 }, { 0, 0, 0 }
local function mix(a, b, t)
  return { a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, a[3] + (b[3] - a[3]) * t }
end
X.W3, X.K0, X.mix = W3, K0, mix

-- A colour ramp over a particle's life, sampled into RAMP_N steps: { r = {}, g = {}, b = {}, a = {} } (0-1).
local RAMP_N = 24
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
X.Ramp = Ramp
X.REAL_FIRE = { 255, 128, 34 }
X.R = {
  fire = function(col)
    col = col or X.REAL_FIRE
    return Ramp({ { 0, mix(col, W3, 0.8), 0 }, { 0.05, mix(col, W3, 0.7), 0.42 }, { 0.18, mix(col, W3, 0.35), 0.38 },
      { 0.4, col, 0.3 }, { 0.65, mix(col, K0, 0.35), 0.16 }, { 1, mix(col, K0, 0.75), 0 } })
  end,
  smoke = function(tint)
    tint = tint or { 38, 34, 42 }
    return Ramp({ { 0, tint, 0 }, { 0.15, tint, 0.42 }, { 0.55, mix(tint, { 80, 76, 86 }, 0.5), 0.24 }, { 1, { 96, 92, 104 }, 0 } })
  end,
  spark = function(col)
    col = col or X.REAL_FIRE
    return Ramp({ { 0, W3, 1 }, { 0.15, mix(col, W3, 0.65), 1 }, { 0.6, col, 0.85 }, { 1, mix(col, K0, 0.5), 0 } })
  end,
  glow = function(col)
    return Ramp({ { 0, W3, 0 }, { 0.08, mix(col, W3, 0.6), 0.9 }, { 0.55, col, 0.5 }, { 1, col, 0 } })
  end,
  mist = function(col)
    return Ramp({ { 0, col, 0 }, { 0.2, col, 0.22 }, { 1, mix(col, W3, 0.3), 0 } })
  end,
  dust = function(col)
    col = col or { 120, 100, 80 }
    return Ramp({ { 0, col, 0 }, { 0.1, col, 0.45 }, { 1, mix(col, W3, 0.2), 0 } })
  end,
}

-- Drawing ----------------------------------------------------------------------------------------------------------
-- A view is one place drawing an instance: { host, kind = "zone" | "arc", pool, ... }. Draw calls put a pooled
-- texture or line where the view maps a point; the pools keep what each texture last had (file, blend, layer) so a
-- frame only sets what changed.

local LAYERS = { "BORDER", "ARTWORK", "OVERLAY" }
local function Slot(slot)
  slot = max(1, min(48, slot or 1))
  return LAYERS[floor((slot - 1) / 16) + 1], ((slot - 1) % 16) - 8
end

local function NewView(host)
  return { host = host, tex = {}, lines = {}, fulls = {}, nt = 0, nl = 0, nf = 0 }
end
X.NewView = NewView

local function Prep(region, file, blend, slot)
  if region.cFile ~= file then
    region.cFile = file
    if file == "color" then
      region:SetColorTexture(1, 1, 1, 1)
    else
      pcall(region.SetTexture, region, X.DIR .. file)
    end
  end
  if region.cBlend ~= blend and region.SetBlendMode then
    region.cBlend = blend
    region:SetBlendMode(blend)
  end
  if region.cSlot ~= slot and region.SetDrawLayer then
    region.cSlot = slot
    region:SetDrawLayer(Slot(slot))
  end
end

-- the host px offset (from its middle, y up) of a point of the instance
local function MapZone(view, x, y)
  local k = view.k
  return (view.mirror and -x or x) * k + (view.ox or 0), -y * k + (view.oy or 0)
end
local function MapArc(view, x, y)
  local sx, sy = A.DustPoint(view.coords, x / 128, y / 256)
  return (sx - 0.5) * view.w, (0.5 - sy) * view.h
end

-- A sprite: `file` (in ProcArt/Show), centre (x, y) and size (w, h) in the instance's units, `rot` degrees clockwise,
-- colour r, g, b (0-1) and alpha. SetRotation turns the whole drawn rectangle (the user's screenshots, 2026-12-08:
-- a flattened ground circle spun as a tilted ellipse), so `uv` = turn the picture inside an unturned rectangle
-- instead (tex coords), for things lying flat on the ground.
local function UVTurn(t, rad, mirror)
  local c, s = math.cos(rad), math.sin(rad)
  local out = {}
  for _, corner in ipairs({ { 0, 0 }, { 0, 1 }, { 1, 0 }, { 1, 1 } }) do
    local u, v = corner[1], corner[2]
    if mirror then
      u = 1 - u
    end
    local du, dv = u - 0.5, v - 0.5
    out[#out + 1] = 0.5 + du * c - dv * s
    out[#out + 1] = 0.5 + du * s + dv * c
  end
  t:SetTexCoord(unpack(out))
end
function X.Sprite(view, slot, file, blend, x, y, w, h, rot, r, g, b, a, uv)
  if a <= 0.004 or w <= 0.05 or h <= 0.05 then
    return
  end
  view.nt = view.nt + 1
  local t = view.tex[view.nt]
  if not t then
    t = view.host:CreateTexture(nil, "ARTWORK")
    view.tex[view.nt] = t
  end
  Prep(t, file, blend, slot)
  local px, py
  if view.kind == "arc" then
    if view.es then -- sparks round an arc piece's emblem scale with it
      x, y, w, h = X.EX + view.es * (x - X.EX), X.EY + view.es * (y - X.EY), w * view.es, h * view.es
    end
    px, py = MapArc(view, x, y)
  else
    px, py = MapZone(view, x, y)
  end
  local k = view.k
  t:SetPoint("CENTER", view.host, "CENTER", px, py)
  t:SetSize(w * k, h * k)
  if uv then
    if t.cRot ~= 0 and t.SetRotation then
      t.cRot = 0
      t:SetRotation(0)
    end
    t.cFlip = "uv"
    UVTurn(t, math.rad(rot or 0) * (view.mirror and -1 or 1), view.mirror)
    t:SetVertexColor(r, g, b, min(1, a) * (view.alpha or 1))
    if not t:IsShown() then
      t:Show()
    end
    return
  end
  local flip = view.mirror and true or false
  if t.cFlip ~= flip then
    t.cFlip = flip
    if flip then
      t:SetTexCoord(1, 0, 0, 1)
    else
      t:SetTexCoord(0, 1, 0, 1)
    end
  end
  if t.SetRotation then
    -- `rot` turns clockwise on the screen (the gallery's y-down canvas); SetRotation turns anticlockwise, and a
    -- mirrored view turns the other way
    local rad = math.rad(rot or 0)
    if not view.mirror then
      rad = -rad
    end
    if t.cRot ~= rad then
      t.cRot = rad
      t:SetRotation(rad)
    end
  end
  t:SetVertexColor(r, g, b, min(1, a) * (view.alpha or 1))
  if not t:IsShown() then
    t:Show()
  end
end

-- A line from (x1, y1) to (x2, y2), `thick` units wide.
function X.Line(view, slot, file, blend, x1, y1, x2, y2, thick, r, g, b, a)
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
  Prep(l, file, blend, slot)
  local map = view.kind == "arc" and MapArc or MapZone
  if view.kind == "arc" and view.es then
    local es = view.es
    x1, y1, x2, y2 = X.EX + es * (x1 - X.EX), X.EY + es * (y1 - X.EY), X.EX + es * (x2 - X.EX), X.EY + es * (y2 - X.EY)
    thick = thick * es
  end
  local ax, ay = map(view, x1, y1)
  local bx, by = map(view, x2, y2)
  if abs(ax - bx) + abs(ay - by) < 0.2 then
    bx = bx + 0.2
  end
  l:SetStartPoint("CENTER", view.host, ax, ay)
  l:SetEndPoint("CENTER", view.host, bx, by)
  l:SetThickness(max(0.6, thick * view.k))
  l:SetVertexColor(r, g, b, min(1, a) * (view.alpha or 1))
  if not l:IsShown() then
    l:Show()
  end
end

-- A full side-file layer of an arc piece (the place's own size and turn).
function X.Full(view, slot, file, blend, r, g, b, a)
  if a <= 0.004 then
    return
  end
  view.nf = view.nf + 1
  local t = view.fulls[view.nf]
  if not t then
    t = view.host:CreateTexture(nil, "ARTWORK")
    t:SetAllPoints(view.host)
    view.fulls[view.nf] = t
  end
  Prep(t, file, blend, slot)
  if t.cCoords ~= view.coords then
    t.cCoords = view.coords
    t:SetTexCoord(unpack(view.coords))
  end
  t:SetVertexColor(r, g, b, min(1, a) * (view.alpha or 1))
  if not t:IsShown() then
    t:Show()
  end
end

local function Begin(view)
  view.nt, view.nl, view.nf = 0, 0, 0
  view.frame = (view.frame or 0) + 1
end
local function Finish(view)
  for i = view.nt + 1, #view.tex do
    if view.tex[i]:IsShown() then
      view.tex[i]:Hide()
    end
  end
  for i = view.nl + 1, #view.lines do
    if view.lines[i]:IsShown() then
      view.lines[i]:Hide()
    end
  end
  for i = view.nf + 1, #view.fulls do
    if view.fulls[i]:IsShown() then
      view.fulls[i]:Hide()
    end
  end
  for _, s in pairs(view.sheens or {}) do
    if s.used ~= view.frame and s.band:IsShown() then
      s.band:Hide()
    end
  end
end
function X.Clear(view)
  if view then
    Begin(view)
    Finish(view)
  end
end

-- Particle systems -------------------------------------------------------------------------------------------------
-- o: emit(p, t) (sets x, y, vx, vy, life, size, ...), rate (per second, or function(t)), burst, until, grav, buoy,
-- drag, turb (+ turbScale, turbSpeed), attract { x, y, force }, swirl { x, y, force }, step(p, dt, t);
-- drawing: ramp + file(s) (sprites; `stretch` makes them taller, fire), streak (lines along the velocity), trail
-- (a fading line behind each particle and a dot on it), kind = "drop" | "shard" | "glint" | "tumble" | "pebble",
-- blend ("ADD" / "BLEND"), max.
local Sys = {}
Sys.__index = Sys
function X.Sys(o)
  return setmetatable({ o = o, p = {}, acc = 0, t = 0 }, Sys)
end
local PUFFS = { "puff0", "puff1", "puff2", "puff3" }
function Sys:spawn(n)
  local o = self.o
  for _ = 1, n do
    if #self.p >= (o.max or X.MAX_PARTICLES) * ((self.detail or 1) < 1 and 0.55 or 1) then
      return
    end
    local p = { age = 0, v = random(1, 4), a = 1, x = 0, y = 0, vx = 0, vy = 0, life = 1, size = 10, rot = rnd(0, 360), vr = 0 }
    o.emit(p, self.t, self)
    p.hx, p.hy = p.x, p.y
    self.p[#self.p + 1] = p
  end
end
function Sys:update(dt, lt)
  local o = self.o
  self.t = lt
  local detail = o.full and 1 or X.Detail()
  self.detail = detail
  if o.burst and not self.burstDone then
    self.burstDone = true
    self:spawn(max(1, floor(o.burst * detail + 0.5)))
  end
  local rate = type(o.rate) == "function" and o.rate(lt) or (o.rate or 0)
  if rate > 0 and (not o["until"] or lt < o["until"]) then
    self.acc = self.acc + rate * dt * detail
    while self.acc >= 1 do
      self:spawn(1)
      self.acc = self.acc - 1
    end
  end
  local list, n = self.p, #self.p
  local ts, tsp = o.turbScale or 0.022, o.turbSpeed or 0.8
  local grav = (o.grav or 0) - (o.buoy or 0)
  local drag = max(0, 1 - (o.drag or 0) * dt)
  local trailK = min(1, dt * 9)
  local i = 1
  while i <= n do
    local p = list[i]
    p.age = p.age + dt
    if p.age >= p.life then
      list[i] = list[n]
      list[n] = nil
      n = n - 1
    else
      if o.turb then
        p.vx = p.vx + n3(p.x * ts, p.y * ts, lt * tsp) * o.turb * dt
        p.vy = p.vy + n3(p.x * ts + 31.4, p.y * ts - 17.2, lt * tsp) * o.turb * dt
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
      p.hx, p.hy = p.hx + (p.x - p.hx) * trailK, p.hy + (p.y - p.hy) * trailK
      if o.trail then -- where it was, newest first (a ring of TRAIL_N frames): the long painted trail
        local ring = p.ring
        if not ring then
          ring = { n = 0, at = 0 }
          p.ring = ring
        end
        ring.at = ring.at % X.TRAIL_N + 1
        ring[ring.at * 2 - 1], ring[ring.at * 2] = p.x, p.y
        ring.n = min(X.TRAIL_N, ring.n + 1)
      end
      if o.step then
        o.step(p, dt, lt)
      end
      i = i + 1
    end
  end
end
function Sys:draw(view, lt, slot)
  local o = self.o
  local R = o.ramp
  local blend = o.blend or "ADD"
  local tint = o.tint or W3
  local tr, tg, tb = tint[1] / 255, tint[2] / 255, tint[3] / 255
  local full = (self.detail or 1) >= 1
  -- the gallery's soft glow: one halo behind a group of glowing sprites (its middle, spread and colour)
  if full and R and blend == "ADD" and not o.streak and not o.kind and #self.p > 2 and o.halo ~= false then
    local n, sx, sy, ss = #self.p, 0, 0, 0
    for _, p in ipairs(self.p) do
      sx, sy, ss = sx + p.x, sy + p.y, ss + p.size
    end
    local cx, cy = sx / n, sy / n
    local spread = 0
    for _, p in ipairs(self.p) do
      spread = spread + abs(p.x - cx) + abs(p.y - cy)
    end
    spread = spread / n
    local idx = floor((RAMP_N - 1) * 0.3)
    local size = (spread * 2 + ss / n * 2) * 1.5
    X.Sprite(view, slot, "glow", "ADD", cx, cy, size, size, 0, R.r[idx], R.g[idx], R.b[idx], min(0.5, n * 0.012) * (o.haloA or 1))
  end
  for _, p in ipairs(self.p) do
    local k = p.age / p.life
    local idx = min(RAMP_N - 1, floor(k * (RAMP_N - 1)))
    local r, g, b, a
    if R then
      r, g, b, a = R.r[idx], R.g[idx], R.b[idx], R.a[idx] * p.a
    else
      r, g, b, a = tr, tg, tb, p.a
    end
    if o.streak then
      local len = o.len or 0.035
      local width = (p.w or o.width or 1.7) * (1 - k * 0.5) * 1.5
      if full then -- the glow round each spark
        X.Line(view, slot, "streak", "ADD", p.x - p.vx * len * 1.3, p.y - p.vy * len * 1.3, p.x, p.y, width * 3.2, r, g, b, a * 0.22)
      end
      X.Line(view, slot, "streak", "ADD", p.x - p.vx * len, p.y - p.vy * len, p.x, p.y, width, r, g, b, a)
    elseif o.kind == "drop" then
      local s = p.size * 1.6
      X.Sprite(view, slot, "drip", "BLEND", p.x, p.y, s * 2, s * 2, math.deg(X.atan2(p.vy, p.vx)), tr, tg, tb, (1 - k * k))
    elseif o.kind == "shard" then
      X.Sprite(view, slot, "shard" .. (p.v % 3), "BLEND", p.x, p.y, p.size * 2.6, p.size * 2.6, math.deg(p.rot), tr, tg, tb, min(1, (1 - k) * 1.6))
    elseif o.kind == "pebble" then
      X.Sprite(view, slot, "pebble", "BLEND", p.x, p.y, p.size * 2.6, p.size * 2.6, math.deg(p.rot), 1, 1, 1, min(1, (1 - k) * 2))
    elseif o.kind == "glint" then
      local s = p.size * (0.5 + sin(k * math.pi))
      X.Sprite(view, slot, "glint", "ADD", p.x, p.y, s * 2.6, s * 2.6, 0, tr, tg, tb, sin(k * math.pi))
    elseif o.kind == "tumble" then
      local s = (p.sc or 0.4) * (o.tumbleSize or 100) * (0.75 + 0.25 * abs(cos(p.age * (p.flip or 4))))
      X.Sprite(view, slot, o.file, "BLEND", p.x, p.y, s, s, math.deg(p.rot), tr, tg, tb, min(1, (1 - k) * 2))
    else
      local s = o.size and o.size(k, p) or p.size
      s = s * ((o.full or full) and 1 or 1.15)
      if o.trail then
        local ring = p.ring
        if full and ring and ring.n > X.TRAIL_STEP then
          -- a chain of fading segments through where it was (newest first)
          local nx, ny = p.x, p.y
          local segments = floor((ring.n - 1) / X.TRAIL_STEP)
          for j = 1, segments do
            local back = j * X.TRAIL_STEP
            local idx = ((ring.at - 1 - back) % X.TRAIL_N) + 1
            local ox, oy = ring[idx * 2 - 1], ring[idx * 2]
            local fade = 1 - (j - 1) / segments
            X.Line(view, slot, "streak", "ADD", ox, oy, nx, ny, s * 0.9 * (0.4 + 0.6 * fade), r, g, b, a * 0.8 * fade)
            nx, ny = ox, oy
          end
        else
          X.Line(view, slot, "streak", "ADD", p.hx, p.hy, p.x, p.y, s * 0.9, r, g, b, a * 0.8)
        end
      end
      local file = o.file or (o.puffs and PUFFS[p.v]) or "soft"
      local st = o.stretch or 1
      X.Sprite(view, slot, file, blend, p.x, p.y - s * (st - 1) * 0.8, s * 2, s * 2 * st, 0, r, g, b, a)
    end
  end
end

-- One-shot and steady effects (the gallery's FXK) ---------------------------------------------------------------
-- Each is { update(self, dt, lt), draw(self, view, lt, slot) }; colours { r, g, b } 0-255.
local function C1(c)
  return c[1] / 255, c[2] / 255, c[3] / 255
end
local FX = {}
X.FX = FX
local NOOP = function() end

function FX.flash(o)
  return { update = NOOP, draw = function(_, view, lt, slot)
    local k = lt / (o.dur or 0.35)
    if k > 1 then
      return
    end
    local r = (o.r or 140) * (0.55 + 0.45 * X.EASE.out3(k))
    local cr, cg, cb = C1(mix(o.col, W3, 0.35))
    X.Sprite(view, slot, "glow", "ADD", o.x or 0, o.y or 0, r * 2, r * 2, 0, cr, cg, cb, (1 - k) * (o.a or 1))
  end }
end
function FX.shock(o)
  return { update = NOOP, draw = function(_, view, lt, slot)
    local k = lt / (o.dur or 0.55)
    if k > 1 then
      return
    end
    local r = (o.r0 or 10) + ((o.r1 or 160) - (o.r0 or 10)) * X.EASE.out3(k)
    local size = r * 2 / 0.9
    local cr, cg, cb = C1(mix(o.col, W3, 0.4))
    X.Sprite(view, slot, "ring", "ADD", o.x or 0, o.y or 0, size, size * (o.flat or 1), 0, cr, cg, cb, (1 - k) * 0.85)
  end }
end
function FX.core(o)
  return { update = NOOP, draw = function(_, view, lt, slot)
    local m = o.motion and o.motion(lt) or {}
    local s = (m.s or 1) * (1 + 0.08 * n3(lt * 2.3, 0.5, 0))
    local r, a = (o.r or 30) * s, m.a or 1
    if a <= 0.01 or r <= 0.5 then
      return
    end
    local cx, cy = (o.x or 0) + (m.x or 0), (o.y or 0) + (m.y or 0)
    local cr, cg, cb = C1(o.col)
    X.Sprite(view, slot, "glow", "ADD", cx, cy, r * 5.2, r * 5.2 * (m.sy or 1), 0, cr, cg, cb, 0.85 * a)
    local hr, hg, hb = C1(mix(o.col, W3, 0.75))
    X.Sprite(view, slot, "glow", "ADD", cx, cy, r * 2, r * 2 * (m.sy or 1), 0, hr, hg, hb, a)
  end }
end
function FX.rays(o)
  return { update = NOOP, draw = function(_, view, lt, slot)
    local m = o.motion and o.motion(lt) or {}
    local a, s = m.a or 1, m.s or 1
    if a <= 0.01 then
      return
    end
    local n, L = o.n or 14, (o.len or 190) * s
    local cr, cg, cb = C1(mix(o.col, W3, 0.3))
    for i = 0, n - 1 do
      local ang = (o.base or 0) + i * TAU / n + lt * (o.spin or 0.15) + n3(i, lt * 0.4, 1) * 0.15
      local len = L * (0.55 + 0.45 * (0.5 + n3(i * 3.1, lt * 0.7, 2)))
      local w = (o.w or 0.09) * (0.6 + X.H(i, 3) * 0.8) / 0.09
      X.Sprite(view, slot, "ray", "ADD", o.x or 0, o.y or 0, len * 2 * w ^ 0.5, len * 2, math.deg(ang) + 90, cr, cg, cb, 0.6 * a)
    end
  end }
end
-- lightning: jagged and branching, regenerated a few times a second
function FX.bolt(o)
  local segs, nextAt = {}, 0
  local function make(x0, y0, x1, y1, disp, depth, w)
    if depth == 0 then
      segs[#segs + 1] = { x0, y0, x1, y1, w }
      return
    end
    local mx, my = (x0 + x1) / 2 + (random() - 0.5) * disp, (y0 + y1) / 2 + (random() - 0.5) * disp * 0.4
    make(x0, y0, mx, my, disp / 2, depth - 1, w)
    make(mx, my, x1, y1, disp / 2, depth - 1, w)
    if depth > 2 and random() < (o.branch or 0.35) then
      local a = X.atan2(y1 - y0, x1 - x0) + (random() - 0.5) * 1.6
      local l = sqrt((x1 - x0) ^ 2 + (y1 - y0) ^ 2) * 0.6
      make(mx, my, mx + cos(a) * l, my + sin(a) * l, disp / 2, depth - 2, w * 0.5)
    end
  end
  return {
    update = function(_, _, lt)
      if lt >= nextAt then
        segs = {}
        local x0, y0, x1, y1 = o.path(lt)
        make(x0, y0, x1, y1, o.disp or 60, min(5, o.depth or 5), 1)
        nextAt = lt + rnd(0.04, 0.09)
      end
    end,
    draw = function(_, view, lt, slot)
      local a = o.alpha and o.alpha(lt) or 1
      if a <= 0.02 then
        return
      end
      local gr, gg, gb = C1(mix(o.col, W3, 0.3))
      for _, s in ipairs(segs) do
        X.Line(view, slot, "color", "ADD", s[1], s[2], s[3], s[4], 6 * s[5] * (o.width or 1), gr, gg, gb, 0.28 * a)
        X.Line(view, slot, "color", "ADD", s[1], s[2], s[3], s[4], 1.6 * s[5] * (o.width or 1), 1, 1, 1, a)
      end
    end,
  }
end
-- a rune circle (baked, tinted); flat = seen on the ground; draw = how far it has drawn itself (fades and grows in)
function FX.circle(o)
  return { update = NOOP, draw = function(_, view, lt, slot)
    local m = o.motion and o.motion(lt) or {}
    local a, p, s = m.a or 1, m.draw or 1, m.s or 1
    if a <= 0.01 then
      return
    end
    local size = (o.r or 90) * s * 2 * (256 / 224)
    local cr, cg, cb = C1(mix(o.col, W3, 0.25))
    -- drawing itself in: baked part-drawn frames (<file>_d1..5, a sixth more each) until it is whole
    local file = o.file or (o.star and "circle2" or "circle1")
    local strength = 1
    if p < 0.999 then
      local step = math.floor(p * 6)
      if step < 1 then
        step, strength = 1, p * 6
      end
      file = file .. "_d" .. math.min(5, step)
    end
    X.Sprite(view, slot, file, "ADD", o.x or 0, o.y or 0, size, size * (o.flat or 1), math.deg(lt * (o.spin or 0.3)),
      cr, cg, cb, a * strength, true)
  end }
end

-- Solid objects: a baked texture (o_<name>) with its tinted aura under it, moved by motion(lt) -> { x, y, r, s, sx,
-- sy, a, wipe = { dir = "up" | "down", v } }.
local Obj = {}
Obj.__index = Obj
-- the metal objects' light (seconds between two sweeps, as the gallery's `sheen`); each starts at its own moment
X.SHEEN = { sword = 2.4, dagger = 1.8, axe = 2.6, hammer = 2.6, spear = 2.5, shield = 2.8, shield_red = 2.8, crown = 2.4,
  scales = 2.4 }
function X.Obj(name, motion, o)
  o = o or {}
  if o.sheen == nil and X.SHEEN[name] then
    o.sheen = X.SHEEN[name]
    o.sheenPh = o.sheenPh or random() * o.sheen
  end
  return setmetatable({ name = name, motion = motion, o = o, m = { a = 0 } }, Obj)
end
function Obj:update(_, lt)
  self.m = self.motion and self.motion(lt) or {}
  -- the last few places, for the motion blur of a flying object (full detail)
  self.hist = self.hist or {}
  table.insert(self.hist, 1, self.m)
  if #self.hist > 4 then
    self.hist[5] = nil
  end
end
function Obj:draw(view, lt, slot)
  local m, o = self.m, self.o
  local a = m.a or 1
  if a <= 0.01 then
    return
  end
  local size = (X.TEX_SIZE and X.TEX_SIZE["o_" .. self.name] or 200) * (o.scale or 1)
  local s = m.s or 1
  local w, h = size * s * (m.sx or 1), size * s * (m.sy or 1)
  local x, y = m.x or 0, m.y or 0
  if m.wipe then
    -- grows out of the ground (or down from the top): the texture's visible part, kept at its foot / head
    local v = clamp01(m.wipe.v)
    if v <= 0.01 then
      return
    end
    local up = m.wipe.dir == "up"
    y = y + (up and 1 or -1) * h * (1 - v) / 2
    h = h * v
    view.crop = { up and (1 - v) or 0, up and 1 or v }
  end
  local hasAura = X.TEX_SIZE and X.TEX_SIZE["o_" .. self.name .. "_aura"]
  if hasAura and o.aura ~= false then
    local cr, cg, cb = C1(o.col or W3)
    -- one draw layer under the object: textures of one sublevel draw in no fixed order in the game, and an aura
    -- drawn over its object washed it out into a flat glow (2026-12-09, the user's screenshot: Echo of Command's
    -- crowns; the gallery's canvas always drew them in order)
    X.Sprite(view, max(1, slot - 1), "o_" .. self.name .. "_aura", "ADD", x, y, w, h, m.r or 0, cr, cg, cb, a * 0.9)
    X.Crop(view)
  end
  local tr, tg, tb = 1, 1, 1
  if o.tint then
    tr, tg, tb = C1(o.tint)
  end
  -- motion blur (the gallery's ghosts): fainter copies where it was a moment ago, while it moves fast
  if not m.wipe and self.hist and X.Detail() >= 1 then
    for i = #self.hist, 2, -1 do
      local h0 = self.hist[i]
      local dx, dy = (h0.x or 0) - (m.x or 0), (h0.y or 0) - (m.y or 0)
      if sqrt(dx * dx + dy * dy) + abs((h0.r or 0) - (m.r or 0)) * 0.6 > 6 and (h0.a or 1) > 0.01 then
        local hs = h0.s or 1
        X.Sprite(view, slot, "o_" .. self.name, o.blend or "BLEND", h0.x or 0, h0.y or 0, size * hs * (h0.sx or 1), size * hs * (h0.sy or 1),
          h0.r or 0, tr, tg, tb, a * 0.22 * (1 - (i - 1) / #self.hist))
      end
    end
  end
  X.Sprite(view, slot, "o_" .. self.name, o.blend or "BLEND", x, y, w, h, m.r or 0, tr, tg, tb, a)
  X.Crop(view)
  view.crop = nil
  if o.sheen and not m.wipe and X.Detail() >= 1 then
    X.Sheen(view, self, lt, x, y, w, h, m.r or 0, a)
  end
end

-- Light sliding along the steel now and then (the gallery's sheen): a soft band of light that crosses the object
-- from its foot to its tip in half a second every `sheen` seconds, masked by the object's own picture so it lights
-- only the object. Its own texture and mask per object and view (masks can't come from the pool).
function X.Sheen(view, obj, lt, x, y, w, h, rot, a)
  local o = obj.o
  local u = ((lt + (o.sheenPh or 0)) % o.sheen) / 0.5
  if u >= 1 or not view.host.CreateMaskTexture then
    return
  end
  view.sheens = view.sheens or {}
  local s = view.sheens[obj]
  if not s then
    local band = view.host:CreateTexture(nil, "OVERLAY", nil, 7)
    band:SetTexture(X.DIR .. "beam")
    if band.SetBlendMode then
      band:SetBlendMode("ADD")
    end
    local mask = view.host:CreateMaskTexture()
    mask:SetTexture(X.DIR .. "o_" .. obj.name, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    if band.AddMaskTexture then
      band:AddMaskTexture(mask)
    end
    s = { band = band, mask = mask }
    view.sheens[obj] = s
  end
  s.used = view.frame
  local k = view.k
  local px, py = MapZone(view, x, y)
  local rad = math.rad(rot)
  if not view.mirror then
    rad = -rad
  end
  -- the mask lies exactly on the object
  local mask = s.mask
  mask:ClearAllPoints()
  mask:SetPoint("CENTER", view.host, "CENTER", px, py)
  mask:SetSize(w * k, h * k)
  if mask.SetTexCoord then
    if view.mirror then
      mask:SetTexCoord(1, 0, 0, 1)
    else
      mask:SetTexCoord(0, 1, 0, 1)
    end
  end
  if mask.SetRotation then
    mask:SetRotation(rad)
  end
  -- the band: across the object, moving along its length (its own y, foot to tip)
  local along = h * (0.5 - u) * 0.9
  local r0 = math.rad(rot)
  local bx, by = x - math.sin(r0) * along, y + math.cos(r0) * along
  local bpx, bpy = MapZone(view, bx, by)
  local band = s.band
  band:ClearAllPoints()
  band:SetPoint("CENTER", view.host, "CENTER", bpx, bpy)
  band:SetSize(h * 0.16 * k, w * k)
  if band.SetRotation then
    band:SetRotation(rad + (view.mirror and -1 or 1) * math.pi / 2)
  end
  band:SetVertexColor(1, 1, 1, 0.55 * a * math.sin(u * math.pi))
  band:Show()
end
-- the last sprite drawn shows only rows crop[1]..crop[2] of its texture (a wipe)
function X.Crop(view)
  local t = view.tex[view.nt]
  if not t or not view.crop then
    return
  end
  local top, bottom = view.crop[1], view.crop[2]
  if view.mirror then
    t:SetTexCoord(1, 0, top, bottom)
  else
    t:SetTexCoord(0, 1, top, bottom)
  end
  t.cFlip = "crop" -- (set again on its next use)
end

-- A custom track: draw(view, lt, slot) only.
function X.Custom(draw, update)
  return { update = update or NOOP, draw = function(_, view, lt, slot)
    draw(view, lt, slot)
  end }
end

-- Instances ---------------------------------------------------------------------------------------------------------
-- def: { build = function(K) -> tracks { s = start, st = stage, o = object } } (realistic) or an arc piece
-- (ProcShowArcs.lua: { layers, fx, arc = true }). color: the proc's tint { r, g, b } 0-255.
X.STAGE_GAP = 1.6
local Inst = {}
Inst.__index = Inst
-- the stages a def has: `staged` = true is 3 (two while building, the last when lit), a number that many
function X.Stages(def)
  return def and type(def.staged) == "number" and def.staged or 3
end
function X.NewInst(def, color, stage)
  local inst = setmetatable({ def = def, color = color, t = 0, stage = stage or X.Stages(def), stageAt = { 0, 0, 0, 0, 0, 0 } },
    Inst)
  if def.arc then
    inst.tracks = X.ArcTracks(def, color, inst)
  else
    inst.tracks = def.build(X.Kit(color, def))
  end
  return inst
end
-- the stacks reached `stage` (1 .. X.Stages): later tracks start now
function Inst:SetStage(stage)
  local most = X.Stages(self.def)
  stage = max(1, min(most, stage or most))
  if stage > self.stage then
    for s = self.stage + 1, stage do
      self.stageAt[s] = self.t
    end
  end
  self.stage = stage
end
function Inst:step(dt)
  self.t = self.t + dt
  for _, tr in ipairs(self.tracks) do
    local st = tr.st or 1
    if st <= self.stage then
      local lt = self.t - (tr.s or 0) - (self.def.staged and self.stageAt[st] or 0)
      if lt >= 0 then
        tr.o:update(min(dt, lt + 1e-6), lt)
      end
    end
  end
end
function Inst:draw(view)
  Begin(view)
  for index, tr in ipairs(self.tracks) do
    local st = tr.st or 1
    if st <= self.stage then
      local lt = self.t - (tr.s or 0) - (self.def.staged and self.stageAt[st] or 0)
      if lt >= 0 then
        tr.o:draw(view, lt, index)
      end
    end
  end
  Finish(view)
end

-- The driver: steps every running instance and draws its views; hides when none runs.
X.running = {}
local driver
local function Tick(_, elapsed)
  elapsed = min(elapsed or 0, 1 / 20)
  local any = false
  for inst, views in pairs(X.running) do
    any = true
    inst:step(elapsed)
    for view in pairs(views) do
      if view.host:IsShown() then
        inst:draw(view)
      end
    end
  end
  if not any and driver then
    driver:Hide()
  end
end
X.Tick = Tick
local function Wake()
  if not driver then
    driver = CreateFrame("Frame")
    driver:SetScript("OnUpdate", Tick)
  end
  driver:Show()
end

-- Runs `inst` on `view` (and on other views it already runs on).
-- Runs `inst` on `view`. A place draws one show at a time: it leaves any other instance first (a second proc taking
-- the right side kept the first proc's show there as well, and that one drew over it: the user's screenshot of two
-- procs showing only one, 2026-12-08).
function X.Attach(inst, view)
  for other, views in pairs(X.running) do
    if other ~= inst and views[view] then
      views[view] = nil
      if not next(views) then
        X.running[other] = nil
      end
    end
  end
  X.running[inst] = X.running[inst] or {}
  X.running[inst][view] = true
  Wake()
end
function X.Detach(view)
  for inst, views in pairs(X.running) do
    if views[view] then
      views[view] = nil
      if not next(views) then
        X.running[inst] = nil
      end
    end
  end
  X.Clear(view)
end
