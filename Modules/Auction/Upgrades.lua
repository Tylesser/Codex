local addonName, ns = ...
local L = ns.L

-- Auction house module, part 2c: gear on sale that beats what you wear (2026-11-28), by the Stat Delta module's
-- upgrade score (the same comparisons as its tooltip: rings, trinkets and one-handers against each worn one, a
-- two-hander against both weapons). Taken from the prices Codex saved in the last two days (a full scan,
-- browsing, searching); each random suffix of an item ("of the Bear") counts on its own, as its stats come with
-- the suffix. The Codex panel beside the auction house shows them two ways (2026-12-20, after Cheap Upgrades):
-- "By slot", the best upgrade for each equipment slot or why there is none (none on sale, over your budget, needs
-- a higher level, better in your bags), and every upgrade, the biggest gain first. A budget (the most you'd pay
-- for one item) greys out what costs more; a second preset of your class (your other role) can be followed too,
-- its gain shown after a slash. A click searches the item in the game's auction house. Nothing is bought.

local A = ns.auction

local RECENT = 2 * 86400 -- prices older than this may be gone from the auction house
local BUDGET = 150 -- items looked at for the first time per refresh (each one reads a tooltip)

local asked = {} -- links already given to the score (their answer is cached there)
local askedGeneration -- S.choiceGeneration when `asked` was started: the score's caches cleared since = start again
local refreshQueued = false

-- The equipment slots of the "By slot" view, in the character window's order (shirt and tabard left out), with
-- the game's own slot names (global strings) and empty-slot icons (GetInventorySlotInfo).
A.UPGRADE_SLOTS = { 1, 2, 3, 15, 5, 9, 10, 6, 7, 8, 11, 12, 13, 14, 16, 17, 18 }
local SLOT_TOKENS = {
  [1] = "HEADSLOT", [2] = "NECKSLOT", [3] = "SHOULDERSLOT", [15] = "BACKSLOT", [5] = "CHESTSLOT", [9] = "WRISTSLOT",
  [10] = "HANDSSLOT", [6] = "WAISTSLOT", [7] = "LEGSSLOT", [8] = "FEETSLOT", [11] = "FINGER0SLOT",
  [12] = "FINGER1SLOT", [13] = "TRINKET0SLOT", [14] = "TRINKET1SLOT", [16] = "MAINHANDSLOT",
  [17] = "SECONDARYHANDSLOT", [18] = "RANGEDSLOT",
}
local PAIRED = { [11] = 1, [12] = 2, [13] = 1, [14] = 2 } -- both ring / trinket slots have the same name

local function Readable(value)
  return ns.Plain(value) -- (not a secret value)
end

function A.SlotName(slot)
  local name = SLOT_TOKENS[slot] and _G[SLOT_TOKENS[slot]]
  if type(name) ~= "string" or name == "" or not Readable(name) then
    return "#" .. slot
  end
  if PAIRED[slot] then
    return ("%s %d"):format(name, PAIRED[slot])
  end
  return name
end

local function SlotIcon(slot)
  if type(GetInventorySlotInfo) ~= "function" or not SLOT_TOKENS[slot] then
    return nil
  end
  local ok, _, texture = pcall(GetInventorySlotInfo, SLOT_TOKENS[slot])
  if ok and Readable(texture) and (type(texture) == "string" or type(texture) == "number") then
    return texture
  end
  return nil
end

-- Settings ------------------------------------------------------------------------------------------------

-- The most to pay for one item (copper), or nil without a budget.
function A.UpgradeBudget()
  local db = A.DB()
  local budget = db and tonumber(db.upgradeBudget)
  if budget and budget > 0 then
    return budget
  end
  return nil
end

-- copper: nil or 0 = no budget.
function A.SetUpgradeBudget(copper)
  local db = A.DB()
  if not db then
    return
  end
  db.upgradeBudget = (copper and copper > 0) and math.floor(copper) or 0
  if A.RefreshPanel then
    A.RefreshPanel()
  end
end

-- "slot" (the best per slot) or "all" (every upgrade).
function A.UpgradeView()
  local db = A.DB()
  return (db and db.upgradeView == "all") and "all" or "slot"
end

function A.SetUpgradeView(view)
  local db = A.DB()
  if db then
    db.upgradeView = view == "all" and "all" or "slot"
  end
  if A.RefreshPanel then
    A.RefreshPanel()
  end
end

-- The next second score: off, then each preset of your class but the one in use, then off again.
function A.CycleSecondScore()
  local S = ns.statdelta
  if not (S and S.GetPresets and S.SetSecondPreset and S.char) then
    return
  end
  local current = S.SecondPreset() and S.SecondPreset().id
  local choices = {}
  for _, preset in ipairs(S.GetPresets()) do
    if preset.id ~= S.char.preset then
      choices[#choices + 1] = preset.id
    end
  end
  local nextID = choices[1]
  for index, id in ipairs(choices) do
    if id == current then
      nextID = choices[index + 1] -- (nil after the last: off)
    end
  end
  S.SetSecondPreset(nextID)
  if A.RefreshPanel then
    A.RefreshPanel()
  end
end

-- Candidates ------------------------------------------------------------------------------------------------

-- A gear variant's random suffix ("<itemLevel>:<suffix>", Data.lua's variant keys).
local function VariantSuffix(variant)
  return tonumber(tostring(variant):match(":(%-?%d+)$")) or 0
end

-- The item string of an item with a random suffix (item:id:enchant:gem1:gem2:gem3:gem4:suffix, A.ParseLink).
function A.UpgradeLink(itemID, suffix)
  if suffix and suffix ~= 0 then
    return ("item:%d:0:0:0:0:0:%d"):format(itemID, suffix)
  end
  return "item:" .. itemID
end

-- The saved gear prices of the last two days: { key, link, price, count, seen }.
local function Candidates(now)
  local realm = A.Realm(false)
  local list = {}
  for key, rec in pairs(realm and realm.items or {}) do
    if type(key) == "number" and A.IsEquipment(key) then
      if rec.v and next(rec.v) then
        for variant, data in pairs(rec.v) do
          if type(data) == "table" and data[1] and data[2] and now - data[2] <= RECENT then
            list[#list + 1] = { key = key, link = A.UpgradeLink(key, VariantSuffix(variant)), price = data[1],
              count = data[3] or 0, seen = data[2] }
          end
        end
      elseif rec.m and rec.t and now - rec.t <= RECENT then
        list[#list + 1] = { key = key, link = A.UpgradeLink(key, 0), price = rec.m, count = rec.n or 0, seen = rec.t }
      end
    end
  end
  return list
end

-- Gain text: percent of what it replaces ("+20.0%"; short: "+20%"), or points over an empty slot.
local function GainText(choice, short)
  if not choice then
    return "-"
  end
  local diff = choice.new - choice.old
  if choice.old > 0 then
    return (short and "%+.0f%%" or "%+.1f%%"):format(diff / choice.old * 100)
  end
  return (short and "%+.0f" or "%+.1f"):format(diff)
end
A.GainText = GainText

local function Up(choice)
  return choice and choice.new > choice.old + 0.001
end

local function Gain(choice)
  return choice and (choice.new - choice.old) or 0
end

-- "+20.0%", or both gains with a second score ("+20% / +5%").
local function Badge(choice, second, followSecond)
  if not followSecond then
    return GainText(choice)
  end
  return GainText(choice, true) .. " / " .. GainText(second, true)
end

local function QueueRefresh()
  if refreshQueued then
    return
  end
  refreshQueued = true
  C_Timer.After(0.3, function()
    refreshQueued = false
    if A.RefreshPanel then
      A.RefreshPanel()
    end
  end)
end

-- Name, icon and quality of a variant (its own name, "... of the Bear", once the game has it).
local function Describe(candidate)
  local name, quality, icon
  local getInfo = A.ItemApi("GetItemInfo")
  if getInfo then
    local info = { getInfo(candidate.link) }
    name, quality, icon = info[1], info[3], info[10]
  end
  local baseName, baseIcon, baseQuality = A.ItemInfo(candidate.key, true)
  return name or baseName or A.CachedName(candidate.key) or L["Item %s"]:format(candidate.key), icon or baseIcon,
    quality or baseQuality
end

-- Scores the saved gear (BUDGET new items per call): { { candidate, main = choices, second = choices } } for the
-- items with an upgrade by either score (items only too high in level included, their choices marked
-- .needsLevel), how many are left for later, and the second preset (or nil). nil, text without a score.
local function Score()
  local S = ns.statdelta
  local weights = S and S.running and S.ActiveWeights and S.ActiveWeights()
  if not weights then
    return nil, L["Upgrades need Codex's Stat Delta module with an upgrade score."]
  end
  local second = S.SecondPreset and S.SecondPreset()
  if askedGeneration ~= S.choiceGeneration then
    -- (weights, second score, gear or level changed: every item is scored again, BUDGET new ones per refresh)
    asked, askedGeneration = {}, S.choiceGeneration
  end
  local scored, budget, left = {}, BUDGET, 0
  for _, candidate in ipairs(Candidates(time())) do
    local link = candidate.link
    if asked[link] or budget > 0 then
      if not asked[link] then
        budget = budget - 1
      end
      local main = S.UpgradeChoicesFor(link, weights, "auction", true)
      local other = false
      if main and second then
        other = S.UpgradeChoicesFor(link, second.weights, "auction:" .. second.id, true)
      end
      if main == nil or other == nil then
        left = left + 1 -- the item's data isn't loaded yet: again on the next refresh
      else
        asked[link] = true
        if main and (S.BestChoice(main) or (other and S.BestChoice(other))) then
          scored[#scored + 1] = { candidate = candidate, main = main, second = other or nil }
        end
      end
    else
      left = left + 1
    end
  end
  return scored, left, second
end

-- Every upgrade -------------------------------------------------------------------------------------------

-- The rows for the panel's "All items" view (usable items, those within the budget first, then the biggest gain
-- by the score in use, then by the second score) and its status line.
function A.UpgradeRows()
  local S = ns.statdelta
  local scored, left, second = Score()
  if not scored then
    return {}, left
  end
  local budget = A.UpgradeBudget()
  local rows, over = {}, 0
  for _, item in ipairs(scored) do
    local candidate, main = item.candidate, item.main
    if main[1] and not main[1].needsLevel then
      local best = S.BestChoice(main)
      local secondBest = item.second and S.BestChoice(item.second)
      local index
      local pick = best or main[1]
      for i, choice in ipairs(main) do
        if choice == pick then
          index = i
        end
      end
      if not best and secondBest then
        -- (an upgrade for the second score only: the same slot's comparison by the score in use)
        for i, choice in ipairs(item.second) do
          if choice == secondBest then
            index, pick = i, main[i]
          end
        end
      end
      local secondPick = item.second and item.second[index]
      local name, icon, quality = Describe(candidate)
      local isOver = budget ~= nil and candidate.price > budget
      if isOver then
        over = over + 1
      end
      rows[#rows + 1] = {
        key = candidate.key, link = candidate.link, upgrade = pick, second = secondPick, secondName = second
          and second.label, seen = candidate.seen, name = name, icon = icon, quality = quality,
        count = candidate.count, price = candidate.price, gainText = Badge(pick, secondPick, second ~= nil),
        gain = best and Gain(best) or 0, gain2 = Gain(secondPick), deal = not isOver, over = isOver,
      }
    end
  end
  table.sort(rows, function(a, b)
    if a.over ~= b.over then
      return not a.over
    end
    if a.gain ~= b.gain then
      return a.gain > b.gain
    end
    if a.gain2 ~= b.gain2 then
      return a.gain2 > b.gain2
    end
    if a.price ~= b.price then
      return a.price < b.price
    end
    return a.name < b.name
  end)
  if left > 0 then
    QueueRefresh()
    return rows, L["Checking the gear on sale... (%d left)"]:format(left)
  end
  if #rows == 0 then
    local realm = A.Realm(false)
    return rows, realm and next(realm.items or {}) and L["No upgrades among the prices of the last two days."]
      or L["Run a full scan to find them."]
  end
  return rows, L["%d upgrades on sale (prices of the last two days)."]:format(#rows)
end

-- One best upgrade per slot -------------------------------------------------------------------------------

-- Sorts options: an upgrade by the score in use first, then the bigger gain (score in use, then second score),
-- then the lower price.
local function Better(a, b)
  local upA, upB = Up(a.choice), Up(b.choice)
  if upA ~= upB then
    return upA
  end
  if Gain(a.choice) ~= Gain(b.choice) then
    return Gain(a.choice) > Gain(b.choice)
  end
  if Gain(a.second) ~= Gain(b.second) then
    return Gain(a.second) > Gain(b.second)
  end
  if a.candidate.price ~= b.candidate.price then
    return a.candidate.price < b.candidate.price
  end
  return a.candidate.link < b.candidate.link
end

local function Fits(option, slot)
  return option.choice.slot == slot or option.choice.altSlot == slot
end

-- The rows of the "By slot" view: one per slot of A.UPGRADE_SLOTS, { slot, slotName, slotIcon, link, key, name,
-- icon, quality, price, upgrade, second, gainText, reason, needsLevel, bag }. A row with gainText is the best
-- upgrade within the budget for that slot (each item for one slot only); otherwise `reason` says why there is
-- none ("over budget" and "needs level" rows still name the best such item, "better in your bags" the bag item).
-- Second value: the status line.
function A.UpgradeSlotRows()
  local S = ns.statdelta
  local scored, left, second = Score()
  if not scored then
    return {}, left
  end
  local budget = A.UpgradeBudget()
  local options = {}
  for _, item in ipairs(scored) do
    for index, choice in ipairs(item.main) do
      local other = item.second and item.second[index]
      if Up(choice) or Up(other) then
        options[#options + 1] = { candidate = item.candidate, choice = choice, second = other,
          over = budget ~= nil and item.candidate.price > budget, needsLevel = choice.needsLevel,
          twoHand = choice.slot == 16 and S.EquipLoc and S.EquipLoc(item.candidate.link) == "INVTYPE_2HWEAPON" }
      end
    end
  end
  table.sort(options, Better)

  -- the best buyable option per slot, each item for one slot only; two-handers apart (below)
  local picked, used, twoHand = {}, {}, nil
  for _, option in ipairs(options) do
    local buyable = not option.over and not option.needsLevel
    if buyable and option.twoHand then
      twoHand = twoHand or option -- (sorted: the best one)
    elseif buyable and not used[option.candidate.link] then
      local slot = option.choice.slot
      if picked[slot] and option.choice.altSlot then
        slot = option.choice.altSlot -- (both ring or trinket slots empty: the second one)
      end
      if slot and not picked[slot] then
        picked[slot] = option
        used[option.candidate.link] = true
      end
    end
  end

  -- A two-hander fills both weapon slots: it is the main hand's pick when it beats the best main hand + off hand
  -- pair (gain by the score in use, then by the second score), and the off hand then shows nothing of its own.
  local withTwoHand = false
  if twoHand then
    local function Value(option, which)
      local choice = option and option[which]
      return Up(choice) and Gain(choice) or 0
    end
    local pairMain = Value(picked[16], "choice") + Value(picked[17], "choice")
    local pairSecond = Value(picked[16], "second") + Value(picked[17], "second")
    local main, other = Value(twoHand, "choice"), Value(twoHand, "second")
    if main > pairMain + 0.001 or (math.abs(main - pairMain) <= 0.001 and other > pairSecond + 0.001) then
      picked[16], picked[17], withTwoHand = twoHand, nil, true
    end
  end

  local bags = S.BestInBags and S.BestInBags()
  local rows, filled = {}, 0
  for _, slot in ipairs(A.UPGRADE_SLOTS) do
    local row = { slot = slot, slotName = A.SlotName(slot), slotIcon = SlotIcon(slot) }
    local option = picked[slot]
    local bag = bags and bags.bySlot and bags.bySlot[slot]
    local reason
    if slot == 17 and withTwoHand then
      reason = L["With the two-hander above"]
      row.twoHand = true
    elseif bag and (not option or not Up(option.choice) or Gain(bag) >= Gain(option.choice)) then
      reason, option = L["Better in your bags"], nil
      row.bag = bag
    elseif not option then
      local overOption, levelOption
      for _, candidateOption in ipairs(options) do
        if Fits(candidateOption, slot) then
          if candidateOption.needsLevel then
            if not levelOption or candidateOption.needsLevel < levelOption.needsLevel then
              levelOption = candidateOption
            end
          elseif candidateOption.over and not overOption then
            overOption = candidateOption -- (options are sorted: the best one)
          end
        end
      end
      option = overOption or levelOption
      if overOption then
        reason = L["Over budget"]
      elseif levelOption then
        reason = L["Needs level %d"]:format(levelOption.needsLevel)
        row.needsLevel = levelOption.needsLevel
      else
        reason = L["None on the auction house"]
      end
    end
    if option then
      local candidate = option.candidate
      row.key, row.link, row.price, row.seen, row.count = candidate.key, candidate.link, candidate.price,
        candidate.seen, candidate.count
      row.name, row.icon, row.quality = Describe(candidate)
      row.upgrade, row.second, row.secondName = option.choice, option.second, second and second.label
      row.badge = Badge(option.choice, option.second, second ~= nil)
      if not reason then
        row.gainText = row.badge
        filled = filled + 1
      end
    elseif row.bag then
      row.link = bag.link
      local instant = A.ItemApi("GetItemInfoInstant")
      local ok, _, _, _, _, icon = false
      if instant and type(bag.link) == "string" then
        ok, _, _, _, _, icon = pcall(instant, bag.link)
      end
      row.icon = ok and icon or nil
    end
    row.reason = reason
    rows[#rows + 1] = row
  end
  if left > 0 then
    QueueRefresh()
    return rows, L["Checking the gear on sale... (%d left)"]:format(left)
  end
  local realm = A.Realm(false)
  if not (realm and next(realm.items or {})) then
    return rows, L["Run a full scan to find them."]
  end
  return rows, L["Upgrades for %d of %d slots (prices of the last two days)."]:format(filled, #rows)
end

-- The badge in colour for the panel's rows: each gain by its own sign (good, bad, or muted for none), so a row
-- chosen by the second score never shows its loss by the score in use in green.
function A.BadgeColored(entry, theme)
  theme = theme or ns.Theme()
  local function Part(choice, short)
    local color = theme.muted
    if Up(choice) then
      color = theme.good
    elseif choice and choice.new < choice.old - 0.001 then
      color = theme.bad
    end
    return "|cff" .. ns.Hex(color) .. GainText(choice, short) .. "|r"
  end
  if not entry.secondName then
    return Part(entry.upgrade)
  end
  return Part(entry.upgrade, true) .. " / " .. Part(entry.second, true)
end

-- The tooltip lines of an upgrade row (both views): its gain by each score, what it replaces, its price.
function A.AddUpgradeLines(entry)
  local S = ns.statdelta
  local tip = GameTooltip
  local text, r, g, b = S.ScoreText(entry.upgrade.new, entry.upgrade.old)
  tip:AddLine(text, r, g, b)
  if entry.second and entry.secondName then
    local secondText, r2, g2, b2 = S.ScoreText(entry.second.new, entry.second.old)
    tip:AddLine(L["%s (second score: %s)"]:format(secondText, entry.secondName), r2, g2, b2)
  end
  if #entry.upgrade.links > 0 then
    tip:AddLine(L["Instead of %s"]:format(table.concat(entry.upgrade.links, " + ")), 0.8, 0.8, 0.8, true)
  end
  tip:AddDoubleLine(L["Lowest price"], ns.Money(entry.price), 0.8, 0.8, 0.8, 1, 1, 1)
  local budget = A.UpgradeBudget()
  if budget and entry.price > budget then
    tip:AddDoubleLine(L["Your budget"], ns.Money(budget), 0.8, 0.8, 0.8, 1, 0.4, 0.4)
  end
  tip:AddDoubleLine(L["Price seen"], L["%s ago"]:format(ns.Age(entry.seen)), 0.8, 0.8, 0.8, 1, 1, 1)
end
