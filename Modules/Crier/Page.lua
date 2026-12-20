local addonName, ns = ...
local L = ns.L

-- Trade Crier's section on the Chat page: the messages (each with its own time in seconds), the link buttons and the
-- preview of the message being edited, the channel, the checks, the post key. The same choices as the standalone's
-- options page (TradeCrier/Options.lua).

local C = ns.crier
local UI = ns.UI

local view
local INSERT_INDENT = 96 -- the insert buttons start right of "Put in a link:"
local ROW = 30 -- one message row

local function Wrapped(parent, size, color, width)
  local text = UI.Text(parent, "body", size, color)
  text:SetWidth(width)
  text:SetJustifyH("LEFT")
  text:SetWordWrap(true)
  return text
end

-- A row's state on its right: when it goes next, or why it doesn't.
local function RowState(message)
  local state = C.MessageState(message)
  if state == "empty" then
    return "", "muted"
  elseif state == "off" then
    return L["off"], "muted"
  elseif state == "long" then
    return L["too long"], "bad"
  elseif state == "elsewhere" then
    return L["elsewhere"], "muted"
  elseif state == "later" then
    return L["later"], "muted"
  end
  local wait = C.WaitFor(message)
  if wait > 0 then
    return L["in %s"]:format(C.Clock(wait)), "muted"
  end
  return L["ready##message"], "accent"
end

local function Refresh()
  if not view then
    return
  end
  local settings, char = C.Settings(), C.Char()
  local theme = ns.Theme()
  local messages = C.Messages()
  if not messages[view.active] then
    view.active = 1
  end
  local y = 0
  for index, row in ipairs(view.rows) do
    local message = messages[index]
    row:SetShown(message ~= nil)
    if message then
      -- open: the header line and the whole message below it; folded: the header with the message's start
      local folded = message.folded and true or false
      local height = ROW + (folded and 0 or C.BOX_HEIGHT + 4)
      row:ClearAllPoints()
      row:SetPoint("TOPLEFT", 0, -y)
      row:SetHeight(height)
      y = y + height
      row.field:SetShown(not folded)
      row.fold:SetText(folded and "+" or "-")
      row.short:SetShown(folded)
      row.short:SetText(message.text ~= "" and message.text or L["(nothing yet)"])
      if not row.box:HasFocus() and row.box:GetText() ~= message.text then
        row.box:SetText(message.text)
      end
      if not row.every:HasFocus() then
        row.every:SetText(tostring(message.every))
      end
      row.on:SetChecked(not message.off)
      row.pick.icon:SetTexture(C.MessageIcon(message))
      row.pick.icon:SetDesaturated(message.off and true or false)
      C.PaintCityButton(row.city, message)
      C.PaintStats(row.stats, message)
      row.stats:SetShown(message.text ~= "" or (tonumber(message.posts) or 0) > 0)
      local text, color = RowState(message)
      row.state:SetText(text)
      row.state:SetTextColor(UI.Unpack(theme[color] or theme.muted))
      row.number:SetTextColor(UI.Unpack(index == view.active and theme.accent or theme.muted))
    end
  end
  view.rowHolder:SetHeight(math.max(y, ROW))
  local relayout = view.shownHeight ~= y -- (a row more or less, or one folded or opened)
  view.shownHeight = y
  view.add:SetShown(#messages < C.MAX_MESSAGES)

  local _, text, unknown = C.MessageState(messages[view.active])
  view.previewLabel:SetText(#messages > 1 and L["Message %d in chat reads"]:format(view.active) or L["In chat it reads"])
  view.preview:SetText(text ~= "" and text or L["(nothing yet)"])
  view.count:SetText(("%d / %d"):format(#text, C.MAX_LENGTH))
  view.count:SetTextColor(UI.Unpack(#text > C.MAX_LENGTH and theme.bad or theme.muted))
  view.unknown:SetText(#unknown > 0 and L["%s matched none of your professions."]:format(table.concat(unknown, ", ")) or "")
  view.status:SetText(C.started and C.StatusText() or L["Switch Trade Crier on to see the button."])
  view.channel:SetText(C.ChannelName(settings.channel))
  for _, check in ipairs(view.checks) do
    check:SetChecked((check.char and char or settings)[check.key] and true or false)
  end
  view.key:SetText(view.capturing and L["Press a key"] or (settings.key or L["Not set"]))
  -- one insert button per profession that has a link, in rows that fit the page
  local professions = C.Linkable()
  for index, button in ipairs(view.inserts) do
    local profession = professions[index]
    button:SetShown(profession ~= nil)
    if profession then
      button.word = "<" .. profession.name .. ">"
      button:SetText(profession.name)
    end
  end
  view.insertAll:SetShown(#professions > 1)
  view.noProfessions:SetShown(#professions == 0)
  local buttons = {}
  for _, button in ipairs(view.inserts) do
    buttons[#buttons + 1] = button
  end
  buttons[#buttons + 1] = view.insertAll
  C.FlowButtons(view.insertRow, buttons, view.width, INSERT_INDENT, 6, 22)
  -- buyers in Trade chat (CrierWatch.lua)
  for _, box in ipairs(view.watchBoxes or {}) do
    if not box:HasFocus() then
      box:SetText(C.WatchText(box.key))
    end
  end
  if view.watchStatus then
    view.watchStatus:SetText(C.WatchStatus())
  end
  if view.craftStatus then
    view.craftStatus:SetText(C.CraftStatus())
  end
  -- a row more or less: the section's height changes
  if relayout and view.built and not view.relayingOut and type(ns.RefreshSections) == "function" then
    view.relayingOut = true
    pcall(ns.RefreshSections)
    view.relayingOut = false
  end
end
C.RefreshPage = Refresh

local function Changed()
  Refresh()
  C.Refresh()
end

-- One message: a header line (fold, on/off, its icon, its city, its start when folded, its seconds, when it goes
-- next, remove) and below it the whole message in a box of several lines (2026-11-29, the user's request).
local function MessageRow(parent, index, width)
  local row = CreateFrame("Frame", nil, parent)
  row:SetSize(width, ROW)
  row:SetPoint("TOPLEFT", 0, -(index - 1) * ROW)
  row.index = index
  local header = CreateFrame("Frame", nil, row)
  header:SetPoint("TOPLEFT")
  header:SetPoint("TOPRIGHT")
  header:SetHeight(ROW)
  row.header = header
  row.fold = UI.Button(header, 22, 22, "-")
  row.fold:SetPoint("LEFT", 0, 0)
  row.fold:SetScript("OnClick", function()
    row.box:ClearFocus()
    C.ToggleFold(index)
    Refresh()
  end)
  row.number = UI.Text(header, "body", 12, "muted")
  row.number:SetPoint("LEFT", row.fold, "RIGHT", 4, 0)
  row.number:SetWidth(14)
  row.number:SetText(tostring(index))
  row.on = UI.Check(header)
  row.on:SetPoint("LEFT", row.number, "RIGHT", 2, 0)
  row.on:SetHitRectInsets(0, 0, 0, 0)
  row.on:SetScript("OnClick", function(self)
    local message = C.Messages()[index]
    if message then
      message.off = not self:GetChecked() or nil
      Changed()
    end
  end)
  row.remove = UI.Button(header, 22, 22, "x")
  row.remove:SetPoint("RIGHT", 0, 0)
  row.remove:SetScript("OnClick", function()
    row.box:ClearFocus()
    C.RemoveMessage(index)
    Changed()
  end)
  row.state = UI.Text(header, "body", 11, "muted")
  row.state:SetPoint("RIGHT", row.remove, "LEFT", -6, 0)
  row.state:SetWidth(62)
  row.state:SetJustifyH("LEFT")
  local unit = UI.Text(header, "body", 12, "muted")
  unit:SetPoint("RIGHT", row.state, "LEFT", -8, 0)
  unit:SetText(L["s"])
  row.every = UI.EditBox(header, 56, 24)
  row.every:SetPoint("RIGHT", unit, "LEFT", -4, 0)
  row.every:SetNumeric(true)
  row.every:SetMaxLetters(5)
  row.every:SetJustifyH("CENTER")
  row.every:SetScript("OnTextChanged", function(self, userInput)
    local message = C.Messages()[index]
    local seconds = tonumber(self:GetText())
    -- while typing ("3" on the way to "300") only a number that is already allowed is kept
    if userInput and message and seconds and seconds >= C.MIN_EVERY then
      message.every = C.ClampEvery(seconds)
      Refresh()
      C.Refresh()
    end
  end)
  row.every:SetScript("OnEditFocusLost", function(self)
    local message = C.Messages()[index]
    if message then
      message.every = C.ClampEvery(tonumber(self:GetText()) or message.every)
      self:SetText(tostring(message.every))
      Changed()
    end
  end)
  local every = UI.Text(header, "body", 12, "muted")
  every:SetPoint("RIGHT", row.every, "LEFT", -6, 0)
  every:SetText(L["every"])
  -- its icon (the button shows the icon of the message that goes next): picked, or its profession's
  row.pick = CreateFrame("Button", nil, header)
  row.pick:SetSize(22, 22)
  row.pick:SetPoint("LEFT", row.on, "RIGHT", 4, 0)
  row.pick.icon = row.pick:CreateTexture(nil, "ARTWORK")
  row.pick.icon:SetAllPoints()
  row.pick.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  local pickHover = row.pick:CreateTexture(nil, "HIGHLIGHT")
  pickHover:SetAllPoints()
  pickHover:SetColorTexture(1, 1, 1, 0.2)
  row.pick:SetScript("OnClick", function(self)
    C.ShowIconPicker(self, index, Refresh)
  end)
  -- the city it is for (TradeCrier issue #1): any, or one where its button shows
  row.city = C.CityButton(header, index, Refresh)
  row.city:SetPoint("LEFT", row.pick, "RIGHT", 4, 0)
  -- its posts and the whispers after them (2026-12-03): right-click resets them
  row.stats = C.StatsButton(header, index, Refresh)
  row.stats:SetPoint("RIGHT", every, "LEFT", -8, 0)
  UI.Font(row.stats.text, "body", 11, "muted")
  -- folded: the message's start on the header line
  row.short = UI.Text(header, "body", 12, "muted")
  row.short:SetPoint("LEFT", row.city, "RIGHT", 8, 0)
  row.short:SetPoint("RIGHT", row.stats, "LEFT", -6, 0)
  row.short:SetJustifyH("LEFT")
  row.short:SetWordWrap(false)
  if row.short.SetMaxLines then
    row.short:SetMaxLines(1) -- (one line: the rest ends in "...")
  end
  -- open: the whole message in a box of several lines under the header
  local field, box = C.MessageBox(row)
  field:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 26, 0)
  field:SetPoint("TOPRIGHT", header, "BOTTOMRIGHT", 0, 0)
  UI.Inset(row, field)
  UI.Font(box, "body", 12, "bright")
  row.field, row.box = field, box
  box:SetScript("OnTextChanged", function(self, userInput)
    local message = C.Messages()[index]
    if userInput and message then
      message.text = C.OneLine(self)
      view.active = index
      Changed()
    end
  end)
  box:SetScript("OnEditFocusGained", function()
    if view.active ~= index then
      view.active = index
      Refresh()
    end
  end)
  C.WatchLinks(function()
    return row:IsShown() and field:IsShown() and box or nil
  end)
  return row
end

function C.BuildPage(page)
  view = { active = 1 }
  C.view = view
  local width = ns.PAGE_WIDTH or 620
  view.width = width
  local heading = UI.Heading(page, "Trade Crier", 20)
  heading:SetPoint("TOPLEFT")

  local messageLabel = UI.Text(page, "body", 13, "bright")
  messageLabel:SetPoint("TOPLEFT", heading, "BOTTOMLEFT", 0, -10)
  messageLabel:SetText(L["Your messages"])
  local messageHint = Wrapped(page, 11, "muted", width)
  messageHint:SetPoint("TOPLEFT", messageLabel, "BOTTOMLEFT", 0, -4)
  messageHint:SetText(L["Each message has its own button by your character, with its icon, its own countdown and its own time in seconds (%d at least): it lights up when that message is ready, and a click posts it. The post key posts the one that has waited longest. Click an icon here to pick another; until you do, a message shows the profession it links. Untick a message to keep it without posting it."]:format(C.MIN_EVERY))
  view.rowHolder = CreateFrame("Frame", nil, page)
  view.rowHolder:SetPoint("TOPLEFT", messageHint, "BOTTOMLEFT", 0, -6)
  view.rowHolder:SetSize(width, ROW)
  view.rows = {}
  for index = 1, C.MAX_MESSAGES do
    view.rows[index] = MessageRow(view.rowHolder, index, width)
  end
  -- the first box is the one the pages and the tests know as the message box
  view.message = view.rows[1].box
  view.add = UI.Button(page, 140, 22, L["Add a message"])
  view.add:SetPoint("TOPLEFT", view.rowHolder, "BOTTOMLEFT", 0, -4)
  view.add:SetScript("OnClick", function()
    local index = C.AddMessage()
    if index then
      view.active = index
      Changed()
      view.rows[index].box:SetFocus()
    end
  end)

  local function ActiveBox()
    local row = view.rows[view.active] or view.rows[1]
    return row.box
  end
  view.insertRow = CreateFrame("Frame", nil, page)
  view.insertRow:SetPoint("TOPLEFT", view.add, "BOTTOMLEFT", 0, -12)
  view.insertRow:SetSize(width, 22)
  view.insertLabel = UI.Text(view.insertRow, "body", 12, "muted")
  view.insertLabel:SetPoint("TOPLEFT", 0, -4)
  view.insertLabel:SetText(L["Put in a link:"])
  view.noProfessions = UI.Text(view.insertRow, "body", 12, "muted")
  view.noProfessions:SetPoint("TOPLEFT", INSERT_INDENT, -4)
  view.noProfessions:SetText(L["(none of your professions has a link yet)"])
  view.inserts = {}
  for index = 1, 6 do
    local button = UI.Button(page, 96, 22, "")
    button:SetScript("OnClick", function(self)
      local box = ActiveBox()
      box:SetFocus()
      box:Insert(self.word)
    end)
    view.inserts[index] = button
  end
  view.insertAll = UI.Button(page, 116, 22, L["All professions"])
  view.insertAll:SetScript("OnClick", function()
    local box = ActiveBox()
    box:SetFocus()
    box:Insert("<professions>")
  end)
  local hint = Wrapped(page, 11, "muted", width)
  hint:SetPoint("TOPLEFT", view.insertRow, "BOTTOMLEFT", 0, -12)
  hint:SetText(L["<Tailoring> becomes your Tailoring link when it is posted, <professions> all of them. Professions you gather with (and Fishing) have no link. The buttons put the link into the message you last clicked; shift-click an item or a recipe while a box has the cursor to put its link in."])

  -- lines between the page's groups (2026-11-28, the user's request: the sections ran together; Trade Crier's too)
  local previewLine = UI.Divider(page)
  previewLine:SetPoint("TOPLEFT", hint, "BOTTOMLEFT", 0, -12)
  previewLine:SetWidth(width)
  view.previewLabel = UI.Text(page, "body", 13, "bright")
  view.previewLabel:SetPoint("TOPLEFT", previewLine, "BOTTOMLEFT", 0, -12)
  view.previewLabel:SetText(L["In chat it reads"])
  view.count = UI.Text(page, "body", 11, "muted")
  view.count:SetPoint("LEFT", view.previewLabel, "RIGHT", 10, 0)
  view.preview = Wrapped(page, 12, "text", width)
  view.preview:SetPoint("TOPLEFT", view.previewLabel, "BOTTOMLEFT", 0, -6)
  view.unknown = Wrapped(page, 11, "warn", width)
  view.unknown:SetPoint("TOPLEFT", view.preview, "BOTTOMLEFT", 0, -4)

  view.status = Wrapped(page, 12, "accent", width)
  view.status:SetPoint("TOPLEFT", view.unknown, "BOTTOMLEFT", 0, -12)
  local post = UI.Button(page, 110, 24, L["Post now"])
  post:SetPoint("TOPLEFT", view.status, "BOTTOMLEFT", 0, -8)
  post:SetScript("OnClick", function()
    if C.started then
      C.Post()
    else
      C.Say(L["Switch Trade Crier on first (its switch above)."])
    end
    Refresh()
  end)
  local postNote = Wrapped(page, 11, "muted", width - 124)
  postNote:SetPoint("LEFT", post, "RIGHT", 12, 0)
  postNote:SetText(L["The game sends a Trade chat message only when you click or press a key, so a message's button by your character lights up when it's ready and you post it with one click. Post now sends the one that has waited longest."])

  local buttonsLine = UI.Divider(page)
  buttonsLine:SetPoint("TOPLEFT", post, "BOTTOMLEFT", 0, -14)
  buttonsLine:SetWidth(width)
  local channelLabel = UI.Text(page, "body", 13, "text")
  channelLabel:SetPoint("TOPLEFT", buttonsLine, "BOTTOMLEFT", 0, -14)
  channelLabel:SetText(L["Channel"])
  view.channel = UI.Picker(page, 150, 24)
  view.channel:SetPoint("LEFT", channelLabel, "RIGHT", 10, 0)
  view.channel:SetScript("OnClick", function(self)
    local items = {}
    for _, def in ipairs(C.CHANNELS) do
      items[#items + 1] = { text = C.ChannelName(def.key), checked = C.Settings().channel == def.key, func = function()
        C.Settings().channel = def.key
        Changed()
      end }
    end
    UI.ShowMenu(self, items)
  end)

  -- checks (the last three: quiet when busy, 2026-12-03)
  view.checks = {}
  local anchor = channelLabel
  local options = {
    { "paused", L["Pause on this character"], true },
    { "sound", L["Play a sound when it's time to post"] },
    { "remind", L["Say in chat when it's time to post"] },
    { "onlyCities", L["Only show the button in cities"] },
    { "locked", L["Lock the buttons in place"] },
    { "column", L["Stack the buttons in a column"] },
    { "apart", L["Move each button on its own"] },
  }
  for _, quiet in ipairs(C.QuietChecks()) do
    options[#options + 1] = { quiet.key, quiet.label }
  end
  for index, option in ipairs(options) do
    local check = UI.Check(page, option[2])
    check.key, check.char = option[1], option[3]
    check:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, index == 1 and -14 or -6)
    check:SetScript("OnClick", function(self)
      local on = self:GetChecked() and true or false
      if self.char then
        C.Char()[self.key] = on
      else
        C.Settings()[self.key] = on
      end
      Changed()
    end)
    view.checks[#view.checks + 1] = check
    anchor = check
  end

  local column = 330
  local keyLabel = UI.Text(page, "body", 13, "text")
  keyLabel:SetPoint("TOPLEFT", channelLabel, "BOTTOMLEFT", column, -16)
  keyLabel:SetText(L["Post key"])
  view.key = UI.Button(page, 110, 24, "")
  view.key:SetPoint("LEFT", keyLabel, "RIGHT", 10, 0)
  view.key:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  view.key:SetScript("OnClick", function(self, mouse)
    if mouse == "RightButton" then
      view.capturing = false
      self:EnableKeyboard(false)
      C.SetKey(nil)
    else
      view.capturing = not view.capturing
      self:EnableKeyboard(view.capturing)
    end
    Refresh()
  end)
  view.key:SetScript("OnKeyDown", function(self, key)
    if not view.capturing then
      return
    end
    local name = C.KeyName(key)
    if name == nil then
      return
    end
    view.capturing = false
    self:EnableKeyboard(false)
    local before = C.SetKey(name or nil)
    if before then
      C.Say(L["%s did \"%s\"; while it posts, that comes back when you clear it here."]:format(name, before))
    end
    Refresh()
  end)
  -- (an OnKeyDown script switches the frame's keyboard on, and a keyboard frame takes key presses before a focused
  -- edit box: Backspace did nothing in the page's search box, BuffTracker issue #2, 2026-11-29. Off until wanted.)
  local function KeyboardOff(frame)
    if not view.capturing and not InCombatLockdown() then
      frame:EnableKeyboard(false)
    end
  end
  KeyboardOff(view.key)
  view.key:HookScript("OnShow", KeyboardOff) -- (built in a fight: off the next time it shows)
  local keyHint = Wrapped(page, 11, "muted", width - column)
  keyHint:SetPoint("TOPLEFT", keyLabel, "BOTTOMLEFT", 0, -10)
  keyHint:SetText(L["Click, then press a key. Escape or right-click clears it."])
  local reset = UI.Button(page, 160, 24, L["Put the buttons back"])
  reset:SetPoint("TOPLEFT", keyHint, "BOTTOMLEFT", 0, -12)
  reset:SetScript("OnClick", C.ResetPlace)

  -- buyers in Trade chat (CrierWatch.lua, 2026-11-28): the checks, the three text boxes, what it knows, the list
  local watchLine = UI.Divider(page)
  watchLine:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -14)
  watchLine:SetWidth(width)
  local watchLabel = UI.Text(page, "body", 13, "bright")
  watchLabel:SetPoint("TOPLEFT", watchLine, "BOTTOMLEFT", 0, -12)
  watchLabel:SetText(L["Buyers in Trade chat"])
  local watchHint = Wrapped(page, 11, "muted", width)
  watchHint:SetPoint("TOPLEFT", watchLabel, "BOTTOMLEFT", 0, -4)
  watchHint:SetText(L["Trade Crier can watch Trade chat for players asking for something you make: a link to an item your recipes make, your profession, an item's name or one of your keywords, with a request word. You get a chat line, a sound if you like, and a list with a Whisper button. Nothing is ever sent for you."])
  anchor = watchHint
  for index, option in ipairs(C.WATCH_CHECKS) do
    local check = UI.Check(page, C.WatchLabel(option.label))
    check.key = option.key
    check:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, index == 1 and -10 or -6)
    check:SetScript("OnClick", function(self)
      C.Settings()[self.key] = self:GetChecked() and true or false
      Changed()
    end)
    view.checks[#view.checks + 1] = check
    anchor = check
  end
  view.watchBoxes = {}
  for index, option in ipairs(C.WATCH_BOXES) do
    local label = UI.Text(page, "body", 12, "text")
    label:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, index == 1 and -14 or -10)
    label:SetWidth(120)
    label:SetJustifyH("LEFT")
    label:SetText(C.WatchLabel(option.label))
    local box = UI.EditBox(page, width - 130, 24)
    box:SetPoint("LEFT", label, "RIGHT", 8, 0)
    box:SetMaxLetters(C.MAX_LENGTH)
    box.key = option.key
    box:SetScript("OnEditFocusLost", function(self)
      C.SetWatchText(self.key, self:GetText())
      self:SetText(C.WatchText(self.key))
    end)
    if option.key == "reply" then
      C.WatchLinks(function()
        return box
      end)
    end
    view.watchBoxes[#view.watchBoxes + 1] = box
    local hint = Wrapped(page, 11, "muted", width)
    hint:SetPoint("TOPLEFT", label, "BOTTOMLEFT", 0, -8)
    hint:SetText(C.WatchLabel(option.hint))
    anchor = hint
  end
  view.watchStatus = Wrapped(page, 12, "text", width)
  view.watchStatus:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -12)
  local requests = UI.Button(page, 160, 24, L["Show the requests"])
  requests:SetPoint("TOPLEFT", view.watchStatus, "BOTTOMLEFT", 0, -8)
  requests:SetScript("OnClick", function()
    if C.started then
      C.ShowRequests()
    else
      C.Say(L["Switch Trade Crier on first (its switch above)."])
    end
  end)

  -- crafters in the guild and group (CrierCrafters.lua, 2026-12-20): sharing, the tooltip line, the window
  local craftLine = UI.Divider(page)
  craftLine:SetPoint("TOPLEFT", requests, "BOTTOMLEFT", 0, -14)
  craftLine:SetWidth(width)
  local craftLabel = UI.Text(page, "body", 13, "bright")
  craftLabel:SetPoint("TOPLEFT", craftLine, "BOTTOMLEFT", 0, -12)
  craftLabel:SetText(L["Crafters in your guild"])
  local craftHint = Wrapped(page, 11, "muted", width)
  craftHint:SetPoint("TOPLEFT", craftLabel, "BOTTOMLEFT", 0, -4)
  craftHint:SetText(L["Players with Trade Crier or Codex share what their recipes make with their guild and group (hidden addon messages, never a public channel). Search who can make an item, whisper them, and see their names in item tooltips. Lists not seen for 14 days are forgotten."])
  anchor = craftHint
  for index, option in ipairs(C.CRAFT_CHECKS) do
    local check = UI.Check(page, C.CraftLabel(option.label))
    check.key = option.key
    check:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, index == 1 and -10 or -6)
    check:SetScript("OnClick", function(self)
      C.SetCraftOption(self.key, self:GetChecked())
      Changed()
    end)
    view.checks[#view.checks + 1] = check
    anchor = check
  end
  view.craftStatus = Wrapped(page, 12, "text", width)
  view.craftStatus:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -12)
  local crafters = UI.Button(page, 160, 24, L["Show the crafters"])
  crafters:SetPoint("TOPLEFT", view.craftStatus, "BOTTOMLEFT", 0, -8)
  crafters:SetScript("OnClick", function()
    if C.started then
      C.ShowCrafters()
    else
      C.Say(L["Switch Trade Crier on first (its switch above)."])
    end
  end)

  C.OnRefresh = function()
    if view.message:IsVisible() then
      Refresh()
    end
  end
  Refresh()
  view.built = true
end
