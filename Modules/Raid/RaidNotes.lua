local addonName, ns = ...
local L = ns.L

-- Boss notes (2026-12-10; shared byte for byte with Tylesser - Raid Ready). The player (or the raid leader) writes a
-- note per boss, or one per raid; it shows in a small box when the boss is pulled (ENCOUNTER_START) or when you come
-- into the raid, and goes away after the fight. Tactics are never shipped: the new raids' bosses are new and nothing
-- checkable says how they fight, so the notes are the players' own.
--
-- Keys: "e<encounterID>" for a boss, "m<mapID>" for a raid. data.notes[key] = text (yours), data.received[key] =
-- { from, text, at } (the last note sent to you).
--
-- Sending: "Send to the group" sends your note through hidden addon messages (prefix C.PREFIX, the raid's or party's
-- channel), "1:H:<key>:<parts>:<title>" then "1:P:<key>:<n>:<text piece>" (pieces of at most PIECE bytes, never cut
-- inside a letter). Only from a click, never in combat or while the game locks chat (InChatMessagingLockdown: it
-- waits for PLAYER_REGEN_ENABLED). Received only from the group's leader or an assistant, and only with the "accept"
-- setting on. CHAT_MSG_ADDON can be secret while chat is locked (SecretInChatMessagingLockdown): such messages are
-- dropped unread. Raid Ready and Codex use the same prefix, so they understand each other. The same prefix carries
-- the raid check ("1:Q", "1:S:...", RaidCheck.lua) and the break bar ("1:B:<seconds>", RaidTimers.lua).

local C = ns.raid

C.PREFIX = "TylesserRaid" -- (at most 16 characters)
local VERSION = "1"
local PIECE = 200 -- an addon message holds 255 bytes
local MAX_NOTE = 2000

local Str, Num, Ask = C.Str, C.Num, C.Ask

function C.Notes()
  local data = C.Data()
  data.notes = type(data.notes) == "table" and data.notes or {}
  data.received = type(data.received) == "table" and data.received or {}
  return data.notes, data.received
end

-- The title of a note key: the boss's or the raid's name.
function C.NoteTitle(key)
  local kind, id = tostring(key):match("^(%a)(%d+)$")
  id = tonumber(id)
  if kind == "e" and id then
    return C.BossName(id)
  elseif kind == "m" and id and C.RAID_BY_MAP[id] then
    return C.RaidName(C.RAID_BY_MAP[id])
  end
  return tostring(key)
end

function C.SetNote(key, text)
  local notes = C.Notes()
  text = type(text) == "string" and text:gsub("^%s+", ""):gsub("%s+$", "") or ""
  if #text > MAX_NOTE then
    text = text:sub(1, MAX_NOTE)
  end
  notes[key] = text ~= "" and text or nil
end

function C.NoteOf(key)
  local notes, received = C.Notes()
  local got = received[key]
  return notes[key], type(got) == "table" and got or nil
end

-- The note box ------------------------------------------------------------------------------------------------------

local box
local BOX_WIDTH = 320

local function BuildBox()
  box = CreateFrame("Frame", C.FRAME .. "Note", UIParent)
  box:Hide()
  box:SetSize(BOX_WIDTH, 80)
  box:SetFrameStrata("MEDIUM")
  box:SetClampedToScreen(true)
  box:EnableMouse(true)
  box:SetMovable(true)
  box:RegisterForDrag("LeftButton")
  box:SetScript("OnDragStart", box.StartMoving)
  box:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local point, _, relative, x, y = self:GetPoint(1)
    C.Data().notePos = { point = point, relative = relative, x = x, y = y }
  end)
  C.Panel(box)
  box.title = C.Heading(box, "", 13)
  box.title:SetPoint("TOPLEFT", 12, -10)
  box.title:SetPoint("RIGHT", -34, 0)
  box.title:SetJustifyH("LEFT")
  box.close = C.CloseButton(box)
  box.close:SetPoint("TOPRIGHT", -6, -6)
  box.text = C.Text(box, 12, "text")
  box.text:SetPoint("TOPLEFT", box.title, "BOTTOMLEFT", 0, -6)
  box.text:SetWidth(BOX_WIDTH - 24)
  box.text:SetJustifyH("LEFT")
  box.text:SetJustifyV("TOP")
  box.text:SetWordWrap(true)
  local pos = C.Data().notePos
  if type(pos) == "table" and pos.point then
    box:SetPoint(pos.point, UIParent, pos.relative or pos.point, pos.x or 0, pos.y or 0)
  else
    box:SetPoint("TOP", UIParent, "TOP", 0, -140)
  end
  C.Scalable(box, "raidNote")
  return box
end

-- Shows the note of `key` (an encounter ID or a note key) when there is one. Returns whether it showed.
function C.ShowNoteFor(key, force)
  if type(key) == "number" then
    key = "e" .. key
  end
  if not force and not C.Settings().notes then
    return false
  end
  local mine, got = C.NoteOf(key)
  local parts = {}
  if mine then
    parts[#parts + 1] = mine
  end
  if got and got.text and got.text ~= mine then
    parts[#parts + 1] = L["From %s:"]:format(got.from or "?") .. "\n" .. got.text
  end
  if #parts == 0 then
    if box then
      box:Hide()
    end
    return false
  end
  if not box then
    BuildBox()
  end
  box.key = key
  box.title:SetText(C.NoteTitle(key))
  box.text:SetText(table.concat(parts, "\n\n"))
  local height = Num(box.text:GetStringHeight()) or 40
  box:SetHeight(math.max(60, height + 46))
  box:Show()
  return true
end

-- After a fight: the boss's note goes away a few seconds later (a raid's note stays until closed).
function C.HideNoteSoon(id)
  local key = "e" .. tostring(id)
  local function Hide()
    if box and box.key == key then
      box:Hide()
    end
  end
  if C_Timer and C_Timer.After then
    C_Timer.After(8, Hide)
  else
    Hide()
  end
end

function C.NoteBox()
  return box
end

-- Sending -----------------------------------------------------------------------------------------------------------

function C.RegisterPrefix()
  local register = C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix or RegisterAddonMessagePrefix
  Ask(register, C.PREFIX)
end

-- Pieces of at most `size` bytes, never cut inside a UTF-8 letter.
function C.Pieces(text, size)
  local pieces, at = {}, 1
  while at <= #text do
    local stop = math.min(#text, at + size - 1)
    while stop < #text and stop > at do
      local byte = text:byte(stop + 1)
      if byte < 0x80 or byte >= 0xC0 then
        break
      end
      stop = stop - 1
    end
    pieces[#pieces + 1] = text:sub(at, stop)
    at = stop + 1
  end
  return pieces
end

function C.GroupChannel()
  if Ask(IsInRaid) == true then
    return "RAID"
  elseif Ask(IsInGroup) == true then
    return "PARTY"
  end
end

function C.ChatLocked()
  return C.InCombat() or (C_ChatInfo and C_ChatInfo.InChatMessagingLockdown
    and Ask(C_ChatInfo.InChatMessagingLockdown) == true) or false
end

local queue = {} -- notes waiting for the end of the fight / the chat lock

-- Sends your note of `key` to the group. Returns "sent", "queued", "nogroup" or "empty".
function C.SendNote(key)
  local text = C.NoteOf(key)
  if not text then
    return "empty"
  end
  local channel = C.GroupChannel()
  if not channel then
    return "nogroup"
  end
  if C.ChatLocked() then
    queue[key] = true
    return "queued"
  end
  local send = C_ChatInfo and C_ChatInfo.SendAddonMessage or SendAddonMessage
  local pieces = C.Pieces(text, PIECE)
  local title = C.NoteTitle(key):sub(1, 120)
  Ask(send, C.PREFIX, table.concat({ VERSION, "H", key, tostring(#pieces), title }, ":"), channel)
  for index, piece in ipairs(pieces) do
    Ask(send, C.PREFIX, table.concat({ VERSION, "P", key, tostring(index), piece }, ":"), channel)
  end
  return "sent"
end

function C.SendPending()
  if C.ChatLocked() then
    return
  end
  for key in pairs(queue) do
    queue[key] = nil
    C.SendNote(key)
  end
end

-- Receiving ---------------------------------------------------------------------------------------------------------

local incoming = {} -- [sender .. key] = { parts, count, title }

local function Leads(name)
  return Ask(UnitIsGroupLeader, name) == true or Ask(UnitIsGroupAssistant, name) == true
end

-- A hidden message from someone. Returns what it did (tests): "header", "piece", "stored" or nil.
function C.OnAddonMessage(prefix, text, _, sender)
  if not (Str(prefix) and prefix == C.PREFIX and Str(text) and Str(sender)) then
    return nil
  end
  local short = Ambiguate and Ask(Ambiguate, sender, "none") or sender
  short = Str(short) or sender
  local me = Str(Ask(UnitName, "player"))
  if me and (short == me or sender == me) then
    return nil
  end
  -- the raid check (anyone in the group; RaidCheck.lua) and the break bar (leaders only; RaidTimers.lua)
  if text:match("^%d+:[QS]") then
    return C.OnCheckMessage and C.OnCheckMessage(text, short) or nil
  elseif text:match("^%d+:B:") then
    return Leads(short) and C.OnTimerMessage and C.OnTimerMessage(text) or nil
  end
  if not C.Settings().accept then
    return nil
  end
  if not Leads(short) then
    return nil
  end
  local version, kind, key, number, body = text:match("^(%d+):(%a):([em]%d+):(%d+):(.*)$")
  if version ~= VERSION then
    return nil
  end
  number = tonumber(number)
  local slot = sender .. "\t" .. key
  if kind == "H" then
    incoming[slot] = { parts = {}, count = number, title = body }
    return "header"
  elseif kind == "P" then
    local note = incoming[slot]
    if not note or not number or number < 1 or number > (note.count or 0) then
      return nil
    end
    note.parts[number] = body
    for index = 1, note.count do
      if not note.parts[index] then
        return "piece"
      end
    end
    incoming[slot] = nil
    local _, received = C.Notes()
    received[key] = { from = short, text = table.concat(note.parts):sub(1, MAX_NOTE), at = C.Now() }
    C.Say(L["%s sent you their note for %s."]:format(short, note.title ~= "" and note.title or C.NoteTitle(key)))
    if C.RefreshWindow then
      C.RefreshWindow()
    end
    return "stored"
  end
end
