local addonName, ns = ...
local L = ns.L

-- Pull and break timers (2026-12-10; shared byte for byte with Codex's Modules/Raid).
-- * Pull: the game's own countdown (C_PartyInfo.DoCountdown, HasRestrictions in the forever docs: only from a click
--   or a typed command, never from a timer); everyone sees the game's numbers, addon or not.
-- * Break: a bar at the top of the screen counting down, sent to the group (hidden addon message "1:B:<seconds>",
--   "1:B:0" cancels) so everyone with Raid Ready or Codex gets the same bar; taken only from the leader or an
--   assistant, like notes. A sound when it ends.

local C = ns.raid
local Num, Str, Ask = C.Num, C.Str, C.Ask
local VERSION = "1"

C.PULL_DEFAULT, C.BREAK_DEFAULT = 10, 5 * 60
C.MAX_PULL, C.MAX_BREAK = 60, 60 * 60

-- The pull countdown. Returns "started", "refused" or "noapi".
function C.Pull(seconds)
  seconds = math.max(1, math.min(C.MAX_PULL, math.floor(tonumber(seconds) or C.PULL_DEFAULT)))
  local party = C_PartyInfo
  if not (party and party.DoCountdown) then
    return "noapi"
  end
  local ok = Ask(party.DoCountdown, seconds)
  return ok == false and "refused" or "started"
end

-- The bar -----------------------------------------------------------------------------------------------------------

local bar
local breakEnd

local function Build()
  bar = CreateFrame("Frame", C.FRAME .. "Break", UIParent)
  bar:Hide()
  bar:SetSize(240, 34)
  bar:SetPoint("TOP", UIParent, "TOP", 0, -90)
  bar:SetFrameStrata("MEDIUM")
  bar:SetClampedToScreen(true)
  bar:EnableMouse(true)
  bar:SetMovable(true)
  bar:RegisterForDrag("LeftButton")
  bar:SetScript("OnDragStart", bar.StartMoving)
  bar:SetScript("OnDragStop", bar.StopMovingOrSizing)
  C.Panel(bar)
  bar.text = C.Heading(bar, "", 14)
  bar.text:SetPoint("CENTER", -10, 0)
  bar.close = C.CloseButton(bar)
  bar.close:SetPoint("RIGHT", -5, 0)
  bar:SetScript("OnUpdate", function(self)
    C.TickBreak()
  end)
  return bar
end

function C.TickBreak()
  if not (bar and breakEnd) then
    return
  end
  local left = breakEnd - (Num(Ask(GetTime)) or 0)
  if left <= 0 then
    breakEnd = nil
    bar:Hide()
    C.Say(L["The break is over."])
    local sound = SOUNDKIT and SOUNDKIT.READY_CHECK
    if sound then
      Ask(PlaySound, sound, "Master")
    end
    return
  end
  bar.text:SetText(L["Break: %d:%02d"]:format(math.floor(left / 60), math.floor(left % 60)))
end

-- Shows (seconds > 0) or ends the break bar here.
function C.ShowBreak(seconds)
  seconds = math.floor(tonumber(seconds) or 0)
  if seconds <= 0 then
    breakEnd = nil
    if bar then
      bar:Hide()
    end
    return
  end
  if not bar then
    Build()
  end
  breakEnd = (Num(Ask(GetTime)) or 0) + math.min(seconds, C.MAX_BREAK)
  bar:Show()
  C.TickBreak()
end

function C.BreakBar()
  return bar
end

-- A break for the group (from a click or a command): here, and to the others. Returns "sent", "queued", "solo".
local pendingBreak
function C.StartBreak(seconds)
  seconds = math.max(0, math.min(C.MAX_BREAK, math.floor(tonumber(seconds) or C.BREAK_DEFAULT)))
  C.ShowBreak(seconds)
  if not C.GroupChannel() then
    return "solo"
  end
  if C.ChatLocked() then
    pendingBreak = seconds
    return "queued"
  end
  local send = C_ChatInfo and C_ChatInfo.SendAddonMessage or SendAddonMessage
  Ask(send, C.PREFIX, VERSION .. ":B:" .. seconds, C.GroupChannel())
  return "sent"
end

function C.SendBreakPending()
  if pendingBreak and not C.ChatLocked() then
    local seconds = pendingBreak
    pendingBreak = nil
    local send = C_ChatInfo and C_ChatInfo.SendAddonMessage or SendAddonMessage
    Ask(send, C.PREFIX, VERSION .. ":B:" .. seconds, C.GroupChannel())
  end
end

-- "1:B:<seconds>" from the leader or an assistant (RaidNotes.lua checks who). Returns "break" or nil.
function C.OnTimerMessage(text)
  local seconds = text:match("^" .. VERSION .. ":B:(%d+)$")
  if not seconds then
    return nil
  end
  C.ShowBreak(tonumber(seconds))
  return "break"
end
