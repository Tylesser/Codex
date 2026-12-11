local _, root = ...
-- Buff Tracker's ns, or Codex's codex.buffs (its `codex` field is Codex's ns): this file is the same in both
local inCodex = type(root.buffs) == "table" and root.buffs.codex == root
local ns = inCodex and root.buffs or root
local L = root.L

-- World buffs (2026-12-11, after Blizzard's hotfix of 2026-12-09: Warchief's Blessing, Might of Stormwind and Rallying
-- Cry of the Dragonslayer now reach players in every capital city, and no longer the starting zones).
--
-- "Add world buffs" tracks the Rend buff of your faction (Horde: Warchief's Blessing, Alliance: Might of Stormwind)
-- and Rallying Cry of the Dragonslayer (Onyxia), "When active": an icon with the time left while you have one.
-- Entries are by name (ns.AddBuff with the spell ID gives the client's own name), so every spell ID the game uses
-- for the same buff counts (Forever's SpellName table, build 1.60.1.71346, has three Warchief's Blessings:
-- 16609, 355366, 1304594; Might of Stormwind 460939 / 460940; Rallying Cry 22888, 355363, 1304452).
--
-- Alerts (option `worldAlerts`, default on):
-- * A herald's first yell after a head is turned in starts a raid warning: "World buff in about 6 seconds". The
--   herald is known by the NPC ID in the yell's GUID (CHAT_MSG_MONSTER_YELL is SecretInChatMessagingLockdown: a
--   secret GUID is dropped unread), never by the yell's words. Herald of Thrall 10719 = Rend (Horde); Overlord
--   Runthak 14392, High Overlord Saurfang 14720, Field Marshal Afrasiabi 14721 = Rallying Cry; Major Mattingly
--   14394 yells for both in Stormwind (Forever's Alliance Rend buff and Onyxia), so his alert names no buff.
--   Delays from the first yell: Rend 6 s, Onyxia 14 s (the Classic timings). Forever's Stormwind Crier 269863 also
--   yells ordinary news, so it starts nothing.
-- * The same alert goes to the guild as an addon message ("1:Y:<kind>:<uiMapID>", prefix ns.WORLD_PREFIX), so
--   guild members who use Buff Tracker or Codex and stand in another capital hear it too. Nothing is sent in
--   combat or while the game locks chat messages; messages that arrive secret are dropped unread. One alert per
--   kind within ns.WORLD_REPEAT seconds, whoever reports it.
-- * A tracked world buff that has ns.WORLD_WARN_SECONDS left prints one line in chat ("ends in 5 min").

ns.WORLD_PREFIX = "TylesserWorld" -- (at most 16 characters)
local VERSION = "1"
ns.WORLD_DELAY = { rend = 6, ony = 14, any = 6 }
ns.WORLD_HERALDS = { [10719] = "rend", [14392] = "ony", [14720] = "ony", [14721] = "ony", [14394] = "any" }
ns.WORLD_SPELLS = { rendHorde = 16609, rendAlliance = 460939, ony = 22888 }
ns.WORLD_WARN_SECONDS = 300
ns.WORLD_REPEAT = 30

local function IsSecret(value)
  return issecretvalue and issecretvalue(value) or false
end

local function SpellName(id)
  if C_Spell and C_Spell.GetSpellName then
    local name = C_Spell.GetSpellName(id)
    if name then
      return name
    end
  end
  if GetSpellInfo then
    local name = GetSpellInfo(id)
    if type(name) == "string" then
      return name
    end
  end
end

-- The world buffs of your faction, as spell IDs: the Rend buff, then Rallying Cry.
function ns.WorldSpells()
  local faction = UnitFactionGroup and UnitFactionGroup("player")
  local list = {}
  if faction ~= "Alliance" then
    list[#list + 1] = ns.WORLD_SPELLS.rendHorde
  end
  if faction ~= "Horde" then
    list[#list + 1] = ns.WORLD_SPELLS.rendAlliance
  end
  list[#list + 1] = ns.WORLD_SPELLS.ony
  return list
end

-- Names of your faction's world buffs not tracked yet (for the button and its tooltip).
function ns.WorldBuffsToAdd()
  local list = {}
  for _, id in ipairs(ns.WorldSpells()) do
    local name = SpellName(id)
    if name and not ns.IsTracked(name) then
      list[#list + 1] = name
    end
  end
  return list
end

-- "Add world buffs": tracks them "When active" (shown with the time left while you have one).
function ns.AddWorldBuffs()
  local added = {}
  for _, id in ipairs(ns.WorldSpells()) do
    local name = SpellName(id)
    if name and not ns.IsTracked(name) then
      local entry = ns.AddBuff(tostring(id))
      if entry then
        entry.mode = "active"
        added[#added + 1] = entry.name
      end
    end
  end
  if #added == 0 then
    print(ns.PREFIX .. L["You already track the world buffs."])
  else
    ns.Changed()
    print(ns.PREFIX .. L["added %s."]:format(table.concat(added, ", ")))
  end
  return added
end

-- Whether a tracked entry is one of the world buffs (by the client's own names).
local function IsWorldName(name)
  if type(name) ~= "string" then
    return false
  end
  for _, id in pairs(ns.WORLD_SPELLS) do
    if SpellName(id) == name then
      return true
    end
  end
  return false
end

-- Ending soon --------------------------------------------------------------------------------------------------

local warned = {} -- lower-case name -> the expiry time already warned about
local nextCheck = 0

-- Called with the host's tick (looks every 5 seconds); tests pass their own now. Returns the names warned about.
function ns.WorldTick(now)
  if not (ns.db and ns.db.worldAlerts) then
    return nil
  end
  if not now then
    now = GetTime()
    if now < nextCheck then
      return nil
    end
    nextCheck = now + 5
  end
  local said
  for _, entry in ipairs(ns.db.tracked) do
    if IsWorldName(entry.name) then
      local state = ns.StateOf(entry)
      local key = entry.name:lower()
      local expires = state and state.active and state.expires or 0
      if expires > now and expires - now <= ns.WORLD_WARN_SECONDS then
        if warned[key] ~= expires then
          warned[key] = expires
          print(ns.PREFIX .. L["%s ends in %d min."]:format(entry.name, math.max(1, math.ceil((expires - now) / 60))))
          said = said or {}
          said[#said + 1] = entry.name
        end
      elseif expires > now then
        warned[key] = nil -- (renewed: warn again later)
      end
    end
  end
  return said
end

-- Herald alerts ------------------------------------------------------------------------------------------------

local lastAlert = {} -- kind -> GetTime() of the last alert

-- The buff a kind of alert is about, in the client's language.
local function KindName(kind)
  if kind == "rend" then
    return SpellName(ns.WORLD_SPELLS.rendHorde)
  elseif kind == "ony" then
    return SpellName(ns.WORLD_SPELLS.ony)
  end
  return nil
end

local function MapName(mapID)
  local info = mapID and C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(mapID)
  return info and info.name or nil
end

-- Shows the alert. Returns the line shown, or nil when it was a repeat (tests).
function ns.WorldAlert(kind, seconds, mapID, now)
  now = now or GetTime()
  local delay = ns.WORLD_DELAY[kind]
  if not delay then
    return nil
  end
  -- Major Mattingly's alert and a named one are the same buff drop: one alert for both
  for other, at in pairs(lastAlert) do
    if now - at < ns.WORLD_REPEAT and (other == kind or kind == "any" or other == "any") then
      return nil
    end
  end
  lastAlert[kind] = now
  seconds = math.max(1, math.floor((seconds or delay) + 0.5))
  local what = KindName(kind) or L["World buff"]
  local where = MapName(mapID)
  local line
  if where then
    line = L["%s in about %d seconds (%s)."]:format(what, seconds, where)
  else
    line = L["%s in about %d seconds."]:format(what, seconds)
  end
  print(ns.PREFIX .. line)
  if RaidNotice_AddMessage and RaidWarningFrame then
    pcall(RaidNotice_AddMessage, RaidWarningFrame, line, ChatTypeInfo and ChatTypeInfo.RAID_WARNING or { r = 1, g = 0.5, b = 0 })
  end
  if PlaySound then
    pcall(PlaySound, (SOUNDKIT and SOUNDKIT.RAID_WARNING) or 8959, "Master")
  end
  return line
end

local function Locked()
  if InCombatLockdown and InCombatLockdown() then
    return true
  end
  return C_ChatInfo and C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown() or false
end

local function SendGuild(kind, mapID)
  if not (IsInGuild and IsInGuild()) or Locked() then
    return false
  end
  local send = C_ChatInfo and C_ChatInfo.SendAddonMessage or SendAddonMessage
  if not send then
    return false
  end
  local ok = pcall(send, ns.WORLD_PREFIX, VERSION .. ":Y:" .. kind .. ":" .. tostring(mapID or 0), "GUILD")
  return ok
end

-- The NPC ID in a creature's GUID, or nil.
local function NpcID(guid)
  if type(guid) ~= "string" or IsSecret(guid) then
    return nil
  end
  local unitType, id = guid:match("^(%a+)%-%d+%-%d+%-%d+%-%d+%-(%d+)%-")
  if unitType ~= "Creature" then
    return nil
  end
  return tonumber(id)
end

-- CHAT_MSG_MONSTER_YELL's GUID. Returns the alert line (tests).
function ns.WorldYell(guid, now)
  if not (ns.db and ns.db.worldAlerts) then
    return nil
  end
  local kind = ns.WORLD_HERALDS[NpcID(guid) or 0]
  if not kind then
    return nil
  end
  local mapID = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player") or nil
  if IsSecret(mapID) then
    mapID = nil
  end
  local line = ns.WorldAlert(kind, nil, mapID, now)
  if line then
    SendGuild(kind, mapID)
  end
  return line
end

-- A guild member's alert (CHAT_MSG_ADDON). Returns the alert line (tests).
function ns.WorldReceive(prefix, text, channel, sender, now)
  if prefix ~= ns.WORLD_PREFIX or channel ~= "GUILD" then
    return nil
  end
  if IsSecret(text) or IsSecret(sender) or type(text) ~= "string" then
    return nil
  end
  if not (ns.db and ns.db.worldAlerts) then
    return nil
  end
  local me = UnitName and UnitName("player")
  if type(sender) == "string" and me and (Ambiguate and Ambiguate(sender, "none") or sender:match("^[^-]+")) == me then
    return nil
  end
  local version, kind, map = text:match("^(%d+):Y:(%a+):(%d+)$")
  if version ~= VERSION or not ns.WORLD_DELAY[kind] then
    return nil
  end
  map = tonumber(map)
  return ns.WorldAlert(kind, ns.WORLD_DELAY[kind] - 1, map ~= 0 and map or nil, now)
end

function ns.SetWorldAlerts(on)
  ns.db.worldAlerts = on and true or false
end

-- Events for the host to register (Buff Tracker's Events.lua, Codex's Module.lua once the module is on) --------
ns.WORLD_EVENTS = { "CHAT_MSG_MONSTER_YELL", "CHAT_MSG_ADDON" }

function ns.WorldSetup()
  local register = C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix or RegisterAddonMessagePrefix
  if register then
    pcall(register, ns.WORLD_PREFIX)
  end
end

function ns.WorldEvent(event, ...)
  if not ns.db then
    return
  end
  if event == "CHAT_MSG_MONSTER_YELL" then
    ns.WorldYell((select(12, ...)))
  elseif event == "CHAT_MSG_ADDON" then
    local prefix, text, channel, sender = ...
    ns.WorldReceive(prefix, text, channel, sender)
  end
end
