local addonName, ns = ...

-- Cast bar looks in Codex: the host the shared files (Styles.lua, FX.lua, CastBars.lua, the same as Tylesser -
-- Spellweave's) read from. Loaded before them.

local CB = {}
ns.castbars = CB

CB.MEDIA = "Interface\\AddOns\\Codex\\Modules\\Bars\\Media\\"

function CB.HostDB(defaults)
  local db = ns.Fill(type(ns.db.castbars) == "table" and ns.db.castbars or {}, defaults)
  ns.db.castbars = db
  return db
end

-- The theme's accent (the "theme" look's colours).
function CB.Accent()
  local theme = ns.InkTheme and ns.InkTheme() or ns.Theme()
  local accent = theme and theme.accent or { 0.94, 0.76, 0.31 }
  return accent[1], accent[2], accent[3]
end

function CB.Font(fontString, size)
  ns.UI.Font(fontString, "body", size)
end

function CB.Changed()
  ns.Fire("CASTBARS_CHANGED")
end

-- Codex's own unit frames (Skins/UnitFrames.lua) reach the enemy marks through the global API.
function CB.OnEnabled()
  ns.API.CastEnemy = CB.CastEnemy
end

-- Tylesser - Spellweave asks this at PLAYER_LOGIN: true while Codex's own copy runs (the player forced it on), so
-- the two never draw over the same bar.
ns.API.CastBarsModuleOn = function()
  return ns.ModuleState("castbars") == "on"
end

-- The gallery's window (Gallery.lua): a Codex panel with a title and a close button, Escape, Alt-scaling, gamepad.
CB.GALLERY_NAME = "CodexCastBarGallery"

function CB.NewWindow(name, title)
  local UI = ns.UI
  local frame = CreateFrame("Frame", name, UIParent)
  frame:SetFrameStrata("DIALOG")
  frame:SetClampedToScreen(true)
  frame:SetMovable(true)
  frame:EnableMouse(true)
  frame:RegisterForDrag("LeftButton")
  frame:SetScript("OnDragStart", frame.StartMoving)
  frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
  frame:SetPoint("CENTER")
  frame:SetSize(400, 300)
  UI.Panel(frame, { cornerSize = 14 })
  local heading = UI.Text(frame, "head", 15, "accent")
  heading:SetPoint("TOPLEFT", 16, -14)
  heading:SetText(title)
  local close = UI.CloseButton(frame)
  close:SetPoint("TOPRIGHT", -10, -10)
  table.insert(UISpecialFrames, name)
  frame.contentTop = 42
  ns.Scalable(frame, "castBarGallery")
  return frame
end

function CB.Text(parent, size, kind)
  return ns.UI.Text(parent, "body", size, kind == "bright" and "bright" or kind == "accent" and "accent" or "muted")
end
