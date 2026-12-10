local addonName, ns = ...
local L = ns.L

-- Loot wish list (2026-12-10; shared byte for byte with Codex's Modules/Raid). Items you want from the raids:
-- added with Alt-click on an item link or in a bag (the window's Wish list tab says so), `/raidready want <link>`, or
-- the item on your cursor dropped on the tab's row. Their tooltips say "On your wish list"; when one comes up for a
-- roll (START_LOOT_ROLL) or lies in an open loot window (LOOT_OPENED), a chat line and the raid warning sound tell you.
-- Once you have the item (in bags or worn) it is marked "got". Under the list, the raids' loot (C.LOOT, generated
-- RaidLootData.lua from wowtbc.gg): a raid, then its bosses, then their items; a click on an item puts it on the
-- list or takes it off. A wish says which boss drops it.
--
-- data.wish[itemID] = { added = time, got = time or nil }. The tooltip line is a post call registered only once the
-- list has something on it (tests count post calls).
-- Forever facts: START_LOOT_ROLL (rollID, rollTime, lootHandle) in LootDocumentation; the item of a roll is
-- GetLootRollItemLink(rollID) (Blizzard's GroupLootFrame shows it with GameTooltip:SetLootRollItem); loot slots
-- GetLootSlotLink. Links are read only out of the event's call and never compared while secret.

local C = ns.raid
local Num, Str, Ask = C.Num, C.Str, C.Ask

function C.Wishes()
  local data = C.Data()
  data.wish = type(data.wish) == "table" and data.wish or {}
  return data.wish
end

local hooked = false
local function HookTooltip()
  if hooked or next(C.Wishes()) == nil then
    return
  end
  local processor = TooltipDataProcessor
  local kind = Enum and Enum.TooltipDataType and Enum.TooltipDataType.Item
  if not (processor and processor.AddTooltipPostCall and kind) then
    return
  end
  hooked = true
  processor.AddTooltipPostCall(kind, function(tooltip, data)
    local id = type(data) == "table" and Num(data.id)
    local wish = id and C.Wishes()[id]
    if wish and tooltip and tooltip.AddLine then
      local r, g, b = C.Color("accent")
      tooltip:AddLine(wish.got and L["On your wish list (got it)"] or L["On your wish list"], r, g, b)
    end
  end)
end
C.HookWishTooltip = HookTooltip

function C.AddWish(itemID)
  itemID = tonumber(itemID)
  if not itemID then
    return false
  end
  local wishes = C.Wishes()
  if not wishes[itemID] then
    wishes[itemID] = { added = C.Now() }
    C.Say(L["Added to your wish list: %s."]:format(C.ItemName(itemID)))
  end
  HookTooltip()
  C.CheckGot()
  return true
end

function C.RemoveWish(itemID)
  C.Wishes()[itemID] = nil
end

-- Marks the wishes you now own (bags, bank and worn: GetItemCount with the bank).
function C.CheckGot()
  for itemID, wish in pairs(C.Wishes()) do
    if not wish.got then
      local count = Num(Ask(C_Item and C_Item.GetItemCount or GetItemCount, itemID, true))
      if count and count > 0 then
        wish.got = C.Now()
      end
    end
  end
end

local function Alert(itemID, where)
  local wish = C.Wishes()[itemID]
  if not wish or wish.got then
    return false
  end
  C.Say(where == "roll" and L["On your wish list, up for a roll: %s!"]:format(C.ItemName(itemID))
    or L["On your wish list, in the loot: %s!"]:format(C.ItemName(itemID)))
  local sound = SOUNDKIT and SOUNDKIT.RAID_WARNING
  if sound then
    Ask(PlaySound, sound, "Master")
  end
  return true
end

-- START_LOOT_ROLL: returns whether it alerted (tests).
function C.OnLootRoll(rollID)
  local link = Str(Ask(GetLootRollItemLink, rollID))
  local itemID = link and C.ItemFromText(link)
  return itemID ~= nil and Alert(itemID, "roll")
end

-- LOOT_OPENED: each slot's item.
function C.OnLootOpened()
  local alerted = false
  for slot = 1, Num(Ask(GetNumLootItems)) or 0 do
    local link = Str(Ask(GetLootSlotLink, slot))
    local itemID = link and C.ItemFromText(link)
    if itemID and Alert(itemID, "loot") then
      alerted = true
    end
  end
  return alerted
end

-- Alt-click on an item link in chat or an item in your bags while the window shows: onto the wish list.
function C.HookWishClicks()
  if C.wishClicksHooked or not hooksecurefunc then
    return
  end
  C.wishClicksHooked = true
  if type(HandleModifiedItemClick) == "function" then
    hooksecurefunc("HandleModifiedItemClick", function(link)
      local window = C.Window and C.Window()
      if window and window:IsShown() and window.tab == "wish" and Ask(IsAltKeyDown) == true then
        local itemID = Str(link) and C.ItemFromText(link)
        if itemID then
          C.AddWish(itemID)
          C.RefreshWindow()
        end
      end
    end)
  end
end

-- Where an item drops: raid, boss name (from C.LOOT), or nil.
local sources
function C.LootSource(itemID)
  if not sources then
    sources = {}
    for map, bosses in pairs(C.LOOT or {}) do
      for _, boss in ipairs(bosses) do
        for _, id in ipairs(boss.items) do
          sources[id] = sources[id] or { map = map, boss = boss.name }
        end
      end
    end
  end
  local source = sources[itemID]
  if source then
    return C.RAID_BY_MAP[source.map], source.boss
  end
end

C.lootOpen = {} -- the loot browser's open raids and bosses ("m<map>", "m<map>:<index>"), for the session

local function DropText(itemID)
  local raid, boss = C.LootSource(itemID)
  if not raid then
    return nil
  end
  return boss == "Trash" and L["Trash in %s"]:format(C.RaidName(raid)) or L["%s, %s"]:format(boss, C.RaidName(raid))
end

-- The rows for the window's Wish list tab, newest first.
function C.WishSpecs(specs, Heading)
  Heading(specs, L["Wish list"])
  specs[#specs + 1] = { text = L["Alt-click an item (in chat or your bags) while this tab shows, or drop it here."], color = "muted",
    click = function()
      local kind, itemID = Ask(GetCursorInfo)
      if kind == "item" and Num(itemID) then
        C.AddWish(itemID)
        Ask(ClearCursor)
        C.RefreshWindow()
      end
    end }
  local ids = {}
  for itemID in pairs(C.Wishes()) do
    ids[#ids + 1] = itemID
  end
  table.sort(ids, function(a, b)
    local wa, wb = C.Wishes()[a], C.Wishes()[b]
    if (wa.got and true or false) ~= (wb.got and true or false) then
      return not wa.got
    end
    return (wa.added or 0) > (wb.added or 0)
  end)
  for _, itemID in ipairs(ids) do
    local wish = C.Wishes()[itemID]
    specs[#specs + 1] = {
      text = C.ItemName(itemID), icon = C.ItemIcon(itemID), indent = 4,
      cellWidth = 170,
      cells = { { DropText(itemID) or "", "muted" }, wish.got and { L["got it"], "good" } or { L["wanted"], "accent" } },
      click = function()
        if Ask(IsShiftKeyDown) == true then
          C.RemoveWish(itemID)
          C.RefreshWindow()
        end
      end,
      item = itemID,
    }
  end
  if #ids == 0 then
    specs[#specs + 1] = { text = L["Nothing on it yet."], color = "muted" }
  end
  specs[#specs + 1] = { text = L["Shift-click a wish to take it off the list."], color = "muted", gap = 2 }

  -- the raids' loot
  Heading(specs, L["Raid loot"], L["click an item to wish for it"])
  for _, raid in ipairs(C.RAIDS) do
    local raidKey = "m" .. raid.map
    local open = C.lootOpen[raidKey]
    specs[#specs + 1] = { text = (open and "- " or "+ ") .. C.RaidName(raid), color = "bright", gap = 2,
      click = function()
        C.lootOpen[raidKey] = not open or nil
        C.RefreshWindow()
      end }
    if open then
      for index, boss in ipairs(C.LOOT and C.LOOT[raid.map] or {}) do
        local bossKey = raidKey .. ":" .. index
        local bossOpen = C.lootOpen[bossKey]
        local name = boss.name == "Trash" and L["Trash"] or boss.name
        specs[#specs + 1] = { text = (bossOpen and "- " or "+ ") .. name, indent = 12,
          cells = { { #boss.items > 0 and L["%d items"]:format(#boss.items) or L["not known yet"], "muted" } },
          click = function()
            C.lootOpen[bossKey] = not bossOpen or nil
            C.RefreshWindow()
          end }
        if bossOpen then
          for _, itemID in ipairs(boss.items) do
            local wish = C.Wishes()[itemID]
            specs[#specs + 1] = { text = C.ItemName(itemID), icon = C.ItemIcon(itemID), indent = 24, item = itemID,
              cells = { wish and { L["on your list"], "accent" } or { "", "muted" } },
              click = function()
                if C.Wishes()[itemID] then
                  C.RemoveWish(itemID)
                else
                  C.AddWish(itemID)
                end
                C.RefreshWindow()
              end }
          end
        end
      end
    end
  end
end
