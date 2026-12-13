local addonName, ns = ...
local L = ns.L

-- The experience bar in Codex: the host the shared XPBar.lua (the same as Tylesser - Brimful's) reads from. Loaded
-- before it.

local X = {}
ns.xpbar = X

X.MEDIA = "Interface\\AddOns\\Codex\\Modules\\Bars\\Media\\"
X.FRAME = "CodexXPBar"
X.HINT = L["Codex > Info bars > Experience bar has its options."]

function X.HostDB(defaults)
  local db = ns.Fill(type(ns.db.xpbar) == "table" and ns.db.xpbar or {}, defaults)
  ns.db.xpbar = db
  return db
end

local function Theme()
  return ns.InkTheme and ns.InkTheme() or ns.Theme()
end

function X.Accent()
  local accent = Theme().accent or { 0.94, 0.76, 0.31 }
  return accent[1], accent[2], accent[3]
end

function X.Line()
  local theme = Theme()
  local line = theme.titlebar and theme.titlebar.line or theme.accent or { 0.78, 0.54, 0.12 }
  return line[1], line[2], line[3]
end

function X.Font(fontString, size)
  ns.UI.Font(fontString, "body", size, "bright")
end

-- The bar's texts follow Info bars > Fonts.
ns.AddFontElement({ key = "xpbar.text", group = "info", label = L["Experience bar text"], base = 11 })
function X.Restyle(fontString)
  ns.RestyleFont(fontString, "xpbar.text")
end

function X.Changed()
  ns.Fire("XPBAR_CHANGED")
end

function X.OnEnabled()
  ns.OnFontStyle(function(key)
    if key == "xpbar.text" and X.running then
      X.Place()
    end
  end)
end

-- Tylesser - Brimful asks this at PLAYER_LOGIN: true while Codex's own copy runs (the player forced it on).
ns.API.XPBarModuleOn = function()
  return ns.ModuleState("xpbar") == "on"
end

-- The liquids' gallery window (XPGallery.lua): a Codex panel with a title and a close button, Escape, Alt-scaling,
-- gamepad.
X.GALLERY_NAME = "CodexXPBarGallery"

function X.NewGalleryWindow(name, title)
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
  ns.Scalable(frame, "xpBarGallery")
  return frame
end

function X.GalleryText(parent, size, kind)
  return ns.UI.Text(parent, "body", size, kind == "bright" and "bright" or kind == "accent" and "accent" or "muted")
end
