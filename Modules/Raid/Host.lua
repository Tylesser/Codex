local addonName, ns = ...

-- Raids in Codex (2026-12-10, the user's request after Forever's raids opened on 2026-12-09; standalone =
-- Tylesser - Raid Ready): what Raid.lua, RaidNotes.lua and RaidWindow.lua (the same files as RaidReady's) need from
-- their host. Settings in CodexDB.raid (a profile setting), data in CodexDB.raidData (account-wide, never in a
-- profile: Profiles.lua SKIP_TOP): characters, results, notes.

local C = {}
ns.raid = C

C.BRAND = "Codex"
C.COMMAND = "/codex raid"
C.FRAME = "CodexRaid" -- the window CodexRaidWindow, the note CodexRaidNote, the editor CodexRaidEditor

local SETTINGS = { door = true, results = true, notes = true, accept = true, share = true, runs = true, hourLine = true,
  runPanel = true }

function C.Settings()
  ns.db.raid = ns.Fill(type(ns.db.raid) == "table" and ns.db.raid or {}, SETTINGS)
  return ns.db.raid
end

function C.Data()
  ns.db.raidData = type(ns.db.raidData) == "table" and ns.db.raidData or {}
  return ns.db.raidData
end

-- The realm when the game gives none (Core.lua: the last one seen).
function C.HostRealm()
  return ns.RealmName()
end

function C.Say(text)
  ns.Say(text)
end

function C.Scalable(frame, id, opts)
  return ns.Scalable and ns.Scalable(frame, id, opts) or frame
end

-- The look: Codex's widgets in the chosen theme.
function C.Panel(frame)
  ns.UI.Panel(frame, { cornerSize = 12 })
end

function C.Inset(frame)
  ns.UI.Inset(frame:GetParent(), frame)
end

function C.Heading(parent, text, size)
  return ns.UI.Heading(parent, text, size or 15)
end

-- color: "text", "muted", "bright", "accent", "good", "warn", "bad"
function C.Text(parent, size, color)
  return ns.UI.Text(parent, "body", size or 12, color or "text")
end

function C.Color(key)
  local theme = ns.Theme()
  local color = theme[key] or theme.text
  return color[1], color[2], color[3]
end

function C.Button(parent, width, height, text)
  return ns.UI.Button(parent, width, height, text)
end

function C.CloseButton(parent)
  return ns.UI.CloseButton(parent)
end

function C.OpenOptions()
  ns.ShowPage("raid")
end

-- Raid Ready asks this at its PLAYER_LOGIN: while Codex's own copy runs (forced on with Raid Ready installed), Raid
-- Ready stays idle so no line is printed twice.
function ns.API.RaidModuleOn()
  return ns.db ~= nil and ns.ModuleState("raid") == "on"
end

-- Raid Ready's /raidready and compartment open Codex's window while Codex does the job.
function ns.API.ShowRaidWindow()
  if C.started then
    C.ToggleWindow()
  else
    ns.ShowPage("raid")
  end
end
