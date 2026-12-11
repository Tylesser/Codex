local addonName, ns = ...
local L = ns.L

-- Professions module: Darkmoon decks (2026-12-11, ported with Profit Sort's Darkmoon.lua; Blizzard's hotfix of
-- 2026-12-09 made WoW Forever's Darkmoon Faire decks work). Per deck: what it sells for at the auction house
-- (Codex's own prices, after the cut) against its eight cards bought one by one, which cards you own and what the
-- missing ones cost, and the Darkmoon Card trinket the Faire gives for the deck. Only item IDs ship here; names,
-- icons and links come from the game. tools/data/README.md says where the IDs come from. Shown as the Darkmoon
-- tab after the material tabs (Window.lua); nothing here creates frames.

local P = ns.professions
local D = {}
P.Darkmoon = D

-- The deck, its eight cards (Ace to Eight; using the Ace with all eight makes the deck) and the trinket the
-- deck's quest at the Darkmoon Faire rewards.
D.DECKS = {
  { deck = 19228, trinket = 19288, cards = { 19227, 19230, 19231, 19232, 19233, 19234, 19235, 19236 } }, -- Beasts
  { deck = 19257, trinket = 19287, cards = { 19258, 19259, 19260, 19261, 19262, 19263, 19264, 19265 } }, -- Warlords
  { deck = 19267, trinket = 19289, cards = { 19268, 19269, 19270, 19271, 19272, 19273, 19274, 19275 } }, -- Elementals
  { deck = 19277, trinket = 19290, cards = { 19276, 19278, 19279, 19280, 19281, 19282, 19283, 19284 } }, -- Portals
}

-- The tab: a material "kind" of its own (Materials.byKey.darkmoon), named by L, not read from the item list.
D.KIND = { key = "darkmoon", darkmoon = true, label = L["Darkmoon"] }
P.Materials.byKey.darkmoon = D.KIND

local GetItemInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
local GetItemInfoInstant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
local RequestLoad = C_Item and C_Item.RequestLoadItemDataByID

-- An item's name, link, quality and icon from the game (asked for when not loaded yet).
local function Item(itemID)
  local name, link, quality, icon
  if GetItemInfo then
    local _
    name, link, quality, _, _, _, _, _, _, icon = GetItemInfo(itemID)
  end
  if not name and RequestLoad then
    RequestLoad(itemID) -- GET_ITEM_INFO_RECEIVED refreshes the list
  end
  if not icon and GetItemInfoInstant then
    icon = select(5, GetItemInfoInstant(itemID))
  end
  return name or P.ItemName(itemID) or ("item:" .. itemID), link, quality, icon
end

-- How many you have: bags + bank, and your other characters with "Count my other characters".
local function Owned(itemID)
  local count = P.OwnedCount(itemID)
  local alts
  if P.db.ownedAlts then
    local altCount, list = P.AltOwned(itemID)
    if altCount > 0 then
      count, alts = count + altCount, list
    end
  end
  return count, alts
end

-- One row per deck: { key, itemID (the deck), name, link, icon, quality, darkmoon = true, material = true,
-- auction (the deck's lowest buyout Codex saw), seen, value (after the cut), cards (the eight cards at AH prices;
-- nil without any price), cardsPartial (some cards unpriced), gain (value - cards, with every price known), have
-- (cards you own, 0-8), missing (what the cards you lack cost), missingCount, missingPartial, decks (decks you
-- own), deckAlts, owned (cards + decks, for Owned only), cardList ({ itemID, name, link, quality, auction, seen,
-- owned, alts }), trinket ({ itemID, name, link, quality, auction, value }) }.
function D.Entries()
  local list = {}
  local keep = P.Keep()
  for _, def in ipairs(D.DECKS) do
    local name, link, quality, icon = Item(def.deck)
    local auction, seen = P.AuctionPrice(def.deck)
    local cardList, cost, priced, have, missing, missingCount, missingPriced = {}, 0, 0, 0, 0, 0, 0
    for _, cardID in ipairs(def.cards) do
      local cardName, cardLink, cardQuality = Item(cardID)
      local price, cardSeen = P.AuctionPrice(cardID)
      local count, alts = Owned(cardID)
      if price then
        cost, priced = cost + price, priced + 1
      end
      if count > 0 then
        have = have + 1
      else
        missingCount = missingCount + 1
        if price then
          missing, missingPriced = missing + price, missingPriced + 1
        end
      end
      cardList[#cardList + 1] = { itemID = cardID, name = cardName, link = cardLink, quality = cardQuality,
        auction = price, seen = cardSeen, owned = count, alts = alts }
    end
    local value = auction and math.floor(auction * keep) or nil
    local decks, deckAlts = Owned(def.deck)
    local trinketName, trinketLink, trinketQuality = Item(def.trinket)
    local trinketPrice = P.AuctionPrice(def.trinket)
    list[#list + 1] = {
      key = "deck:" .. def.deck,
      itemID = def.deck,
      name = name,
      link = link,
      icon = icon,
      quality = quality,
      darkmoon = true,
      material = true,
      auction = auction,
      value = value,
      seen = seen,
      cards = priced > 0 and cost or nil,
      cardsPartial = priced > 0 and priced < #def.cards or nil,
      gain = value and priced == #def.cards and value - cost or nil,
      have = have,
      missing = missingCount > 0 and missingPriced > 0 and missing or (missingCount == 0 and 0 or nil),
      missingCount = missingCount,
      missingPartial = missingPriced < missingCount or nil,
      decks = decks,
      deckAlts = deckAlts,
      owned = have + decks,
      cardList = cardList,
      trinket = { itemID = def.trinket, name = trinketName, link = trinketLink, quality = trinketQuality,
        auction = trinketPrice, value = trinketPrice and math.floor(trinketPrice * keep) or nil },
    }
  end
  return list
end
