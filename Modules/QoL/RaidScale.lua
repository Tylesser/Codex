local addonName, ns = ...
local L = ns.L

-- Smaller raid frames in big groups (2026-12-03, the user found Blizzard's raid frames too big in battlegrounds):
-- the game's raid frame container is scaled down while the group has more than a chosen number of players (or you
-- are in a battleground), and back to its own scale otherwise. Off by default.
--
-- What the game does (forever branch, read 2026-12-03):
-- - Blizzard_CompactRaidFrames/Blizzard_CompactRaidFrameContainer.xml: `CompactRaidFrameContainer` (ResizeLayoutFrame
--   + EditModeUnitFrameSystemTemplate, parent UIParent, alwaysUseTopLeftAnchor). Its members are secure unit buttons,
--   so the container is protected through its children: its scale and points are only changed out of combat (a change
--   in a fight waits for PLAYER_REGEN_ENABLED).
-- - Blizzard_EditMode/Shared/EditModeSystemTemplates.lua: EditModeSystemMixin:OnSystemLoad swaps the frame's SetScale /
--   SetPoint / ClearAllPoints for overrides and keeps the C methods as SetScaleBase / SetPointBase / ClearAllPointsBase.
--   SetScaleOverride moves the points by old / new scale (so the frame stays put) and calls Edit Mode's anchor
--   bookkeeping (SetPointOverride -> OnEditModeSystemAnchorChanged). Edit Mode itself scales a unit frame system only
--   through EditModeUnitFrameSystemMixin:UpdateSystemSettingFrameSize (the "Frame Size" setting); whether Forever's
--   raid system has that setting comes from the C side's layouts, so it is followed, not assumed: a post hook on the
--   frame's SetScale takes Blizzard's new scale as the base. ApplySystemAnchor (layout changes) puts the saved place
--   back: a post hook on it re-reads the place and scales it again.
-- Codex never calls the overrides (they would run Edit Mode's bookkeeping from our code) and never Edit Mode setters
-- or C_EditMode: only SetScaleBase / SetPointBase, the C methods. The points keep their anchor and are moved by
-- base / scale, the same sums SetScaleOverride does, so the anchored corner (top left, the container's own rule)
-- stays where the player put it and the frames shrink towards it. While Edit Mode is open the container is at the
-- game's own scale (EventRegistry "EditMode.Enter" / "EditMode.Exit"), so moving it there saves real positions.

local Q = ns.qol
local KEY = "raidScale"
local R = {}
Q.raidScale = R

R.SIZES = {}
for _, size in ipairs({ 10, 15, 20, 25, 30 }) do
  R.SIZES[#R.SIZES + 1] = { size, L["More than %d players"]:format(size) }
end
R.SCALES = {}
for percent = 70, 95, 5 do
  R.SCALES[#R.SCALES + 1] = { percent / 100, ("%d%%"):format(percent) }
end

-- base: Blizzard's own scale while ours is on; points: the container's points at that scale; applied: our scale
local state = { base = nil, points = nil, applied = nil, dirty = false, editMode = false, busy = false }
R.state = state

local function Readable(value)
  return value ~= nil and (not canaccessvalue or canaccessvalue(value))
end

local function Number(value)
  return type(value) == "number" and Readable(value) and value or nil
end

local function InCombat()
  return InCombatLockdown and InCombatLockdown() or false
end

local function Container()
  local frame = _G.CompactRaidFrameContainer
  return type(frame) == "table" and frame or nil
end
R.Container = Container

-- The C methods (Edit Mode keeps them as ...Base on its systems).
local function SetScaleC(frame, scale)
  local set = frame.SetScaleBase or frame.SetScale
  return pcall(set, frame, scale)
end

local function SetPointC(frame, ...)
  local set = frame.SetPointBase or frame.SetPoint
  return pcall(set, frame, ...)
end

-- The container's points: { { point, relativeTo, relativePoint, x, y } }, or nil when one can't be read.
local function ReadPoints(frame)
  local count = frame.GetNumPoints and Number((select(2, pcall(frame.GetNumPoints, frame)))) or 5
  local points = {}
  for index = 1, count do
    local ok, point, relativeTo, relativePoint, x, y = pcall(frame.GetPoint, frame, index)
    if not ok then
      return nil
    end
    if point == nil then
      break
    end
    if not (Readable(point) and Readable(relativePoint) and Number(x or 0) and Number(y or 0)) then
      return nil
    end
    points[#points + 1] = { point, relativeTo, relativePoint, x or 0, y or 0 }
  end
  return points
end
R.ReadPoints = ReadPoints

-- Each point again, its offsets times `factor` (offsets are in the frame's own scale).
local function PutPoints(frame, points, factor)
  for _, p in ipairs(points or {}) do
    SetPointC(frame, p[1], p[2], p[3], p[4] * factor, p[5] * factor)
  end
end

-- The scale factor wanted right now: 1 = the game's own.
function R.Wanted()
  if not Q.On(KEY) or state.editMode then
    return 1
  end
  local db = Q.DB()
  local big = false
  if db.raidScaleBattlegrounds ~= false and IsInInstance then
    local ok, inside, kind = pcall(IsInInstance)
    big = ok and Readable(inside) and inside and kind == "pvp" or false
  end
  if not big and GetNumGroupMembers then
    local members = Number((select(2, pcall(GetNumGroupMembers))))
    big = members ~= nil and members > (tonumber(db.raidScaleOver) or 20)
  end
  if not big then
    return 1
  end
  return tonumber(db.raidScaleTo) or 0.8
end

local waiting
local function Later()
  if not waiting then
    waiting = CreateFrame("Frame")
    waiting:SetScript("OnEvent", function(self)
      self:UnregisterAllEvents()
      R.Apply()
    end)
  end
  waiting:RegisterEvent("PLAYER_REGEN_ENABLED")
end

local Hook

-- Brings the container in line with R.Wanted(). Out of combat only (else after the fight).
function R.Apply()
  local frame = Container()
  if not frame then
    return
  end
  if InCombat() then
    Later()
    return
  end
  local want = R.Wanted()
  if want == 1 then
    if state.base then
      state.busy = true
      SetScaleC(frame, state.base)
      PutPoints(frame, state.points, 1)
      state.busy = false
    end
    state.base, state.points, state.applied, state.dirty = nil, nil, nil, false
    return
  end
  Hook(frame)
  if not state.base then
    state.base = Number(frame:GetScale()) or 1
    state.points = ReadPoints(frame)
    state.dirty = true
  end
  local target = state.base * want
  if state.applied == target and not state.dirty then
    return
  end
  state.busy = true
  SetScaleC(frame, target)
  if state.points then -- (unreadable points: scaled where it is, nothing moved)
    PutPoints(frame, state.points, state.base / target)
  end
  state.busy = false
  state.applied, state.dirty = target, false
end

-- Blizzard changed the scale (Edit Mode's frame size) or put the saved place back: that is the base now.
local function Rebased(scale)
  if state.busy or not state.base then
    return
  end
  local frame = Container()
  if scale then
    state.base = Number(scale) or state.base
  end
  state.points = frame and ReadPoints(frame) or state.points
  state.applied, state.dirty = nil, true
  R.Apply()
end

local hookedFrame
function Hook(frame)
  if hookedFrame == frame then
    return
  end
  hookedFrame = frame
  if frame.SetScale then
    hooksecurefunc(frame, "SetScale", function(_, scale)
      Rebased(scale)
    end)
  end
  if frame.ApplySystemAnchor then
    hooksecurefunc(frame, "ApplySystemAnchor", function()
      -- the saved place is at Blizzard's scale (ours is still set): read it as the base place
      if not state.busy and state.base then
        state.points = ReadPoints(frame) or state.points
        state.applied, state.dirty = nil, true
        R.Apply()
      end
    end)
  end
end

local events
local function Listen()
  if events then
    return
  end
  events = CreateFrame("Frame")
  for _, event in ipairs({ "GROUP_ROSTER_UPDATE", "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "ADDON_LOADED" }) do
    events:RegisterEvent(event)
  end
  events:SetScript("OnEvent", function(_, event, name)
    if event == "ADDON_LOADED" and name ~= "Blizzard_CompactRaidFrames" then
      return
    end
    if Q.On(KEY) or state.base then
      R.Apply()
    end
  end)
  local registry = _G.EventRegistry
  if type(registry) == "table" and type(registry.RegisterCallback) == "function" then
    pcall(registry.RegisterCallback, registry, "EditMode.Enter", function()
      state.editMode = true
      R.Apply()
    end, R)
    pcall(registry.RegisterCallback, registry, "EditMode.Exit", function()
      state.editMode = false
      R.Apply()
    end, R)
  end
end

local function Changed()
  if Q.On(KEY) then
    Listen()
  end
  if Q.On(KEY) or state.base then
    R.Apply()
  end
end

Q.AddToggle({
  key = KEY,
  name = L["Smaller raid frames in big groups"],
  desc = L["The game's raid frames shrink while your group is bigger than the size you pick, and in battlegrounds; back to their own size otherwise. Only out of combat (a change in a fight waits for its end). The frames shrink towards their top left corner, which stays where you put them; in Edit Mode they show at their own size."],
  default = false,
  order = 66,
  Enable = function()
    if Q.On(KEY) then
      Listen()
      R.Apply()
    end
  end,
  Changed = Changed,
  options = {
    { key = "raidScaleOver", kind = "choice", name = L["Shrink when"], default = 20, choices = R.SIZES, Changed = Changed },
    { key = "raidScaleBattlegrounds", name = L["Always in battlegrounds"], Changed = Changed },
    { key = "raidScaleTo", kind = "stepper", name = L["Shrink to"], default = 0.8, values = R.SCALES, Changed = Changed },
  },
})
