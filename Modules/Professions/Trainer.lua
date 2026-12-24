local addonName, ns = ...
local L = ns.L

-- Professions module (Profit Sort's Trainer.lua on Codex's prices). Profit at a profession trainer: each recipe the trainer teaches shows what one craft earns and how many crafts
-- pay back the training cost, on its row and in its tooltip. Forever's trainer window is Blizzard_TrainerUI
-- (ClassTrainerFrame); ClassTrainerFrame_InitServiceButton(button, elementData) fills each row (forever branch,
-- Mainline/Blizzard_TrainerUI.lua) and is post-hooked here. The service's recipe is the spell of its tooltip
-- (C_TooltipInfo.GetTrainerService(index).id); its reagents and product come from the recipe table
-- (RecipeData.lua), because the game gives them only for recipes you know. Every profession trainer opened is also
-- noted (P.db.trainerRecipes: the skill it asks and the cost), which the leveling route uses (Route.lua). Class
-- trainers are QoL's (Trainer.lua: Learn all, FutureSpells.lua: prices); this file only marks profession recipes.

local P = ns.professions
local TR = {}
P.Trainer = TR

local tags = setmetatable({}, { __mode = "k" }) -- row -> our font string
local installed = false

local function Enabled()
  return P.running and P.db ~= nil and P.db.trainerProfit ~= false
end

-- Whether the open trainer teaches a profession.
function TR.IsProfessionTrainer()
  local kinds = Enum and Enum.TrainerType
  if C_Trainer and C_Trainer.GetTrainerType and kinds and kinds.Tradeskills then
    local ok, kind = pcall(C_Trainer.GetTrainerType)
    kind = ok and P.Number(kind)
    if kind then
      return kind == kinds.Tradeskills
    end
  end
  if GetTrainerTradeskillRankValues then
    local ok, rank = pcall(GetTrainerTradeskillRankValues)
    return ok and (P.Number(rank) or 0) > 0
  end
  return false
end

-- The recipe spell a trainer service teaches (its tooltip's spell ID), or nil.
function TR.ServiceSpell(index)
  if not (C_TooltipInfo and C_TooltipInfo.GetTrainerService) then
    return nil
  end
  local ok, data = pcall(C_TooltipInfo.GetTrainerService, index)
  if ok and type(data) == "table" then
    return P.Number(data.id)
  end
  return nil
end

-- What a service costs to learn (copper), or nil.
function TR.ServiceCost(index)
  if not GetTrainerServiceCost then
    return nil
  end
  local ok, cost = pcall(GetTrainerServiceCost, index)
  return ok and P.Number(cost) or nil
end

-- Notes the skill and cost of every recipe the open profession trainer teaches (for the route).
function TR.Record()
  if not (GetNumTrainerServices and TR.IsProfessionTrainer()) then
    return 0
  end
  P.db.trainerRecipes = P.db.trainerRecipes or {}
  local count = 0
  local ok, total = pcall(GetNumTrainerServices)
  for index = 1, (ok and P.Number(total)) or 0 do
    local spellID = TR.ServiceSpell(index)
    if spellID and P.Route.Recipe(spellID) then
      local rank
      if GetTrainerServiceSkillReq then
        local okReq, _, skillRank = pcall(GetTrainerServiceSkillReq, index)
        rank = okReq and P.Number(skillRank) or nil
      end
      P.db.trainerRecipes[spellID] = { rank = rank and math.max(1, rank) or nil, cost = TR.ServiceCost(index) }
      count = count + 1
    end
  end
  return count
end

-- A service's recipe priced like the profit list does: { spellID, entry, profit, cost (training), payback
-- (crafts that pay the training back, nil when a craft earns nothing) }, or nil when it isn't a table recipe.
function TR.Info(index)
  local spellID = TR.ServiceSpell(index)
  local entry = spellID and P.Route.Entry(spellID)
  if not entry then
    return nil
  end
  P.Evaluate(entry, false, nil, true)
  local info = { spellID = spellID, entry = entry, cost = TR.ServiceCost(index) }
  if entry.profit and not entry.missingReagents then
    info.profit = entry.profit
    if info.cost and info.cost > 0 and entry.profit > 0 then
      info.payback = math.ceil(info.cost / entry.profit)
    end
  end
  return info
end

-- The row text: "+1g 20s, pays back in 3" (profit of one craft; crafts that pay back the training).
function TR.Text(info)
  if not (info and info.profit) then
    return nil
  end
  local color = info.profit >= 0 and "|cff40ff40" or "|cffff5050"
  local money = (info.profit < 0 and "-" or "+") .. P.PlainMoney(math.abs(info.profit))
  if info.payback then
    return color .. L["%s, pays back in %d"]:format(money, info.payback) .. "|r"
  end
  return color .. money .. "|r"
end

-- Row texts per service index, cleared when the trainer's list changes (TRAINER_SHOW / TRAINER_UPDATE); false = none.
local texts = {}

-- The row's "Requires ..." line (subText, 240 wide in ClassTrainerSkillButtonTemplate, under the name from 48 px in)
-- gives way to our tag, which stands under the cost at the top right; it gets its own width back without the tag.
local subWidths = setmetatable({}, { __mode = "k" })
local function FitSubText(row, tagWidth)
  local sub = row.subText
  if not (sub and type(sub.SetWidth) == "function") then
    return
  end
  if not subWidths[row] then
    if tagWidth == 0 then
      return
    end
    subWidths[row] = sub:GetWidth() or 240
  end
  local room = (row:GetWidth() or 0) - 48 - tagWidth - 10
  sub:SetWidth(tagWidth > 0 and math.max(60, math.min(subWidths[row], room)) or subWidths[row])
end

local function OnInitRow(row, elementData)
  local tag = tags[row]
  local data = type(elementData) == "table" and (elementData.data or elementData) or nil
  local index = data and P.Number(data.skillIndex)
  local text
  if index and Enabled() and TR.IsProfessionTrainer() then
    if texts[index] == nil then
      texts[index] = TR.Text(TR.Info(index)) or false
    end
    text = texts[index]
  end
  if not text then
    if tag then
      tag:Hide()
    end
    FitSubText(row, 0)
    return
  end
  if not tag then
    tag = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    -- under the cost (the money frame stands at TOPRIGHT 5, -7), clear of the name and the "Requires" line
    tag:SetPoint("TOPRIGHT", row, "TOPRIGHT", -6, -22)
    tag:SetJustifyH("RIGHT")
    tags[row] = tag
  end
  tag:SetText(text)
  tag:Show()
  FitSubText(row, tag:GetStringWidth() or 0)
end

-- Lines in the service's tooltip (GameTooltip:SetTrainerService, the row's own tooltip).
local function OnTooltip(tooltip, index)
  if not (Enabled() and P.Number(index) and TR.IsProfessionTrainer()) then
    return
  end
  local info = TR.Info(index)
  if not info then
    return
  end
  local entry = info.entry
  tooltip:AddLine(" ")
  tooltip:AddDoubleLine("Codex", "", 1, 0.82, 0)
  tooltip:AddDoubleLine(L["Reagent cost"], P.Money(entry.cost), 1, 1, 1, 1, 1, 1)
  if entry.value then
    local label = entry.valueSource == "vendor" and L["Vendor value"] or L["AH value%s (after %g%% cut)"]:format("", P.db.ahCut)
    tooltip:AddDoubleLine(label, ns.Money(entry.value), 1, 1, 1, 1, 1, 1)
    tooltip:AddDoubleLine(L["Profit"], P.Money(entry.profit, true), 1, 1, 1, 1, 1, 1)
  else
    tooltip:AddLine(entry.valueSource == "vendor" and L["A vendor doesn't buy the crafted item"]
      or L["No auction price for the item yet"], 1, 0.5, 0.25)
  end
  if entry.missingReagents then
    tooltip:AddLine(L["Some reagents have no price, so the cost is too low"], 1, 0.5, 0)
  end
  if info.payback then
    tooltip:AddLine(L["%d crafts pay back the training cost."]:format(info.payback), 0.4, 0.73, 1)
  end
  tooltip:Show()
end

function TR.Install()
  if installed or type(ClassTrainerFrame_InitServiceButton) ~= "function" then
    return
  end
  installed = true
  hooksecurefunc("ClassTrainerFrame_InitServiceButton", OnInitRow)
  if GameTooltip and GameTooltip.SetTrainerService then
    hooksecurefunc(GameTooltip, "SetTrainerService", OnTooltip)
  end
end

-- From P.Enable (a module makes no frames and hooks nothing before it is switched on).
function TR.Start()
  if TR.events then
    return
  end
  TR.Install()
  local events = CreateFrame("Frame")
  for _, event in ipairs({ "ADDON_LOADED", "TRAINER_SHOW", "TRAINER_UPDATE" }) do
    pcall(events.RegisterEvent, events, event)
  end
  events:SetScript("OnEvent", function(_, event)
    TR.Install()
    if event == "TRAINER_SHOW" or event == "TRAINER_UPDATE" then
      texts = {} -- a new list (or new prices to read): the rows work their texts out again
      if P.running then
        C_Timer.After(0, TR.Record) -- the service list fills in with the window
      end
    end
  end)
  TR.events = events
end
