local addonName, ns = ...

-- Realistic cast bar looks (2026-12-13, the gallery https://claude.ai/artifact/CS8zAcdnuA9wXFwiNxkpsN): what each one
-- does over the bar, ported from tools/bars-gallery/cast.js (keep the two close). Their fills, frames and names are
-- in Styles.lua (group "real", field `real` = a key of CB.REAL); FX.lua runs them. Shared byte for byte by Codex
-- and Tylesser - Spellweave.
-- A look: sys(S) -> particle systems (o.layer "back" = behind the bar, else in front), init(S) (a new cast),
-- tick(S, dt, t), fill(view, S, t) (drawn inside the fill, clipped to it), over(view, S, t) (on the frame),
-- top(view, S, t) (over the particles), finish(S, t), fail(S, t).
-- S: B (the bar in units: x0 = 0, x1, y0 = 0, y1 = 22, h, yc, ex = the fill's moving end, on = casting), st ("cast",
-- "done", "fail"), st0, data (the look's own, new each cast), sys, fxl (one-shot effects), frame (the frame's kind).

local CB = ns.castbars
local RL = ns.barsreal
local rnd, clamp01, TAU, mix, W3, EASE, H = RL.rnd, RL.clamp01, RL.TAU, RL.mix, RL.W3, RL.EASE, RL.H
local R, Sys = RL.R, RL.Sys
local sin, cos, sqrt, floor, min, max, random = math.sin, math.cos, math.sqrt, math.floor, math.min, math.max, math.random
local PI = math.pi

local LOOKS = {}
CB.REAL = LOOKS
CB.FRAME_T = { iron = 4, gold = 3.5, brass = 3.5, silver = 2.6, stone = 5, wood = 4.5, none = 1.2 }

local function span(B)
  return max(0, B.ex - B.x0)
end
local function C1(c)
  return c[1] / 255, c[2] / 255, c[3] / 255
end
local function Thick(S)
  return CB.FRAME_T[S.frame] or 3
end

-- Particle presets (the gallery's P).
local P = {}
function P.flames(B, o)
  o = o or {}
  return Sys({ max = 260, ramp = R.fire(o.col), stretch = o.stretch or 1.4,
    rate = function()
      return B.on and span(B) * (o.density or 0.6) or 0
    end,
    emit = function(p)
      local u = sqrt(random())
      p.x, p.y = B.x0 + 2 + (span(B) - 2) * u, B.y0 + rnd(0, 4)
      p.vx, p.vy = rnd(-5, 5), -rnd(16, 38) * (o.lift or 1)
      p.life = rnd(0.28, 0.55) * (o.life or 1)
      p.size = rnd(2.4, 4.6) * (o.size or 1) * (0.55 + 0.45 * u)
    end,
    buoy = 70, turb = 150, turbScale = 0.07, turbSpeed = 2.4, drag = 1.2,
    size = function(k, p)
      return p.size * (1 - k * 0.6)
    end })
end
function P.edgeFlames(B, o)
  o = o or {}
  return Sys({ max = 120, ramp = R.fire(o.col), stretch = o.stretch or 1.45,
    rate = function()
      return B.on and (o.rate or 80) or 0
    end,
    emit = function(p)
      p.x, p.y = B.ex - rnd(0, 8), B.yc + rnd(-7, 5)
      p.vx, p.vy = rnd(-10, 8), -rnd(34, 66) * (o.lift or 1)
      p.life = rnd(0.32, 0.6) * (o.life or 1)
      p.size = rnd(4.5, 8.5) * (o.size or 1)
    end,
    buoy = 80, turb = 170, turbScale = 0.06, turbSpeed = 2.6, drag = 1.1,
    size = function(k, p)
      return p.size * (1 - k * 0.55)
    end })
end
function P.embers(B, o)
  o = o or {}
  return Sys({ max = 90, streak = true, ramp = R.spark(o.col), width = o.width or 1.25, len = 0.03,
    rate = function()
      return B.on and (o.rate or 14) or 0
    end,
    emit = function(p)
      p.x, p.y = B.ex - rnd(0, 10), B.yc + rnd(-6, 4)
      p.vx, p.vy = rnd(-25, 35), -rnd(50, 120)
      p.life = rnd(0.6, 1.3)
    end,
    buoy = 30, turb = 280, turbScale = 0.05, turbSpeed = 1.5, drag = 0.6 })
end
function P.smoke(B, o)
  o = o or {}
  return Sys({ max = 60, blend = "BLEND", puffs = true, ramp = o.ramp or R.smoke(o.tint), layer = "back",
    rate = function()
      return B.on and (o.rate or 9) or 0
    end,
    emit = function(p)
      p.x, p.y = B.ex - rnd(0, 16), B.y0 - rnd(8, 16)
      p.vx, p.vy = rnd(-8, 4), -rnd(12, 24)
      p.life, p.size = rnd(1.2, 2), rnd(5, 8)
    end,
    turb = 40, turbScale = 0.03, drag = 0.4,
    size = function(k, p)
      return p.size * (0.7 + k * 1.8)
    end })
end
function P.motes(B, col, o)
  o = o or {}
  return Sys({ max = 70, ramp = R.glow(col),
    rate = function()
      return B.on and span(B) * (o.density or 0.04) or 0
    end,
    emit = function(p)
      p.x, p.y = rnd(B.x0, max(B.x0 + 1, B.ex)), B.y0 + rnd(-2, 4)
      p.vx, p.vy = rnd(-4, 4), -rnd(8, 22) * (o.lift or 1)
      p.life, p.size = rnd(1, 1.9), rnd(1.4, 3) * (o.size or 1)
    end,
    turb = 40, turbScale = 0.04, drag = 0.3 })
end
-- a system that only bursts (finish / interrupt)
function P.burst(o)
  o.max = o.max or 120
  return Sys(o)
end

-- Small drawings ---------------------------------------------------------------------------------------------------

local function EdgeGlow(view, sub, B, col, radius, a)
  a = a or 1
  local s = radius * 4.8
  local c = mix(col, W3, 0.35)
  RL.Sprite(view, sub, "glow", "ADD", B.ex, B.yc, s, s, 0, c[1] / 255, c[2] / 255, c[3] / 255, 0.9 * a)
  RL.Sprite(view, sub, "glow", "ADD", B.ex, B.yc, s * 0.35, s * 0.35, 0, 1, 1, 1, 0.8 * a)
end
local function Ribbons(view, sub, B, t, col, n, amp, speed, freq)
  n, amp, speed, freq = n or 2, amp or 0.3, speed or 6, freq or 0.055
  local lc = mix(col, W3, 0.4)
  local cr, cg, cb = C1(col)
  for r = 0, n - 1 do
    local px, py
    for X = B.x0, B.ex, 4 do
      local env = min(1, (B.ex - X) / 18 + 0.25)
      local y = B.yc + sin(X * freq - t * speed + r * 2.4) * B.h * amp * env
      if px then
        RL.Line(view, sub, px, py, X, y, 4.5, cr, cg, cb, 0.14)
        RL.Line(view, sub, px, py, X, y, 1.8, lc[1] / 255, lc[2] / 255, lc[3] / 255, 0.5)
        RL.Line(view, sub, px, py, X, y, 0.8, 1, 1, 1, 0.8)
      end
      px, py = X, y
    end
  end
end
CB.RealRibbons = Ribbons
local function Rune(view, sub, x, y, size, g, col, a)
  RL.Sprite(view, sub, "rune" .. (g % 6), "ADD", x, y, size, size, 0, col[1] / 255, col[2] / 255, col[3] / 255, a)
end
local function SprP(file, fade)
  return function(view, p, k, sub)
    local col = p.col or W3
    local a = fade == false and 1 or min(1, (1 - k) * 2.5)
    RL.Sprite(view, sub, p.file or file, "BLEND", p.x, p.y, p.w or p.size, p.h or p.size, math.deg(p.rot), col[1] / 255, col[2] / 255, col[3] / 255, a)
  end
end

-- The looks -----------------------------------------------------------------------------------------------------

LOOKS.wildfire = {
  sys = function(S)
    local B = S.B
    return { P.smoke(B), P.flames(B), P.edgeFlames(B), P.embers(B),
      P.burst({ streak = true, ramp = R.spark(), width = 1.25, len = 0.03, buoy = 30, turb = 200, turbScale = 0.05, drag = 0.6 }),
      P.burst({ ramp = R.smoke({ 50, 46, 50 }), blend = "BLEND", puffs = true, turb = 40, drag = 0.8,
        size = function(k, p)
          return p.size * (0.6 + k * 1.6)
        end }) }
  end,
  finish = function(S)
    local B = S.B
    S.sys[5]:spawn(40, function(p)
      p.x, p.y = B.ex - rnd(0, 20), B.yc
      local a, v = rnd(-PI * 0.95, -PI * 0.05), rnd(60, 170)
      p.vx, p.vy, p.life = cos(a) * v, sin(a) * v, rnd(0.5, 1.1)
    end)
  end,
  fail = function(S)
    local B = S.B
    S.sys[6]:spawn(24, function(p)
      p.x, p.y = rnd(B.x0, max(B.x0 + 1, B.ex)), B.y0 - rnd(0, 6)
      p.vx, p.vy, p.life, p.size = rnd(-6, 6), -rnd(10, 26), rnd(0.9, 1.6), rnd(5, 9)
    end)
  end,
}

LOOKS.felpyre = {
  sys = function(S)
    local B = S.B
    local fel = { 110, 255, 60 }
    return { P.smoke(B, { ramp = R.smoke({ 16, 34, 12 }, { 40, 60, 36 }, 0.5) }),
      P.flames(B, { col = fel, lift = 1.25, stretch = 1.8, life = 1.15 }),
      P.edgeFlames(B, { col = fel, stretch = 1.9, lift = 1.3, size = 1.1 }),
      P.embers(B, { col = { 140, 255, 80 } }),
      P.burst({ ramp = R.fire(fel), stretch = 1.6, buoy = 90, turb = 150, turbScale = 0.06, drag = 0.8,
        size = function(k, p)
          return p.size * (1 - k * 0.5)
        end }) }
  end,
  finish = function(S)
    local B = S.B
    S.sys[5]:spawn(60, function(p)
      p.x, p.y = B.ex + rnd(-16, 6), B.yc + rnd(-6, 6)
      p.vx, p.vy, p.life, p.size = rnd(-20, 20), -rnd(60, 130), rnd(0.4, 0.8), rnd(5, 10)
    end)
  end,
  fail = function(S)
    local B = S.B
    S.sys[1]:spawn(18, function(p)
      p.x, p.y = rnd(B.x0, max(B.x0 + 1, B.ex)), B.y0
      p.vx, p.vy, p.life, p.size = rnd(-5, 5), -rnd(10, 20), 1.5, 7
    end)
  end,
}

-- crystals that grow on the frame as the cast passes them, and shatter
local function Crystals(B)
  local out, X = {}, B.x0 + 5
  while X < B.x1 - 3 do
    local top = random() < 0.62
    out[#out + 1] = { x = X, top = top, h = rnd(3.5, top and 13 or 8), w = rnd(1.6, 3.2), a = rnd(-0.55, 0.55), born = -1 }
    X = X + rnd(5, 10)
  end
  return out
end
local function Shatter(S, t, grey)
  local B, T = S.B, Thick(S)
  for _, cr in ipairs(S.data.cr or {}) do
    if cr.born >= 0 and not cr.gone then
      cr.gone = true
      S.sys[3]:spawn(grey and 1 or 3, function(p)
        p.x = cr.x
        p.y = cr.top and B.y0 - T - cr.h / 2 or B.y1 + T + cr.h / 2
        p.vx, p.vy = rnd(-50, 50), grey and rnd(-10, 30) or rnd(-140, -30)
        p.vr, p.life, p.size = rnd(-12, 12), rnd(0.6, 1.1), rnd(3, 6.4)
        p.col = grey and { 170, 185, 200 } or mix({ 150, 210, 255 }, W3, rnd(0.2, 0.8))
      end)
    end
  end
end
LOOKS.frostbite = {
  init = function(S)
    S.data.cr = Crystals(S.B)
  end,
  sys = function(S)
    local B = S.B
    return { Sys({ max = 70, ramp = R.mist({ 170, 215, 255 }, 0.26),
        rate = function()
          return B.on and 18 or 0
        end,
        emit = function(p)
          p.x, p.y = B.ex - rnd(0, 20), B.yc + rnd(-10, 10)
          p.vx, p.vy, p.life, p.size = -rnd(8, 22), rnd(-8, 6), rnd(0.9, 1.6), rnd(6, 11)
        end, turb = 30,
        size = function(k, p)
          return p.size * (0.8 + k * 1.2)
        end }),
      Sys({ max = 40,
        rate = function()
          return B.on and span(B) * 0.04 or 0
        end,
        emit = function(p)
          p.x, p.y = rnd(B.x0, max(B.x0 + 1, B.ex)), rnd(B.y0 - 3, B.y1 + 3)
          p.life, p.size = rnd(0.4, 0.9), rnd(1.6, 3.2)
        end,
        drawP = function(view, p, k, sub)
          local s = sin(k * PI)
          RL.Star(view, sub, p.x, p.y, p.size * s, { 200, 235, 255 }, s)
        end }),
      P.burst({ grav = 300, drag = 0.4, drawP = SprP("shard") }) }
  end,
  over = function(view, S, t)
    local B, T = S.B, Thick(S)
    for _, cr in ipairs(S.data.cr or {}) do
      if cr.born < 0 and S.st == "cast" and B.ex >= cr.x then
        cr.born = t
      end
      if cr.born >= 0 and not cr.gone then
        local g = EASE.back(clamp01((t - cr.born) / 0.3))
        local hh = cr.h * g
        local base = cr.top and B.y0 - T + 0.5 or B.y1 + T - 0.5
        local rot = math.deg(cr.a) + (cr.top and 0 or 180)
        local d = cr.top and -1 or 1
        local cx = cr.x + sin(cr.a) * hh / 2 * (cr.top and 1 or -1)
        RL.Sprite(view, 1, "crystal", "BLEND", cx, base + d * cos(cr.a) * hh / 2, cr.w * 2.2, max(0.1, hh), rot, 0.75, 0.88, 1, 0.95)
      end
    end
  end,
  finish = function(S, t)
    Shatter(S, t)
  end,
  fail = function(S, t)
    Shatter(S, t, true)
  end,
}

LOOKS.arcane = {
  sys = function(S)
    local B = S.B
    return { Sys({ max = 60, ramp = R.glow({ 190, 120, 255 }),
        rate = function()
          return B.on and 30 or 0
        end,
        emit = function(p)
          local a, r = rnd(0, TAU), rnd(16, 26)
          p.x, p.y = B.ex + cos(a) * r, B.yc + sin(a) * r * 0.7
          p.vx, p.vy, p.life, p.size = -sin(a) * 60, cos(a) * 60, rnd(0.5, 0.9), rnd(1.6, 3)
        end, drag = 1.5 }),
      Sys({ max = 20,
        rate = function()
          return B.on and 4 or 0
        end,
        emit = function(p)
          p.x, p.y = rnd(B.x0 + 6, max(B.x0 + 7, B.ex)), B.y0 - 3
          p.vy, p.life, p.g = -rnd(12, 20), rnd(1, 1.5), random(0, 5)
        end,
        drawP = function(view, p, k, sub)
          Rune(view, sub, p.x, p.y, 6, p.g, { 220, 170, 255 }, sin(k * PI) * 0.9)
        end }),
      P.burst({ ramp = R.glow({ 200, 140, 255 }), drag = 1.2 }) }
  end,
  tick = function(S)
    local B, s = S.B, S.sys[1]
    s.o.attract, s.o.swirl = { B.ex, B.yc, 140 }, { B.ex, B.yc, 300 }
  end,
  fill = function(view, S, t)
    Ribbons(view, 2, S.B, t, { 200, 130, 255 })
  end,
  top = function(view, S, t)
    if S.st == "cast" then
      EdgeGlow(view, 5, S.B, { 190, 120, 255 }, 7 + sin(t * 9))
    end
  end,
  finish = function(S, t)
    local B = S.B
    RL.Ring(S.fxl, t, B.ex, B.yc, { 200, 140, 255 }, 46)
    S.sys[3]:spawn(36, function(p)
      local a, v = rnd(0, TAU), rnd(50, 140)
      p.x, p.y, p.vx, p.vy, p.life, p.size = B.ex, B.yc, cos(a) * v, sin(a) * v * 0.7, rnd(0.5, 1), rnd(1.5, 3)
    end)
  end,
  fail = function(S)
    local B = S.B
    S.sys[3]:spawn(14, function(p)
      p.x, p.y, p.vx, p.vy, p.life, p.size = B.ex, B.yc, rnd(-40, 40), rnd(-30, 30), 0.6, 2
    end)
  end,
}

LOOKS.umbral = {
  sys = function(S)
    local B = S.B
    return { Sys({ max = 90, blend = "BLEND", puffs = true, layer = "back",
        ramp = RL.Ramp({ { 0, { 20, 6, 30 }, 0 }, { 0.2, { 24, 8, 38 }, 0.55 }, { 0.6, { 38, 14, 60 }, 0.3 }, { 1, { 50, 20, 80 }, 0 } }),
        rate = function()
          return B.on and span(B) * 0.09 or 0
        end,
        emit = function(p)
          local u = sqrt(random())
          p.x, p.y = B.x0 + span(B) * u, B.y0 + 1
          p.vx, p.vy, p.life, p.size = rnd(-6, 6), -rnd(8, 20), rnd(1, 1.8), rnd(3, 6)
        end,
        turb = 170, turbScale = 0.05, turbSpeed = 0.9, drag = 0.8,
        size = function(k, p)
          return p.size * (0.7 + k * 1.6)
        end }),
      Sys({ max = 50, streak = true, width = 1.1, len = 0.05,
        ramp = RL.Ramp({ { 0, W3, 0 }, { 0.2, { 210, 160, 255 }, 0.9 }, { 1, { 120, 40, 200 }, 0.5 } }),
        rate = function()
          return B.on and 26 or 0
        end,
        emit = function(p)
          local a, r = rnd(0, TAU), rnd(22, 36)
          p.x, p.y, p.life = B.ex + cos(a) * r, B.yc + sin(a) * r * 0.75, 0.7
        end, drag = 2.4,
        step = function(p)
          local dx, dy = p.x - B.ex, p.y - B.yc
          if dx * dx + dy * dy < 12 then
            return false
          end
        end }),
      P.burst({ blend = "BLEND", puffs = true, drag = 1.6,
        ramp = RL.Ramp({ { 0, { 10, 2, 16 }, 0 }, { 0.15, { 20, 6, 32 }, 0.7 }, { 1, { 60, 20, 90 }, 0 } }),
        size = function(k, p)
          return p.size * (0.6 + k * 1.4)
        end }) }
  end,
  tick = function(S)
    S.sys[2].o.attract = { S.B.ex, S.B.yc, 900 }
  end,
  top = function(view, S, t)
    if S.st ~= "cast" then
      return
    end
    local B = S.B
    local r = 8 + sin(t * 5)
    RL.Sprite(view, 4, "voidcore", "BLEND", B.ex, B.yc, r * 3.4, r * 3.4, 0, 1, 1, 1, 1)
    RL.Sprite(view, 5, "ring", "ADD", B.ex, B.yc, r * 2.6, r * 2.6, 0, 0.67, 0.4, 1, 0.7)
  end,
  finish = function(S, t)
    local B = S.B
    RL.Ring(S.fxl, t, B.ex, B.yc, { 160, 90, 240 }, 40)
    S.sys[3]:spawn(26, function(p)
      local a, v = rnd(0, TAU), rnd(30, 90)
      p.x, p.y, p.vx, p.vy, p.life, p.size = B.ex, B.yc, cos(a) * v, sin(a) * v * 0.6, rnd(0.8, 1.3), rnd(4, 7)
    end)
  end,
  fail = function(S)
    local B = S.B
    S.sys[3]:spawn(16, function(p)
      p.x, p.y, p.vx, p.vy, p.life, p.size = rnd(B.x0, max(B.x0 + 1, B.ex)), B.yc, rnd(-10, 10), -rnd(5, 20), 1.2, 6
    end)
  end,
}

LOOKS.dawn = {
  sys = function(S)
    local B = S.B
    return { P.motes(B, { 255, 210, 120 }, { density = 0.05 }),
      Sys({ max = 12, grav = 22, drag = 1.4, drawP = SprP("feather", true),
        step = function(p, dt, t)
          p.vx = sin(t * 2.6 + p.i * 6) * 22
          p.rot = sin(t * 2.6 + p.i * 6) * 0.7 + p.r0
          p.a = min(1, (p.life - p.age) * 2)
        end }),
      P.burst({ ramp = R.glow({ 255, 220, 140 }), drag = 1 }) }
  end,
  fill = function(view, S, t)
    local B = S.B
    local w = span(B)
    local X = B.x0 + (t * 170) % (w + 140) - 70
    RL.Sprite(view, 3, "soft", "ADD", X, B.yc, 40, B.h * 2.2, 0, 1, 0.99, 0.92, 0.55)
  end,
  top = function(view, S, t)
    if S.st ~= "cast" then
      return
    end
    local B = S.B
    local s = 64 * (0.9 + 0.1 * sin(t * 3))
    RL.Sprite(view, 4, "rays", "ADD", B.ex, B.yc, s, s, sin(t * 0.8) * 4, 1, 0.86, 0.5, 0.8)
    EdgeGlow(view, 5, B, { 255, 210, 110 }, 7)
  end,
  finish = function(S, t)
    local B = S.B
    RL.Rays(S.fxl, t, B.ex, B.yc, { 255, 220, 140 })
    S.sys[2]:spawn(8, function(p)
      p.x, p.y = rnd(B.x0 + 40, max(B.x0 + 41, B.x1 - 10)), rnd(-60, -20)
      p.life, p.r0, p.w, p.h = rnd(1.6, 2.4), rnd(-0.5, 0.5), 8, 20
    end)
    S.sys[3]:spawn(26, function(p)
      p.x, p.y, p.vx, p.vy, p.life, p.size = rnd(B.x0, B.x1), B.yc, rnd(-10, 10), -rnd(20, 70), rnd(0.8, 1.4), rnd(1.5, 3)
    end)
  end,
  fail = function(S)
    local B = S.B
    S.sys[3]:spawn(10, function(p)
      p.x, p.y, p.vx, p.vy, p.life, p.size = B.ex, B.yc, rnd(-20, 20), rnd(-20, 10), 0.6, 2
    end)
  end,
}

-- a vine grows along the bar, leaves unfurl, flowers open
local function VineY(B, T, side, X)
  if side == 1 then
    return B.y1 + T * 0.5 + sin(X * 0.08 + 2) * 1.6
  end
  return B.y0 - T * 0.5 + sin(X * 0.09) * 2
end
local function Scatter(S, petals, chance)
  local B = S.B
  for _, lf in ipairs(S.data.leaves or {}) do
    if lf.born >= 0 and random() < chance then
      S.sys[2]:spawn(1, function(p)
        p.x, p.y = lf.x, lf.side == 1 and B.y1 + 3 or B.y0 - 3
        p.vx, p.vy, p.life = rnd(-30, 30), rnd(-70, -10), rnd(1, 1.6)
        if petals then
          p.file, p.w, p.h, p.col = "petal", 5, 6, petals[random(1, #petals)]
        else
          p.file, p.w, p.h, p.col = "leaf", 5, 10, { 150, 110, 60 }
        end
      end)
    end
  end
  S.data.gone = true
end
LOOKS.overgrowth = {
  init = function(S)
    local B, d = S.B, S.data
    d.leaves, d.flowers = {}, {}
    for side = 0, 1 do
      local up, X = true, B.x0 + 6 + side * 6
      while X < B.x1 - 4 do
        d.leaves[#d.leaves + 1] = { x = X, side = side, up = up, rot = up and rnd(-1.1, -0.4) or rnd(0.4, 1.1), s = rnd(0.75, 1.05) * (side == 1 and 0.85 or 1), born = -1 }
        up = not up
        X = X + rnd(10, 16)
      end
    end
    for i = 0, 5 do
      d.flowers[#d.flowers + 1] = { x = B.x0 + 30 + i * (B.x1 - B.x0 - 50) / 5 + rnd(-10, 10), side = i % 2, born = -1 }
    end
  end,
  sys = function(S)
    return { P.motes(S.B, { 230, 240, 140 }, { density = 0.03, lift = 0.5 }),
      P.burst({ grav = 40, drag = 1.2, drawP = SprP("petal"),
        step = function(p, dt, t)
          p.vx = p.vx + sin(t * 3 + p.i * 7) * 30 * dt
          p.vr = sin(t * 2 + p.i * 5) * 3
        end }) }
  end,
  over = function(view, S, t)
    local B, d, T = S.B, S.data, Thick(S)
    if d.gone then
      return
    end
    local stop = min(S.st == "cast" and B.ex or B.x1, B.x1 - 2)
    for side = 0, 1 do
      local px, py
      for X = B.x0 + 2, stop, 4 do
        local y = VineY(B, T, side, X)
        if px then
          RL.Line(view, 0, px, py, X, y, 2.6 * (side == 1 and 0.8 or 1), 0.12, 0.24, 0.07, 1, "BLEND")
          RL.Line(view, 0, px, py - 0.4, X, y - 0.4, 1, 0.55, 0.8, 0.35, 0.9, "BLEND")
        end
        px, py = X, y
      end
    end
    for _, lf in ipairs(d.leaves) do
      if lf.born < 0 and S.st == "cast" and B.ex >= lf.x then
        lf.born = t
      end
      if lf.born >= 0 then
        local g = EASE.back(clamp01((t - lf.born) / 0.35))
        local sway = sin(t * 2 + lf.x * 0.1) * 0.08
        local dir = lf.side == 1 and -1 or 1
        local y = VineY(B, T, lf.side, lf.x) - dir * cos(lf.rot) * 4 * g * (lf.up and 1 or -1)
        local rot = math.deg(lf.rot + sway) + (lf.side == 1 and 180 or 0)
        RL.Sprite(view, 1, "leaf", "BLEND", lf.x + sin(lf.rot) * 4 * g, y, 5 * g * lf.s, 10 * g * lf.s, rot, 1, 1, 1, 1)
      end
    end
    for _, f in ipairs(d.flowers) do
      if f.born < 0 and S.st == "cast" and B.ex >= f.x + 8 then
        f.born = t
      end
      if f.born >= 0 then
        local g = EASE.back(clamp01((t - f.born) / 0.5))
        local y = VineY(B, T, f.side, f.x) + (f.side == 1 and 2 or -2)
        RL.Sprite(view, 2, "flower", "BLEND", f.x, y, 9 * g, 9 * g, t * 12, 1, 1, 1, 1)
      end
    end
  end,
  finish = function(S)
    Scatter(S, { { 255, 190, 220 }, { 255, 250, 240 }, { 190, 240, 140 } }, 0.8)
  end,
  fail = function(S)
    Scatter(S, nil, 0.6)
  end,
}

LOOKS.thunderhead = {
  init = function(S)
    local B, d = S.B, S.data
    d.b1 = RL.Bolt({ col = { 120, 180, 255 }, disp = B.h * 0.9, depth = 5, path = function()
      return B.x0 + 2, B.yc + rnd(-4, 4), B.ex, B.yc
    end })
    d.b2 = RL.Bolt({ col = { 120, 180, 255 }, disp = 10, depth = 4, branch = 0.4, path = function()
      if B.on then
        return B.ex, B.yc, B.ex + rnd(-16, 18), random() < 0.5 and B.y0 - rnd(4, 16) or B.y1 + rnd(4, 14)
      end
    end })
    d.big = RL.Bolt({ col = { 150, 200, 255 }, disp = 40, depth = 6, branch = 0.4, path = function()
      return d.bx or B.ex, -60, B.ex, B.yc
    end })
  end,
  tick = function(S, dt, t)
    local d = S.data
    d.b1:update(t)
    d.b2:update(t)
    if d.bigT then
      d.big:update(t)
    end
  end,
  sys = function(S)
    local B = S.B
    return { Sys({ max = 60, streak = true, width = 1, len = 0.02, ramp = R.spark({ 120, 180, 255 }),
        rate = function()
          return B.on and 26 or 0
        end,
        emit = function(p)
          local a, v = rnd(0, TAU), rnd(60, 160)
          p.x, p.y, p.vx, p.vy, p.life = B.ex, B.yc + rnd(-6, 6), cos(a) * v, sin(a) * v, rnd(0.15, 0.35)
        end }),
      P.burst({ streak = true, width = 1.2, len = 0.03, ramp = R.spark({ 140, 200, 255 }), grav = 200 }) }
  end,
  fill = function(view, S)
    S.data.b1:draw(view, 2, 0.55 + random() * 0.45, 0.9)
  end,
  top = function(view, S, t)
    local d, B = S.data, S.B
    if S.st == "cast" then
      d.b2:draw(view, 4, 0.8, 0.7)
      EdgeGlow(view, 5, B, { 140, 200, 255 }, 6 + random() * 2)
    end
    if d.bigT and t - d.bigT < 0.45 then
      d.big:draw(view, 6, 1 - (t - d.bigT) / 0.45, 1.3)
    end
  end,
  finish = function(S, t)
    local B, d = S.B, S.data
    d.bx, d.bigT, d.big.nextAt = B.ex + rnd(-40, 40), t, 0
    RL.FlashAt(S.fxl, t, B.ex, B.yc, { 160, 210, 255 }, 70)
    S.sys[2]:spawn(30, function(p)
      local a, v = rnd(-PI, 0), rnd(60, 200)
      p.x, p.y, p.vx, p.vy, p.life = B.ex, B.y0, cos(a) * v, sin(a) * v, rnd(0.3, 0.7)
    end)
  end,
  fail = function(S)
    local B = S.B
    S.sys[2]:spawn(12, function(p)
      p.x, p.y, p.vx, p.vy, p.life = B.ex, B.yc, rnd(-40, 40), rnd(-40, 10), 0.5
    end)
  end,
}

LOOKS.lavaflow = {
  init = function(S)
    S.data.bub, S.data.nextAt = {}, 0
  end,
  sys = function(S)
    local B = S.B
    return { Sys({ max = 30, grav = 380,
        rate = function()
          return B.on and span(B) * 0.012 or 0
        end,
        emit = function(p)
          p.x, p.y, p.vy, p.life, p.size = rnd(B.x0 + 4, max(B.x0 + 5, B.ex)), B.y1 + 3, rnd(0, 15), 0.9, rnd(1.2, 2.2)
        end,
        drawP = function(view, p, k, sub)
          RL.Line(view, sub, p.x, p.y - min(10, p.vy * 0.03), p.x, p.y, p.size, 1, 0.47, 0.12, 0.6 * (1 - k))
          RL.Dot(view, sub, p.x, p.y, p.size * 1.6, { 255, 150, 50 }, 1 - k * 0.6)
        end }),
      P.smoke(B, { rate = 4, ramp = R.smoke({ 40, 30, 28 }, { 90, 80, 76 }, 0.35) }),
      P.burst({ grav = 320, drawP = function(view, p, k, sub)
        RL.Dot(view, sub, p.x, p.y, p.size * 1.6, { 255, 140, 40 }, 1 - k)
      end }) }
  end,
  tick = function(S, dt, t)
    local B, d = S.B, S.data
    if B.on and t > d.nextAt and span(B) > 20 then
      d.bub[#d.bub + 1] = { x = rnd(B.x0 + 8, B.ex - 4), t0 = t, r = rnd(2.5, 4.2) }
      d.nextAt = t + rnd(0.15, 0.4)
    end
    local i = 1
    while i <= #d.bub do
      local b = d.bub[i]
      if t - b.t0 > 0.7 then
        S.sys[3]:spawn(4, function(p)
          p.x, p.y, p.vx, p.vy, p.life, p.size = b.x, B.y0 - 2, rnd(-30, 30), -rnd(30, 80), 0.5, 0.8
        end)
        table.remove(d.bub, i)
      else
        i = i + 1
      end
    end
  end,
  over = function(view, S, t)
    local B, T = S.B, Thick(S)
    for _, b in ipairs(S.data.bub or {}) do
      local r = b.r * EASE.out3((t - b.t0) / 0.7)
      RL.Sprite(view, 1, "bubble", "BLEND", b.x, B.y0 - T + 1, r * 2, r * 2, 0, 1, 0.6, 0.2, 0.95)
      RL.Dot(view, 2, b.x, B.y0 - T + 1, r * 1.4, { 255, 160, 60 }, 0.8)
    end
  end,
  fill = function(view, S, t)
    if S.st == "fail" then
      local k = clamp01((t - S.st0) / 0.8)
      RL.Sprite(view, 4, "color", "BLEND", S.B.x0 + span(S.B) / 2, S.B.yc, span(S.B) + 2, S.B.h + 2, 0, 0.12, 0.1, 0.09, 0.6 * k)
    end
  end,
  finish = function(S, t)
    local B = S.B
    RL.FlashAt(S.fxl, t, B.ex, B.yc, { 255, 130, 40 }, 50)
    S.sys[3]:spawn(36, function(p)
      p.x, p.y, p.vx, p.vy, p.life, p.size = B.ex - rnd(0, 20), B.y0, rnd(-70, 70), -rnd(90, 200), rnd(0.7, 1.2), rnd(1, 2)
    end)
  end,
  fail = function(S)
    local B = S.B
    S.sys[2]:spawn(12, function(p)
      p.x, p.y, p.vx, p.vy, p.life, p.size = rnd(B.x0, max(B.x0 + 1, B.ex)), B.y0 - 4, rnd(-4, 4), -rnd(10, 20), 1.6, 6
    end)
  end,
}

LOOKS.wave = {
  init = function(S)
    local bb = {}
    for i = 1, 12 do
      bb[i] = { x = random(), y = random(), r = rnd(0.6, 1.6), s = rnd(8, 18) }
    end
    S.data.bb = bb
  end,
  sys = function(S)
    local B = S.B
    local function Drop(view, p, k, sub)
      RL.Sprite(view, sub, "glow", "BLEND", p.x, p.y, p.size * 2.4, p.size * 2.4, 0, 0.86, 0.94, 1, 0.9 * (1 - k))
    end
    return { Sys({ max = 50, blend = "BLEND", ramp = RL.Ramp({ { 0, { 240, 250, 255 }, 0 }, { 0.15, { 240, 250, 255 }, 0.6 }, { 1, { 200, 230, 255 }, 0 } }),
        rate = function()
          return B.on and 40 or 0
        end,
        emit = function(p)
          p.x, p.y, p.vx, p.vy, p.life, p.size = B.ex + rnd(-2, 4), B.y0 + rnd(-2, 4), rnd(-10, 20), -rnd(0, 18), rnd(0.3, 0.6), rnd(2, 4)
        end, drag = 2 }),
      Sys({ max = 50, grav = 260,
        rate = function()
          return B.on and 18 or 0
        end,
        emit = function(p)
          p.x, p.y, p.vx, p.vy, p.life, p.size = B.ex + rnd(0, 4), B.y0 + rnd(0, 3), rnd(10, 60), -rnd(30, 90), rnd(0.4, 0.8), rnd(0.6, 1.3)
        end, drawP = Drop }),
      P.burst({ grav = 300, drawP = Drop }) }
  end,
  fill = function(view, S, t, dt)
    local B = S.B
    local w = span(B)
    for _, b in ipairs(S.data.bb or {}) do
      b.y = b.y - b.s * (dt or 0.016) / B.h
      if b.y < -0.1 then
        b.y, b.x = 1.1, random()
      end
      RL.Sprite(view, 3, "bubble", "BLEND", B.x0 + b.x * w + sin(t * 4 + b.x * 30) * 0.8, B.y0 + b.y * B.h, b.r * 2.2, b.r * 2.2, 0, 0.86, 0.96, 1, 0.7)
    end
  end,
  top = function(view, S, t)
    if S.st == "cast" then -- the breaking crest
      local B = S.B
      RL.Sprite(view, 4, "puff" .. (floor(t * 12) % 4), "BLEND", B.ex + 2, B.y0 + 3, 10, 9, 0, 0.94, 0.98, 1, 0.75)
    end
  end,
  finish = function(S, t)
    local B = S.B
    RL.Ring(S.fxl, t, B.ex, B.y1 + 2, { 170, 220, 255 }, 40, 0.3)
    S.sys[3]:spawn(40, function(p)
      p.x, p.y, p.vx, p.vy, p.life, p.size = B.ex + rnd(-20, 6), B.y0, rnd(-50, 50), -rnd(60, 170), rnd(0.6, 1.1), rnd(0.7, 1.6)
    end)
  end,
  fail = function(S)
    local B = S.B
    S.sys[3]:spawn(14, function(p)
      p.x, p.y, p.vx, p.vy, p.life, p.size = B.ex, B.y0, rnd(-30, 30), -rnd(20, 60), 0.6, 1
    end)
  end,
}

LOOKS.plague = {
  init = function(S)
    S.data.bub, S.data.nextAt, S.data.drips, S.data.nd = {}, 0, {}, 0
  end,
  sys = function(S)
    local B = S.B
    return { Sys({ max = 50, ramp = R.mist({ 130, 200, 60 }, 0.2),
        rate = function()
          return B.on and 8 or 0
        end,
        emit = function(p)
          p.x, p.y, p.vx, p.vy, p.life, p.size = rnd(B.x0, max(B.x0 + 1, B.ex)), B.y0 - 4, rnd(-5, 5), -rnd(5, 14), rnd(1.4, 2.2), rnd(6, 10)
        end, turb = 30,
        size = function(k, p)
          return p.size * (0.7 + k)
        end }),
      P.burst({ blend = "BLEND", puffs = true, turb = 40, drag = 1.2,
        ramp = RL.Ramp({ { 0, { 60, 80, 30 }, 0 }, { 0.15, { 80, 110, 40 }, 0.5 }, { 1, { 120, 150, 70 }, 0 } }),
        size = function(k, p)
          return p.size * (0.6 + k * 1.6)
        end }),
      P.burst({ grav = 200, drawP = function(view, p, k, sub)
        RL.Sprite(view, sub, "glow", "BLEND", p.x, p.y, p.size * 2.4, p.size * 2.4, 0, 0.59, 0.75, 0.24, 1 - k)
      end }) }
  end,
  tick = function(S, dt, t)
    local B, d = S.B, S.data
    if B.on and t > d.nextAt and span(B) > 16 then
      d.bub[#d.bub + 1] = { x = rnd(B.x0 + 6, B.ex - 3), t0 = t, r = rnd(2.2, 4.4), life = rnd(0.6, 1.1) }
      d.nextAt = t + rnd(0.18, 0.45)
    end
    local i = 1
    while i <= #d.bub do
      local b = d.bub[i]
      if t - b.t0 > b.life then
        S.sys[3]:spawn(5, function(p)
          p.x, p.y, p.vx, p.vy, p.life, p.size = b.x, B.y0 - 4, rnd(-30, 30), -rnd(20, 60), 0.5, rnd(0.5, 1)
        end)
        S.sys[1]:spawn(2, function(p)
          p.x, p.y, p.vy, p.life, p.size = b.x, B.y0 - 5, -12, 1.5, 7
        end)
        table.remove(d.bub, i)
      else
        i = i + 1
      end
    end
    if B.on and t > d.nd and span(B) > 16 then
      d.drips[#d.drips + 1] = { x = rnd(B.x0 + 6, B.ex - 2), t0 = t, y = 0, v = 0 }
      d.nd = t + rnd(0.4, 0.9)
    end
    i = 1
    while i <= #d.drips do
      local dp = d.drips[i]
      if t - dp.t0 > 0.7 then
        dp.v = dp.v + 260 * dt
        dp.y = dp.y + dp.v * dt
      end
      if dp.y > 50 then
        table.remove(d.drips, i)
      else
        i = i + 1
      end
    end
  end,
  over = function(view, S, t)
    local B, T = S.B, Thick(S)
    for _, b in ipairs(S.data.bub or {}) do
      local r = b.r * EASE.out3(min(1, (t - b.t0) / b.life * 1.3))
      RL.Sprite(view, 1, "glow", "BLEND", b.x, B.y0 - T + 1, r * 2.2, r * 2.2, 0, 0.45, 0.6, 0.15, 0.95)
      RL.Sprite(view, 2, "bubble", "BLEND", b.x, B.y0 - T + 1, r * 2, r * 2, 0, 0.85, 1, 0.6, 0.8)
    end
    for _, dp in ipairs(S.data.drips or {}) do
      local grow = min(1, (t - dp.t0) / 0.7)
      local len = 2 + grow * 4
      local y = B.y1 + T - 1 + len / 2 + dp.y
      RL.Sprite(view, 1, "glow", "BLEND", dp.x, y, 3 + grow, len + 2, 0, 0.43, 0.59, 0.16, 0.95)
    end
  end,
  finish = function(S)
    local B = S.B
    S.sys[2]:spawn(24, function(p)
      p.x, p.y, p.vx, p.vy, p.life, p.size = rnd(B.ex - 60, B.ex), B.yc, rnd(-20, 20), -rnd(10, 40), rnd(1, 1.6), rnd(5, 9)
    end)
  end,
  fail = function(S)
    local B = S.B
    S.sys[2]:spawn(12, function(p)
      p.x, p.y, p.vx, p.vy, p.life, p.size = B.ex, B.yc, rnd(-20, 20), -rnd(5, 20), 1.2, 6
    end)
  end,
}

LOOKS.comet = {
  init = function(S)
    local tw = {}
    for i = 1, 16 do
      tw[i] = { x = random(), y = rnd(0.1, 0.9), ph = rnd(0, TAU), s = rnd(1.2, 2.4) }
    end
    S.data.tw = tw
  end,
  sys = function(S)
    local B = S.B
    return { Sys({ max = 60,
        rate = function()
          return B.on and 70 or 0
        end,
        emit = function(p)
          p.x, p.y, p.vx, p.vy, p.life, p.size = B.ex + rnd(-1, 1), B.yc + rnd(-2, 2), -rnd(4, 14), rnd(-4, 4), rnd(0.3, 0.6), rnd(1.5, 2.6)
        end,
        drawP = function(view, p, k, sub)
          RL.Dot(view, sub, p.x, p.y, p.size * (1 - k * 0.5), { 170, 200, 255 }, 0.8 * (1 - k))
        end }),
      Sys({ max = 6,
        rate = function()
          return B.on and 1.6 or 0
        end,
        emit = function(p)
          p.x, p.y, p.vx, p.vy, p.life = B.ex + rnd(-50, 90), rnd(-36, -20), -rnd(80, 130), rnd(110, 150), 0.55
        end,
        step = function(p)
          if p.y > B.y0 then
            return false
          end
        end,
        drawP = function(view, p, k, sub)
          RL.Line(view, sub, p.x - p.vx * 0.12, p.y - p.vy * 0.12, p.x, p.y, 1.4, 0.85, 0.9, 1, 0.8)
          RL.Dot(view, sub, p.x, p.y, 2, { 200, 220, 255 })
        end }),
      P.burst({ grav = 60, drag = 1.2, drawP = function(view, p, k, sub)
        RL.Star(view, sub, p.x, p.y, p.size * (1 - k), { 190, 210, 255 }, 1 - k)
      end }) }
  end,
  fill = function(view, S, t)
    local B = S.B
    for _, s in ipairs(S.data.tw or {}) do
      local X = B.x0 + s.x * (B.x1 - B.x0)
      if X <= B.ex then
        local a = 0.5 + 0.5 * sin(t * 3 + s.ph)
        RL.Star(view, 3, X, B.y0 + s.y * B.h, s.s * a, { 210, 220, 255 }, a)
      end
    end
  end,
  top = function(view, S)
    if S.st == "cast" then
      EdgeGlow(view, 5, S.B, { 170, 200, 255 }, 5.5)
    end
  end,
  finish = function(S, t)
    local B = S.B
    RL.Starburst(S.fxl, t, B.ex, B.yc, { 200, 215, 255 })
    S.sys[3]:spawn(22, function(p)
      local a, v = rnd(0, TAU), rnd(40, 120)
      p.x, p.y, p.vx, p.vy, p.life, p.size = B.ex, B.yc, cos(a) * v, sin(a) * v, rnd(0.6, 1.1), rnd(1.5, 3)
    end)
  end,
  fail = function(S)
    local B = S.B
    S.sys[3]:spawn(10, function(p)
      p.x, p.y, p.vx, p.vy, p.life, p.size = rnd(B.x0, max(B.x0 + 1, B.ex)), B.yc, rnd(-10, 10), rnd(0, 30), 0.8, 2
    end)
  end,
}

LOOKS.homecoming = {
  sys = function(S)
    local B = S.B
    return { Sys({ max = 60, ramp = R.glow({ 150, 200, 255 }),
        rate = function()
          return B.on and 34 or 0
        end,
        emit = function(p)
          local a, r = rnd(0, TAU), rnd(24, 40)
          p.x, p.y = B.ex + cos(a) * r, B.yc + sin(a) * r * 0.8
          p.vx, p.vy, p.life, p.size = -sin(a) * 40, cos(a) * 40, rnd(0.7, 1.1), rnd(1.5, 2.8)
        end, drag = 1.2 }),
      P.burst({ ramp = R.glow({ 170, 210, 255 }), drag = 0.6 }) }
  end,
  tick = function(S)
    local B, s = S.B, S.sys[1]
    s.o.attract, s.o.swirl = { B.ex, B.yc, 120 }, { B.ex, B.yc, 200 }
  end,
  top = function(view, S, t)
    if S.st ~= "cast" then
      return
    end
    local B = S.B
    RL.Sprite(view, 4, "runering", "ADD", B.ex, B.yc, 28, 28, t * 80, 0.67, 0.82, 1, 0.9)
    EdgeGlow(view, 5, B, { 140, 190, 255 }, 5)
  end,
  finish = function(S, t)
    local B = S.B
    RL.Column(S.fxl, t, B.ex, B.yc, { 150, 200, 255 })
    S.sys[2]:spawn(28, function(p)
      p.x, p.y, p.vx, p.vy, p.life, p.size = B.ex + rnd(-10, 10), B.yc, rnd(-8, 8), -rnd(40, 110), rnd(0.7, 1.2), rnd(1.5, 3)
    end)
  end,
  fail = function(S)
    local B = S.B
    S.sys[2]:spawn(14, function(p)
      local a = rnd(0, TAU)
      p.x, p.y, p.vx, p.vy, p.life, p.size = B.ex, B.yc, cos(a) * 60, sin(a) * 40, 0.6, 2
    end)
  end,
}

LOOKS.forge = {
  init = function(S)
    S.data.hit, S.data.cool = 0, -1
  end,
  sys = function(S)
    local B = S.B
    return { Sys({ max = 150, streak = true, width = 1.1, len = 0.025, ramp = R.spark({ 255, 150, 40 }), grav = 420,
        rate = function()
          return B.on and 26 or 0
        end,
        emit = function(p)
          p.x, p.y, p.vx, p.vy, p.life = B.ex, B.yc + rnd(-3, 3), rnd(10, 150), rnd(-90, 20), rnd(0.5, 1)
        end,
        step = function(p)
          if p.y > B.y1 + 22 and p.vy > 0 and not p.b then
            p.vy, p.vx, p.b = p.vy * -0.35, p.vx * 0.6, true
          end
        end }),
      P.burst({ blend = "BLEND", puffs = true, turb = 60, drag = 0.6, buoy = 20,
        ramp = RL.Ramp({ { 0, { 230, 232, 236 }, 0 }, { 0.15, { 220, 224, 230 }, 0.5 }, { 1, { 200, 205, 215 }, 0 } }),
        size = function(k, p)
          return p.size * (0.6 + k * 1.8)
        end }) }
  end,
  tick = function(S, dt, t)
    local B, d = S.B, S.data
    if B.on and t - d.hit > 0.7 then
      d.hit = t
      RL.FlashAt(S.fxl, t, B.ex, B.yc, { 255, 200, 120 }, 22, 0.15)
      S.sys[1]:spawn(18, function(p)
        local a, v = rnd(-PI * 0.95, -PI * 0.05), rnd(60, 200)
        p.x, p.y, p.vx, p.vy, p.life = B.ex, B.yc, cos(a) * v, sin(a) * v, rnd(0.5, 1)
      end)
    end
  end,
  fill = function(view, S, t)
    local B, d = S.B, S.data
    local cool = d.cool < 0 and 1 or 1 - clamp01((t - d.cool) / 0.9)
    if cool <= 0 then
      return
    end
    -- the heat: white at the edge, then orange, red, dull red
    for _, band in ipairs({ { 0, 160, { 90, 10, 0 }, 0.2 }, { 0, 70, { 220, 70, 10 }, 0.45 }, { 0, 22, { 255, 190, 80 }, 0.7 }, { 0, 6, { 255, 250, 220 }, 0.9 } }) do
      local w = band[2]
      RL.Sprite(view, 3, "soft", "ADD", B.ex, B.yc, w * 2, B.h * 2.4, 0, band[3][1] / 255, band[3][2] / 255, band[3][3] / 255, band[4] * cool)
    end
  end,
  finish = function(S, t)
    local B = S.B
    S.data.cool = t
    S.sys[2]:spawn(30, function(p)
      p.x, p.y, p.vx, p.vy, p.life, p.size = rnd(B.x0, B.x1), B.y0 - 2, rnd(-6, 6), -rnd(16, 40), rnd(1, 1.7), rnd(4, 8)
    end)
  end,
  fail = function(S, t)
    local B = S.B
    S.data.cool = t
    S.sys[2]:spawn(10, function(p)
      p.x, p.y, p.vx, p.vy, p.life, p.size = B.ex, B.y0, rnd(-5, 5), -20, 1.2, 6
    end)
  end,
}

LOOKS.sands = {
  sys = function(S)
    local B = S.B
    return { Sys({ max = 120,
        rate = function()
          return B.on and 90 or 0
        end,
        emit = function(p)
          p.x, p.y, p.vx, p.vy, p.life, p.size = B.ex - 4 + rnd(-1.4, 1.4), B.y0 - 46 + rnd(0, 4), rnd(-3, 3), rnd(20, 40), 2, rnd(0.5, 0.9)
        end, grav = 260,
        step = function(p)
          if p.y > B.y0 + 1 then
            return false
          end
        end,
        drawP = function(view, p, k, sub)
          local a = clamp01((p.y - (B.y0 - 46)) / 16) * 0.95
          local c = mix({ 200, 160, 100 }, { 250, 225, 170 }, p.i)
          RL.Sprite(view, sub, "color", "BLEND", p.x, p.y, p.size, p.size * 2.2, 0, c[1] / 255, c[2] / 255, c[3] / 255, a)
        end }),
      Sys({ max = 40, blend = "BLEND", ramp = R.dust({ 200, 170, 120 }),
        rate = function()
          return B.on and 10 or 0
        end,
        emit = function(p)
          p.x, p.y, p.vx, p.vy, p.life, p.size = B.ex - 4 + rnd(-3, 3), B.y0 - 1, rnd(-14, 14), -rnd(4, 14), rnd(0.6, 1.1), rnd(2, 4)
        end, drag = 1,
        size = function(k, p)
          return p.size * (0.6 + k)
        end }),
      P.burst({ blend = "BLEND", ramp = R.dust({ 210, 180, 130 }), drag = 1.4,
        size = function(k, p)
          return p.size * (0.6 + k * 1.2)
        end }) }
  end,
  finish = function(S)
    local B = S.B
    S.sys[3]:spawn(28, function(p)
      p.x, p.y, p.vx, p.vy, p.life, p.size = rnd(B.x0, B.x1), B.y0, rnd(-20, 20), -rnd(10, 40), rnd(0.8, 1.3), rnd(3, 6)
    end)
  end,
  fail = function(S)
    local B = S.B
    S.sys[3]:spawn(12, function(p)
      p.x, p.y, p.vx, p.vy, p.life, p.size = B.ex, B.y0, rnd(-20, 20), -rnd(10, 30), 0.9, 4
    end)
  end,
}

-- wisps weave round the bar, each with a trail of its last places
LOOKS.wisps = {
  init = function(S)
    local list = {}
    for i = 1, 5 do
      list[i] = { ph = rnd(0, 5), sp = rnd(0.8, 1.4), o = rnd(0, TAU), trail = {} }
    end
    S.data.wisps = list
  end,
  sys = function(S)
    local B = S.B
    return { Sys({ max = 30, ramp = R.mist({ 120, 255, 220 }, 0.18),
      rate = function()
        return B.on and 6 or 0
      end,
      emit = function(p)
        p.x, p.y, p.vy, p.life, p.size = rnd(B.x0, max(B.x0 + 1, B.ex)), B.y0, -rnd(6, 14), rnd(1.4, 2), rnd(5, 9)
      end, turb = 30 }) }
  end,
  tick = function(S, dt)
    local B = S.B
    local w = max(20, span(B))
    for _, wp in ipairs(S.data.wisps or {}) do
      if wp.free then
        wp.x, wp.y = wp.x + wp.vx * dt, wp.y + wp.vy * dt
        wp.a = max(0, (wp.a or 1) - dt / 1.2)
      else
        wp.ph = wp.ph + dt * wp.sp
        wp.x, wp.y = B.x0 + (wp.ph * 60) % w, B.yc + sin(wp.ph * 4 + wp.o) * B.h * 0.85
      end
      table.insert(wp.trail, 1, { wp.x, wp.y })
      if #wp.trail > 10 then
        wp.trail[11] = nil
      end
    end
  end,
  top = function(view, S)
    for _, wp in ipairs(S.data.wisps or {}) do
      local a = wp.a or 1
      for j = 2, #wp.trail do
        local p0, p1 = wp.trail[j - 1], wp.trail[j]
        if math.abs(p0[1] - p1[1]) < 20 then
          RL.Line(view, 3, p0[1], p0[2], p1[1], p1[2], 3 * (1 - j / 11), 0.55, 1, 0.88, 0.7 * a * (1 - j / 11))
        end
      end
      RL.Dot(view, 4, wp.x or 0, wp.y or 0, 2.6, { 140, 255, 225 }, 0.95 * a)
    end
    if S.st == "cast" then
      EdgeGlow(view, 5, S.B, { 120, 255, 220 }, 5)
    end
  end,
  finish = function(S)
    for _, wp in ipairs(S.data.wisps or {}) do
      wp.free, wp.vx, wp.vy = true, rnd(-30, 30), -rnd(90, 160)
    end
  end,
  fail = function(S)
    for _, wp in ipairs(S.data.wisps or {}) do
      local a = rnd(0, TAU)
      wp.free, wp.vx, wp.vy = true, cos(a) * 90, sin(a) * 60
    end
  end,
}
