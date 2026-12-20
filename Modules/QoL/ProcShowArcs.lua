local addonName, ns = ...

-- Proc shows, the arc pieces (2026-12-08, tools/procart-gallery/arcs): twelve moving arc styles for any proc
-- (tinted, `style = true`) and two designs (A, B) per proc with Codex art. A piece's layers are the gallery's, in
-- the same order as X.ARC_LAYERS (ProcShowTex.lua, generated from the gallery): `piece` layers fill the place (its
-- tex coords turn and mirror them); the others are squares of X.ARC_LAYERS' size round their spot in the side file
-- (128 x 256), scaled X.ES about the emblem's middle (70, 128) unless `arc` (spots on the arc itself), moved by
-- motion(t) -> { x, y, r (degrees clockwise), s, sx, sy, a }, `pivot` = the point of the square they turn round.
-- Sparks (fx) move as the gallery's FX did. A stacking proc's layers and sparks show from their `stage` on.

local A = ns.qol and ns.qol.procglow and ns.qol.procglow.art
local X = A and A.fx
if not X then
  return
end
local TAU = math.pi * 2
local sin, cos, floor, max, min, exp, abs = math.sin, math.cos, math.floor, math.max, math.min, math.exp, math.abs
local H, mix, W3 = X.H, X.mix, X.W3
local EX, EY, ES = X.EX, X.EY, X.ES
local ACX, ACY, AR, A0, A1 = X.ACX, X.ACY, X.AR, X.A0, X.A1

local function wave(t, p, ph)
  return sin((t / p + (ph or 0)) * TAU)
end
-- a point of the arc (u 0-1 from its bottom end to its top), radius r: x, y, angle (radians)
local function ArcPt(u, r)
  local a = A0 + (A1 - A0) * u
  r = r or AR
  return ACX + cos(a) * r, ACY + sin(a) * r, a
end
X.ArcPt = ArcPt

-- motions (the gallery's M)
local M = {}
X.M = M
function M.spin(d)
  return function(t)
    return { r = t * d }
  end
end
function M.swing(d, p, ph)
  return function(t)
    return { r = d * wave(t, p, ph) }
  end
end
function M.bob(dx, dy, p, ph)
  return function(t)
    local k = (wave(t, p, ph) + 1) / 2
    return { x = dx * k, y = dy * k }
  end
end
function M.pulse(a, p, ph)
  return function(t)
    return { s = 1 + a * wave(t, p, ph) }
  end
end
function M.flash(lo, hi, p, ph)
  return function(t)
    return { a = lo + (hi - lo) * (wave(t, p, ph) + 1) / 2 }
  end
end
function M.flame(a, p, ph)
  ph = ph or 0
  return function(t)
    return { sx = 1 - a * 0.5 * wave(t, p * 1.3, ph + 0.3), sy = 1 + a * wave(t, p, ph) }
  end
end
function M.strike(dx, dy, p, ph, deg)
  return function(t)
    local u = ((t / p + (ph or 0)) % 1 + 1) % 1
    local k = u < 0.12 and u / 0.12 or (u < 0.3 and 1 or max(0, 1 - (u - 0.3) / 0.45))
    local e = k * k * (3 - 2 * k)
    return { x = dx * e, y = dy * e, r = (deg or 0) * e }
  end
end
function M.blink(p, ph)
  return function(t)
    local u = (t / p + (ph or 0)) % 1
    local k = u < 0.06 and 1 - u / 0.06 or (u < 0.12 and (u - 0.06) / 0.06 or 1)
    return { sy = 0.08 + 0.92 * k }
  end
end
function M.beat(p, ph, on, lo)
  on, lo = on or 0.35, lo or 0
  return function(t)
    local u = (t / p + 1 - (ph or 0)) % 1
    local k = u < on and sin(u / on * math.pi) or 0
    return { a = lo + (1 - lo) * k, s = 0.9 + 0.12 * k }
  end
end
function M.orbit(rx, ry, p, ph)
  return function(t)
    local a = (t / p + (ph or 0)) * TAU
    return { x = cos(a) * rx, y = sin(a) * ry }
  end
end
function M.at(x, y, r)
  return function()
    return { x = x, y = y, r = r }
  end
end
function M.all(...)
  local list = { ... }
  return function(t)
    local o = {}
    for _, f in ipairs(list) do
      for k, v in pairs(f(t)) do
        if k == "x" or k == "y" or k == "r" then
          o[k] = (o[k] or 0) + v
        elseif k == "s" or k == "sx" or k == "sy" or k == "a" then
          o[k] = (o[k] or 1) * v
        else
          o[k] = v
        end
      end
    end
    return o
  end
end

-- Sparks (the gallery's FX), in side-file px. Colours 0-255; `col` nil = the piece's core colour.
local function Dot(view, slot, col, x, y, s, a, kind)
  if a <= 0.01 then
    return
  end
  local c = mix(col, W3, 0.35)
  X.Sprite(view, slot, kind == "star" and "glint" or "dot", "ADD", x, y, s * 3.2, s * 3.2, 0, c[1] / 255, c[2] / 255, c[3] / 255, min(1, a))
end
local FA = {}
X.FA = FA
function FA.rise(o)
  return function(view, t, slot, col)
    local n, L = o.n or 10, o.life or 2.2
    for i = 0, n - 1 do
      local u = ((t / L) + H(i, 1)) % 1
      local bx, by
      if o.arc then
        bx, by = ArcPt(0.1 + H(i, 2) * 0.8, AR + (H(i, 5) - 0.5) * 10)
      else
        bx, by = EX + (o.dx or 0) + (H(i, 2) - 0.5) * (o.spread or 40), EY + (o.y0 or 18) + (H(i, 6) - 0.5) * 16
      end
      Dot(view, slot, o.col or col, bx + sin(t * 2.3 + i * 1.7) * (o.sway or 3), by - u * (o.dist or 70) * (0.6 + H(i, 7) * 0.6),
        (o.size or 3) * (1 - u * 0.5) * (0.7 + H(i, 8) * 0.6), sin(u * math.pi) * (o.a or 1), o.kind)
    end
  end, o.arc
end
function FA.fall(o)
  return function(view, t, slot, col)
    local n, L = o.n or 8, o.life or 1.8
    for i = 0, n - 1 do
      local u = ((t / L) + H(i, 1)) % 1
      local bx, by = EX + (o.dx or 0) + (H(i, 2) - 0.5) * (o.spread or 30), EY + (o.y0 or 0)
      Dot(view, slot, o.col or col, bx + (o.slant or 0) * u * 40, by + u * u * (o.dist or 80), (o.size or 2.6) * (1 - u * 0.3),
        min(1, (1 - u) * 1.6) * (o.a or 1), o.kind)
    end
  end
end
function FA.along(o)
  return function(view, t, slot, col)
    local n, L = o.n or 6, o.life or 2.6
    for i = 0, n - 1 do
      local u = ((t / L) + i / n + H(i, 3) * 0.1) % 1
      if o.up then
        u = 1 - u
      end
      local px, py = ArcPt(u, AR + (o.inset or 0) + sin(t * 3 + i) * 2)
      Dot(view, slot, o.col or col, px, py, (o.size or 3) * (0.7 + H(i, 4) * 0.6), sin(u * math.pi) * (o.a or 1), o.kind)
    end
  end, true
end
function FA.orbit(o)
  return function(view, t, slot, col)
    local n = o.n or 6
    for i = 0, n - 1 do
      local a = (t / (o.period or 3) + i / n) * TAU * (o.dir or 1)
      Dot(view, slot, o.col or col, EX + (o.dx or 0) + cos(a) * (o.rx or 26), EY + (o.dy or 0) + sin(a) * (o.ry or 26),
        (o.size or 2.4) * (1 + 0.3 * sin(a)), (o.a or 0.9) * (0.65 + 0.35 * sin(a)), o.kind)
    end
  end
end
function FA.inward(o)
  return function(view, t, slot, col)
    local n, L = o.n or 12, o.life or 1.6
    for i = 0, n - 1 do
      local u = ((t / L) + H(i, 1)) % 1
      local a, r = H(i, 2) * TAU + u * (o.twist or 2.4), (o.r or 40) * (1 - u)
      Dot(view, slot, o.col or col, EX + cos(a) * r, EY + sin(a) * r * 1.1, (o.size or 2.4) * (0.5 + u * 0.7), sin(u * math.pi) * (o.a or 1), o.kind)
    end
  end
end
function FA.burst(o)
  return function(view, t, slot, col)
    local p = o.period or 2.4
    local u = (t / p + (o.ph or 0)) % 1
    if u > 0.55 then
      return
    end
    local k = u / 0.55
    for i = 0, (o.n or 12) - 1 do
      local a = H(i, 4) * TAU
      local d = (o.r or 34) * (0.4 + H(i, 5) * 0.8) * (1 - (1 - k) ^ 2)
      Dot(view, slot, o.col or col, EX + (o.dx or 0) + cos(a) * d, EY + (o.dy or 0) + sin(a) * d, (o.size or 2.6) * (1 - k * 0.6), (1 - k) * 1.2, o.kind)
    end
  end
end
function FA.shock(o)
  return function(view, t, slot, col, glow)
    local p = o.period or 2.4
    local u = (t / p + (o.ph or 0)) % 1
    local len = o.len or 0.6
    if u > len then
      return
    end
    local k = u / len
    local r = (o.r0 or 8) + ((o.r1 or 40) - (o.r0 or 8)) * (1 - (1 - k) ^ 2)
    local c = mix(glow, W3, 0.3)
    X.Sprite(view, slot, "ring", "ADD", EX + (o.dx or 0), EY + (o.dy or 0), r * 2 / 0.9, r * 2 / 0.9 * (o.flat or 1), 0,
      c[1] / 255, c[2] / 255, c[3] / 255, (1 - k) * 0.8)
  end
end
-- streaks running along the arc (head bright, tail fading)
function FA.flow(o)
  return function(view, t, slot, col)
    local n, sp, len = o.n or 3, o.speed or 0.35, o.len or 0.18
    local span = A1 - A0 + len
    local c = mix(col, W3, 0.4)
    for i = 0, n - 1 do
      local u = ((t * sp) + i / n) % 1
      if o.up then
        u = 1 - u
      end
      local a0 = A0 - len + span * u
      local steps = 5
      for s = 0, steps - 1 do
        local ka, kb = a0 + len * s / steps, a0 + len * (s + 1) / steps
        local strength = o.up and (1 - s / steps) or ((s + 1) / steps)
        if ka >= A0 - 0.02 and kb <= A1 + 0.02 then
          local r = AR + (o.inset or 0)
          X.Line(view, slot, "color", "ADD", ACX + cos(ka) * r, ACY + sin(ka) * r, ACX + cos(kb) * r, ACY + sin(kb) * r,
            (o.w or 3) * 1.3, c[1] / 255, c[2] / 255, c[3] / 255, 0.85 * strength)
        end
      end
    end
  end, true
end

-- The arc piece's one track: every layer, then its sparks, for the instance's stage.
function X.ArcTracks(def, color, inst)
  local layers = X.ARC_LAYERS and X.ARC_LAYERS[def.id] or {}
  local tint = def.style and color or nil
  local glow = def.style and color or def.glow
  local core = def.style and mix(color, W3, 0.5) or def.core
  local fx = {}
  for _, entry in ipairs(def.fx or {}) do
    local fn, arc = entry[1], entry[2]
    fx[#fx + 1] = { fn = fn, arc = arc, stage = entry.stage or 1 }
  end
  local track = { update = function() end }
  function track.draw(_, view, t, slot)
    local stage = inst and inst.stage or 3
    local tr, tg, tb = 1, 1, 1
    if tint then
      tr, tg, tb = tint[1] / 255, tint[2] / 255, tint[3] / 255
    end
    for index, L in ipairs(def.layers) do
      local baked = layers[index]
      if baked and (L.stage or 1) <= stage then
        -- (a motion also gets the time since its stage began: a layer of a later stack can pop in)
        local m = L.motion and L.motion(t, t - (L.stage and inst and inst.stageAt and inst.stageAt[L.stage] or 0)) or {}
        local files = baked.files
        local file = files[#files > 1 and (floor(t * (L.fps or 10)) % #files) + 1 or 1]
        local a = max(0, min(1, (m.a or 1) * (L.alpha or 1)))
        if a > 0.01 then
          if baked.piece then
            X.Full(view, slot + index, file, "ADD", tr, tg, tb, a)
          else
            local es = L.arc and 1 or ES
            local s = m.s or 1
            local sx, sy = (m.sx or 1) * s, (m.sy or 1) * s
            local r = math.rad(m.r or 0)
            local at = L.at or { 0, 0 }
            local px, py = 0, 0
            if L.pivot then
              -- the square turns round its pivot: its middle is the pivot's offset, scaled and turned
              local qx, qy = -L.pivot[1] * sx, -L.pivot[2] * sy
              px, py = qx * cos(r) - qy * sin(r), qx * sin(r) + qy * cos(r)
            end
            local cx = EX + es * (at[1] + (m.x or 0) + px)
            local cy = EY + es * (at[2] + (m.y or 0) + py)
            local size = baked.size * es
            X.Sprite(view, slot + index, file, "ADD", cx, cy, size * sx, size * sy, m.r or 0, tr, tg, tb, a)
          end
        end
      end
    end
    local base = slot + #def.layers
    for index, f in ipairs(fx) do
      if f.stage <= stage then
        if f.arc then
          view.es = nil
          f.fn(view, t, base + index, core, glow)
        else
          view.es = ES -- the sparks round the emblem scale with it (X.Sprite through MapArc)
          f.fn(view, t, base + index, core, glow)
          view.es = nil
        end
      end
    end
  end
  return { { s = 0, st = 1, o = track } }
end

-- Definitions ------------------------------------------------------------------------------------------------------
local function P(glow, core)
  return { glow = glow, core = core or mix(glow, W3, 0.5) }
end
local function fx(fn, arc, stage)
  return { fn, arc, stage = stage }
end
local function F(kind, o, stage)
  local fn, arc = FA[kind](o)
  return fx(fn, arc, stage)
end
local function arcAt(u, r)
  local x, y = ArcPt(u, r)
  return { x - EX, y - EY }
end
local DEG = 180 / math.pi
local piece = function(o)
  o = o or {}
  o.piece = true
  return o
end

X.ARCS = {}
local function Add(def)
  X.ARCS[def.id] = def
end

-- the twelve styles (any proc, tinted)
Add({ id = "storm", style = true, layers = {
  piece(), piece({ fps = 11 }),
  { motion = M.all(M.spin(40), M.pulse(0.12, 0.4)) },
}, fx = { F("burst", { n = 8, period = 0.9, r = 26, size = 2 }), F("flow", { n = 2, speed = 0.9, len = 0.12, w = 2.4 }) } })
do
  local layers = { piece() }
  for i = 0, 6 do
    local u = 0.12 + i / 6 * 0.76
    local _, _, a = ArcPt(u)
    layers[#layers + 1] = { arc = true, at = arcAt(u, AR + 8), pivot = { 0, 16 },
      motion = M.all(M.swing(9, 1.6, i * 0.09), M.at(0, 0, a * DEG + 90 + (i - 3) * 6)) }
  end
  Add({ id = "phoenix", style = true, layers = layers, fx = { F("rise", { arc = true, n = 12, dist = 60, size = 2.6 }) } })
end
Add({ id = "orrery", style = true, layers = {
  piece(),
  { motion = M.spin(-14) },
  { alpha = 0.8 },
  { motion = M.all(M.pulse(0.18, 1.2), M.spin(25)) },
  { motion = M.orbit(22, 22, 2.6) },
  { motion = function(t)
    local a = t / 4 * TAU
    local c, s, r = cos(a) * 30, sin(a) * 11, -14 * t * math.pi / 180
    return { x = c * cos(r) - s * sin(r), y = c * sin(r) + s * cos(r) }
  end },
} })
do
  local layers = { piece() }
  for i = 0, 5 do
    layers[#layers + 1] = { arc = true, motion = function(t)
      local u = ((t / 6) + i / 6) % 1
      local px, py = ArcPt(u, AR - 16)
      return { x = px - EX, y = py - EY, a = sin(u * math.pi) ^ 0.6, s = 0.8 + 0.5 * exp(-((u - 0.5) ^ 2) / 0.008) }
    end }
  end
  Add({ id = "runeriver", style = true, layers = layers, fx = { F("flow", { n = 2, speed = 0.17, len = 0.3, w = 2, inset = -16 }) } })
end
Add({ id = "spiritflame", style = true, layers = { piece(), piece({ fps = 9, alpha = 0.95 }) },
  fx = { F("rise", { arc = true, n = 16, dist = 46, size = 2.2 }) } })
do
  local layers = { piece() }
  for i, u in ipairs({ 0.22, 0.5, 0.78 }) do
    layers[#layers + 1] = { arc = true, at = arcAt(u, AR - 3), motion = M.all(M.pulse(0.22, 2.2, (i - 1) * 0.33), M.spin(12)) }
  end
  Add({ id = "thornbloom", style = true, layers = layers,
    fx = { F("fall", { n = 7, spread = 50, dx = -18, y0 = -40, dist = 120, slant = 0.4, size = 2.2 }) } })
end
do
  local layers = { piece() }
  for i = 0, 3 do
    layers[#layers + 1] = { motion = M.all(M.orbit(20, 26, 5, i / 4), M.spin(30 + i * 8)) }
  end
  layers[#layers + 1] = { motion = M.all(M.bob(0, -4, 2.4), M.swing(10, 3.1)) }
  Add({ id = "prisms", style = true, layers = layers,
    fx = { F("orbit", { n = 3, rx = 30, ry = 34, period = 3.2, kind = "star", size = 4, a = 0.9 }) } })
end
Add({ id = "voidrift", style = true, layers = { piece(), { motion = M.spin(-70) }, { motion = M.pulse(0.3, 1.1) } },
  fx = { F("inward", { n = 16, r = 48, life = 1.5, size = 2.2 }) } })
Add({ id = "comet", style = true, layers = {
  piece({ motion = M.flash(0.5, 1, 1.8) }),
  { arc = true, motion = function(t)
    local u = 1 - (t / 1.8) % 1
    local px, py, a = ArcPt(u, AR)
    return { x = px - EX, y = py - EY, r = a * DEG + 180, a = sin(u * math.pi) * 1.4 }
  end },
}, fx = { F("flow", { n = 1, speed = 1 / 1.8, len = 0.55, w = 3, up = true }) } })
Add({ id = "shockwave", style = true, layers = { piece({ motion = M.flash(0.6, 1, 0.8) }), { motion = M.pulse(0.2, 0.8) } },
  fx = { F("shock", { period = 0.8, r0 = 6, r1 = 44, len = 0.9, w = 3 }), F("shock", { period = 0.8, ph = 0.45, r0 = 6, r1 = 44, len = 0.9, w = 2 }) } })
do
  local layers = { piece() }
  for i = 0, 11 do
    local _, _, a = ArcPt(i / 12)
    layers[#layers + 1] = { arc = true, at = arcAt(i / 12, AR), motion = function(t)
      return { r = a * DEG - 90, a = max(0, sin(((t / 2) - i / 12) * TAU)) ^ 6 }
    end }
  end
  Add({ id = "dragonscale", style = true, layers = layers, fx = { F("along", { n = 3, life = 2, size = 3, kind = "star" }) } })
end
Add({ id = "halowing", style = true, layers = {
  piece(),
  { at = { 6, 12 }, pivot = { 0, 0 }, motion = M.swing(7, 2.2) },
  { at = { 2, -26 }, motion = M.all(M.bob(0, -3, 2.2), function(t)
    return { sx = 0.85 + 0.15 * cos(t * 2) }
  end) },
}, fx = { F("rise", { n = 8, spread = 40, size = 2, dist = 60, kind = "star" }) } })

-- two designs per proc
local function Spell(key, pal, a, b, staged)
  a.id, b.id = key .. "_a", key .. "_b"
  for _, d in ipairs({ a, b }) do
    d.glow, d.core, d.staged, d.key = pal.glow, pal.core, staged, key
    Add(d)
  end
end
local function sigilPair(emblemMotion)
  return { piece(), { stage = 1, motion = M.spin(18) }, { stage = 2, motion = M.spin(-26) }, { stage = 3, motion = emblemMotion } }
end

Spell("overpower", P({ 255, 92, 36 }, { 255, 214, 170 }), { layers = {
  piece(), { at = { 0, 26 }, motion = M.beat(2.4, 0.06, 0.5) }, { at = { 0, -2 }, motion = M.strike(0, 6, 2.4) },
}, fx = { F("shock", { period = 2.4, ph = 0.9, dy = 26, r0 = 4, r1 = 40, flat = 0.35, len = 0.4 }), F("burst", { period = 2.4, ph = 0.9, dy = 24, n = 14, r = 30 }) } },
{ layers = (function()
  local list = { piece() }
  for i = 0, 2 do
    list[#list + 1] = { motion = function(t)
      local u = ((t / 1.5) + i / 3) % 1
      return { y = 18 - u * 44, a = sin(u * math.pi) * 0.8, s = 0.8 }
    end }
  end
  list[#list + 1] = { motion = M.all(M.spin(20), M.pulse(0.1, 0.5)) }
  return list
end)(), fx = { F("rise", { n = 12, size = 2.4 }) } })

Spell("revenge", P({ 240, 110, 40 }, { 255, 226, 190 }), { layers = {
  piece(), { motion = M.strike(8, -7, 1.6) }, { motion = M.beat(1.6, 0.03, 0.4, 0.75) },
}, fx = { F("shock", { period = 1.6, ph = 0.92, dx = 14, dy = -12, r0 = 3, r1 = 18, len = 0.3, w = 2 }), F("rise", { n = 8 }) } },
{ layers = { piece(), { motion = M.spin(-30) }, { motion = M.pulse(0.06, 0.7) } }, fx = { F("burst", { n = 10, period = 1.4, r = 36, size = 2 }) } })

Spell("execute", P({ 210, 20, 30 }, { 255, 200, 200 }), { layers = {
  piece(),
  { alpha = 0.75, at = { 0, 24 }, pivot = { 0, 0 }, motion = function(t)
    local u = (t / 1.8) % 1
    return { r = -50 + min(1, u / 0.25) * 70, a = u < 0.05 and 0 or max(0, 1 - (u - 0.15) / 0.4) }
  end },
  { at = { 0, 26 }, pivot = { 0, 26 }, motion = function(t)
    local u = (t / 1.8) % 1
    local k = u < 0.25 and (u / 0.25) ^ 2 or max(0, 1 - (u - 0.25) / 0.75)
    return { r = -40 + k * 70 }
  end },
}, fx = { F("burst", { period = 1.8, ph = 0.76, dx = -16, n = 10, r = 26 }) } },
{ layers = { piece(), { motion = M.pulse(0.05, 1.2) }, { motion = M.beat(1.6, 0, 0.3) }, { motion = M.beat(1.6, 0.5, 0.3) } },
  fx = { F("fall", { n = 6, y0 = 14, spread = 24, size = 2.2 }) } })

Spell("victory_rush", P({ 230, 180, 40 }, { 255, 244, 200 }), { layers = {
  piece(), {},
  { at = { -11, 0 }, pivot = { -11, 0 }, motion = M.all(M.swing(4, 1.4), function(t)
    return { sx = 1 + 0.07 * wave(t, 0.7) }
  end) },
}, fx = { F("rise", { n = 10, kind = "star", size = 3.4 }) } },
{ layers = (function()
  local list = { piece(), { motion = M.pulse(0.06, 1) } }
  for i = 0, 2 do
    list[#list + 1] = { motion = function(t)
      local u = ((t / 1.2) + i / 3) % 1
      return { y = 16 - u * 32, a = sin(u * math.pi) }
    end }
  end
  return list
end)(), fx = { F("rise", { n = 10, col = { 120, 255, 140 }, size = 2.2 }) } })

Spell("riposte", P({ 120, 170, 255 }, { 235, 245, 255 }), { layers = {
  piece(),
  { motion = function(t)
    return { r = 40 + 18 * max(0, wave(t, 1.1)) }
  end },
  { motion = function(t)
    return { r = -40 - 18 * max(0, wave(t, 1.1)) }
  end },
  { at = { 0, -2 }, motion = function(t)
    local k = max(0, -wave(t, 1.1))
    return { a = k ^ 3, s = 0.6 + k }
  end },
} },
{ layers = { piece(), {}, { motion = M.spin(90) } }, fx = { F("orbit", { n = 2, rx = 24, ry = 24, period = 1.6, kind = "star", size = 4.5 }) } })

Spell("counterattack", P({ 230, 150, 40 }, { 255, 236, 200 }), { layers = {
  piece(), { motion = M.strike(10, -12, 1.4) }, { at = { 27, -28 }, motion = M.beat(1.4, 0.04, 0.3) },
}, fx = { F("burst", { period = 1.4, ph = 0.92, dx = 26, dy = -26, n = 8, r = 16, size = 2 }) } },
{ layers = (function()
  local list = { piece() }
  for i = 0, 2 do
    list[#list + 1] = { at = { (i - 1) * 11, 0 }, motion = M.all(M.beat(1.5, i * 0.12, 0.45), M.strike(-4, 6, 1.5, i * 0.12)) }
  end
  return list
end)(), fx = { F("burst", { n = 10, period = 1.5, r = 30, size = 2 }) } })

Spell("mongoose_bite", P({ 120, 210, 60 }, { 236, 255, 210 }), { layers = {
  piece(), { at = { 0, 4 }, pivot = { 0, 26 }, motion = M.swing(5, 1.8) }, { at = { 18, -11 }, motion = M.all(M.beat(0.9, 0, 0.3), M.strike(4, 0, 0.9)) },
}, fx = { F("orbit", { n = 5, rx = 30, ry = 22, period = 4, size = 2 }) } },
{ layers = { piece(), { at = { -9, -6 }, motion = M.strike(4, 4, 1.1) }, { at = { 9, 6 }, motion = M.strike(-4, -4, 1.1) } },
  fx = { F("fall", { n = 6, y0 = 18, spread = 16, size = 2.6, life = 1.4 }) } })

Spell("hammer_of_wrath", P({ 255, 196, 60 }, { 255, 248, 220 }), { layers = {
  piece(), { at = { 0, -26 }, motion = M.spin(20) }, { at = { 0, 0 }, motion = M.strike(0, 16, 1.8, 0, 0) },
}, fx = { F("shock", { period = 1.8, ph = 0.88, dy = 34, r0 = 4, r1 = 34, flat = 0.35, len = 0.45 }), F("burst", { period = 1.8, ph = 0.88, dy = 32, n = 12, r = 26, kind = "star", size = 3 }) } },
{ layers = {
  piece(), { at = { -4, -4 }, pivot = { 0, 0 }, motion = M.swing(-10, 1.6 ) }, { at = { 4, -4 }, pivot = { 0, 0 }, motion = M.swing(10, 1.6) },
  { at = { 0, 4 } },
  { at = { 0, -30 }, motion = function(t)
    return { sx = 0.8 + 0.2 * cos(t * 2.5) }
  end },
}, fx = { F("rise", { n = 8, kind = "star", size = 3 }) } })

Spell("echo_of_command", P({ 255, 150, 30 }, { 255, 246, 214 }), { layers = sigilPair(M.pulse(0.08, 1.4)),
  fx = { F("rise", { n = 8, kind = "star", size = 3 }, 3) } },
{ layers = {
  piece(), piece({ stage = 2 }), { at = { 0, 8 }, stage = 3 },
  { at = { -17, -6 }, pivot = { 0, 0 }, stage = 2, motion = M.flame(0.18, 0.4, 0) },
  { at = { 0, -12 }, pivot = { 0, 0 }, stage = 1, motion = M.flame(0.18, 0.47, 0.3) },
  { at = { 17, -6 }, pivot = { 0, 0 }, stage = 3, motion = M.flame(0.18, 0.54, 0.6) },
}, fx = { F("rise", { n = 10 }, 3) } }, true)

Spell("echo_of_righteousness", P({ 255, 206, 90 }, { 255, 252, 236 }), { layers = sigilPair(M.bob(0, -4, 1.5)),
  fx = { F("rise", { n = 6, size = 2, dist = 50 }, 3) } },
{ layers = { piece(), piece({ stage = 2 }), { stage = 2, motion = M.spin(12), alpha = 0.8 }, { stage = 3, motion = M.pulse(0.05, 1.2) } },
  fx = { F("along", { n = 4, size = 3, kind = "star" }, 3) } }, true)

do
  local layers = sigilPair(nil)
  layers[#layers + 1] = { at = { 0, -12 }, pivot = { 0, 0 }, stage = 3, motion = M.swing(8, 2.4) }
  Spell("echo_of_justice", P({ 90, 150, 255 }, { 232, 242, 255 }), { layers = layers },
  { layers = { piece(), piece({ stage = 2 }), { stage = 2, motion = M.spin(-10) }, { stage = 3 }, { at = { 0, 3 }, stage = 3, motion = M.blink(3) } },
    fx = { F("orbit", { n = 4, rx = 30, ry = 30, period = 6, size = 2 }, 3) } }, true)
end

do
  local layers = sigilPair(nil)
  for i, spec in ipairs({ { -9 }, { 0 }, { 9 } }) do
    layers[#layers + 1] = { at = { spec[1], 14 }, pivot = { 0, 0 }, stage = 3, motion = M.flame(0.16, 0.42 + (i - 1) * 0.06, (i - 1) * 0.37) }
  end
  Spell("echo_of_fury", P({ 240, 60, 30 }, { 255, 228, 200 }), { layers = layers, fx = { F("rise", { n = 10, spread = 22 }, 3) } },
  { layers = { piece(), piece({ stage = 2 }), { stage = 2, motion = M.flame(0.12, 0.35), pivot = { 0, 14 }, at = { 0, 14 } }, { stage = 3 } },
    fx = { F("rise", { n = 14, spread = 18, dist = 80 }, 2) } }, true)
end

Spell("echo_of_light", P({ 255, 226, 80 }, { 255, 255, 236 }), { layers = sigilPair(M.spin(16)),
  fx = { F("orbit", { n = 6, rx = 34, ry = 34, period = 5, kind = "star", size = 2.6 }, 3) } },
{ layers = { piece(), piece({ stage = 2 }), { stage = 2, motion = M.spin(24) }, { stage = 3 }, { at = { 0, 8 }, pivot = { 0, 0 }, stage = 1, motion = M.flame(0.2, 0.35) } } }, true)

do
  local layers = sigilPair(nil)
  layers[#layers + 1] = { at = { 0, 0 }, pivot = { -10, 0 }, stage = 3, motion = function(t)
    local u = (t / 2.2) % 1
    return { sx = max(0.02, abs(cos(min(1, u / 0.5) * math.pi))) * 0.85, a = u < 0.5 and 0.9 or 0 }
  end }
  Spell("echo_of_wisdom", P({ 70, 170, 240 }, { 230, 248, 255 }), { layers = layers },
  { layers = { piece(), piece({ stage = 2 }), { stage = 3, motion = M.blink(3.4) }, { stage = 3, motion = M.all(M.spin(40), M.blink(3.4)) } },
    fx = { F("orbit", { n = 5, rx = 32, ry = 18, period = 3.6, size = 2.4 }, 2) } }, true)
end

Spell("shadow_trance", P({ 130, 40, 220 }, { 232, 200, 255 }), { layers = {
  piece(), { motion = M.spin(-35), alpha = 0.8 },
  { motion = function(t)
    local u = (t / 4) % 1
    return { sy = u < 0.25 and 0.08 + 0.92 * (u / 0.25) or (u > 0.9 and 1 - 0.92 * (u - 0.9) / 0.1 or 1) }
  end },
}, fx = { F("inward", { n = 14, r = 46, size = 2.2 }) } },
{ layers = {
  piece(),
  { at = { -7, -14 }, pivot = { 0, 0 }, motion = M.flame(0.2, 0.4, 0) },
  { at = { 0, -14 }, pivot = { 0, 0 }, motion = M.flame(0.2, 0.47, 0.4) },
  { at = { 7, -14 }, pivot = { 0, 0 }, motion = M.flame(0.2, 0.54, 0.8) },
  { at = { 0, 4 }, motion = M.pulse(0.04, 1.4) },
}, fx = { F("orbit", { n = 3, rx = 30, ry = 14, period = 2.4, size = 3.2, col = { 140, 255, 120 } }) } })

Spell("clearcasting_mage", P({ 90, 120, 255 }, { 226, 236, 255 }), { layers = {
  piece(), { motion = M.spin(14) }, { motion = M.all(M.spin(-30), M.pulse(0.1, 1.3)) },
}, fx = { F("orbit", { n = 4, rx = 34, ry = 12, period = 3, size = 2.6 }), F("orbit", { n = 3, rx = 14, ry = 34, period = 4, dir = -1, size = 2 }) } },
{ layers = {
  piece(), { at = { -4, 0 }, motion = M.flash(0.6, 1, 1.8) },
  { motion = M.beat(1.8, 0, 0.5, 0.2) }, { motion = M.beat(1.8, 0.2, 0.5, 0.2) }, { motion = M.beat(1.8, 0.4, 0.5, 0.2) },
  { motion = M.swing(5, 2.6) },
}, fx = { F("orbit", { n = 2, rx = 22, ry = 26, period = 2.6, kind = "star", size = 4 }) } })

Spell("clearcasting_druid", P({ 60, 190, 90 }, { 230, 255, 225 }), { layers = (function()
  local list = { piece(), {} }
  for i = 0, 2 do
    list[#list + 1] = { motion = M.all(M.orbit(28, 20, 4.5, i / 3), M.spin(50)) }
  end
  return list
end)(), fx = { F("rise", { n = 6, size = 2 }) } },
{ layers = (function()
  local list = { piece(), { at = { 0, 2 }, pivot = { 0, 26 }, motion = M.swing(4, 2.4) } }
  for i, spec in ipairs({ { 2, -18 }, { 16, -8 }, { -16, -14 }, { 4, -4 } }) do
    list[#list + 1] = { at = spec, motion = M.all(M.swing(10, 1.8, (i - 1) * 0.25), M.pulse(0.08, 1.8, (i - 1) * 0.25)) }
  end
  return list
end)(), fx = { F("rise", { n = 9, kind = "star", size = 3, col = { 255, 220, 240 } }) } })

Spell("clearcasting_shaman", P({ 40, 180, 240 }, { 225, 252, 255 }), { layers = (function()
  local list = { piece(), { motion = M.spin(-60) } }
  for i = 0, 2 do
    list[#list + 1] = { motion = M.all(M.orbit(30, 30, 2.6, i / 3), function(t)
      return { r = (t / 2.6 + i / 3) * 360 + 180 }
    end) }
  end
  return list
end)() },
{ layers = (function()
  local list = { piece(), {} }
  for i = 0, 3 do
    list[#list + 1] = { motion = M.all(M.orbit(30, 26, 6, i / 4), M.beat(6, i / 4, 0.4, 0.45)) }
  end
  return list
end)() })

Spell("missile_barrage", P({ 200, 80, 255 }, { 255, 228, 255 }), { layers = (function()
  local list = { piece() }
  for i = 0, 2 do
    list[#list + 1] = { motion = function(t)
      local a = (t / 1.6 + i / 3) * TAU
      return { x = sin(a) * 22, y = sin(2 * a) * 14, r = X.atan2(cos(2 * a) * 28, cos(a) * 22) * DEG + 90 }
    end }
  end
  return list
end)(), fx = { F("orbit", { n = 6, rx = 34, ry = 30, period = 6, size = 1.8 }) } },
{ layers = (function()
  local list = { piece() }
  for i = 0, 3 do
    list[#list + 1] = { motion = function(t)
      local u = ((t / 1.3) + i / 4) % 1
      return { x = 20 - u * 40 + (H(i) - 0.5) * 18, y = -40 + u * 80, a = sin(u * math.pi) * 1.3 }
    end }
  end
  return list
end)() })

Spell("heating_up", P({ 255, 96, 20 }, { 255, 236, 196 }), { layers = {
  piece(), piece({ stage = 2 }),
  { motion = M.all(M.pulse(0.25, 0.5), M.spin(60)), stage = 1, alpha = 0.9 },
  { at = { 0, 12 }, pivot = { 0, 0 }, stage = 2, motion = M.flame(0.15, 0.4) },
  { stage = 3, motion = M.spin(-90) },
  { stage = 3, motion = M.pulse(0.1, 0.5) },
}, fx = { F("rise", { n = 8 }, 2), F("rise", { n = 10, spread = 30, dist = 90 }, 3) } },
{ layers = {
  piece(), piece({ stage = 2 }),
  { stage = 2, motion = M.flame(0.12, 0.3), pivot = { 0, 0 } },
  { stage = 3, motion = M.pulse(0.12, 0.45) },
}, fx = { F("shock", { period = 1.4, r0 = 12, r1 = 40, len = 0.7, w = 2 }, 3), F("rise", { n = 8, size = 2.4 }, 1) } }, true)

-- Arcane Blast (2026-12-20, the user: "work on a burst in animation and moving animation for that too"): four stages,
-- one per stack (`staged` = 4, ProcShow.lua X.Stages). Its layers are not the gallery's: proc-codex-art.py draws them
-- (Media/ProcArt/Show/ab_*.tga) and X.ARC_LAYERS gets them below. Each stack lights its segment of the gauge and pops
-- a charge in (a motion's second value is the time since its stage began); at four the orb fills and bursts.
-- A: the charges orbit the orb. B: a rune circle turns, the charges light in a row under the orb.
local function clamp01(v)
  return v < 0 and 0 or (v > 1 and 1 or v)
end
local function abPop(d, base)
  return function(t, lt)
    lt = lt or t
    local k = clamp01(lt / d)
    local o = base and base(t) or {}
    o.s = (o.s or 1) * (0.3 + 0.7 * (1 - (1 - k) ^ 3) + 0.3 * sin(k * math.pi))
    o.a = (o.a or 1) * clamp01(lt / (d * 0.4))
    return o
  end
end
local function abSegment(p, ph)
  return function(t, lt)
    return { a = clamp01((lt or t) / 0.2) * (0.8 + 0.2 * wave(t, p, ph)) }
  end
end
local function abSize(s, base)
  return function(t)
    local o = base and base(t) or {}
    o.s = (o.s or 1) * s
    return o
  end
end
local AB_PIPS = { -18, -6, 6, 18 }
local abA, abB = { piece({ motion = M.flash(0.75, 1, 2.4) }) }, { piece({ motion = M.flash(0.75, 1, 2.4) }) }
for i = 1, 4 do
  abA[#abA + 1] = piece({ stage = i, motion = abSegment(1.6, i * 0.1) })
  abB[#abB + 1] = piece({ stage = i, motion = abSegment(0.9, -i * 0.12) })
end
abA[#abA + 1] = { stage = 1, motion = abPop(0.3, M.pulse(0.04, 2)) } -- the ring
abB[#abB + 1] = { stage = 1, motion = abPop(0.45, M.spin(14)) } -- the rune circle
for i, size in ipairs({ 0.45, 0.6, 0.8 }) do -- the orb grows a step with each stack (the steps add up)
  abA[#abA + 1] = { stage = i, motion = abPop(0.3, abSize(size)) }
  abB[#abB + 1] = { stage = i, motion = abPop(0.3, abSize(size)) }
end
abA[#abA + 1] = { stage = 4, motion = abPop(0.35, M.pulse(0.08, 1.2)) }
abB[#abB + 1] = { stage = 4, motion = abPop(0.35, M.pulse(0.08, 1.2)) }
for i = 1, 4 do -- the charges
  abA[#abA + 1] = { stage = i, motion = abPop(0.25, M.orbit(30, 30, 3.2, (i - 1) / 4)) }
  local x = AB_PIPS[i]
  abB[#abB + 1] = { stage = i, at = { x, 37 - abs(x) * 0.25 }, motion = abPop(0.25, M.beat(1.6, (i - 1) * 0.12, 0.45, 0.6)) }
end
abA[#abA + 1] = { stage = 4, motion = abPop(0.4, M.spin(40)) } -- the burst
abB[#abB + 1] = { stage = 4, motion = abPop(0.4, M.spin(-30)) }
Spell("arcane_blast", P({ 255, 70, 200 }, { 255, 230, 248 }), { layers = abA,
  fx = { F("shock", { period = 1.6, r0 = 12, r1 = 44, len = 0.6, w = 2 }, 4), F("orbit", { n = 6, rx = 36, ry = 32, period = 5, size = 1.8 }, 4) } },
{ layers = abB,
  fx = { F("rise", { n = 8, size = 2 }, 2), F("burst", { period = 1.6, n = 10, r = 30 }, 4), F("shock", { period = 1.6, r0 = 14, r1 = 46, len = 0.5, w = 2 }, 4) } },
  4)
do
  local function Piece(file)
    return { files = { file }, piece = true }
  end
  local function Part(file, size)
    return { files = { file }, size = size }
  end
  local segs = { Piece("ab_seg1"), Piece("ab_seg2"), Piece("ab_seg3"), Piece("ab_seg4") }
  local function Layers(first)
    local list = { Piece("ab_frame") }
    for _, seg in ipairs(segs) do
      list[#list + 1] = seg
    end
    list[#list + 1] = first
    for _ = 1, 4 do
      list[#list + 1] = Part("ab_orb", 64)
    end
    for _ = 1, 4 do
      list[#list + 1] = Part("ab_pip", 32)
    end
    list[#list + 1] = Part("ab_burst", 128)
    return list
  end
  X.ARC_LAYERS = X.ARC_LAYERS or {}
  X.ARC_LAYERS.arcane_blast_a = Layers(Part("ab_ring", 64))
  X.ARC_LAYERS.arcane_blast_b = Layers(Part("ab_runes", 88)) -- (128 crossed the arc and the art's edge)
end

for _, def in pairs(X.ARCS) do
  def.arc = true
end
