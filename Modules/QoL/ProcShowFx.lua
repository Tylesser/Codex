local addonName, ns = ...

-- Proc shows, the realistic ones (2026-12-08, tools/procart-gallery/realistic): fourteen for any proc (in its
-- colour) and one per proc with Codex art. Each build(K) returns tracks { s = start, st = stack, o = object } in
-- zone units (x -220..220, the character to the right, y -250..250 down; the ground at y 150). The kit K makes the
-- gallery's effects in the piece's colour. Kept close to the gallery's arts.js so the two read side by side.

local A = ns.qol and ns.qol.procglow and ns.qol.procglow.art
local X = A and A.fx
if not X then
  return
end
local TAU = math.pi * 2
local sin, cos, max, min, sqrt, floor = math.sin, math.cos, math.max, math.min, math.sqrt, math.floor
local rnd, clamp01, mix, W3, K0, H, EASE = X.rnd, X.clamp01, X.mix, X.W3, X.K0, X.H, X.EASE
local M, R = X.M, X.R
local GROUND = 150
local random = math.random

-- entrances (the gallery's I): t = seconds since the piece showed
local I = {}
X.I = I
function I.fade(d)
  d = d or 0.3
  return function(t)
    return { a = clamp01(t / d) }
  end
end
function I.pop(d, from)
  d, from = d or 0.4, from or 0.2
  return function(t)
    return { s = from + (1 - from) * EASE.back(clamp01(t / d)), a = clamp01(t / (d * 0.4)) }
  end
end
function I.grow(d, from)
  d, from = d or 0.5, from or 0
  return function(t)
    return { s = max(0.001, from + (1 - from) * EASE.out3(clamp01(t / d))) }
  end
end
function I.slam(d, from)
  d, from = d or 0.3, from or 2.6
  return function(t)
    return { s = from + (1 - from) * clamp01(t / d) ^ 2, a = clamp01(t / 0.1) }
  end
end
function I.drop(dy, d)
  dy, d = dy or 300, d or 0.55
  return function(t)
    return { y = -dy * (1 - EASE.bounce(clamp01(t / d))), a = clamp01(t / 0.05) }
  end
end
function I.fly(dx, dy, d, rot)
  d, rot = d or 0.4, rot or 0
  return function(t)
    local k = EASE.out3(clamp01(t / d))
    return { x = dx * (1 - k), y = dy * (1 - k), r = rot * (1 - k), a = clamp01(t / 0.06) }
  end
end
function I.dart(dx, dy, d, rot)
  d, rot = d or 0.25, rot or 0
  return function(t)
    local k = clamp01(t / d) ^ 2
    return { x = dx * (1 - k), y = dy * (1 - k), r = rot * (1 - k), a = clamp01(t / 0.04) }
  end
end
function I.spinIn(deg, d)
  deg, d = deg or 360, d or 0.7
  return function(t)
    return { r = deg * (1 - EASE.out3(clamp01(t / d))) }
  end
end
function I.wipe(dir, d)
  d = d or 0.4
  return function(t)
    return { wipe = { dir = dir or "up", v = EASE.out3(clamp01(t / d)) } }
  end
end
function I.ignite(d)
  d = d or 0.35
  return function(t)
    return { sy = max(0.001, EASE.back(clamp01(t / d))), sx = 0.7 + 0.3 * clamp01(t / d) }
  end
end
function I.quiver(deg, d, hz)
  deg, d, hz = deg or 10, d or 0.9, hz or 9
  return function(t)
    return { r = deg * max(0, 1 - t / d) * sin(t * hz * TAU) }
  end
end
function I.after(d, f)
  return function(t)
    if t < d then
      return { a = 0 }
    end
    return f(t - d)
  end
end
local A_ = M.all
local function tk(s, o, st)
  return { s = s, o = o, st = st or 1 }
end
local function pulseRate(rate, period, on, from)
  on, from = on or 0.12, from or 0
  return function(t)
    return (t >= from and ((t - from) % period) < on) and rate or 0
  end
end
-- an emitter's spot: { x, y } or function(t) -> x, y
local function At(at)
  if type(at) == "function" then
    return at
  end
  local x, y = at and at[1] or 0, at and at[2] or 0
  return function()
    return x, y
  end
end
local function range(r, a, b)
  r = r or { a, b }
  return rnd(r[1], r[2])
end
local function C1(c)
  return c[1] / 255, c[2] / 255, c[3] / 255
end

-- The kit: the gallery's effects in the piece's colour (`col`), fire in `fireCol`.
function X.Kit(col, def)
  local K = { col = col, P = { light = mix(col, W3, 0.45), deep = mix(col, K0, 0.45), dark = mix(col, K0, 0.75) } }
  local FC = def and def.fireCol or col
  function K.fire(o)
    local at = At(o.at)
    return X.Sys({ ramp = R.fire(o.col or FC), puffs = true, stretch = o.stretch or 1.45, rate = o.rate or 140, ["until"] = o["until"],
      burst = o.burst, max = o.max, turb = o.turb or 260, turbScale = o.ts or 0.03, turbSpeed = 1.4, buoy = o.buoy or 210, drag = o.drag or 1.4,
      emit = function(p, t)
        local x, y = at(t)
        local a, r = rnd(0, TAU), sqrt(random()) * (o.r or 10)
        p.x, p.y = x + cos(a) * r * (o.rx or 1), y + sin(a) * r * (o.ry or 0.5)
        local sp = o.speed and range(o.speed) or 0
        local aa = (o.dir or -math.pi / 2) + (random() - 0.5) * 2 * (o.spread or 0.4)
        p.vx, p.vy = cos(aa) * sp + rnd(-12, 12), sin(aa) * sp + rnd(-30, -5)
        p.life, p.size = range(o.life, 0.45, 0.95), range(o.size, 10, 22)
      end,
      size = function(k, p)
        return p.size * (k < 0.18 and 0.55 + k * 2.5 or 1 - (k - 0.18) * 0.75)
      end })
  end
  function K.smoke(o)
    local at = At(o.at)
    return X.Sys({ ramp = R.smoke(o.tint), puffs = true, blend = "BLEND", rate = o.rate or 20, ["until"] = o["until"], burst = o.burst,
      max = 160, turb = 120, buoy = o.buoy or 40, drag = 0.9,
      emit = function(p, t)
        local x, y = at(t)
        p.x, p.y = x + rnd(-1, 1) * (o.r or 12), y + rnd(-1, 1) * (o.r or 12) * 0.5
        local a, sp = rnd(0, TAU), o.speed and range(o.speed) or rnd(5, 20)
        p.vx, p.vy = cos(a) * sp, sin(a) * sp * (o.flat or 1) - (o.up or 20)
        p.life, p.size = range(o.life, 1.4, 2.4), range(o.size, 16, 30)
      end,
      size = function(k, p)
        return p.size * (0.6 + k * 1.7)
      end })
  end
  function K.sparks(o)
    local at = At(o.at)
    return X.Sys({ ramp = R.spark(o.col or FC), streak = true, rate = o.rate or 0, ["until"] = o["until"], burst = o.burst,
      grav = o.grav or 300, drag = o.drag or 1.3, len = o.len or 0.035, width = o.width or 1.7, max = 200,
      emit = function(p, t)
        local x, y = at(t)
        p.x, p.y = x + rnd(-1, 1) * (o.r or 4), y + rnd(-1, 1) * (o.r or 4)
        local ang = (o.dir or -math.pi / 2) + (random() - 0.5) * 2 * (o.spread or math.pi)
        local sp = range(o.speed, 140, 420)
        p.vx, p.vy = cos(ang) * sp, sin(ang) * sp
        p.life = range(o.life, 0.4, 0.9)
      end })
  end
  function K.embers(o)
    local at = At(o.at)
    return X.Sys({ ramp = R.spark(o.col or FC), rate = o.rate or 14, ["until"] = o["until"], burst = o.burst, buoy = o.buoy or 60,
      turb = o.turb or 220, turbScale = 0.04, drag = 0.7, max = 120,
      emit = function(p, t)
        local x, y = at(t)
        p.x, p.y = x + rnd(-1, 1) * (o.w or 40), y + rnd(-1, 1) * (o.h or 12)
        p.vx, p.vy = rnd(-12, 12), rnd(-50, -12)
        p.life, p.size = range(o.life, 1.2, 2.6), range(o.size, 1.8, 3.6)
      end })
  end
  function K.motes(o)
    local at = At(o.at)
    return X.Sys({ ramp = R.glow(o.col or col), rate = o.rate or 16, ["until"] = o["until"], burst = o.burst, buoy = o.buoy or 40,
      turb = o.turb or 120, turbScale = 0.03, drag = o.drag or 0.6, max = 160, attract = o.attract, swirl = o.swirl, trail = o.trail,
      emit = function(p, t)
        local x, y = at(t)
        local a = rnd(0, TAU)
        local r = o.ring or sqrt(random()) * (o.r or 60)
        p.x, p.y = x + cos(a) * r, y + sin(a) * r * (o.flat or 1)
        p.vx, p.vy = rnd(-10, 10) + (o.vx or 0), rnd(-30, -5) + (o.vy or 0)
        p.life, p.size = range(o.life, 1.4, 2.8), range(o.size, 2.5, 5)
      end })
  end
  function K.mist(o)
    local at = At(o.at)
    return X.Sys({ ramp = R.mist(o.col or K.P.light), puffs = true, blend = o.blend or "ADD", rate = o.rate or 0, burst = o.burst,
      ["until"] = o["until"], turb = 80, drag = o.drag or 2.2, buoy = o.buoy or 10, max = 90,
      emit = function(p, t)
        local x, y = at(t)
        local a = rnd(0, TAU)
        p.x, p.y = x + cos(a) * (o.r or 10), y + sin(a) * (o.r or 10) * (o.flat or 1)
        local sp = range(o.speed, 60, 200)
        p.vx, p.vy = cos(a) * sp, sin(a) * sp * (o.flat or 1)
        p.life, p.size = range(o.life, 1, 1.8), range(o.size, 24, 44)
      end,
      size = function(k, p)
        return p.size * (0.6 + k)
      end })
  end
  local function with(o)
    o = o or {}
    o.col = o.col or col
    return o
  end
  function K.flash(o)
    return X.FX.flash(with(o))
  end
  function K.shock(o)
    return X.FX.shock(with(o))
  end
  function K.core(o)
    return X.FX.core(with(o))
  end
  function K.rays(o)
    return X.FX.rays(with(o))
  end
  function K.bolt(o)
    return X.FX.bolt(with(o))
  end
  function K.circle(o)
    return X.FX.circle(with(o))
  end
  function K.trail(sys)
    sys.o.trail = true
    return sys
  end
  -- a big blast: flash, shock ring, a ball of fire, sparks, then smoke
  function K.boom(s, o)
    o = o or {}
    local x, y, r = o.x or 0, o.y or 0, o.r or 120
    return {
      tk(s, K.flash({ x = x, y = y, r = r * 1.8, dur = 0.4 }), o.st),
      tk(s, K.shock({ x = x, y = y, r1 = r * 1.7, w = 26, flat = o.flat }), o.st),
      tk(s, K.fire({ at = { x, y }, burst = o.n or 80, rate = 0, r = 8, speed = { 80, r * 2.3 }, spread = math.pi, dir = 0,
        life = { 0.5, 1.15 }, size = { 16, 36 }, buoy = 110, drag = 3.4 }), o.st),
      tk(s, K.sparks({ at = { x, y }, burst = o.sparks or 60, speed = { 200, 560 }, life = { 0.4, 1 } }), o.st),
      tk(s + 0.2, K.smoke({ at = { x, y - 10 }, burst = 14, rate = 0, r = r * 0.35, speed = { 20, 70 }, life = { 1.6, 2.6 }, size = { 24, 40 } }), o.st),
    }
  end
  return K
end

-- small particle helpers (the gallery's DRAW kinds)
local function shardSys(col, o)
  o = o or {}
  return X.Sys({ kind = "shard", tint = col, burst = o.n or 16, grav = o.grav or 120, drag = o.drag or 1.6, emit = function(p)
    local a = (o.dir or 0) + (random() - 0.5) * 2 * (o.spread or math.pi)
    local sp = range(o.speed, 180, 420)
    p.x, p.y = o.x or 0, o.y or 0
    p.vx, p.vy = cos(a) * sp, sin(a) * sp
    p.vr = rnd(-8, 8)
    p.life, p.size = range(o.life, 0.6, 1.2), range(o.size, 5, 12)
  end })
end
local function glints(col, o)
  o = o or {}
  return X.Sys({ kind = "glint", tint = mix(col, W3, 0.5), rate = o.rate or 4, full = true, emit = function(p)
    p.x, p.y = rnd(-1, 1) * (o.w or 60) + (o.x or 0), rnd(-1, 1) * (o.h or 60) + (o.y or 0)
    p.life, p.size = rnd(0.3, 0.6), range(o.size, 5, 10)
  end })
end
local function dust(o)
  o = o or {}
  return X.Sys({ ramp = R.dust(o.col), puffs = true, blend = "BLEND", burst = o.n or 18, drag = 2.6, buoy = 14, turb = 60, max = 60,
    emit = function(p)
      local a = (o.dir or -math.pi / 2) + (random() - 0.5) * 2 * (o.spread or 1.3)
      local sp = rnd(60, o.speed or 240)
      p.x, p.y = (o.x or 0) + rnd(-20, 20), o.y or 0
      p.vx, p.vy = cos(a) * sp, sin(a) * sp * 0.5
      p.life, p.size = rnd(0.9, 1.6), rnd(14, 26)
    end,
    size = function(k, p)
      return p.size * (0.6 + k * 1.4)
    end })
end
local function rockBits(o)
  o = o or {}
  return X.Sys({ kind = "pebble", burst = o.n or 12, grav = 520, drag = 0.6, emit = function(p)
    local a = -math.pi / 2 + (random() - 0.5) * 2.2
    local sp = rnd(140, 360)
    p.x, p.y = (o.x or 0) + rnd(-20, 20), o.y or 0
    p.vx, p.vy = cos(a) * sp, sin(a) * sp
    p.vr = rnd(-10, 10)
    p.life, p.size = rnd(0.8, 1.3), rnd(2.5, 6)
  end })
end
local function drops(col, o)
  return X.Sys({ kind = "drop", tint = col, burst = o.burst, rate = o.rate, grav = o.grav or 560, drag = o.drag or 0.4, emit = o.emit })
end
local function tumble(file, col, o)
  return X.Sys({ kind = "tumble", file = file, tint = col, tumbleSize = (X.TEX_SIZE and X.TEX_SIZE[file] or 200), rate = o.rate,
    grav = o.grav or 30, drag = o.drag or 1.5, turb = o.turb or 60, full = true, emit = o.emit })
end
local function Obj(name, motion, o)
  return X.Obj(name, motion, o)
end
local function Custom(draw)
  return X.Custom(draw)
end
-- a vertical beam of light from y0 down to y1 (the pillar, the hammer's)
local function Beam(view, slot, col, light, y0, y1, f)
  if y1 <= y0 + 1 or f <= 0.01 then
    return
  end
  local r, g, b = C1(col)
  X.Sprite(view, slot, "beam", "ADD", 0, (y0 + y1) / 2, 140, y1 - y0, 0, r, g, b, 0.55 * f)
  r, g, b = C1(light)
  X.Sprite(view, slot, "beam", "ADD", 0, (y0 + y1) / 2, 44, y1 - y0, 0, r, g, b, 0.8 * f)
  X.Sprite(view, slot, "beam", "ADD", 0, (y0 + y1) / 2, 14, y1 - y0, 0, 1, 1, 1, 0.9 * f)
end

X.FXDEFS = {}
local function Look(id, col, build)
  X.FXDEFS[id] = { id = id, col = col, build = build }
end

-- the fourteen looks for any proc -----------------------------------------------------------------------------------
Look("fireblast", X.REAL_FIRE, function(K)
  local list = K.boom(0, { r = 120 })
  list[#list + 1] = tk(0.12, K.fire({ r = 30, rate = 170, size = { 9, 22 }, life = { 0.5, 1.05 }, buoy = 300, turb = 380 }))
  list[#list + 1] = tk(0.12, K.fire({ at = function(t) return cos(t * 3.2) * 92, sin(t * 3.2) * 34 end, r = 8, rate = 70, size = { 7, 15 }, life = { 0.3, 0.6 } }))
  list[#list + 1] = tk(0.12, K.fire({ at = function(t) return -cos(t * 3.2) * 92, -sin(t * 3.2) * 34 end, r = 8, rate = 70, size = { 7, 15 }, life = { 0.3, 0.6 } }))
  list[#list + 1] = tk(0.1, K.core({ r = 12, motion = I.pop(0.35, 0.2) }))
  list[#list + 1] = tk(0.3, K.smoke({ at = { 0, -90 }, rate = 9, r = 20 }))
  list[#list + 1] = tk(0.3, K.embers({ at = { 0, -20 }, w = 40 }))
  return list
end)
Look("runecircle", { 170, 100, 255 }, function(K)
  return {
    tk(0, K.circle({ y = GROUND, r = 130, flat = 0.3, file = "circle3", spin = 0.25, motion = function(t)
      return { draw = EASE.out3(clamp01(t / 0.8)), a = clamp01(t / 0.1) }
    end })),
    tk(0.5, K.circle({ y = -40, r = 78, file = "circle1", spin = -0.5, motion = function(t)
      return { draw = EASE.out3(clamp01(t / 0.6)), a = clamp01(t / 0.1) }
    end })),
    tk(0.6, K.motes({ at = { 0, GROUND }, ring = 120, flat = 0.3, rate = 40, buoy = 160, turb = 40, life = { 0.9, 1.6 }, size = { 1.5, 3 }, trail = true })),
    tk(1.0, K.flash({ y = -40, r = 160 })),
    tk(1.0, K.core({ y = -40, r = 16, motion = A_(I.pop(0.4, 0), M.bob(0, -8, 2.4)) })),
    tk(1.0, K.rays({ y = -40, n = 12, len = 150, motion = I.grow(0.6, 0) })),
    tk(1.0, glints(K.col, { y = -40, w = 70, h = 70 })),
  }
end)
Look("portal", { 150, 60, 255 }, function(K)
  local function open(t)
    return EASE.back(clamp01(t / 0.55))
  end
  return {
    tk(0, K.flash({ r = 180, dur = 0.35 })),
    tk(0, Custom(function(view, t, slot)
      local k = open(t)
      if k <= 0.01 then
        return
      end
      local r, g, b = C1(K.P.dark)
      X.Sprite(view, slot, "void", "BLEND", 0, 0, 150, 150 * 1.8 * k, 0, r, g, b, 1)
      r, g, b = C1(K.P.light)
      X.Sprite(view, slot, "ring", "ADD", 0, 0, 160, 160 * 1.8 * k, 0, r, g, b, 0.5)
    end)),
    tk(0, X.Sys({ ramp = R.glow(K.col), rate = 160, trail = true, max = 200, swirl = { 0, 0, 900 }, attract = { 0, 0, 120 }, drag = 0.8, emit = function(p, t)
      local k, a = open(t), rnd(0, TAU)
      p.x, p.y = cos(a) * 70, sin(a) * 128 * max(0.05, k)
      p.vx, p.vy = -sin(a) * 140, cos(a) * 240 * k
      p.life, p.size = rnd(0.5, 1), rnd(2, 4)
    end })),
    tk(0.4, K.motes({ r = 150, rate = 18, attract = { 0, 0, 380 }, buoy = 0, life = { 0.6, 1.1 }, trail = true })),
    tk(0, K.sparks({ burst = 40, speed = { 200, 500 }, col = K.P.light })),
  }
end)
Look("pillar", { 255, 210, 110 }, function(K)
  return {
    tk(0, Custom(function(view, t, slot)
      local v = EASE.out3(clamp01(t / 0.2))
      local y0 = -240
      Beam(view, slot, K.col, K.P.light, y0, y0 + (GROUND - y0) * v, 0.85 + 0.15 * X.n3(t * 3, 0, 1))
    end)),
    tk(0.2, K.flash({ y = GROUND, r = 170 })), tk(0.2, K.shock({ y = GROUND, r1 = 170, flat = 0.3 })),
    tk(0.2, dust({ y = GROUND, n = 22, col = { 150, 135, 120 } })),
    tk(0.2, K.circle({ y = GROUND, r = 80, flat = 0.3, file = "circle1", spin = 0.8, motion = function(t)
      return { draw = EASE.out3(clamp01(t / 0.5)) }
    end })),
    tk(0.3, K.motes({ at = { 0, GROUND - 10 }, r = 24, flat = 0.3, rate = 30, buoy = 220, turb = 30, life = { 1, 1.6 }, size = { 1.5, 3 }, trail = true })),
  }
end)
Look("strike", { 110, 170, 255 }, function(K)
  local list = {
    tk(0, K.bolt({ path = function() return rnd(-40, 60), -240, 0, -10 end, disp = 90, depth = 5, width = 1.4, alpha = function(t)
      if t < 0.45 then
        return sin(t * 70) > -0.2 and 1 or 0.3
      end
      return (t % 2.3) < 0.1 and 0.9 or 0
    end })),
    tk(0, K.flash({ r = 260, dur = 0.3 })), tk(0.05, K.flash({ r = 200, dur = 0.25 })),
    tk(0.1, K.core({ y = -10, r = 30, motion = I.pop(0.3, 0) })),
  }
  for i = 0, 3 do
    list[#list + 1] = tk(0.2, K.bolt({ path = function()
      local a, r = rnd(0, TAU), rnd(80, 140)
      return 0, -10, cos(a) * r, -10 + sin(a) * r
    end, disp = 30, depth = 4, width = 0.7, branch = 0.2, alpha = function(t)
      return sin(t * 9 + i * 2.1) > 0.2 and 1 or 0
    end }))
  end
  list[#list + 1] = tk(0.05, K.sparks({ at = { 0, -10 }, burst = 50, speed = { 200, 500 }, col = K.P.light, grav = 200 }))
  list[#list + 1] = tk(0.4, K.sparks({ at = { 0, -10 }, rate = pulseRate(200, 2.3, 0.06, 0), speed = { 100, 300 }, col = K.P.light }))
  return list
end)
Look("crystals", { 170, 110, 255 }, function(K)
  local list = {}
  local spots = { { -60, -14, 0.7 }, { -28, -6, 0.95 }, { 0, 2, 1.3 }, { 32, 10, 0.9 }, { 62, 18, 0.65 } }
  for i, s in ipairs(spots) do
    list[#list + 1] = tk((i - 1) * 0.08, Obj("crystal", A_(M.at(s[1], GROUND - 20, s[2]), function() return { s = s[3] } end, I.ignite(0.3)), { tint = mix(K.col, W3, 0.25) }))
    list[#list + 1] = tk((i - 1) * 0.08, shardSys(K.col, { y = GROUND - 20, x = s[1], dir = -math.pi / 2, spread = 1.1, n = 8, grav = 500 }))
  end
  list[#list + 1] = tk(0, dust({ y = GROUND - 10, n = 20, col = { 110, 100, 120 } }))
  list[#list + 1] = tk(0.5, glints(K.col, { y = GROUND - 90, w = 70, h = 70, rate = 6 }))
  list[#list + 1] = tk(0.4, K.mist({ at = { 0, GROUND - 40 }, rate = 5, r = 40, speed = { 5, 20 }, life = { 2, 3 }, size = { 40, 70 } }))
  return list
end)
Look("wings", { 255, 215, 130 }, function(K)
  local list = { tk(0, K.flash({ x = 60, y = -40, r = 200, dur = 0.5, a = 0.7 })) }
  for i = 0, 8 do
    list[#list + 1] = tk(i * 0.035, Obj("feather", A_(function(t)
      local k = EASE.out3(clamp01(t / 0.6))
      return { x = 70, y = -30, s = 0.8 + i * 0.03, r = -18 - k * (i * 13) + 4 * sin(t * 2.4 + i * 0.15) }
    end, I.fade(0.15)), { tint = K.col, blend = "ADD", pivotFoot = true }))
  end
  list[#list + 1] = tk(0.6, tumble("o_feather", K.col, { rate = 1.6, emit = function(p)
    p.x, p.y = rnd(-120, 40), rnd(-160, -60)
    p.vx, p.vy = rnd(-20, 10), rnd(0, 20)
    p.life, p.vr, p.flip, p.sc = rnd(2.5, 3.5), rnd(-1.5, 1.5), rnd(2, 5), rnd(0.25, 0.35)
  end }))
  list[#list + 1] = tk(0.4, K.motes({ at = { -40, -80 }, r = 90, rate = 10 }))
  return list
end)
Look("bladestorm", { 255, 140, 60 }, function(K)
  local list = {}
  for i, deg in ipairs({ -26, 0, 26 }) do
    list[#list + 1] = tk((i - 1) * 0.08, Obj("sword", A_(I.fly(-200 + (i - 1) * 160, -240, 0.5, 900 + deg), M.at(sin(deg / 57) * 40, -20, deg),
      function() return { s = 0.9 } end, I.after(0.55, M.bob(0, -6, 2 + (i - 1) * 0.3))), { col = K.col }))
    list[#list + 1] = tk(0.5 + (i - 1) * 0.08, K.sparks({ at = { sin(deg / 57) * 40, -20 }, burst = 30, speed = { 140, 360 }, col = K.P.light }))
  end
  list[#list + 1] = tk(0.55, K.shock({ y = -20, r1 = 140, w = 14 }))
  list[#list + 1] = tk(0.6, K.motes({ at = { 0, -20 }, r = 90, rate = 8 }))
  return list
end)
Look("crest", { 255, 200, 90 }, function(K)
  return {
    tk(0.5, Obj("sword", A_(M.at(0, -10, 38), I.pop(0.35, 0.6), function() return { s = 0.85 } end), { col = K.col })),
    tk(0.5, Obj("sword", A_(M.at(0, -10, -38), I.pop(0.35, 0.6), function() return { s = 0.85 } end), { col = K.col })),
    tk(0, Obj("shield", A_(I.drop(320, 0.5), M.at(0, -10)), { col = K.col })),
    tk(0.32, dust({ y = 90, n = 26, spread = 1.5, speed = 300 })),
    tk(0.32, K.sparks({ at = { 0, 86 }, burst = 50, dir = -math.pi / 2, spread = 1.3, speed = { 200, 480 } })),
    tk(0.32, K.shock({ y = 90, r1 = 190, flat = 0.3 })),
    tk(0.6, K.embers({ at = { 0, 60 }, w = 70 })),
  }
end)
Look("meteor", X.REAL_FIRE, function(K)
  local function pos(t)
    local k = clamp01(t / 0.38) ^ 1.6
    return 160 - 160 * k, -300 + 380 * k
  end
  local list = {
    tk(0, Obj("rock", function(t)
      if t >= 0.38 then
        return { a = 0 }
      end
      local x, y = pos(t)
      return { x = x, y = y, r = t * 400, s = 1.2 }
    end, {})),
    tk(0, K.fire({ at = pos, ["until"] = 0.38, rate = 420, r = 10, size = { 14, 26 }, life = { 0.25, 0.5 }, buoy = 60 })),
    tk(0, K.smoke({ at = pos, ["until"] = 0.38, rate = 50, r = 8, life = { 0.8, 1.4 }, size = { 10, 18 } })),
  }
  for _, one in ipairs(K.boom(0.38, { y = 80, r = 130, n = 100, sparks = 70 })) do
    list[#list + 1] = one
  end
  list[#list + 1] = tk(0.38, rockBits({ y = 90, n = 14 }))
  list[#list + 1] = tk(0.45, K.fire({ at = { 0, 96 }, r = 56, ry = 0.15, rate = 130, size = { 8, 20 }, buoy = 300, turb = 380 }))
  list[#list + 1] = tk(0.45, K.core({ y = 100, r = 26, motion = function() return { sy = 0.4 } end }))
  list[#list + 1] = tk(0.8, K.smoke({ at = { 0, 10 }, rate = 8, r = 30 }))
  list[#list + 1] = tk(0.6, K.embers({ at = { 0, 80 }, w = 60 }))
  return list
end)
Look("bloom", { 210, 120, 255 }, function(K)
  local list = { tk(0, K.flash({ r = 140, dur = 0.4 })) }
  for i = 0, 7 do
    list[#list + 1] = tk(i * 0.06, Obj("petal", A_(M.at(0, 0, i * 45), I.pop(0.45, 0), I.spinIn(-50, 0.6), M.pulse(0.04, 2.6, i / 8)), { tint = K.col, blend = "ADD" }))
  end
  list[#list + 1] = tk(0.1, K.core({ r = 18, motion = A_(I.pop(0.3, 0), M.pulse(0.1, 1.2)) }))
  list[#list + 1] = tk(0.5, K.motes({ r = 60, rate = 20, buoy = 70, size = { 1.5, 3 }, trail = true }))
  list[#list + 1] = tk(0.3, K.rays({ n = 10, len = 170, w = 0.06, motion = I.grow(0.8, 0) }))
  return list
end)
Look("frostnova", { 110, 190, 255 }, function(K)
  return {
    tk(0, Obj("snowflake", A_(I.spinIn(360, 0.6), I.pop(0.5, 0.1), M.spin(10)), { tint = K.col, blend = "ADD" })),
    tk(0.15, shardSys(K.col, { n = 26, speed = { 250, 520 }, grav = 60 })),
    tk(0.15, K.mist({ burst = 30, r = 20, speed = { 120, 320 }, col = mix(K.col, W3, 0.6), blend = "BLEND", size = { 30, 50 } })),
    tk(0.15, K.shock({ r1 = 200, w = 22 })), tk(0.12, K.flash({ r = 200, dur = 0.35, a = 0.7 })),
    tk(0.5, glints(K.col, { w = 110, h = 110, rate = 7 })),
    tk(0.6, K.mist({ rate = 4, r = 50, speed = { 3, 12 }, life = { 2.5, 3.5 }, size = { 50, 80 } })),
  }
end)
Look("shadowsmoke", { 150, 60, 230 }, function(K)
  return {
    tk(0, K.smoke({ burst = 40, rate = 14, r = 30, speed = { 30, 140 }, tint = mix(K.P.dark, { 10, 6, 14 }, 0.5), up = 0, life = { 1.6, 2.6 }, size = { 30, 50 } })),
    tk(0, K.mist({ burst = 20, rate = 4, r = 20, speed = { 20, 90 }, col = K.P.deep, size = { 30, 54 }, life = { 1.2, 2 } })),
    tk(0.5, Obj("eye", A_(function(t) return { sy = max(0.03, EASE.out3(clamp01(t / 0.5))), s = 0.95 } end, I.fade(0.2)), { tint = K.col })),
    tk(0.8, K.motes({ r = 150, rate = 20, attract = { 0, 0, 300 }, swirl = { 0, 0, 160 }, buoy = 0, life = { 0.8, 1.4 }, size = { 1.5, 3 }, trail = true })),
  }
end)
Look("totem", { 90, 210, 120 }, function(K)
  return {
    tk(0, Obj("totem", A_(I.wipe("up", 0.45), I.fly(0, 120, 0.45), M.at(0, GROUND - 128 + 14)), { col = K.col })),
    tk(0, dust({ y = GROUND, n = 30, spread = 1.6, speed = 320, col = { 110, 90, 70 } })),
    tk(0, rockBits({ y = GROUND, n = 18 })),
    tk(0.5, K.motes({ at = { 0, 0 }, r = 70, rate = 14, buoy = 80 })),
    tk(0.5, K.sparks({ at = { 0, -60 }, rate = pulseRate(140, 1.6, 0.05), speed = { 80, 220 }, col = K.P.light, grav = 100 })),
  }
end)

-- one per proc --------------------------------------------------------------------------------------------------------
local function Proc(key, col, build, staged)
  X.FXDEFS["p_" .. key] = { id = "p_" .. key, key = key, col = col, fireCol = col, build = build, staged = staged }
end
local function sealPiece(emblem)
  return function(K)
    local list = {
      tk(0, K.circle({ y = GROUND, r = 120, flat = 0.3, file = "circle1", spin = 0.3, motion = function(t) return { draw = EASE.out3(clamp01(t / 0.6)) } end }), 1),
      tk(0, K.motes({ at = { 0, GROUND }, ring = 110, flat = 0.3, rate = 16, buoy = 120, life = { 0.8, 1.2 }, size = { 1.5, 2.6 }, trail = true }), 1),
      tk(0, K.circle({ y = -30, r = 86, file = "circle2", spin = -0.4, motion = function(t) return { draw = EASE.out3(clamp01(t / 0.5)) } end }), 2),
      tk(0, K.flash({ y = -30, r = 120, dur = 0.3, a = 0.6 }), 2),
    }
    for _, one in ipairs(emblem(K)) do
      list[#list + 1] = one
    end
    list[#list + 1] = tk(0.28, K.flash({ y = -30, r = 240, dur = 0.45 }), 3)
    list[#list + 1] = tk(0.28, K.shock({ y = -30, r1 = 220, w = 24 }), 3)
    list[#list + 1] = tk(0.28, K.sparks({ at = { 0, -30 }, burst = 60, speed = { 200, 520 }, col = K.P.light }), 3)
    list[#list + 1] = tk(0.28, K.rays({ y = -30, n = 14, len = 200, motion = I.grow(0.6, 0) }), 3)
    list[#list + 1] = tk(0.5, K.embers({ at = { 0, 40 }, w = 80, col = K.P.light }), 3)
    return list
  end
end
local function sealObj(name, scale, o)
  return function(K)
    local opts = o or {}
    opts.col = opts.col or K.col
    return { tk(0, Obj(name, A_(M.at(0, -30), function() return { s = scale or 1 } end, I.slam(0.28, 2.8), I.after(0.4, M.pulse(0.03, 1.4))), opts), 3) }
  end
end

Proc("overpower", { 255, 110, 40 }, function(K)
  return {
    tk(0, Obj("sword", A_(I.dart(-200, -40, 0.28, -120), M.at(-6, 0, 32), I.after(0.28, I.quiver(3, 0.6, 14))), { col = K.col })),
    tk(0, Obj("sword", A_(I.dart(200, -40, 0.28, 120), M.at(6, 0, -32), I.after(0.28, I.quiver(3, 0.6, 14))), { col = K.col })),
    tk(0.28, K.flash({ y = -50, r = 180, dur = 0.3 })),
    tk(0.28, K.sparks({ at = { 0, -50 }, burst = 140, speed = { 220, 640 }, life = { 0.4, 1.1 } })),
    tk(0.28, K.shock({ y = -50, r1 = 120, w = 12 })),
    tk(0.9, K.sparks({ at = { 0, -50 }, rate = pulseRate(260, 1.7, 0.08), speed = { 140, 380 } })),
    tk(0.5, K.embers({ at = { 0, -20 }, w = 50 })),
  }
end)
Proc("revenge", { 255, 130, 50 }, function(K)
  return {
    tk(0.45, Obj("sword", A_(M.at(10, -10, 50), I.fly(-40, 40, 0.2), function(t)
      local u = (t % 1.3) / 1.3
      local k = u < 0.1 and u / 0.1 or (u < 0.25 and 1 or max(0, 1 - (u - 0.25) / 0.4))
      return { x = 34 * k, y = -28 * k, s = 0.95 }
    end), { col = K.col })),
    tk(0, Obj("shield_red", A_(I.drop(320, 0.45), M.at(-20, 10), function() return { s = 0.9 } end), { col = K.col })),
    tk(0.28, dust({ y = 100, x = -20, n = 22, speed = 280 })), tk(0.28, K.shock({ y = 100, x = -20, r1 = 160, flat = 0.3 })),
    tk(0.45, K.sparks({ at = { 90, -90 }, rate = pulseRate(400, 1.3, 0.06, 0.1), speed = { 120, 360 }, dir = -0.7, spread = 0.9 })),
  }
end)
Proc("execute", { 220, 30, 40 }, function(K)
  return {
    tk(0.22, Custom(function(view, t, slot)
      local f = max(0, 1 - t / 1.1)
      if f <= 0 then
        return
      end
      local k = clamp01(t / 0.12)
      local r, g, b = C1(K.P.light)
      X.Sprite(view, slot, "slash", "ADD", -35, -19, 302, 302, 28.6 - (1 - k) * 40, r, g, b, f * k)
    end)),
    tk(0, Obj("axe", A_(I.dart(60, -340, 0.22, -70), M.at(20, -10, 10), I.after(0.22, I.quiver(6, 0.7, 6)), I.after(0.9, M.swing(2, 2.4))), { col = K.col })),
    tk(0.22, K.flash({ r = 220, dur = 0.35 })),
    tk(0.22, drops({ 180, 10, 20 }, { burst = 30, grav = 600, emit = function(p)
      local a, sp = -math.pi / 2 + rnd(-1.3, 1.3), rnd(160, 420)
      p.x, p.y = -20, -40
      p.vx, p.vy = cos(a) * sp, sin(a) * sp
      p.life, p.size = rnd(0.6, 1.1), rnd(2, 4)
    end })),
    tk(0.22, K.sparks({ at = { -20, -40 }, burst = 50, col = K.col })),
    tk(0.6, K.embers({ at = { 0, 40 }, w = 70, col = K.col })),
  }
end)
Proc("victory_rush", { 255, 196, 70 }, function(K)
  local list = {}
  for i = 0, 11 do
    local side, k = i < 6 and -1 or 1, i % 6
    local a = (90 + side * (30 + k * 24)) * math.pi / 180
    list[#list + 1] = tk(k * 0.06, Obj("leaf_gold", A_(M.at(cos(a) * 80, -20 + sin(a) * 80, a * 180 / math.pi + (side < 0 and 180 or 0)), function() return { s = 0.9 } end, I.pop(0.3, 0)), {}))
  end
  list[#list + 1] = tk(0.4, Obj("sword", A_(I.fly(0, 160, 0.45), M.at(0, -30), I.after(0.5, M.bob(0, -8, 2.2))), { col = K.col }))
  list[#list + 1] = tk(0.4, K.flash({ y = -40, r = 200 }))
  list[#list + 1] = tk(0.45, K.rays({ y = -40, n = 14, len = 200, motion = I.grow(0.7, 0) }))
  list[#list + 1] = tk(0.6, K.motes({ at = { 0, 0 }, r = 90, rate = 16, size = { 2, 4 } }))
  return list
end)
Proc("riposte", { 130, 175, 255 }, function(K)
  return {
    tk(0, Obj("dagger", A_(I.fly(-200, -160, 0.5, 1080), M.at(0, -20), function() return { s = 1.5 } end, I.after(0.5, M.bob(0, -6, 1.8))), { col = K.col })),
    tk(0.45, K.flash({ y = -90, r = 130, dur = 0.25 })),
    tk(0.45, K.sparks({ at = { 0, -90 }, burst = 50, speed = { 200, 520 }, col = K.P.light, grav = 120 })),
    tk(0.45, Custom(function(view, t, slot)
      local f = max(0, 1 - t / 0.35)
      if f <= 0 then
        return
      end
      local s = 30 + t * 120
      X.Line(view, slot, "color", "ADD", -s, -90, s, -90, 2, 1, 1, 1, f)
      X.Line(view, slot, "color", "ADD", 0, -90 - s * 1.4, 0, -90 + s * 1.4, 2, 1, 1, 1, f)
    end)),
    tk(0.7, glints(K.col, { y = -40, w = 30, h = 80, rate = 3 })),
  }
end)
Proc("counterattack", { 240, 160, 60 }, function(K)
  return {
    tk(0, Obj("spear", A_(I.dart(200, -260, 0.22), M.at(0, 30, -28), I.after(0.22, I.quiver(8, 1, 7))), { col = K.col })),
    tk(0.22, dust({ y = GROUND - 20, n = 24, speed = 280, col = { 140, 120, 90 } })), tk(0.22, rockBits({ y = GROUND - 20, n = 10 })),
    tk(0.22, K.shock({ y = GROUND - 20, r1 = 140, flat = 0.3 })),
    tk(0.6, K.embers({ at = { -40, -40 }, w = 50 })),
  }
end)
Proc("mongoose_bite", { 120, 220, 70 }, function(K)
  local function snap(sd)
    return function(t)
      local u = (t % 1.1) / 1.1
      local k = u < 0.12 and u / 0.12 or (u < 0.3 and 1 or max(0, 1 - (u - 0.3) / 0.4))
      return { y = sd * (40 - 32 * k) }
    end
  end
  return {
    tk(0, Obj("fang", A_(I.fly(-120, -200, 0.3), M.at(-16, -40, 8), function() return { s = 1.5 } end, snap(-1)), {})),
    tk(0, Obj("fang", A_(I.fly(-120, 200, 0.3), M.at(16, 20, 188), function() return { s = 1.5 } end, snap(1)), {})),
    tk(0.3, drops({ 110, 230, 60 }, { burst = 40, rate = pulseRate(60, 1.1, 0.1, 0.8), grav = 520, emit = function(p)
      local a, sp = rnd(0, TAU), rnd(120, 360)
      p.x, p.y = 0, -10
      p.vx, p.vy = cos(a) * sp, sin(a) * sp - 100
      p.life, p.size = rnd(0.6, 1.1), rnd(2, 4.5)
    end })),
    tk(0.3, K.mist({ at = { 0, -10 }, burst = 14, rate = 3, r = 10, speed = { 40, 120 }, col = { 80, 180, 50 }, size = { 24, 40 } })),
    tk(0.6, drops({ 110, 230, 60 }, { rate = 3, grav = 400, emit = function(p)
      p.x, p.y, p.vx, p.vy = rnd(-20, 20), 40, 0, 0
      p.life, p.size = 1, rnd(2.5, 4)
    end })),
  }
end)
Proc("hammer_of_wrath", { 255, 205, 90 }, function(K)
  return {
    tk(0, Custom(function(view, t, slot)
      local v = EASE.out3(clamp01(t / 0.18))
      Beam(view, slot, K.col, K.P.light, -240, -240 + 380 * v, max(0.2, 1 - t / 1.2))
    end)),
    tk(0.05, Obj("hammer", A_(I.drop(360, 0.5), M.at(0, 10, 180)), { col = K.col })),
    tk(0.3, K.flash({ y = 120, r = 260, dur = 0.45 })), tk(0.3, K.shock({ y = 130, r1 = 220, flat = 0.3, w = 24 })),
    tk(0.3, K.sparks({ at = { 0, 120 }, burst = 80, dir = -math.pi / 2, spread = 1.4, speed = { 220, 560 }, col = K.P.light })),
    tk(0.4, K.rays({ y = 0, n = 16, len = 220, spin = 0.2, motion = I.grow(0.6, 0) })),
    tk(0.6, K.motes({ at = { 0, 40 }, r = 100, rate = 14 })),
  }
end)
Proc("echo_of_command", { 255, 160, 50 }, sealPiece(sealObj("crown", 1.1)), true)
Proc("echo_of_righteousness", { 255, 215, 110 }, sealPiece(sealObj("sword", 0.9)), true)
Proc("echo_of_justice", { 110, 160, 255 }, sealPiece(sealObj("scales", 1.1)), true)
Proc("echo_of_fury", { 255, 80, 40 }, sealPiece(function(K)
  return { tk(0, K.fire({ at = { 0, 10 }, r = 28, rate = 170, size = { 9, 22 }, life = { 0.5, 1.05 }, buoy = 320, turb = 380 }), 3),
    tk(0, K.core({ y = -10, r = 18, motion = I.pop(0.3, 0) }), 3) }
end), true)
Proc("echo_of_light", { 255, 230, 110 }, sealPiece(function(K)
  return { tk(0, K.core({ y = -30, r = 30, motion = A_(I.slam(0.28, 2.6), I.after(0.4, M.pulse(0.06, 1.4))) }), 3),
    tk(0.2, K.rays({ y = -30, n = 20, len = 160, spin = 0.35, w = 0.05 }), 3) }
end), true)
Proc("echo_of_wisdom", { 90, 180, 255 }, sealPiece(function(K)
  local list = sealObj("book", 1)(K)
  list[#list + 1] = tk(0.5, K.motes({ at = { 0, -40 }, r = 40, rate = 12, buoy = 90, size = { 1.5, 3 }, trail = true }), 3)
  return list
end), true)
Proc("shadow_trance", { 150, 60, 230 }, function(K)
  return {
    tk(0, K.smoke({ burst = 30, rate = 6, r = 30, speed = { 30, 120 }, tint = { 30, 14, 40 }, up = 10, size = { 30, 50 } })),
    tk(0.15, Obj("skull", A_(I.fade(0.4), I.grow(0.5, 0.75), M.pulse(0.02, 1.6)), { col = K.col })),
    tk(0.5, K.fire({ col = { 90, 230, 50 }, at = { 0, -66 }, r = 34, ry = 0.3, rate = 150, size = { 9, 22 }, buoy = 320, turb = 380 })),
    tk(0.5, K.flash({ y = -60, r = 120, col = { 110, 255, 70 }, dur = 0.3 })),
    tk(0.8, X.Sys({ ramp = R.glow({ 150, 255, 130 }), rate = 30, max = 90, full = true, trail = true, emit = function(p, t)
      local a = t * 2.4 + floor(rnd(0, 3)) * TAU / 3
      p.x, p.y = cos(a) * 80, sin(a) * 30 + 10
      p.vx, p.vy = -sin(a) * 190, cos(a) * 70
      p.life, p.size = 0.25, 3
    end })),
  }
end)
Proc("clearcasting_mage", { 110, 140, 255 }, function(K)
  local list = {
    tk(0, K.motes({ r = 160, burst = 50, rate = 0, attract = { 0, -20, 1400 }, buoy = 0, drag = 2, turb = 0, life = { 0.45, 0.6 }, size = { 2, 3.5 }, trail = true })),
    tk(0.4, K.flash({ y = -20, r = 160 })),
    tk(0.4, K.core({ y = -20, r = 20, motion = A_(I.pop(0.3, 0), M.pulse(0.06, 0.9)) })),
    tk(0.45, Custom(function(view, t, slot)
      local k = EASE.back(clamp01(t / 0.35))
      local r, g, b = C1(K.P.light)
      for _, ring in ipairs({ { 28.6, 1.2 }, { -34.4, -0.9 } }) do
        X.Sprite(view, slot, "dashring", "ADD", 0, -20, 186 * k, 186 * k, ring[1] + sin(t * ring[2]) * 4, r, g, b, 0.9)
      end
    end)),
  }
  for i = 0, 1 do
    list[#list + 1] = tk(0.5, K.bolt({ path = function()
      local a, r = rnd(0, TAU), rnd(30, 60)
      return 0, -20, cos(a) * r, -20 + sin(a) * r
    end, disp = 20, depth = 4, width = 0.5, branch = 0.1, alpha = function(t) return sin(t * 11 + i * 3) > 0.5 and 1 or 0 end }))
  end
  list[#list + 1] = tk(0.5, glints(K.col, { y = -20, w = 90, h = 50, rate = 4 }))
  return list
end)
Proc("clearcasting_druid", { 90, 210, 110 }, function(K)
  local list = {
    tk(0, Obj("sapling", A_(I.wipe("up", 0.6), M.at(0, GROUND - 40), I.after(0.6, M.swing(2, 3))), {})),
    tk(0, dust({ y = GROUND, n = 14, col = { 100, 80, 55 }, speed = 160 })),
  }
  for i, s in ipairs({ { 52, 46, 50 }, { -48, 10, -40 }, { 30, -34, 30 }, { 4, -4, 10 }, { -30, 30, -60 }, { 44, 20, 70 }, { -40, -2, -20 }, { 22, -40, -10 } }) do
    list[#list + 1] = tk(0.4 + (i - 1) * 0.07, Obj("leaf", A_(M.at(s[1], s[2], s[3]), function() return { s = 0.7 } end, I.pop(0.3, 0), M.swing(6, 2.2, (i - 1) * 0.2)), {}))
  end
  list[#list + 1] = tk(0.8, tumble("o_leaf", W3, { rate = 1.4, drag = 1.4, turb = 80, emit = function(p)
    p.x, p.y = rnd(-60, 60), rnd(-60, 20)
    p.vx, p.vy = rnd(-20, 20), 10
    p.life, p.vr, p.flip, p.sc = rnd(2.4, 3.4), rnd(-2, 2), rnd(2, 5), rnd(0.5, 0.7)
  end }))
  list[#list + 1] = tk(0.6, K.motes({ at = { 0, -60 }, r = 110, rate = 12, col = { 255, 240, 180 } }))
  return list
end)
Proc("clearcasting_shaman", { 60, 190, 250 }, function(K)
  return {
    tk(0, Obj("drop", function(t)
      if t < 0.32 then
        return { y = -260 + 260 * (t / 0.32) ^ 2, sy = 1.2 }
      end
      return A_(M.at(0, -40), I.pop(0.45, 0.2), M.bob(0, -10, 2))(t - 0.32)
    end, {})),
    tk(0.32, drops(mix(K.col, W3, 0.3), { burst = 46, grav = 600, drag = 0.3, emit = function(p)
      local a, sp = -math.pi / 2 + rnd(-1.3, 1.3), rnd(150, 420)
      p.x, p.y = rnd(-10, 10), 0
      p.vx, p.vy = cos(a) * sp, sin(a) * sp
      p.life, p.size = rnd(0.6, 1), rnd(2, 4)
    end })),
    tk(0.32, K.shock({ y = 40, r1 = 180, flat = 0.28, w = 10 })), tk(0.5, K.shock({ y = 40, r1 = 150, flat = 0.28, w = 8 })),
    tk(0.9, Custom(function(view, t, slot)
      local r, g, b = C1(K.P.light)
      for i = 0, 2 do
        local u = ((t / 1.6) + i / 3) % 1
        local rad = 20 + 140 * u
        X.Sprite(view, slot, "ring", "ADD", 0, 40, rad * 2 / 0.9, rad * 2 / 0.9 * 0.28, 0, r, g, b, (1 - u) * 0.6)
      end
    end)),
    tk(0.32, K.mist({ at = { 0, 20 }, burst = 16, rate = 3, r = 10, speed = { 50, 160 }, size = { 24, 40 } })),
  }
end)
Proc("missile_barrage", { 210, 100, 255 }, function(K)
  local function head(i, t)
    local ti = t - i * 0.12
    if ti < 0 then
      return nil
    end
    local k, a = EASE.out3(clamp01(ti / 0.45)), (ti / 1.5 + i / 3) * TAU
    return cos(a) * 110 * k - 300 * (1 - k), sin(a * 2) * 70 * k - 20 - 60 * (1 - k)
  end
  local list = {
    tk(0, X.Sys({ ramp = R.glow(K.col), rate = 240, max = 200, trail = true, emit = function(p, t)
      local x, y = head(random(0, 2), t)
      if not x then
        p.life = 0.001
        return
      end
      p.x, p.y = x + rnd(-3, 3), y + rnd(-3, 3)
      p.life, p.size = 0.35, 6
    end })),
  }
  for i = 0, 2 do
    list[#list + 1] = tk(0, K.core({ r = 11, motion = function(t)
      local x, y = head(i, t)
      if not x then
        return { a = 0 }
      end
      return { x = x, y = y }
    end }))
  end
  list[#list + 1] = tk(0.45, K.flash({ y = -20, r = 140, dur = 0.3, a = 0.6 }))
  list[#list + 1] = tk(0.5, glints(K.col, { y = -20, w = 90, h = 60, rate = 3 }))
  return list
end)
Proc("heating_up", X.REAL_FIRE, function(K)
  local list = {
    tk(0, K.core({ y = 0, r = 8, motion = I.pop(0.3, 0) }), 1),
    tk(0, K.sparks({ at = { 0, 0 }, burst = 20, rate = 6, speed = { 60, 200 } }), 1),
    tk(0, K.fire({ at = { 0, 30 }, r = 30, ry = 0.3, rate = 160, size = { 12, 24 }, life = { 0.45, 0.9 } }), 2),
    tk(0, K.embers({ at = { 0, 0 }, w = 30 }), 2),
  }
  for _, one in ipairs(K.boom(0, { r = 120, st = 3 })) do
    list[#list + 1] = one
  end
  list[#list + 1] = tk(0.1, K.fire({ r = 30, rate = 170, size = { 9, 22 }, life = { 0.5, 1.05 }, buoy = 300, turb = 380 }), 3)
  list[#list + 1] = tk(0.1, K.fire({ at = function(t) return cos(t * 3.2) * 92, sin(t * 3.2) * 34 end, r = 8, rate = 70, size = { 7, 15 }, life = { 0.3, 0.6 } }), 3)
  list[#list + 1] = tk(0.1, K.core({ r = 12, motion = I.pop(0.35, 0.2) }), 3)
  list[#list + 1] = tk(0.3, K.smoke({ at = { 0, -90 }, rate = 8, r = 20 }), 3)
  return list
end, true)
-- Arcane Blast (2026-12-20, the user's "burst in animation and moving animation"): four stages, one per stack (staged =
-- 4). Each stack pops a charge in that circles the orb (the orb grows with them); at four the orb bursts: flash,
-- shock ring, sparks, rays, then the four charges keep circling in a swirl of motes.
Proc("arcane_blast", { 255, 70, 200 }, function(K)
  local function charge(i)
    return K.core({ r = 7, motion = function(t)
      local a = (t / 1.8 + i / 4) * TAU
      local k = clamp01(t / 0.3)
      return { x = cos(a) * 78, y = sin(a) * 30 - 20, s = 0.3 + 0.7 * EASE.back(k), a = clamp01(t / 0.12) }
    end })
  end
  local list = {}
  for i = 0, 3 do
    local st = i + 1
    list[#list + 1] = tk(0, charge(i), st)
    list[#list + 1] = tk(0, K.core({ y = -20, r = 8 + 3 * i, motion = I.pop(0.3, 0.2) }), st) -- the orb grows
    list[#list + 1] = tk(0, K.sparks({ at = { 0, -20 }, burst = 10 + 4 * i, speed = { 80, 220 }, col = K.P.light, grav = 40 }), st)
  end
  list[#list + 1] = tk(0, K.motes({ at = { 0, -20 }, ring = 70, flat = 0.4, rate = 6, buoy = 30, swirl = { 0, -20, 160 }, size = { 1.6, 3 } }), 1)
  list[#list + 1] = tk(0, K.mist({ at = { 0, -20 }, burst = 6, rate = 1, r = 8, speed = { 30, 90 }, size = { 20, 32 } }), 2)
  list[#list + 1] = tk(0, glints(K.col, { y = -20, w = 80, h = 50, rate = 2 }), 3)
  -- four: the burst
  list[#list + 1] = tk(0, K.flash({ y = -20, r = 260, dur = 0.45 }), 4)
  list[#list + 1] = tk(0, K.shock({ y = -20, r1 = 230, w = 24 }), 4)
  list[#list + 1] = tk(0.12, K.shock({ y = -20, r1 = 170, w = 14 }), 4)
  list[#list + 1] = tk(0, K.sparks({ at = { 0, -20 }, burst = 70, speed = { 220, 560 }, col = K.P.light, grav = 60 }), 4)
  list[#list + 1] = tk(0, K.rays({ y = -20, n = 12, len = 190, motion = I.grow(0.5, 0) }), 4)
  list[#list + 1] = tk(0.05, K.core({ y = -20, r = 16, motion = I.pop(0.4, 1.8) }), 4)
  list[#list + 1] = tk(0.3, K.motes({ at = { 0, -20 }, ring = 90, flat = 0.4, rate = 18, buoy = 40, swirl = { 0, -20, 260 }, trail = true, size = { 2, 3.6 } }), 4)
  return list
end, 4)
