local addonName, ns = ...
local S = ns.S

-- Raid warnings and boss emotes: the big centred messages (a raid leader's /rw, a boss's emote or whisper "...
-- casts Flame Breath!") in the theme's heading font with a black outline and shadow, so they stay readable over
-- any part of the game world. Blizzard keeps each message's colour (raid warning orange, boss emote and boss
-- whisper colours: ChatTypeInfo), its size animation (the text grows from 20 to 30 px and back), its fading and
-- its place. A theme without a heading font keeps the game's face and only gets the outline.
--
-- What the game does (forever branch, Blizzard_RaidWarning, read 2026-12-10; loads on Forever: its toc has no
-- AllowLoadGameType limit, unlike Blizzard_EncounterTimeline / Blizzard_EncounterWarnings, which are retail only):
-- - RaidWarning.xml: one frame, `RaidWarningFrame` (RaidWarningFrameTemplate + EditModeRaidWarningSystemTemplate,
--   parent UIParent, strata HIGH). Forever has no separate RaidBossEmoteFrame: the one frame shows raid warnings
--   AND boss emotes / whispers (RaidWarningUtil.MessageTypes.Standard), up to 4 messages and 5 lines.
-- - RaidWarning.lua: the messages are font strings from a pool on the frame
--   (CreateFontStringPool(self, "ARTWORK", 0, "GameFontNormalHuge", ResetString)). AddMessage takes one from the
--   pool (AcquireOrEvictSlot -> AcquireString), then SetText (the message may be a secret value), SetTextColor,
--   line limits (GetNumLines) and layout. Pooled strings are reused: ResetString clears the text and points but
--   never the font, so a string styled once stays styled.
-- - FadingFrame (Blizzard_FrameXMLUtil): the size animation calls SetTextHeight every frame; a font set with
--   SetFont stays under it.
-- - Blizzard_PrivateAurasUI's RaidBossEmoteFramePrivate (private aura warnings) lives in Blizzard's secure
--   environment: out of reach and left alone.
--
-- How it is styled: a post-hook on the frame's AcquireString (it has no arguments but the frame: no secret value
-- passes through it) styles every font string of the frame not styled yet, right after Blizzard takes one from
-- the pool and before Blizzard sets its text, so the line limits are counted in our font. Strings that exist when
-- the part runs are styled then.
-- Forever pitfalls:
-- * Never hook AddMessage / OnEvent: their arguments are the message text, which can be secret. Never read a
--   string's text, size or line count (secret with a secret message); GetFont only gives the font's own size.
-- * Never call the frame's own functions (AddMessage, UpdateLayout, ClearMessages, UpdateShownState) or Edit
--   Mode's: they run Blizzard's layout and Edit Mode bookkeeping from our code.
-- * Nothing is written on Blizzard's frame or its strings: which strings are styled is kept in our own weak table.

local OUTLINE = "OUTLINE"
local FALLBACK_SIZE = 20 -- GameFontNormalHuge

local styled = setmetatable({}, { __mode = "k" })

local function Readable(value)
  return value ~= nil and (not canaccessvalue or canaccessvalue(value))
end

-- The theme's heading font (already the game's font on clients whose letters it can't write: Theme.lua,
-- ns.FontForLocale), or nil.
local function Face()
  local font = S.Theme().font
  local head = type(font) == "table" and font.head or nil
  return type(head) == "string" and head ~= "" and head or nil
end

local function Style(fontString)
  if styled[fontString] or not S.IsRegion(fontString) or fontString:GetObjectType() ~= "FontString" then
    return
  end
  if type(fontString.GetFont) ~= "function" or type(fontString.SetFont) ~= "function" then
    return
  end
  local path, size = fontString:GetFont()
  path = Readable(path) and type(path) == "string" and path or nil
  size = Readable(size) and type(size) == "number" and size > 0 and size or FALLBACK_SIZE
  local face = Face() or path or STANDARD_TEXT_FONT
  if type(face) ~= "string" then
    return
  end
  fontString:SetFont(face, size, OUTLINE)
  if fontString.SetShadowOffset and fontString.SetShadowColor then
    -- over the game world, on every theme (a light theme's soft text shadow would vanish on bright ground)
    fontString:SetShadowOffset(1, -1)
    fontString:SetShadowColor(0, 0, 0, 1)
  end
  styled[fontString] = true
end

local function StyleAll(frame)
  if type(frame.GetRegions) ~= "function" then
    return
  end
  for _, region in ipairs({ frame:GetRegions() }) do
    Style(region)
  end
end

local function Install()
  local frame = S.Get("RaidWarningFrame")
  if not S.Usable(frame) or S.Protected(frame) or not S.Once(frame, "raidwarning") then
    return
  end
  StyleAll(frame)
  S.HookMethod(frame, "AcquireString", function()
    StyleAll(frame)
  end)
end

S.Part("raidwarning", function()
  if S.Get("RaidWarningFrame") then
    Install()
  else
    S.OnAddOn("Blizzard_RaidWarning", Install)
  end
end)
