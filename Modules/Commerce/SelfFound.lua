local _, ns = ...
local C = ns.commerce or ns
local L = ns.L

-- Self-Found mode (2026-12-24, the user's request): Self-Found characters can't use the auction house, mail or trade,
-- so writs and crates are ranked by what this character can gather or craft instead of by prices. On by itself on a
-- Self-Found character (C_PlayerInfo.IsSelfFoundActive), or with the option, saved per character. While it is on, the addon
-- shows no auction prices and makes no buy lists.
-- This file and SelfFoundData.lua (generated: tools/data/self_found.py) are the same, byte for byte, in Tylesser -
-- Commerce Authority and in Codex's Modules/Commerce. C is ns there, ns.commerce in Codex.
--
-- How an item can be had ("work"): { status, how, line, why, have, need, share, parts }
--   status  "have" (in your bags), "now" (craft it from your bags), "can" (yours to gather, find or craft),
--           "no" (`why`: the profession, skill or recipe you lack)
--   how     "craft", "gather", "find" (drops and vendors: no profession needed)
--   share   how much of it your bags hold already, 0 to 1 (materials count)
--   parts   for a craft: the materials, { itemID, work } each

local RANK = { have = 4, now = 3, can = 2, no = 1 }
local GOLD, GREEN, GREY, WHITE = { 1, 0.82, 0 }, { 0.25, 1, 0.25 }, { 0.6, 0.6, 0.6 }, { 1, 1, 1 }

-- True when fn(...) answers a readable `true`.
local function Yes(fn, ...)
  if type(fn) ~= "function" then
    return false
  end
  local ok, result = pcall(function(...)
    return fn(...) == true
  end, ...)
  return ok and result
end

function C.IsSelfFoundCharacter()
  return Yes(C_PlayerInfo and C_PlayerInfo.IsSelfFoundActive)
end

-- The option, for this character only: kept with its goals (goals.characters, so it stays out of Codex's profiles).
function C.SelfFoundOption()
  return C.Goal("selfFound") ~= nil
end

function C.SetSelfFoundOption(on)
  C.SetGoal("selfFound", on and { on = true } or nil)
  C.InvalidateCheapest()
end

function C.SelfFound()
  return C.SelfFoundOption() or C.IsSelfFoundCharacter()
end

-- Professions ------------------------------------------------------------------------------------------------

-- skill line -> English name (the last fallback) and the apprentice spell, which carries the client's name
local LINES = {
  [171] = { "Alchemy", 2259 }, [164] = { "Blacksmithing", 2018 }, [202] = { "Engineering", 4036 },
  [165] = { "Leatherworking", 2108 }, [197] = { "Tailoring", 3908 }, [333] = { "Enchanting", 7411 },
  [186] = { "Mining", 2575 }, [182] = { "Herbalism", 2366 }, [393] = { "Skinning", 8613 },
  [356] = { "Fishing", 7620 },
}

local lineNames = {}
local function LineName(line)
  if lineNames[line] then
    return lineNames[line]
  end
  local function Ask(fn)
    local ok, name = pcall(fn, line)
    if ok and type(name) == "string" and (not canaccessvalue or canaccessvalue(name)) and name ~= "" then
      return name
    end
  end
  local name = C_TradeSkillUI and C_TradeSkillUI.GetTradeSkillDisplayName and Ask(C_TradeSkillUI.GetTradeSkillDisplayName)
    or C_Spell and C_Spell.GetSpellName and LINES[line] and Ask(function() return C_Spell.GetSpellName(LINES[line][2]) end)
  if name then
    lineNames[line] = name
    return name
  end
  return LINES[line] and LINES[line][1] or "?"
end

-- { [skill line] = skill } of this character, gathering professions included.
function C.SelfFoundSkills()
  local byName, skills = {}, {}
  for line, info in pairs(LINES) do
    byName[LineName(line)] = line
    byName[info[1]] = line
  end
  local function Note(line, name, skill)
    line = LINES[line] and line or byName[name]
    if line then
      skills[line] = tonumber(skill) or 0
    end
  end
  if GetProfessions and GetProfessionInfo then
    local list = { GetProfessions() }
    for slot = 1, 6 do -- (an empty slot is nil: ipairs would stop there)
      if list[slot] then
        local ok, name, _, skill, _, _, _, line = pcall(GetProfessionInfo, list[slot])
        if ok and name then
          Note(line, name, skill)
        end
      end
    end
  end
  if next(skills) == nil and GetNumSkillLines and GetSkillLineInfo then
    for index = 1, GetNumSkillLines() do
      local name, isHeader, _, skill = GetSkillLineInfo(index)
      if name and not isHeader then
        Note(nil, name, skill)
      end
    end
  end
  return skills
end

-- Recipes ------------------------------------------------------------------------------------------------------

-- SELF_MAKE's strings, read once: { { spell, line, learn (nil: no trainer), made, reagents = { { itemID, count } } } }
local recipes = {}
local function RecipesFor(itemID)
  local list = recipes[itemID]
  if list == nil then
    list = false
    for _, text in ipairs(C.SELF_MAKE[itemID] or {}) do
      local spell, line, learn, made, parts = text:match("^(%d+),(%d+),(%-?%d*),(%d+)|(.+)$")
      local recipe = { itemID = itemID, spell = tonumber(spell), line = tonumber(line), learn = tonumber(learn),
        made = tonumber(made), reagents = {} }
      for id, count in parts:gmatch("(%d+):(%d+)") do
        recipe.reagents[#recipe.reagents + 1] = { tonumber(id), tonumber(count) }
      end
      list = list or {}
      list[#list + 1] = recipe
    end
    recipes[itemID] = list
  end
  return list or nil
end

-- Whether this character knows a recipe: the game's own answer, else what the crafting list of Profit Sort or Codex
-- has seen this character make, else it came with the profession.
local function KnowsRecipe(recipe, skills)
  if not skills[recipe.line] then
    return false
  end
  if recipe.learn == -1 or Yes(IsPlayerSpell, recipe.spell) or Yes(IsSpellKnown, recipe.spell)
    or Yes(C_SpellBook and C_SpellBook.IsSpellKnown, recipe.spell) then
    return true
  end
  if C_TradeSkillUI and Yes(function()
    local info = C_TradeSkillUI.GetRecipeInfo(recipe.spell)
    return info ~= nil and info.learned
  end) then
    return true
  end
  local products = ProfitSortCharDB and ProfitSortCharDB.products
  if type(products) == "table" and products[recipe.itemID] then
    return true
  end
  local P = ns.professions
  return Yes(P and P.CraftInfo and function()
    local craft = P.CraftInfo(recipe.itemID)
    return craft ~= nil and craft.mine
  end)
end

-- "Mining 125", "Mining" or "a recipe you don't know": what a "no" is missing.
local function Missing(line, skill, needed)
  if not skill then
    return (needed or 0) > 1 and ("%s %d"):format(LineName(line), needed) or LineName(line)
  elseif (needed or 0) > skill then
    return ("%s %d"):format(LineName(line), needed)
  end
end

-- Your skills and the recipes asked for so far, kept for KEEP seconds: the window refreshes twice a second at most and
-- asks for hundreds of recipes. C.InvalidateCheapest drops it together with the rankings.
local KEEP = 10
local context, contextTime
local writCache, crateCache = {}, {} -- { counts, time, list }

local function Now()
  return GetTime and GetTime() or 0
end

local function Context()
  if not context or Now() - contextTime > KEEP then
    context, contextTime = { skills = C.SelfFoundSkills(), known = {} }, Now()
  end
  return context
end

function C.InvalidateSelfFound()
  context, writCache, crateCache = nil, {}, {}
end

-- The ranking worked out before while the bags hold the same (scrolling the lists).
local function Kept(cache, counts)
  if not cache.list or Now() - cache.time > KEEP then
    return nil
  elseif cache.counts ~= counts then
    for itemID, count in pairs(counts) do
      if cache.counts[itemID] ~= count then
        return nil
      end
    end
    for itemID in pairs(cache.counts) do
      if counts[itemID] == nil then
        return nil
      end
    end
  end
  return cache.list
end

local function Better(a, b)
  if not b then
    return true
  elseif RANK[a.status] ~= RANK[b.status] then
    return RANK[a.status] > RANK[b.status]
  elseif a.status == "no" and a.yours ~= b.yours then
    return a.yours == true -- of two things you can't do, the one in a profession you have
  end
  return a.share > b.share
end

-- How `amount` of an item can be had with `pool` ({ [itemID] = count }, what it uses is taken out). `path` holds the
-- items being made above this one: transmutes run in circles.
local function Work(itemID, amount, pool, context, path)
  local have = math.min(pool[itemID] or 0, amount)
  if have > 0 then
    pool[itemID] = pool[itemID] - have
  end
  local base = { itemID = itemID, need = amount, have = have }
  if have >= amount then
    base.status, base.share = "have", 1
    return base
  end
  local best, bestPool
  local function Offer(work, workPool)
    if Better(work, best) then
      best, bestPool = work, workPool
    end
  end
  local owned = have / amount
  local source = C.SELF_GATHER[itemID]
  local list = RecipesFor(itemID)
  if source then
    local skill = context.skills[source[1]]
    local missing = Missing(source[1], skill, source[2])
    Offer({ status = missing and "no" or "can", how = "gather", line = source[1], why = missing,
      yours = skill ~= nil, share = owned })
  elseif not list or C.SELF_DROPS[itemID] then
    Offer({ status = "can", how = "find", share = owned })
  end
  for _, recipe in ipairs(list or {}) do
    local known = context.known[recipe.spell]
    if known == nil then
      known = KnowsRecipe(recipe, context.skills)
      context.known[recipe.spell] = known
    end
    if not known then
      Offer({ status = "no", how = "craft", line = recipe.line, yours = context.skills[recipe.line] ~= nil,
        why = Missing(recipe.line, context.skills[recipe.line], recipe.learn) or L["a recipe you don't know"],
        share = owned })
    elseif not (path and path[itemID]) then
      local trial = setmetatable({}, { __index = pool })
      local crafts = math.ceil((amount - have) / math.max(recipe.made, 1))
      local work = { status = "now", how = "craft", line = recipe.line, yours = true, parts = {} }
      local inner = setmetatable({ [itemID] = true }, { __index = path })
      local sum = 0
      for _, reagent in ipairs(recipe.reagents) do
        local part = Work(reagent[1], reagent[2] * crafts, trial, context, inner)
        work.parts[#work.parts + 1] = part
        sum = sum + part.share
        if RANK[part.status] < RANK[work.status] then
          work.status, work.why = part.status, part.why
        end
      end
      work.share = owned + (1 - owned) * sum / math.max(#recipe.reagents, 1)
      Offer(work, trial)
    end
  end
  best = best or { status = "no", how = "craft", why = L["a recipe you don't know"], share = owned }
  for key, count in pairs(bestPool or {}) do
    pool[key] = count
  end
  best.itemID, best.need, best.have = itemID, amount, have
  return best
end

-- How `amount` of an item can be had with what your bags hold (counts from C.BagCounts).
function C.SelfFoundWork(itemID, amount, counts, mine)
  return Work(itemID, amount, setmetatable({}, { __index = counts or C.BagCounts() }), mine or Context())
end

-- Text -----------------------------------------------------------------------------------------------------------

-- "in your bags", "craft it now", "you can craft it, 40%", "needs Mining 125". Returns the text and its color.
function C.SelfFoundText(work)
  if work.status == "have" then
    return L["in your bags"], GREEN
  elseif work.status == "now" then
    return L["craft it now"], GREEN
  elseif work.status == "no" then
    return L["needs %s"]:format(work.why or "?"), GREY
  end
  local text = work.how == "craft" and L["you can craft it"] or work.how == "gather" and L["you can gather it"]
    or L["drops or vendors"]
  local percent = math.floor(work.share * 100)
  return percent > 0 and ("%s, %d%%"):format(text, percent) or text, GOLD
end

function C.SelfFoundColored(work)
  local text, color = C.SelfFoundText(work)
  local function Byte(value)
    return math.floor(value * 255 + 0.5)
  end
  return ("|cff%02x%02x%02x%s|r"):format(Byte(color[1]), Byte(color[2]), Byte(color[3]), text)
end

-- Tooltip lines for one item: how you get it, then the materials of a craft ("12/20 Iron Bar: you can gather it").
-- Add(text, color).
function C.SelfFoundLines(work, Add)
  local text, color = C.SelfFoundText(work)
  Add("  " .. L["Self-Found: %s"]:format(text), color)
  for _, part in ipairs(work.parts or {}) do
    local how, partColor = C.SelfFoundText(part)
    Add(("    %d/%d %s: %s"):format(part.have, part.need, C.ItemName(part.itemID) or "?", how),
      partColor == GOLD and WHITE or partColor)
  end
end

-- Rankings -------------------------------------------------------------------------------------------------------

local function Sorted(list, value)
  table.sort(list, function(a, b)
    if RANK[a.work.status] ~= RANK[b.work.status] then
      return RANK[a.work.status] > RANK[b.work.status]
    elseif a.held ~= b.held then
      return a.held
    elseif a[value] ~= b[value] then
      return a[value] > b[value]
    elseif a.work.share ~= b.work.share then
      return a.work.share > b.work.share
    end
    return a.itemID < b.itemID
  end)
  return list
end

-- Every writ you can still turn in, by how you get its item: ready first, then what you can craft now, what you can
-- gather or craft, last what you lack a skill for; within each the writs you hold first, then the most reputation.
-- { { itemID / writID, rep, work, held }, ... }
function C.SelfFoundWrits(counts)
  counts = counts or C.BagCounts()
  local kept = Kept(writCache, counts)
  if kept then
    return kept
  end
  local mine, list = Context(), {}
  for writID = C.FOREVER_WRIT_FIRST, C.FOREVER_WRIT_LAST do
    local writ = C.WRITS[writID]
    local itemID = writ and C.WantedItem(writ)
    if itemID and not C.WritDone(writID) and select(2, C.WritLevel(writID)) then
      list[#list + 1] = { itemID = writID, writID = writID, rep = C.WritReputation(writID) or 0,
        held = (counts[writID] or 0) > 0, work = C.SelfFoundWork(itemID, C.WritCount(writID, writ), counts, mine) }
    end
  end
  writCache = { counts = counts, time = Now(), list = Sorted(list, "rep") }
  return writCache.list
end

-- Puts how you get each fill on the options of a crate (C.CrateFillOptions entries), the best first; for `crates`
-- of it (default 1).
function C.SelfFoundFills(options, counts, crates)
  counts = counts or C.BagCounts()
  local mine = Context()
  for index, option in ipairs(options) do
    option.cost, option.index = nil, index
    option.work = C.SelfFoundWork(option.itemID, option.count * (crates or 1), counts, mine)
  end
  table.sort(options, function(a, b)
    if RANK[a.work.status] ~= RANK[b.work.status] then
      return RANK[a.work.status] > RANK[b.work.status]
    elseif a.work.share ~= b.work.share then
      return a.work.share > b.work.share
    end
    return a.index < b.index
  end)
  return options
end

-- Every Waylaid Crate by its best fill, in the order of the writs (Favor instead of reputation).
-- { { itemID, name, info, favor, fill, options, work, held }, ... }
function C.SelfFoundCrates(counts)
  counts = counts or C.BagCounts()
  local kept = Kept(crateCache, counts)
  if kept then
    return kept
  end
  local list = {}
  for itemID, crate in pairs(C.CRATE_ITEMS) do
    local name = C.ItemName(itemID) or ("Waylaid Crate: %s %s"):format(crate[1], crate[2])
    local favor, _, info = C.CrateFavor(itemID, name)
    local options = favor and info and C.CrateFillOptions(info, counts) or {}
    if options[1] and options[1].work then
      list[#list + 1] = { itemID = itemID, name = name, info = info, favor = favor, fill = options[1],
        options = options, work = options[1].work, held = (counts[itemID] or 0) > 0 }
    end
  end
  crateCache = { counts = counts, time = Now(), list = Sorted(list, "favor") }
  return crateCache.list
end

-- Goals -----------------------------------------------------------------------------------------------------------

-- C.GoalWritPlan's Self-Found twin: the writs you can do yourself (not the ones in your bags, counted already).
function C.SelfFoundWritPlan(needed, counts)
  local plan = { picks = {}, rep = 0, cost = 0, groups = 0, mode = "self" }
  for _, entry in ipairs(C.SelfFoundWrits(counts)) do
    if plan.rep >= needed or entry.work.status == "no" then
      break
    end
    if not entry.held then
      plan.picks[#plan.picks + 1] = entry
      plan.rep = plan.rep + entry.rep
    end
  end
  plan.short = plan.rep < needed
  return plan
end

-- The crate with the most Favor among those you can fill yourself, or nil.
function C.SelfFoundBestCrate(counts)
  local best
  for _, entry in ipairs(C.SelfFoundCrates(counts)) do
    if entry.work.status ~= "no" and (not best or entry.favor > best.favor) then
      best = entry
    end
  end
  return best
end

-- The goal line of the window: "12 writs you can do yourself, 3,600 reputation", "8 x Waylaid Crate: ...".
function C.SelfFoundGoalText(kind, progress)
  if kind == "crates" then
    if progress.afterBags <= 0 then
      return "|cff40ff40" .. (progress.fills.crates > 0 and L["Your crates reach it once filled."]
        or L["The crates in your bags reach it: turn them in."]) .. "|r"
    elseif not progress.crate then
      return "|cff999999" .. L["No crate you can fill with your professions yet."] .. "|r"
    end
    return L["%d x %s"]:format(progress.count, progress.crate.name)
  end
  if progress.afterBags <= 0 then
    return "|cff40ff40" .. L["The writs in your bags reach it: turn them in."] .. "|r"
  end
  local plan = progress.plan
  if #plan.picks == 0 then
    return "|cff999999" .. L["No writ you can do with your professions yet."] .. "|r"
  end
  local text = L["%d writs you can do yourself, %s reputation"]:format(#plan.picks, C.Number(plan.rep))
  return plan.short and (text .. " |cffffd100" .. L["(not enough for the goal)"] .. "|r") or text
end

-- Why there is no buy list, for chat.
function C.SelfFoundNoBuyList()
  return L["Self-Found mode is on: no auction house, so no buy list."]
end
