local addonName, ns = ...
local L = ns.L

-- Bags module, part 3b: the full bags helper (2026-12-20, the user's "do all" of the competitor list: Delete
-- Cheapest Item, Loot Triage). While your bags are full (no free slot in your ordinary bags; the game's
-- "Inventory is full", UI_ERROR_MESSAGE whose GetGameMessageInfo name is ERR_INV_FULL, never its English text, looks
-- again at once; a free slot ends it, so after a delete the next item isn't offered), the least valuable item you could part with is marked in Codex's bag window, loot worth more
-- than it gets a small coin in the game's loot window, and a strip under the bag window (and under the loot
-- window) offers to delete it. Deleting only ever happens from the player's click on Delete in our own confirm
-- window (PickupContainerItem + DeleteCursorItem in that click: DeleteCursorItem HasRestrictions in the forever
-- GameCursor docs; never while a spell waits for its target; the slot tells 0.3 s later whether it went). Option
-- `fullBags` (default on). Runs with Baganator too (Module.lua B.StartHelpers): then only the loot window's part.
--
-- Value = Codex's auction price (`ns.auction.GetPrice`) or what a vendor pays, whichever is more (bound items: the
-- vendor price only), times the stack. Conservative on what may be deleted: never quest items, hearthstones,
-- profession tools and fishing poles, keys, bags, quivers, ammo, unsellable items, epic or better, items in an
-- equipment set, bound items that aren't gear, the reagent bag and special bags, items your Buff tracker / restock
-- list wants, and crafting reagents of your recipes (every crafting reagent while Codex knows none of your recipes).

local B = ns.bags
local UI = ns.UI

local F = {}
B.full = F

F.HEARTHSTONES = { [6948] = true }
-- tools a spell or profession needs (no item field says so): mining pick, skinning knives, blacksmith hammer,
-- engineering's spanner and micro-adjustor, enchanting rods, flint and tinder, philosopher's stone, thieves' tools,
-- the shaman's four totems, soul shards, the jeweler's kit and grinder; fishing poles are matched by their class
-- (weapon, sub class 20) and these IDs
F.TOOLS = { [2901] = true, [7005] = true, [12709] = true, [19901] = true, [5956] = true, [6219] = true,
  [10498] = true, [6218] = true, [6339] = true, [11130] = true, [11145] = true, [16207] = true, [22461] = true,
  [22462] = true, [22463] = true, [4471] = true, [9149] = true, [5060] = true, [5175] = true, [5176] = true,
  [5177] = true, [5178] = true, [6265] = true, [20815] = true, [20824] = true, [6256] = true, [6365] = true,
  [6366] = true, [6367] = true, [12225] = true, [19022] = true, [19970] = true }
-- bags, reagents (spell reagents: class 5, and class 15 sub class 1), ammo, quivers, quest items, keys
F.NEVER_CLASSES = { [1] = true, [5] = true, [6] = true, [11] = true, [12] = true, [13] = true }

F.state = { full = false }

local function Readable(value)
  return B.Readable(value)
end

local function Num(value)
  if type(value) == "number" and Readable(value) then
    return value
  end
  return nil
end

local function Yes(value)
  return Readable(value) and value == true
end

local function Theme()
  return ns.Theme()
end

-- Item values ------------------------------------------------------------------------------------------------

-- One item's worth (copper), its vendor price, class, sub class and crafting reagent flag; nil when the game
-- hasn't loaded the item yet (asked for then).
function F.ItemValue(link, bound)
  if type(link) ~= "string" or not Readable(link) then
    return nil
  end
  local get = C_Item and C_Item.GetItemInfo
  local info = get and { pcall(get, link) }
  if not info or not info[1] or info[2] == nil then
    local id = B.ItemID(link)
    if id and C_Item and C_Item.RequestLoadItemDataByID then
      pcall(C_Item.RequestLoadItemDataByID, id)
    end
    return nil
  end
  local sell = Num(info[12]) or 0
  local classID, subClassID, reagent = Num(info[13]), Num(info[14]), Yes(info[18])
  local unit = sell
  if not bound then
    local auction = ns.auction
    if auction and type(auction.GetPrice) == "function" then
      local ok, price = pcall(auction.GetPrice, link)
      if ok and Num(price) and price > unit then
        unit = price
      end
    end
  end
  return unit, sell, classID, subClassID, reagent
end

-- What may never be deleted, read once per scan: the hearthstone the game knows, items the Buffs module tracks or
-- restocks, the reagents of this character's recipes (nil: no recipes known, so every crafting reagent is kept).
function F.Context()
  local ctx = { keep = {} }
  if C_Container and C_Container.PlayerHasHearthstone then
    local ok, id = pcall(C_Container.PlayerHasHearthstone)
    ctx.hearth = ok and Num(id) or nil
  end
  local buffs = ns.buffs
  if buffs and buffs.db and type(buffs.RestockWanted) == "function" then
    local ok, wanted = pcall(buffs.RestockWanted)
    if ok and type(wanted) == "table" then
      for id in pairs(wanted) do
        ctx.keep[id] = true
      end
    end
  end
  local pdb = ns.db and ns.db.professions
  local me = pdb and type(pdb.characters) == "table" and pdb.characters[ns.CharacterKey()]
  if me and type(me.recipes) == "table" and next(me.recipes) then
    local set = {}
    local function Add(value)
      if type(value) == "number" then
        set[value] = true
      elseif type(value) == "table" and type(value.itemID) == "number" then
        set[value.itemID] = true
      end
    end
    for _, list in pairs(me.recipes) do
      for _, record in ipairs(type(list) == "table" and list or {}) do
        for _, reagent in ipairs(record.reagents or {}) do
          Add(reagent)
          for _, other in ipairs(type(reagent.alternatives) == "table" and reagent.alternatives or {}) do
            Add(other)
          end
        end
      end
    end
    ctx.reagents = set
  end
  return ctx
end

-- A slot as a delete candidate ({ bag, slot, link, itemID, count, quality, unit, value, combineKey, icon }), or nil
-- when it must be kept.
function F.Consider(info, bag, slot, ctx)
  if type(info) ~= "table" or not Readable(info.hyperlink) or type(info.hyperlink) ~= "string" then
    return nil
  end
  local id = Num(info.itemID) or B.ItemID(info.hyperlink)
  if not id or Yes(info.isLocked) or Yes(info.hasNoValue) then
    return nil
  end
  if F.HEARTHSTONES[id] or F.TOOLS[id] or id == ctx.hearth or ctx.keep[id] then
    return nil
  end
  local quality = Num(info.quality)
  if quality and quality >= 4 then
    return nil
  end
  if C_Container.GetContainerItemQuestInfo then
    local ok, quest = pcall(C_Container.GetContainerItemQuestInfo, bag, slot)
    if not ok or (type(quest) == "table" and (Yes(quest.isQuestItem) or Num(quest.questID))) then
      return nil
    end
  end
  if C_Container.GetContainerItemEquipmentSetInfo then
    local ok, inSet = pcall(C_Container.GetContainerItemEquipmentSetInfo, bag, slot)
    if not ok or Yes(inSet) then
      return nil
    end
  end
  local bound = Yes(info.isBound)
  local unit, sell, classID, subClassID, reagent = F.ItemValue(info.hyperlink, bound)
  if not unit or not sell or sell <= 0 or not classID then
    return nil -- unknown yet, or unsellable
  end
  if F.NEVER_CLASSES[classID] or (classID == 2 and subClassID == 20) or (classID == 15 and subClassID == 1) then
    return nil
  end
  if bound and classID ~= 2 and classID ~= 4 then
    return nil
  end
  if reagent and (ctx.reagents == nil or ctx.reagents[id]) then
    return nil
  end
  local count = Num(info.stackCount) or 1
  return { bag = bag, slot = slot, link = info.hyperlink, itemID = id, count = count, quality = quality,
    unit = unit, value = unit * count, combineKey = B.CombineKey(info.hyperlink), icon = Num(info.iconFileID) }
end

local function Cheaper(a, b)
  if a.value ~= b.value then
    return a.value < b.value
  end
  if (a.quality or 1) ~= (b.quality or 1) then
    return (a.quality or 1) < (b.quality or 1)
  end
  if a.count ~= b.count then
    return a.count < b.count
  end
  if a.bag ~= b.bag then
    return a.bag < b.bag
  end
  return a.slot < b.slot
end

-- Your ordinary bags (backpack and bags 1-4 that hold anything): special bags (quivers, soul bags, herb bags)
-- and the reagent bag are left out. Second return: their free slots (the game's GetContainerNumFreeSlots; the
-- slots are read one by one only on a client without it).
function F.Bags()
  local list, free = {}, 0
  local first = (Enum and Enum.BagIndex and Enum.BagIndex.Backpack) or 0
  for bag = first, first + (NUM_BAG_SLOTS or 4) do
    local family, open = 0, nil
    if C_Container.GetContainerNumFreeSlots then
      local ok, count, kind = pcall(C_Container.GetContainerNumFreeSlots, bag)
      family = ok and Num(kind) or 0
      open = ok and Num(count) or nil
    end
    if family == 0 then
      list[#list + 1] = bag
      if open == nil then
        open = 0
        for slot = 1, Num(C_Container.GetContainerNumSlots(bag)) or 0 do
          if not C_Container.GetContainerItemInfo(bag, slot) then
            open = open + 1
          end
        end
      end
      free = free + open
    end
  end
  return list, free
end

-- Free slots in your ordinary bags.
function F.FreeSlots()
  local _, free = F.Bags()
  return free
end

-- The least valuable item you could part with, or nil.
function F.Scan()
  local ctx = F.Context()
  local best
  for _, bag in ipairs(F.Bags()) do
    for slot = 1, Num(C_Container.GetContainerNumSlots(bag)) or 0 do
      local info = C_Container.GetContainerItemInfo(bag, slot)
      local candidate = info and F.Consider(info, bag, slot, ctx)
      if candidate and (not best or Cheaper(candidate, best)) then
        best = candidate
      end
    end
  end
  return best
end

-- The game's "Inventory is full" (by its error name, any client language).
function F.IsInventoryFull(errorType, message)
  if type(GetGameMessageInfo) == "function" and Num(errorType) then
    local ok, name = pcall(GetGameMessageInfo, errorType)
    if ok and type(name) == "string" and Readable(name) then
      return name == "ERR_INV_FULL"
    end
  end
  return type(ERR_INV_FULL) == "string" and type(message) == "string" and Readable(message) and message == ERR_INV_FULL
end

function F.IsFull()
  local db = B.db
  if not (db and db.fullBags) then
    return false
  end
  if F.FreeSlots() > 0 then
    F.errorAt = nil -- a slot came free (a delete, a sale): the game's error is over
    return false
  end
  return true
end

local function Same(a, b)
  if a == nil or b == nil then
    return a == b
  end
  return a.bag == b.bag and a.slot == b.slot and a.link == b.link and a.count == b.count and a.value == b.value
end

-- Reads the bags again; marks, strips and loot coins follow.
function F.Update()
  F.queued = false
  local before = F.state
  local full = F.IsFull()
  local candidate = full and F.Scan() or nil
  F.state = { full = full, candidate = candidate }
  if before.full ~= full or not Same(before.candidate, candidate) then
    if B.RefillShown then
      B.RefillShown()
    end
  end
  F.UpdateStrips()
  F.MarkLoot()
  return candidate
end

function F.Request()
  if F.queued then
    return
  end
  F.queued = true
  C_Timer.After(0.1, F.Update)
end

-- The bag window's mark --------------------------------------------------------------------------------------

local function MakeMark(button)
  local mark = CreateFrame("Frame", nil, button)
  mark:SetFrameLevel(button:GetFrameLevel() + 4)
  mark:SetAllPoints()
  local bad = Theme().bad or { 1, 0.3, 0.3 }
  mark.lines = {}
  for index, spec in ipairs({ { "TOPLEFT", "TOPRIGHT", true }, { "BOTTOMLEFT", "BOTTOMRIGHT", true },
    { "TOPLEFT", "BOTTOMLEFT", false }, { "TOPRIGHT", "BOTTOMRIGHT", false } }) do
    local line = mark:CreateTexture(nil, "OVERLAY")
    line:SetPoint(spec[1])
    line:SetPoint(spec[2])
    if spec[3] then
      line:SetHeight(2)
    else
      line:SetWidth(2)
    end
    line:SetColorTexture(bad[1], bad[2], bad[3], 0.95)
    mark.lines[index] = line
  end
  mark.cross = mark:CreateTexture(nil, "OVERLAY")
  mark.cross:SetTexture("Interface\\Buttons\\UI-GroupLoot-Pass-Up")
  mark.cross:SetPoint("TOP", mark, "TOP", 0, -1)
  button.codexDeleteMark = mark
  return mark
end

-- From FillLive: marks the candidate's button (a combined button when it stands for the candidate's stacks).
function F.MarkButton(button, bagID, slot, info)
  local candidate = F.state.full and F.state.candidate
  local on = false
  if candidate and info and bagID ~= nil and B.IsCarried(bagID) then
    on = (bagID == candidate.bag and slot == candidate.slot)
      or (button.codexCombineKey ~= nil and button.codexCombineKey == candidate.combineKey)
  end
  button.codexDeleteCandidate = on or nil
  local mark = button.codexDeleteMark
  if not on then
    if mark then
      mark:Hide()
    end
    return false
  end
  mark = mark or MakeMark(button)
  local size = math.max(12, math.floor((button:GetWidth() or 40) * 0.4 + 0.5))
  mark.cross:SetSize(size, size)
  mark:Show()
  return true
end

-- Its tooltip lines (the button's OnEnter).
function F.Tooltip(button)
  local candidate = F.state.candidate
  if not (button.codexDeleteCandidate and candidate and GameTooltip:IsOwned(button)) then
    return
  end
  local bad = Theme().bad or { 1, 0.3, 0.3 }
  GameTooltip:AddLine(L["Your bags are full: this is your least valuable item."], bad[1], bad[2], bad[3], true)
  if button.codexStacks and button.codexStacks > 1 then
    -- a combined button: the candidate is one of its stacks
    GameTooltip:AddLine(L["One stack (x%d) is worth about %s. Delete it with the button under the bag window."]
      :format(candidate.count, ns.Money(candidate.value)), 0.8, 0.8, 0.8, true)
  else
    GameTooltip:AddLine(L["Worth about %s. Delete it with the button under the bag window."]:format(ns.Money(candidate.value)),
      0.8, 0.8, 0.8, true)
  end
  GameTooltip:Show()
end

-- Loot window coins ------------------------------------------------------------------------------------------
-- Forever's LootFrame (Mainline LootFrame.lua): a ScrollBox of LootFrameItemElementTemplate elements with .Item (an
-- ItemButton) and GetSlotIndex(). The coin is a frame of ours on the item button, kept in a weak table (nothing
-- written on Blizzard's frames); elements are re-initialised as they scroll (hook on LootFrameItemElementMixin:Init).

local coins = setmetatable({}, { __mode = "k" })
F.coins = coins

-- Is the loot in this slot worth more than `value`?
function F.LootWorthMore(slot, value)
  local kinds = Enum and Enum.LootSlotType
  if kinds and type(GetLootSlotType) == "function" then
    local ok, kind = pcall(GetLootSlotType, slot)
    if not ok or kind ~= kinds.Item then
      return false
    end
  end
  local ok, link = pcall(GetLootSlotLink, slot)
  if not ok or type(link) ~= "string" or not Readable(link) then
    return false
  end
  local okInfo, _, _, quantity, _, _, _, isQuestItem = pcall(GetLootSlotInfo, slot)
  if not okInfo or Yes(isQuestItem) then
    return false
  end
  local unit = F.ItemValue(link, false)
  return unit ~= nil and unit * (Num(quantity) or 1) > value
end

function F.MarkLootElement(element)
  local item = type(element) == "table" and rawget(element, "Item")
  if type(item) ~= "table" then
    return
  end
  local candidate = F.state.full and F.state.candidate
  local on = false
  if candidate and type(element.GetSlotIndex) == "function" then
    local ok, slot = pcall(element.GetSlotIndex, element)
    on = ok and Num(slot) ~= nil and F.LootWorthMore(slot, candidate.value) or false
  end
  local coin = coins[item]
  if on and not coin then
    coin = CreateFrame("Frame", nil, item)
    coin:SetFrameLevel((item:GetFrameLevel() or 1) + 5)
    coin:SetSize(16, 16)
    coin:SetPoint("TOPLEFT", item, "TOPLEFT", -4, 4)
    coin.icon = coin:CreateTexture(nil, "OVERLAY")
    coin.icon:SetAllPoints()
    coin.icon:SetTexture("Interface\\MoneyFrame\\UI-GoldIcon")
    coins[item] = coin
  end
  if coin then
    coin:SetShown(on)
  end
end

function F.MarkLoot()
  local loot = rawget(_G, "LootFrame")
  local box = type(loot) == "table" and rawget(loot, "ScrollBox")
  if type(box) == "table" and type(box.ForEachFrame) == "function" then
    pcall(box.ForEachFrame, box, F.MarkLootElement)
  end
end

-- Strips: the candidate and a Delete button --------------------------------------------------------------------

local function StripText(candidate)
  local link = candidate.link .. (candidate.count > 1 and (" x" .. candidate.count) or "")
  return L["Least valuable: %s (%s)"]:format(link, ns.Money(candidate.value))
end

function F.NewStrip(name, parent)
  local strip = CreateFrame("Frame", name, parent)
  strip:SetHeight(34)
  strip:EnableMouse(true)
  UI.Panel(strip, { cornerSize = 10 })
  strip.icon = strip:CreateTexture(nil, "ARTWORK")
  strip.icon:SetSize(22, 22)
  strip.icon:SetPoint("LEFT", 8, 0)
  strip.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  strip.delete = UI.Button(strip, 70, 22, L["Delete"])
  strip.delete:SetPoint("RIGHT", -8, 0)
  strip.delete:SetScript("OnClick", function()
    F.Confirm(F.state.candidate)
  end)
  strip.text = UI.Text(strip, "body", 12, "text")
  strip.text:SetPoint("LEFT", strip.icon, "RIGHT", 8, 0)
  strip.text:SetPoint("RIGHT", strip.delete, "LEFT", -8, 0)
  strip.text:SetWordWrap(false)
  strip:SetScript("OnEnter", function(self)
    local candidate = F.state.candidate
    if candidate then
      GameTooltip:SetOwner(self, "ANCHOR_TOP")
      GameTooltip:SetHyperlink(candidate.link)
      GameTooltip:Show()
    end
  end)
  strip:SetScript("OnLeave", GameTooltip_Hide)
  strip:Hide()
  if ns.T and ns.T.Gamepad then
    ns.T.Gamepad(strip, "side")
  end
  return strip
end

local function Fill(strip, candidate)
  strip.icon:SetTexture(candidate.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
  strip.text:SetText(StripText(candidate))
end

function F.UpdateStrips()
  local candidate = F.state.full and F.state.candidate
  local win = B.Window and B.Window()
  if win then
    if not F.bagStrip and candidate then
      F.bagStrip = F.NewStrip("CodexBagsFullStrip", win)
      F.bagStrip:SetPoint("TOPLEFT", win, "BOTTOMLEFT", 0, -2)
      F.bagStrip:SetPoint("TOPRIGHT", win, "BOTTOMRIGHT", 0, -2)
    end
    if F.bagStrip then
      local live = B.view and not B.view.key and not B.view.bank
      local show = candidate and live and true or false
      if show then
        Fill(F.bagStrip, candidate)
      end
      F.bagStrip:SetShown(show)
    end
  end
  local loot = rawget(_G, "LootFrame")
  if type(loot) == "table" and loot.IsShown then
    if not F.lootStrip and candidate then
      F.lootStrip = F.NewStrip("CodexLootFullStrip", loot)
      F.lootStrip:SetPoint("TOPLEFT", loot, "BOTTOMLEFT", 0, -2)
      F.lootStrip:SetPoint("TOPRIGHT", loot, "BOTTOMRIGHT", 0, -2)
    end
    if F.lootStrip then
      if candidate then
        Fill(F.lootStrip, candidate)
      end
      F.lootStrip:SetShown(candidate and true or false)
    end
  end
end

-- The confirm window and the delete ----------------------------------------------------------------------------

local confirm

local function BuildConfirm()
  confirm = CreateFrame("Frame", "CodexBagsDeleteConfirm", UIParent)
  confirm:SetSize(360, 150)
  confirm:SetPoint("CENTER", UIParent, "CENTER", 0, 120)
  confirm:SetFrameStrata("DIALOG")
  confirm:SetToplevel(true)
  confirm:EnableMouse(true)
  UI.Panel(confirm)
  confirm.title = UI.Text(confirm, "head", 14, "titleText")
  confirm.title:SetPoint("TOPLEFT", 16, -14)
  confirm.title:SetPoint("RIGHT", -16, 0)
  confirm.title:SetText(L["Delete this item?"])
  confirm.icon = confirm:CreateTexture(nil, "ARTWORK")
  confirm.icon:SetSize(32, 32)
  confirm.icon:SetPoint("TOPLEFT", confirm.title, "BOTTOMLEFT", 0, -10)
  confirm.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  confirm.item = UI.Text(confirm, "body", 13, "text")
  confirm.item:SetPoint("TOPLEFT", confirm.icon, "TOPRIGHT", 10, 0)
  confirm.item:SetPoint("RIGHT", -16, 0)
  confirm.item:SetWordWrap(false)
  confirm.worth = UI.Text(confirm, "body", 12, "muted")
  confirm.worth:SetPoint("TOPLEFT", confirm.item, "BOTTOMLEFT", 0, -4)
  confirm.worth:SetPoint("RIGHT", -16, 0)
  confirm.yes = UI.Button(confirm, 130, 24, L["Delete"])
  confirm.yes:SetPoint("BOTTOMRIGHT", confirm, "BOTTOM", -6, 14)
  confirm.no = UI.Button(confirm, 130, 24, L["Cancel"])
  confirm.no:SetPoint("BOTTOMLEFT", confirm, "BOTTOM", 6, 14)
  confirm.no:SetScript("OnClick", function()
    confirm:Hide()
  end)
  confirm.yes:SetScript("OnClick", function()
    local target = confirm.target
    confirm:Hide()
    F.DeleteNow(target) -- in the click: a hardware event
  end)
  table.insert(UISpecialFrames, "CodexBagsDeleteConfirm")
  confirm:SetScript("OnHide", function(self)
    self.target = nil
  end)
  confirm:Hide()
  ns.Scalable(confirm, "bagsDelete", { gamepad = "popup" })
end

-- A spell waiting for its target (Disenchant, an enchanting scroll, a poison, a sharpening stone) would take the
-- item PickupContainerItem touches: say so and do nothing.
function F.Targeting()
  if type(SpellIsTargeting) == "function" then
    local ok, on = pcall(SpellIsTargeting)
    if ok and Yes(on) then
      ns.Say(L["Finish or cancel the spell you are casting first."])
      return true
    end
  end
  return false
end

-- Asks before deleting the candidate (a copy: the bags may change meanwhile, DeleteNow checks the slot again).
function F.Confirm(candidate)
  if not candidate or F.Targeting() then
    return nil
  end
  if not confirm then
    BuildConfirm()
  end
  local target = {}
  for key, value in pairs(candidate) do
    target[key] = value
  end
  confirm.target = target
  confirm.icon:SetTexture(target.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
  confirm.item:SetText(target.link .. (target.count > 1 and (" x" .. target.count) or ""))
  confirm.worth:SetText(L["Worth about %s. This can't be undone."]:format(ns.Money(target.value)))
  confirm:Show()
  return confirm
end

local function Cursor()
  if type(GetCursorInfo) ~= "function" then
    return nil
  end
  local kind, id = GetCursorInfo()
  return Readable(kind) and kind or nil, Num(id)
end

-- Deletes the slot's stack if it still holds what the player confirmed. Only from the Delete click.
function F.DeleteNow(target)
  if not target or F.Targeting() then
    return false
  end
  if Cursor() then
    ns.Say(L["Put down what you are holding first."])
    return false
  end
  local info = C_Container.GetContainerItemInfo(target.bag, target.slot)
  if not info or not Readable(info.hyperlink) or info.hyperlink ~= target.link
    or (Num(info.stackCount) or 1) ~= target.count then
    ns.Say(L["That item moved or changed, so nothing was deleted."])
    F.Request()
    return false
  end
  C_Container.PickupContainerItem(target.bag, target.slot)
  local kind, id = Cursor()
  if kind ~= "item" or id ~= target.itemID then
    if kind and ClearCursor then
      ClearCursor()
    end
    ns.Say(L["That item moved or changed, so nothing was deleted."])
    F.Request()
    return false
  end
  DeleteCursorItem()
  -- what happened shows in the slot a moment later
  C_Timer.After(0.3, function()
    F.CheckDeleted(target)
  end)
  return true
end

-- After a delete: the slot still holding the same stack = the game refused (the item goes back to it when it is
-- still on the cursor); else it is gone.
function F.CheckDeleted(target)
  local info = C_Container.GetContainerItemInfo(target.bag, target.slot)
  local still = info and Readable(info.hyperlink) and info.hyperlink == target.link
    and (Num(info.stackCount) or 1) == target.count
  if still then
    local _, id = Cursor()
    if id == target.itemID and ClearCursor then
      ClearCursor()
    end
    ns.Say(L["The game didn't delete it."])
  else
    F.errorAt = nil
    ns.Say(L["Deleted %s."]:format(target.link .. (target.count > 1 and (" x" .. target.count) or "")))
  end
  F.Request()
  return not still
end

-- Start-up -----------------------------------------------------------------------------------------------------

local EVENTS = { "BAG_UPDATE_DELAYED", "UI_ERROR_MESSAGE", "LOOT_OPENED", "LOOT_CLOSED", "LOOT_SLOT_CLEARED",
  "LOOT_SLOT_CHANGED", "PLAYER_ENTERING_WORLD" }

local function OnEvent(_, event, ...)
  if not (B.db and B.db.fullBags) then
    if F.state.full then
      F.Update() -- switched off: marks go
    end
    return
  end
  if event == "UI_ERROR_MESSAGE" then
    if F.IsInventoryFull(...) then
      F.errorAt = GetTime()
      F.Request()
    end
  else
    F.Request()
  end
end

function F.Enable()
  if F.frame then
    return
  end
  F.frame = CreateFrame("Frame")
  for _, event in ipairs(EVENTS) do
    pcall(F.frame.RegisterEvent, F.frame, event)
  end
  F.frame:SetScript("OnEvent", OnEvent)
  local mixin = rawget(_G, "LootFrameItemElementMixin")
  if type(mixin) == "table" and type(mixin.Init) == "function" then
    hooksecurefunc(mixin, "Init", F.MarkLootElement)
  end
end

-- The option changed (Page.lua).
function F.SetOn()
  F.errorAt = nil
  F.Update()
end
