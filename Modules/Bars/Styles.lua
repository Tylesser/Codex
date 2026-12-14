local addonName, ns = ...
local L = ns.L

-- Cast bar looks (2026-12-13, the user's "add all" after the cast bar design canvas
-- https://claude.ai/artifact/PVPwKkQXBCrHoDcqzVigMe), part 1: the looks and which spell gets which. No frames here
-- (FX.lua draws a look on a bar, CastBars.lua puts it on the game's cast bars).
-- Shared byte for byte by Codex (Modules/Bars, module "castbars") and Tylesser - Spellweave: change one, copy it to
-- the other. The host sets ns.castbars before these files load: MEDIA (the art folder), HostDB(defaults),
-- Accent() (r, g, b), Font(fontString, size), and optional Changed() / OnEnabled().
--
-- A look: fill (three colours, dark to bright towards the moving edge; vertical = top to bottom), pattern (a tiling
-- picture over the fill, scrolled), edge (pictures riding the fill's moving end), line (a bright line there),
-- particles (where: the edge, along the fill, or under the bar), track (pictures on the empty part), and for the
-- ornate looks frame (a coloured ring, a glow and end caps). light: the finish flash's colour.
-- Spells are matched by ID: a table of reference spells (first ranks, Classic's IDs) whose names the game gives
-- (C_Spell.GetSpellName), so every rank and every client language matches; a spell no table knows gets the
-- "theme" look. Crafts come from the cast's own trade skill flag.

local CB = ns.castbars or {}
ns.castbars = CB

local MEDIA = assert(CB.MEDIA, "cast bar looks: the host sets ns.castbars.MEDIA first")
local SPARK = MEDIA .. "spr_spark"

local function C(r, g, b)
  return { r / 255, g / 255, b / 255 }
end
CB.C = C

-- Particle defaults: file, size range, period range (seconds), motion (FX.lua MOTIONS).
local function Embers(colors, count, glow)
  return { where = "edge", file = MEDIA .. "spr_ember", count = count or 12, size = { 2, 4 }, period = { 0.7, 1.4 },
    motion = "rise", colors = colors, glow = glow }
end
local function Twinkles(colors, count, size)
  return { where = "fill", file = SPARK, count = count or 8, size = size or { 4, 6 }, period = { 1, 2.2 },
    motion = "twinkle", colors = colors, add = true }
end

CB.STYLES = {
  -- Spell schools (simple) ---------------------------------------------------------------------------------
  fire = { group = "school", name = L["Fire"],
    fill = { C(74, 16, 3), C(184, 54, 10), C(245, 158, 11) },
    pattern = { file = "pat_embers", tile = { 32, 16 }, rise = -14, alpha = 0.85, color = C(255, 226, 140), add = true },
    edge = { { file = MEDIA .. "spr_flame", w = 12, h = 30, y = 6, motion = "flicker", speed = 6, color = C(255, 214, 120), add = true } },
    light = C(255, 247, 214) },
  frost = { group = "school", name = L["Frost"],
    fill = { C(12, 47, 77), C(43, 143, 209), C(207, 238, 255) },
    pattern = { file = "pat_facets", tile = { 48, 24 }, alpha = 0.22 },
    line = C(224, 247, 255),
    edge = { { file = MEDIA .. "spr_shard", w = 20, h = 20, motion = "spin", speed = 0.4, color = C(240, 251, 255) } },
    light = C(224, 247, 255) },
  arcane = { group = "school", name = L["Arcane"],
    fill = { C(46, 10, 82), C(139, 63, 217), C(240, 179, 255) },
    pattern = { file = "pat_runes", tile = { 20, 10 }, band = 8, scroll = 20, alpha = 0.5 },
    edge = { { file = MEDIA .. "spr_diamond", w = 16, h = 16, motion = "spin", speed = 0.6, color = C(253, 244, 255) } },
    light = C(250, 232, 255) },
  shadow = { group = "school", name = L["Shadow"],
    fill = { C(13, 4, 20), C(63, 19, 102), C(124, 47, 192) },
    pattern = { file = "pat_smoke", tile = { 48, 24 }, scroll = 7, alpha = 0.55, color = { 0, 0, 0 } },
    edge = { { file = MEDIA .. "spr_glow", w = 20, h = 32, motion = "pulse", speed = 0.8, color = C(216, 180, 254), add = true } },
    light = C(216, 180, 254) },
  holy = { group = "school", name = L["Holy"],
    fill = { C(107, 58, 6), C(224, 168, 32), C(255, 244, 194) },
    pattern = { file = "pat_sheen", tile = { 80, 24 }, scroll = 50, alpha = 0.6, add = true },
    edge = { { file = MEDIA .. "spr_star4", w = 24, h = 24, motion = "pulse", speed = 1.1, color = C(255, 251, 230), add = true } },
    light = C(255, 251, 230) },
  nature = { group = "school", name = L["Nature"],
    fill = { C(15, 61, 31), C(47, 158, 79), C(197, 240, 107) },
    pattern = { file = "pat_veins", tile = { 48, 24 }, alpha = 0.22 },
    edge = { { file = MEDIA .. "spr_leaf", w = 16, h = 16, motion = "sway", speed = 0.7, color = C(187, 247, 208) } },
    light = C(236, 252, 203) },
  physical = { group = "school", name = L["Physical"],
    fill = { C(43, 47, 54), C(125, 133, 144), C(229, 231, 235) },
    pattern = { file = "pat_brushed", tile = { 48, 24 }, alpha = 0.12 },
    line = C(255, 255, 255), lineWidth = 3,
    light = C(255, 255, 255) },
  theme = { group = "school", name = L["Theme colour"], theme = true,
    pattern = { file = "pat_sheen", tile = { 80, 24 }, scroll = 30, alpha = 0.25, add = true },
    line = C(255, 255, 255), lineWidth = 2 },

  -- What you are doing ------------------------------------------------------------------------------------------
  hearth = { group = "activity", name = L["Hearthstone"],
    fill = { C(8, 52, 61), C(18, 127, 143), C(126, 232, 245) },
    pattern = { file = "pat_smoke", tile = { 32, 16 }, scroll = 25, alpha = 0.3, add = true },
    track = { { file = MEDIA .. "spr_house", w = 14, h = 14, right = 5, color = C(165, 243, 252), alpha = 0.8 } },
    edge = { { file = MEDIA .. "spr_swirl", w = 22, h = 22, motion = "spin", speed = 0.8, color = C(236, 254, 255) } },
    light = C(207, 250, 254) },
  mount = { group = "activity", name = L["Mount"],
    fill = { C(58, 36, 18), C(138, 90, 43), C(231, 197, 143) },
    pattern = { file = "pat_hoof", tile = { 40, 20 }, alpha = 0.7, color = C(40, 22, 8) },
    edge = { { file = MEDIA .. "spr_puff", w = 22, h = 22, motion = "puff", speed = 1.4, color = C(245, 222, 179) } },
    light = C(245, 222, 179) },
  fishing = { group = "activity", name = L["Fishing"], vertical = true,
    fill = { C(42, 106, 168), C(22, 62, 107), C(11, 35, 64) },
    pattern = { file = "pat_ripple", tile = { 20, 5 }, band = 5, top = 3, scroll = 6, alpha = 0.8, color = C(191, 219, 254) },
    edge = { { file = MEDIA .. "spr_bobber", w = 12, h = 26, y = 4, motion = "bob", speed = 0.9, tinted = false } },
    light = C(191, 219, 254) },
  craft = { group = "activity", name = L["Crafting"],
    fill = { C(59, 42, 18), C(154, 106, 34), C(242, 198, 109) },
    pattern = { file = "pat_sheen", tile = { 80, 24 }, scroll = 25, alpha = 0.2, add = true },
    particles = { { where = "edge", file = SPARK, count = 8, size = { 3, 6 }, period = { 0.25, 0.5 },
      motion = "burst", colors = { C(255, 247, 214), C(253, 230, 138), C(251, 191, 36) }, add = true } },
    light = C(253, 230, 138) },
  mining = { group = "activity", name = L["Mining"],
    fill = { C(38, 38, 43), C(90, 90, 99), C(154, 154, 166) },
    pattern = { file = "pat_cracks", tile = { 48, 24 }, alpha = 0.5, color = C(242, 198, 109) },
    line = C(253, 230, 138), lineWidth = 4, linePulse = true,
    light = C(253, 230, 138) },
  herb = { group = "activity", name = L["Herb gathering"],
    fill = { C(28, 58, 18), C(79, 138, 42), C(167, 208, 106) },
    pattern = { file = "pat_veins", tile = { 48, 24 }, alpha = 0.2 },
    edge = { { file = MEDIA .. "spr_leaf", w = 16, h = 16, motion = "sway", speed = 0.8, color = C(190, 242, 100) } },
    light = C(236, 252, 203) },
  skinning = { group = "activity", name = L["Skinning"],
    fill = { C(54, 32, 18), C(122, 78, 44), C(196, 150, 104) },
    pattern = { file = "pat_brushed", tile = { 48, 24 }, alpha = 0.18 },
    line = C(255, 236, 210), lineWidth = 3,
    light = C(255, 236, 210) },
  opening = { group = "activity", name = L["Opening"],
    fill = { C(31, 26, 20), C(75, 61, 40), C(138, 112, 68) },
    marks = { 0.2, 0.4, 0.6, 0.8 }, markColor = C(240, 194, 79),
    edge = { { file = MEDIA .. "spr_keyring", w = 16, h = 16, motion = "none", color = C(240, 194, 79) },
      { file = MEDIA .. "spr_glow", w = 26, h = 26, motion = "pulse", speed = 1, color = C(240, 194, 79), add = true, alpha = 0.5 } },
    light = C(253, 230, 138) },
  firstaid = { group = "activity", name = L["First Aid"], vertical = true,
    fill = { C(245, 236, 217), C(232, 220, 196), C(216, 200, 166) },
    pattern = { file = "pat_stitch", tile = { 10, 3 }, band = 2, alpha = 1, color = C(185, 28, 28) },
    light = C(254, 202, 202) },

  -- Ornate (frame, end caps, particles) -------------------------------------------------------------------------
  inferno = { group = "ornate", name = L["Inferno"],
    fill = { C(61, 10, 2), C(168, 48, 10), C(255, 160, 50) },
    pattern = { file = "pat_sheen", tile = { 80, 22 }, scroll = 66, alpha = 0.35, add = true, color = C(255, 230, 160) },
    edge = { { file = MEDIA .. "spr_flame", w = 16, h = 40, y = 8, motion = "flicker", speed = 7, color = C(255, 214, 120), add = true } },
    particles = { Embers({ C(255, 227, 161), C(255, 169, 77), C(255, 244, 214), C(255, 122, 26) }, 14),
      Twinkles({ C(255, 207, 112) }, 8, { 3, 5 }) },
    frame = { ring = C(163, 65, 15), glow = C(255, 110, 20), caps = "cap_flame", capColor = C(194, 65, 12) },
    light = C(255, 247, 214) },
  glacier = { group = "ornate", name = L["Glacier"],
    fill = { C(7, 28, 51), C(30, 111, 176), C(191, 232, 255) },
    pattern = { file = "pat_facets", tile = { 48, 24 }, alpha = 0.22 },
    line = C(240, 251, 255),
    particles = { { where = "edge", file = MEDIA .. "spr_puff", count = 7, size = { 10, 18 }, period = { 1.4, 2.2 },
      motion = "drift", colors = { C(224, 242, 255) }, alpha = 0.45 },
      { where = "fill", file = MEDIA .. "spr_ember", count = 12, size = { 2, 3 }, period = { 1.8, 3 }, motion = "fall",
        colors = { C(240, 249, 255) } } },
    frame = { ring = C(124, 196, 238), glow = C(125, 211, 252), caps = "cap_crystal", capColor = C(186, 230, 253) },
    light = C(224, 247, 255) },
  void = { group = "ornate", name = L["Void Maw"],
    fill = { C(5, 2, 8), C(42, 11, 69), C(107, 33, 168) },
    pattern = { file = "pat_smoke", tile = { 40, 20 }, scroll = 10, alpha = 0.6, color = { 0, 0, 0 } },
    edge = { { file = MEDIA .. "spr_hole", w = 22, h = 22, motion = "spin", speed = 0.25, tinted = false } },
    particles = { { where = "edge", file = MEDIA .. "spr_ember", count = 12, size = { 2, 3 }, period = { 0.8, 1.4 },
      motion = "suck", colors = { C(216, 180, 254), C(192, 132, 252), C(245, 208, 254) } } },
    frame = { ring = C(76, 29, 149), glow = C(147, 51, 234), glowPulse = true, caps = "cap_thorn", capColor = C(59, 7, 100) },
    light = C(216, 180, 254) },
  radiance = { group = "ornate", name = L["Radiance"],
    fill = { C(90, 49, 4), C(217, 162, 27), C(255, 246, 207) },
    pattern = { file = "pat_sheen", tile = { 80, 22 }, scroll = 50, alpha = 0.55, add = true },
    edge = { { file = MEDIA .. "spr_rays", w = 64, h = 64, motion = "spin", speed = 0.16, color = C(255, 243, 196), add = true, alpha = 0.55 },
      { file = MEDIA .. "spr_ring_dash", w = 18, h = 18, motion = "spin", speed = 0.33, color = C(255, 247, 214) } },
    particles = { { where = "edge", file = MEDIA .. "spr_ember", count = 8, size = { 2, 4 }, period = { 1.4, 2.2 },
      motion = "rise", colors = { C(255, 243, 196) }, glow = true } },
    frame = { ring = C(212, 167, 44), glow = C(253, 230, 138), caps = "cap_star", capColor = C(253, 230, 138) },
    light = C(255, 251, 230) },
  storm = { group = "ornate", name = L["Stormcaller"],
    fill = { C(10, 20, 48), C(29, 78, 216), C(147, 197, 253) },
    pattern = { file = "pat_lightning", tile = { 64, 22 }, alpha = 1, flicker = true, add = true, color = C(239, 246, 255) },
    edge = { { file = MEDIA .. "spr_bolt", w = 14, h = 40, motion = "zap", speed = 1.3, color = C(224, 242, 254), add = true },
      { file = MEDIA .. "spr_bolt", w = 16, h = 36, x = -4, motion = "zap", speed = 1.1, phase = 0.4, color = C(147, 197, 253), add = true } },
    particles = { Twinkles({ C(224, 242, 254), C(255, 255, 255) }, 8, { 3, 5 }) },
    frame = { ring = C(59, 130, 246), glow = C(96, 165, 250), caps = "cap_bolt", capColor = C(147, 197, 253) },
    light = C(239, 246, 255) },
  magma = { group = "ornate", name = L["Magma"],
    fill = { C(42, 13, 4), C(60, 18, 6), C(74, 22, 6) },
    pattern = { file = "pat_seams", tile = { 40, 20 }, alpha = 1, pulse = true, add = true, color = C(255, 120, 0) },
    edge = { { file = MEDIA .. "spr_glow", w = 18, h = 26, motion = "pulse", speed = 1.4, color = C(255, 138, 0), add = true } },
    particles = { { where = "below", file = MEDIA .. "spr_drop", count = 7, size = { 3, 5 }, ratio = 1.5, period = { 1, 1.8 },
      motion = "drip", colors = { C(255, 138, 0), C(255, 179, 0) } } },
    frame = { ring = C(87, 83, 78), glow = C(234, 88, 12), caps = "cap_rock", capColor = C(68, 64, 60) },
    light = C(255, 220, 160) },
  tide = { group = "ornate", name = L["Tidecaller"], vertical = true,
    fill = { C(34, 163, 196), C(14, 95, 122), C(6, 40, 58) },
    pattern = { file = "pat_ripple", tile = { 20, 5 }, band = 5, top = 2, scroll = 7, alpha = 0.9, color = C(207, 250, 254) },
    edge = { { file = MEDIA .. "spr_meniscus", w = 10, h = 26, motion = "pulse", speed = 1.2, color = C(255, 255, 255), add = true } },
    particles = { { where = "fill", file = MEDIA .. "spr_bubble", count = 12, size = { 3, 5 }, period = { 1.2, 2.2 },
      motion = "bubble", colors = { C(219, 234, 254) } } },
    frame = { ring = C(20, 184, 166), glow = C(45, 212, 191), caps = "cap_drop", capColor = C(14, 116, 144) },
    light = C(207, 250, 254) },
  starfall = { group = "ornate", name = L["Starfall"],
    fill = { C(11, 16, 48), C(49, 46, 129), C(165, 180, 252) },
    edge = { { file = MEDIA .. "spr_crescent", w = 16, h = 16, motion = "none", color = C(238, 242, 255) },
      { file = MEDIA .. "spr_ember", w = 4, h = 4, motion = "orbit", speed = 0.45, radius = 14, color = C(224, 231, 255) },
      { file = MEDIA .. "spr_ember", w = 3, h = 3, motion = "orbit", speed = 0.45, radius = 14, phase = 0.5, color = C(255, 255, 255) } },
    particles = { Twinkles({ C(255, 255, 255), C(224, 231, 255), C(199, 210, 254) }, 16, { 3, 5 }) },
    frame = { ring = C(165, 180, 252), glow = C(165, 180, 252), caps = "cap_crescent", capColor = C(199, 210, 254) },
    light = C(238, 242, 255) },
  fel = { group = "ornate", name = L["Felblaze"],
    fill = { C(6, 43, 10), C(31, 143, 42), C(182, 255, 92) },
    pattern = { file = "pat_smoke", tile = { 40, 20 }, scroll = 20, alpha = 0.45, color = { 0, 0, 0 } },
    edge = { { file = MEDIA .. "spr_flame", w = 16, h = 40, y = 8, motion = "flicker", speed = 8, color = C(190, 255, 120), add = true } },
    particles = { Embers({ C(236, 252, 203), C(163, 230, 53), C(74, 222, 128) }, 10),
      { where = "edge", file = MEDIA .. "spr_puff", count = 4, size = { 10, 14 }, period = { 1.4, 2 }, motion = "drift",
        colors = { C(10, 20, 8) }, alpha = 0.6, dark = true } },
    frame = { ring = C(63, 98, 18), glow = C(132, 204, 22), caps = "cap_flame", capColor = C(22, 101, 52) },
    light = C(236, 252, 203) },
  orrery = { group = "ornate", name = L["Orrery"],
    fill = { C(34, 6, 63), C(126, 34, 206), C(240, 171, 252) },
    pattern = { file = "pat_runes", tile = { 20, 10 }, band = 8, scroll = 20, alpha = 0.5 },
    edge = { { file = MEDIA .. "spr_ring_dash", w = 34, h = 34, motion = "spin", speed = 0.25, color = C(245, 208, 254) },
      { file = MEDIA .. "spr_ring_dot", w = 22, h = 22, motion = "spin", speed = -0.4, color = C(240, 171, 252) },
      { file = MEDIA .. "spr_glow", w = 12, h = 12, motion = "pulse", speed = 1.2, color = C(255, 255, 255), add = true } },
    particles = { Twinkles({ C(245, 208, 254), C(255, 255, 255) }, 8, { 3, 5 }) },
    frame = { ring = C(168, 85, 247), glow = C(232, 121, 249), caps = "cap_ring", capColor = C(240, 171, 252) },
    light = C(250, 232, 255) },
  wild = { group = "ornate", name = L["Wildgrowth"],
    fill = { C(15, 61, 31), C(47, 158, 79), C(197, 240, 107) },
    pattern = { file = "pat_veins", tile = { 48, 24 }, alpha = 0.18 },
    vine = C(77, 124, 15),
    edge = { { file = MEDIA .. "spr_flower", w = 18, h = 18, y = 8, motion = "pulse", speed = 0.7, tinted = false } },
    particles = { { where = "vine", file = MEDIA .. "spr_leaf", count = 9, size = { 7, 9 }, period = { 1.4, 2.4 },
      motion = "sway", colors = { C(132, 204, 22), C(163, 230, 53) } } },
    frame = { ring = C(101, 163, 13), glow = C(163, 230, 53), caps = "cap_leaf", capColor = C(63, 98, 18) },
    light = C(236, 252, 203) },
  blossom = { group = "ornate", name = L["Blossom"],
    fill = { C(28, 58, 18), C(79, 138, 42), C(167, 208, 106) },
    pattern = { file = "pat_veins", tile = { 48, 24 }, alpha = 0.16 },
    particles = { { where = "edge", file = MEDIA .. "spr_petal", count = 10, size = { 5, 6 }, ratio = 0.5, period = { 1.4, 2.4 },
      motion = "tumble", colors = { C(251, 207, 232), C(249, 168, 212), C(252, 231, 243) } } },
    frame = { ring = C(157, 122, 82), glow = C(249, 168, 212), caps = "cap_flower", capColor = false },
    light = C(252, 231, 243) },

  -- Realistic (2026-12-13, the gallery https://claude.ai/artifact/CS8zAcdnuA9wXFwiNxkpsN): a fill baked from the
  -- gallery (Real/fill_<tex>, tiling, moved `scroll` units a second; tex2 a second layer over it), a frame of its own
  -- (Real/frame_<kind>), and what moves over the bar in RealCast.lua (CB.REAL[real]). trackColor = the empty part,
  -- glowColor = the light round the fill and its moving edge, line = a bright line at the edge.
  wildfire = { group = "real", name = L["Wildfire"], real = "wildfire", realFrame = "iron",
    tex = "coals_fire", scroll = 10, tex2 = "coals_fire", scroll2 = -16, tex2Flicker = true,
    trackColor = C(24, 12, 8), glowColor = C(255, 140, 40), light = C(255, 220, 160) },
  felpyre = { group = "real", name = L["Fel Pyre"], real = "felpyre", realFrame = "stone",
    tex = "coals_fel", scroll = 12, tex2 = "coals_fel", scroll2 = -20, tex2Flicker = true,
    trackColor = C(8, 18, 8), glowColor = C(110, 255, 60), light = C(210, 255, 160) },
  frostbite = { group = "real", name = L["Frostbite"], real = "frostbite", realFrame = "silver",
    tex = "ice", scroll = 3, line = C(230, 248, 255),
    trackColor = C(8, 16, 28), glowColor = C(150, 210, 255), light = C(224, 247, 255) },
  torrent = { group = "real", name = L["Arcane Torrent"], real = "arcane", realFrame = "gold",
    tex = "arcane", scroll = 30, trackColor = C(16, 6, 28), glowColor = C(190, 120, 255), light = C(240, 210, 255) },
  umbral = { group = "real", name = L["Umbral"], real = "umbral", realFrame = "iron",
    tex = "shadow", scroll = 8, tex2 = "shadow", scroll2 = -14, tex2Alpha = 0.35,
    trackColor = C(6, 3, 10), glowColor = C(150, 80, 230), light = C(216, 180, 254) },
  dawnlight = { group = "real", name = L["Dawnlight"], real = "dawn", realFrame = "gold", line = C(255, 250, 230),
    tex = "holy", scroll = 18, trackColor = C(30, 20, 8), glowColor = C(255, 210, 110), light = C(255, 248, 220) },
  overgrowth = { group = "real", name = L["Overgrowth"], real = "overgrowth", realFrame = "wood",
    tex = "moss", scroll = 0, trackColor = C(10, 16, 8), glowColor = C(170, 230, 110), light = C(230, 250, 200) },
  thunderhead = { group = "real", name = L["Thunderhead"], real = "thunderhead", realFrame = "iron", line = C(220, 240, 255),
    tex = "storm", scroll = 50, trackColor = C(6, 10, 20), glowColor = C(140, 200, 255), light = C(220, 240, 255) },
  lavaflow = { group = "real", name = L["Lava Flow"], real = "lavaflow", realFrame = "stone",
    tex = "lava", scroll = 5, tex2 = "lavaglow", scroll2 = 5, tex2Pulse = true,
    trackColor = C(18, 8, 6), glowColor = C(255, 110, 30), light = C(255, 200, 140) },
  breaker = { group = "real", name = L["Breaking Wave"], real = "wave", realFrame = "silver",
    tex = "water", scroll = 8, tex2 = "caustic", scroll2 = -22, tex2Alpha = 0.5,
    trackColor = C(4, 14, 24), glowColor = C(110, 200, 255), light = C(207, 250, 254) },
  plague = { group = "real", name = L["Plague"], real = "plague", realFrame = "iron",
    tex = "ooze", scroll = 4, trackColor = C(10, 12, 4), glowColor = C(150, 200, 60), light = C(210, 240, 150) },
  comet = { group = "real", name = L["Comet"], real = "comet", realFrame = "silver",
    tex = "nebula", scroll = 6, trackColor = C(4, 4, 16), glowColor = C(170, 190, 255), light = C(225, 232, 255) },
  homecoming = { group = "real", name = L["Homecoming"], real = "homecoming", realFrame = "gold", accent = C(70, 140, 255),
    tex = "hearth", scroll = 14, trackColor = C(6, 10, 22), glowColor = C(130, 180, 255), light = C(215, 235, 255) },
  forge = { group = "real", name = L["Forge"], real = "forge", realFrame = "iron",
    tex = "steel", scroll = 0, trackColor = C(14, 12, 12), glowColor = C(255, 160, 60), light = C(255, 230, 190) },
  sands = { group = "real", name = L["Sands of Time"], real = "sands", realFrame = "wood",
    tex = "sand", scroll = 0, trackColor = C(18, 12, 6), glowColor = C(240, 200, 130), light = C(250, 232, 190) },
  wisps = { group = "real", name = L["Spirit Wisps"], real = "wisps", realFrame = "stone",
    tex = "spirit", scroll = 12, trackColor = C(4, 14, 14), glowColor = C(120, 255, 220), light = C(200, 255, 240) },
}

-- The page's order.
CB.ORDER = {
  "fire", "frost", "arcane", "shadow", "holy", "nature", "physical", "theme",
  "hearth", "mount", "fishing", "craft", "mining", "herb", "skinning", "opening", "firstaid",
  "inferno", "glacier", "void", "radiance", "storm", "magma", "tide", "starfall", "fel", "orrery", "wild", "blossom",
  "wildfire", "felpyre", "frostbite", "torrent", "umbral", "dawnlight", "overgrowth", "thunderhead", "lavaflow", "breaker",
  "plague", "comet", "homecoming", "forge", "sands", "wisps",
}

-- The ornate look for each simple one (CB.Pick with the "ornate" mode). A spell's own entry may name another
-- ornate look (heals, lightning, the moon).
CB.ORNATE_OF = { fire = "inferno", frost = "glacier", arcane = "orrery", shadow = "void", holy = "radiance",
  nature = "wild", herb = "blossom" }

-- The realistic look for a simple or ornate one (CB.Pick with the "real" mode); a spell's own entry may name one
-- (its third part: drains, summons, resurrections, portals).
CB.REAL_OF = { fire = "wildfire", inferno = "wildfire", fel = "felpyre", frost = "frostbite", glacier = "frostbite",
  arcane = "torrent", orrery = "torrent", shadow = "umbral", void = "umbral", holy = "dawnlight", radiance = "dawnlight",
  nature = "overgrowth", wild = "overgrowth", herb = "overgrowth", blossom = "overgrowth", storm = "thunderhead",
  magma = "lavaflow", tide = "breaker", starfall = "comet", hearth = "homecoming", craft = "forge", mining = "forge" }

-- Reference spells: [spellID] = "simple", "simple/ornate" or "simple/ornate/realistic" (an empty ornate part = the
-- simple look's own; first ranks; every rank matches through the name).
CB.SPELLS = {
  -- mage
  [133] = "fire", [11366] = "fire", [2948] = "fire", [2120] = "fire", [116] = "frost", [10] = "frost",
  [5143] = "arcane", [118] = "arcane", [12051] = "arcane", [5504] = "arcane", [587] = "arcane", [759] = "arcane",
  [3561] = "arcane//homecoming", [3562] = "arcane//homecoming", [3563] = "arcane//homecoming", [3565] = "arcane//homecoming",
  [3566] = "arcane//homecoming", [3567] = "arcane//homecoming", [10059] = "arcane//homecoming", [11416] = "arcane//homecoming",
  [11417] = "arcane//homecoming", [11418] = "arcane//homecoming", [11419] = "arcane//homecoming", [11420] = "arcane//homecoming",
  -- warlock (fire in fel green)
  [686] = "shadow", [348] = "fire/fel", [6353] = "fire/fel", [5676] = "fire/fel", [5740] = "fire/fel",
  [1949] = "fire/fel", [1122] = "fire/fel/sands", [689] = "shadow//plague", [1120] = "shadow//plague", [5138] = "shadow//plague", [755] = "shadow",
  [5782] = "shadow", [5484] = "shadow", [710] = "shadow", [1098] = "shadow", [688] = "shadow//sands", [697] = "shadow//sands",
  [712] = "shadow//sands", [691] = "shadow//sands", [698] = "shadow//sands", [18540] = "shadow", [6201] = "shadow", [693] = "shadow",
  [6366] = "fire/fel", [2362] = "shadow", [126] = "shadow",
  -- priest
  [585] = "holy", [14914] = "holy", [2050] = "holy", [2054] = "holy", [2061] = "holy", [2060] = "holy", [596] = "holy",
  [2006] = "holy//wisps", [9484] = "holy", [724] = "holy", [8092] = "shadow", [15407] = "shadow", [8129] = "shadow",
  [605] = "shadow", [2096] = "shadow",
  -- paladin
  [635] = "holy", [19750] = "holy", [7328] = "holy//wisps", [24275] = "holy", [2878] = "holy", [2812] = "holy",
  -- druid (healing grows, Wrath and Starfire are the moon's)
  [5176] = "nature/starfall", [2912] = "arcane/starfall", [5185] = "nature", [8936] = "nature", [20484] = "nature//wisps",
  [740] = "nature", [16914] = "nature/starfall", [339] = "nature", [2637] = "nature", [2908] = "nature",
  [18960] = "nature/starfall",
  -- shaman (lightning, water heals)
  [403] = "nature/storm", [421] = "nature/storm", [331] = "nature/tide", [8004] = "nature/tide", [1064] = "nature/tide",
  [2008] = "nature/tide/wisps", [2645] = "nature/storm", [6196] = "nature/tide",
  -- hunter
  [19434] = "physical", [1510] = "arcane", [982] = "nature", [136] = "nature", [1513] = "nature", [1515] = "nature",
  [1002] = "nature",
  -- what you are doing
  [8690] = "hearth", [556] = "hearth", [7620] = "fishing", [2366] = "herb", [2575] = "mining", [8613] = "skinning",
  [3365] = "opening", [1804] = "opening", [746] = "firstaid", [13262] = "craft",
  -- every other cast and channel of the classes (tools/data/cast_spells.py, build 1.60.1.71346)
  -- warrior: Slam
  [1464] = "physical",
  -- paladin: Divine Light, Light's Vigil
  [458856] = "holy", [1310911] = "holy",
  -- hunter: Dismiss Pet, Eagle Eye, Sniper Shot
  [2641] = "physical", [6197] = "arcane", [1310687] = "physical",
  -- rogue: Disarm Trap
  [1842] = "physical",
  -- priest: Confounding Flash, Mind Sear, Mind Spike, Penance, Starshards, Vampiric Touch
  [1277455] = "holy", [413259] = "shadow", [431655] = "shadow", [402174] = "holy", [10797] = "arcane",
  [402668] = "shadow",
  -- shaman: Call of the Ancestors, Call of the Elements, Call of the Spirits, Healing Rain
  [66843] = "fire", [66842] = "fire", [66844] = "fire", [415236] = "nature",
  -- mage: Arcane Blast, Arcane Wrath, Balefire Bolt, Conjure Mana Citrine, Conjure Mana Jade, Conjure Mana Ruby, Frostfire Bolt, Mass Regeneration, Polymorph: Cow, Regeneration, Spellfrost Bolt, Teleport: Dalaran
  [400574] = "arcane", [1326079] = "arcane", [428878] = "fire", [10053] = "arcane", [3552] = "arcane",
  [10054] = "arcane", [401502] = "fire", [412510] = "arcane", [28270] = "arcane", [401417] = "arcane",
  [412532] = "frost", [1297659] = "arcane//homecoming",
  -- warlock: Chaos Bolt, Corruption, Incinerate, Portal of Summoning, Ritual of Doom Effect, Shadowflame, Summon Incubus, Wrack
  [403629] = "fire/fel", [172] = "shadow", [412758] = "fire/fel", [437169] = "shadow", [18541] = "physical",
  [426320] = "fire/fel", [713] = "shadow//sands", [1316697] = "shadow",
  -- druid: Nourish, Revive, Wild Growth
  [408247] = "nature", [437138] = "nature//wisps", [408120] = "nature",
}
-- Spells that open the class mounts (Summon Warhorse and friends; other mounts come from C_MountJournal).
CB.MOUNTS = { [13819] = true, [23214] = true, [5784] = true, [23161] = true }

-- Channels: seconds between ticks, by reference spell (the tick marks; ticks = duration / this).
CB.TICKS = {
  [689] = 1, [1120] = 3, [5138] = 1, [755] = 1, [5740] = 2, [1949] = 1, [15407] = 1, [5143] = 1, [10] = 1,
  [12051] = 2, [740] = 2, [16914] = 1, [1510] = 1, [136] = 1, [746] = 1,
  -- generated with the block above
  [10797] = 1, [401417] = 1, [412510] = 1, [413259] = 1, [1316697] = 1,
}

local function Readable(value)
  if type(value) == "nil" then
    return nil
  end
  if type(canaccessvalue) ~= "function" or canaccessvalue(value) then
    return value
  end
end
CB.Readable = Readable

local function SpellName(id)
  local fn = C_Spell and C_Spell.GetSpellName or GetSpellInfo
  if type(fn) ~= "function" then
    return nil
  end
  local ok, name = pcall(fn, id)
  name = ok and Readable(name)
  if type(name) == "string" and name ~= "" then
    return name
  end
end
CB.SpellName = SpellName

-- name -> entry and name -> tick seconds, built once from the reference IDs (the client's own names).
local byName, ticksByName
local function Names()
  if byName then
    return
  end
  byName, ticksByName = {}, {}
  for id, entry in pairs(CB.SPELLS) do
    local name = SpellName(id)
    if name and not byName[name] then
      byName[name] = entry
    end
  end
  for id, seconds in pairs(CB.TICKS) do
    local name = SpellName(id)
    if name then
      ticksByName[name] = seconds
    end
  end
end
function CB.ResetNames() -- (tests)
  byName, ticksByName = nil, nil
end

-- An entry's simple, ornate and realistic looks (the last two from CB.ORNATE_OF / CB.REAL_OF when not named).
local function Split(entry)
  local simple, ornate, real = entry:match("^([^/]+)/([^/]*)/(.+)$")
  if not simple then
    simple, ornate = entry:match("^([^/]+)/(.+)$")
  end
  simple = simple or entry
  if not ornate or ornate == "" then
    ornate = CB.ORNATE_OF[simple]
  end
  return simple, ornate, real or (ornate and CB.REAL_OF[ornate]) or CB.REAL_OF[simple]
end

local function IsMount(spellID)
  if CB.MOUNTS[spellID] then
    return true
  end
  local journal = C_MountJournal
  if type(journal) == "table" and type(journal.GetMountFromSpell) == "function" then
    local ok, mountID = pcall(journal.GetMountFromSpell, spellID)
    return ok and type(Readable(mountID)) == "number"
  end
  return false
end

-- What a cast is: its simple look, its ornate look and its realistic look (nil when it has none). spellID and name
-- may be secret (then nil here: "theme").
function CB.Classify(spellID, name, isTradeSkill)
  if Readable(isTradeSkill) == true then
    return "craft", nil, CB.REAL_OF.craft
  end
  spellID, name = Readable(spellID), Readable(name)
  if type(spellID) == "number" then
    local entry = CB.SPELLS[spellID]
    if entry then
      return Split(entry)
    end
    if IsMount(spellID) then
      return "mount"
    end
    if type(name) ~= "string" then
      name = SpellName(spellID)
    end
  end
  if type(name) == "string" then
    Names()
    local entry = byName[name]
    if entry then
      return Split(entry)
    end
  end
  return "theme"
end

-- Seconds between a channel's ticks (nil: no marks).
function CB.TickSeconds(spellID, name)
  Names()
  spellID, name = Readable(spellID), Readable(name)
  if type(spellID) == "number" and CB.TICKS[spellID] then
    return CB.TICKS[spellID]
  end
  if type(name) ~= "string" and type(spellID) == "number" then
    name = SpellName(spellID)
  end
  return type(name) == "string" and ticksByName[name] or nil
end

-- The look a cast gets under the page's choice: "simple" (match the spell), "ornate" (match the spell, the rich
-- looks where there are), "real" (match the spell, the realistic looks where there are, else the ornate),
-- "plain" (no look of ours: nil) or a look's key (every cast in that look).
function CB.Pick(mode, simple, ornate, real)
  if mode == "real" then
    return real or ornate or simple
  end
  if mode == "plain" then
    return nil
  end
  if mode == "simple" then
    return simple
  end
  if mode == "ornate" then
    return ornate or simple
  end
  if CB.STYLES[mode] then
    return mode
  end
  return simple
end
