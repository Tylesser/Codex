local addonName, ns = ...
local L = ns.L

-- The Raids window (2026-12-10; shared byte for byte with Tylesser - Raid Ready): a row of tabs over one scroll of rows.
--   Overview    This week (a row per character: bosses down per raid, the reset in the heading), dungeon lockouts
--               (when there are any, or a Hardcore character), Onyxia's
--               attunement (a row per character; for this one the next quest, Track when it is in the log), your
--               results per boss (this week / last week), boss notes (click to write, send to the group)
--   Raid check  the group's shared status (RaidCheck.lua), filled by "Ask the group" or a ready check
--   Bags        what you want to carry into each raid against what you have (RaidBags.lua)
--   Wish list   the items you want from the raids (RaidLoot.lua)
--   Runs        dungeon and raid runs: instances this hour, best / average times, totals, history (RaidRuns.lua)
-- Pull and Break buttons in the title bar (RaidTimers.lua). Rows are plain buttons of ours (a pool) with an optional
-- icon, a left text and up to six cells on the right; the look comes from the host.

local C = ns.raid
local Str, Num = C.Str, C.Num

local WIDTH, HEIGHT = 600, 540
local PAD = 16
local ROW = 20
local CELL = 96 -- one raid column
local MAX_CELLS = 6
local TABS = { { "overview", L["Overview"] }, { "check", L["Raid check"] }, { "bags", L["Bags"] }, { "wish", L["Wish list"] },
  { "runs", L["Runs"] } }
local TAB_WIDTH = 88 -- five tabs left of "Ask the group" (110 wide)
local window, editor

-- Rows ---------------------------------------------------------------------------------------------------------------

local function Paint(fontString, color)
  if type(color) == "table" then
    fontString:SetTextColor(color[1], color[2], color[3])
  else
    fontString:SetTextColor(C.Color(color or "text"))
  end
end

local function NewRow(body)
  local row = CreateFrame("Button", nil, body)
  row:SetHeight(ROW)
  row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  row.icon = row:CreateTexture(nil, "ARTWORK")
  row.icon:SetSize(16, 16)
  row.icon:Hide()
  row.left = C.Text(row, 12, "text")
  row.left:SetJustifyH("LEFT")
  row.left:SetWordWrap(false)
  row.cells = {}
  for index = 1, MAX_CELLS do
    local cell = C.Text(row, 12, "text")
    cell:SetJustifyH("RIGHT")
    cell:SetWordWrap(false)
    row.cells[index] = cell
  end
  row.hover = row:CreateTexture(nil, "BACKGROUND")
  row.hover:SetAllPoints()
  row.hover:SetColorTexture(1, 1, 1, 0.05)
  row.hover:Hide()
  row:SetScript("OnEnter", function(self)
    if self.spec and (self.spec.click or self.spec.tip) then
      self.hover:Show()
    end
    local tip = self.spec and self.spec.tip
    if GameTooltip and self.spec and self.spec.item then
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      pcall(GameTooltip.SetItemByID, GameTooltip, self.spec.item)
      GameTooltip:Show()
    elseif tip and GameTooltip then
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      for index, line in ipairs(type(tip) == "function" and tip() or tip) do
        if index == 1 then
          GameTooltip:SetText(line, 1, 1, 1)
        else
          GameTooltip:AddLine(line, nil, nil, nil, true)
        end
      end
      GameTooltip:Show()
    end
  end)
  row:SetScript("OnLeave", function(self)
    self.hover:Hide()
    if GameTooltip then
      GameTooltip:Hide()
    end
  end)
  row:SetScript("OnClick", function(self, button)
    if self.spec and self.spec.click then
      self.spec.click(button)
    end
  end)
  return row
end

local function ClassColor(class)
  local colors = RAID_CLASS_COLORS
  local color = class and colors and colors[class]
  if color then
    return { color.r, color.g, color.b }
  end
end

-- spec: { text, color, heading = true, indent, icon, class, cells = { { text, color } ... } (right-aligned, the
-- last on the right), cellWidth, tip, item (its tooltip), click(button), gap }
local function Draw(specs)
  local body = window.body
  window.rows = window.rows or {}
  local y = 0
  for index, spec in ipairs(specs) do
    local row = window.rows[index] or NewRow(body)
    window.rows[index] = row
    row.spec = spec
    y = y + (spec.gap or 0)
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", 0, -y)
    row:SetPoint("RIGHT", body, "RIGHT", 0, 0)
    local height = spec.heading and 26 or ROW
    row:SetHeight(height)
    local cells = spec.cells or {}
    local count = math.min(#cells, MAX_CELLS)
    local width = spec.heading and CELL * 3 or (spec.cellWidth or CELL)
    local x = 4 + (spec.indent or 0)
    row.icon:ClearAllPoints()
    row.icon:SetPoint("LEFT", x, 0)
    row.icon:SetShown(spec.icon ~= nil)
    if spec.icon then
      row.icon:SetTexture(spec.icon)
      x = x + 20
    end
    row.left:ClearAllPoints()
    row.left:SetPoint("LEFT", x, 0)
    row.left:SetPoint("RIGHT", row, "RIGHT", -(count * width) - 8, 0)
    row.left:SetText(spec.heading and "" or (spec.text or ""))
    row.left:SetShown(not spec.heading)
    if spec.heading and not row.head then
      row.head = C.Heading(row, "", 14)
      row.head:SetPoint("LEFT", 4, -2)
    end
    if row.head then
      row.head:SetText(spec.heading and spec.text or "")
      row.head:SetShown(spec.heading and true or false)
    end
    Paint(row.left, ClassColor(spec.class) or spec.color or "text")
    for cellIndex, cell in ipairs(row.cells) do
      local value = cellIndex <= count and cells[cellIndex] or nil
      cell:ClearAllPoints()
      cell:SetWidth(width - 6)
      cell:SetPoint("RIGHT", row, "RIGHT", -(count - cellIndex) * width - 4, 0)
      cell:SetText(value and value[1] or "")
      cell:SetShown(value ~= nil)
      Paint(cell, value and value[2] or "text")
    end
    row:Show()
    y = y + height
  end
  for index = #specs + 1, #window.rows do
    window.rows[index]:Hide()
  end
  body:SetHeight(math.max(y, 1))
  window.scroll:UpdateScrollChildRect()
  return y
end

-- What the window shows ----------------------------------------------------------------------------------------------

local function Heading(specs, text, right)
  specs[#specs + 1] = { text = text, heading = true, gap = #specs > 0 and 10 or 0,
    cells = right and { { right, "muted" } } or nil }
end

local function LockTip(char, raid)
  return function()
    local lines = { C.RaidName(raid) }
    local lock = C.LockOf(char, raid)
    if not lock then
      lines[2] = L["Not saved this week."]
      return lines
    end
    for _, boss in ipairs(lock.bosses or {}) do
      lines[#lines + 1] = (boss.killed and "|cff40c040" or "|cff909090") .. boss.name .. "|r"
    end
    lines[#lines + 1] = L["Resets in %s."]:format(C.Clock((lock.reset or 0) - C.Now()))
    return lines
  end
end

local function NameOf(entry)
  local char = entry.char
  local name = char.name or entry.key
  if char.level then
    name = ("%s (%d)"):format(name, char.level)
  end
  return name
end

-- Which dungeons each character is locked to and when they open again. Left out while no character has one and none
-- is a Hardcore character.
local function DungeonSpecs(specs, chars)
  local rows, hardcore = {}, false
  for _, entry in ipairs(chars) do
    local char = entry.char
    hardcore = hardcore or char.hardcore == true
    local locks, maybe = C.DungeonLocks(char), C.MaybeLocked(entry.key, char)
    if #locks + #maybe > 0 then
      rows[#rows + 1] = { text = NameOf(entry), class = char.class,
        tip = not entry.me and { NameOf(entry), L["As of that character's last login."] } or nil }
    end
    for _, lock in ipairs(locks) do
      rows[#rows + 1] = { text = C.DungeonName(lock), indent = 14, cellWidth = 110,
        cells = { { lock.total > 0 and ("%d/%d"):format(lock.killed, lock.total) or "", "muted" },
          { C.Clock(lock.reset - C.Now()), "warn" } },
        tip = function()
          local lines = { C.DungeonName(lock) }
          if lock.diffName then
            lines[#lines + 1] = L["Difficulty: %s"]:format(lock.diffName)
          end
          for _, boss in ipairs(lock.bosses or {}) do
            lines[#lines + 1] = (boss.killed and "|cff40c040" or "|cff909090") .. boss.name .. "|r"
          end
          lines[#lines + 1] = L["Opens again: %s"]:format(C.WhenText(lock.reset))
          return lines
        end }
    end
    for _, run in ipairs(maybe) do
      rows[#rows + 1] = { text = C.DungeonName(run), indent = 14, cellWidth = 170, color = "muted",
        cells = { { L["entered %s ago"]:format(C.Clock(C.Now() - run.at)), "muted" } },
        tip = { C.DungeonName(run), L["Entered: %s"]:format(C.WhenText(run.at)),
          L["The game lists no lockout for this dungeon. Hardcore dungeons lock for at least 24 hours below level 60, so it may still be closed."] } }
    end
  end
  if #rows == 0 and not hardcore then
    return
  end
  Heading(specs, L["Dungeon lockouts"], #rows > 0 and L["opens again in"] or nil)
  if #rows == 0 then
    rows[1] = { text = L["No character is locked to a dungeon."], color = "muted" }
  end
  for _, row in ipairs(rows) do
    specs[#specs + 1] = row
  end
end

local function OverviewSpecs(specs)
  local chars = C.CharList()
  local reset = C.ResetIn()

  -- this week
  Heading(specs, L["This week"], reset and L["Reset in %s"]:format(C.Clock(reset)) or nil)
  local header = { text = "", color = "muted", cells = {} }
  for _, raid in ipairs(C.RAIDS) do
    header.cells[#header.cells + 1] = { ("%s (%d)"):format(raid.short, raid.size), "muted" }
  end
  header.tip = function()
    local lines = { L["Raids"] }
    for _, raid in ipairs(C.RAIDS) do
      lines[#lines + 1] = L["%s: %s, %d players, %d bosses"]:format(raid.short, C.RaidName(raid), raid.size, raid.bosses)
    end
    return lines
  end
  specs[#specs + 1] = header
  for _, entry in ipairs(chars) do
    local row = { text = NameOf(entry), color = "text", cells = {} }
    for _, raid in ipairs(C.RAIDS) do
      local text, color = C.LockText(entry.char, raid)
      row.cells[#row.cells + 1] = { text, color }
    end
    row.class = entry.char.class
    row.tip = function()
      local lines = { NameOf(entry) }
      for _, raid in ipairs(C.RAIDS) do
        local text = C.LockText(entry.char, raid)
        lines[#lines + 1] = ("%s: %s"):format(C.RaidName(raid), text)
      end
      if not entry.me then
        lines[#lines + 1] = L["As of that character's last login."]
      end
      return lines
    end
    specs[#specs + 1] = row
  end

  DungeonSpecs(specs, chars)

  -- attunement
  local onyxia = C.RAID_BY_MAP[249]
  Heading(specs, L["Attunement: %s"]:format(C.RaidName(onyxia)))
  for _, entry in ipairs(chars) do
    local text, color = C.AttuneText(entry.char)
    local row = { text = NameOf(entry), cells = { { text, color } }, class = entry.char.class }
    specs[#specs + 1] = row
    if entry.me then
      local state = entry.char.attune
      local faction = entry.char.faction
      if type(state) == "table" and not state.attuned and state.next and faction then
        local title = C.StepTitle(faction, state.next) or "?"
        local zone = C.StepZone(faction, state.next)
        local next = { text = zone and L["Next: %s (%s)"]:format(title, zone) or L["Next: %s"]:format(title),
          color = "muted", indent = 14 }
        if state.inLog then
          next.cells = { { L["Track"], "accent" } }
          next.click = function()
            C.TrackNext()
          end
          next.tip = { L["Track"], L["Puts this quest on your quest tracker."] }
        else
          next.tip = { title, L["Not in your quest log yet: pick it up in %s."]:format(zone or "?") }
        end
        specs[#specs + 1] = next
      end
    end
  end

  -- results
  Heading(specs, L["Your results"], L["this week / last week"])
  local results = C.Results()
  local ids = {}
  for id in pairs(results) do
    ids[#ids + 1] = id
  end
  table.sort(ids, function(a, b)
    return C.BossName(a) < C.BossName(b)
  end)
  for _, id in ipairs(ids) do
    local now, last, kind, thisWeek, lastWeek, best = C.ResultText(id)
    if now then
      local tune = C.BossTuned(id)
      local cells = { { kind == "hps" and L["healing##meter"] or L["damage##meter"], "muted" },
        { now .. " / " .. last, "bright" } }
      if tune then
        table.insert(cells, 1, { L["tuned##raid"], "warn" })
      end
      specs[#specs + 1] = {
        text = C.BossName(id), color = "text",
        cells = cells,
        tip = function()
          local lines = {
            C.BossName(id),
            L["Best: %s damage, %s healing per second"]:format(C.Number(best.dps or 0), C.Number(best.hps or 0)),
            L["This week: %d kills, %d wipes"]:format(thisWeek.kills or 0, thisWeek.wipes or 0),
            L["Last week: %d kills, %d wipes"]:format(lastWeek.kills or 0, lastWeek.wipes or 0),
          }
          if tune then
            lines[#lines + 1] = C.TuneText(tune)
          end
          return lines
        end,
      }
    end
  end
  if #ids == 0 then
    specs[#specs + 1] = { text = L["Nothing yet: kill a raid boss and your numbers from the game's damage meter show here."],
      color = "muted" }
  end

  -- notes
  Heading(specs, L["Boss notes"])
  for _, raid in ipairs(C.RAIDS) do
    local key = "m" .. raid.map
    local mine, got = C.NoteOf(key)
    specs[#specs + 1] = {
      text = C.RaidName(raid), color = "bright",
      cells = { { mine and L["your note"] or (got and L["from %s"]:format(got.from or "?")) or L["add a note"],
        (mine or got) and "good" or "muted" } },
      click = function()
        C.EditNote(key)
      end,
      tip = { C.RaidName(raid), L["The raid's note shows when you come in. Click to write it."] },
    }
    for _, boss in ipairs(C.BossesOf(raid.map)) do
      local bossKey = "e" .. boss.id
      local own, sent = C.NoteOf(bossKey)
      specs[#specs + 1] = {
        text = boss.name, indent = 14,
        cells = { { own and L["your note"] or (sent and L["from %s"]:format(sent.from or "?")) or L["add a note"],
          (own or sent) and "good" or "muted" } },
        click = function()
          C.EditNote(bossKey)
        end,
        tip = { boss.name, L["Shows when the fight starts. Click to write it."] },
      }
    end
  end
  specs[#specs + 1] = { text = L["Bosses join this list the first time you fight them."], color = "muted", gap = 4 }
end

-- The rows of the shown tab.
local function Specs(tab)
  local specs = {}
  tab = tab or (window and window.tab) or "overview"
  if tab == "check" then
    C.CheckSpecs(specs, Heading)
  elseif tab == "bags" then
    C.BagSpecs(specs, Heading)
  elseif tab == "wish" then
    C.WishSpecs(specs, Heading)
  elseif tab == "runs" then
    C.RunSpecs(specs, Heading)
  else
    OverviewSpecs(specs)
  end
  return specs
end
C.WindowSpecs = Specs

-- The window ---------------------------------------------------------------------------------------------------------

local function Build()
  window = CreateFrame("Frame", C.FRAME .. "Window", UIParent)
  window:Hide()
  window:SetSize(WIDTH, HEIGHT)
  window:SetPoint("CENTER", 0, 40)
  window:SetFrameStrata("DIALOG")
  window:SetClampedToScreen(true)
  window:EnableMouse(true)
  window:SetMovable(true)
  window:RegisterForDrag("LeftButton")
  window:SetScript("OnDragStart", window.StartMoving)
  window:SetScript("OnDragStop", window.StopMovingOrSizing)
  C.Panel(window)
  window.title = C.Heading(window, L["Raids"], 16)
  window.title:SetPoint("TOPLEFT", PAD, -14)
  window.close = C.CloseButton(window)
  window.close:SetPoint("TOPRIGHT", -10, -10)
  window.options = C.Button(window, 90, 22, L["Options"])
  window.options:SetPoint("RIGHT", window.close, "LEFT", -8, 0)
  window.options:SetScript("OnClick", function()
    window:Hide()
    C.OpenOptions()
  end)
  -- the timers: Pull (the game's countdown, 10 s) and Break (5 minutes for the group; right-click ends it)
  window.breakButton = C.Button(window, 70, 22, L["Break"])
  window.breakButton:SetPoint("RIGHT", window.options, "LEFT", -6, 0)
  window.breakButton:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  window.breakButton:SetScript("OnClick", function(_, button)
    C.StartBreak(button == "RightButton" and 0 or C.BREAK_DEFAULT)
  end)
  window.pull = C.Button(window, 70, 22, L["Pull"])
  window.pull:SetPoint("RIGHT", window.breakButton, "LEFT", -6, 0)
  window.pull:SetScript("OnClick", function()
    if C.Pull(C.PULL_DEFAULT) ~= "started" then
      C.Say(L["The game didn't start the countdown (only the leader or an assistant can)."])
    end
  end)
  for _, button in ipairs({ window.pull, window.breakButton }) do
    button:HookScript("OnEnter", function(self)
      if GameTooltip then
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:SetText(self == window.pull and L["Pull in %d seconds (the game's countdown)."]:format(C.PULL_DEFAULT)
          or L["A %d-minute break bar for the group. Right-click ends it."]:format(C.BREAK_DEFAULT / 60), 1, 1, 1, 1, true)
        GameTooltip:Show()
      end
    end)
    button:HookScript("OnLeave", function()
      if GameTooltip then
        GameTooltip:Hide()
      end
    end)
  end
  if type(UISpecialFrames) == "table" then
    table.insert(UISpecialFrames, C.FRAME .. "Window")
  end
  -- the tabs, with an accent line under the shown one
  window.tab = "overview"
  window.tabs = {}
  local tabX = PAD
  for _, info in ipairs(TABS) do
    local key = info[1]
    local tab = C.Button(window, TAB_WIDTH, 22, info[2])
    tab:SetPoint("TOPLEFT", tabX, -44)
    tab.mark = tab:CreateTexture(nil, "OVERLAY")
    tab.mark:SetPoint("BOTTOMLEFT", 4, -4)
    tab.mark:SetPoint("BOTTOMRIGHT", -4, -4)
    tab.mark:SetHeight(2)
    tab.mark:SetColorTexture(C.Color("accent"))
    tab:SetScript("OnClick", function()
      window.tab = key
      window.scroll:SetVerticalScroll(0)
      C.RefreshWindow()
    end)
    window.tabs[key] = tab
    tabX = tabX + TAB_WIDTH + 4
  end
  window.ask = C.Button(window, 110, 22, L["Ask the group"])
  window.ask:SetPoint("TOPRIGHT", -PAD, -44)
  window.ask:SetScript("OnClick", function()
    local result = C.RequestCheck()
    if result == "nogroup" then
      C.Say(L["You are not in a group."])
    elseif result == "queued" then
      C.Say(L["Asked after the fight."])
    end
    C.RefreshWindow()
  end)
  local scroll = CreateFrame("ScrollFrame", nil, window)
  scroll:SetPoint("TOPLEFT", PAD, -78)
  scroll:SetPoint("BOTTOMRIGHT", -PAD, PAD)
  local body = CreateFrame("Frame", nil, scroll)
  body:SetSize(WIDTH - PAD * 2, 1)
  scroll:SetScrollChild(body)
  scroll:EnableMouseWheel(true)
  scroll:SetScript("OnMouseWheel", function(self, delta)
    local range = Num(self:GetVerticalScrollRange()) or 0
    local value = (Num(self:GetVerticalScroll()) or 0) - delta * ROW * 3
    self:SetVerticalScroll(math.max(0, math.min(range, value)))
  end)
  window.scroll, window.body = scroll, body
  window:SetScript("OnShow", function()
    C.RefreshWindow()
  end)
  C.Scalable(window, "raidWindow")
  return window
end

function C.RefreshWindow()
  if not (window and window:IsShown()) then
    return
  end
  for key, tab in pairs(window.tabs) do
    tab.mark:SetShown(key == window.tab)
  end
  window.ask:SetShown(window.tab == "check")
  Draw(Specs())
end

-- Shows a tab ("overview", "check", "bags", "wish", "runs").
function C.ShowTab(key)
  C.ShowWindow()
  window.tab = key
  C.RefreshWindow()
  return window
end

function C.ShowWindow()
  if not window then
    Build()
  end
  C.Me()
  C.ReadAttune()
  if RequestRaidInfo then
    pcall(RequestRaidInfo)
  end
  window:Show()
  C.RefreshWindow()
  return window
end

function C.ToggleWindow()
  if window and window:IsShown() then
    window:Hide()
  else
    C.ShowWindow()
  end
end

function C.Window()
  return window
end

-- The note editor ----------------------------------------------------------------------------------------------------

local function BuildEditor()
  editor = CreateFrame("Frame", C.FRAME .. "Editor", UIParent)
  editor:Hide()
  editor:SetSize(420, 300)
  editor:SetPoint("CENTER", 0, 20)
  editor:SetFrameStrata("DIALOG")
  editor:SetToplevel(true)
  editor:SetClampedToScreen(true)
  editor:EnableMouse(true)
  editor:SetMovable(true)
  editor:RegisterForDrag("LeftButton")
  editor:SetScript("OnDragStart", editor.StartMoving)
  editor:SetScript("OnDragStop", editor.StopMovingOrSizing)
  C.Panel(editor)
  editor.title = C.Heading(editor, "", 15)
  editor.title:SetPoint("TOPLEFT", PAD, -14)
  editor.title:SetPoint("RIGHT", -40, 0)
  editor.title:SetJustifyH("LEFT")
  editor.close = C.CloseButton(editor)
  editor.close:SetPoint("TOPRIGHT", -10, -10)
  if type(UISpecialFrames) == "table" then
    table.insert(UISpecialFrames, C.FRAME .. "Editor")
  end
  -- the text: an edit box that is the scroll child itself (one frame lower it draws nothing on Forever)
  local back = CreateFrame("Frame", nil, editor)
  back:SetPoint("TOPLEFT", PAD, -44)
  back:SetPoint("BOTTOMRIGHT", -PAD, 74)
  C.Inset(back)
  local scroll = CreateFrame("ScrollFrame", nil, editor)
  scroll:SetPoint("TOPLEFT", back, "TOPLEFT", 6, -6)
  scroll:SetPoint("BOTTOMRIGHT", back, "BOTTOMRIGHT", -6, 6)
  local box = CreateFrame("EditBox", nil, scroll)
  box:SetMultiLine(true)
  box:SetAutoFocus(false)
  box:SetMaxBytes(2000)
  box:SetWidth(420 - PAD * 2 - 12)
  box:SetFontObject(ChatFontNormal)
  box:SetTextInsets(2, 2, 2, 2)
  box:SetScript("OnEscapePressed", box.ClearFocus)
  box:SetScript("OnTextChanged", function()
    scroll:UpdateScrollChildRect()
  end)
  scroll:SetScrollChild(box)
  scroll:EnableMouse(true)
  scroll:SetScript("OnMouseDown", function()
    box:SetFocus()
  end)
  editor.box = box
  editor.from = C.Text(editor, 11, "muted")
  editor.from:SetPoint("TOPLEFT", back, "BOTTOMLEFT", 0, -6)
  editor.from:SetPoint("RIGHT", -PAD, 0)
  editor.from:SetJustifyH("LEFT")
  local function Button(text, x, onClick, width)
    local button = C.Button(editor, width or 92, 24, text)
    button:SetPoint("BOTTOMLEFT", x, PAD)
    button:SetScript("OnClick", onClick)
    return button
  end
  editor.save = Button(L["Save"], PAD, function()
    C.SetNote(editor.key, box:GetText())
    box:ClearFocus()
    C.RefreshWindow()
    C.RefreshEditor()
  end)
  editor.send = Button(L["Send to the group"], PAD + 98, function()
    C.SetNote(editor.key, box:GetText())
    local result = C.SendNote(editor.key)
    if result == "sent" then
      C.Say(L["Note sent to your group."])
    elseif result == "queued" then
      C.Say(L["The note goes to your group after the fight."])
    elseif result == "nogroup" then
      C.Say(L["You are not in a group."])
    else
      C.Say(L["Write a note first."])
    end
    C.RefreshWindow()
  end, 140)
  editor.show = Button(L["Show"], PAD + 244, function()
    C.SetNote(editor.key, box:GetText())
    C.ShowNoteFor(editor.key, true)
  end, 70)
  editor.delete = Button(L["Delete"], PAD + 320, function()
    C.SetNote(editor.key, "")
    local _, received = C.Notes()
    received[editor.key] = nil
    box:SetText("")
    C.RefreshWindow()
    C.RefreshEditor()
  end, 70)
  C.Scalable(editor, "raidEditor")
  return editor
end

function C.RefreshEditor()
  if not (editor and editor:IsShown()) then
    return
  end
  local _, got = C.NoteOf(editor.key)
  if got then
    editor.from:SetText(L["%s sent you a note: it shows under yours."]:format(got.from or "?"))
  else
    editor.from:SetText(L["Only the group's leader and assistants can send notes."])
  end
end

function C.EditNote(key)
  if not editor then
    BuildEditor()
  end
  editor.key = key
  editor.title:SetText(C.NoteTitle(key))
  local mine = C.NoteOf(key)
  editor.box:SetText(mine or "")
  editor:Show()
  editor:Raise()
  C.RefreshEditor()
  return editor
end

function C.Editor()
  return editor
end

-- Commands (the hosts' /raidready and /codex raid): pull [seconds], break [minutes] (0 ends it), check, bags, wish,
-- runs, want <item link>. Returns true when it was one of them.
function C.Command(text)
  local word, rest = tostring(text or ""):match("^%s*(%S*)%s*(.-)%s*$")
  word = (word or ""):lower()
  if word == "pull" then
    if C.Pull(tonumber(rest) or C.PULL_DEFAULT) ~= "started" then
      C.Say(L["The game didn't start the countdown (only the leader or an assistant can)."])
    end
  elseif word == "break" then
    C.StartBreak((tonumber(rest) or C.BREAK_DEFAULT / 60) * 60)
  elseif word == "check" then
    C.ShowTab("check")
    C.RequestCheck()
  elseif word == "bags" or word == "wish" or word == "runs" then
    C.ShowTab(word)
  elseif word == "want" then
    if not C.AddWish(C.ItemFromText(rest)) then
      C.Say(L["Put an item link after it: shift-click the item."])
    end
  else
    return false
  end
  return true
end
