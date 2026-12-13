local addonName, ns = ...
local L = ns.L

-- The experience bar, realistic liquids (2026-12-13, the gallery https://claude.ai/artifact/CS8zAcdnuA9wXFwiNxkpsN,
-- tools/bars-gallery/xp.js): fourteen liquids in a glass tube held by a housing. The liquid is a texture baked from
-- the gallery (Real/fill_<tex>, tiling, moving), the tube's glass and the housing are three pieces each (Real/glass_*,
-- Real/tube_<kind>_*); bubbles, sparkles, ice, specks and wisps are drawn with the bars' engine (Real.lua) inside the
-- liquid's clipping frame. XPBar.lua keeps the rest (the spring, rested and quests, texts, the level-up flash).
-- Shared byte for byte by Codex and Tylesser - Brimful; loaded after XPBar.lua.
-- A liquid (X.LOOKS entry with `real`): tex / scroll, tex2 / scroll2 / alpha2 (a second layer, added), tint (a
-- colour over a white texture; "standing" = the reputation standing's colour), back (the empty glass), bloom (a
-- glow round the tube) + bloomA, men (the front: > 0 bulges, < 0 clings), soft (the front fades over that many
-- units), spring { k, damping }, housing (Real/tube_<kind>), frost, slope (sand), and drawn parts: bubbles
-- { n, r, s, col }, twinkles { n, col }, chunks n, specks n, wisps.

local X = ns.xpbar
local RL = ns.barsreal
local UNITS = 20 -- (the tube is 20 units tall)
local sin, floor, min, max = math.sin, math.floor, math.min, math.max

local function C(r, g, b)
  return { r / 255, g / 255, b / 255 }
end

local REAL = {
  { key = "mana", name = L["Mana"], housing = "silver", tex = "mana", scroll = 6, tex2 = "caustic", scroll2 = -18, alpha2 = 0.55,
    back = C(4, 12, 28), bloom = C(70, 150, 255), men = -2.5, bubbles = { n = 8 },
    fill = { C(4, 20, 60), C(20, 90, 200), C(110, 200, 255) } },
  { key = "quicksilver", name = L["Quicksilver"], housing = "iron", tex = "chrome", scroll = 34, back = C(10, 10, 12), men = 3.5,
    spring = { 80, 6 }, fill = { C(40, 44, 50), C(150, 158, 170), C(240, 244, 250) } },
  { key = "moltengold", name = L["Molten Gold"], housing = "stone", tex = "goldflow", scroll = 14, tex2 = "goldflow", scroll2 = -9,
    alpha2 = "slow", back = C(16, 10, 4), bloom = C(255, 170, 60), bloomA = 0.16, men = 1.5, spring = { 45, 8 },
    twinkles = { n = 8, col = { 255, 240, 200 } }, fill = { C(90, 50, 8), C(236, 176, 56), C(255, 236, 170) } },
  { key = "lava", name = L["Lava"], housing = "iron", tex = "lava", scroll = 3, tex2 = "lavaglow", scroll2 = 3, alpha2 = "pulse",
    back = C(14, 6, 4), bloom = C(255, 100, 20), bloomA = 0.2, men = 0, spring = { 30, 11 },
    fill = { C(40, 14, 8), C(200, 70, 20), C(255, 170, 80) } },
  { key = "draught", name = L["Healing Draught"], housing = "brass", tex = "potion", scroll = 6, back = C(20, 4, 6), men = -2,
    bubbles = { n = 26, r = { 0.3, 0.8 }, s = { 1.2, 2.6 }, col = { 255, 210, 210 } },
    fill = { C(80, 4, 14), C(180, 20, 40), C(255, 140, 140) } },
  { key = "plasma", name = L["Arcane Plasma"], housing = "silver", tex = "arcane", scroll = 20, tex2 = "arcane", scroll2 = -28,
    alpha2 = 0.3, back = C(10, 4, 20), bloom = C(170, 100, 255), bloomA = 0.18, men = -1,
    twinkles = { n = 10, col = { 230, 190, 255 } }, fill = { C(46, 10, 82), C(139, 63, 217), C(240, 179, 255) } },
  { key = "felooze", name = L["Fel Ooze"], housing = "iron", tex = "felooze", scroll = 4, back = C(6, 12, 4), bloom = C(100, 230, 50),
    bloomA = 0.14, men = 2, spring = { 30, 10 }, bubbles = { n = 6, r = { 1.4, 3 }, s = { 0.25, 0.5 }, col = { 200, 255, 150 } },
    fill = { C(14, 50, 10), C(70, 170, 30), C(200, 255, 140) } },
  { key = "starlight", name = L["Starlight"], housing = "silver", tex = "nebula", scroll = 5, back = C(4, 4, 12),
    bloom = C(150, 170, 255), bloomA = 0.1, men = 0, soft = 18, twinkles = { n = 14, col = { 210, 220, 255 } },
    fill = { C(10, 10, 40), C(70, 50, 140), C(200, 190, 255) } },
  { key = "amber", name = L["Amber Honey"], housing = "wood", tex = "amber", scroll = 2, back = C(18, 10, 2), men = 1,
    spring = { 24, 10 }, specks = 22, fill = { C(90, 40, 0), C(200, 120, 14), C(255, 220, 120) } },
  { key = "slush", name = L["Frost Slush"], housing = "iron", tex = "slush", scroll = 4, back = C(8, 14, 22), men = -1, frost = true,
    chunks = 9, fill = { C(30, 70, 110), C(110, 170, 215), C(225, 242, 255) } },
  { key = "smoke", name = L["Shadow Smoke"], housing = "stone", tex = "shadow", scroll = 9, tex2 = "shadow", scroll2 = -15, alpha2 = 0.4,
    back = C(6, 4, 8), bloom = C(140, 70, 220), bloomA = 0.08, men = 0, soft = 24,
    fill = { C(14, 4, 24), C(60, 20, 100), C(180, 140, 240) } },
  { key = "hourglass", name = L["Hourglass Sand"], housing = "wood", tex = "sand", scroll = 0, back = C(14, 10, 6), men = 0,
    spring = { 40, 14 }, slope = 5, fill = { C(90, 60, 30), C(190, 150, 90), C(245, 222, 160) } },
  { key = "spirit", name = L["Spirit##liquid"], housing = "stone", tex = "spirit", scroll = 12, back = C(4, 10, 10), bloom = C(100, 255, 210),
    bloomA = 0.14, men = 0, soft = 16, wisps = true, fill = { C(6, 40, 44), C(50, 160, 160), C(200, 255, 240) } },
  { key = "standing", name = L["Standing Colours"], housing = "brass", tex = "tint", scroll = 6, tint = "standing", back = C(8, 6, 10),
    men = -1.5, bubbles = { n = 6 }, fill = { C(40, 26, 80), C(107, 69, 194), C(190, 170, 240) } },
}
X.REAL_LOOKS = REAL
X.LOOKS[#X.LOOKS + 1] = { title = true, name = L["Realistic"] }
for _, look in ipairs(REAL) do
  look.real = true
  X.LOOKS[#X.LOOKS + 1] = look
end

local st, parts = X.state, X.parts
local rp -- the bar's liquid (X.NewLiquid on the bar's own frames, built the first time a realistic liquid shows)

function X.RealLook(key)
  key = key or X.DB().look
  for _, look in ipairs(REAL) do
    if look.key == key then
      return look
    end
  end
end

local function Tex(frame, layer, sublevel, file)
  local t = frame:CreateTexture(nil, layer, nil, sublevel)
  if file then
    t:SetTexture(file)
  end
  return t
end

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
X.GradientA = GradientA

-- A liquid drawn on three frames: `holder` (the tube), `fill` (a child of it that clips to the level, from its left
-- end) and `top` (over the liquid: glass, housing). The bar has one; the gallery one per cell.
function X.NewLiquid(holder, fill, top)
  local o = { holder = holder, fill = fill }
  o.back = Tex(holder, "BACKGROUND", -7)
  o.back:SetAllPoints(holder)
  o.bloom = Tex(holder, "BACKGROUND", -8, RL.DIR .. "soft")
  o.bloom:SetBlendMode("ADD")
  o.body = Tex(fill, "ARTWORK", -2)
  o.body2 = Tex(fill, "ARTWORK", -1)
  o.body2:SetBlendMode("ADD")
  for _, t in ipairs({ o.body, o.body2 }) do
    t:SetPoint("TOPLEFT", fill, "TOPLEFT", 0, 0)
    t:SetPoint("BOTTOMLEFT", fill, "BOTTOMLEFT", 0, 0)
  end
  o.shadeTop = Tex(fill, "ARTWORK", 5)
  o.shadeTop:SetPoint("TOPLEFT", fill, "TOPLEFT", 0, 0)
  o.shadeTop:SetPoint("TOPRIGHT", fill, "TOPRIGHT", 0, 0)
  GradientA(o.shadeTop, "VERTICAL", { 1, 1, 1 }, 0, 0.2)
  o.shadeBottom = Tex(fill, "ARTWORK", 5)
  o.shadeBottom:SetPoint("BOTTOMLEFT", fill, "BOTTOMLEFT", 0, 0)
  o.shadeBottom:SetPoint("BOTTOMRIGHT", fill, "BOTTOMRIGHT", 0, 0)
  GradientA(o.shadeBottom, "VERTICAL", { 0, 0, 0 }, 0.5, 0)
  o.soft = Tex(fill, "ARTWORK", 6)
  o.soft:SetPoint("TOPRIGHT", fill, "TOPRIGHT", 0, 0)
  o.soft:SetPoint("BOTTOMRIGHT", fill, "BOTTOMRIGHT", 0, 0)
  o.front = Tex(holder, "ARTWORK", 6, RL.DIR .. "meniscus")
  o.front:SetBlendMode("ADD")
  o.frost = Tex(top, "BORDER", 1)
  o.frost:SetAllPoints(holder)
  o.glass = { Tex(top, "BORDER", 2), Tex(top, "BORDER", 2), Tex(top, "BORDER", 2) }
  o.housing = { Tex(top, "BORDER", 4), Tex(top, "BORDER", 4), Tex(top, "BORDER", 4) }
  o.view = RL.NewView(fill) -- inside the liquid (clipped)
  o.over = RL.NewView(top) -- over the glass (sand falling ahead of the liquid)
  o.all = { o.back, o.bloom, o.body, o.body2, o.shadeTop, o.shadeBottom, o.soft, o.front, o.frost,
    o.glass[1], o.glass[2], o.glass[3], o.housing[1], o.housing[2], o.housing[3] }
  return o
end

local function NewParts(look)
  local p = {}
  local b = look.bubbles
  if b then
    p.bubbles = {}
    for i = 1, b.n do
      p.bubbles[i] = { u = math.random(), v = math.random(), r = RL.rnd(b.r and b.r[1] or 0.5, b.r and b.r[2] or 1.3),
        s = RL.rnd(b.s and b.s[1] or 0.5, b.s and b.s[2] or 1.2), w = RL.rnd(0, RL.TAU) }
    end
  end
  if look.twinkles then
    p.twinkles = {}
    for i = 1, look.twinkles.n do
      p.twinkles[i] = { u = math.random(), v = RL.rnd(0.15, 0.85), ph = RL.rnd(0, RL.TAU), s = RL.rnd(1, 2.2), sp = RL.rnd(2, 4) }
    end
  end
  if look.chunks then
    p.chunks = {}
    for i = 1, look.chunks do
      p.chunks[i] = { u = math.random(), v = RL.rnd(0.2, 0.8), r = RL.rnd(2, 4), a = RL.rnd(0, 360), s = RL.rnd(-0.4, 0.4) }
    end
  end
  if look.specks then
    p.specks = {}
    for i = 1, look.specks do
      p.specks[i] = { u = math.random(), v = math.random(), r = RL.rnd(0.3, 0.8), d = math.random() < 0.5 }
    end
  end
  return p
end

-- Shows a liquid on o (tint: the colour of a white "tint" liquid, else its own), or hides it (look nil).
function X.PaintLiquid(o, look, tint)
  if not look then
    for _, t in ipairs(o.all) do
      t:Hide()
    end
    RL.Clear(o.view)
    RL.Clear(o.over)
    o.key = nil
    return
  end
  if o.key ~= look.key then
    o.key, o.parts, o.housingKey = look.key, NewParts(look), nil
  end
  o.look = look
  o.body:SetTexture(RL.DIR .. "fill_" .. look.tex, "REPEAT", "CLAMP")
  if look.tint then
    local c = tint or look.fill[2]
    o.body:SetVertexColor(min(1, c[1] * 1.3), min(1, c[2] * 1.3), min(1, c[3] * 1.3), 1)
  else
    o.body:SetVertexColor(1, 1, 1, 1)
  end
  if look.tex2 then
    o.body2:SetTexture(RL.DIR .. "fill_" .. look.tex2, "REPEAT", "CLAMP")
  end
  local back = look.back
  o.back:SetColorTexture(1, 1, 1, 1)
  local ok = CreateColor and o.back.SetGradient and pcall(o.back.SetGradient, o.back, "VERTICAL",
    CreateColor(back[1] * 0.4, back[2] * 0.4, back[3] * 0.4, 0.96),
    CreateColor(min(1, back[1] + 0.06), min(1, back[2] + 0.06), min(1, back[3] + 0.06), 0.96))
  if not ok then
    o.back:SetColorTexture(back[1], back[2], back[3], 0.96)
  end
  if look.bloom then
    o.bloom:SetVertexColor(look.bloom[1], look.bloom[2], look.bloom[3], look.bloomA or 0.15)
  end
  if look.soft then
    GradientA(o.soft, "HORIZONTAL", { back[1], back[2], back[3] }, 0, 1)
  end
  local hi = look.fill[3] -- the meniscus catches the light: the liquid's brightest colour, nearer white
  o.front:SetVertexColor(hi[1] + (1 - hi[1]) * 0.5, hi[2] + (1 - hi[2]) * 0.5, hi[3] + (1 - hi[3]) * 0.5, 0.95)
  if (look.men or 0) < 0 then
    o.front:SetTexCoord(1, 0, 0, 1)
  else
    o.front:SetTexCoord(0, 1, 0, 1)
  end
  if look.frost then
    o.frost:SetTexture(RL.DIR .. "fill_frostglass", "REPEAT", "CLAMP")
  end
  for _, t in ipairs(o.all) do
    t:Show()
  end
  o.body2:SetShown(look.tex2 ~= nil)
  o.bloom:SetShown(look.bloom ~= nil)
  o.soft:SetShown(look.soft ~= nil)
  o.front:SetShown(look.soft == nil)
  o.frost:SetShown(look.frost == true)
  o.housingKey = nil
end

local function Alpha2(look, now)
  if look.alpha2 == "pulse" then
    return 0.35 + 0.3 * (0.5 + 0.5 * sin(now * 2.1))
  elseif look.alpha2 == "slow" then
    return 0.2 + 0.1 * sin(now * 2)
  end
  return look.alpha2 or 0.4
end

-- Every frame while a liquid shows: its textures move, the front follows the spring (vel), the drawn parts.
-- opts: bubbles, sparkles, glass (the bar's effect switches).
function X.StepLiquid(o, now, dt, fillW, w, h, vel, opts)
  local look = o.look
  if not look then
    return
  end
  local k = h / UNITS
  local holder = o.holder
  -- the liquid spans the whole tube under its clipping frame, so it stays put as the level moves
  o.body:SetWidth(max(1, w))
  RL.FillCoords(o.body, w, h, UNITS, now * (look.scroll or 0))
  if look.tex2 then
    o.body2:SetWidth(max(1, w))
    RL.FillCoords(o.body2, w, h, UNITS, now * (look.scroll2 or 0) + 131)
    o.body2:SetAlpha(Alpha2(look, now))
  end
  o.shadeTop:SetHeight(h * 0.35)
  o.shadeBottom:SetHeight(h * 0.5)
  if look.soft then
    o.soft:SetWidth(max(0.01, min(fillW, look.soft * k)))
  end
  -- the front: a bright curve that leans and wobbles while the liquid moves
  local wob = min(3, math.abs(vel or 0) * 5) * sin(now * 14)
  local bulge = math.abs(look.men or 0) + wob * 0.6
  o.front:ClearAllPoints()
  o.front:SetPoint("CENTER", o.fill, "RIGHT", (look.men or 0) * 0.5 * k, 0)
  o.front:SetSize(max(2, (3.5 + bulge) * k), h)
  o.front:SetShown(look.soft == nil and fillW >= 2 and fillW < w - 1)
  o.bloom:ClearAllPoints()
  o.bloom:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, 16 * k)
  o.bloom:SetPoint("BOTTOMRIGHT", o.fill, "BOTTOMRIGHT", 0, -16 * k)
  o.bloom:SetShown(look.bloom ~= nil and fillW >= 1)
  -- the glass and the housing (placed again when the size changes)
  local key = floor(w + 0.5) .. ":" .. floor(h * 10 + 0.5) .. ":" .. (opts.glass and 1 or 0)
  if o.housingKey ~= key then
    o.housingKey = key
    RL.PlaceFrame(o.housing, holder, "tube_" .. (look.housing or "brass"), UNITS, w, h)
    RL.PlaceFrame(o.glass, holder, "glass", UNITS, w, h)
    for _, t in ipairs(o.glass) do
      t:SetShown(opts.glass and w > 64 * k)
    end
    if look.frost then
      RL.FillCoords(o.frost, w, h, UNITS, 0)
    end
  end
  -- what moves inside
  local view, over = o.view, o.over
  view.k, over.k = k, k
  RL.Begin(view)
  RL.Begin(over)
  local p = o.parts or {}
  local W = fillW / k -- the liquid's length in units
  if p.bubbles and opts.bubbles then
    local col = look.bubbles.col or { 230, 245, 255 }
    for _, b in ipairs(p.bubbles) do
      b.v = b.v - b.s * dt
      if b.v < -0.1 then
        b.v, b.u = 1.1, math.random()
      end
      RL.Sprite(view, 2, "bubble", "BLEND", b.u * W + sin(now * 3 + b.w) * 0.8, b.v * UNITS, b.r * 2.4, b.r * 2.4, 0,
        col[1] / 255, col[2] / 255, col[3] / 255, 0.6)
    end
  end
  if p.twinkles and opts.sparkles then
    local full = w / k
    for _, s in ipairs(p.twinkles) do
      local X0 = s.u * full
      if X0 < W then
        local a = 0.5 + 0.5 * sin(now * s.sp + s.ph)
        RL.Star(view, 3, X0, s.v * UNITS, s.s * a, look.twinkles.col, a)
      end
    end
  end
  for _, c in ipairs(p.chunks or {}) do
    RL.Sprite(view, 2, "chunk", "BLEND", c.u * W, c.v * UNITS + sin(now + c.u * 9), c.r * 2.4, c.r * 2, c.a + now * c.s * 20, 0.88, 0.95, 1, 0.8)
  end
  for _, s in ipairs(p.specks or {}) do
    local x = s.u * W + sin(now * 0.4 + s.v * 9) * 1.5
    local y = s.v * UNITS + sin(now * 0.3 + s.u * 7) * 0.6
    if s.d then
      RL.Sprite(view, 2, "glow", "BLEND", x, y, s.r * 2.6, s.r * 2.6, 0, 0.24, 0.1, 0, 0.7)
    else
      RL.Sprite(view, 2, "glow", "ADD", x, y, s.r * 2.6, s.r * 2.6, 0, 1, 0.94, 0.7, 0.8)
    end
  end
  if look.wisps then
    for r = 0, 1 do
      local px, py
      for xs = 0, W, 5 do
        local y = UNITS / 2 + sin(xs * 0.04 - now * 3 + r * 2.4) * UNITS * 0.28
        if px then
          RL.Line(view, 3, px, py, xs, y, 3.6, 0.47, 1, 0.86, 0.14)
          RL.Line(view, 3, px, py, xs, y, 1.4, 0.75, 1, 0.94, 0.5)
        end
        px, py = xs, y
      end
    end
  end
  if look.slope and fillW > 2 and fillW < w - 2 then -- sand trickling onto its slope
    local sx = W - look.slope * 0.7
    for i = 0, 13 do
      local y = 1 + ((now * 70 + i * 2.3) % 9)
      RL.Sprite(over, 0, "color", "BLEND", sx + sin(i * 7 + now * 30) * 0.5, y, 0.7, 1.4, 0, 0.91, 0.81, 0.59, 0.9)
    end
  end
  RL.Finish(view)
  RL.Finish(over)
end

-- The bar ---------------------------------------------------------------------------------------------------------

-- The plain liquid's parts that a realistic one replaces (and back).
local function PlainParts(shown)
  for _, list in ipairs({ parts.outer, parts.ring }) do
    for _, t in ipairs(list) do
      t:SetShown(shown)
    end
  end
  parts.track:SetShown(shown)
  parts.body:SetShown(shown)
  parts.wave:SetShown(shown)
  parts.surface:SetShown(shown)
  parts.meniscus:SetAlpha(shown and 1 or 0)
end

-- Shows the chosen liquid on the bar (from Paint), or the plain liquid again.
function X.RealPaint()
  local look = X.RealLook()
  st.real = look
  if not look then
    if rp then
      X.PaintLiquid(rp, nil)
      PlainParts(true)
    end
    return
  end
  if not rp then
    rp = X.NewLiquid(X.holder, parts.fill, parts.top)
    X.liquid = rp
  end
  PlainParts(false)
  local tint
  if look.tint == "standing" and st.data and st.data.kind == "rep" then
    tint = X.StandingColor(st.data.reaction)[2]
  end
  X.PaintLiquid(rp, look, tint)
end

function X.RealStep(now, dt, fillW, w, h)
  if st.real and rp then
    X.StepLiquid(rp, now, dt, fillW, w, h, st.vel, X.DB())
  end
end
