local addonName, ns = ...
local L = ns.L

-- The experience bar (2026-12-13, the user's "add all" after the experience bar design canvas
-- https://claude.ai/artifact/BpbziVzmiFbqF8UAgSVddo): experience poured like a liquid. The fill sloshes to its new
-- place (a spring), its surface waves, bubbles rise and sparkles twinkle in it; completed quests wait as an orange
-- striped part ahead of it, rested experience as a pale band after that; a level up pours to the end, flashes and
-- starts again. It can follow the watched faction instead (always, or at the highest level), in the standing's
-- colour, and a new standing pours and flashes the same way. Its own bar (moved in Edit Mode, each layout its own
-- place) or laid over the game's experience bar (MainStatusTrackingBarContainer, which is never touched).
-- All numbers are the player's own (readable). Played time is shown once the game told it (/played): never asked.
-- Shared byte for byte by Codex (Modules/Bars, module "xpbar") and Tylesser - Brimful: change one, copy it to the
-- other. The host sets ns.xpbar before this file loads: MEDIA (the art folder), FRAME (the bar's global name),
-- HostDB(defaults), Accent() and Line() (r, g, b), Font(fontString, size), HINT (the tooltip's last line), and
-- optional Changed() / OnEnabled().

local X = ns.xpbar or {}
ns.xpbar = X
local T = ns.T
local I = {} -- the numbers (below, after Readable)

local MEDIA = assert(X.MEDIA, "experience bar: the host sets ns.xpbar.MEDIA first")
local WHITE = "Interface\\Buttons\\WHITE8X8"
local BAR_FONT = "Fonts\\ARIALN.TTF"
local QUEST = { 0.96, 0.62, 0.04 }

X.DEFAULTS = {
  show = "auto", -- "xp", "rep" or "auto" (experience while levelling, then the watched faction)
  maxLevel = "rep", -- with "xp": at the highest level "rep", "played" (full, with time played) or "hide"
  place = "own", -- "own" (moved in Edit Mode) or "game" (over the game's experience bar)
  width = 520, height = 14,
  look = "theme",
  quests = true, trackedOnly = false, rested = true, segments = false, glass = true, bubbles = true,
  sparkles = true, gains = true,
  idle = "show", idleTime = 8, hideCombat = false, -- (while nothing changes: "show", "fade" or "hide")
  left = "level", middle = "xppercent", right = "restquest",
}
X.SIZES = { width = { 200, 1600, 20 }, height = { 8, 40, 2 } }
X.DEFAULT_POS = { "BOTTOM", "BOTTOM", 0, 140 }
X.IDLE, X.FADED = 8, 0.3

-- While nothing changes (the user's "player should be able to hide bar when nothing changes", 2026-12-13): the bar
-- stays, fades or hides after idleTime seconds; a real change (the fill, quests, rested, level, standing), a
-- settings change or the pointer over its place brings it back. hideCombat hides it in fights (the pointer still
-- shows it). Only numbers that moved count: the game sends QUEST_LOG_UPDATE and the like all the time.
X.IDLE_MODES = {
  { key = "show", name = L["Keep it shown"] },
  { key = "fade", name = L["Fade it"] },
  { key = "hide", name = L["Hide it"] },
}
X.IDLE_DELAYS = {}
for _, seconds in ipairs({ 3, 5, 8, 15, 30, 60 }) do
  X.IDLE_DELAYS[#X.IDLE_DELAYS + 1] = { key = seconds, name = L["%d seconds"]:format(seconds) }
end

X.SHOW_MODES = {
  { key = "auto", name = L["Experience, then reputation"] },
  { key = "xp", name = L["Experience"] },
  { key = "rep", name = L["Reputation"] },
}
X.MAX_MODES = {
  { key = "rep", name = L["Follow the watched faction"] },
  { key = "played", name = L["Full, with time played"] },
  { key = "hide", name = L["Hide it"] },
}
X.PLACES = {
  { key = "own", name = L["Its own bar"] },
  { key = "game", name = L["Over the game's experience bar"] },
}
X.TEXTS = {
  { key = "none", name = L["None"] },
  { key = "level", name = L["Level"] },
  { key = "xp", name = L["Experience (1,234 / 5,678)"] },
  { key = "xppercent", name = L["Experience and percentage"] },
  { key = "percent", name = L["Percentage"] },
  { key = "left", name = L["To level"] },
  { key = "rested", name = L["Rested"] },
  { key = "quests", name = L["Completed quests"] },
  { key = "restquest", name = L["Rested and quests"] },
  { key = "perhour", name = L["Per hour"] },
  { key = "levelin", name = L["Next level in"] },
}

-- The liquid's colours: three, dark (bottom) to bright (the surface and sparkles).
local function Shades(c)
  return { { c[1] * 0.45, c[2] * 0.45, c[3] * 0.45 }, { c[1], c[2], c[3] },
    { c[1] + (1 - c[1]) * 0.55, c[2] + (1 - c[2]) * 0.55, c[3] + (1 - c[3]) * 0.55 } }
end
X.Shades = Shades

X.LOOKS = {
  { key = "theme", name = L["Theme colour"] },
  { key = "game", name = L["Game purple"], color = { 0.42, 0.27, 0.76 } },
  { key = "class", name = L["Class colour"] },
  { key = "faction", name = L["Faction (Alliance blue, Horde red)"] },
  { key = "arcane", name = L["Arcane"], fill = { { 0.18, 0.04, 0.32 }, { 0.55, 0.25, 0.85 }, { 0.94, 0.7, 1 } } },
  { key = "frost", name = L["Frost"], fill = { { 0.05, 0.18, 0.3 }, { 0.17, 0.56, 0.82 }, { 0.81, 0.93, 1 } } },
  { key = "fire", name = L["Ember"], fill = { { 0.29, 0.06, 0.01 }, { 0.72, 0.21, 0.04 }, { 0.96, 0.62, 0.04 } } },
  { key = "fel", name = L["Fel"], fill = { { 0.02, 0.17, 0.04 }, { 0.12, 0.56, 0.16 }, { 0.71, 1, 0.36 } } },
  { key = "tide", name = L["Tidal"], color = { 0.05, 0.45, 0.56 } },
  { key = "shadow", name = L["Void"], color = { 0.33, 0.13, 0.62 } },
  { key = "holy", name = L["Holy"], fill = { { 0.42, 0.23, 0.02 }, { 0.88, 0.66, 0.13 }, { 1, 0.96, 0.76 } } },
  { key = "nature", name = L["Nature"], fill = { { 0.06, 0.24, 0.12 }, { 0.18, 0.62, 0.31 }, { 0.77, 0.94, 0.42 } } },
}

-- Settings -----------------------------------------------------------------------------------------------------

function X.DB()
  local db = X.HostDB(X.DEFAULTS)
  if db.fade ~= nil then -- (the first version's "Fade while nothing changes" check)
    if db.fade == true then
      db.idle = "fade"
    end
    db.fade = nil
  end
  return db
end

local function Choice(list, value, fallback)
  for _, item in ipairs(list) do
    if item.key == value then
      return value
    end
  end
  return fallback
end
X.Choice = Choice

function X.Size(key)
  local range = X.SIZES[key]
  local value = tonumber(X.DB()[key]) or X.DEFAULTS[key]
  value = math.floor(value / range[3] + 0.5) * range[3]
  return math.max(range[1], math.min(range[2], value))
end

function X.Set(key, value)
  X.DB()[key] = value
  X.Poke()
  if X.running then
    X.Refresh()
  end
  if X.Changed then
    X.Changed(key)
  end
end

local function Readable(value)
  if type(value) == "nil" then
    return nil
  end
  if type(canaccessvalue) ~= "function" or canaccessvalue(value) then
    return value
  end
end
local function Num(v)
  v = Readable(v)
  return type(v) == "number" and v or nil
end

local function Pass(ok, ...)
  if ok then
    return ...
  end
end

-- A call that may be missing or fail on this client: its results, or nothing.
local function Ask(fn, ...)
  if type(fn) ~= "function" then
    return nil
  end
  return Pass(pcall(fn, ...))
end

-- Random numbers of our own (math.random is shared with the game and other addons).
local seed = 54321
local function Rand()
  seed = (seed * 9301 + 49297) % 233280
  return seed / 233280
end

-- The numbers ------------------------------------------------------------------------------------------------

function I.Group(n)
  n = math.floor(n + 0.5)
  if BreakUpLargeNumbers then
    return BreakUpLargeNumbers(n)
  end
  return tostring(n)
end

local function MaxLevel()
  return Num(Ask(GetMaxLevelForPlayerExpansion)) or Num(Ask(GetMaxPlayerLevel)) or Num(MAX_PLAYER_LEVEL) or 60
end
X.MaxLevel = MaxLevel

-- level, xp, max, rested (only the level at the highest level or with experience switched off)
function I.Experience()
  local level = Num(Ask(UnitLevel, "player")) or 1
  if level >= MaxLevel() or Ask(IsXPUserDisabled) then
    return level
  end
  local xp, max = Num(Ask(UnitXP, "player")), Num(Ask(UnitXPMax, "player"))
  if not (xp and max) or max <= 0 then
    return level
  end
  return level, xp, max, Num(Ask(GetXPExhaustion)) or 0
end

-- The watched faction: name, reaction (1-8), value within the standing, the standing's size, factionID.
function I.Watched()
  if C_Reputation and C_Reputation.GetWatchedFactionData then
    local data = Ask(C_Reputation.GetWatchedFactionData)
    local name = type(data) == "table" and Readable(data.name)
    if type(name) == "string" and name ~= "" then
      local low, high, value = Num(data.currentReactionThreshold), Num(data.nextReactionThreshold), Num(data.currentStanding)
      if low and high and value then
        return name, Num(data.reaction), value - low, high - low, Num(data.factionID)
      end
    end
  end
end

-- This session's experience: each look adds what was gained since the last one (across a level up: the rest of
-- the old level plus the new experience). Per hour from the session's start (at least a minute).
local session
function I.XPRate()
  local level, xp, max = I.Experience()
  local now = Num(Ask(GetTime)) or 0
  if not xp then
    return { level = level, maxed = true }
  end
  local s = session
  if not s then
    s = { start = now, gained = 0, level = level, xp = xp, max = max }
    session = s
  elseif level == s.level and xp >= s.xp then
    s.gained = s.gained + (xp - s.xp)
  elseif level > s.level then
    s.gained = s.gained + math.max(0, s.max - s.xp) + xp
  end
  s.level, s.xp, s.max = level, xp, max
  local hours = math.max(now - s.start, 60) / 3600
  local rate = s.gained / hours
  local left = max - xp
  return { level = level, gained = s.gained, rate = rate, left = left, seconds = now - s.start,
    toLevel = rate > 0 and left / rate * 3600 or nil }
end

-- "1 h 20 m", "12 m", "under a minute"
function I.Duration(seconds)
  seconds = math.floor((seconds or 0) + 0.5)
  if seconds < 60 then
    return L["under a minute"]
  end
  local hours, minutes = math.floor(seconds / 3600), math.floor(seconds / 60) % 60
  if hours > 0 then
    return minutes > 0 and (L["%d h %d m"]):format(hours, minutes) or (L["%d h"]):format(hours)
  end
  return (L["%d m"]):format(minutes)
end
X.numbers = I

-- Colours ------------------------------------------------------------------------------------------------------

local function LookColor(key)
  local look
  for _, item in ipairs(X.LOOKS) do
    if item.key == key then
      look = item
    end
  end
  look = look or X.LOOKS[1]
  if look.fill then
    return look.fill
  end
  if look.color then
    return Shades(look.color)
  end
  if look.key == "class" then
    local _, class = UnitClass("player")
    local c = Readable(class) and (C_ClassColor and C_ClassColor.GetClassColor and C_ClassColor.GetClassColor(class)
      or RAID_CLASS_COLORS and RAID_CLASS_COLORS[class])
    if type(c) == "table" and c.r then
      return Shades({ c.r, c.g, c.b })
    end
  elseif look.key == "faction" then
    local faction = Readable(UnitFactionGroup("player"))
    return Shades(faction == "Horde" and { 0.78, 0.16, 0.12 } or { 0.18, 0.44, 0.84 })
  end
  if X.Accent then
    local r, g, b = X.Accent()
    return Shades({ r, g, b })
  end
  return Shades({ 0.94, 0.76, 0.31 })
end
X.LookColor = LookColor

-- A standing's colour (FACTION_BAR_COLORS by reaction number, the game's own).
local function StandingColor(reaction)
  local c = reaction and FACTION_BAR_COLORS and FACTION_BAR_COLORS[reaction]
  if type(c) == "table" and c.r then
    return Shades({ c.r, c.g, c.b })
  end
  return Shades({ 0.15, 0.6, 0.2 })
end
X.StandingColor = StandingColor

-- Data ---------------------------------------------------------------------------------------------------------

local st = { shown = 0, vel = 0, quest = 0, rest = 0, rep = {}, lastChange = 0 }
X.state = st

-- Quest experience waiting in the log (completed quests), optionally only the tracked ones: xp, count.
function X.QuestXP(trackedOnly)
  local log = C_QuestLog
  if not (log and log.GetNumQuestLogEntries and log.GetInfo and log.IsComplete and GetQuestLogRewardXP) then
    return 0, 0
  end
  local total, count = 0, 0
  local ok, entries = pcall(log.GetNumQuestLogEntries)
  for index = 1, ok and Num(entries) or 0 do
    local okInfo, info = pcall(log.GetInfo, index)
    local id = okInfo and type(info) == "table" and not info.isHeader and Num(info.questID)
    local okDone, done = pcall(log.IsComplete, id or 0)
    if id and okDone and done then
      local watched = true
      if trackedOnly then
        watched = false
        if log.GetQuestWatchType then
          local okWatch, kind = pcall(log.GetQuestWatchType, id)
          watched = okWatch and Readable(kind) ~= nil
        elseif IsQuestWatched then
          local okWatch, yes = pcall(IsQuestWatched, index)
          watched = okWatch and yes and true or false
        end
      end
      local okXP, xp = pcall(GetQuestLogRewardXP, id)
      xp = okXP and Num(xp)
      if watched and xp and xp > 0 then
        total, count = total + xp, count + 1
      end
    end
  end
  return total, count
end


-- What the bar shows now: "xp", "rep", "played" or nil (nothing: hide).
function X.Kind()
  local db = X.DB()
  local level, xp = I.Experience()
  local watched = I.Watched()
  if db.show == "rep" then
    return watched and "rep" or nil
  end
  if xp then
    return "xp"
  end
  local atMax = (level or 0) >= MaxLevel()
  if db.show == "auto" or db.maxLevel == "rep" then
    if watched then
      return "rep"
    end
    return atMax and db.maxLevel == "played" and "played" or nil
  end
  if db.maxLevel == "played" then
    return "played"
  end
  return nil
end

-- The reputation this session gained with a faction (factionID, the standing's absolute value).
local function RepGain(id, absolute)
  if not id or not absolute then
    return 0
  end
  local seen = st.rep[id]
  if not seen then
    st.rep[id] = { first = absolute, start = GetTime() }
    return 0
  end
  return math.max(0, absolute - seen.first), GetTime() - seen.start
end

-- The numbers behind the bar: { kind, frac, quest, rest, level, ... } (fractions 0-1).
function X.Read()
  local kind = X.Kind()
  local db = X.DB()
  local data = { kind = kind }
  if kind == "xp" then
    local level, xp, max, rested = I.Experience()
    data.level, data.xp, data.max, data.rested = level, xp, max, rested or 0
    data.frac = max > 0 and xp / max or 0
    if db.quests then
      data.questXP, data.quests = X.QuestXP(db.trackedOnly)
    else
      data.questXP, data.quests = 0, 0
    end
    data.quest = max > 0 and data.questXP / max or 0
    data.rest = db.rested and max > 0 and data.rested / max or 0
    data.stage = level
  elseif kind == "rep" then
    local name, reaction, value, size, id = I.Watched()
    data.name, data.reaction, data.value, data.size, data.factionID = name, reaction, value, size, id
    data.frac = size and size > 0 and value / size or 1
    data.quest, data.rest = 0, 0
    data.stage = (id or 0) * 10 + (reaction or 0)
    local absolute
    if C_Reputation and C_Reputation.GetWatchedFactionData then
      local ok, info = pcall(C_Reputation.GetWatchedFactionData)
      absolute = ok and type(info) == "table" and Num(info.currentStanding)
    end
    data.gained, data.since = RepGain(id, absolute)
  elseif kind == "played" then
    data.level = Num(UnitLevel("player"))
    data.frac, data.quest, data.rest = 1, 0, 0
    data.stage = data.level
  end
  return data
end

-- Played time, once the game told it (TIME_PLAYED_MSG): seconds in total and at this level, now.
function X.Played()
  local p = st.played
  if not p then
    return nil
  end
  local since = GetTime() - p.at
  return p.total + since, p.level + since
end

-- Texts ---------------------------------------------------------------------------------------------------------

local Group = I.Group
local function Pct(f)
  return ("%d%%"):format(math.floor((f or 0) * 100 + 0.5))
end

function X.Text(key, data)
  if data.kind == "rep" then
    -- the reputation's own words, whatever the slot: left = faction and standing, middle = numbers, right = gain
    local standing = data.reaction and _G["FACTION_STANDING_LABEL" .. data.reaction] or ""
    if key == "level" then
      return (data.name or "") .. "  " .. (Readable(standing) or "")
    elseif key == "xp" or key == "xppercent" or key == "percent" or key == "left" then
      if not data.size or data.size <= 0 then
        return ""
      end
      if key == "percent" then
        return Pct(data.frac)
      elseif key == "left" then
        return Group(data.size - data.value)
      end
      local numbers = Group(data.value) .. " / " .. Group(data.size)
      return key == "xppercent" and (numbers .. "  " .. Pct(data.frac)) or numbers
    elseif key ~= "none" then
      return (data.gained or 0) > 0 and L["+%s this session"]:format(Group(data.gained)) or ""
    end
    return ""
  end
  if data.kind == "played" then
    if key == "level" then
      return L["Level %d"]:format(data.level or 0)
    elseif key == "xp" or key == "xppercent" then
      local total = X.Played()
      return total and L["Played %s"]:format(I.Duration(total)) or ""
    end
    return ""
  end
  if key == "level" then
    return L["Level %d"]:format(data.level or 0)
  elseif key == "xp" then
    return Group(data.xp) .. " / " .. Group(data.max)
  elseif key == "xppercent" then
    return Group(data.xp) .. " / " .. Group(data.max) .. "  " .. Pct(data.frac)
  elseif key == "percent" then
    return Pct(data.frac)
  elseif key == "left" then
    return L["%s to level"]:format(Group(data.max - data.xp))
  elseif key == "rested" then
    return data.rested > 0 and L["Rested %s"]:format(Pct(data.rest)) or ""
  elseif key == "quests" then
    return data.quests > 0 and L["Quests +%s"]:format(Pct(data.quest)) or ""
  elseif key == "restquest" then
    local parts = {}
    if data.rested > 0 then
      parts[#parts + 1] = L["Rested %s"]:format(Pct(data.rest))
    end
    if data.quests > 0 then
      parts[#parts + 1] = L["Quests +%s"]:format(Pct(data.quest))
    end
    return table.concat(parts, "  ")
  elseif key == "perhour" or key == "levelin" then
    local r = I.XPRate()
    if not r or r.maxed or (r.gained or 0) <= 0 then
      return ""
    end
    if key == "perhour" then
      return L["%s per hour"]:format(Group(r.rate))
    end
    return r.toLevel and L["level in %s"]:format(I.Duration(r.toLevel)) or ""
  end
  return ""
end

-- Frames ---------------------------------------------------------------------------------------------------------

local holder, mover
local parts = {}
X.parts = parts

local function Tex(frame, layer, sublevel, file)
  local t = frame:CreateTexture(nil, layer, nil, sublevel)
  t:SetTexture(file or WHITE)
  return t
end

local function Lines(frame, color, inset, size)
  local list = {}
  for i = 1, 4 do
    list[i] = Tex(frame, "BORDER", -2)
    list[i]:SetVertexColor(color[1], color[2], color[3], color[4] or 1)
  end
  local top, bottom, left, right = list[1], list[2], list[3], list[4]
  top:SetPoint("TOPLEFT", frame, "TOPLEFT", -inset, inset)
  top:SetPoint("TOPRIGHT", frame, "TOPRIGHT", inset, inset)
  top:SetHeight(size)
  bottom:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", -inset, -inset)
  bottom:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", inset, -inset)
  bottom:SetHeight(size)
  left:SetPoint("TOPLEFT", frame, "TOPLEFT", -inset, inset)
  left:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", -inset, -inset)
  left:SetWidth(size)
  right:SetPoint("TOPRIGHT", frame, "TOPRIGHT", inset, inset)
  right:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", inset, -inset)
  right:SetWidth(size)
  return list
end

local function SetFont(text, size)
  if not text:SetFont(BAR_FONT, size, "OUTLINE") then
    text:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", size, "OUTLINE")
  end
  if X.Restyle then
    X.Restyle(text) -- the host's font settings (Codex: Info bars > Fonts)
  end
end

local function Text(parent, justify)
  local text = parent:CreateFontString(nil, "OVERLAY")
  SetFont(text, 11)
  text:SetTextColor(1, 1, 1, 1)
  text:SetJustifyH(justify)
  if text.SetWordWrap then
    text:SetWordWrap(false)
  end
  return text
end

local function Gradient(texture, orientation, from, to, alpha)
  alpha = alpha or 1
  texture:SetTexture(WHITE)
  if texture.SetGradient and CreateColor then
    local ok = pcall(texture.SetGradient, texture, orientation, CreateColor(from[1], from[2], from[3], alpha),
      CreateColor(to[1], to[2], to[3], alpha))
    if ok then
      texture:SetVertexColor(1, 1, 1, 1)
      return
    end
  end
  texture:SetVertexColor(to[1], to[2], to[3], alpha)
end

local BUBBLES, SPARKS = 22, 14

local function Build()
  holder = CreateFrame("Frame", X.FRAME, UIParent)
  holder:SetSize(X.Size("width"), X.Size("height"))
  holder:SetMovable(true)
  holder:SetClampedToScreen(true)
  holder:SetFrameStrata("MEDIUM")
  holder:EnableMouse(true)
  X.holder = holder
  local line = { 0.78, 0.54, 0.12 }
  if X.Line then
    line = { X.Line() }
  end
  parts.outer = Lines(holder, { 0, 0, 0, 1 }, 2, 1)
  parts.ring = Lines(holder, { line[1], line[2], line[3], 0.8 }, 1, 1)
  parts.track = Tex(holder, "BACKGROUND", -8)
  parts.track:SetAllPoints(holder)
  parts.track:SetVertexColor(0.04, 0.03, 0.05, 0.92)
  parts.rest = Tex(holder, "BACKGROUND", 0)
  parts.quest = Tex(holder, "BACKGROUND", 1)
  parts.quest:SetTexture(MEDIA .. "pat_stripes", "REPEAT", "REPEAT")
  parts.quest:SetVertexColor(QUEST[1], QUEST[2], QUEST[3], 0.95)
  parts.questBack = Tex(holder, "BACKGROUND", 0)
  parts.questBack:SetVertexColor(0.6, 0.3, 0.03, 0.9)
  -- the liquid
  local fill = CreateFrame("Frame", nil, holder)
  fill:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, 0)
  fill:SetPoint("BOTTOMLEFT", holder, "BOTTOMLEFT", 0, 0)
  fill:SetWidth(1)
  fill:SetClipsChildren(true)
  if fill.SetIgnoreParentAlpha then
    -- (a frame that clips its children can be drawn without its parent's alpha: the liquid stayed on screen when
    -- the bar faded or hid, the user's screenshot 2026-12-13. It takes the bar's alpha itself: BarAlpha.)
    fill:SetIgnoreParentAlpha(true)
  end
  parts.fill = fill
  parts.body = Tex(fill, "ARTWORK", 0)
  parts.body:SetPoint("TOPLEFT", fill, "TOPLEFT", 0, -3)
  parts.body:SetPoint("BOTTOMRIGHT", fill, "BOTTOMRIGHT", 0, 0)
  parts.wave = Tex(fill, "ARTWORK", 1)
  parts.wave:SetTexture(MEDIA .. "pat_wave", "REPEAT", "REPEAT")
  parts.wave:SetPoint("TOPLEFT", fill, "TOPLEFT", 0, 1)
  parts.wave:SetPoint("TOPRIGHT", fill, "TOPRIGHT", 0, 1)
  parts.wave:SetHeight(5)
  parts.surface = Tex(fill, "ARTWORK", 2)
  parts.surface:SetPoint("TOPLEFT", fill, "TOPLEFT", 0, -3)
  parts.surface:SetPoint("TOPRIGHT", fill, "TOPRIGHT", 0, -3)
  parts.surface:SetHeight(2)
  parts.bubbles, parts.sparks = {}, {}
  for i = 1, BUBBLES do
    local b = Tex(fill, "ARTWORK", 3, MEDIA .. "spr_bubble")
    parts.bubbles[i] = { tex = b, u = Rand(), size = 2 + Rand() * 3,
      period = 1.6 + Rand() * 1.6, offset = Rand() }
  end
  for i = 1, SPARKS do
    local s = Tex(fill, "OVERLAY", 1, MEDIA .. "spr_spark")
    s:SetBlendMode("ADD")
    parts.sparks[i] = { tex = s, u = Rand(), v = Rand(), period = 1 + Rand() * 1.4,
      offset = Rand() }
  end
  parts.meniscus = Tex(holder, "ARTWORK", 4, MEDIA .. "spr_meniscus")
  parts.meniscus:SetBlendMode("ADD")
  parts.meniscus:SetPoint("CENTER", fill, "RIGHT", 0, -1)
  -- over the liquid: segments, glass, flash, texts
  local top = CreateFrame("Frame", nil, holder)
  top:SetAllPoints(holder)
  top:SetFrameLevel(holder:GetFrameLevel() + 4)
  parts.top = top
  parts.segments = {}
  for i = 1, 19 do
    local s = Tex(top, "BORDER", 0)
    s:SetVertexColor(0, 0, 0, 0.65)
    s:SetWidth(1)
    parts.segments[i] = s
  end
  parts.glass = Tex(top, "BORDER", 1)
  parts.glass:SetPoint("TOPLEFT", holder, "TOPLEFT", 4, -1)
  parts.glass:SetPoint("TOPRIGHT", holder, "TOPRIGHT", -4, -1)
  Gradient(parts.glass, "VERTICAL", { 1, 1, 1 }, { 1, 1, 1 }, 0)
  if parts.glass.SetGradient and CreateColor then
    pcall(parts.glass.SetGradient, parts.glass, "VERTICAL", CreateColor(1, 1, 1, 0), CreateColor(1, 1, 1, 0.3))
  end
  parts.flash = Tex(top, "ARTWORK", 0)
  parts.flash:SetBlendMode("ADD")
  parts.flash:SetPoint("TOP", holder, "TOP", 0, 0)
  parts.flash:SetPoint("BOTTOM", holder, "BOTTOM", 0, 0)
  parts.flash:SetAlpha(0)
  parts.glow = Lines(top, { 1, 0.95, 0.69, 1 }, 2, 2)
  for _, t in ipairs(parts.glow) do
    t:SetAlpha(0)
  end
  parts.left = Text(top, "LEFT")
  parts.left:SetPoint("LEFT", holder, "LEFT", 8, 0)
  parts.middle = Text(top, "CENTER")
  parts.middle:SetPoint("CENTER", holder, "CENTER", 0, 0)
  parts.right = Text(top, "RIGHT")
  parts.right:SetPoint("RIGHT", holder, "RIGHT", -8, 0)
  parts.gain = Text(top, "CENTER")
  parts.gain:SetTextColor(1, 0.91, 0.65, 1)
  parts.gain:Hide()
end

-- Drawing --------------------------------------------------------------------------------------------------------

-- The bar's alpha, also on the liquid's clipping frame (see Build); hidden at 0 so nothing of it can show.
local function BarAlpha(a)
  holder:SetAlpha(a)
  local fill = parts.fill
  if fill then
    fill:SetAlpha(a)
    fill:SetShown(a > 0.005)
  end
end
X.BarAlpha = BarAlpha

local function Paint(colors)
  st.colors = colors
  Gradient(parts.body, "VERTICAL", colors[1], colors[2])
  parts.wave:SetVertexColor(colors[2][1], colors[2][2], colors[2][3], 1)
  parts.surface:SetVertexColor(colors[3][1], colors[3][2], colors[3][3], 0.55)
  parts.rest:SetVertexColor(colors[3][1], colors[3][2], colors[3][3], 0.3)
  parts.meniscus:SetVertexColor(colors[3][1], colors[3][2], colors[3][3], 0.8)
  for _, b in ipairs(parts.bubbles) do
    b.tex:SetVertexColor(colors[3][1], colors[3][2], colors[3][3], 1)
  end
  for _, s in ipairs(parts.sparks) do
    s.tex:SetVertexColor(colors[3][1], colors[3][2], colors[3][3], 1)
  end
  parts.flash:SetVertexColor(colors[3][1], colors[3][2], colors[3][3], 1)
  if X.RealPaint then
    X.RealPaint() -- a realistic liquid (Liquids.lua) replaces the plain one
  end
end

local function TargetColors(data)
  if data.kind == "rep" then
    return StandingColor(data.reaction)
  end
  return LookColor(X.DB().look)
end

local function WriteTexts(data)
  local db = X.DB()
  parts.left:SetText(X.Text(Choice(X.TEXTS, db.left, "level"), data))
  parts.middle:SetText(X.Text(Choice(X.TEXTS, db.middle, "xppercent"), data))
  parts.right:SetText(X.Text(Choice(X.TEXTS, db.right, "restquest"), data))
end

-- A gain floats up over the bar (experience or reputation).
local function ShowGain(text, at)
  if not X.DB().gains or not text then
    return
  end
  st.gainAt = GetTime()
  parts.gain:SetText(text)
  parts.gain:ClearAllPoints()
  local w = holder:GetWidth() or 0
  st.gainX = math.max(20, math.min(w - 20, at * w))
  parts.gain:Show()
end

-- New numbers: the target moves (a level / standing change pours to the end first).
function X.Update(quiet)
  if not holder then
    return
  end
  local data = X.Read()
  st.data = data
  if not data.kind then
    BarAlpha(st.editing and 1 or 0)
    holder:EnableMouse(false)
    st.hidden, st.mouse = true, false
    return
  end
  if st.hidden then
    st.hidden, st.mouse = false, true
    holder:EnableMouse(true)
    BarAlpha(1)
  end
  local frac = math.max(0, math.min(1, data.frac or 0))
  local changed = st.kind ~= data.kind or st.stage ~= data.stage or st.lastFrac == nil
    or math.abs(frac - st.lastFrac) > 0.0001 or (data.quest or 0) ~= (st.questTarget or 0)
    or (data.rest or 0) ~= (st.restTarget or 0) or data.value ~= st.repValue
  st.lastFrac = frac
  if st.kind ~= data.kind then
    -- another kind of bar: no pour, no gain
    st.kind, st.stage = data.kind, data.stage
    st.shown, st.target, st.vel = frac, frac, 0
    st.quest, st.rest = data.quest or 0, data.rest or 0
    st.pending = nil
    Paint(TargetColors(data))
  elseif st.stage ~= data.stage and st.stage ~= nil then
    -- a level up / a new standing: pour to the end, then start again at the new place
    local up = (data.kind == "xp" and (data.level or 0) > (st.level or 0)) or data.kind ~= "xp"
    st.stage = data.stage
    if up and not quiet then
      st.target = 1
      st.pending = { frac = frac, colors = TargetColors(data) }
      ShowGain(data.kind == "xp" and L["Level %d!"]:format(data.level or 0) or nil, 1)
    else
      st.shown, st.target, st.vel = frac, frac, 0
      Paint(TargetColors(data))
    end
  else
    if not quiet and st.target and frac > st.target + 0.0005 then
      local text = data.kind == "xp" and ("+" .. Pct(frac - st.target)) or nil
      if data.kind == "rep" and data.value and st.repValue then
        text = "+" .. Group(data.value - st.repValue)
      end
      ShowGain(text, frac)
    end
    if not st.pending then
      st.target = frac
    else
      st.pending.frac = frac
    end
    if data.kind == "rep" then
      Paint(TargetColors(data))
    end
  end
  st.level, st.repValue = data.level, data.value
  st.questTarget, st.restTarget = data.quest or 0, data.rest or 0
  if changed then
    st.lastChange = GetTime()
  end
  WriteTexts(data)
  X.Wake()
end

local function Wave(t, speed, phase)
  return math.sin((t * speed + phase) * math.pi * 2)
end

local function Step(now, dt)
  local db = X.DB()
  local w, h = holder:GetWidth() or 0, holder:GetHeight() or 0
  if w <= 0 then
    return true
  end
  -- the spring: the liquid sloshes past its place and settles
  local target = st.target or 0
  local spring = st.real and st.real.spring
  local k, damping = spring and spring[1] or 70, spring and spring[2] or 9
  st.vel = (st.vel + (target - st.shown) * k * dt) * math.exp(-damping * dt)
  st.shown = st.shown + st.vel * dt
  if math.abs(target - st.shown) < 0.0005 and math.abs(st.vel) < 0.001 then
    st.shown, st.vel = target, 0
  end
  local shown = math.max(0, math.min(1, st.shown))
  -- a pour to the end is done: flash, then the new place (no slosh back down)
  if st.pending and shown >= 0.995 then
    st.flashAt = now
    local p = st.pending
    st.pending = nil
    st.shown, st.target, st.vel = p.frac, p.frac, 0
    shown = p.frac
    Paint(p.colors)
  end
  st.quest = st.quest + ((st.questTarget or 0) - st.quest) * math.min(1, dt * 6)
  st.rest = st.rest + ((st.restTarget or 0) - st.rest) * math.min(1, dt * 6)
  local fillW = shown * w
  parts.fill:SetWidth(math.max(0.01, fillW))
  parts.fill:SetShown(fillW >= 0.5)
  parts.meniscus:SetShown(fillW >= 1 and fillW < w - 1)
  parts.meniscus:SetSize(math.max(4, h * 0.45 * (1 + 0.35 * Wave(now, 1.1, 0))), h * 0.95)
  -- the quest part and the rested band ahead of the liquid
  local questW = math.max(0, math.min(st.quest, 1 - shown)) * w
  parts.quest:ClearAllPoints()
  parts.quest:SetPoint("TOPLEFT", holder, "TOPLEFT", fillW, 0)
  parts.quest:SetPoint("BOTTOMLEFT", holder, "BOTTOMLEFT", fillW, 0)
  parts.quest:SetWidth(math.max(0.01, questW))
  parts.quest:SetShown(questW >= 1)
  parts.questBack:ClearAllPoints()
  parts.questBack:SetAllPoints(parts.quest)
  parts.questBack:SetShown(questW >= 1)
  local u0 = -(now * 24 / 12) % 1
  parts.quest:SetTexCoord(u0, u0 + questW / 12, 0, h / 12)
  local restLeft = fillW + questW
  local restW = math.max(0, math.min(st.rest, 1 - shown - questW / w)) * w
  parts.rest:ClearAllPoints()
  parts.rest:SetPoint("TOPLEFT", holder, "TOPLEFT", restLeft, 0)
  parts.rest:SetPoint("BOTTOMLEFT", holder, "BOTTOMLEFT", restLeft, 0)
  parts.rest:SetWidth(math.max(0.01, restW))
  parts.rest:SetShown(restW >= 1)
  -- the surface waves
  local tile = 20
  local wu = -(now * 18 / tile) % 1
  parts.wave:SetTexCoord(wu, wu + fillW / tile, 0, 1)
  -- bubbles and sparkles
  for _, b in ipairs(parts.bubbles) do
    local f = (now / b.period + b.offset) % 1
    if b.last and f < b.last then
      b.u = Rand()
    end
    b.last = f
    local x = b.u * fillW
    local on = db.bubbles and not st.real and x < fillW - 3
    b.tex:SetShown(on)
    if on then
      b.tex:ClearAllPoints()
      b.tex:SetSize(b.size, b.size)
      b.tex:SetPoint("BOTTOM", parts.fill, "BOTTOMLEFT", x, 1 + f * (h - 4))
      b.tex:SetAlpha(f < 0.2 and f / 0.2 * 0.85 or 0.85 * (1 - (f - 0.2) / 0.8))
    end
  end
  for _, s in ipairs(parts.sparks) do
    local f = (now / s.period + s.offset) % 1
    if s.last and f < s.last then
      s.u, s.v = Rand(), Rand()
    end
    s.last = f
    local x = s.u * fillW
    local on = db.sparkles and not st.real and x < fillW - 3
    s.tex:SetShown(on)
    if on then
      local v = math.sin(f * math.pi)
      s.tex:ClearAllPoints()
      s.tex:SetSize(5 * v + 0.1, 5 * v + 0.1)
      s.tex:SetPoint("CENTER", parts.fill, "BOTTOMLEFT", x, 3 + s.v * (h - 6))
      s.tex:SetAlpha(v)
    end
  end
  -- segments
  for i, seg in ipairs(parts.segments) do
    seg:ClearAllPoints()
    seg:SetPoint("TOP", holder, "TOPLEFT", w * i / 20, 0)
    seg:SetPoint("BOTTOM", holder, "BOTTOMLEFT", w * i / 20, 0)
    seg:SetShown(db.segments)
  end
  parts.glass:SetHeight(math.max(2, h * 0.42))
  parts.glass:SetShown(db.glass and not st.real)
  if X.RealStep then
    X.RealStep(now, dt, fillW, w, h)
  end
  -- the level up flash: a bright band runs along the bar, the frame glows
  local flashing = false
  if st.flashAt then
    local t = (now - st.flashAt) / 0.9
    if t >= 1 then
      st.flashAt = nil
      parts.flash:SetAlpha(0)
      for _, g in ipairs(parts.glow) do
        g:SetAlpha(0)
      end
    else
      flashing = true
      parts.flash:SetWidth(w * 0.35)
      parts.flash:ClearAllPoints()
      parts.flash:SetPoint("TOP", holder, "TOPLEFT", w * (t * 1.3 - 0.15), 0)
      parts.flash:SetPoint("BOTTOM", holder, "BOTTOMLEFT", w * (t * 1.3 - 0.15), 0)
      parts.flash:SetAlpha(t < 0.25 and t / 0.25 or 1 - (t - 0.25) / 0.75)
      for _, g in ipairs(parts.glow) do
        g:SetAlpha(st.real and 0 or 1 - t)
      end
    end
  end
  -- the gain floats up and fades
  local gaining = false
  if st.gainAt then
    local t = (now - st.gainAt) / 1.2
    if t >= 1 then
      st.gainAt = nil
      parts.gain:Hide()
    else
      gaining = true
      parts.gain:ClearAllPoints()
      parts.gain:SetPoint("BOTTOM", holder, "BOTTOMLEFT", st.gainX or 0, h + 4 + t * 14)
      parts.gain:SetAlpha(t < 0.2 and t / 0.2 or 1 - (t - 0.2) / 0.8)
    end
  end
  -- while nothing changes: stay, fade or hide (and hide in fights)
  if st.editing then
    BarAlpha(1)
  elseif not st.hidden then
    local want = X.WantedAlpha(now, flashing or gaining)
    local a = holder:GetAlpha() or 1
    a = math.abs(want - a) < 0.01 and want or a + (want - a) * math.min(1, dt * 4)
    BarAlpha(a)
    local mouse = a > 0.05 -- (a hidden bar lets clicks through to the world; pointing at its place still shows it)
    if st.mouse ~= mouse then
      st.mouse = mouse
      holder:EnableMouse(mouse)
    end
  end
  return false
end
X.Step = Step

local awake = false
local lastNow
local function OnUpdate()
  local now = GetTime()
  local dt = lastNow and math.min(0.1, now - lastNow) or 0.016
  lastNow = now
  local ok, err = pcall(Step, now, dt)
  if not ok then
    holder:SetScript("OnUpdate", nil)
    awake = false
    geterrorhandler()(err)
  end
end

-- The alpha the bar wants now: 1 while something just changed, it flashes or the pointer is over its place;
-- else 0 in a fight with hideCombat; else the idle mode's (1, X.FADED or 0).
function X.WantedAlpha(now, busy)
  local db = X.DB()
  if holder and holder:IsMouseOver() then
    return 1
  end
  if db.hideCombat and st.combat then
    return 0
  end
  if busy or now - (st.lastChange or 0) < X.IdleTime() then
    return 1
  end
  local mode = Choice(X.IDLE_MODES, db.idle, "show")
  return mode == "fade" and X.FADED or mode == "hide" and 0 or 1
end

function X.IdleTime()
  return Choice(X.IDLE_DELAYS, tonumber(X.DB().idleTime), X.IDLE)
end

-- Shows the bar again for a while (a settings change).
function X.Poke()
  st.lastChange = GetTime()
end

-- The bar moves every frame while it shows (the waves never stop); hidden, nothing runs.
function X.Wake()
  if holder and not awake then
    awake = true
    lastNow = nil
    holder:SetScript("OnUpdate", OnUpdate)
  end
end

-- Tooltip --------------------------------------------------------------------------------------------------------

local function Line(left, right, r, g, b)
  GameTooltip:AddDoubleLine(left, right, 0.72, 0.65, 0.49, r or 1, g or 1, b or 1)
end

function X.Tooltip(owner)
  local data = st.data or X.Read()
  GameTooltip:SetOwner(owner, "ANCHOR_TOP")
  if data.kind == "rep" then
    local standing = data.reaction and Readable(_G["FACTION_STANDING_LABEL" .. data.reaction]) or ""
    GameTooltip:AddLine(data.name or L["Reputation"], 1, 0.82, 0)
    GameTooltip:AddLine(standing, 0.9, 0.9, 0.9)
    if data.size and data.size > 0 then
      Line(L["Reputation"], Group(data.value) .. " / " .. Group(data.size))
      Line(L["To the next standing"], Group(data.size - data.value))
    end
    if (data.gained or 0) > 0 then
      Line(L["This session"], "+" .. Group(data.gained), 0.49, 0.94, 0.56)
      local hours = math.max(data.since or 0, 60) / 3600
      local rate = data.gained / hours
      Line(L["Per hour"], Group(rate))
      if data.size and rate > 0 then
        Line(L["Next standing in"], I.Duration((data.size - data.value) / rate * 3600))
      end
    end
  elseif data.kind == "xp" then
    GameTooltip:AddLine(L["Level %d"]:format(data.level or 0) .. "  " .. Pct(data.frac), 1, 0.82, 0)
    Line(L["Experience"], Group(data.xp) .. " / " .. Group(data.max))
    Line(L["To level"], Group(data.max - data.xp))
    if data.quests > 0 then
      Line(L["Completed quests (%d)"]:format(data.quests), "+" .. Group(data.questXP) .. " (" .. Pct(data.quest) .. ")",
        QUEST[1], QUEST[2], QUEST[3])
    end
    if data.rested > 0 then
      Line(L["Rested"], Group(data.rested) .. " (" .. Pct(data.rested / data.max) .. ")", 0.5, 0.7, 1)
    end
    local total, atLevel = X.Played()
    if atLevel then
      Line(L["This level"], I.Duration(atLevel))
    end
    local r = I.XPRate()
    if r and not r.maxed then
      Line(L["This session"], L["%s in %s"]:format(Group(r.gained or 0), I.Duration(r.seconds or 0)))
      Line(L["Per hour"], (r.gained or 0) > 0 and Group(r.rate) or "--")
      Line(L["Next level in"], r.toLevel and I.Duration(r.toLevel) or "--", 0.49, 0.94, 0.56)
    end
    if total then
      Line(L["Time played"], I.Duration(total))
    end
  elseif data.kind == "played" then
    GameTooltip:AddLine(L["Level %d"]:format(data.level or 0), 1, 0.82, 0)
    local total, atLevel = X.Played()
    if total then
      Line(L["Time played"], I.Duration(total))
      Line(L["This level"], I.Duration(atLevel))
    else
      GameTooltip:AddLine(L["Type /played once to see your time here."], 0.72, 0.65, 0.49, true)
    end
  end
  if X.HINT then
    GameTooltip:AddLine(X.HINT, 0.55, 0.5, 0.4, true)
  end
  GameTooltip:Show()
end

-- Place ----------------------------------------------------------------------------------------------------------

local function GameBar()
  local bar = _G.MainStatusTrackingBarContainer
  if type(bar) == "table" and bar.GetWidth then
    return bar
  end
end

local function SavedPosition()
  local pos = T.LayoutGet(X.DB(), "pos")
  if type(pos) == "table" and type(pos[1]) == "string" and type(pos[2]) == "string" and type(pos[3]) == "number"
    and type(pos[4]) == "number" then
    return pos
  end
  return X.DEFAULT_POS
end

local followed = false
local function FollowGameBar(bar)
  if followed then
    return
  end
  followed = true
  bar:HookScript("OnShow", function()
    if X.running and X.DB().place == "game" then
      holder:Show()
    end
  end)
  bar:HookScript("OnHide", function()
    if X.running and X.DB().place == "game" then
      holder:Hide()
    end
  end)
end

function X.Place()
  if not holder then
    return
  end
  local db = X.DB()
  holder:ClearAllPoints()
  local game = db.place == "game" and GameBar()
  if game then
    holder:SetPoint("TOPLEFT", game, "TOPLEFT", 0, 0)
    holder:SetPoint("BOTTOMRIGHT", game, "BOTTOMRIGHT", 0, 0)
    holder:SetFrameLevel((game:GetFrameLevel() or 1) + 10)
    FollowGameBar(game)
    holder:SetShown(game:IsShown())
  else
    local pos = SavedPosition()
    holder:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4])
    holder:SetSize(X.Size("width"), X.Size("height"))
    holder:Show()
  end
  local h = holder:GetHeight() or 14
  for _, text in ipairs({ parts.left, parts.middle, parts.right }) do
    SetFont(text, math.max(9, math.min(14, math.floor(h * 0.75 + 0.5))))
  end
  SetFont(parts.gain, 12)
end

local function SavePosition()
  local left, top, width = holder:GetLeft(), holder:GetTop(), holder:GetWidth()
  local bottom = holder:GetBottom()
  if type(left) == "number" and type(bottom) == "number" and type(width) == "number" then
    T.LayoutSet(X.DB(), "pos", { "BOTTOM", "BOTTOMLEFT", math.floor(left + width / 2 + 0.5), math.floor(bottom + 0.5) })
  end
  X.Place()
end

function X.ResetPosition()
  T.LayoutSet(X.DB(), "pos", nil)
  X.Place()
end

local function BuildMover()
  local accent = { 0.94, 0.76, 0.31 }
  if X.Accent then
    accent = { X.Accent() }
  end
  mover = CreateFrame("Frame", nil, holder)
  mover:SetFrameStrata("DIALOG")
  mover:SetPoint("TOPLEFT", holder, "TOPLEFT", -3, 3)
  mover:SetPoint("BOTTOMRIGHT", holder, "BOTTOMRIGHT", 3, -3)
  mover:EnableMouse(true)
  mover:RegisterForDrag("LeftButton")
  local fill = mover:CreateTexture(nil, "BACKGROUND")
  fill:SetAllPoints(mover)
  fill:SetColorTexture(accent[1], accent[2], accent[3], 0.3)
  T.Outline(mover, 0, accent, 1, "BORDER")
  local label = mover:CreateFontString(nil, "OVERLAY")
  if X.Font then
    X.Font(label, 12)
  else
    label:SetFontObject(GameFontHighlight)
  end
  label:SetPoint("BOTTOM", mover, "TOP", 0, 3)
  label:SetText(L["Experience bar"])
  mover:SetScript("OnDragStart", function()
    holder:StartMoving()
  end)
  mover:SetScript("OnDragStop", function()
    holder:StopMovingOrSizing()
    SavePosition()
  end)
  mover:SetScript("OnMouseUp", function(_, button)
    if button == "RightButton" then
      holder:StopMovingOrSizing()
      X.ResetPosition()
    end
  end)
  mover:Hide()
end

local function ShowMover()
  if X.DB().place ~= "own" then
    return
  end
  if not mover then
    BuildMover()
  end
  st.editing = true
  BarAlpha(1)
  mover:Show()
end

local function HideMover()
  st.editing = false
  if mover then
    mover:Hide()
  end
  if holder then
    holder:StopMovingOrSizing()
  end
  X.Update(true)
end

local editHooked = false
local function HookEditMode()
  local manager = _G.EditModeManagerFrame
  if editHooked or type(manager) ~= "table" or not manager.HookScript then
    return
  end
  editHooked = true
  manager:HookScript("OnShow", ShowMover)
  manager:HookScript("OnHide", HideMover)
  if manager:IsShown() then
    ShowMover()
  end
end

-- After a change on the page.
function X.Refresh()
  if not holder then
    return
  end
  X.Place()
  st.kind = nil -- paint and place afresh, no pour
  X.Update(true)
end

-- Events ---------------------------------------------------------------------------------------------------------

local EVENTS = { "PLAYER_XP_UPDATE", "UPDATE_EXHAUSTION", "PLAYER_LEVEL_UP", "PLAYER_UPDATE_RESTING",
  "QUEST_LOG_UPDATE", "QUEST_WATCH_LIST_CHANGED", "UPDATE_FACTION", "TIME_PLAYED_MSG", "PLAYER_ENTERING_WORLD",
  "ENABLE_XP_GAIN", "DISABLE_XP_GAIN", "ADDON_LOADED", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED" }

local function OnEvent(_, event, ...)
  if event == "TIME_PLAYED_MSG" then
    local total, level = ...
    total, level = Num(total), Num(level)
    if total and level then
      st.played = { total = total, level = level, at = GetTime() }
    end
    return
  elseif event == "PLAYER_REGEN_DISABLED" or event == "PLAYER_REGEN_ENABLED" then
    st.combat = event == "PLAYER_REGEN_DISABLED"
    return
  elseif event == "ADDON_LOADED" then
    if ... == "Blizzard_EditMode" then
      HookEditMode()
    end
    return
  elseif event == "PLAYER_LEVEL_UP" and st.played then
    -- the level's own time starts again
    local total = X.Played()
    st.played = { total = total, level = 0, at = GetTime() }
  end
  X.Update(event == "PLAYER_ENTERING_WORLD")
end

function X.Enable()
  if holder then
    return
  end
  X.DB()
  Build()
  holder:SetScript("OnEvent", OnEvent)
  for _, event in ipairs(EVENTS) do
    pcall(holder.RegisterEvent, holder, event)
  end
  holder:SetScript("OnEnter", function(self)
    X.Tooltip(self)
  end)
  holder:SetScript("OnLeave", function()
    GameTooltip:Hide()
  end)
  holder:SetScript("OnShow", function()
    X.Wake()
  end)
  holder:SetScript("OnHide", function()
    holder:SetScript("OnUpdate", nil)
    awake = false
  end)
  X.running = true
  st.combat = InCombatLockdown and InCombatLockdown() or false
  X.Place()
  HookEditMode()
  T.OnLayoutChange(function()
    if X.running then
      X.Place()
    end
  end)
  X.Update(true)
  if X.OnEnabled then
    X.OnEnabled()
  end
end
