local addonName, ns = ...
local L = ns.L

-- Raids: registration, its info bar text and /codex raid. The feature is Raid.lua, RaidNotes.lua and RaidWindow.lua
-- (shared with the standalone Tylesser - Raid Ready).

local C = ns.raid

-- The info bar's "Raids" text: bosses down this week and the reset; the tooltip lists every raid and your
-- attunement; a click opens the window. Added only once the info bar module exists (it loads first).
local I = ns.infobar
if I and I.Add then
  I.Add({
    id = "raids", name = L["Raids"], icon = "Shield",
    events = { "UPDATE_INSTANCE_INFO", "ENCOUNTER_END" },
    Value = function()
      if not C.started then
        return L["Raids"], "--", "muted"
      end
      local me = C.Me()
      local killed, total = 0, 0
      for _, raid in ipairs(C.RAIDS) do
        local lock = C.LockOf(me, raid)
        killed = killed + (lock and lock.killed or 0)
        total = total + raid.bosses
      end
      local reset = C.ResetIn()
      return L["Raids"], ("%d/%d"):format(killed, total), killed > 0 and "bright" or "muted",
        reset and C.Clock(reset) or nil, "muted"
    end,
    Tooltip = function(tip)
      tip:Title(L["Raids"])
      if not C.started then
        tip:Line(L["The Raids module is off."], nil, "muted")
        return
      end
      local me = C.Me()
      for _, raid in ipairs(C.RAIDS) do
        local text, color = C.LockText(me, raid)
        tip:Line(C.RaidName(raid), text, "text", color)
      end
      for _, lock in ipairs(C.DungeonLocks(me)) do
        tip:Line(C.DungeonName(lock), C.Clock(lock.reset - C.Now()), "text", "warn")
      end
      local attune, color = C.AttuneText(me)
      tip:Line(L["Attunement: %s"]:format(C.RaidName(C.RAID_BY_MAP[249])), attune, "text", color)
      local reset = C.ResetIn()
      if reset then
        tip:Line(L["Reset in %s"]:format(C.Clock(reset)), nil, "muted")
      end
      tip:Note(L["Click: the raid window with all your characters."])
    end,
    Click = function()
      if C.started then
        C.ToggleWindow()
      else
        ns.ShowPage("raid")
      end
    end,
  })
  I.MENU_ORDER[#I.MENU_ORDER + 1] = "raids"
end

ns.RegisterModule({
  id = "raid",
  name = L["Raids"],
  -- its section on the Raids page (Areas.lua)
  area = "raids", sectionOrder = 10, pageEstimate = 460,
  icon = "Interface\\Icons\\INV_Misc_Head_Dragon_Black",
  desc = L["Every character's raid lockouts and Onyxia attunement in one window, a line at the raid's door (what you are saved to, your fire resistance in Onyxia's Lair), your damage or healing per boss against last week, and your own boss notes that show when the fight starts and can be sent to the group."],
  standalone = "RaidReady",
  standaloneName = "Raid Ready",
  default = true,
  order = 42,
  Enable = function()
    C.Start()
  end,
  Open = function()
    C.ToggleWindow()
  end,
  BuildPage = function(_, page)
    C.BuildPage(page)
  end,
  ShowPage = function()
    if C.RefreshPage then
      C.RefreshPage()
    end
  end,
  Status = function()
    return C.started and C.StatusText() or L["Off."]
  end,
  commands = {
    -- /codex raids: the window
    raids = function()
      C.ToggleWindow()
    end,
  },
  -- /codex raid opens the page; /codex raid window | pull [s] | break [min] | check | bags | wish | runs | want <link>
  Slash = function(_, rest)
    if not C.started then
      ns.ShowPage("raid")
    elseif (rest or ""):lower() == "window" then
      C.ToggleWindow()
    elseif not C.Command(rest) then
      ns.ShowPage("raid")
    end
  end,
})
