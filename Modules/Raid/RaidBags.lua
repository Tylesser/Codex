local addonName, ns = ...
local L = ns.L

-- Bag check per raid (2026-12-10; shared byte for byte with Codex's Modules/Raid): the items you want to carry into
-- each raid and how many (fire protection potions for Onyxia's Lair to start with), counted in your bags. The window's
-- Bags tab lists them with what you have; at the raid's door one chat line names what you are short of.
--
-- data.bags[map] = { { item = itemID, want = n } ... }; a raid without its own list gets C.BAG_DEFAULTS[map] the
-- first time (Greater Fire Protection Potion 13457, Fire Protection Potion 6049: item IDs from the game's item table
-- on wago.tools; names and icons come from the game).

local C = ns.raid
local Num, Str, Ask = C.Num, C.Str, C.Ask

C.BAG_DEFAULTS = {
  [249] = { { item = 13457, want = 3 } },
}
C.MAX_WANT = 200

function C.BagList(map)
  local data = C.Data()
  data.bags = type(data.bags) == "table" and data.bags or {}
  if type(data.bags[map]) ~= "table" then
    data.bags[map] = {}
    for _, entry in ipairs(C.BAG_DEFAULTS[map] or {}) do
      data.bags[map][#data.bags[map] + 1] = { item = entry.item, want = entry.want }
    end
  end
  return data.bags[map]
end

-- How many of an item are in your bags.
function C.CountItem(itemID)
  local count = Num(Ask(C_Item and C_Item.GetItemCount or GetItemCount, itemID))
  return count or 0
end

-- The item's name and icon from the game (asked for once while the client hasn't loaded it).
function C.ItemName(itemID)
  local name = C_Item and Str(Ask(C_Item.GetItemNameByID, itemID)) or Str(Ask(GetItemInfo, itemID))
  if not name and C_Item and C_Item.RequestLoadItemDataByID then
    Ask(C_Item.RequestLoadItemDataByID, itemID)
  end
  return name or ("#" .. itemID)
end

function C.ItemIcon(itemID)
  local icon = C_Item and Ask(C_Item.GetItemIconByID, itemID)
  return Num(icon) or Str(icon)
end

-- The item ID in a link or a typed number.
function C.ItemFromText(text)
  text = tostring(text or "")
  return tonumber(text:match("item:(%d+)") or text:match("^%s*(%d+)%s*$"))
end

-- Adds (or changes) an item on a raid's list. Returns the entry.
function C.SetBagItem(map, itemID, want)
  itemID = tonumber(itemID)
  if not itemID then
    return nil
  end
  want = math.max(1, math.min(C.MAX_WANT, math.floor(tonumber(want) or 1)))
  local list = C.BagList(map)
  for _, entry in ipairs(list) do
    if entry.item == itemID then
      entry.want = want
      return entry
    end
  end
  list[#list + 1] = { item = itemID, want = want }
  return list[#list]
end

function C.RemoveBagItem(map, itemID)
  local list = C.BagList(map)
  for index = #list, 1, -1 do
    if list[index].item == itemID then
      table.remove(list, index)
    end
  end
end

-- What you are short of for a raid: { { item, have, want } ... }.
function C.BagShort(map)
  local short = {}
  for _, entry in ipairs(C.BagList(map)) do
    local have = C.CountItem(entry.item)
    if have < entry.want then
      short[#short + 1] = { item = entry.item, have = have, want = entry.want }
    end
  end
  return short
end

-- The door's line (Raid.lua CheckDoor), or nil when nothing is short.
function C.BagDoorLine(map)
  local short = C.BagShort(map)
  if #short == 0 then
    return nil
  end
  local parts = {}
  for _, entry in ipairs(short) do
    parts[#parts + 1] = L["%s %d of %d"]:format(C.ItemName(entry.item), entry.have, entry.want)
  end
  return L["Short in your bags: %s."]:format(table.concat(parts, ", "))
end

-- The rows for the window's Bags tab: per raid its items, have / want; a click on an item row takes 1 off what you
-- want (right-click adds 1, Shift-click removes the item), the raid's row adds the item on your cursor or in the box.
function C.BagSpecs(specs, Heading)
  Heading(specs, L["Bags"], L["have / want"])
  for _, raid in ipairs(C.RAIDS) do
    specs[#specs + 1] = { text = C.RaidName(raid), color = "bright", gap = 4,
      cells = { { L["add the item on your cursor"], "muted" } },
      click = function()
        local kind, itemID = Ask(GetCursorInfo)
        if kind == "item" and Num(itemID) then
          C.SetBagItem(raid.map, itemID, 1)
          Ask(ClearCursor)
          C.RefreshWindow()
        else
          C.Say(L["Pick up an item from your bags, then click the raid's row."])
        end
      end,
      tip = { C.RaidName(raid), L["Pick up an item, then click here to add it to this raid's list."] } }
    for _, entry in ipairs(C.BagList(raid.map)) do
      local have = C.CountItem(entry.item)
      specs[#specs + 1] = {
        text = C.ItemName(entry.item), indent = 14, icon = C.ItemIcon(entry.item),
        cells = { { ("%d / %d"):format(have, entry.want), have >= entry.want and "good" or "warn" } },
        click = function(button)
          if Ask(IsShiftKeyDown) == true then
            C.RemoveBagItem(raid.map, entry.item)
          elseif button == "RightButton" then
            entry.want = math.min(C.MAX_WANT, entry.want + 1)
          else
            entry.want = math.max(1, entry.want - 1)
          end
          C.RefreshWindow()
        end,
        tip = { C.ItemName(entry.item), L["Click: want 1 less. Right-click: 1 more. Shift-click: take it off the list."] },
      }
    end
  end
end
