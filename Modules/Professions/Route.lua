local addonName, ns = ...
local L = ns.L

local P = ns.professions

-- Professions module: the recipe table (RecipeData.lua, generated from Forever's DB2 by
-- tools/data/profession_recipes.py) and what is built on it: recipes as entries P.Evaluate can price (the trainer's
-- marks, Trainer.lua) and the leveling route ("cheapest way to skill X", RouteWindow.lua). Profit Sort's Route.lua
-- on Codex's prices and settings (P.db). No frames or events here.
local R = {}
P.Route = R

local cache = {}

-- The profession a skill line belongs to (a child line such as 2937 is Alchemy, 171).
function R.Line(skillLine)
  local data = P.RecipeData
  return skillLine and data and data.children[skillLine] or skillLine
end

local function Field(value)
  return value ~= "" and tonumber(value) or nil
end

-- A recipe of the table: { spellID, line, itemID, numMade, yellow, green, grey, ups, learn, cost, reagents =
-- { { itemID, count } } }, or nil. learn: the skill a trainer asks (-1 = learned with the profession, nil = no
-- trainer teaches it); a trainer the player opened (P.db.trainerRecipes) wins over the shipped numbers.
function R.Recipe(spellID)
  local recipe = cache[spellID]
  if recipe == nil then
    local text = P.RecipeData and P.RecipeData.recipes[spellID]
    recipe = false
    if text then
      local head, list = text:match("^([^|]*)|(.*)$")
      local f = {}
      for value in (head .. ","):gmatch("([^,]*),") do
        f[#f + 1] = value
      end
      recipe = {
        spellID = spellID, line = tonumber(f[1]), itemID = Field(f[2]), numMade = tonumber(f[3]) or 1,
        yellow = tonumber(f[4]) or 0, grey = tonumber(f[5]) or 0, ups = tonumber(f[6]) or 1,
        learn = Field(f[7]), cost = Field(f[8]), reagents = {},
      }
      if recipe.itemID == 0 then
        recipe.itemID = nil
      end
      -- the game's rule: green half-way between yellow and grey
      recipe.green = math.floor((recipe.yellow + recipe.grey) / 2)
      for itemID, count in list:gmatch("(%d+):(%d+)") do
        table.insert(recipe.reagents, { itemID = tonumber(itemID), count = tonumber(count) })
      end
    end
    cache[spellID] = recipe
  end
  if not recipe then
    return nil
  end
  local seen = P.db and P.db.trainerRecipes and P.db.trainerRecipes[spellID]
  if seen then
    recipe.learn, recipe.cost = seen.rank or recipe.learn, seen.cost or recipe.cost
  end
  return recipe
end

-- Every recipe spell ID of a profession (built once per line).
local byLine
function R.RecipesOf(line)
  if not byLine then
    byLine = {}
    for spellID, text in pairs(P.RecipeData and P.RecipeData.recipes or {}) do
      local recipeLine = tonumber(text:match("^(%d+)"))
      byLine[recipeLine] = byLine[recipeLine] or {}
      table.insert(byLine[recipeLine], spellID)
    end
    for _, list in pairs(byLine) do
      table.sort(list)
    end
  end
  return byLine[R.Line(line)] or {}
end

local function SpellName(spellID)
  if C_Spell and C_Spell.GetSpellName then
    local name = C_Spell.GetSpellName(spellID)
    if name then
      return name
    end
  end
  if GetSpellInfo then
    return (GetSpellInfo(spellID))
  end
  return nil
end

local function SpellIcon(spellID)
  if C_Spell and C_Spell.GetSpellTexture then
    return C_Spell.GetSpellTexture(spellID)
  end
  return GetSpellTexture and GetSpellTexture(spellID) or nil
end

-- A recipe as a provider entry (Providers.lua's shape) for P.Evaluate: names and icons from the game.
function R.Entry(spellID)
  local recipe = R.Recipe(spellID)
  if not recipe then
    return nil
  end
  local entry = {
    key = spellID, spellID = spellID, itemID = recipe.itemID, numMade = recipe.numMade, numAvailable = 0,
    name = SpellName(spellID) or P.ItemName(recipe.itemID) or ("spell:" .. spellID),
    icon = SpellIcon(spellID), reagents = {},
  }
  if recipe.itemID and C_Item and C_Item.GetItemIconByID then
    entry.icon = C_Item.GetItemIconByID(recipe.itemID) or entry.icon
  end
  for _, reagent in ipairs(recipe.reagents) do
    table.insert(entry.reagents, { itemID = reagent.itemID, count = reagent.count })
  end
  return entry
end

-- The colour of a recipe at a skill ("optimal" orange, "medium" yellow, "easy" green, "trivial" grey), as the
-- profession window names them (Providers.lua).
function R.Color(recipe, skill)
  if skill >= recipe.grey then
    return "trivial"
  elseif skill >= recipe.green then
    return "easy"
  elseif skill >= recipe.yellow then
    return "medium"
  end
  return "optimal"
end

-- Chance of a skill point per craft: an estimate with the classic formula. Certain while orange, then falling in
-- a straight line from yellow to nothing at grey: (grey - skill) / (grey - yellow).
function R.Chance(recipe, skill)
  if recipe.grey <= 0 or skill >= recipe.grey then
    return 0
  elseif skill < recipe.yellow or recipe.grey <= recipe.yellow then
    return 1
  end
  return (recipe.grey - skill) / (recipe.grey - recipe.yellow)
end

-- Known recipes ------------------------------------------------------------------------------------------------

-- [skill line] = { [recipe spell ID] = true } on this character's record (CodexDB.professions.characters)
local function KnownStore()
  local me = P.Me()
  me.known = me.known or {}
  return me.known
end

-- Notes the recipes of your own profession window (the modern window's keys are the recipes' spell IDs).
function R.RememberKnown(entries, line)
  line = R.Line(line)
  if not line then
    return
  end
  local known = {}
  for _, entry in ipairs(entries) do
    if type(entry.key) == "number" and R.Recipe(entry.key) then
      known[entry.key] = true
    end
  end
  if next(known) then
    KnownStore()[line] = known
  end
end

-- The open profession window's skill line (the modern window: the base profession's ID), or nil.
function R.OpenLine()
  local info = C_TradeSkillUI and C_TradeSkillUI.GetBaseProfessionInfo and C_TradeSkillUI.GetBaseProfessionInfo()
  if type(info) ~= "table" then
    return nil
  end
  return R.Line(P.Number(info.parentProfessionID) or P.Number(info.professionID))
end

-- Whether this character knows a recipe (from its last own profession window; recipes learned with the
-- profession count while that window was never opened).
function R.Knows(line, spellID)
  local known = KnownStore()[R.Line(line)]
  if known then
    return known[spellID] == true
  end
  local recipe = R.Recipe(spellID)
  return recipe ~= nil and recipe.learn == -1
end

function R.HasKnownList(line)
  return KnownStore()[R.Line(line)] ~= nil
end

-- Your professions that have recipes in the table: { { line, name, icon, skill, max } } (GetProfessionInfo).
function R.Professions()
  local list = {}
  if type(GetProfessions) ~= "function" or type(GetProfessionInfo) ~= "function" then
    return list
  end
  -- (GetProfessions returns prof1, prof2, archaeology, fishing, cooking, first aid: nil where one is missing)
  local indexes = { GetProfessions() }
  for slot = 1, select("#", GetProfessions()) do
    local index = indexes[slot]
    if index then
      local ok, name, icon, skill, max, _, _, skillLine = pcall(GetProfessionInfo, index)
      local line = ok and R.Line(P.Number(skillLine))
      if line and #R.RecipesOf(line) > 0 then
        table.insert(list, { line = line, name = name, icon = icon, skill = P.Number(skill) or 0,
          max = P.Number(max) or 0 })
      end
    end
  end
  return list
end

-- The default target: 25 points up, at most the profession's cap (when the cap is above the skill).
function R.DefaultTarget(skill, max)
  local target = skill + 25
  if max and max > skill and target > max then
    target = max
  end
  return target
end

-- The route ------------------------------------------------------------------------------------------------------

-- The cheapest way from skill `from` to `to` in a profession with recipes you know or can learn at a trainer.
-- Per skill point it picks the recipe with the lowest expected cost of that point: the craft cost (make or buy,
-- as the profit list prices it) / skill-up chance, plus, for a recipe still to learn, its training cost spread
-- over the points it can give before it turns green. Consecutive points of one recipe make a step.
-- Returns { steps = { { spellID, entry, name, icon, from, to, crafts, unit, cost, train, trainer, missing,
-- color } }, total, train, gap (the skill where no recipe gives points any more), known (a known-recipe list
-- exists) }. Owned free: reagents you have lower the steps' cost, used up step by step.
function R.Plan(line, from, to)
  line = R.Line(line)
  local plan = { steps = {}, total = 0, train = 0, known = R.HasKnownList(line), from = from, to = to }
  local candidates, entries = {}, {}
  for _, spellID in ipairs(R.RecipesOf(line)) do
    local recipe = R.Recipe(spellID)
    local known = R.Knows(line, spellID)
    local trainer = not known and recipe.learn and recipe.learn > 0
    if recipe.grey > 0 and recipe.grey > from and (known or trainer) then
      local entry = R.Entry(spellID)
      table.insert(entries, entry)
      table.insert(candidates, { recipe = recipe, entry = entry, known = known, learnAt = known and 0 or recipe.learn })
    end
  end
  local crafts = P.db and P.db.craftReagents and P.BuildCraftIndex(entries) or nil
  for _, candidate in ipairs(candidates) do
    P.Evaluate(candidate.entry, false, crafts, true)
    candidate.unit = candidate.entry.fullCost or 0
    candidate.missing = candidate.entry.fullCostMissing or false
  end

  local learned, points = {}, {}
  for skill = from, to - 1 do
    local best, bestScore, bestMissing
    for _, candidate in ipairs(candidates) do
      local chance = R.Chance(candidate.recipe, skill)
      if chance > 0 and candidate.learnAt <= skill then
        local score = candidate.unit / (chance * candidate.recipe.ups)
        if not candidate.known and not learned[candidate] then
          local span = math.max(1, math.min(to, candidate.recipe.green) - skill)
          score = score + (candidate.recipe.cost or 0) / span
        end
        -- priced recipes first: a reagent without a price makes the cost look too low
        if not best or (bestMissing and not candidate.missing)
          or (bestMissing == candidate.missing and score < bestScore) then
          best, bestScore, bestMissing = candidate, score, candidate.missing
        end
      end
    end
    if not best then
      plan.gap = skill
      break
    end
    learned[best] = true
    points[#points + 1] = { candidate = best, skill = skill,
      crafts = 1 / (R.Chance(best.recipe, skill) * best.recipe.ups) }
  end

  -- consecutive points of one recipe make a step
  local stock = {}
  local ownedFree = P.db and P.db.ownedFree
  local trained = {}
  for _, point in ipairs(points) do
    local step = plan.steps[#plan.steps]
    if not step or step.candidate ~= point.candidate then
      local candidate = point.candidate
      step = { candidate = candidate, spellID = candidate.recipe.spellID, entry = candidate.entry,
        name = candidate.entry.name, icon = candidate.entry.icon, from = point.skill, to = point.skill,
        expected = 0, trainer = not candidate.known, missing = candidate.missing,
        color = R.Color(candidate.recipe, point.skill) }
      if step.trainer and not trained[candidate] then
        trained[candidate] = true
        step.train = candidate.recipe.cost
      end
      table.insert(plan.steps, step)
    end
    step.to = point.skill + 1
    step.expected = step.expected + point.crafts
  end
  for _, step in ipairs(plan.steps) do
    step.crafts = math.max(1, math.ceil(step.expected - 1e-6))
    step.unit = step.candidate.unit
    local cost = 0
    for _, reagent in ipairs(step.entry.reagents) do
      local need = reagent.count * step.crafts
      if ownedFree and reagent.itemID then
        if stock[reagent.itemID] == nil then
          stock[reagent.itemID] = P.OwnedCount(reagent.itemID)
        end
        local used = math.min(stock[reagent.itemID], need)
        stock[reagent.itemID] = stock[reagent.itemID] - used
        need = need - used
      end
      cost = cost + (reagent.unitPrice or 0) * need
    end
    step.cost = math.floor(cost + 0.5)
    plan.total = plan.total + step.cost + (step.train or 0)
    plan.train = plan.train + (step.train or 0)
    step.candidate = nil
  end
  return plan
end

-- Puts a route's crafts on the craft queue and writes the Codex shopping list from it (Data.lua). What the last
-- route queued (P.db.routeQueued = { [recipe name] = crafts }) is taken off first, so clicking again or shopping for
-- a new plan never stacks; crafts the player queued by hand stay.
function R.Shop(plan)
  if not (plan and #plan.steps > 0) then
    ns.Say(L["the route has no crafts to shop for."])
    return
  end
  local mine = P.db.routeQueued or {}
  for name, crafts in pairs(mine) do
    P.ChangeQueue({ name = name, reagents = {} }, -crafts)
  end
  mine = {}
  P.db.routeQueued = mine
  for _, step in ipairs(plan.steps) do
    P.ChangeQueue(step.entry, step.crafts)
    mine[step.entry.name] = (mine[step.entry.name] or 0) + step.crafts
  end
  P.CreateShoppingList()
  if P.UpdatePanel then
    P.UpdatePanel()
  end
end
