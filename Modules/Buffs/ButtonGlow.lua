local _, root = ...
-- Buff Tracker's ns, or Codex's codex.buffs (its `codex` field is Codex's ns): this file is the same in both
local inCodex = type(root.buffs) == "table" and root.buffs.codex == root
local ns = inCodex and root.buffs or root

-- Glow on your own action buttons (2026-12-20, the user's "do all" of the CurseForge suggestions; Glowing Bars does
-- this): while a tracked buff is known missing (not unknown, not unwanted, its rules apply here, mode not "When
-- active"), every action button that would give it glows: a spell of the buff's name (every rank; its group or
-- Greater version too, ns.BuffSiblings), its item (ns.ItemFor, or a bag item whose use spell has the buff's name),
-- for a weapon enchant entry its attached item, else a known weapon coating (ns.COATINGS) and the shaman's weapon
-- imbues. Buttons: Blizzard's bars, Bartender4 (LibActionButton's own state) and Dominos.
-- The glow is a plain frame of ours on the button (never ActionButtonSpellAlertManager: Blizzard's buttons read
-- its state, taint), made out of combat; in a fight only its alpha and its pulse change. The buttons' actions are
-- read again a frame after slot / page / bonus bar / form changes, as Codex's ProcGlow does. Option `buttonGlow`.

local BAR_BUTTONS = { "ActionButton", "MultiBarBottomLeftButton", "MultiBarBottomRightButton", "MultiBarRightButton",
  "MultiBarLeftButton", "MultiBar5Button", "MultiBar6Button", "MultiBar7Button" } -- 12 each (forever Blizzard_ActionBar)
local ADDON_BUTTONS = { { "BT4Button", 180 }, { "DominosActionButton", 180 } } -- (Bartender4 bars 13-15: 121-180)

-- A colour of its own (Codex's proc glow is gold by default): a cool blue, "something to put on".
ns.GLOW_COLOR = { 0.35, 0.8, 1 }
-- Shaman weapon imbues (any rank: matched by the client's name of these IDs, Forever's ClassSpells table):
-- Rockbiter, Flametongue, Frostbrand, Windfury Weapon.
ns.IMBUE_SPELLS = { 8018, 8024, 8033, 8232 }
-- Weapon coatings: sharpening stones, weightstones, oils and poisons. Forever's consumable subclass 8 also holds
-- fishing lures, Bag of Marbles, Bogling Root and the rune items, so it is no test. These are the subclass-8 items of
-- Forever's Item table (build 1.60.1.71542) whose use spell enchants a weapon for a while (SpellEffect 54, poisons
-- 360) and whose ItemSparse name is a stone, oil or poison (wago.tools wowf: Item, ItemSparse, ItemXItemEffect,
-- ItemEffect, SpellEffect).
ns.COATINGS = { [2862] = true, [2863] = true, [2871] = true, [2892] = true, [2893] = true, [3239] = true,
  [3240] = true, [3241] = true, [3775] = true, [3776] = true, [3824] = true, [3829] = true, [5237] = true,
  [6947] = true, [6949] = true, [6950] = true, [6951] = true, [7964] = true, [7965] = true, [8926] = true,
  [8927] = true, [8928] = true, [8984] = true, [8985] = true, [9186] = true, [10918] = true, [10920] = true,
  [10921] = true, [10922] = true, [12404] = true, [12643] = true, [18262] = true, [20744] = true, [20745] = true,
  [20748] = true, [20749] = true, [20750] = true, [20844] = true, [23122] = true, [23123] = true, [217345] = true,
  [217346] = true, [217347] = true, [226374] = true, [234444] = true, [287978] = true, [287980] = true }

ns.GLOW_EVENTS = { "ACTIONBAR_SLOT_CHANGED", "ACTIONBAR_PAGE_CHANGED", "UPDATE_BONUS_ACTIONBAR",
  "UPDATE_OVERRIDE_ACTIONBAR", "UPDATE_SHAPESHIFT_FORM", "PLAYER_ENTERING_WORLD", "SPELLS_CHANGED",
  "BAG_UPDATE_DELAYED", "PLAYER_REGEN_ENABLED" }

local slots          -- { { button, spell = lower name } or { button, item = id, use = lower spell, coating } }
local glows = {}     -- [button] = our glow frame
local queued, waiting = false, false
local labHooked = false
local imbueNames -- lower names of the imbues you know (built on use, again after SPELLS_CHANGED)

local function Plain(value)
  if value == nil or (issecretvalue and issecretvalue(value)) then
    return nil
  end
  return value
end

local function Locked()
  return InCombatLockdown and InCombatLockdown() or false
end

local function SpellName(id)
  if type(id) ~= "number" then
    return nil
  end
  local name
  if C_Spell and C_Spell.GetSpellName then
    local ok, value = pcall(C_Spell.GetSpellName, id)
    name = ok and Plain(value) or nil
  end
  if not name and GetSpellInfo then
    local ok, value = pcall(GetSpellInfo, id)
    name = ok and Plain(value) or nil
  end
  return type(name) == "string" and name ~= "" and name or nil
end

local function ItemUseSpell(id)
  local get = (C_Item and C_Item.GetItemSpell) or GetItemSpell
  if not get then
    return nil
  end
  local ok, name = pcall(get, id)
  name = ok and Plain(name) or nil
  return type(name) == "string" and name:lower() or nil
end

-- What a button holds: "spell", spell ID / "item", item ID / nil.
local function ButtonAction(button)
  -- LibActionButton (Bartender4) keeps its own state: a spell or item button has no action slot
  local kind, value = Plain(rawget(button, "_state_type")), Plain(rawget(button, "_state_action"))
  if kind == "spell" then
    return "spell", tonumber(value)
  elseif kind == "item" then
    return "item", tonumber(value) or tonumber(tostring(value or ""):match("item:(%d+)"))
  end
  local slot = kind == "action" and tonumber(value) or tonumber(Plain(rawget(button, "action")))
  if not slot or type(GetActionInfo) ~= "function" then
    return nil
  end
  local ok, actionType, id, sub = pcall(GetActionInfo, slot)
  actionType, id, sub = Plain(actionType), Plain(id), Plain(sub)
  if not ok or not actionType then
    return nil
  end
  if actionType == "spell" or (actionType == "macro" and sub == "spell") then
    return "spell", tonumber(id)
  elseif actionType == "item" then
    return "item", tonumber(id)
  end
  return nil
end

-- Every action button there is: Blizzard's bars, then Bartender4's and Dominos' (only those that exist).
function ns.GlowButtons()
  local list = {}
  local function Add(button)
    if type(button) == "table" and type(button.GetObjectType) == "function" then
      list[#list + 1] = button
    end
  end
  for _, prefix in ipairs(BAR_BUTTONS) do
    for index = 1, 12 do
      Add(_G[prefix .. index])
    end
  end
  for _, addon in ipairs(ADDON_BUTTONS) do
    for index = 1, addon[2] do
      Add(_G[addon[1] .. index])
    end
  end
  return list
end

-- Reads what each button holds (reading only: fine in combat).
function ns.GlowScan()
  queued = false
  local list = {}
  for _, button in ipairs(ns.GlowButtons()) do
    local kind, id = ButtonAction(button)
    if kind == "spell" then
      local name = SpellName(id)
      if name then
        list[#list + 1] = { button = button, spell = name:lower() }
      end
    elseif kind == "item" and id then
      list[#list + 1] = { button = button, item = id, use = ItemUseSpell(id), coating = ns.COATINGS[id] or false }
    end
  end
  slots = list
end

local function QueueScan()
  if queued then
    return
  end
  queued = true
  local function Run()
    ns.GlowScan()
    ns.UpdateButtonGlow()
  end
  if C_Timer and C_Timer.After then
    C_Timer.After(0, Run) -- a frame later: the bars have laid out the new page by then
  else
    Run()
  end
end

-- Bartender4's buttons change pages through their own state drivers, without the game's bar events.
local function HookLAB()
  if labHooked or not LibStub then
    return
  end
  local ok, lab = pcall(LibStub, "LibActionButton-1.0", true)
  if not (ok and type(lab) == "table" and type(lab.RegisterCallback) == "function") then
    return
  end
  labHooked = true
  local owner = {}
  for _, callback in ipairs({ "OnButtonUpdate", "OnButtonContentsChanged" }) do
    pcall(lab.RegisterCallback, owner, callback, QueueScan)
  end
end

-- The shaman weapon imbues you know, lower case (cached until SPELLS_CHANGED).
function ns.KnownImbues()
  if not imbueNames then
    imbueNames = {}
    for _, id in ipairs(ns.IMBUE_SPELLS) do
      local name = SpellName(id)
      if name and ns.KnowsSpell(name) then
        imbueNames[#imbueNames + 1] = name:lower()
      end
    end
  end
  return imbueNames
end

-- A tracked entry that should make its buttons glow now.
function ns.GlowWanted(entry)
  if entry.mode == "active" then
    return false
  end
  local state = ns.StateOf(entry)
  if not (state and state.known) or state.active then
    return false
  end
  if not ns.ConditionsMet(ns.EntryConditions(entry)) then
    return false
  end
  return not ns.Unwanted(entry, state)
end

-- What may glow now: spells / item IDs / use spells -> entry, and the weapon entry a coating serves.
function ns.GlowTargets()
  local targets = { spells = {}, items = {}, uses = {}, coating = nil }
  for _, entry in ipairs(ns.db.tracked) do
    if ns.GlowWanted(entry) then
      local item = ns.ItemFor(entry)
      if item then
        targets.items[item] = targets.items[item] or entry
      end
      if entry.slot then
        if not entry.item then
          targets.coating = targets.coating or entry
          for _, name in ipairs(ns.KnownImbues()) do
            targets.spells[name] = targets.spells[name] or entry
          end
        end
      elseif not entry.kind then
        local key = entry.name:lower()
        targets.spells[key] = targets.spells[key] or entry
        targets.uses[key] = targets.uses[key] or entry
        for _, other in ipairs(ns.BuffSiblings(entry.name) or {}) do
          targets.spells[other] = targets.spells[other] or entry
        end
      end
    end
  end
  return targets
end

local function Match(slot, targets)
  if slot.spell then
    return targets.spells[slot.spell]
  end
  return targets.items[slot.item] or (slot.use and targets.uses[slot.use]) or (slot.coating and targets.coating) or nil
end

-- The glow: soft bands round the button and a line on its edge, pulsing.
local function MakeGlow(button)
  local glow = CreateFrame("Frame", nil, button)
  glow:SetPoint("TOPLEFT", button, "TOPLEFT", -4, 4)
  glow:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", 4, -4)
  glow:SetFrameLevel((button:GetFrameLevel() or 0) + 6)
  glow:EnableMouse(false)
  local pulse = CreateFrame("Frame", nil, glow)
  pulse:SetAllPoints()
  local r, g, b = ns.GLOW_COLOR[1], ns.GLOW_COLOR[2], ns.GLOW_COLOR[3]
  local function Band(inset, thick, alpha)
    local sides = {
      { "TOPLEFT", "TOPRIGHT", inset, -inset, -inset, -inset - thick },
      { "BOTTOMLEFT", "BOTTOMRIGHT", inset, inset + thick, -inset, inset },
      { "TOPLEFT", "BOTTOMLEFT", inset, -inset - thick, inset + thick, inset + thick },
      { "TOPRIGHT", "BOTTOMRIGHT", -inset - thick, -inset - thick, -inset, inset + thick },
    }
    for _, side in ipairs(sides) do
      local texture = pulse:CreateTexture(nil, "OVERLAY")
      texture:SetColorTexture(r, g, b, alpha)
      texture:SetPoint("TOPLEFT", pulse, side[1], side[3], side[4])
      texture:SetPoint("BOTTOMRIGHT", pulse, side[2], side[5], side[6])
    end
  end
  Band(0, 2, 0.25) -- the halo outside the button
  Band(2, 2, 0.55)
  Band(4, 2, 1) -- on the button's edge
  local anim = pulse:CreateAnimationGroup()
  anim:SetLooping("BOUNCE")
  local fade = anim:CreateAnimation("Alpha")
  fade:SetFromAlpha(1)
  fade:SetToAlpha(0.3)
  fade:SetDuration(0.7)
  glow.anim = anim
  glow:SetAlpha(0)
  glow.lit = false
  glow:Show()
  glows[button] = glow
  return glow
end

local function SetLit(glow, on)
  if glow.lit == on then
    return
  end
  glow.lit = on
  glow:SetAlpha(on and 1 or 0) -- (alpha only: the same in and out of combat)
  if on then
    glow.anim:Play()
  else
    glow.anim:Stop()
  end
end

-- Lights the buttons of the buffs missing now (Display.lua calls it after every redraw; fine in combat).
function ns.UpdateButtonGlow()
  if not ns.db then
    return
  end
  local on = ns.db.buttonGlow ~= false
  local lit = {}
  if on then
    HookLAB()
    if not slots then
      ns.GlowScan()
    end
    local targets = ns.GlowTargets()
    waiting = false
    for _, slot in ipairs(slots) do
      local entry = Match(slot, targets)
      if entry and not lit[slot.button] then
        local glow = glows[slot.button]
        if not glow and not Locked() then
          glow = MakeGlow(slot.button)
        end
        if glow then
          lit[slot.button] = entry
        else
          waiting = true -- made after the fight (PLAYER_REGEN_ENABLED)
        end
      end
    end
  end
  for button, glow in pairs(glows) do
    SetLit(glow, lit[button] ~= nil)
  end
  ns.glowLit = lit -- (tests, /btrack debug: button -> entry)
end

-- The host's event frame (Events.lua / Codex Module.lua) sends ns.GLOW_EVENTS here.
function ns.GlowEvent(event)
  if not ns.db or ns.db.buttonGlow == false then
    return
  end
  if event == "SPELLS_CHANGED" then
    imbueNames = nil
  end
  if event == "PLAYER_REGEN_ENABLED" then
    if waiting then
      ns.UpdateButtonGlow()
    end
    return
  end
  QueueScan()
end

function ns.SetButtonGlow(on)
  ns.db.buttonGlow = on and true or false
  if on then
    slots = nil -- read the bars again: they may have changed while it was off
  end
  ns.UpdateButtonGlow()
end
