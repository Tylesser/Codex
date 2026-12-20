local addonName, ns = ...
local L = ns.L

-- The Raids section: what it does, a button for the window, one check per part. The same choices as the standalone's
-- options page (RaidReady/Options.lua).

local C = ns.raid
local UI = ns.UI
local view = {}

C.PARTS = {
  { key = "door", label = L["A line at the raid's door"],
    info = L["When you come into one of the raids: whether you are saved there this week and how many bosses are down, and in Onyxia's Lair your fire resistance."] },
  { key = "results", label = L["Your numbers after each boss"],
    info = L["After a boss dies, one chat line with your damage (or healing) per second from the game's damage meter, against last week's or your best."] },
  { key = "notes", label = L["Show boss notes when the fight starts"],
    info = L["Your note for a boss shows in a small box when it is pulled and goes away after the fight; a raid's note shows when you come in. Drag the box to move it."] },
  { key = "share", label = L["Share your raid status with the group"],
    info = L["When the leader asks (Raid check) or at a ready check, your attunement, lockouts, gear durability, fire resistance, flask and food go to the group's Raid Ready and Codex users."] },
  { key = "accept", label = L["Take notes the raid leader sends"],
    info = L["The group's leader and assistants can send their notes to everyone with Codex or Raid Ready. They show under your own."] },
  { key = "runs", label = L["Record dungeon and raid runs"],
    info = L["Every dungeon or raid you go into: time inside, deaths, XP, money, bosses and your loot, in the window's Runs tab with best and average times."] },
  { key = "hourLine", label = L["Instances this hour in chat"],
    info = L["When you go into a new instance, one chat line with how many new instances your characters entered in the last hour and when the oldest leaves the count."] },
  { key = "runPanel", label = L["Show the run panel inside"],
    info = L["A small panel with the run's time, bosses, deaths, XP and money while you are in a dungeon or raid. Drag to move, Alt-drag a corner to resize; its close button hides it for that run."] },
}

local function Wrap(text)
  text:SetJustifyH("LEFT")
  text:SetPoint("RIGHT", 0, 0)
  return text
end

function C.RefreshPage()
  if not view.page then
    return
  end
  view.status:SetText(C.started and C.StatusText() or L["Off."])
  local settings = C.Settings()
  for _, part in ipairs(C.PARTS) do
    view.checks[part.key]:SetChecked(settings[part.key] and true or false)
  end
end

function C.BuildPage(page)
  view.page = page
  local heading = UI.Heading(page, L["Raids"], 20)
  heading:SetPoint("TOPLEFT")
  view.status = Wrap(UI.Text(page, "body", 12, "muted"))
  view.status:SetPoint("TOPLEFT", heading, "BOTTOMLEFT", 0, -4)
  local about = Wrap(UI.Text(page, "body", 12, "text"))
  about:SetPoint("TOPLEFT", view.status, "BOTTOMLEFT", 0, -14)
  about:SetText(L["The raid window lists every character's lockouts for The Barrow Deeps, Hyjal Summit and Onyxia's Lair, how far each is in Onyxia's attunement, your numbers per boss this week and last, and your boss notes. Open it here, from the info bar's Raids text or with /codex raids."])
  view.open = UI.Button(page, 180, 24, L["Open the raid window"])
  view.open:SetPoint("TOPLEFT", about, "BOTTOMLEFT", 0, -12)
  view.open:SetScript("OnClick", function()
    if C.started then
      C.ShowWindow()
    end
  end)
  view.checks = {}
  local anchor = view.open
  for index, part in ipairs(C.PARTS) do
    local check = UI.Check(page, part.label)
    UI.Font(check.label, "body", 13)
    check:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, index == 1 and -16 or -8)
    check.codexInfo = part.info
    check:SetScript("OnClick", function(self)
      C.Settings()[part.key] = self:GetChecked() and true or false
      if C.started and C.CheckRun and (part.key == "runs" or part.key == "runPanel") then
        C.CheckRun(true) -- starts, ends or shows the run now, not at the next zone change
      end
      C.RefreshPage()
    end)
    view.checks[part.key] = check
    anchor = check
  end
  C.RefreshPage()
end
