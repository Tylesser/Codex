local addonName, ns = ...

-- Bags module, part 3c (2026-12-20, the user's "do all" of the competitor list; OneForAll has both):
-- Free bag slots on the backpack button: Forever has the game's own count (Shared MainMenuBarBagButtons.lua:
-- MainMenuBarBackpackMixin's FreeSlots text, shown while the CVar `displayFreeBagSlots` is "1", the game's own "Show
-- Free Bag Space" option), so Codex never draws one: option `freeSlots` (default on) switches that CVar on once (the
-- first start, `db.freeSlotsDone`) and when the player ticks it, off again when they untick it if it was Codex that
-- switched it on (`db.freeSlotsSet`, only when the CVar really changed). Never at every login: the player's choice
-- in the game's options wins (CVAR_UPDATE mirrors it into the option).
-- All your ammo (option `ammoCount`, default on): the character sheet's ammo slot (CharacterAmmoSlot,
-- maxDisplayCount 999, Camelot PaperDollFrame.lua) and bag buttons show "*" past 999 (Mainline ItemButtonTemplate
-- GetFormattedItemQuantity). A post hook on SetItemButtonCount writes the whole number (up to 9999, then "12k") on the
-- ammo slot, and on a bag button holding a quiver or ammo pouch the ammo inside it. Only the count text of those
-- buttons is written; nothing of Blizzard's is read back from it.

local B = ns.bags

local A = {}
B.ammo = A

local function Num(value)
  if type(value) == "number" and B.Readable(value) then
    return value
  end
  return nil
end

-- Free slots ---------------------------------------------------------------------------------------------------

A.CVAR = "displayFreeBagSlots"

local function GetCVarValue(name)
  local get = (C_CVar and C_CVar.GetCVar) or rawget(_G, "GetCVar")
  if type(get) ~= "function" then
    return nil
  end
  local ok, value = pcall(get, name)
  if ok and type(value) == "string" and B.Readable(value) then
    return value
  end
  return nil
end

-- True only when the game took the value (the call worked, didn't say false, and the CVar reads it back).
local function SetCVarValue(name, value)
  local set = (C_CVar and C_CVar.SetCVar) or rawget(_G, "SetCVar")
  if type(set) ~= "function" then
    return false
  end
  A.setting = true -- our own change: CVAR_UPDATE leaves the option alone
  local ok, result = pcall(set, name, value)
  A.setting = false
  return ok and result ~= false and GetCVarValue(name) == value
end

-- The option was ticked or unticked (Page.lua), or Codex starts: switches the game's count on (on a start only
-- the first time), or gives the player's setting back. Returns the CVar's value.
function A.ApplyFreeSlots(starting)
  local db = B.db
  local value = GetCVarValue(A.CVAR)
  if not db or value == nil then
    return value -- no such CVar on this client
  end
  if starting and db.freeSlotsDone then
    return value -- set once already: the game's own option is the player's from here
  end
  db.freeSlotsDone = true
  if db.freeSlots then
    if value ~= "1" and SetCVarValue(A.CVAR, "1") then
      db.freeSlotsSet = true
      value = "1"
    end
  elseif db.freeSlotsSet then
    db.freeSlotsSet = nil
    if value == "1" and SetCVarValue(A.CVAR, "0") then
      value = "0"
    end
  end
  return value
end

-- The player changed "Show Free Bag Space" in the game's options: the option follows.
function A.OnCVar(name)
  if A.setting or name ~= A.CVAR or not B.db then
    return
  end
  local value = GetCVarValue(A.CVAR)
  if value == nil then
    return
  end
  local on = value == "1"
  if B.db.freeSlots ~= on or B.db.freeSlotsSet then
    B.db.freeSlots = on
    B.db.freeSlotsSet = nil -- the player's own setting now
    ns.Fire("BAGS_CHANGED", "options")
  end
end

-- Ammo -------------------------------------------------------------------------------------------------------

A.BAG_BUTTONS = { "CharacterBag0Slot", "CharacterBag1Slot", "CharacterBag2Slot", "CharacterBag3Slot" }

-- "ammo" for the ammo slot, "bag" for a bag button, nil for any other item button.
function A.Kind(button)
  if button == nil then
    return nil
  end
  if button == rawget(_G, "CharacterAmmoSlot") then
    return "ammo"
  end
  for _, name in ipairs(A.BAG_BUTTONS) do
    if button == rawget(_G, name) then
      return "bag"
    end
  end
  return nil
end

-- "2400", "12k": never "*".
function A.Short(count)
  if count <= 9999 then
    return tostring(count)
  end
  return B.CountText(count)
end

local function ClassOf(item)
  if item == nil or not (C_Item and C_Item.GetItemInfoInstant) then
    return nil
  end
  local ok, _, _, _, _, _, classID = pcall(C_Item.GetItemInfoInstant, item)
  return ok and Num(classID) or nil
end

-- The ammo (projectiles, item class 6) in one bag.
function A.AmmoInBag(bagID)
  local total = 0
  for slot = 1, Num(bagID ~= nil and C_Container.GetContainerNumSlots(bagID)) or 0 do
    local info = C_Container.GetContainerItemInfo(bagID, slot)
    if info and ClassOf(Num(info.itemID) or info.hyperlink) == 6 then
      total = total + (Num(info.stackCount) or 1)
    end
  end
  return total
end

-- The bag a bag button stands for, when it holds a quiver or ammo pouch (item class 11).
function A.AmmoBag(button)
  local okID, slot = pcall(button.GetID, button)
  local item = okID and Num(slot) and type(GetInventoryItemID) == "function" and GetInventoryItemID("player", slot)
  if ClassOf(Num(item)) ~= 11 then
    return nil
  end
  if type(button.GetBagID) == "function" then
    local ok, bagID = pcall(button.GetBagID, button)
    return ok and Num(bagID) or nil
  end
  return nil
end

local function CountString(button)
  local text = rawget(button, "Count")
  if type(text) ~= "table" then
    local name = button.GetName and button:GetName()
    text = name and rawget(_G, name .. "Count")
  end
  return type(text) == "table" and text or nil
end

-- Writes the count on one watched button (after the game's own SetItemButtonCount).
function A.Apply(button)
  if not (B.db and B.db.ammoCount) then
    return false
  end
  local kind = A.Kind(button)
  local text = kind and CountString(button)
  if not text then
    return false
  end
  if kind == "ammo" then
    local count = Num(rawget(button, "count"))
    if count and count > (Num(rawget(button, "maxDisplayCount")) or 9999) then
      text:SetText(A.Short(count))
      text:Show()
      return true
    end
    return false
  end
  local bagID = A.AmmoBag(button)
  if not bagID then
    return false
  end
  text:SetText(A.Short(A.AmmoInBag(bagID)))
  text:Show()
  return true
end

function A.ApplyAll()
  local ammo = rawget(_G, "CharacterAmmoSlot")
  if ammo then
    A.Apply(ammo)
  end
  for _, name in ipairs(A.BAG_BUTTONS) do
    local button = rawget(_G, name)
    if button then
      A.Apply(button)
    end
  end
end

function A.Enable()
  if A.frame then
    return
  end
  A.ApplyFreeSlots(true)
  if type(SetItemButtonCount) == "function" then
    hooksecurefunc("SetItemButtonCount", function(button)
      if B.db and B.db.ammoCount and A.Kind(button) then
        A.Apply(button)
      end
    end)
  end
  A.frame = CreateFrame("Frame")
  A.frame:RegisterEvent("BAG_UPDATE_DELAYED")
  A.frame:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
  A.frame:RegisterEvent("CVAR_UPDATE")
  A.frame:SetScript("OnEvent", function(_, event, name)
    if event == "CVAR_UPDATE" then
      A.OnCVar(name)
    elseif B.db and B.db.ammoCount then
      C_Timer.After(0, A.ApplyAll) -- after the game's own bag button update
    end
  end)
end
