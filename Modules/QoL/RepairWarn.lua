local addonName, ns = ...
local L = ns.L

-- Repair warning at the dungeon door (2026-12-03): entering a dungeon or raid with an equipped item under the chosen
-- durability prints one chat line naming the worst item and its percent, and flashes the info bar's durability slot
-- when one shows it (Modules/InfoBar/Bar.lua I.FlashText). Once per entry: it says nothing again until you have left
-- the instance. Read a moment after PLAYER_ENTERING_WORLD / ZONE_CHANGED_NEW_AREA (the loading screen), IsInInstance
-- "party" / "raid"; GetInstanceInfo's instance ID tells entries apart. Durability from GetInventoryItemDurability per
-- equipped slot (numbers only; nothing secret is compared).

local Q = ns.qol
local KEY = "repairWarn"
local RW = {}
Q.repairWarn = RW

RW.THRESHOLDS = {}
for _, percent in ipairs({ 20, 30, 40, 50 }) do
  RW.THRESHOLDS[#RW.THRESHOLDS + 1] = { percent, ("%d%%"):format(percent) }
end
RW.DELAY = 2 -- seconds after the event (inventory data settles after a loading screen)
RW.SLOTS = { 1, 2, 3, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18 }

local inside -- the instance we warned for (or checked) on this entry; nil while outside

local function Readable(value)
  return value ~= nil and (not canaccessvalue or canaccessvalue(value))
end

local function Number(value)
  return type(value) == "number" and Readable(value) and value or nil
end

local function Pass(ok, ...)
  if not ok then
    return nil
  end
  return ...
end

local function Ask(fn, ...)
  if type(fn) ~= "function" then
    return nil
  end
  return Pass(pcall(fn, ...))
end

-- The worst equipped item: slot, percent (0-100, rounded down), or nil when nothing wears down.
function RW.Lowest()
  local worstSlot, worst
  for _, slot in ipairs(RW.SLOTS) do
    local current, maximum = Ask(GetInventoryItemDurability, slot)
    current, maximum = Number(current), Number(maximum)
    if current and maximum and maximum > 0 then
      local percent = math.floor(current / maximum * 100)
      if not worst or percent < worst then
        worstSlot, worst = slot, percent
      end
    end
  end
  return worstSlot, worst
end

-- The item's link (its name in its quality colour), else the slot's name.
local SLOT_NAMES = { [1] = "HEADSLOT", [3] = "SHOULDERSLOT", [5] = "CHESTSLOT", [6] = "WAISTSLOT", [7] = "LEGSSLOT",
  [8] = "FEETSLOT", [9] = "WRISTSLOT", [10] = "HANDSSLOT", [16] = "MAINHANDSLOT", [17] = "SECONDARYHANDSLOT",
  [18] = "RANGEDSLOT" }
function RW.ItemName(slot)
  local link = Ask(GetInventoryItemLink, "player", slot)
  if type(link) == "string" and Readable(link) and link ~= "" then
    return link
  end
  local name = SLOT_NAMES[slot] and _G[SLOT_NAMES[slot]]
  return type(name) == "string" and Readable(name) and name or ("#" .. slot)
end

-- The dungeon or raid you are in: its instance ID (or name), else nil.
function RW.Instance()
  local isInside, kind = Ask(IsInInstance)
  if not (Readable(isInside) and isInside and (kind == "party" or kind == "raid")) then
    return nil
  end
  local name, _, _, _, _, _, _, instanceID = Ask(GetInstanceInfo)
  return Number(instanceID) or (type(name) == "string" and Readable(name) and name) or kind
end

-- Called a moment after entering a new area: warns once per instance entry.
function RW.Check()
  if not Q.On(KEY) then
    return false
  end
  local here = RW.Instance()
  if not here then
    inside = nil -- outside: the next entry warns again
    return false
  end
  if inside == here then
    return false
  end
  inside = here
  local slot, percent = RW.Lowest()
  local limit = tonumber(Q.DB().repairWarnAt) or 30
  if not slot or percent >= limit then
    return false
  end
  ns.Say(L["%s is at %d%% durability. Repair before the first pull."]:format(RW.ItemName(slot), percent))
  local I = ns.infobar
  if I and I.running and I.FlashText then
    pcall(I.FlashText, "durability", 10)
  end
  return true
end

-- For tests: forget the entry.
function RW.Reset()
  inside = nil
end

local events
local function Listen()
  if events then
    return
  end
  events = CreateFrame("Frame")
  events:RegisterEvent("PLAYER_ENTERING_WORLD")
  events:RegisterEvent("ZONE_CHANGED_NEW_AREA")
  events:SetScript("OnEvent", function()
    if Q.On(KEY) and C_Timer and C_Timer.After then
      C_Timer.After(RW.DELAY, RW.Check)
    end
  end)
end

Q.AddToggle({
  key = KEY,
  name = L["Repair warning"],
  desc = L["Entering a dungeon or raid with an item under the durability you pick prints one chat line naming the worst item, and the info bar's durability slot flashes. Once per entry."],
  default = true,
  order = 62,
  Enable = function()
    if Q.On(KEY) then
      Listen()
    end
  end,
  Changed = function(on)
    if on then
      Listen()
    end
  end,
  options = {
    { key = "repairWarnAt", kind = "choice", name = L["Warn under"], default = 30, choices = RW.THRESHOLDS },
  },
})
