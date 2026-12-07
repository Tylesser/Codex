local addonName, ns = ...
local L = ns.L

-- Filter the group list (2026-12-07, the user's wish): role and class buttons in the game's Looking For Group
-- window, in the empty strip between the dropdowns and the list.
--
-- Forever's window is Blizzard_GroupFinder_VanillaStyle (load on demand; forever Blizzard_LFGVanilla_Browse.lua).
-- LFGBrowseMixin:UpdateResultList() fills self.results from C_LFGList.GetFilteredSearchResults() and draws them
-- with self:UpdateResults(). A hook after it keeps the results the filter allows and draws again. Only while a
-- filter is picked: with none, nothing of Blizzard's is touched. The rows then come from addon code; nothing in the
-- window is protected (its invite is C_PartyInfo.InviteUnit, its message ChatFrameUtil.SendTell), but player
-- details are secret values during the game's chat messaging lockdown (GetSearchResultPlayerInfo is
-- SecretInChatMessagingLockdown), so then the list is left alone, and a secret detail keeps its row.
--  * Roles: a player who signed up for a picked role (lfgRoles); a group that still has a place for one
--    (C_LFGList.GetSearchResultMemberCounts: TANK_REMAINING, ..., as Blizzard's own sort reads them).
--  * Classes: players of a picked class (classFilename); groups stay.
-- Your own listing always stays.

local Q = ns.qol
local UI = ns.UI

local KEY = "lfgFilter"
local ROLES_KEY = "lfgFilterRoles" -- { TANK = true, ... }: none = every role
local CLASSES_KEY = "lfgFilterClasses" -- { WARRIOR = true, ... }: none = every class
local ROLES = {
  { key = "TANK", flag = "tank", atlas = "groupfinder-icon-role-large-tank", name = TANK or "Tank" },
  { key = "HEALER", flag = "healer", atlas = "groupfinder-icon-role-large-heal", name = HEALER or "Healer" },
  { key = "DAMAGER", flag = "dps", atlas = "groupfinder-icon-role-large-dps", name = DAMAGER or "Damage" },
}

local bar
local hidden = 0 -- rows the filter took out of the last list
local hooked = false

local function Secret(value)
  return issecretvalue and issecretvalue(value) or false
end

local function Picked(key)
  local list = Q.DB()[key]
  if type(list) ~= "table" then
    list = {}
    Q.DB()[key] = list
  end
  return list
end

local function AnyPicked(key)
  return next(Picked(key)) ~= nil
end

local function Filtering()
  return Q.On(KEY) and (AnyPicked(ROLES_KEY) or AnyPicked(CLASSES_KEY))
end

local function Lockdown()
  local check = C_ChatInfo and C_ChatInfo.InChatMessagingLockdown
  if not check then
    return false
  end
  local ok, locked = pcall(check)
  return ok and (Secret(locked) or locked == true)
end

-- The classes of this game, in the game's order: { { file, name }, ... }.
function Q.GroupFilterClasses()
  local list = {}
  if GetNumClasses and GetClassInfo then
    for index = 1, GetNumClasses() do
      local name, file = GetClassInfo(index)
      if type(file) == "string" and type(name) == "string" then
        list[#list + 1] = { file = file, name = name }
      end
    end
  end
  if #list == 0 and type(CLASS_SORT_ORDER) == "table" then
    for _, file in ipairs(CLASS_SORT_ORDER) do
      local names = LOCALIZED_CLASS_NAMES_MALE or {}
      list[#list + 1] = { file = file, name = names[file] or file }
    end
  end
  return list
end

-- Whether the filter keeps a search result.
function Q.GroupFilterKeeps(resultID)
  local ok, info = pcall(C_LFGList.GetSearchResultInfo, resultID)
  if not ok or type(info) ~= "table" or Secret(info.hasSelf) or info.hasSelf then
    return true
  end
  local members = info.numMembers
  if Secret(members) or type(members) ~= "number" then
    return true
  end
  local roles, classes = Picked(ROLES_KEY), Picked(CLASSES_KEY)
  if members <= 1 then
    local found, player = pcall(C_LFGList.GetSearchResultPlayerInfo, resultID, 1)
    if not found or type(player) ~= "table" then
      return true
    end
    if next(roles) then
      local signed = player.lfgRoles
      if Secret(signed) or type(signed) ~= "table" then
        return true
      end
      local any = false
      for _, role in ipairs(ROLES) do
        local on = signed[role.flag]
        if Secret(on) then
          return true
        end
        any = any or (roles[role.key] and on == true)
      end
      if not any then
        return false
      end
    end
    if next(classes) then
      local file = player.classFilename
      if Secret(file) or type(file) ~= "string" then
        return true
      end
      return classes[file] == true
    end
    return true
  end
  if next(roles) then
    local counted, counts = pcall(C_LFGList.GetSearchResultMemberCounts, resultID)
    if not counted or type(counts) ~= "table" then
      return true
    end
    for _, role in ipairs(ROLES) do
      if roles[role.key] then
        local left = counts[role.key .. "_REMAINING"]
        if left == nil or Secret(left) or type(left) ~= "number" or left > 0 then
          return true
        end
      end
    end
    return false
  end
  return true
end

local function UpdateBar()
  if not bar then
    return
  end
  bar:SetShown(Q.On(KEY))
  local roles, classes = Picked(ROLES_KEY), Picked(CLASSES_KEY)
  local theme = ns.Theme()
  for _, button in ipairs(bar.roles) do
    local on = roles[button.role.key] == true
    button.icon:SetDesaturated(not on and next(roles) ~= nil)
    button.icon:SetAlpha((on or not next(roles)) and 1 or 0.45)
    button.mark:SetShown(on)
    UI.SetColor(button.mark, theme.accent)
  end
  local count, only = 0, nil
  for file in pairs(classes) do
    count = count + 1
    only = file
  end
  if count == 0 then
    bar.classes:SetText(L["All classes"])
  elseif count == 1 then
    local name = only
    for _, class in ipairs(Q.GroupFilterClasses()) do
      if class.file == only then
        name = class.name
      end
    end
    local color = RAID_CLASS_COLORS and RAID_CLASS_COLORS[only]
    bar.classes:SetText(color and ("|c" .. color.colorStr .. name .. "|r") or name)
  else
    bar.classes:SetText(L["%d classes"]:format(count))
  end
  if Filtering() and Lockdown() then
    bar.status:SetText(L["Paused: the game hides player details now"])
  elseif Filtering() and hidden > 0 then
    bar.status:SetText(L["%d hidden"]:format(hidden))
  else
    bar.status:SetText("")
  end
end

-- After Blizzard filled the list: keep what the filter allows and draw it again.
local function AfterUpdate(frame)
  hidden = 0
  if Filtering() and not Lockdown() and type(frame.results) == "table" then
    local kept = {}
    for _, resultID in ipairs(frame.results) do
      if Q.GroupFilterKeeps(resultID) then
        kept[#kept + 1] = resultID
      end
    end
    hidden = #frame.results - #kept
    if hidden > 0 then
      frame.results = kept
      frame:UpdateResults()
    end
  end
  UpdateBar()
end

-- Draw the list again with the new filter (Blizzard's own UpdateResultList, then the hook above).
local function Apply()
  local frame = LFGBrowseFrame
  if frame and frame.UpdateResultList and frame:IsVisible() and not frame.searching then
    frame:UpdateResultList()
  else
    UpdateBar()
  end
end
Q.GroupFilterApply = Apply

local function ClassMenu(anchor)
  local classes = Picked(CLASSES_KEY)
  local items = {
    { text = L["All classes"], checked = next(classes) == nil, func = function()
      wipe(classes)
      Apply()
    end },
  }
  for _, class in ipairs(Q.GroupFilterClasses()) do
    local color = RAID_CLASS_COLORS and RAID_CLASS_COLORS[class.file]
    items[#items + 1] = {
      text = color and ("|c" .. color.colorStr .. class.name .. "|r") or class.name,
      checked = classes[class.file] == true,
      func = function()
        classes[class.file] = not classes[class.file] or nil
        Apply()
        ClassMenu(anchor) -- stays open to pick several
      end,
    }
  end
  UI.ShowMenu(anchor, items)
end

local function Build()
  local frame = LFGBrowseFrame
  if bar or not frame then
    return
  end
  bar = CreateFrame("Frame", nil, frame)
  bar:SetHeight(20)
  -- the empty strip between the dropdowns (y -43) and the list's top line (y -100), forever Browse.xml
  bar:SetPoint("TOPLEFT", frame, "TOPLEFT", 14, -79)
  bar:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -14, -79)
  bar:SetFrameLevel(frame:GetFrameLevel() + 20)
  bar.label = UI.Text(bar, "body", 12, "muted")
  bar.label:SetPoint("LEFT", 0, 0)
  bar.label:SetText(L["Show:"])
  bar.roles = {}
  local previous = bar.label
  for _, role in ipairs(ROLES) do
    local button = CreateFrame("Button", nil, bar)
    button:SetSize(20, 20)
    button:SetPoint("LEFT", previous, "RIGHT", previous == bar.label and 6 or 4, 0)
    button.role = role
    button.icon = button:CreateTexture(nil, "ARTWORK")
    button.icon:SetAllPoints()
    button.icon:SetAtlas(role.atlas)
    button.mark = button:CreateTexture(nil, "OVERLAY")
    button.mark:SetPoint("BOTTOMLEFT", 2, -3)
    button.mark:SetPoint("BOTTOMRIGHT", -2, -3)
    button.mark:SetHeight(2)
    button:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    button:SetScript("OnClick", function(self)
      local roles = Picked(ROLES_KEY)
      roles[self.role.key] = not roles[self.role.key] or nil
      Apply()
    end)
    button:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_TOP")
      GameTooltip:SetText(self.role.name, 1, 0.82, 0)
      GameTooltip:AddLine(L["Show players who signed up for this role, and groups that still need it. Pick several, or none for every role."], 1, 1, 1, true)
      GameTooltip:Show()
    end)
    button:SetScript("OnLeave", GameTooltip_Hide)
    bar.roles[#bar.roles + 1] = button
    previous = button
  end
  bar.classes = UI.Button(bar, 120, 20, L["All classes"])
  bar.classes:SetPoint("LEFT", previous, "RIGHT", 12, 0)
  bar.classes:SetScript("OnClick", function(self)
    ClassMenu(self)
  end)
  bar.classes:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText(L["Classes"], 1, 0.82, 0)
    GameTooltip:AddLine(L["Show only players of the classes you pick. Groups stay in the list."], 1, 1, 1, true)
    GameTooltip:Show()
  end)
  bar.classes:SetScript("OnLeave", GameTooltip_Hide)
  bar.status = UI.Text(bar, "body", 11, "muted")
  bar.status:SetPoint("RIGHT", 0, 0)
  bar.status:SetPoint("LEFT", bar.classes, "RIGHT", 8, 0)
  bar.status:SetJustifyH("RIGHT")
  UpdateBar()
end

local function Hook()
  if hooked or not (LFGBrowseFrame and LFGBrowseFrame.UpdateResultList) then
    return
  end
  hooked = true
  hooksecurefunc(LFGBrowseFrame, "UpdateResultList", AfterUpdate)
  Build()
end

local function Enable()
  Hook()
  if not hooked then
    local events = CreateFrame("Frame")
    events:RegisterEvent("ADDON_LOADED")
    events:SetScript("OnEvent", function(self, _, name)
      if name == "Blizzard_GroupFinder_VanillaStyle" then
        Hook()
        if hooked then
          self:UnregisterEvent("ADDON_LOADED")
        end
      end
    end)
  end
end

Q.AddToggle({
  key = KEY,
  name = L["Filter the group list"],
  desc = L["Role and class buttons in the Looking For Group window: show only players who signed up for the roles you pick (and groups that still need them), or players of the classes you pick."],
  default = true,
  order = 76,
  Enable = Enable,
  Changed = function(on)
    if on then
      Hook()
    end
    Apply()
  end,
})
