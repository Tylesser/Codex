local _, root = ...
-- Buff Tracker's ns, or Codex's codex.buffs (its `codex` field is Codex's ns): this file is the same in both
local inCodex = type(root.buffs) == "table" and root.buffs.codex == root
local ns = inCodex and root.buffs or root
local L = root.L

-- Restock at vendors (2026-12-03, the user's request): when a merchant opens (MERCHANT_SHOW) and sells something
-- your tracking uses, the host shows a small panel beside the merchant window (a frame of ours anchored to
-- MerchantFrame, nothing of Blizzard's changed): each item, how many you carry, the target and a Buy button.
-- Items: a tracked entry's item (attached, or the bag item it uses), the reagents of the party buffs you cast
-- (Party.lua ns.GROUP_BUFFS / ns.BLESSINGS: families that are on and spells you know), and the battleground
-- supplies of Items.lua (ns.ITEM_RULES kind "stock"). Target per item `db.restockTargets[itemID]`, default
-- ns.RESTOCK_REAGENT for reagents and ns.RESTOCK_OTHER for the rest. Option `restock` (default on).
--
-- Buying (forever Blizzard_UIPanels_Game MerchantFrame.lua): `BuyMerchantItem(index, quantity)` with quantity in
-- items, at most GetMerchantItemMaxStack(index) per call, as Blizzard's stack split does; `C_MerchantFrame.
-- GetItemInfo(index).price` is the price of one lot of `stackCount` items. Only from the Buy button's click (a
-- hardware event), never by itself; items that cost other items or currencies (`hasExtendedCost`) are left out
-- (Blizzard asks for a confirmation there). Whole lots only, as many as the money and the vendor's stock allow.

ns.RESTOCK_CHOICES = { 1, 5, 10, 20, 40, 60, 100, 200 }
ns.RESTOCK_REAGENT = 20
ns.RESTOCK_OTHER = 5

local function IsSecret(value)
  return issecretvalue and issecretvalue(value) or false
end

local function Number(value)
  if type(value) == "number" and not IsSecret(value) then
    return value
  end
end

local function Count(id)
  return ns.ItemCount and ns.ItemCount(id) or 0
end

-- itemID -> "reagent" | "item" | "stock": what the tracking uses.
function ns.RestockWanted()
  local wanted = {}
  for _, entry in ipairs(ns.db.tracked) do
    local id = entry.item or (ns.ItemFor and ns.ItemFor(entry))
    if type(id) == "number" then
      wanted[id] = entry.kind == "stock" and "stock" or "item"
    end
  end
  if ns.db.party then
    for _, families in ipairs({ ns.GROUP_BUFFS or {}, ns.BLESSINGS or {} }) do
      for _, family in ipairs(families) do
        if ns.FamilyEnabled(family) then
          for _, spell in ipairs(family.spells) do
            if spell.reagents and ns.KnowsSpell(spell.name) then
              for _, id in ipairs(spell.reagents) do
                wanted[id] = "reagent"
              end
            end
          end
        end
      end
    end
  end
  for id, rule in pairs(ns.ITEM_RULES or {}) do
    if rule.kind == "stock" and not wanted[id] then
      wanted[id] = "stock"
    end
  end
  return wanted
end

function ns.RestockTarget(id, kind)
  local targets = ns.db.restockTargets
  local target = type(targets) == "table" and targets[id]
  if type(target) == "number" and target > 0 then
    return target
  end
  return kind == "reagent" and ns.RESTOCK_REAGENT or ns.RESTOCK_OTHER
end

-- Sets an item's target (nil: back to the default).
function ns.SetRestockTarget(id, target)
  ns.db.restockTargets = ns.db.restockTargets or {}
  ns.db.restockTargets[id] = target
  if not next(ns.db.restockTargets) then
    ns.db.restockTargets = nil
  end
end

-- The next (step 1) or previous (step -1) target in ns.RESTOCK_CHOICES.
function ns.StepRestockTarget(id, kind, step)
  local current = ns.RestockTarget(id, kind)
  local choices = ns.RESTOCK_CHOICES
  local pick
  if step > 0 then
    for _, value in ipairs(choices) do
      if value > current then
        pick = value
        break
      end
    end
    pick = pick or choices[#choices]
  else
    for index = #choices, 1, -1 do
      if choices[index] < current then
        pick = choices[index]
        break
      end
    end
    pick = pick or choices[1]
  end
  ns.SetRestockTarget(id, pick)
  return pick
end

local function MerchantItemID(index)
  if GetMerchantItemID then
    local ok, id = pcall(GetMerchantItemID, index)
    if ok and Number(id) then
      return id
    end
  end
  if GetMerchantItemLink then
    local ok, link = pcall(GetMerchantItemLink, index)
    if ok and type(link) == "string" and not IsSecret(link) then
      return tonumber(link:match("item:(%d+)"))
    end
  end
end

local function MerchantInfo(index)
  if C_MerchantFrame and C_MerchantFrame.GetItemInfo then
    local ok, info = pcall(C_MerchantFrame.GetItemInfo, index)
    if ok and type(info) == "table" then
      return info
    end
  end
  if GetMerchantItemInfo then
    local ok, name, texture, price, stackCount, numAvailable, isPurchasable, _, extendedCost = pcall(GetMerchantItemInfo, index)
    if ok and name then
      return { name = name, texture = texture, price = price, stackCount = stackCount, numAvailable = numAvailable,
        isPurchasable = isPurchasable ~= false, hasExtendedCost = extendedCost and true or false }
    end
  end
end

local function MaxStack(index)
  if GetMerchantItemMaxStack then
    local ok, value = pcall(GetMerchantItemMaxStack, index)
    if ok and Number(value) and value > 0 then
      return value
    end
  end
  return 1
end

-- What the open merchant sells of the wanted items: { index, id, kind, name, icon, have, target, need, price (one
-- lot), stack (items per lot), maxStack (items per purchase), available (lots; nil = no limit) }, in the vendor's
-- order. Items that cost other items or currencies, can't be bought or are sold out are left out.
function ns.RestockRows()
  local rows = {}
  local count = GetMerchantNumItems and Number(select(2, pcall(GetMerchantNumItems))) or 0
  if count == 0 then
    return rows
  end
  local wanted = ns.RestockWanted()
  for index = 1, count do
    local id = MerchantItemID(index)
    local kind = id and wanted[id]
    local info = kind and MerchantInfo(index)
    if info and not info.hasExtendedCost and info.isPurchasable ~= false and info.numAvailable ~= 0 then
      local stack = math.max(1, Number(info.stackCount) or 1)
      local available = Number(info.numAvailable)
      local have = Count(id)
      local target = ns.RestockTarget(id, kind)
      rows[#rows + 1] = {
        index = index, id = id, kind = kind, name = info.name or (ns.ItemName and ns.ItemName(id)), icon = info.texture,
        have = have, target = target, need = math.max(0, target - have), price = Number(info.price) or 0,
        stack = stack, maxStack = MaxStack(index), available = (available and available > 0) and available or nil,
      }
    end
  end
  return rows
end

-- How many items a Buy click gets, and the purchases (items per BuyMerchantItem call). money: GetMoney().
function ns.RestockPlan(row, money)
  if row.need <= 0 then
    return 0, {}
  end
  local lots = math.ceil(row.need / row.stack)
  if row.available then
    lots = math.min(lots, row.available)
  end
  if row.price > 0 then
    lots = math.min(lots, math.floor((money or 0) / row.price))
  end
  local total = math.max(lots, 0) * row.stack
  local perPurchase = math.max(row.stack, math.floor(row.maxStack / row.stack) * row.stack)
  local plan, left = {}, total
  while left > 0 do
    local chunk = math.min(left, perPurchase)
    plan[#plan + 1] = chunk
    left = left - chunk
  end
  return total, plan
end

-- Buys for one row: only from a Buy button's click. Returns the items bought (0 = nothing).
function ns.RestockBuy(row)
  if not (row and BuyMerchantItem) or MerchantItemID(row.index) ~= row.id then
    return 0 -- (the vendor's list changed: the panel reads it again)
  end
  local money = GetMoney and Number(GetMoney()) or 0
  local total, plan = ns.RestockPlan(row, money)
  for _, quantity in ipairs(plan) do
    BuyMerchantItem(row.index, quantity)
  end
  return total
end

-- MERCHANT_SHOW / MERCHANT_CLOSED (Group.lua ns.GroupEvent).
function ns.RestockEvent(event)
  if event == "MERCHANT_SHOW" then
    ns.merchantOpen = true
    if ns.db.restock and ns.ShowRestock then
      ns.ShowRestock()
    end
  elseif event == "MERCHANT_CLOSED" then
    ns.merchantOpen = false
    if ns.HideRestock then
      ns.HideRestock()
    end
  end
end

-- "Buy 15" / "Have 20" text for a row's button.
function ns.RestockButtonText(row, money)
  if row.need <= 0 then
    return L["Enough"]
  end
  local total = ns.RestockPlan(row, money)
  if total <= 0 then
    return L["Can't buy"]
  end
  return L["Buy %d"]:format(total)
end
