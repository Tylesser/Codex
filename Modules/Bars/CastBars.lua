local addonName, ns = ...
local L = ns.L

-- Cast bar looks, part 3 (shared by Codex and Spellweave, see Styles.lua): the game's cast bars. The player's (PlayerCastingBarFrame, Blizzard_UIPanels_Game
-- Shared/CastingBarFrame.lua on the forever branch) keeps its logic, place and size; post hooks on its own methods
-- tell us what happens: HandleCastStart (a cast or channel began: pick its look, ticks, latency, the craft queue),
-- HandleCastDelayed (pushback), HandleInterruptOrSpellFailed (red, shake), PlayFinishAnim (the flash). Its own art
-- is hidden as Skins' cast bar style hides it (when the restyle is off too). Enemy bars (nameplates, the game's
-- target and focus bars; Codex's own unit frames through TylesserCodex.CastEnemy, which Codex's host sets in
-- OnEnabled) get the interrupt glow / stripes.

local CB = ns.castbars

CB.DEFAULTS = {
  mode = "simple", -- "simple", "ornate", "plain" or a look's key (CB.STYLES)
  particles = true, frame = true, ticks = true, latency = true, pushback = true, shake = true, flash = true,
  queue = true, enemyGlow = true, enemyStripes = true,
}

-- The art Blizzard draws round its cast bar (as Skins' CastBar.ART).
CB.ART = { "Border", "TextBorder", "Background", "DropShadow", "BorderShield", "Spark", "Flash", "ChargeFlash",
  "StandardGlow", "CraftGlow", "ChannelShadow", "Flakes01", "Flakes02", "Flakes03", "Shine", "EnergyGlow", "BaseGlow",
  "WispGlow", "Sparkles01", "Sparkles02", "InterruptGlow", "ChargeGlow" }

-- The settings: the host keeps them (CodexDB.castbars, SpellweaveDB.settings), filled with these defaults.
function CB.DB()
  return CB.HostDB(CB.DEFAULTS)
end

function CB.Opt(key)
  return CB.DB()[key]
end

function CB.Set(key, value)
  CB.DB()[key] = value
  if CB.running then
    CB.Restyle()
  end
  if CB.Changed then
    CB.Changed(key)
  end
end

local Readable = CB.Readable

local function Num(v)
  v = Readable(v)
  return type(v) == "number" and v or nil
end

local function Hook(object, method, fn)
  if type(object) == "table" and type(object[method]) == "function" then
    hooksecurefunc(object, method, function(...)
      local ok, err = pcall(fn, ...)
      if not ok then
        geterrorhandler()(err)
      end
    end)
    return true
  end
end

local function HideArt(bar)
  for _, key in ipairs(CB.ART) do
    local region = bar[key]
    if type(region) == "table" and region.SetAlpha and not region.codexCastHidden then
      region.codexCastHidden = true
      region:SetAlpha(0)
      if region.Hide then
        region:Hide()
        if region.Show then
          hooksecurefunc(region, "Show", function(self)
            self:Hide()
          end)
        end
      end
    end
  end
end

-- The player's bar -------------------------------------------------------------------------------------------------

local player -- { bar, fx }
local queue = { total = 0, done = 0 }
CB.queue = queue

local function LookOpts()
  local db = CB.DB()
  return { particles = db.particles, frame = db.frame }
end

-- What the player is casting now: spellID, name, isTradeSkill, channel (plain values or nil).
local function CastInfo(bar)
  local channel = bar.channeling and true or false
  local name, _, _, startMs, endMs, isTrade, spellID, delayMs
  if channel then
    local n, _, _, s, e, t, _, id = UnitChannelInfo("player")
    name, startMs, endMs, isTrade, spellID = n, s, e, t, id
  else
    local n, _, _, s, e, t, _, _, id, _, d = UnitCastingInfo("player")
    name, startMs, endMs, isTrade, spellID, delayMs = n, s, e, t, id, d
  end
  return Readable(spellID), Readable(name), Readable(isTrade), channel, Num(startMs), Num(endMs), Num(delayMs)
end
CB.CastInfo = CastInfo

local function Latency()
  if type(GetNetStats) ~= "function" then
    return nil
  end
  local ok, _, _, home, world = pcall(GetNetStats)
  local ms = ok and (Num(world) or Num(home))
  return ms and ms > 0 and ms or nil
end

-- A cast began on the player's bar.
function CB.OnStart(bar)
  local fx = player and player.fx
  if not fx or not CB.running then
    return
  end
  local db = CB.DB()
  local spellID, name, isTrade, channel = CastInfo(bar)
  CB.lastTrade = isTrade == true
  local simple, ornate, real = CB.Classify(spellID, name, isTrade)
  local key = CB.Pick(db.mode, simple, ornate, real)
  CB.Reset(fx)
  CB.SetLook(fx, key, LookOpts())
  if not key then
    return
  end
  local max = Num(bar.maxValue)
  if channel and db.ticks and max and max > 0 then
    local seconds = CB.TickSeconds(spellID, name)
    if seconds then
      CB.SetTicks(fx, math.floor(max / seconds + 0.5))
    end
  end
  if not channel and db.latency and max and max > 0 then
    local ms = Latency()
    if ms then
      CB.SetLatency(fx, ms / 1000 / max)
    end
  end
  if isTrade and db.queue and queue.total > 1 then
    CB.SetQueue(fx, queue.done, queue.total)
    local text = bar.Text
    if text and text.GetText and text.SetText then
      local label = Readable(text:GetText())
      if type(label) == "string" and label ~= "" then
        text:SetText(("%s  %d / %d"):format(label, math.min(queue.total, queue.done + 1), queue.total))
      end
    end
  end
  fx.lastFrac = 0
end

-- Pushback: where the edge was against where it is now.
function CB.OnDelay(bar)
  local fx = player and player.fx
  if not fx or not fx.style or not CB.DB().pushback then
    return
  end
  local value, max = Num(bar.value), Num(bar.maxValue)
  if not (value and max and max > 0) then
    return
  end
  local before = fx.frac or 0
  local now = value / max
  local _, _, _, _, _, _, delayMs = CastInfo(bar)
  local seconds = delayMs and delayMs / 1000 or (before - now) * max
  CB.SetPush(fx, before, now, seconds)
end

function CB.OnFail()
  local fx = player and player.fx
  if fx and fx.style then
    CB.Fail(fx, CB.DB().shake)
  end
end

function CB.OnFinish(bar)
  local fx = player and player.fx
  if fx and fx.style and not fx.failed then
    if CB.DB().flash then
      CB.Flash(fx)
    else
      CB.Finish(fx) -- (a realistic look's finish plays either way)
    end
  end
end

-- The bar's fill picture changed (Blizzard paints it per cast type): an interrupted cast turns red.
function CB.OnFill(bar)
  local fx = player and player.fx
  if fx and fx.style and Readable(bar.barType) == "interrupted" and not fx.failed then
    CB.Fail(fx, CB.DB().shake)
  end
end

local function AttachPlayer()
  local bar = _G.PlayerCastingBarFrame
  if player or type(bar) ~= "table" or not bar.GetStatusBarTexture then
    return
  end
  HideArt(bar)
  local fx = CB.NewFX(bar)
  player = { bar = bar, fx = fx }
  CB.player = player
  CB.LiftText(fx, { bar.Text, bar.CastTimeText })
  Hook(bar, "HandleCastStart", CB.OnStart)
  Hook(bar, "HandleCastDelayed", CB.OnDelay)
  Hook(bar, "HandleInterruptOrSpellFailed", CB.OnFail)
  Hook(bar, "PlayFinishAnim", CB.OnFinish)
  Hook(bar, "UpdateBarFillTexture", CB.OnFill)
  if bar.HookScript then
    bar:HookScript("OnHide", function()
      if player and player.fx then
        player.fx.queue:Hide()
      end
    end)
  end
end

-- A page change: the cast in progress (if any) takes the new look.
function CB.Restyle()
  if not player then
    return
  end
  local bar = player.bar
  if bar.IsShown and bar:IsShown() and (bar.casting or bar.channeling) then
    CB.OnStart(bar)
  else
    CB.SetLook(player.fx, nil)
  end
end

-- The craft queue: C_TradeSkillUI.CraftRecipe(recipeID, numCasts) starts it, each craft that succeeds counts one.
local function QueueStarted(_, count)
  count = Num(count) or 1
  queue.total, queue.done = count, 0
end

local function CraftSucceeded()
  if queue.total <= 0 then
    return
  end
  queue.done = queue.done + 1
  local remaining = C_TradeSkillUI and C_TradeSkillUI.GetRemainingRecasts
  if type(remaining) == "function" then
    local ok, left = pcall(remaining)
    left = ok and Num(left)
    if left then
      queue.done = math.max(queue.done, queue.total - left)
    end
  end
  if queue.done >= queue.total then
    queue.total, queue.done = 0, 0
  end
end

-- Enemy bars -------------------------------------------------------------------------------------------------------

local enemies = setmetatable({}, { __mode = "k" }) -- [Blizzard cast bar] = true once hooked

local function Hostile(unit)
  unit = Readable(unit)
  if type(unit) ~= "string" then
    return true
  end
  local ok, can = pcall(UnitCanAttack, "player", unit)
  can = ok and Readable(can)
  if can == nil then
    return true
  end
  return can and true or false
end

local function EnemyUpdate(bar)
  local db = CB.DB()
  if not CB.running or not (bar.casting or bar.channeling) or not Hostile(bar.unit) then
    CB.EnemyClear(bar)
    return
  end
  if type(bar.IsInterruptable) == "function" then
    local ok, can = pcall(bar.IsInterruptable, bar)
    if ok then
      -- can (maybe secret) = interruptible; the decor wants "locked": the flag is turned by the alphas instead
      CB.EnemyInterruptible(bar, can, db.enemyGlow, db.enemyStripes)
      return
    end
  end
  CB.Enemy(bar, Readable(bar.barType) == "uninterruptable", db.enemyGlow, db.enemyStripes)
end

-- As CB.Enemy, but the flag says the cast CAN be interrupted (Blizzard's IsInterruptable).
function CB.EnemyInterruptible(bar, can, glow, stripes)
  if not glow and not stripes then
    CB.EnemyClear(bar)
    return
  end
  local plain = Readable(can)
  if plain ~= nil then
    CB.Enemy(bar, not plain, glow, stripes)
    return
  end
  local decor = CB.EnemyDecor(bar)
  local function From(region, yes, no)
    if region.SetAlphaFromBoolean then
      pcall(region.SetAlphaFromBoolean, region, can, yes, no)
    else
      region:SetAlpha(0)
    end
  end
  From(decor.glow, glow and 0.8 or 0, 0)
  for _, line in ipairs(decor.ring) do
    From(line, glow and 1 or 0, 0)
  end
  From(decor.stripes, 0, stripes and 0.4 or 0)
  From(decor.shield, 0, stripes and 1 or 0)
  decor:Show()
end

local function HookEnemy(bar)
  if type(bar) ~= "table" or enemies[bar] or not bar.GetStatusBarTexture then
    return
  end
  enemies[bar] = true
  Hook(bar, "HandleCastStart", EnemyUpdate)
  Hook(bar, "UpdateInterruptibleState", EnemyUpdate)
  Hook(bar, "HandleInterruptOrSpellFailed", CB.EnemyClear)
  Hook(bar, "HandleCastStop", CB.EnemyClear)
  if bar.HookScript then
    bar:HookScript("OnHide", CB.EnemyClear)
  end
  EnemyUpdate(bar)
end

local function PlateBar(unit)
  if not (C_NamePlate and C_NamePlate.GetNamePlateForUnit) then
    return
  end
  local ok, plate = pcall(C_NamePlate.GetNamePlateForUnit, unit)
  local frame = ok and type(plate) == "table" and plate.UnitFrame
  if type(frame) ~= "table" then
    return
  end
  local container = frame.CastBarsContainer
  return type(container) == "table" and container.castBar or frame.castBar
end

-- Codex's own unit frames (Skins/UnitFrames.lua) call this after they painted a cast: bar = their status bar,
-- locked = the cast's notInterruptible (may be secret), unit = the frame's unit.
function CB.CastEnemy(bar, locked, unit)
  if not CB.running or not bar then
    return
  end
  if not Hostile(unit) then
    CB.EnemyClear(bar)
    return
  end
  local db = CB.DB()
  CB.Enemy(bar, locked, db.enemyGlow, db.enemyStripes)
end

-- Events -----------------------------------------------------------------------------------------------------------

local events

local function OnEvent(_, event, ...)
  if event == "NAME_PLATE_UNIT_ADDED" then
    HookEnemy(PlateBar(...))
  elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
    if ... == "player" and CB.lastTrade then
      CraftSucceeded()
    end
  elseif event == "ADDON_LOADED" then
    HookEnemy(_G.TargetFrameSpellBar)
    HookEnemy(_G.FocusFrameSpellBar)
  end
end

function CB.Enable()
  if CB.running then
    return
  end
  CB.DB()
  CB.running = true
  AttachPlayer()
  HookEnemy(_G.TargetFrameSpellBar)
  HookEnemy(_G.FocusFrameSpellBar)
  if C_TradeSkillUI and type(C_TradeSkillUI.CraftRecipe) == "function" then
    hooksecurefunc(C_TradeSkillUI, "CraftRecipe", QueueStarted)
  end
  events = CreateFrame("Frame")
  events:SetScript("OnEvent", OnEvent)
  events:RegisterEvent("NAME_PLATE_UNIT_ADDED")
  events:RegisterEvent("ADDON_LOADED")
  pcall(events.RegisterUnitEvent, events, "UNIT_SPELLCAST_SUCCEEDED", "player")
  if CB.OnEnabled then
    CB.OnEnabled()
  end
end
