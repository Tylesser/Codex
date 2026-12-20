local addonName, ns = ...
local L = ns.L

-- Proc glow, part 2: art beside your character while an ability procs (the user's ask, 2026-11-19: "like in retail
-- for Blade of Justice there are 2 swords"), on top of the glowing buttons.
--
-- Forever facts (forever branch of Gethe/wow-ui-source): Blizzard_FrameXML/SpellActivationOverlay.lua is there and
-- shows art on SPELL_ACTIVATION_OVERLAY_SHOW (spellID, overlayFileDataID, locationType, scale, r, g, b), but
-- Forever's spell data sends that for next to nothing: the side art never shows, while the buttons still light on
-- SPELL_ACTIVATION_OVERLAY_GLOW_SHOW (spellID). So Codex draws its own: for every proc that is lit (Codex's own list,
-- and every spell the game lights with the glow event), Codex's own piece for it, else the spell's icon on Codex's
-- ProcSide arc, else the arc alone, in the glow colour. (The game's own art files were a look of their own until
-- 2026-11-23; the user had that option removed.) Placement and animation follow the game's frame: a 204.8 square box at
-- the screen centre, sides 0.8 x 128x256 against its left and right edge (the right one mirrored), the top one over it,
-- a 0.2 s fade in, a 1.08 pulse every 0.5 s and a 0.1 s fade out. Several procs share the places by count
-- (A.Show): one = both sides, two = left and right, three = + top, four = + bottom (side art turned a quarter);
-- or all on one side (A.Side: left, right, top or bottom).
-- Whatever the game's own frame shows (SPELL_ACTIVATION_OVERLAY_SHOW) is left to it.
-- The "spell's icon" look (also what Codex art falls back to): the arc, with the proc's own icon three
-- times along it on each side (big in the middle, two smaller up and down the curve, soft round edges from the
-- ProcIconMask mask; the right side mirrored), so the art says which ability lit. Plain textures on a frame of
-- ours on UIParent: nothing secure, works in combat. The Codex pieces live (2026-11-29): particles move along the
-- arc (A.DUST) and the emblems' parts move (A.MOTION, ProcArtMotion.lua), see those sections.

local unpack = unpack or table.unpack
local Q = ns.qol
local P = Q.procglow
local A = {}
P.art = A

A.KEY, A.LOOK_KEY, A.SIZE_KEY, A.ALPHA_KEY = "procArt", "procArtLook", "procArtSize", "procArtAlpha"
A.SIDE_KEY = "procArtSide" -- both sides, or only the left / right / top / bottom one (a player's wish, 2026-11-23)
A.SIDE_EACH_KEY, A.SIDE_FOR_KEY = "procArtSideEach", "procArtSideFor" -- a side per ability (the same player, 2026-11-23)
A.LOOK_EACH_KEY, A.LOOK_FOR_KEY = "procArtLookEach", "procArtLookFor" -- an art per ability (the user, 2026-11-23)
A.COLOR_KEY, A.CUSTOM_KEY = "procArtColor", "procArtCustom" -- the tint of styles, arc and icon looks (2026-11-23)
A.COLOR_FOR_KEY = "procArtColorFor" -- [proc name] = { r, g, b }: a colour per ability (2026-11-24, with the art per ability)
-- 2026-11-24 (the user's "do all" of the suggestion list): the art only in combat, stacking procs building up (faint,
-- in steps), and its place (an offset from the screen's middle, moved with A.Mover / in Edit Mode)
A.COMBAT_KEY, A.BUILD_KEY, A.POS_KEY = "procArtCombat", "procArtBuild", "procArtPos"
-- Codex art pieces drawn in steps (branding/source/proc-codex-art.py STAGED; the user's wish, 2026-11-24: the inner
-- arc at one stack, both arcs at two, the emblem when the stacks are full): <key>_s1 / <key>_s2. Other looks build up
-- faintly instead (the round stack marks of the first version are gone: the user didn't like them).
A.STAGED = { heating_up = 2, echo_of_command = 2, echo_of_righteousness = 2, echo_of_justice = 2, echo_of_fury = 2,
  echo_of_light = 2, echo_of_wisdom = 2,
  arcane_blast = 3, -- [key] = steps before the full piece (Arcane Blast stacks to 4: a third step, the emblem's glow)
  maelstrom_weapon = 4 } -- (Maelstrom Weapon stacks to 5: a counter like Arcane Blast's, steps 1-4, full at 5)
local BRAND = ns.PROC_BRAND or "Codex" -- (the standalone: "Proc Glow")
local MEDIA = ns.PROC_MEDIA or ("Interface\\AddOns\\" .. addonName .. "\\Modules\\QoL\\Media\\")
A.ARC = MEDIA .. "ProcSide"
A.ICON_MASK = MEDIA .. "ProcIconMask"
A.LONG, A.SHORT = 256 * 0.8, 128 * 0.8
-- the icon look: { y, size, alpha } in the 128x256 side file, each just inside the arc (the circle round (230, 128)
-- with radius 190 that ProcSide.tga draws)
A.SPOTS = { { 128, 64, 1 }, { 52, 38, 0.7 }, { 204, 38, 0.7 } }
A.MAX = 4 -- procs shown at once (2026-11-22, the user's request: one proc on both sides; two = left and right; three
-- = left, right, top; four = left, right, top, bottom; more wait their turn: the first four lit show)
A.ROTATE = 2 -- (the old one-at-a-time rotation, 2026-11-20; kept for A.Rotate, no longer used by A.Update)

-- Clearcasting looks different per class.
A.CLEARCASTING = { MAGE = "arcane_missiles", DRUID = "omen" }

-- Styles (2026-11-23, the user's "generate more arts and let the user select between those arts"): one piece for any
-- proc, white, tinted in the glow colour (branding/source/proc-art-styles.py writes Media/ProcArt/style_<key>.tga).
-- { key, name, sample colour (the gallery's, while each proc keeps its own colour) }. The second eight (the user's
-- "more related to the game", the same day): weapons, claws and the schools of magic.
A.STYLES = { { "flames", L["Flames"], { 1, 0.45, 0.12 } }, { "runes", L["Runes"], { 0.45, 0.7, 1 } },
  { "feathers", L["Feathers"], { 1, 0.85, 0.45 } }, { "moons", L["Crescent moons"], { 0.7, 0.75, 1 } },
  { "lightning", L["Lightning"], { 0.3, 0.75, 1 } }, { "vines", L["Vines"], { 0.35, 0.85, 0.35 } },
  { "crystals", L["Crystal shards"], { 0.75, 0.45, 1 } }, { "stars", L["Stars"], { 0.85, 0.85, 1 } },
  { "swords", L["Swords"], { 1, 0.4, 0.2 } }, { "daggers", L["Daggers"], { 0.95, 0.9, 0.4 } },
  { "arrows", L["Arrows"], { 0.55, 0.85, 0.35 } }, { "claws", L["Claw marks"], { 0.95, 0.25, 0.2 } },
  { "skulls", L["Skulls"], { 0.6, 0.3, 0.95 } }, { "snowflakes", L["Snowflakes"], { 0.5, 0.8, 1 } },
  { "light", L["Rays of light"], { 1, 0.85, 0.35 } }, { "sigils", L["Arcane sigils"], { 0.8, 0.45, 1 } } }
A.styleKeys = {}
for _, style in ipairs(A.STYLES) do
  A.styleKeys["style:" .. style[1]] = style
end
-- The shows (2026-12-08, ProcShow.lua): per proc with Codex art two more arc designs and a realistic show
-- ("codexA", "codexB", "codexShow"; procs without them fall back like Codex art), twelve moving arc styles
-- ("anim:<id>", ProcShowArcs.lua) and fourteen realistic shows ("show:<id>", ProcShowFx.lua) for any proc.
local ART_NAME = ns.PROC_ART_NAME or L["Codex art"]
A.ANIM = { { "storm", L["Storm ribbon"] }, { "phoenix", L["Phoenix wing"] }, { "orrery", L["Orrery"] },
  { "runeriver", L["Rune river"] }, { "spiritflame", L["Spirit flames"] }, { "thornbloom", L["Blooming thorns"] },
  { "prisms", L["Floating prisms"] }, { "voidrift", L["Void rift"] }, { "comet", L["Comet"] },
  { "shockwave", L["Shockwave"] }, { "dragonscale", L["Dragon scales"] }, { "halowing", L["Halo wing"] } }
A.SHOWS = { { "fireblast", L["Fire blast"] }, { "runecircle", L["Summoning circle"] }, { "portal", L["Portal"] },
  { "pillar", L["Pillar of light"] }, { "strike", L["Lightning strike"] }, { "crystals", L["Crystal growth"] },
  { "wings", L["Wings unfold"] }, { "bladestorm", L["Blade storm"] }, { "crest", L["Crest slam"] },
  { "meteor", L["Meteor"] }, { "bloom", L["Arcane bloom"] }, { "frostnova", L["Frost nova"] },
  { "shadowsmoke", L["Shadow smoke"] }, { "totem", L["Totem rise"] } }
A.showKeys = {}
for _, entry in ipairs(A.ANIM) do
  A.showKeys["anim:" .. entry[1]] = entry
end
for _, entry in ipairs(A.SHOWS) do
  A.showKeys["show:" .. entry[1]] = entry
end
A.CODEX_LOOKS = { codexA = true, codexB = true, codexShow = true }
A.LOOKS = { { "codex", ART_NAME }, { "codexA", L["%s, design A"]:format(ART_NAME) },
  { "codexB", L["%s, design B"]:format(ART_NAME) }, { "codexShow", L["%s, burst in"]:format(ART_NAME) },
  { "icon", L["The spell's icon"] }, { "arc", L["A plain arc"] }, { title = L["Styles"] } }
for _, style in ipairs(A.STYLES) do
  A.LOOKS[#A.LOOKS + 1] = { "style:" .. style[1], style[2] }
end
A.LOOKS[#A.LOOKS + 1] = { title = L["Moving styles"] }
for _, entry in ipairs(A.ANIM) do
  A.LOOKS[#A.LOOKS + 1] = { "anim:" .. entry[1], entry[2] }
end
A.LOOKS[#A.LOOKS + 1] = { title = L["Bursting in"] }
for _, entry in ipairs(A.SHOWS) do
  A.LOOKS[#A.LOOKS + 1] = { "show:" .. entry[1], entry[2] }
end
-- a look this file knows
function A.KnownLook(look)
  return look == "codex" or look == "icon" or look == "arc" or A.styleKeys[look] ~= nil or A.showKeys[look] ~= nil
    or A.CODEX_LOOKS[look] == true
end

-- Codex art (the default look since 2026-11-20, the user's request): an original piece per proc Codex knows, the
-- arc in the proc's colours with its emblem (branding/source/proc-codex-art.py writes Media/ProcArt/<key>.tga, the
-- left side; the right one is the same file mirrored). Procs without a piece (what the game lights itself) get the
-- spell's icon on the arc. In gallery order: { key, proc name, class }.
A.CODEX_DIR = MEDIA .. "ProcArt\\"
A.CODEX = {
  { "overpower", "Overpower", "Warrior" }, { "revenge", "Revenge", "Warrior" }, { "execute", "Execute", "Warrior" },
  { "victory_rush", "Victory Rush", "Warrior" }, { "riposte", "Riposte", "Rogue" },
  { "counterattack", "Counterattack", "Hunter" }, { "mongoose_bite", "Mongoose Bite", "Hunter" },
  { "hammer_of_wrath", "Hammer of Wrath", "Paladin" },
  { "echo_of_command", "Echo of Command", "Paladin" }, { "echo_of_righteousness", "Echo of Righteousness", "Paladin" },
  { "echo_of_justice", "Echo of Justice", "Paladin" }, { "echo_of_fury", "Echo of Fury", "Paladin" },
  { "echo_of_light", "Echo of Light", "Paladin" }, { "echo_of_wisdom", "Echo of Wisdom", "Paladin" },
  { "shadow_trance", "Shadow Trance", "Warlock" }, { "clearcasting_mage", "Clearcasting", "Mage" },
  { "clearcasting_druid", "Clearcasting", "Druid" }, { "clearcasting_shaman", "Clearcasting", "Shaman" },
  { "missile_barrage", "Missile Barrage", "Mage" }, { "heating_up", "Heating Up", "Mage" },
  { "arcane_blast", "Arcane Blast", "Mage" },
  -- 2026-12-20: the procs competitors cover that Forever players can get from their talent trees
  { "maelstrom_weapon", "Maelstrom Weapon", "Shaman" }, { "fingers_of_frost", "Fingers of Frost", "Mage" },
  { "eclipse", "Eclipse", "Druid" }, { "infusion_of_light", "Infusion of Light", "Paladin" },
  { "decimation", "Decimation", "Warlock" },
}
A.codexKeys = {}
for _, entry in ipairs(A.CODEX) do
  A.codexKeys[entry[1]] = entry
end

A.SIZES = { { 0.8, L["Small"] }, { 1, L["Normal"] }, { 1.25, L["Large"] } }
A.ALPHAS = { { 0.4, "40 %" }, { 0.6, "60 %" }, { 0.8, "80 %" }, { 1, "100 %" } }
-- the shows' detail (ProcShow.lua X.Detail): the gallery's particles, soft glow and motion blur, or a lighter copy
A.DETAILS = { { 0.6, L["Lighter"] }, { 1, L["Full"] } }
A.SIDES = { { "both", L["Both sides"] }, { "topbottom", L["Top and bottom"] }, { "left", L["Left side only"] },
  { "right", L["Right side only"] }, { "top", L["Top only"] }, { "bottom", L["Bottom only"] } }
-- the two-place choices (a lone proc on both of its places): both sides, and above and below you (2026-11-24, the
-- user's request); a second proc then takes the places across
A.PAIRS = { both = { "left", "right" }, topbottom = { "top", "bottom" } }
A.COLOR_CHOICES = { { "proc", L["Each proc's own colour"] }, { "glow", L["The glow colour"] }, { "custom", L["Your colour"] } }
-- the option lists in ProcGlow.lua were made before this file ran: fill them in place
for name, list in pairs(P.artLists or {}) do
  for index, entry in ipairs(A[name] or {}) do
    list[index] = entry
  end
end

local function Readable(value)
  if issecretvalue and issecretvalue(value) then
    return false
  end
  return true
end

local function Num(value)
  return Readable(value) and type(value) == "number" and value or nil
end

local function Lower(text)
  return Readable(text) and type(text) == "string" and text:lower() or nil
end

local function SpellName(id)
  local name
  if C_Spell and C_Spell.GetSpellName then
    local ok, value = pcall(C_Spell.GetSpellName, id)
    name = ok and value or nil
  elseif GetSpellInfo then
    local ok, value = pcall(GetSpellInfo, id)
    name = ok and value or nil
  end
  return Readable(name) and type(name) == "string" and name or nil
end

local function Class()
  if type(UnitClass) ~= "function" then
    return nil
  end
  local ok, _, class = pcall(UnitClass, "player")
  return ok and Readable(class) and class or nil
end

-- The Codex art key for a proc name ("Clearcasting" is per class), or nil.
function A.CodexKey(name)
  local key = Lower(name)
  if not key then
    return nil
  end
  key = key:gsub("[^%w]+", "_")
  if key == "clearcasting" then
    key = "clearcasting_" .. (Class() or ""):lower()
  end
  return A.codexKeys[key] and key or nil
end

function A.On()
  return Q.DB()[A.KEY] ~= false
end

function A.Size()
  local value = Num(Q.DB()[A.SIZE_KEY])
  return value and math.max(0.5, math.min(2, value)) or 1
end

function A.Alpha()
  local value = Num(Q.DB()[A.ALPHA_KEY])
  return value and math.max(0.1, math.min(1, value)) or 0.8
end

-- "both", "topbottom", "left", "right", "top" or "bottom".
function A.Side()
  local value = Q.DB()[A.SIDE_KEY]
  return (A.ONE_SIDE[value] or A.PAIRS[value]) and value or "both"
end

-- The colours: tinted looks (styles, the arc, the icon's arc) take each proc's own colour by default (2026-11-23, the
-- user's "make them with their colours to give them a meaning"): the glow colour of its Codex art piece (the same
-- palette as branding/source/proc-codex-art.py), else a related proc's, else its class colour. "glow" = the proc glow
-- colour, "custom" = one picked in the game's colour picker (A.PickColor). Codex art pieces keep their own colours.
A.COLORS = {
  overpower = { 1.00, 0.36, 0.14 }, revenge = { 0.94, 0.43, 0.16 }, execute = { 0.82, 0.08, 0.12 },
  victory_rush = { 0.90, 0.71, 0.16 }, riposte = { 0.47, 0.67, 1.00 }, counterattack = { 0.90, 0.59, 0.16 },
  mongoose_bite = { 0.47, 0.82, 0.24 }, hammer_of_wrath = { 1.00, 0.77, 0.24 },
  echo_of_command = { 1.00, 0.59, 0.12 }, echo_of_righteousness = { 1.00, 0.81, 0.35 },
  echo_of_justice = { 0.35, 0.59, 1.00 }, echo_of_fury = { 0.94, 0.24, 0.12 }, echo_of_light = { 1.00, 0.89, 0.31 },
  echo_of_wisdom = { 0.27, 0.67, 0.94 }, shadow_trance = { 0.51, 0.16, 0.86 },
  clearcasting_mage = { 0.35, 0.47, 1.00 }, clearcasting_druid = { 0.24, 0.75, 0.35 },
  clearcasting_shaman = { 0.16, 0.71, 0.94 }, missile_barrage = { 0.78, 0.31, 1.00 }, heating_up = { 1.00, 0.38, 0.08 },
  arcane_blast = { 1.00, 0.27, 0.78 }, maelstrom_weapon = { 0.27, 0.43, 1.00 },
  fingers_of_frost = { 0.43, 0.84, 1.00 }, eclipse = { 0.59, 0.47, 1.00 }, infusion_of_light = { 1.00, 0.73, 0.36 },
  decimation = { 0.51, 0.87, 0.16 },
}
-- procs without a piece of ours that share one's meaning (lower case)
A.COLOR_LIKE = { ["blade of justice"] = "hammer_of_wrath", ["art of war"] = "hammer_of_wrath",
  ["exorcism"] = "hammer_of_wrath", ["pyroblast"] = "heating_up", ["hot streak"] = "heating_up",
  ["nightfall"] = "shadow_trance", ["shadow bolt"] = "shadow_trance", ["arcane missiles"] = "missile_barrage",
  ["unsealed wrath"] = "echo_of_command", ["lightning bolt"] = "maelstrom_weapon", ["ice lance"] = "fingers_of_frost",
  ["starfire"] = "eclipse", ["holy light"] = "infusion_of_light", ["soul fire"] = "decimation" }

function A.ColorMode()
  local value = Q.DB()[A.COLOR_KEY]
  return (value == "glow" or value == "custom") and value or "proc"
end

function A.CustomColor()
  local c = Q.DB()[A.CUSTOM_KEY]
  if type(c) == "table" and Num(c[1]) and Num(c[2]) and Num(c[3]) then
    return { c[1], c[2], c[3] }
  end
  return { 1, 0.82, 0.3 }
end

local function ClassColor()
  local class = Class()
  local get = C_ClassColor and C_ClassColor.GetClassColor
  if class and type(get) == "function" then
    local ok, color = pcall(get, class)
    if ok and type(color) == "table" and Num(color.r) then
      return { color.r, color.g, color.b }
    end
  end
  return nil
end

-- A proc's own colour (its name), or nil when it has none.
function A.ProcColor(name)
  local key = A.CodexKey(name) or A.COLOR_LIKE[Lower(name) or ""]
  return key and A.COLORS[key] or nil
end

-- The Art colour option's Reset (2026-11-24): each proc's own colour again, the picked colour forgotten.
function A.ResetColor()
  Q.DB()[A.CUSTOM_KEY] = nil
  Q.Set(A.COLOR_KEY, "proc") -- (its Changed repaints the art; the page and the gallery follow)
  A.PaintGallery()
end

-- An ability's own colour ({ r, g, b }), or nil: only while "Choose the art per ability" is on.
function A.ColorFor(name)
  local db = Q.DB()
  local list = db[A.LOOK_EACH_KEY] and type(name) == "string" and db[A.COLOR_FOR_KEY]
  local c = type(list) == "table" and list[name]
  if type(c) == "table" and Num(c[1]) and Num(c[2]) and Num(c[3]) then
    return { c[1], c[2], c[3] }
  end
  return nil
end

function A.SetColorFor(name, color)
  local db = Q.DB()
  db[A.COLOR_FOR_KEY] = type(db[A.COLOR_FOR_KEY]) == "table" and db[A.COLOR_FOR_KEY] or {}
  db[A.COLOR_FOR_KEY][name] = color and { color[1], color[2], color[3] } or nil
  if Q.RefreshPage then
    Q.RefreshPage()
  end
  A.Refresh()
end

-- The tint for a proc's styled / arc art: its own colour (per ability), else the Art colour option's.
function A.TintFor(name)
  local own = A.ColorFor(name)
  if own then
    return own
  end
  local mode = A.ColorMode()
  if mode == "custom" then
    return A.CustomColor()
  end
  if mode == "proc" then
    local own = A.ProcColor(name) or ClassColor()
    if own then
      return own
    end
  end
  return P.Color()
end

-- The game's colour picker for "Your colour" (or, with a proc name, that ability's own colour): every change shows
-- at once, Cancel puts the old colour back.
function A.PickColor(name)
  local picker = ColorPickerFrame
  if type(picker) ~= "table" or type(picker.SetupColorPickerAndShow) ~= "function" then
    return false
  end
  if name then
    local had = A.ColorFor(name)
    local start = had or A.TintFor(name)
    picker:SetupColorPickerAndShow({
      r = start[1], g = start[2], b = start[3], hasOpacity = false,
      swatchFunc = function()
        local r, g, b = picker:GetColorRGB()
        if Num(r) and Num(g) and Num(b) then
          A.SetColorFor(name, { r, g, b })
        end
      end,
      cancelFunc = function()
        A.SetColorFor(name, had)
      end,
    })
    return true
  end
  local db = Q.DB()
  local before = A.CustomColor()
  local beforeMode = db[A.COLOR_KEY]
  local function Changed()
    if Q.RefreshPage then
      Q.RefreshPage()
    end
    A.Refresh()
  end
  picker:SetupColorPickerAndShow({
    r = before[1], g = before[2], b = before[3], hasOpacity = false,
    swatchFunc = function()
      local r, g, b = picker:GetColorRGB()
      if Num(r) and Num(g) and Num(b) then
        db[A.CUSTOM_KEY] = { r, g, b }
        db[A.COLOR_KEY] = "custom"
        Changed()
      end
    end,
    cancelFunc = function()
      db[A.CUSTOM_KEY] = before
      db[A.COLOR_KEY] = beforeMode
      Changed()
    end,
  })
  return true
end

-- An ability's own art (a look, as A.Look), or nil: it follows A.Look(). Only while "Choose the art per ability" is
-- on.
function A.LookFor(name)
  local db = Q.DB()
  local own = db[A.LOOK_EACH_KEY] and type(name) == "string" and type(db[A.LOOK_FOR_KEY]) == "table"
    and db[A.LOOK_FOR_KEY][name]
  if type(own) == "string" and A.KnownLook(own) then
    return own
  end
  return nil
end

-- An ability's own side ("both", "topbottom", "left", "right", "top", "bottom"), or nil: it follows A.Side(). Only while
-- "Choose the side per ability" is on.
function A.SideFor(name)
  local db = Q.DB()
  local own = db[A.SIDE_EACH_KEY] and type(name) == "string" and type(db[A.SIDE_FOR_KEY]) == "table"
    and db[A.SIDE_FOR_KEY][name]
  if A.PAIRS[own] or A.ONE_SIDE[own] then
    return own
  end
  return nil
end

-- "codex", "icon", "arc" or "style:<key>". A saved "game" (the game's art, a look until 2026-11-23) becomes Codex
-- art.
function A.Look()
  local db = Q.DB()
  local value = db[A.LOOK_KEY]
  if value ~= "codex" and type(value) == "string" and A.KnownLook(value) then
    return value
  end
  if value ~= "codex" then
    db[A.LOOK_KEY] = "codex"
  end
  return "codex"
end

-- A spell's icon (file ID or path), or nil; secret = none.
local function Texture(spell)
  local get = C_Spell and C_Spell.GetSpellTexture
  if type(get) ~= "function" then
    get = GetSpellTexture
  end
  if type(get) ~= "function" or spell == nil then
    return nil
  end
  local ok, icon = pcall(get, spell)
  if not ok or not Readable(icon) then
    return nil
  end
  if (type(icon) == "number" and icon > 0) or (type(icon) == "string" and icon ~= "") then
    return icon
  end
  return nil
end

-- The icon of a proc: its spell ID when the game lit it, else the buff's or reactive ability's IDs from the proc
-- glow's lists, else its name (spells you know).
function A.IconFor(name, id)
  local icon = id and Texture(id)
  if icon then
    return icon
  end
  local key = Lower(name)
  if not key then
    return nil
  end
  P.Lookup()
  local aura = P.auraNames and P.auraNames[key]
  for _, auraID in ipairs(aura and aura.ids or {}) do
    icon = Texture(auraID)
    if icon then
      return icon
    end
  end
  for _, entry in ipairs(P.REACTIVE or {}) do
    if Lower(entry.name) == key then
      for _, spellID in ipairs(entry.ids) do
        icon = Texture(spellID)
        if icon then
          return icon
        end
      end
    end
  end
  return Texture(name)
end

-- A show's art for a look (ProcShow.lua), or nil: { show = definition, key, color (0-255), where = "sides" }. Shows
-- take the proc's tint (A.TintFor) unless they are a proc's own design.
function A.ShowArt(look, name)
  local X = A.fx
  if not X or type(look) ~= "string" then
    return nil
  end
  local def, own
  local id = look:match("^anim:(.+)$")
  if id then
    def = X.ARCS and X.ARCS[id]
  else
    id = look:match("^show:(.+)$")
    if id then
      def = X.FXDEFS and X.FXDEFS[id]
    elseif A.CODEX_LOOKS[look] then
      local key = A.CodexKey(name)
      if key and look == "codexShow" then
        def = X.FXDEFS and X.FXDEFS["p_" .. key]
      elseif key then
        def = X.ARCS and X.ARCS[key .. (look == "codexA" and "_a" or "_b")]
      end
      own = true
    end
  end
  if not def then
    return nil
  end
  local color
  if own or (def.col and not def.style and not A.showKeys["show:" .. (def.id or "")]) then
    color = def.col or def.glow
  else
    local tint = A.TintFor(name) or { 1, 1, 1 }
    color = { math.floor(tint[1] * 255 + 0.5), math.floor(tint[2] * 255 + 0.5), math.floor(tint[3] * 255 + 0.5) }
  end
  return { show = def, key = look .. "|" .. tostring(def.id), color = color, where = "sides", staged = def.staged }
end

-- The art for a proc (its name, and its spell ID when known): { file, where, tint, icon, key }. A style: its piece,
-- tinted; "codex": Codex's piece,
-- else the spell's icon on the arc; "icon": the icon on the arc (else the arc); "arc": the arc. The arc is tinted in the
-- glow colour. Every file is a side file (128x256, outer edge left).
function A.ArtFor(name, id)
  local look = A.LookFor(name) or A.Look()
  local show = A.ShowArt(look, name)
  if show then
    return show
  end
  if A.CODEX_LOOKS[look] then
    look = "codex" -- (a proc without the design: its Codex art, else its icon)
  end
  local style = A.styleKeys[look]
  if style then
    return { file = A.CODEX_DIR .. "style_" .. style[1], where = "sides", tint = true, key = look, color = A.TintFor(name) }
  end
  if look == "codex" then
    local codex = A.CodexKey(name)
    if codex then
      return { file = A.CODEX_DIR .. codex, where = "sides", key = "codex:" .. codex }
    end
    look = "icon" -- no piece of ours for it: the spell's icon on the arc
  end
  if look ~= "arc" then
    local icon = A.IconFor(name, id)
    if icon then
      return { file = A.ARC, where = "sides", tint = true, icon = icon, key = "icon", color = A.TintFor(name) }
    end
  end
  return { file = A.ARC, where = "sides", tint = true, key = "arc", color = A.TintFor(name) }
end

-- Moving particles on the Codex art (2026-11-29, the user's "can we make those sparkles in art moving?") -----------
-- The pieces' particles were baked into the files; branding/source/proc-codex-art.py now writes the pieces without
-- them, and four small white textures (Dust_spark / Dust_ember / Dust_mote, the shape filling a 12 px radius of 32,
-- and Dust_halo, the soft glow round each). The particles are drawn here and move in the side file's own coordinates
-- (128x256, the arc round (230, 128) with radius 190, as the art script draws it), so they follow the piece on every
-- place however it is turned or mirrored: a set inverts its region's eight tex coords. Embers rise along the arc,
-- sparks drift and twinkle as they turn, motes float with a slow sway; each lives a few seconds, fading in and out,
-- and fades towards the arc's ends. A core (the proc's colour, lightened) on a halo (its colour), both additive.
-- One driver frame steps every shown set; it hides (no OnUpdate) while none is shown, and a set's host showing again
-- wakes it.
A.DUST_DIR = A.CODEX_DIR .. "Dust_"
A.DUST = { -- [Codex piece] = particle kind (proc-codex-art.py ARTS; keep in step)
  overpower = "ember", revenge = "ember", execute = "ember", echo_of_fury = "ember", heating_up = "ember",
  victory_rush = "spark", riposte = "spark", counterattack = "spark", hammer_of_wrath = "spark",
  echo_of_command = "spark", echo_of_righteousness = "spark", echo_of_light = "spark", clearcasting_shaman = "spark",
  missile_barrage = "spark", arcane_blast = "spark", maelstrom_weapon = "spark", infusion_of_light = "spark",
  decimation = "ember",
  mongoose_bite = "mote", echo_of_justice = "mote", echo_of_wisdom = "mote", shadow_trance = "mote",
  clearcasting_mage = "mote", clearcasting_druid = "mote", fingers_of_frost = "mote", eclipse = "mote",
}
A.DUST_COUNT = { ember = 16, spark = 12, mote = 14 }
local DUST_CX, DUST_CY, DUST_R = 230, 128, 190
local TWO_PI = math.pi * 2
local dustDriver
local dustSets = {} -- [set] = true

-- A particle's new life: somewhere on the arc (`anywhere`), else where its drift brings it in.
local function DustSpawn(part, kind, anywhere)
  local rand = math.random
  part.r = DUST_R - 30 + rand() * 38
  part.value = 0.45 + rand() * 0.55
  part.phase = rand() * TWO_PI
  part.rate = 0.6 + rand() * 0.9
  part.life = 2.5 + rand() * 4
  part.age = 0
  if kind == "ember" then
    part.size, part.speed = 0.9 + rand() * 1.1, 6 + rand() * 8 -- (degrees a second: up the arc)
  elseif kind == "spark" then
    part.size, part.speed = 1.6 + rand() * 1.8, (rand() < 0.5 and -1 or 1) * (1.5 + rand() * 3)
  else
    part.size, part.speed = 0.8 + rand() * 1.0, 2 + rand() * 3
  end
  part.a = anywhere and (150 + rand() * 60) or (part.speed > 0 and 150 or 210)
end

-- A file point (u, v in 0-1) on the region: its place there (s, t in 0-1 from the top left), from the region's tex
-- coords (UL, LL, UR, LR: the file point at each corner).
function A.DustPoint(coords, u, v)
  local ax, ay = coords[5] - coords[1], coords[6] - coords[2] -- top left -> top right
  local bx, by = coords[3] - coords[1], coords[4] - coords[2] -- top left -> bottom left
  local det = ax * by - ay * bx
  if det == 0 then
    return u, v
  end
  local dx, dy = u - coords[1], v - coords[2]
  return (dx * by - dy * bx) / det, (ax * dy - ay * dx) / det
end

local function DustStep(set, elapsed)
  local region, host = set.region, set.host
  local w, h = region:GetWidth() or 0, region:GetHeight() or 0
  if w <= 0 or h <= 0 then
    w, h = host:GetWidth() or 0, host:GetHeight() or 0
  end
  if w <= 0 or h <= 0 then
    return
  end
  local scale = math.min(w, h) / 128 -- the file's short side is 128
  local strength = (region.GetAlpha and region:GetAlpha() or 1)
  local kind = set.kind
  for _, part in ipairs(set.parts) do
    if part.on then
      part.age = part.age + elapsed
      part.a = part.a + part.speed * elapsed
      if part.age >= part.life or part.a > 212 or part.a < 148 then
        DustSpawn(part, kind, true)
      end
      local r = part.r
      if kind == "mote" then
        r = r + 3 * math.sin(TWO_PI * part.rate * part.age * 0.5 + part.phase)
      end
      local angle = math.rad(part.a)
      local x, y = DUST_CX + r * math.cos(angle), DUST_CY + r * math.sin(angle)
      local fade = math.max(0, 1 - ((y - DUST_CY) / DUST_CY) ^ 2)
      -- a quick fade in and out (a quarter of its life each way), full in between: as bright as the baked ones were
      local life = math.max(0, math.min(1, 4 * math.min(part.age, part.life - part.age) / part.life))
      local alpha = part.value * fade * life
      if kind == "spark" then
        alpha = alpha * (0.7 + 0.3 * math.sin(TWO_PI * part.rate * part.age + part.phase))
      elseif kind == "ember" then
        alpha = alpha * (0.8 + 0.2 * math.sin(TWO_PI * 5 * part.age + part.phase))
      end
      if x < 6 or x > 122 or y < 18 or y > 238 then
        alpha = 0
      end
      local sx, sy = A.DustPoint(set.coords, x / 128, y / 256)
      local core = part.size * 3.2 * scale -- (the shape fills 24 of the texture's 32 px: 1.2 x the baked size)
      part.core:ClearAllPoints()
      part.core:SetPoint("CENTER", region, "TOPLEFT", sx * w, -sy * h)
      part.core:SetSize(core, core)
      part.core:SetAlpha(math.max(0, alpha) * strength)
      if kind == "spark" and part.core.SetRotation then
        part.core:SetRotation(part.phase + part.age * 0.8)
      end
      part.halo:ClearAllPoints()
      part.halo:SetPoint("CENTER", part.core, "CENTER")
      part.halo:SetSize(core * 2.4, core * 2.4)
      part.halo:SetAlpha(math.max(0, alpha) * strength)
    end
  end
end

local function DustTick(_, elapsed)
  local any = false
  for set in pairs(dustSets) do
    if set.key and set.host:IsVisible() then
      any = true
      set.step(set, math.min(elapsed or 0, 0.1))
    end
  end
  if not any and dustDriver then
    dustDriver:Hide()
  end
end
A.DustTick = DustTick

local function DustWake()
  if not dustDriver then
    dustDriver = CreateFrame("Frame")
    dustDriver:SetScript("OnUpdate", DustTick)
    A.dustDriver = dustDriver
  end
  dustDriver:Show()
end

-- A set of particles for `region` (a texture showing a Codex piece), drawn on `host` (the frame it is on).
function A.DustSet(host, region)
  local set = { host = host, region = region, parts = {}, step = DustStep }
  if host.HookScript then
    host:HookScript("OnShow", function()
      if set.key then
        DustWake()
      end
    end)
  end
  return set
end

-- Shows the particles of the Codex piece `key` (nil, or a piece without particles: none) on the set's region, whose
-- tex coords are `coords` (UL, LL, UR, LR).
local function SameCoords(a, b)
  if a == b then
    return true
  end
  if type(a) ~= "table" or type(b) ~= "table" then
    return false
  end
  for index = 1, 8 do
    if a[index] ~= b[index] then
      return false
    end
  end
  return true
end

function A.SetDust(set, key, coords)
  local kind = key and A.DUST[key]
  if not set or ((set.key or false) == (kind and key or false) and SameCoords(set.coords, coords)) then
    return -- (the same: the particles keep moving, never born again)
  end
  set.key, set.coords, set.kind = kind and key or nil, coords, kind
  local count = kind and A.DUST_COUNT[kind] or 0
  local color = kind and A.COLORS[key] or { 1, 1, 1 }
  for index = 1, math.max(count, #set.parts) do
    local part = set.parts[index]
    if index <= count then
      if not part then
        part = { halo = set.host:CreateTexture(nil, "OVERLAY", nil, 1),
          core = set.host:CreateTexture(nil, "OVERLAY", nil, 2) }
        pcall(part.halo.SetTexture, part.halo, A.DUST_DIR .. "halo")
        for _, texture in ipairs({ part.halo, part.core }) do
          if texture.SetBlendMode then
            texture:SetBlendMode("ADD")
          end
          texture:SetAlpha(0)
        end
        set.parts[index] = part
      end
      pcall(part.core.SetTexture, part.core, A.DUST_DIR .. kind)
      if part.core.SetRotation then
        part.core:SetRotation(0)
      end
      part.halo:SetVertexColor(color[1], color[2], color[3])
      part.core:SetVertexColor(color[1] + (1 - color[1]) * 0.7, color[2] + (1 - color[2]) * 0.7,
        color[3] + (1 - color[3]) * 0.7)
      DustSpawn(part, kind, true)
      part.age = math.random() * part.life -- (not all born at once)
      part.on = true
      part.core:Show()
      part.halo:Show()
    elseif part then
      part.on = false
      part.core:Hide()
      part.halo:Hide()
    end
  end
  if set.key then
    dustSets[set] = true
    DustWake()
  else
    dustSets[set] = nil
  end
end

-- Moving emblems (2026-11-29, the user's "can we add this kind of movement to any proc one? like move swords or
-- sparkles in stars or lightning") ---------------------------------------------------------------------------------
-- ProcArtMotion.lua (generated by branding/source/proc-codex-art.py, MOTION) lists each Codex piece's moving parts;
-- the piece file holds only the still part of its emblem. A part is a square texture centred on its pivot (x, y in
-- the side file), so a plain SetRotation turns it round that point. It is placed through the region's tex coords
-- like the particles (A.DustPoint) and takes the same eight tex coords (it shares the file's axes, so it is mirrored
-- and turned with the piece); turns go the other way where the piece is mirrored (the coords' determinant).
-- Motions: swing (degrees each way), spin (seconds a turn), bob (file px at its top), pulse (that much bigger at its
-- top), flame (a flicker of size and alpha), flicker (of alpha only: whole-arc layers of the styles), flash (one
-- bright moment a period: the claws one after another), bolt
-- (lightning: dim, flashing now and then, sometimes twice); period in seconds, phase 0-1.
A.MOTION = A.MOTION or {}

local function MotionSign(coords)
  local ax, ay = coords[5] - coords[1], coords[6] - coords[2]
  local bx, by = coords[3] - coords[1], coords[4] - coords[2]
  return (ax * by - ay * bx) < 0 and -1 or 1
end

local function MotionStep(set, elapsed)
  local region, host = set.region, set.host
  local w, h = region:GetWidth() or 0, region:GetHeight() or 0
  if w <= 0 or h <= 0 then
    w, h = host:GetWidth() or 0, host:GetHeight() or 0
  end
  if w <= 0 or h <= 0 then
    return
  end
  set.t = (set.t or 0) + elapsed
  local t, scale = set.t, math.min(w, h) / 128
  local strength = region.GetAlpha and region:GetAlpha() or 1
  for _, part in ipairs(set.parts) do
    local e = part.entry
    if part.on and e then
      local phase, period = e.phase or 0, e.period or 1
      local wave = math.sin(TWO_PI * (t / period + phase))
      local angle, grow, alpha, ox, oy = 0, 1, 1, 0, 0
      if e.swing then
        angle = e.swing * wave
      end
      if e.spin then
        angle = angle + 360 * (t / e.spin + phase)
      end
      if e.bob then
        local k = 0.5 + 0.5 * wave
        ox, oy = e.bob[1] * k, e.bob[2] * k
      end
      if e.pulse then
        grow = grow * (1 + e.pulse * (0.5 + 0.5 * wave))
      end
      if e.flame then
        local n = 0.5 * wave + 0.3 * math.sin(TWO_PI * (t / (period * 0.53) + phase * 1.7))
          + 0.2 * math.sin(TWO_PI * t / (period * 0.31))
        grow = grow * (1 + e.flame * n)
        alpha = alpha * (0.88 + 0.12 * n)
      end
      if e.flicker then
        local n = 0.5 * wave + 0.3 * math.sin(TWO_PI * (t / (period * 0.47) + phase * 2.3))
          + 0.2 * math.sin(TWO_PI * t / (period * 0.29))
        alpha = alpha * (1 - e.flicker * (0.5 + 0.5 * n))
      end
      if e.flash then
        local k = math.max(0, math.sin(TWO_PI * (t / period - phase))) ^ 2
        alpha = alpha * (e.flash[1] + (e.flash[2] - e.flash[1]) * k)
      end
      if e.bolt then
        part.nextFlash = part.nextFlash or (t + 0.4 + math.random() * 1.2)
        if t >= part.nextFlash then
          part.flashAt, part.twice = t, math.random() < 0.4
          part.nextFlash = t + 0.7 + math.random() * 2.2
        end
        local since = part.flashAt and (t - part.flashAt) or 99
        local k = math.max(0, 1 - since / 0.18)
        if part.twice and since > 0.22 then
          k = math.max(k, 1 - (since - 0.22) / 0.15)
        end
        k = math.max(0, math.min(1, k))
        alpha = alpha * (e.bolt + (1 - e.bolt) * k)
        grow = grow * (1 + 0.04 * k)
      end
      local fx, fy = A.UprightPoint(set.turn, e.x + ox, e.y + oy)
      local sx, sy = A.DustPoint(set.coords, fx / 128, fy / 256)
      local texture = part.texture
      texture:ClearAllPoints()
      texture:SetPoint("CENTER", region, "TOPLEFT", sx * w, -sy * h)
      local size = e.size * scale * grow
      texture:SetSize(size, size)
      if texture.SetRotation then
        texture:SetRotation(math.rad(angle) * set.sign)
      end
      texture:SetAlpha(math.max(0, alpha) * strength)
    end
  end
end
A.MotionStep = MotionStep

-- A set of moving parts for `region` (a texture showing a Codex piece), drawn on `host`; `sublevel` is the region's
-- own draw sublevel (parts go just above it, or just under it when `below`).
function A.MotionSet(host, region, layer, sublevel)
  local set = A.DustSet(host, region)
  set.step, set.layer, set.sublevel = MotionStep, layer or "ARTWORK", sublevel or 0
  return set
end

-- Shows the moving parts of the Codex piece `key` (nil, or a piece without parts: none) on the set's region, whose
-- tex coords are `coords` (UL, LL, UR, LR).
-- The parts' tint: an art style's (white, tinted in game like its piece, added) or none (a Codex piece's own colours).
function A.TintMotion(set, color)
  if not set then
    return
  end
  set.color = color
  for _, part in ipairs(set.parts) do
    if color then
      part.texture:SetVertexColor(color[1], color[2], color[3])
    else
      part.texture:SetVertexColor(1, 1, 1)
    end
    if part.texture.SetBlendMode then
      part.texture:SetBlendMode(color and "ADD" or "BLEND")
    end
  end
end

-- `color`: the tint of an art style (nil: a Codex piece, its own colours). `turn`: the piece is the upright copy
-- (A.Upright): the pivots move as its emblem did (A.UprightPoint) and the parts are drawn unturned.
function A.SetMotion(set, key, coords, color, turn)
  local list = key and A.MOTION[key]
  turn = list and turn or nil
  if not set or ((set.key or false) == (list and key or false) and SameCoords(set.coords, coords)
    and (set.turn or false) == (turn or false)) then
    A.TintMotion(set, color) -- (the same: the parts keep moving; a colour change only paints them)
    return
  end
  set.key, set.coords, set.t, set.turn = list and key or nil, coords, 0, turn
  set.sign = (turn or not coords) and 1 or MotionSign(coords)
  local count = list and #list or 0
  for index = 1, math.max(count, #set.parts) do
    local part = set.parts[index]
    local entry = list and list[index]
    if entry then
      local sublevel = math.max(-8, math.min(7, set.sublevel + (entry.below and -2 or 1 + index)))
      if not part or part.below ~= (entry.below or false) then
        if part then
          part.texture:Hide()
        end
        part = { texture = set.host:CreateTexture(nil, set.layer, nil, sublevel), below = entry.below or false }
        set.parts[index] = part
      end
      part.entry, part.on, part.nextFlash, part.flashAt = entry, true, nil, nil
      pcall(part.texture.SetTexture, part.texture, A.CODEX_DIR .. entry.file)
      part.texture:SetTexCoord(unpack(turn and A.UPRIGHT_COORDS or coords))
      part.texture:SetAlpha(0) -- (placed on the first step)
      part.texture:Show()
    elseif part then
      part.on, part.entry = false, nil
      part.texture:Hide()
    end
  end
  A.TintMotion(set, color)
  if set.key then
    dustSets[set] = true
    DustWake()
  else
    dustSets[set] = nil
  end
end

-- The moving parts' key of an art: a full Codex piece ("codex:<key>", not a step) or a style ("style:<key>" ->
-- "style_<key>", ProcArtStyleMotion.lua), or nil.
function A.MotionKey(art)
  local look = art and type(art.key) == "string" and art.key
  local key = look and (look:match("^codex:([%w_]+)$") or (look:match("^style:([%w_]+)$") and "style_" .. look:match("^style:([%w_]+)$")))
  return key and A.MOTION[key] and key or nil
end

-- The Codex piece of an art with particles (a full piece, not a step: "codex:<key>"), or nil.
function A.DustKey(art)
  local key = art and type(art.key) == "string" and art.key:match("^codex:([%w_]+)$")
  return key and A.DUST[key] and key or nil
end

-- Frames ----------------------------------------------------------------------------------------------------------

local function Anchor()
  if A.anchor then
    return A.anchor
  end
  local anchor = CreateFrame("Frame", nil, UIParent)
  anchor:SetSize(A.LONG, A.LONG)
  anchor:SetPoint("CENTER", UIParent, "CENTER", A.Offset())
  anchor:SetFrameStrata("BACKGROUND")
  if anchor.EnableMouse then
    anchor:EnableMouse(false)
  end
  A.anchor, A.pieces = anchor, {}
  return anchor
end

A.FLASH_LOW, A.FLASH_TIME = 0.2, 0.125 -- the flash before a proc ends: down to 20 %, an eighth of a second each way

local function Animate(piece)
  if type(piece.CreateAnimationGroup) ~= "function" then
    return
  end
  pcall(function()
    local fadeIn = piece:CreateAnimationGroup()
    local alpha = fadeIn:CreateAnimation("Alpha")
    alpha:SetFromAlpha(0)
    alpha:SetToAlpha(1)
    alpha:SetDuration(0.2)
    fadeIn:SetScript("OnFinished", function()
      piece:SetAlpha(1)
      if piece.pulse then
        piece.pulse:Play()
      end
      if piece.ending and piece.flash then
        piece.flash:Play() -- about to end already as it came in
      end
    end)
    piece.fadeIn = fadeIn
    local pulse = piece:CreateAnimationGroup()
    pulse:SetLooping("REPEAT")
    local grow = pulse:CreateAnimation("Scale")
    grow:SetScale(1.08, 1.08)
    grow:SetDuration(0.5)
    grow:SetOrder(1)
    local shrink = pulse:CreateAnimation("Scale")
    shrink:SetScale(1 / 1.08, 1 / 1.08)
    shrink:SetDuration(0.5)
    shrink:SetOrder(2)
    if grow.SetSmoothing then
      grow:SetSmoothing("IN_OUT")
      shrink:SetSmoothing("IN_OUT")
    end
    piece.pulse = pulse
    -- about to end (ProcGlow's P.Endings, 2026-11-28): the piece flashes, bright to faint and back, four times a second
    local flash = piece:CreateAnimationGroup()
    flash:SetLooping("BOUNCE")
    local blink = flash:CreateAnimation("Alpha")
    blink:SetFromAlpha(1)
    blink:SetToAlpha(A.FLASH_LOW)
    blink:SetDuration(A.FLASH_TIME)
    piece.flash = flash
    local fadeOut = piece:CreateAnimationGroup()
    local out = fadeOut:CreateAnimation("Alpha")
    out:SetFromAlpha(1)
    out:SetToAlpha(0)
    out:SetDuration(0.1)
    fadeOut:SetScript("OnFinished", function()
      if piece.pulse then
        piece.pulse:Stop()
      end
      piece:Hide()
      piece.key = nil
      A.SetDust(piece.dust, nil)
      A.SetMotion(piece.motion, nil)
      A.StopShow(piece)
    end)
    piece.fadeOut = fadeOut
  end)
end

-- One piece per place: left, right, left2, right2, top, bottom, top2, bottom2.
local function Piece(place)
  local anchor = Anchor()
  local piece = A.pieces[place]
  if piece then
    return piece
  end
  piece = CreateFrame("Frame", nil, anchor)
  piece:Hide()
  piece.place = place
  piece.texture = piece:CreateTexture(nil, "ARTWORK")
  piece.texture:SetAllPoints()
  -- the icon look's icons, under the arc, each with a soft round mask
  piece.icons = {}
  for index = 1, #A.SPOTS do
    local icon = piece:CreateTexture(nil, "BORDER")
    icon:Hide()
    if type(piece.CreateMaskTexture) == "function" and type(icon.AddMaskTexture) == "function" then
      pcall(function()
        local mask = piece:CreateMaskTexture()
        mask:SetTexture(A.ICON_MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        mask:SetAllPoints(icon)
        icon:AddMaskTexture(mask)
        icon.mask = mask
      end)
    end
    piece.icons[index] = icon
  end
  piece.dust = A.DustSet(piece, piece.texture)
  piece.motion = A.MotionSet(piece, piece.texture)
  Animate(piece)
  A.pieces[place] = piece
  return piece
end

-- How strong a stacking proc's art is while it builds up: a third of the way at one stack of three, more with each.
function A.FaintAlpha(count, stacks)
  return 0.25 + 0.5 * math.max(0, math.min(count, stacks)) / math.max(1, stacks)
end

-- A stacking proc's step while it builds up: its Codex art's step file (A.STAGED), or nil (then it shows faintly).
function A.StageArt(art, count, stacks)
  local key = art and type(art.key) == "string" and art.key:match("^codex:(.+)$")
  local steps = key and A.STAGED[key]
  if not steps or not count or count < 1 then
    return nil
  end
  local step = math.max(1, math.min(steps, math.floor(count * (steps + 1) / math.max(1, stacks or steps + 1))))
  return { file = A.CODEX_DIR .. key .. "_s" .. step, where = "sides", key = "codex:" .. key .. "_s" .. step,
    step = step }
end

-- Where a place sits against the box (0.8 x 256 square, as the game's own frame sets itself) (as the game's own frame): width, height, point, x, flips.
local PLACES = {
  left = { "short", "long", "RIGHT", "LEFT", 0 },
  right = { "short", "long", "LEFT", "RIGHT", 0, flipX = true },
  left2 = { "short", "long", "RIGHT", "LEFT", -1 },
  right2 = { "short", "long", "LEFT", "RIGHT", 1, flipX = true },
  top = { "long", "short", "BOTTOM", "TOP", 0 },
  bottom = { "long", "short", "TOP", "BOTTOM", 0, flipY = true },
  top2 = { "long", "short", "BOTTOM", "TOP", 0, y = 1 },
  bottom2 = { "long", "short", "TOP", "BOTTOM", 0, y = -1, flipY = true },
}
A.PLACES = PLACES

-- The texture corners (UL, LL, UR, LR as SetTexCoord takes them) that turn an art file so its outer edge faces
-- `place`'s outside: a side file (outer edge left, the "(" arc) as it is on the left, mirrored on the right, a
-- quarter turn clockwise on top and that mirrored at the bottom; a top file (256x128, outer edge up) the other way.
local function Corners(place, where)
  local spot = PLACES[place]
  local turns = 0 -- quarter turns clockwise
  local outerTop = spot[1] == "long" -- top, bottom and the ones further out
  if where == "top" and not outerTop then
    turns = 3
  elseif where ~= "top" and outerTop then
    turns = 1
  end
  local out = {}
  for _, corner in ipairs({ { 0, 0 }, { 0, 1 }, { 1, 0 }, { 1, 1 } }) do
    local u, v = corner[1], corner[2]
    if spot.flipX then
      u = 1 - u
    end
    if spot.flipY then
      v = 1 - v
    end
    for _ = 1, turns do
      u, v = v, 1 - u -- the display point's place in the file before a clockwise quarter turn
    end
    out[#out + 1] = u
    out[#out + 1] = v
  end
  return out
end
A.Corners = Corners

-- Upright emblems on the top and bottom places (2026-11-29, the user's "when top or bottom selected can we rotate
-- icons to look normal"): Corners turns a side piece a quarter there, which laid a Codex piece's emblem on its side.
-- proc-codex-art.py writes every full Codex piece twice more with the emblem turned back round its middle: <key>_up
-- for the places whose outer edge is up (top, top2), <key>_dn for the bottom ones. A.Upright(place, art) = "up" /
-- "dn", or nil (other places and looks, the steps of a stacking proc: no emblem). A.UprightPoint moves a point of the
-- side file as the script turns the emblem (a moving part's pivot); the moving parts are then drawn unturned
-- (A.SetMotion's `turn`). The icon look's icons stand upright on every place (Place).
A.EMBLEM_X, A.EMBLEM_Y = 70, 128 -- the emblem's middle in the side file (proc-codex-art.py EX, EY)
A.UPRIGHT_COORDS = { 0, 0, 0, 1, 1, 0, 1, 1 }

function A.Upright(place, art)
  local spot = PLACES[place]
  if not spot or spot[1] ~= "long" or type(art) ~= "table" or art.where == "top" or art.step then
    return nil
  end
  local key = type(art.key) == "string" and art.key:match("^codex:([%w_]+)$")
  if not key or not A.codexKeys[key] then
    return nil
  end
  return spot.flipY and "dn" or "up"
end

-- A side file point (x 0-128, y 0-256) where the upright piece `turn` has it (nil: where it is).
function A.UprightPoint(turn, x, y)
  local dx, dy = x - A.EMBLEM_X, y - A.EMBLEM_Y
  if turn == "up" then
    return A.EMBLEM_X + dy, A.EMBLEM_Y - dx
  elseif turn == "dn" then
    return A.EMBLEM_X - dy, A.EMBLEM_Y - dx
  end
  return x, y
end

-- The file of `art` on `place` (the upright copy of a Codex piece on top and bottom).
function A.FileFor(place, art)
  local turn = A.Upright(place, art)
  return turn and (art.file .. "_" .. turn) or (type(art) == "table" and art.file or nil), turn
end

-- A show on this piece (ProcShow.lua): the proc's running instance (shared by its places, so both sides move
-- together; a new one, entrance and all, when the proc lights again), drawn through the piece's view.
A.showInst = {}
local function StopShow(piece)
  if piece.view and A.fx then
    A.fx.Detach(piece.view)
  end
  piece.showing = nil
end
A.StopShow = StopShow
local function PlaceShow(piece, art, width, height)
  local X = A.fx
  piece.texture:SetTexture(nil)
  for _, icon in ipairs(piece.icons or {}) do
    icon:Hide()
  end
  A.SetDust(piece.dust, nil)
  A.SetMotion(piece.motion, nil)
  local def = art.show
  local view = piece.view or X.NewView(piece)
  piece.view = view
  local spot = PLACES[piece.place]
  if def.arc then
    local coords = Corners(piece.place, art.where)
    view.kind, view.coords, view.w, view.h = "arc", coords, width, height
    view.k = math.min(width, height) / 128
    view.mirror = MotionSign(coords) < 0
  else
    view.kind, view.coords = "zone", nil
    view.k = X.UNIT * A.Size()
    view.mirror = spot.flipX and true or false
  end
  local name = piece.key or "?"
  local inst = A.showInst[name]
  if not (inst and inst.def == def and X.running[inst] and inst.colorKey == table.concat(art.color, ",")) then
    if inst and X.running[inst] then
      for other in pairs(X.running[inst]) do
        X.Detach(other)
      end
    end
    inst = X.NewInst(def, art.color, art.stage or 3)
    inst.colorKey = table.concat(art.color, ",")
    A.showInst[name] = inst
  end
  inst:SetStage(art.stage or 3)
  X.Attach(inst, view)
  piece.showing = inst
  return true
end

local function Place(piece, art)
  local spot = PLACES[piece.place]
  local size = A.Size()
  local width = (spot[1] == "long" and A.LONG or A.SHORT) * size
  local height = (spot[2] == "long" and A.LONG or A.SHORT) * size
  A.anchor:SetSize(A.LONG * size, A.LONG * size)
  piece:ClearAllPoints()
  piece:SetPoint(spot[3], A.anchor, spot[4], spot[5] * A.SHORT * size, (spot.y or 0) * A.SHORT * size)
  piece:SetSize(width, height)
  if art.show and A.fx then
    return PlaceShow(piece, art, width, height)
  end
  if piece.showing then
    StopShow(piece)
  end
  local file, turn = A.FileFor(piece.place, art)
  local ok = pcall(piece.texture.SetTexture, piece.texture, file)
  local coords = Corners(piece.place, art.where)
  piece.texture:SetTexCoord(unpack(coords))
  A.SetDust(piece.dust, A.DustKey(art), A.DustKey(art) and coords or nil)
  local color = art.tint and (art.color or P.Color()) or { 1, 1, 1 }
  A.SetMotion(piece.motion, A.MotionKey(art), A.MotionKey(art) and coords or nil, art.tint and color or nil, turn)
  piece.texture:SetVertexColor(color[1], color[2], color[3])
  if art.tint and piece.texture.SetBlendMode then
    piece.texture:SetBlendMode("ADD")
  elseif piece.texture.SetBlendMode then
    piece.texture:SetBlendMode("BLEND")
  end
  -- the icons along the arc (icon look), in the side file's own coordinates (128x256) placed through the piece's tex
  -- coords like the particles, so they follow the arc on every place; upright on top and bottom too (they were
  -- left out there until 2026-11-29), mirrored on the right as ever
  local scale = math.min(width, height) / 128
  for index, icon in ipairs(piece.icons or {}) do
    local mark = A.SPOTS[index]
    if art.icon and mark then
      local y, side, alpha = mark[1], mark[2], mark[3]
      local x = 230 - math.sqrt(190 * 190 - (y - 128) * (y - 128)) + side * 0.55
      local sx, sy = A.DustPoint(coords, x / 128, y / 256)
      icon:ClearAllPoints()
      icon:SetSize(side * scale, side * scale)
      icon:SetPoint("CENTER", piece, "TOPLEFT", sx * width, -sy * height)
      if spot.flipX then
        icon:SetTexCoord(0.92, 0.08, 0.08, 0.92)
      else
        icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
      end
      pcall(icon.SetTexture, icon, art.icon)
      icon:SetAlpha(alpha)
      icon:Show()
    else
      icon:Hide()
    end
  end
  return ok
end

-- The flash while its proc is about to end (not while it fades in: its end starts the flash; not while it leaves).
local function SetFlash(piece, on)
  piece.ending = on and true or nil
  local flash = piece.flash
  if not flash then
    return
  end
  local playing = flash.IsPlaying and flash:IsPlaying()
  if on and not playing and not piece.leaving and not (piece.fadeIn and piece.fadeIn.IsPlaying
    and piece.fadeIn:IsPlaying()) then
    flash:Play()
  elseif not on and playing then
    flash:Stop()
  end
end
A.SetFlash = SetFlash

local function ShowPiece(place, art, name, want)
  local piece = Piece(place)
  local again = piece:IsShown() and piece.key == name and not piece.leaving
  piece.key, piece.art, piece.leaving = name, art, nil
  Place(piece, art)
  -- building up without a step of its own: fainter (the texture and the icon look's icons; the piece's own alpha is
  -- its fade)
  local strength = want and want.faint and not art.step and A.FaintAlpha(want.count or 0, want.stacks or 1) or 1
  piece.texture:SetAlpha(strength)
  for index, icon in ipairs(piece.icons or {}) do
    icon:SetAlpha((A.SPOTS[index] and A.SPOTS[index][3] or 1) * strength)
  end
  piece.faint = want and want.faint or nil
  if piece.fadeOut and piece.fadeOut.Stop then
    piece.fadeOut:Stop()
  end
  if again then
    if art.show and piece.pulse and piece.pulse.Stop then
      piece.pulse:Stop()
    end
    SetFlash(piece, want and want.ending)
    return piece
  end
  piece.ending = want and want.ending or nil
  if piece.flash and piece.flash.Stop then
    piece.flash:Stop()
  end
  -- a show plays its own entrance: no fade in or throb over it (they blurred the shows' entrances, 2026-12-08)
  local own = art.show and true or false
  piece:SetAlpha((piece.fadeIn and not own) and 0 or 1)
  piece:Show()
  if own then
    if piece.pulse and piece.pulse.Stop then
      piece.pulse:Stop()
    end
    SetFlash(piece, piece.ending)
  elseif piece.fadeIn and piece.fadeIn.Play then
    piece.fadeIn:Play()
  else
    SetFlash(piece, piece.ending)
  end
  return piece
end

local function HidePiece(piece)
  if not piece:IsShown() or piece.leaving then
    return
  end
  piece.leaving = true
  piece.ending = nil
  if piece.fadeIn and piece.fadeIn.Stop then
    piece.fadeIn:Stop() -- else its end would start the pulse again
  end
  if piece.flash and piece.flash.Stop then
    piece.flash:Stop()
  end
  if piece.pulse and piece.pulse.Pause then
    piece.pulse:Pause()
  end
  if piece.fadeOut and piece.fadeOut.Play then
    piece.fadeOut:Play()
  else
    piece:Hide()
    piece.key = nil
    A.SetDust(piece.dust, nil)
    A.SetMotion(piece.motion, nil)
    StopShow(piece)
  end
end

-- The game's own spells -------------------------------------------------------------------------------------------

A.gameLit, A.gameArt = {}, {} -- [spellID] = when it lit (a count) / true: shown by the game's own side art
A.count = 0

-- Called from ProcGlow's events (before its update).
function A.OnEvent(event, spellID)
  local id = Num(spellID)
  if event == "SPELL_ACTIVATION_OVERLAY_GLOW_SHOW" then
    if id and not A.gameLit[id] then
      A.count = A.count + 1
      A.gameLit[id] = A.count
    end
  elseif event == "SPELL_ACTIVATION_OVERLAY_GLOW_HIDE" then
    if id then
      A.gameLit[id] = nil
    end
  elseif event == "SPELL_ACTIVATION_OVERLAY_SHOW" then
    if id then
      A.gameArt[id] = true
    end
  elseif event == "SPELL_ACTIVATION_OVERLAY_HIDE" then
    if id then
      A.gameArt[id] = nil
    else
      A.gameArt = {}
    end
  elseif event == "PLAYER_ENTERING_WORLD" then
    A.gameLit, A.gameArt = {}, {}
  end
end

-- Still lit by the game? (the API says no = drop it; secret or missing = trust the event)
local function StillLit(id)
  local check = C_SpellActivationOverlay and C_SpellActivationOverlay.IsSpellOverlayed
  if type(check) ~= "function" then
    return true
  end
  local ok, value = pcall(check, id)
  if ok and Readable(value) and value == false then
    return false
  end
  return true
end

-- The procs to show ({ name, id }), in order: Codex's lit procs (their names), then the spells the game lights itself; the ones
-- the game's own frame already shows art for are left out.
function A.Names(order)
  local names, seen, skip = {}, {}, {}
  for id in pairs(A.gameArt) do
    local name = Lower(SpellName(id))
    if name then
      skip[name] = true
    end
  end
  local function Add(name, id)
    local key = Lower(name)
    if key and not seen[key] and not skip[key] then
      seen[key] = true
      names[#names + 1] = { name = name, id = id }
    end
  end
  for _, key in ipairs(order or {}) do
    Add(key)
  end
  local ids = {}
  for id in pairs(A.gameLit) do
    ids[#ids + 1] = id
  end
  table.sort(ids, function(a, b)
    return A.gameLit[a] < A.gameLit[b] -- first lit first
  end)
  for _, id in ipairs(ids) do
    if not StillLit(id) then
      A.gameLit[id] = nil
    else
      local can, ends = P.Castable(id) -- shown only while it can be cast (mana, cooldowns)
      if can then
        Add(SpellName(id), id)
      elseif P.WakeAt then
        P.WakeAt(ends)
      end
    end
  end
  return names
end

-- Showing ---------------------------------------------------------------------------------------------------------

-- Where each of several procs goes, by how many there are (2026-11-22): one on both sides, two left and right, three
-- adds the top, four the bottom. With one side chosen (A.Side): the first on that side (turned to face it), the second
-- further out on the same side, then the two sides next to it.
A.SLOTS = { { "left", "right", "top", "bottom" } }
A.PAIR_ORDER = { both = { "left", "right", "top", "bottom" }, topbottom = { "top", "bottom", "left", "right" } }
A.ONE_SIDE = {
  left = { "left", "left2", "top", "bottom" },
  right = { "right", "right2", "top", "bottom" },
  top = { "top", "top2", "left", "right" },
  bottom = { "bottom", "bottom2", "left", "right" },
}

-- Puts each proc ({ art, name }, in order) on its places in `wanted` ([place] = proc). An ability with a side of its own
-- (A.SideFor) goes there first: that side, then further out on it ("both": left and right, while both are free);
-- when those are taken it joins the others. The others follow Art side as before: one side = its places in order
-- (A.ONE_SIDE), both = one alone on both sides, several left, right, top, bottom; taken places are skipped, and the
-- places further out are the last resort.
A.OWN = { left = { "left", "left2" }, right = { "right", "right2" }, top = { "top", "top2" },
  bottom = { "bottom", "bottom2" } }
A.SPARE = { "left2", "right2", "top2", "bottom2" }
function A.Place(list, wanted)
  local rest = {}
  for _, one in ipairs(list) do
    local own, placed = A.SideFor(one.name), false
    local pair = own and A.PAIRS[own]
    if pair then
      if not wanted[pair[1]] and not wanted[pair[2]] then
        wanted[pair[1]], wanted[pair[2]], placed = one, one, true
      end
    elseif own then
      for _, place in ipairs(A.OWN[own]) do
        if not placed and not wanted[place] then
          wanted[place], placed = one, true
        end
      end
    end
    if not placed then
      rest[#rest + 1] = one
    end
  end
  local side = A.Side()
  local order = A.ONE_SIDE[side]
  if not order then
    local pair = A.PAIRS[side] or A.PAIRS.both
    if #rest == 1 and not next(wanted) then
      wanted[pair[1]], wanted[pair[2]] = rest[1], rest[1]
      return wanted
    end
    order = A.PAIR_ORDER[side] or A.SLOTS[1]
  end
  local function Next(places)
    for _, place in ipairs(places) do
      if not wanted[place] then
        return place
      end
    end
  end
  for _, one in ipairs(rest) do
    local place = Next(order) or Next(A.SPARE)
    if place then
      wanted[place] = one
    end
  end
  return wanted
end

-- Shows the art for these procs (names or { name, id }, in order; at most A.MAX) and fades out the rest.
function A.Show(names)
  local wanted = {}
  local list = {}
  for _, entry in ipairs(names) do
    if #list >= A.MAX then
      break
    end
    local name, id, extra = entry, nil, nil
    if type(entry) == "table" then
      name, id, extra = entry.name, entry.id, entry
    end
    local art = A.ArtFor(name, id)
    if art.show and art.staged then
      -- a stacking proc's show builds up with the stacks (stage 1-2 while building, 3 when lit; a def with
      -- `staged` = a number has that many: Arcane Blast's four, one per stack)
      local most = type(art.staged) == "number" and art.staged or 3
      art.stage = most
      if extra and extra.faint then
        local count, stacks = extra.count or 0, math.max(1, extra.stacks or most)
        art.stage = math.max(1, math.min(most - 1, math.floor(count * most / stacks)))
      end
      art.step = true -- (full strength: the stage shows the build-up)
    elseif extra and extra.faint then
      art = A.StageArt(art, extra.count, extra.stacks) or art -- (a Codex art step: the arcs so far)
    end
    list[#list + 1] = { art = art, name = name, count = extra and extra.count,
      stacks = extra and extra.stacks, faint = extra and extra.faint, ending = extra and extra.ending }
  end
  A.Place(list, wanted)
  if next(wanted) then
    Anchor()
    A.anchor:SetAlpha(A.Alpha())
    A.anchor:Show()
  end
  for place, want in pairs(wanted) do
    ShowPiece(place, want.art, want.name, want)
  end
  for place, piece in pairs(A.pieces or {}) do
    if not wanted[place] then
      HidePiece(piece)
    end
  end
  A.shown = wanted
  return wanted
end

local function KeyOf(entry)
  return Lower(type(entry) == "table" and entry.name or entry)
end

-- The old rotation (2026-11-20: one at a time, the next every A.ROTATE seconds). A.Update no longer uses it since
-- several procs share the places (A.Show); A.Rotate is kept for the Test button's history and the tests.
A.rotation = { names = {}, index = 1, gen = 0 }

local function ShowCurrent()
  local rotation = A.rotation
  local entry = rotation.names[rotation.index]
  A.Show(entry and { entry } or {})
end

local function Tick(gen)
  local rotation = A.rotation
  if rotation.gen ~= gen or #rotation.names < 2 or A.testing then
    return
  end
  rotation.index = rotation.index % #rotation.names + 1
  ShowCurrent()
  C_Timer.After(A.ROTATE, function()
    Tick(gen)
  end)
end

function A.Rotate(names)
  local rotation = A.rotation
  local current = rotation.names[rotation.index]
  local key = current and KeyOf(current)
  rotation.names, rotation.index = names, 1
  for index, entry in ipairs(names) do
    if key and KeyOf(entry) == key then
      rotation.index = index -- the one showing stays
    end
  end
  if #names >= 2 then
    if not rotation.running then
      rotation.running = true
      rotation.gen = rotation.gen + 1
      local gen = rotation.gen
      C_Timer.After(A.ROTATE, function()
        Tick(gen)
      end)
    end
  else
    rotation.running = false
    rotation.gen = rotation.gen + 1 -- stops a waiting tick
  end
  ShowCurrent()
end

-- Building up shows (the option, with the art on).
function A.BuildOn()
  return A.On() and Q.DB()[A.BUILD_KEY] ~= false
end

-- From ProcGlow's update: `order` = the proc names Codex lit, first started first; `build` = stacking procs still
-- building up ({ name, count, stacks }); `stacks` = [name] = { count, stacks } of the lit stacking ones; `ending` =
-- [name] = true for those in their last seconds (they flash).
function A.Update(order, build, stacks, ending)
  if A.testing then
    return
  end
  if not (P.started and A.On()) or (Q.DB()[A.COMBAT_KEY] and not (P.InCombat and P.InCombat())) then
    A.Rotate({})
    A.HideAll()
    return
  end
  -- no rotation any more: up to A.MAX procs show together (a waiting tick of an older rotation is stopped)
  local rotation = A.rotation
  rotation.running, rotation.gen, rotation.names = false, rotation.gen + 1, {}
  local names = A.Names(order)
  for _, entry in ipairs(names) do
    local seen = stacks and stacks[entry.name]
    if seen then
      entry.count, entry.stacks = seen.count, seen.stacks
    end
    if ending and ending[entry.name] then
      entry.ending = true
    end
  end
  for _, one in ipairs(build or {}) do
    names[#names + 1] = { name = one.name, count = one.count, stacks = one.stacks, faint = true }
  end
  A.Show(names)
end

function A.HideAll()
  for _, piece in pairs(A.pieces or {}) do
    HidePiece(piece)
  end
  A.shown = {}
end

-- Settings changed (size, opacity, look): redraw what shows.
function A.Refresh()
  A.PaintGallery()
  if A.testing then
    A.Show(A.testNames)
    return
  end
  if P.started then
    P.Update()
  end
end

-- The option's Test button: a few seconds of art for one of your class's procs.
local TEST = { PALADIN = "Blade of Justice", WARLOCK = "Shadow Trance", WARRIOR = "Execute", MAGE = "Pyroblast",
  DRUID = "Clearcasting", DEATHKNIGHT = "Obliterate", HUNTER = "Aimed Shot", PRIEST = "Flash Heal",
  SHAMAN = "Maelstrom Weapon" }
A.TEST = TEST
-- with Codex art: a proc of your class that has a piece
local TEST_CODEX = { PALADIN = "Echo of Command", WARLOCK = "Shadow Trance", WARRIOR = "Overpower", MAGE = "Clearcasting",
  DRUID = "Clearcasting", HUNTER = "Mongoose Bite", ROGUE = "Riposte", SHAMAN = "Clearcasting" }
A.TEST_CODEX = TEST_CODEX
local function TestName()
  local codex = A.Look() == "codex" and TEST_CODEX[Class() or ""]
  return codex or TEST[Class() or ""] or "Blade of Justice"
end

-- A few seconds of art: one of your class's procs, or the one named (the preview panel's Play).
function A.Test(name)
  if A.moving then
    return nil -- (the mover shows the art already)
  end
  A.testing = true
  A.testNames = { name or TestName() }
  A.Show(A.testNames)
  local token = {}
  A.testToken = token
  local function Done()
    if A.testToken ~= token then
      return
    end
    A.testing = false
    A.HideAll()
    if P.started then
      P.Update()
    end
  end
  if C_Timer and C_Timer.After then
    C_Timer.After(3, Done)
  end
  return A.testNames[1]
end

-- The art's place ------------------------------------------------------------------------------------------------
-- (2026-11-24, from the suggestion list: "Move the art") An offset from the screen's middle in db[A.POS_KEY]; the
-- mover is a box of ours as big as the art round you, shown by the option's button or while Edit Mode is open
-- (EventRegistry's "EditMode.Enter" / "EditMode.Exit", forever Blizzard_EditMode/Shared/EditModeManager.lua; the
-- manager frame itself isn't hooked). Drag it; right-click puts the art back in the middle. The art of one of your
-- procs shows while it is open. Each Edit Mode layout keeps its own place (2026-12-08: T.LayoutGet, Tylesser.lua).
function A.Offset()
  local pos = ns.T.LayoutGet(Q.DB(), A.POS_KEY)
  if type(pos) == "table" and Num(pos[1]) and Num(pos[2]) then
    return pos[1], pos[2]
  end
  return 0, 0
end

function A.PlaceAnchor()
  local x, y = A.Offset()
  if A.anchor then
    A.anchor:ClearAllPoints()
    A.anchor:SetPoint("CENTER", UIParent, "CENTER", x, y)
  end
  if A.mover and not A.mover.dragging then
    A.mover:ClearAllPoints()
    A.mover:SetPoint("CENTER", UIParent, "CENTER", x, y)
  end
end

function A.SetOffset(x, y)
  ns.T.LayoutSet(Q.DB(), A.POS_KEY, (x ~= 0 or y ~= 0) and { x, y } or nil)
  A.PlaceAnchor()
end

function A.Mover()
  if A.mover then
    return A.mover
  end
  local UI = ns.UI
  local frame = CreateFrame("Frame", (ns.PROC_FRAMES or "Codex") .. "ProcArtMover", UIParent)
  frame:SetFrameStrata("DIALOG")
  frame:SetClampedToScreen(true)
  frame:SetMovable(true)
  frame:EnableMouse(true)
  frame:RegisterForDrag("LeftButton")
  local accent = (ns.Theme and ns.Theme().accent) or { 1, 0.82, 0 }
  frame.fill = frame:CreateTexture(nil, "BACKGROUND")
  frame.fill:SetAllPoints()
  frame.fill:SetColorTexture(accent[1], accent[2], accent[3], 0.16)
  frame.label = UI.Text(frame, "body", 12, "bright")
  frame.label:SetPoint("CENTER")
  frame.label:SetJustifyH("CENTER")
  frame.label:SetText((ns.PROC_ART_NAME or L["Proc art"]) .. "\n" .. L["Drag to move it. Right-click: back to the middle."])
  frame:SetScript("OnDragStart", function(self)
    self.dragging = true
    self:StartMoving()
  end)
  frame:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    self.dragging = false
    local cx, cy = self:GetCenter()
    local ux, uy = UIParent:GetCenter()
    if Num(cx) and Num(cy) and Num(ux) and Num(uy) then
      A.SetOffset(math.floor(cx - ux + 0.5), math.floor(cy - uy + 0.5))
    end
  end)
  frame:SetScript("OnMouseUp", function(_, button)
    if button == "RightButton" then
      A.SetOffset(0, 0)
    end
  end)
  frame:Hide()
  A.mover = frame
  A.PlaceAnchor()
  return frame
end

-- Shows or hides the mover (nil = the other way round).
function A.ToggleMover(show)
  local mover = A.Mover()
  if show == nil then
    show = not mover:IsShown()
  end
  local size = A.Size()
  mover:SetSize((A.LONG + 2 * A.SHORT) * size, A.LONG * size)
  A.PlaceAnchor()
  mover:SetShown(show and true or false)
  if show then
    A.moving, A.testing = true, true
    A.testNames = { TestName() }
    A.Show(A.testNames)
  elseif A.moving then
    A.moving, A.testing = false, false
    A.HideAll()
    if P.started then
      P.Update()
    end
  end
  return show
end

function A.HookEditMode()
  if A.editHooked or type(EventRegistry) ~= "table" or type(EventRegistry.RegisterCallback) ~= "function" then
    return
  end
  A.editHooked = true
  ns.T.OnLayoutChange(A.PlaceAnchor) -- another Edit Mode layout: its own place
  pcall(EventRegistry.RegisterCallback, EventRegistry, "EditMode.Enter", function()
    if P.started and A.On() then
      A.ToggleMover(true)
    end
  end, A)
  pcall(EventRegistry.RegisterCallback, EventRegistry, "EditMode.Exit", function()
    if A.mover and A.mover:IsShown() then
      A.ToggleMover(false)
    end
  end, A)
end

-- The preview beside the per-ability lists (art and side; the user's requests, 2026-11-23): one proc's art as it
-- would show round you, on its side (both = left and right, else left, right, top or bottom: the side piece turned a
-- quarter, outer edge outwards), tinted like the real one (its own colour too), the icon look's icon on each piece;
-- under it the proc's name, its art, side and glow style. Since 2026-11-28 it is the page's only preview (the user's
-- request: one preview, not one per setting): `panel.button` in the middle is the proc's button, which
-- ProcGlow.lua lights with its glow (P.preview).
-- panel.ShowArt(name) draws a proc; nil empties it.
A.PREVIEW_W, A.PREVIEW_H = 160, 218 -- (Play under the lines: the proc's art, glow and sound together, 2026-11-24)
local SCENE_H, PIECE, GAP, BUTTON = 124, 36, 21, 30 -- piece = the short edge (side pieces are 1:2)
-- the side file's corners for each place (SetTexCoord's eight: UL, LL, UR, LR), outer edge outwards
A.PREVIEW_COORDS = {
  left = { 0, 0, 0, 1, 1, 0, 1, 1 },
  right = { 1, 0, 1, 1, 0, 0, 0, 1 },
  top = { 0, 1, 1, 1, 0, 0, 1, 0 },
  bottom = { 1, 1, 0, 1, 1, 0, 0, 0 }, -- (as A.Corners: until 2026-11-29 a plain turn, which set an upright emblem on its head)
}
local PREVIEW_PLACES = { both = { "left", "right" }, topbottom = { "top", "bottom" }, left = { "left" },
  right = { "right" }, top = { "top" }, bottom = { "bottom" } }

-- A proc's name as the client writes it (P.ShownName), and a class name from its English one ("Warrior").
local function Shown(name)
  return P.ShownName and P.ShownName(name) or name
end

local function ClassName(text)
  local names = LOCALIZED_CLASS_NAMES_MALE
  local own = type(names) == "table" and type(text) == "string" and names[text:upper()]
  return type(own) == "string" and own or text
end

local function ChoiceName(list, value)
  for _, entry in ipairs(list) do
    if entry[1] == value then
      return entry[2]
    end
  end
  return nil
end

function A.PreviewPanel(parent)
  local UI = ns.UI
  local panel = CreateFrame("Frame", nil, parent)
  panel:SetSize(A.PREVIEW_W, A.PREVIEW_H)
  local back = panel:CreateTexture(nil, "BACKGROUND")
  back:SetAllPoints()
  back:SetColorTexture(0, 0, 0, 0.35)
  local scene = CreateFrame("Frame", nil, panel)
  scene:SetPoint("TOPLEFT", 0, 0)
  scene:SetPoint("TOPRIGHT", 0, 0)
  scene:SetHeight(SCENE_H)
  panel.scene = scene
  panel.pieces, panel.icons = {}, {}
  for place, coords in pairs(A.PREVIEW_COORDS) do
    local piece = scene:CreateTexture(nil, "ARTWORK")
    local across = place == "top" or place == "bottom"
    piece:SetSize(across and PIECE * 2 or PIECE, across and PIECE or PIECE * 2)
    if place == "left" then
      piece:SetPoint("RIGHT", scene, "CENTER", -GAP, 0)
    elseif place == "right" then
      piece:SetPoint("LEFT", scene, "CENTER", GAP, 0)
    elseif place == "top" then
      piece:SetPoint("BOTTOM", scene, "CENTER", 0, GAP)
    else
      piece:SetPoint("TOP", scene, "CENTER", 0, -GAP)
    end
    piece:SetTexCoord(coords[1], coords[2], coords[3], coords[4], coords[5], coords[6], coords[7], coords[8])
    local icon = scene:CreateTexture(nil, "BORDER")
    icon:SetSize(16, 16)
    icon:SetPoint("CENTER", piece, "CENTER")
    panel.pieces[place], panel.icons[place] = piece, icon
    panel.dust, panel.motion = panel.dust or {}, panel.motion or {}
    panel.dust[place] = A.DustSet(scene, piece)
    panel.motion[place] = A.MotionSet(scene, piece)
  end
  -- the proc's button between the pieces, lit with its glow by ProcGlow.lua
  local button = CreateFrame("Frame", nil, scene)
  button:SetSize(BUTTON, BUTTON)
  button:SetPoint("CENTER", scene, "CENTER", 0, 0)
  button.icon = button:CreateTexture(nil, "ARTWORK")
  button.icon:SetAllPoints(button)
  if button.icon.SetTexCoord then
    button.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  end
  panel.button = button
  local function Line(kind, size, color, above, gap)
    local text = UI.Text(panel, kind, size, color)
    if above then
      text:SetPoint("TOPLEFT", above, "BOTTOMLEFT", 0, -gap)
    else
      text:SetPoint("TOPLEFT", panel, "TOPLEFT", 6, -(SCENE_H + 2))
    end
    text:SetPoint("RIGHT", panel, "RIGHT", -6, 0)
    text:SetJustifyH("CENTER")
    return text
  end
  panel.name = Line("body", 12, "bright")
  panel.look = Line("body", 11, "muted", panel.name, 3)
  panel.side = Line("body", 11, "muted", panel.look, 2)
  panel.glowLine = Line("body", 11, "muted", panel.side, 2)
  panel.play = UI.Button(panel, 70, 22, L["Play"])
  panel.play:SetPoint("BOTTOM", panel, "BOTTOM", 0, 6)
  panel.play:SetScript("OnClick", function()
    if panel.current and P.TestProc then
      P.TestProc(panel.current)
    end
  end)

  function panel.ShowArt(name)
    panel.current = name
    local art = name and A.ArtFor(name)
    local side = name and (A.SideFor(name) or A.Side()) or "both"
    local shown = {}
    for _, place in ipairs(PREVIEW_PLACES[side] or PREVIEW_PLACES.both) do
      shown[place] = true
    end
    local color = art and art.tint and art.color
    local dust, motion = A.DustKey(art), A.MotionKey(art)
    for place, piece in pairs(panel.pieces) do
      local on = art and shown[place] and true or false
      piece:SetShown(on)
      A.SetDust(panel.dust[place], on and dust or nil, A.PREVIEW_COORDS[place])
      local file, turn = A.FileFor(place, on and art or nil)
      A.SetMotion(panel.motion[place], on and motion or nil, A.PREVIEW_COORDS[place], color or nil, turn)
      panel.icons[place]:SetShown(on and art.icon and true or false)
      if on then
        piece:SetTexture(file)
        if color then
          piece:SetVertexColor(color[1], color[2], color[3])
        else
          piece:SetVertexColor(1, 1, 1)
        end
        if piece.SetBlendMode then
          piece:SetBlendMode(color and "ADD" or "BLEND")
        end
        if art.icon then
          panel.icons[place]:SetTexture(art.icon)
        end
      end
    end
    panel.name:SetText(name and Shown(name) or "")
    local look = A.LookFor(name) or A.Look()
    local text = ChoiceName(A.LOOKS, look)
    if art and look == "codex" and art.key == "icon" then
      text = L["The spell's icon"]
    end
    if art and art.show then
      text = (text or look) .. " (" .. L["Play shows it moving"] .. ")"
    end
    panel.look:SetText(name and L["Art: %s"]:format(text or look) or "")
    panel.side:SetText(name and L["Side: %s"]:format(ChoiceName(A.SIDES, side) or side) or "")
    local style = name and P.StyleFor and P.StyleFor(name)
    panel.glowLine:SetText(style and L["Glow: %s"]:format(ChoiceName(P.STYLES or {}, style) or style) or "")
  end
  return panel
end

-- The gallery: every Codex art piece, both sides, with its proc and class (the option's "Show all arts"). Tabs
-- (2026-12-08): the Codex pieces and styles, the moving arc pieces (styles, then designs A and B per proc, all
-- moving while the tab shows) and the shows that burst in (each plays while the pointer is on it).
local GALLERY_COLS, CELL_W, CELL_H = 9, 130, 176
local SHOW_SAMPLES = { { 255, 128, 34 }, { 170, 90, 255 }, { 90, 175, 255 }, { 90, 215, 100 }, { 255, 210, 100 }, { 150, 60, 230 } }

-- a sample colour for the tinted pieces: the Art colour option's (custom / glow), else a sample per piece
local function GalleryColor(index)
  local mode = A.ColorMode()
  local color = mode == "custom" and A.CustomColor() or mode == "glow" and P.Color() or nil
  if color then
    return { math.floor(color[1] * 255 + 0.5), math.floor(color[2] * 255 + 0.5), math.floor(color[3] * 255 + 0.5) }
  end
  return SHOW_SAMPLES[(index - 1) % #SHOW_SAMPLES + 1]
end

local function CellText(cell, text, sub, below)
  local UI = ns.UI
  local name = UI.Text(cell, "body", 12, "bright")
  name:SetPoint("TOP", below, "BOTTOM", 0, -6)
  name:SetPoint("LEFT", cell, "LEFT", 4, 0)
  name:SetPoint("RIGHT", cell, "RIGHT", -4, 0)
  name:SetJustifyH("CENTER")
  name:SetText(text)
  local class = UI.Text(cell, "body", 11, "muted")
  class:SetPoint("TOP", name, "BOTTOM", 0, -2)
  class:SetPoint("LEFT", cell, "LEFT", 4, 0)
  class:SetPoint("RIGHT", cell, "RIGHT", -4, 0)
  class:SetJustifyH("CENTER")
  class:SetText(sub or "")
  return name
end

local function NewCell(frame, page, index)
  local cols, cellH = page.cols or GALLERY_COLS, page.cellH or CELL_H
  local col, row = (index - 1) % cols, math.floor((index - 1) / cols)
  local cell = CreateFrame("Frame", nil, page)
  cell:SetSize(CELL_W - 10, cellH - 10)
  cell:SetPoint("TOPLEFT", page, "TOPLEFT", 16 + col * CELL_W, -row * cellH)
  local back = cell:CreateTexture(nil, "BACKGROUND")
  back:SetAllPoints()
  back:SetColorTexture(0, 0, 0, 0.35)
  return cell
end

-- the Codex pieces and styles (the gallery as it was)
local function BuildCodexPage(frame, page)
  local entries = {}
  for _, entry in ipairs(A.CODEX) do
    entries[#entries + 1] = entry
  end
  for _, style in ipairs(A.STYLES) do -- the styles after the pieces, in the glow colour
    entries[#entries + 1] = { "style_" .. style[1], style[2], L["Style, any proc"], tint = style[3] }
  end
  page.cells = {}
  for index, entry in ipairs(entries) do
    local cell = NewCell(frame, page, index)
    local left = cell:CreateTexture(nil, "ARTWORK")
    left:SetSize(56, 112)
    left:SetPoint("TOPRIGHT", cell, "TOP", 0, -8)
    left:SetTexture(A.CODEX_DIR .. entry[1])
    local right = cell:CreateTexture(nil, "ARTWORK")
    right:SetSize(56, 112)
    right:SetPoint("TOPLEFT", cell, "TOP", 0, -8)
    right:SetTexture(A.CODEX_DIR .. entry[1])
    right:SetTexCoord(1, 0, 0, 1)
    if entry.tint and left.SetBlendMode then
      left:SetBlendMode("ADD")
      right:SetBlendMode("ADD")
    end
    local name = CellText(cell, Shown(entry[2]), ClassName(entry[3]), left)
    name:ClearAllPoints()
    name:SetPoint("TOP", left, "BOTTOM", 56 / 2 + 0, -6)
    name:SetPoint("LEFT", cell, "LEFT", 4, 0)
    name:SetPoint("RIGHT", cell, "RIGHT", -4, 0)
    cell.key, cell.left, cell.right, cell.name, cell.tint = entry[1], left, right, name, entry.tint
    -- the particles move here too (only Codex pieces have them), and every piece's moving parts (styles too)
    cell.dustLeft, cell.dustRight = A.DustSet(cell, left), A.DustSet(cell, right)
    A.SetDust(cell.dustLeft, entry[1], A.PREVIEW_COORDS.left)
    A.SetDust(cell.dustRight, entry[1], A.PREVIEW_COORDS.right)
    cell.motionLeft, cell.motionRight = A.MotionSet(cell, left), A.MotionSet(cell, right)
    A.SetMotion(cell.motionLeft, entry[1], A.PREVIEW_COORDS.left, entry.tint)
    A.SetMotion(cell.motionRight, entry[1], A.PREVIEW_COORDS.right, entry.tint)
    page.cells[index] = cell
  end
  page.count = #entries
  frame.cells = page.cells -- (A.PaintGallery tints the styles)
end

-- the moving arc pieces: each cell runs its piece on two places of its own while the tab shows
local function BuildMovingPage(frame, page)
  local X = A.fx
  local entries = {}
  for _, entry in ipairs(A.ANIM) do
    entries[#entries + 1] = { def = X.ARCS[entry[1]], name = entry[2], sub = L["Style, any proc"] }
  end
  for _, entry in ipairs(A.CODEX) do
    for _, letter in ipairs({ "a", "b" }) do
      local def = X.ARCS[entry[1] .. "_" .. letter]
      if def then
        entries[#entries + 1] = { def = def, name = Shown(entry[2]),
          sub = (letter == "a" and L["%s, design A"] or L["%s, design B"]):format(ClassName(entry[3])) }
      end
    end
  end
  page.cells = {}
  for index, entry in ipairs(entries) do
    local cell = NewCell(frame, page, index)
    local hosts = {}
    for side, point in pairs({ left = "TOPRIGHT", right = "TOPLEFT" }) do
      local host = CreateFrame("Frame", nil, cell)
      host:SetSize(56, 112)
      host:SetPoint(point, cell, "TOP", 0, -8)
      local view = X.NewView(host)
      view.kind, view.coords, view.w, view.h, view.k = "arc", A.PREVIEW_COORDS[side], 56, 112, 56 / 128
      view.mirror = side == "right"
      hosts[side] = view
    end
    CellText(cell, entry.name, entry.sub, hosts.left.host)
    cell.def, cell.views, cell.index = entry.def, { hosts.left, hosts.right }, index
    page.cells[index] = cell
  end
  page.count = #entries
  function page.Start()
    for _, cell in ipairs(page.cells) do
      local color = cell.def.style and GalleryColor(cell.index) or cell.def.glow
      local inst = X.NewInst(cell.def, color, 3)
      for _, view in ipairs(cell.views) do
        X.Attach(inst, view)
      end
    end
  end
  function page.Stop()
    for _, cell in ipairs(page.cells) do
      for _, view in ipairs(cell.views) do
        X.Detach(view)
      end
    end
  end
end

-- the shows: a cell plays its show (the left place, small) while the pointer is on it
local function BuildShowsPage(frame, page)
  local X = A.fx
  local entries = {}
  for index, entry in ipairs(A.SHOWS) do
    entries[#entries + 1] = { def = X.FXDEFS[entry[1]], name = entry[2], sub = L["Style, any proc"], sample = index }
  end
  for _, entry in ipairs(A.CODEX) do
    local def = X.FXDEFS["p_" .. entry[1]]
    if def then
      entries[#entries + 1] = { def = def, name = Shown(entry[2]), sub = ClassName(entry[3]) }
    end
  end
  page.cells = {}
  for index, entry in ipairs(entries) do
    local cell = NewCell(frame, page, index)
    local host = CreateFrame("Frame", nil, cell)
    host:SetSize(CELL_W - 10, 100)
    host:SetPoint("TOP", cell, "TOP", 0, -2)
    if host.SetClipsChildren then
      host:SetClipsChildren(true)
    end
    local view = X.NewView(host)
    view.kind, view.k = "zone", 96 / X.ZONE_H
    local hint = ns.UI.Text(host, "body", 11, "muted")
    hint:SetPoint("CENTER")
    hint:SetText(L["Point at it to play it."])
    CellText(cell, entry.name, entry.sub, host)
    cell:EnableMouse(true)
    cell:SetScript("OnEnter", function()
      hint:Hide()
      local def = entry.def
      local color = def.staged and def.col or (entry.sample and GalleryColor(entry.sample)) or def.col
      local inst = X.NewInst(def, color, 3)
      X.Attach(inst, view)
    end)
    cell:SetScript("OnLeave", function()
      X.Detach(view)
      hint:Show()
    end)
    page.cells[index] = cell
  end
  page.count = #entries
  function page.Stop()
    for _, cell in ipairs(page.cells) do
      local script = cell:GetScript("OnLeave")
      if script then
        script(cell)
      end
    end
  end
end

local function SelectGalleryTab(frame, key)
  for name, page in pairs(frame.pages) do
    local on = name == key
    if page.Stop and not on and page:IsShown() then
      page.Stop()
    end
    page:SetShown(on)
    frame.tabs[name].mark:SetShown(on)
  end
  frame.tab = key
  local page = frame.pages[key]
  local cols = page.cols or GALLERY_COLS
  local rows = math.ceil(page.count / cols)
  frame:SetSize(cols * CELL_W + 32, rows * (page.cellH or CELL_H) + 104)
  frame.note:SetText(page.note)
  if page.Start and frame:IsShown() then
    page.Start()
  end
end

function A.Gallery()
  local UI = ns.UI
  local frame = A.gallery
  if not frame then
    frame = CreateFrame("Frame", (ns.PROC_FRAMES or "Codex") .. "ProcArtGallery", UIParent)
    frame:SetFrameStrata("DIALOG")
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    frame:SetPoint("CENTER")
    UI.Panel(frame, { cornerSize = 14 })
    local title = UI.Text(frame, "head", 15, "accent")
    title:SetPoint("TOPLEFT", 16, -14)
    title:SetText(ns.PROC_ART_NAME or L["Codex art"])
    local note = UI.Text(frame, "body", 11, "muted")
    note:SetPoint("LEFT", title, "RIGHT", 12, -1)
    frame.note = note
    local close = UI.CloseButton(frame)
    close:SetPoint("TOPRIGHT", -10, -10)
    table.insert(UISpecialFrames, (ns.PROC_FRAMES or "Codex") .. "ProcArtGallery")
    frame.pages, frame.tabs = {}, {}
    local tabs = {
      { "codex", ns.PROC_ART_NAME or L["Codex art"], BuildCodexPage,
        L["The art beside your character for each proc %s knows, then the styles any proc can use."]:format(BRAND) },
      { "moving", L["Moving styles"], BuildMovingPage, nil },
      { "shows", L["Bursting in"], BuildShowsPage, nil },
    }
    local x = 16
    for _, tab in ipairs(tabs) do
      local page = CreateFrame("Frame", nil, frame)
      page:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, -76)
      page:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 10)
      page:Hide()
      if tab[1] ~= "codex" then
        page.cols, page.cellH = 11, 150 -- (more pieces: wider rows, so the window stays on the screen)
      end
      tab[3](frame, page)
      page.note = tab[4] or ""
      frame.pages[tab[1]] = page
      local button = UI.Button(frame, 150, 24, tab[2])
      button:SetPoint("TOPLEFT", frame, "TOPLEFT", x, -40)
      button.mark = button:CreateTexture(nil, "OVERLAY")
      button.mark:SetHeight(2)
      button.mark:SetPoint("BOTTOMLEFT", 4, 1)
      button.mark:SetPoint("BOTTOMRIGHT", -4, 1)
      button.mark:SetColorTexture(1, 0.82, 0.3, 1)
      button:SetScript("OnClick", function()
        SelectGalleryTab(frame, tab[1])
      end)
      frame.tabs[tab[1]] = button
      x = x + 158
    end
    frame:HookScript("OnShow", function()
      local page = frame.pages[frame.tab or "codex"]
      if page and page.Start then
        page.Start()
      end
    end)
    frame:HookScript("OnHide", function()
      for _, page in pairs(frame.pages) do
        if page.Stop then
          page.Stop()
        end
      end
    end)
    frame:Hide()
    SelectGalleryTab(frame, "codex")
    A.gallery = frame
  end
  frame:SetShown(not frame:IsShown())
  A.PaintGallery()
  return frame
end

-- The gallery's styles in the Art colour (each style's own colour, the glow colour or yours), again after every
-- colour change while it is open (the user's "when the art's colour changes, change it in the preview", 2026-11-24).
function A.PaintGallery()
  local frame = A.gallery
  if not frame then
    return
  end
  local mode = A.ColorMode()
  for _, cell in ipairs(frame.cells or {}) do
    if cell.tint then
      local color = mode == "custom" and A.CustomColor() or mode == "glow" and P.Color() or cell.tint
      cell.left:SetVertexColor(color[1], color[2], color[3])
      cell.right:SetVertexColor(color[1], color[2], color[3])
      A.TintMotion(cell.motionLeft, color)
      A.TintMotion(cell.motionRight, color)
    end
  end
end
