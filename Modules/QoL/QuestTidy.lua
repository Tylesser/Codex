local addonName, ns = ...
local L = ns.L

-- Tidy the quest log (2026-12-03): "Abandon grey quests" and "Share quests". Both ask first (a small Codex window
-- listing the quests) and work out of combat only.
--
-- Where (2026-12-06, the user's screenshot "cant see all quests"): first a strip of two buttons over the quest list's
-- last 26 px, but the list can't scroll past it, so it hid the last quests. Now two entries in the menu of the quest
-- list's gear beside its search box (Mainline QuestMapFrame.lua QuestMapFrame_SetupSettingsDropdown, tag
-- "MENU_QUEST_MAP_FRAME_SETTINGS"; Codex's quest log skin dresses that gear), added with Menu.ModifyMenu: the menu
-- system's own way for addons (Blizzard_Menu Menu.lua runs it in securecallfunction after Blizzard's generator, so
-- Blizzard's entries keep no taint). The menu is built at each opening, so the counts are fresh. Nothing of
-- Blizzard's is moved, hooked or written to; the list itself is left alone. The world map is never opened or changed.
--
-- From the forever branch (Blizzard_UIPanels_Game, read 2026-12-03):
-- - Grey = what the quest list colours grey: GetDifficultyColor(C_PlayerInfo.GetContentDifficultyQuestForPlayer(id))
--   (QuestMapLogTitleButton_OnLeave), Enum.RelativeContentDifficulty.Trivial; without that API,
--   GetQuestDifficultyColor(difficultyLevel) is QuestDifficultyColors.trivial. QuestInfo has no isTrivial on Forever.
--   Quests ready to hand in, headers, hidden quests, tasks and quests CanAbandonQuest refuses are left alone.
-- - Abandon = QuestMapQuestOptions_AbandonQuest + the ABANDON_QUEST dialog's OnAccept (Mainline GameDialogDefs.lua):
--   C_QuestLog.SetSelectedQuest(id), C_QuestLog.SetAbandonQuest(), C_QuestLog.AbandonQuest(), then the old
--   selection back. One quest per QT.STEP seconds. None of these has restrictions in QuestLogDocumentation.
-- - Share = QuestMapQuestOptions_ShareQuest: QuestLogPushQuest(C_QuestLog.GetLogIndexForQuestID(id)) (no selection
--   needed), enabled for C_QuestLog.IsPushableQuest(id) and IsInGroup(), as the quest's menu does. One quest per
--   QT.SHARE_STEP seconds, so the group's quest windows come one after the other.
-- The confirmation is a window of ours (UI.Panel), not a StaticPopup: Blizzard's popups are shared with its own
-- protected dialogs, and an addon's popup leaves them tainted.

local Q = ns.qol
local UI = ns.UI
local KEY = "questTidy"
local QT = {}
Q.questTidy = QT

QT.STEP = 0.3
QT.SHARE_STEP = 1.5
QT.LIST_MAX = 12 -- titles listed in the confirmation; the rest as "and n more"

local function Readable(value)
  return value ~= nil and (not canaccessvalue or canaccessvalue(value))
end

local function InCombat()
  return InCombatLockdown and InCombatLockdown() or false
end

local function Ask(fn, ...)
  if type(fn) ~= "function" then
    return nil
  end
  local ok, value = pcall(fn, ...)
  if ok and Readable(value) then
    return value
  end
  return nil
end

local function Log()
  return C_QuestLog
end

-- Every quest in the log (no headers, hidden quests or tasks): { questID, title, info }.
function QT.Quests()
  local log = Log()
  local list = {}
  if not (log and log.GetNumQuestLogEntries and log.GetInfo) then
    return list
  end
  for index = 1, Ask(log.GetNumQuestLogEntries) or 0 do
    local info = Ask(log.GetInfo, index)
    if type(info) == "table" and not info.isHeader and not info.isHidden and not info.isTask
      and Readable(info.questID) and type(info.questID) == "number" then
      local title = info.title
      if not (type(title) == "string" and Readable(title)) then
        title = "#" .. info.questID
      end
      list[#list + 1] = { questID = info.questID, title = title, info = info }
    end
  end
  return list
end

-- The quest list's grey: the client's own difficulty for the quest, else the level's colour.
function QT.IsGrey(quest)
  local id = quest.questID
  local trivial = Enum and Enum.RelativeContentDifficulty and Enum.RelativeContentDifficulty.Trivial
  if trivial ~= nil and C_PlayerInfo and C_PlayerInfo.GetContentDifficultyQuestForPlayer then
    local difficulty = Ask(C_PlayerInfo.GetContentDifficultyQuestForPlayer, id)
    if type(difficulty) == "number" then
      return difficulty == trivial
    end
  end
  local level = quest.info and (quest.info.difficultyLevel or quest.info.level)
  if type(level) == "number" and Readable(level) and GetQuestDifficultyColor and type(QuestDifficultyColors) == "table" then
    local color = Ask(GetQuestDifficultyColor, level)
    return color ~= nil and color == QuestDifficultyColors.trivial
  end
  return false
end

local function Complete(id)
  local log = Log()
  return log and log.IsComplete and Ask(log.IsComplete, id) == true or false
end

local function CanAbandon(id)
  local log = Log()
  return log and log.CanAbandonQuest and Ask(log.CanAbandonQuest, id) == true or false
end

local function Pushable(id)
  local log = Log()
  return log and log.IsPushableQuest and Ask(log.IsPushableQuest, id) == true or false
end

local function InGroup()
  return IsInGroup and Ask(IsInGroup) == true or false
end

-- Grey quests that can be abandoned (not ready to hand in).
function QT.GreyQuests()
  local list = {}
  for _, quest in ipairs(QT.Quests()) do
    if QT.IsGrey(quest) and not Complete(quest.questID) and CanAbandon(quest.questID) then
      list[#list + 1] = quest
    end
  end
  return list
end

-- Quests your group can be given (only in a group).
function QT.ShareableQuests()
  local list = {}
  if not InGroup() then
    return list
  end
  for _, quest in ipairs(QT.Quests()) do
    if Pushable(quest.questID) then
      list[#list + 1] = quest
    end
  end
  return list
end

-- Abandoning and sharing ---------------------------------------------------------------------------------------------

QT.running = nil -- "abandon" / "share" while a run goes on

local function After(seconds, fn)
  if C_Timer and C_Timer.After then
    C_Timer.After(seconds, fn)
  else
    fn()
  end
end

-- One quest, as the game's own Abandon does. Returns true when it was asked.
function QT.AbandonOne(id)
  local log = Log()
  if not (log and log.SetSelectedQuest and log.SetAbandonQuest and log.AbandonQuest) then
    return false
  end
  if not CanAbandon(id) or (log.GetLogIndexForQuestID and not Ask(log.GetLogIndexForQuestID, id)) then
    return false
  end
  local before = log.GetSelectedQuest and Ask(log.GetSelectedQuest)
  pcall(log.SetSelectedQuest, id)
  pcall(log.SetAbandonQuest)
  local ok = pcall(log.AbandonQuest)
  if type(before) == "number" and before ~= id then
    pcall(log.SetSelectedQuest, before)
  end
  return ok
end

function QT.ShareOne(id)
  local log = Log()
  if not (QuestLogPushQuest and log and log.GetLogIndexForQuestID) or not InGroup() or not Pushable(id) then
    return false
  end
  local index = Ask(log.GetLogIndexForQuestID, id)
  if type(index) ~= "number" then
    return false
  end
  return (pcall(QuestLogPushQuest, index))
end

-- Works through `ids` one at a time, `step` seconds apart; stops in a fight.
local function Run(kind, ids, step, one, done)
  QT.running = kind
  local count, index = 0, 0
  local function Next()
    index = index + 1
    if index > #ids or InCombat() or QT.running ~= kind then
      if QT.running == kind then
        QT.running = nil
      end
      done(count, index <= #ids)
      return
    end
    if one(ids[index]) then
      count = count + 1
    end
    After(step, Next)
  end
  Next()
end

function QT.AbandonAll(ids)
  if InCombat() or QT.running then
    return false
  end
  Run("abandon", ids, QT.STEP, QT.AbandonOne, function(count, stopped)
    if stopped then
      ns.Say(L["Stopped for the fight: %d quests abandoned."]:format(count))
    else
      ns.Say(L["%d grey quests abandoned."]:format(count))
    end
  end)
  return true
end

function QT.ShareAll(ids)
  if InCombat() or QT.running or not InGroup() then
    return false
  end
  Run("share", ids, QT.SHARE_STEP, QT.ShareOne, function(count, stopped)
    if stopped then
      ns.Say(L["Stopped for the fight: %d quests shared."]:format(count))
    else
      ns.Say(L["%d quests shared with your group."]:format(count))
    end
  end)
  return true
end

-- The confirmation window ------------------------------------------------------------------------------------------

local confirm

local function Theme()
  return ns.InkTheme and ns.InkTheme() or ns.Theme()
end

local function BuildConfirm()
  confirm = CreateFrame("Frame", "CodexQuestTidyConfirm", UIParent)
  confirm:SetSize(360, 200)
  confirm:SetPoint("CENTER", UIParent, "CENTER", 0, 120)
  confirm:SetFrameStrata("DIALOG")
  confirm:SetToplevel(true)
  confirm:EnableMouse(true)
  UI.Panel(confirm)
  confirm.title = UI.Text(confirm, "head", 14, "titleText")
  confirm.title:SetPoint("TOPLEFT", 16, -14)
  confirm.title:SetPoint("RIGHT", -16, 0)
  confirm.title:SetJustifyH("LEFT")
  confirm.list = UI.Text(confirm, "body", 12, "text")
  confirm.list:SetPoint("TOPLEFT", confirm.title, "BOTTOMLEFT", 0, -10)
  confirm.list:SetPoint("RIGHT", -16, 0)
  confirm.list:SetJustifyH("LEFT")
  confirm.list:SetJustifyV("TOP")
  confirm.list:SetWordWrap(true)
  confirm.yes = UI.Button(confirm, 130, 24)
  confirm.yes:SetPoint("BOTTOMRIGHT", confirm, "BOTTOM", -6, 14)
  confirm.no = UI.Button(confirm, 130, 24, L["Cancel"])
  confirm.no:SetPoint("BOTTOMLEFT", confirm, "BOTTOM", 6, 14)
  confirm.no:SetScript("OnClick", function()
    confirm:Hide()
  end)
  confirm.yes:SetScript("OnClick", function()
    local action, ids = confirm.action, confirm.ids
    confirm:Hide()
    if action and ids then
      action(ids)
    end
  end)
  if type(UISpecialFrames) == "table" then
    table.insert(UISpecialFrames, "CodexQuestTidyConfirm") -- Escape closes it
  end
  confirm:SetScript("OnHide", function(self)
    self.action, self.ids = nil, nil
  end)
  confirm:Hide()
  ns.Scalable(confirm, "questTidy", { gamepad = "popup" }) -- Alt + drag a corner (Core.lua)
end

-- Asks before `action(ids)`: a title, the quests' titles (the first QT.LIST_MAX) and the action's button.
function QT.Confirm(title, quests, buttonText, action)
  if not confirm then
    BuildConfirm()
  end
  local names, ids = {}, {}
  for index, quest in ipairs(quests) do
    ids[#ids + 1] = quest.questID
    if index <= QT.LIST_MAX then
      names[#names + 1] = "- " .. quest.title
    end
  end
  if #quests > QT.LIST_MAX then
    names[#names + 1] = L["and %d more"]:format(#quests - QT.LIST_MAX)
  end
  confirm.title:SetText(title)
  confirm.list:SetText(table.concat(names, "\n"))
  confirm.yes:SetText(buttonText)
  confirm.action, confirm.ids = action, ids
  -- tall enough for the list (font strings measure only once drawn: 15 px a line until then)
  local height = confirm.list.GetStringHeight and confirm.list:GetStringHeight()
  if type(height) ~= "number" or height <= 0 then
    height = #names * 15
  end
  confirm:SetHeight(math.max(120, math.ceil(height) + 100))
  confirm:Show()
  return confirm
end

function QT.ConfirmAbandon()
  if InCombat() then
    ns.Say(L["Not in a fight."])
    return
  end
  local quests = QT.GreyQuests()
  if #quests == 0 then
    ns.Say(L["No grey quests to abandon."])
    return
  end
  QT.Confirm(L["Abandon %d grey quests?"]:format(#quests), quests, L["Abandon"], QT.AbandonAll)
end

function QT.ConfirmShare()
  if InCombat() then
    ns.Say(L["Not in a fight."])
    return
  end
  if not InGroup() then
    ns.Say(L["Join a group to share quests."])
    return
  end
  local quests = QT.ShareableQuests()
  if #quests == 0 then
    ns.Say(L["No quests your group can be given."])
    return
  end
  QT.Confirm(L["Share %d quests with your group?"]:format(#quests), quests, L["Share"], QT.ShareAll)
end

-- The gear menu's entries ------------------------------------------------------------------------------------

QT.MENU_TAG = "MENU_QUEST_MAP_FRAME_SETTINGS"

local function Tooltip(entry, title, text)
  if entry and entry.SetTitleAndTextTooltip then
    entry:SetTitleAndTextTooltip(title, text)
  end
end

-- Adds the two entries to the gear's menu (Menu.ModifyMenu's callback: owner, root description).
function QT.FillMenu(_, root)
  if not Q.On(KEY) or type(root) ~= "table" or type(root.CreateButton) ~= "function" then
    return
  end
  local idle = not InCombat() and not QT.running
  local grey, shareable = QT.GreyQuests(), QT.ShareableQuests()
  if root.CreateDivider then
    root:CreateDivider()
  end
  if root.CreateTitle then
    root:CreateTitle("Codex")
  end
  local abandon = root:CreateButton(L["Abandon grey quests"] .. " (" .. #grey .. ")", QT.ConfirmAbandon)
  if abandon and abandon.SetEnabled then
    abandon:SetEnabled(idle and #grey > 0)
  end
  Tooltip(abandon, L["Abandon grey quests"],
    L["Grey quests you can abandon: %d. Quests ready to hand in are kept. Asks first."]:format(#grey))
  local share = root:CreateButton(L["Share quests"] .. " (" .. #shareable .. ")", QT.ConfirmShare)
  if share and share.SetEnabled then
    share:SetEnabled(idle and #shareable > 0)
  end
  Tooltip(share, L["Share quests"], InGroup() and L["Quests your group can be given: %d. Asks first."]:format(#shareable)
    or L["Join a group to share quests."])
end

local added
local function Enable()
  if added or type(Menu) ~= "table" or type(Menu.ModifyMenu) ~= "function" then
    return
  end
  added = true -- (once: the callback looks at the option each time the menu opens)
  Menu.ModifyMenu(QT.MENU_TAG, QT.FillMenu)
end
QT.Enable = Enable

Q.AddToggle({
  key = KEY,
  name = L["Tidy the quest log"],
  desc = L["Two entries in the menu of the gear beside the quest list's search box: Abandon grey quests (every grey quest you can abandon, not the ones ready to hand in) and Share quests (every quest your group can be given). Both list the quests and ask first; never in a fight."],
  default = true,
  order = 36,
  Enable = function()
    if Q.On(KEY) then
      Enable()
    end
  end,
  Changed = function(on)
    if on then
      Enable()
    end
  end,
})
