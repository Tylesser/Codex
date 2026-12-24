local addonName, ns = ...

-- Commerce module, part 8: the buy list and auction searches. The buy list is the Codex shopping list
-- "Commerce Authority" (Auction House module; searched from the Codex auction panel): the cheapest writs for
-- the reputation you still need to your next standing, or every writ one NPC or one zone takes, and the items
-- they ask for (the ones cheaper to buy than to craft). At most MAX_WRITS writs to the next standing.
-- Ported from Tylesser - Commerce Authority, whose list was Auctionator's.

local C = ns.commerce
local L = ns.L

C.SHOPPING_LIST = "Commerce Authority"
local MAX_WRITS = 20
local DEFAULT_GOAL = 3000 -- no reputation yet: enough for Friendly

local function Auction()
  if C.SelfFound() then
    return nil
  end
  local A = ns.auction
  if A and A.DB and A.DB() and A.Lists and A.NewList and A.AddTerm then
    return A
  end
end

-- Why there is no buy list.
function C.NoBuyListText()
  return C.SelfFound() and C.SelfFoundNoBuyList()
    or L["the buy list needs Codex's Auction House module; switch it on in the Codex window."]
end

-- The writs to buy: { picks = { entry... }, rep, cost, goal }.
function C.PlanPurchases()
  local faction = C.Faction()
  local goal = DEFAULT_GOAL
  local standings = C.NextStandings(faction)
  if faction then
    goal = standings[1] and standings[1].needed or 0
  end
  goal = math.max(goal - C.BagSummary().writRep, 0)
  local plan = { picks = {}, rep = 0, cost = 0, goal = goal }
  for _, entry in ipairs(C.CheapestWrits()) do
    if plan.rep >= goal or #plan.picks >= MAX_WRITS then
      break
    end
    plan.picks[#plan.picks + 1] = entry
    plan.rep = plan.rep + entry.rep
    plan.cost = plan.cost + entry.total
  end
  return plan
end

-- What to buy for a writ's items (2026-11-22, the user's request: search the materials of what you craft): the item
-- itself when buying is cheaper, its materials when crafting is (C.CraftReagents), else nothing. Calls
-- add(name, quantity) for each; `count` = how many of the item the writs ask for. (Commerce Authority's twin.)
function C.ItemsFor(writID, writ, count, add)
  local _, how = C.WantedItemCost(writID)
  local itemID = C.WantedItem(writ)
  if how == "craft" and itemID then
    local reagents, made = C.CraftReagents(itemID)
    if reagents then
      local crafts = math.ceil(count / math.max(made or 1, 1))
      for _, reagent in ipairs(reagents) do
        add(C.ItemName(reagent.itemID), reagent.count * crafts)
      end
      return
    end
  end
  if itemID or writ[3] then
    add((itemID and C.ItemName(itemID)) or writ[3], count)
  end
end

-- The names to search for writs (cheapest-list entries): each writ, then the items they ask for (the materials,
-- for items cheaper to craft; one name each).
function C.BuyNames(picks)
  local names, seen = {}, {}
  local function Add(name)
    if name and not seen[name] then
      seen[name] = true
      names[#names + 1] = name
    end
  end
  local items = {}
  for _, entry in ipairs(picks) do
    local writ = C.WRITS[entry.writID]
    Add(C.ItemName(entry.writID) or ("Craftsman's Writ: " .. writ[3]))
    C.ItemsFor(entry.writID, writ, C.WritCount(entry.writID, writ), function(name)
      if name then
        items[#items + 1] = name
      end
    end)
  end
  for _, name in ipairs(items) do
    Add(name)
  end
  return names
end

-- Writes the names into the Codex list (replaced, not added to). Returns the list.
local function MakeList(picks)
  local A = Auction()
  if not A then
    ns.Say(C.NoBuyListText())
    return nil
  end
  local list
  for _, existing in ipairs(A.Lists()) do
    if existing.name == C.SHOPPING_LIST then
      list = existing
      break
    end
  end
  list = list or A.NewList(C.SHOPPING_LIST)
  for index = #list.terms, 1, -1 do
    list.terms[index] = nil
  end
  for _, name in ipairs(C.BuyNames(picks)) do
    local term = A.AddTerm(list, name, true, nil)
    if term then
      term.noRecipes = true -- the item a writ asks for, never its recipe
    end
  end
  A.Changed("lists")
  return list
end

-- The buy list for one kind of crate (an entry of C.CratesToFill): the cheapest priced fill item, in the Codex list
-- (replaced), with how many it takes in chat (enough for all of them, less what your bags hold).
function C.CreateCrateBuyList(crate)
  local A = Auction()
  local option = crate and crate.options[1]
  if not A then
    ns.Say(C.NoBuyListText())
    return false
  end
  if not option then
    ns.Say(L["no known fill for %s."]:format(crate and crate.info.name or L["that crate"]))
    return false
  end
  local need = C.CrateNeed(crate, option) or 0
  if need == 0 then
    ns.Say(L["your bags already hold enough %s to fill %s."]:format(option.name, crate.info.name))
    return false
  end
  local list
  for _, existing in ipairs(A.Lists()) do
    if existing.name == C.SHOPPING_LIST then
      list = existing
      break
    end
  end
  list = list or A.NewList(C.SHOPPING_LIST)
  for index = #list.terms, 1, -1 do
    list.terms[index] = nil
  end
  local term = A.AddTerm(list, option.name, true, nil)
  if term then
    term.noRecipes = true
    term.quantity = need -- (the game's buy view opens with this amount: Auction/Scan.lua A.OpenResult)
  end
  A.Changed("lists")
  ns.Say(L["shopping list \"%s\": %s, %d to fill %d %s."]:format(C.SHOPPING_LIST, option.name, need, crate.count,
    crate.info.name))
  return true
end

-- How many of one fill item (an entry of crate.options) all the crates of that kind still need, less what your
-- bags hold; nil when the bags hold enough.
function C.CrateNeed(crate, option)
  local need = (option.count or 0) * (crate.count or 1) - (option.owned or 0)
  return need > 0 and need or nil
end

-- Searches the open auction house for everything that fills a crate (an entry of C.CratesToFill), cheapest first:
-- Codex's auction panel, else the game's search box with the cheapest. Returns true when a search started.
function C.SearchCrate(crate)
  if not (crate and C.AuctionHouseOpen()) then
    return false
  end
  if InCombatLockdown and InCombatLockdown() then
    ns.Say(L["auction searches wait until the fight is over."])
    return false
  end
  local terms, quantities = {}, {}
  for _, option in ipairs(crate.options) do
    terms[#terms + 1] = option.name
    quantities[#terms] = C.CrateNeed(crate, option)
  end
  if #terms == 0 then
    ns.Say(L["no known fill for %s."]:format(crate.info.name))
    return false
  end
  local A = ns.auction
  if A and A.running and A.open and A.SearchList then
    local list = { name = C.SHOPPING_LIST, terms = {} }
    for index, name in ipairs(terms) do
      -- (opening a result fills the game's buy box with what the crates still need: Auction/Scan.lua A.OpenResult)
      list.terms[#list.terms + 1] = { text = name, exact = true, noRecipes = true, quantity = quantities[index] }
    end
    local ok, started = pcall(A.SearchList, list)
    if ok and started then
      if A.ShowPanel then
        pcall(A.ShowPanel)
      end
      if #terms == 1 then
        ns.Say(L["searching the auction house: what fills %s (1 item)."]:format(crate.info.name))
      else
        ns.Say(L["searching the auction house: what fills %s (%d items)."]:format(crate.info.name, #terms))
      end
      return true
    end
  end
  local ok, started = pcall(C.BlizzardSearch, terms[1])
  if ok and started then
    if #terms > 1 then
      ns.Say(L["searching for %s; switch Codex's Auction House module on to search all %d fills in turn."]:format(
        terms[1], #terms))
    end
    return true
  end
  return false
end

local function Where()
  return " " .. L["At the auction house, click it in the Codex panel to search it."]
end

-- A crate from the By crate ranking (an entry of C.CheapestCrates, 2026-11-28): searches the open auction house for
-- the crate and every item that fills it (one crate's worth each, cheapest first; opening a result fills the game's
-- buy box with that amount: Auction/Scan.lua A.OpenResult), in the Codex auction panel, else the game's search box
-- with the crate. Returns true when a search started. (Commerce Authority's twin.)
function C.SearchRankedCrate(entry)
  if not (entry and C.AuctionHouseOpen()) then
    return false
  end
  if InCombatLockdown and InCombatLockdown() then
    ns.Say(L["auction searches wait until the fight is over."])
    return false
  end
  local terms = { { text = entry.name, exact = true, noRecipes = true, quantity = 1 } }
  if not entry.info.filled then
    for _, option in ipairs(C.CrateFillOptions(entry.info)) do
      terms[#terms + 1] = { text = option.name, exact = true, noRecipes = true, quantity = option.count }
    end
  end
  local A = ns.auction
  if A and A.running and A.open and A.SearchList then
    local ok, started = pcall(A.SearchList, { name = C.SHOPPING_LIST, terms = terms })
    if ok and started then
      if A.ShowPanel then
        pcall(A.ShowPanel)
      end
      ns.Say(L["searching the auction house: %s and what fills it."]:format(entry.name))
      return true
    end
  end
  local ok, started = pcall(C.BlizzardSearch, entry.name)
  if ok and started then
    if #terms > 1 then
      ns.Say(L["searching for %s; switch Codex's Auction House module on to search for what fills it too."]:format(
        entry.name))
    end
    return true
  end
  return false
end

-- The buy list for a crate from the By crate ranking: the crate and its cheapest fill (the Codex shopping list,
-- replaced). Returns true when it was made.
function C.CreateRankedCrateBuyList(entry)
  local A = Auction()
  if not A then
    ns.Say(C.NoBuyListText())
    return false
  end
  if not entry then
    return false
  end
  local list
  for _, existing in ipairs(A.Lists()) do
    if existing.name == C.SHOPPING_LIST then
      list = existing
      break
    end
  end
  list = list or A.NewList(C.SHOPPING_LIST)
  for index = #list.terms, 1, -1 do
    list.terms[index] = nil
  end
  local term = A.AddTerm(list, entry.name, true, nil)
  if term then
    term.noRecipes, term.quantity = true, 1
  end
  if entry.fill then
    term = A.AddTerm(list, entry.fill.name, true, nil)
    if term then
      term.noRecipes, term.quantity = true, entry.fill.count
    end
  end
  A.Changed("lists")
  if entry.fill then
    ns.Say(L["shopping list \"%s\": %s and %d %s to fill it, about %s."]:format(C.SHOPPING_LIST, entry.name,
      entry.fill.count, entry.fill.name, C.Money(entry.total)) .. Where())
  else
    ns.Say(L["shopping list \"%s\": %s, about %s."]:format(C.SHOPPING_LIST, entry.name, C.Money(entry.total))
      .. Where())
  end
  return true
end

-- The goals' buy lists in the Codex shopping list (replaced): writs (cheapest-list entries) with the items they ask
-- for, or items { { name, quantity } }. Return true when the list was made. (Commerce Authority's are Auctionator's.)
local function GoalWritList(picks)
  return MakeList(picks) and true or false
end

local function GoalItemList(items)
  local A = Auction()
  if not A then
    ns.Say(C.NoBuyListText())
    return false
  end
  local list
  for _, existing in ipairs(A.Lists()) do
    if existing.name == C.SHOPPING_LIST then
      list = existing
      break
    end
  end
  list = list or A.NewList(C.SHOPPING_LIST)
  for index = #list.terms, 1, -1 do
    list.terms[index] = nil
  end
  for _, item in ipairs(items) do
    local term = A.AddTerm(list, item.name, true, nil)
    if term then
      term.noRecipes, term.quantity = true, item.quantity
    end
  end
  A.Changed("lists")
  return true
end

-- Goals (2026-12-20, like WaylaidCost's progress goals) --------------------------------------------------
-- One goal per tab and character: on the Writs tab a standing with your side's Commerce faction or "+N reputation"
-- from when it was picked, on the Crates tab an amount of Merchant's Favor. Saved in
-- CodexDB.commerce.goals.characters["Realm-Name"] = { writs = { standing = 8 } or { plus = 5000, start = value },
-- crates = { favor = 500 } } (under a "characters" key: Codex's profiles never copy those).

local GOAL_PLUS = { 1000, 2500, 5000, 10000 }
local GOAL_FAVOR = { 100, 250, 500, 1000, 2500, 5000 }
local GOAL_LIST_WRITS = 50 -- a goal's buy list holds at most this many writs
C.GOAL_LIST_WRITS = GOAL_LIST_WRITS
-- where each standing starts, in the game's reputation value (0 = the start of Neutral): without any reputation yet
local STANDING_START = { [5] = 3000, [6] = 9000, [7] = 21000, [8] = 42000 }
local EXALTED_TOP = 42999 -- the most reputation a faction holds

local function GoalStore(create)
  local db = C.DB()
  local key = C.CharacterKey and C.CharacterKey()
  if not (db and key) then
    return nil
  end
  if create then
    db.goals = db.goals or {}
    db.goals.characters = db.goals.characters or {}
    db.goals.characters[key] = db.goals.characters[key] or {}
  end
  return db.goals and db.goals.characters and db.goals.characters[key]
end

-- This character's goal for a tab ("writs" or "crates"), or nil.
function C.Goal(kind)
  local mine = GoalStore()
  local goal = mine and mine[kind]
  return type(goal) == "table" and goal or nil
end

function C.SetGoal(kind, goal)
  local mine = GoalStore(goal ~= nil)
  if mine then
    mine[kind] = goal
  end
end

-- Your reputation with the faction in the game's value (0 at the start of Neutral), or nil while the game doesn't
-- give it (no reputation yet, or the faction under a folded header before its ID was saved).
local function RepValue(faction)
  return faction and tonumber(faction.value) or nil
end

-- The goals the tab's button steps through: false (none) first, then the standings above yours and "+N
-- reputation" (Writs), or amounts of Merchant's Favor (Crates). "+N" counts from your reputation now: offered only
-- while the game gives it, and not at Exalted.
function C.GoalOptions(kind)
  local list = { false }
  if kind == "crates" then
    for _, amount in ipairs(GOAL_FAVOR) do
      list[#list + 1] = { favor = amount }
    end
    return list
  end
  local faction = C.Faction()
  local standing = faction and faction.standingID or 4
  for standingID = 5, 8 do
    if standingID > standing then
      list[#list + 1] = { standing = standingID }
    end
  end
  if RepValue(faction) and standing < 8 then
    for _, amount in ipairs(GOAL_PLUS) do
      list[#list + 1] = { plus = amount }
    end
  end
  return list
end

local function SameGoal(option, goal)
  if not (option and goal) then
    return not option and not goal
  end
  return option.standing == goal.standing and option.plus == goal.plus and option.favor == goal.favor
end

-- Picks the next goal (step 1) or the one before (step -1) for a tab and saves it. Returns it (nil = none).
function C.StepGoal(kind, step)
  local options = C.GoalOptions(kind)
  local current = C.Goal(kind)
  local index = 1
  for i, option in ipairs(options) do
    if SameGoal(option, current) then
      index = i
      break
    end
  end
  local option = options[(index - 1 + (step or 1)) % #options + 1]
  local goal
  if option then
    goal = { standing = option.standing, plus = option.plus, favor = option.favor }
    if goal.plus then
      goal.start = RepValue(C.Faction()) -- "+N" counts from now (GoalOptions offers it only with a value)
      if not goal.start then
        goal = nil
      end
    end
  end
  C.SetGoal(kind, goal)
  return goal
end

-- "Exalted" (the game's own standing name), "+5,000 reputation" ("+5,000" short) or "500 Favor"; "No goal".
function C.GoalLabel(goal, short)
  if not goal then
    return L["No goal"]
  elseif goal.standing then
    return C.StandingName(goal.standing)
  elseif goal.plus then
    return short and ("+" .. C.Number(goal.plus)) or L["+%s reputation"]:format(C.Number(goal.plus))
  end
  return L["%s Favor"]:format(C.Number(goal.favor or 0))
end

-- The writs a reputation goal takes, in the window's ranking (C.CheapestMode): By writ the cheapest writs per 100
-- reputation, By NPC / By zone every priced writ of the cheapest NPCs / zones in turn, until `needed` is reached.
-- Writs in your bags are left out (their reputation is counted already). { picks, rep, cost, groups, mode, short }.
function C.GoalWritPlan(needed, counts)
  counts = counts or C.BagCounts()
  if C.SelfFound() then
    return C.SelfFoundWritPlan(needed, counts)
  end
  local plan = { picks = {}, rep = 0, cost = 0, groups = 0, mode = C.CheapestMode() }
  local function Add(entry)
    plan.picks[#plan.picks + 1] = entry
    plan.rep = plan.rep + entry.rep
    plan.cost = plan.cost + entry.total
  end
  if plan.mode == "writ" then
    for _, entry in ipairs(C.CheapestWrits()) do
      if plan.rep >= needed then
        break
      end
      if (counts[entry.writID] or 0) == 0 then
        Add(entry)
      end
    end
  else
    local groups = plan.mode == "zone" and C.CheapestZones(nil, counts) or C.CheapestCustomers(nil, counts)
    for _, group in ipairs(groups) do
      if plan.rep >= needed then
        break
      end
      plan.groups = plan.groups + 1
      for _, entry in ipairs(group.writs) do
        Add(entry)
      end
    end
  end
  plan.short = plan.rep < needed
  return plan
end

-- What filling the empty crates in your bags still costs (they count toward a Favor goal once filled; the crates
-- themselves are not bought again): { crates, cost, unpriced, items = { { name, quantity } } }, the cheapest priced
-- fill of each kind less what your bags hold.
local function FillPlan(counts)
  local fills = { crates = 0, cost = 0, unpriced = 0, items = {} }
  for _, crate in ipairs(C.CratesToFill(counts)) do
    fills.crates = fills.crates + crate.count
    if not crate.ready then
      local option = crate.options[1]
      if option and option.cost then
        local need = C.CrateNeed(crate, option)
        if need then
          fills.cost = fills.cost + math.floor(option.cost * need / math.max(option.count, 1) + 0.5)
          fills.items[#fills.items + 1] = { name = option.name, quantity = need }
        end
      else
        fills.unpriced = fills.unpriced + crate.count
      end
    end
  end
  return fills
end

-- How far a tab's goal is, or nil without one: { goal, label, needed (still to earn), bags (what your bags will give),
-- afterBags, span (the whole way, for a bar), done (0..1), reached }, plus on the Writs tab `plan`
-- (C.GoalWritPlan; `unknown` while the game doesn't give the reputation a "+N" goal counts from), on the Crates
-- tab `fills` (FillPlan: empty crates in your bags count once filled), `crate` (the C.CheapestCrates entry with the
-- least gold per Favor), `count` and `cost`.
function C.GoalProgress(kind, counts)
  local goal = C.Goal(kind)
  if not goal then
    return nil
  end
  counts = counts or C.BagCounts()
  local summary = C.BagSummary(counts)
  local progress = { goal = goal, label = C.GoalLabel(goal) }
  if kind == "crates" then
    local target = math.max(goal.favor or 0, 1)
    local favor = C.Favor() or 0
    progress.needed = math.max(target - favor, 0)
    progress.fills = FillPlan(counts)
    progress.bags = C.ExpectedFavor(summary.crateFavor) + C.ExpectedFavor(summary.fillFavor)
    progress.span = target
    progress.done = math.min(math.max(favor / target, 0), 1)
    progress.afterBags = math.max(progress.needed - progress.bags, 0)
    if progress.afterBags > 0 then
      local best = C.SelfFound() and C.SelfFoundBestCrate(counts) or C.CheapestCrates(1, "favor")[1]
      if best then
        progress.crate = best
        progress.count = math.ceil(progress.afterBags / math.max(C.ExpectedFavor(best.favor), 1))
        progress.cost = progress.count * (best.total or 0)
      end
    end
  else
    local faction = C.Faction()
    local value = RepValue(faction)
    if goal.standing then
      local needed = 0
      if not faction then
        needed = STANDING_START[goal.standing] or 0
      elseif (faction.standingID or 0) < goal.standing then
        for _, step in ipairs(C.NextStandings(faction)) do
          if step.standingID == goal.standing then
            needed = step.needed
          end
        end
      end
      progress.needed = math.max(needed, 0)
      local earned = math.max(value or 0, 0)
      progress.span = math.max(earned + progress.needed, 1)
      progress.done = progress.needed == 0 and 1 or earned / progress.span
    else
      local amount = math.max(goal.plus or 0, 1)
      progress.span = amount
      if not (value and goal.start) then
        progress.unknown = true -- (the faction can't be read right now: nothing to count from)
        progress.needed, progress.done = amount, 0
      else
        local earned = math.max(value - goal.start, 0)
        -- never past the top of Exalted: what the faction can still give
        progress.needed = math.min(math.max(amount - earned, 0), math.max(EXALTED_TOP - value, 0))
        progress.done = progress.needed == 0 and 1 or math.min(earned / amount, 1)
      end
    end
    progress.bags = summary.writRep
    progress.afterBags = math.max(progress.needed - progress.bags, 0)
    if progress.afterBags > 0 and not progress.unknown then
      progress.plan = C.GoalWritPlan(progress.afterBags, counts)
    end
  end
  progress.reached = progress.needed <= 0
  return progress
end

-- Whether the goal's Add to buy list has anything to put on the list.
function C.GoalBuyable(kind, progress)
  if not progress or progress.reached or progress.unknown or C.SelfFound() then
    return false
  end
  if kind == "crates" then
    return progress.afterBags > 0 or #progress.fills.items > 0
  end
  return progress.afterBags > 0
end

-- The buy list for a tab's goal: the writs it takes (at most GOAL_LIST_WRITS) and the items they ask for, or what
-- fills the empty crates in your bags plus the crates with the least gold per Favor and what fills them. Returns
-- true when the list was made.
function C.CreateGoalBuyList(kind)
  local progress = C.GoalProgress(kind)
  if not progress then
    ns.Say(L["pick a goal first."])
    return false
  end
  if progress.reached then
    ns.Say(L["goal reached: %s."]:format(progress.label))
    return false
  end
  if progress.unknown then
    ns.Say(L["Your reputation with the faction can't be read yet (a folded header in the reputation window?): this goal waits for it."])
    return false
  end
  if not C.GoalBuyable(kind, progress) then
    ns.Say(kind == "crates" and L["the crates in your bags already reach your goal."]
      or L["the writs in your bags already reach your goal."])
    return false
  end
  if kind == "crates" then
    local items, byName, cost = {}, {}, progress.fills.cost
    local function Add(name, quantity)
      if not byName[name] then
        byName[name] = { name = name, quantity = 0 }
        items[#items + 1] = byName[name]
      end
      byName[name].quantity = byName[name].quantity + quantity
    end
    for _, item in ipairs(progress.fills.items) do
      Add(item.name, item.quantity)
    end
    if progress.afterBags > 0 then
      if progress.crate then
        Add(progress.crate.name, progress.count)
        if progress.crate.fill then
          Add(progress.crate.fill.name, progress.crate.fill.count * progress.count)
        end
        cost = cost + progress.cost
      else
        ns.Say(L["no priced crates yet. Scan the auction house, or search for \"%s\"."]:format("Waylaid Crate"))
        if #items == 0 then
          return false
        end
      end
    end
    if not GoalItemList(items) then
      return false
    end
    ns.Say(L["shopping list \"%s\" for your goal (%s), about %s in all."]:format(C.SHOPPING_LIST, progress.label,
      C.Money(cost)) .. Where())
    return true
  end
  local all = progress.plan.picks
  if #all == 0 then
    ns.Say(L["no priced writs yet. Scan the auction house, or search for \"%s\"."]:format("Craftsman's Writ"))
    return false
  end
  local picks, rep, cost = {}, 0, 0
  for index = 1, math.min(#all, GOAL_LIST_WRITS) do
    picks[index] = all[index]
    rep, cost = rep + all[index].rep, cost + all[index].total
  end
  if not GoalWritList(picks) then
    return false
  end
  ns.Say(L["shopping list \"%s\": %d writs for your goal (%s), about %s reputation, about %s in all."]:format(
    C.SHOPPING_LIST, #picks, progress.label, C.Number(rep), C.Money(cost)) .. Where())
  if #all > #picks then
    ns.Say(L["the goal takes %d writs; the list holds the first %d."]:format(#all, #picks))
  end
  return true
end

-- The cheapest writs to your next standing.
function C.CreateBuyList()
  local plan = C.PlanPurchases()
  if plan.goal <= 0 then
    ns.Say(L["the writs in your bags already reach your next standing."])
    return false
  end
  if #plan.picks == 0 then
    ns.Say(L["no priced writs yet. Scan the auction house, or search for \"%s\"."]:format("Craftsman's Writ"))
    return false
  end
  if not MakeList(plan.picks) then
    return false
  end
  ns.Say(L["shopping list \"%s\": %d writs for about %s reputation (%s needed), about %s in all."]:format(
    C.SHOPPING_LIST, #plan.picks, C.Number(plan.rep), C.Number(plan.goal), C.Money(plan.cost)) .. Where())
  return true
end

-- Every priced writ one NPC takes (a group from C.CheapestCustomers), to deliver in one trip.
function C.CreateCustomerBuyList(group)
  if not (group and #group.writs > 0) or not MakeList(group.writs) then
    return false
  end
  ns.Say(L["shopping list \"%s\": %d writs for %s, about %s reputation, about %s in all."]:format(
    C.SHOPPING_LIST, #group.writs, C.CustomerText(group.customer), C.Number(group.rep), C.Money(group.total))
    .. Where())
  return true
end

-- Every priced writ taken in one zone (a zone from C.CheapestZones): one list, one trip around the zone.
function C.CreateZoneBuyList(zone)
  if not (zone and #zone.writs > 0) or not MakeList(zone.writs) then
    return false
  end
  ns.Say(L["shopping list \"%s\": %d writs for %d NPCs in %s, about %s reputation, about %s in all."]:format(
    C.SHOPPING_LIST, #zone.writs, #zone.npcs, zone.name, C.Number(zone.rep), C.Money(zone.total)) .. Where())
  return true
end

-- Auction house search ----------------------------------------------------------------------------------

function C.AuctionHouseOpen()
  local A = ns.auction
  if A and A.running and A.open then
    return true
  end
  return (AuctionHouseFrame and AuctionHouseFrame:IsShown()) and true or false
end

-- The game's own search box takes one name.
local function BlizzardSearch(term)
  local bar = AuctionHouseFrame and AuctionHouseFrame:IsShown() and AuctionHouseFrame.SearchBar
  if bar and bar.SearchBox and bar.StartSearch then
    bar.SearchBox:SetText(term)
    bar:StartSearch()
    return true
  end
  return false
end
C.BlizzardSearch = BlizzardSearch -- (the crate search above calls it)

-- Searches the open auction house for writs you don't hold yet, and the items asked for by those and by your
-- writs that aren't ready. `held` from C.HeldWrits. With Codex's Auction House module every name in turn (results
-- in the Codex auction panel), else the game's search box with the first. Returns true when a search started.
function C.SearchWrits(writIDs, held)
  if not C.AuctionHouseOpen() then
    return false
  end
  if InCombatLockdown and InCombatLockdown() then
    ns.Say(L["auction searches wait until the fight is over."])
    return false
  end
  held = held or {}
  local terms, seen = {}, {}
  local function Add(name)
    if name and not seen[name] then
      seen[name] = true
      terms[#terms + 1] = name
    end
  end
  local writCount = 0
  for _, writID in ipairs(writIDs) do
    local writ = C.WRITS[writID]
    local mine = held[writID]
    if writ and not mine then
      Add(C.ItemName(writID) or ("Craftsman's Writ: " .. writ[3]))
      writCount = writCount + 1
    end
    if writ and not (mine and mine.ready) then
      C.ItemsFor(writID, writ, C.WritCount(writID, writ), Add)
    end
  end
  if #terms == 0 then
    ns.Say(L["you already hold all of these writs, and they're ready."])
    return false
  end
  local A = ns.auction
  if A and A.running and A.open and A.SearchList then
    local list = { name = C.SHOPPING_LIST, terms = {} }
    for _, name in ipairs(terms) do
      list.terms[#list.terms + 1] = { text = name, exact = true, noRecipes = true }
    end
    local ok, started, why = pcall(A.SearchList, list)
    if ok and started then
      if A.ShowPanel then
        pcall(A.ShowPanel)
      end
      if writCount == 1 then
        ns.Say(L["searching the auction house: 1 writ and the items they ask for (the materials for those you craft)."])
      else
        ns.Say(L["searching the auction house: %d writs and the items they ask for (the materials for those you craft)."]
          :format(writCount))
      end
      return true
    end
    if ok and why then
      ns.Say(why)
    end
  end
  local ok, started = pcall(BlizzardSearch, terms[1])
  if ok and started then
    if #terms > 1 then
      ns.Say(L["searching for %s; switch Codex's Auction House module on to search all %d names in turn."]:format(
        terms[1], #terms))
    end
    return true
  end
  return false
end
