local addonName, ns = ...
local L = ns.L

-- Raid check (2026-12-10, the user's "grow it first" for Raid Ready; shared byte for byte with Codex's Modules/Raid).
-- Everyone in the group running Raid Ready or Codex tells the others, through hidden addon messages, what the leader
-- wants to know before a pull: Onyxia attunement, what they are saved to this week, the durability of their most
-- worn piece, their fire resistance, whether they have a flask or elixir and a food buff. The game gives an addon
-- none of that for other players (durability and resistances are the player's own; other players' buffs can be
-- hidden in raids), so members without either addon show "no addon".
--
-- Messages (prefix C.PREFIX, the group's channel): "1:Q" = "tell me yours" (the Raid check button, or a ready
-- check), "1:S:<status>" = the answer, status = "a=<0|1>;l=<map>.<killed>,...;d=<percent>;f=<fire>;k=<0|1|?>;o=<0|1|?>".
-- Sent only out of combat and chat lockdown (waits for PLAYER_REGEN_ENABLED otherwise), as RaidNotes.lua does.
-- Kept for the session only (C.status, by short name).

local C = ns.raid
local Str, Num, Ask = C.Str, C.Num, C.Ask
local VERSION = "1"

-- Flask / elixir and food buffs by spell ID (the same lists as Buff Tracker's Group.lua; Well Fed's own name from
-- the game for foods the list misses).
C.FLASK_SPELLS = {}
for _, id in ipairs({
  17624, 17626, 17627, 17628, 17629, 1293740, 1293741, 1293742, 1293743,
  2367, 2374, 2378, 3219, 3166, 3222, 3220, 3160, 3164, 3593, 3223, 673, 7844, 11328, 11349, 11371, 11390, 11396,
  11334, 11405, 11474, 17038, 11348, 17535, 17538, 17537, 17539, 21920, 24361, 24363, 1310077, 439959, 1245244,
  1245249, 1250918, 1250920, 1250922, 1250924, 1250925, 1250926, 1250928, 1250931, 1250932, 1250940, 1250941,
  1250942, 1250944, 1250948, 1250971, 1250972, 1250974, 1250976, 1250978, 1250979, 1250981, 1250984, 1250985,
  1250986, 1250988, 1250989, 1327736, 1327737, 1327738, 1327751, 1327753, 1328032, 1328118,
}) do
  C.FLASK_SPELLS[id] = true
end
C.WELL_FED_SPELL = 19705
C.FOOD_SPELLS = {}
for _, id in ipairs({
  19705, 19706, 19708, 19709, 19710, 19711, 24799, 24870, 25694, 25941, 1225778, 1225779, 1225780, 1225782, 1248406,
  1248420, 1248421, 1248422, 1248688, 1249519, 1249520, 1249521, 1249523, 1249907, 1249926, 1249927, 1283082,
  1294007, 1302064, 1319310, 18192, 22730, 25661, 18194, 18125, 18141,
}) do
  C.FOOD_SPELLS[id] = true
end

C.status = {} -- [short name] = { at, attuned, locks = { [map] = killed }, dura, fire, flask, food }

-- Your own buffs: flask, food = true / false, or nil when a buff can't be read.
function C.MyConsumables()
  local auras = C_UnitAuras
  if not (auras and auras.GetAuraDataByIndex) then
    return nil, nil
  end
  local wellFed = C_Spell and Str(Ask(C_Spell.GetSpellName, C.WELL_FED_SPELL))
  local flask, food, unread = false, false, false
  for index = 1, 80 do
    local aura = Ask(auras.GetAuraDataByIndex, "player", index, "HELPFUL")
    if type(aura) ~= "table" then
      break
    end
    local id, name = Num(aura.spellId), Str(aura.name)
    if id and C.FLASK_SPELLS[id] then
      flask = true
    end
    if (id and C.FOOD_SPELLS[id]) or (wellFed and name == wellFed) then
      food = true
    end
    unread = unread or not id
  end
  return (flask or not unread) and flask or nil, food
end

-- The lowest durability of your worn gear in percent (100 with nothing that wears).
function C.MyDurability()
  local lowest = 100
  for slot = 1, 18 do
    local now, max = Ask(GetInventoryItemDurability, slot)
    now, max = Num(now), Num(max)
    if now and max and max > 0 then
      lowest = math.min(lowest, math.floor(now / max * 100 + 0.5))
    end
  end
  return lowest
end

function C.MyFire()
  local _, total = Ask(UnitResistance, "player", 2)
  return Num(total)
end

local function Flag(value)
  return value == true and "1" or value == false and "0" or "?"
end

local function Unflag(text)
  if text == "1" then
    return true
  elseif text == "0" then
    return false
  end
  return nil -- (never `x and false or nil`: that is always nil)
end

-- Your status as a message body.
function C.StatusBody()
  local me = C.Me()
  local attune = C.ReadAttune()
  local locks = {}
  for _, raid in ipairs(C.RAIDS) do
    local lock = C.LockOf(me, raid)
    locks[#locks + 1] = raid.map .. "." .. (lock and lock.killed or 0)
  end
  local flask, food = C.MyConsumables()
  return table.concat({
    "a=" .. (attune and attune.attuned and "1" or "0"),
    "l=" .. table.concat(locks, ","),
    "d=" .. C.MyDurability(),
    "f=" .. (C.MyFire() or "?"),
    "k=" .. Flag(flask),
    "o=" .. Flag(food),
  }, ";")
end

function C.ParseStatus(body)
  local status = { locks = {} }
  for key, value in tostring(body or ""):gmatch("(%a)=([^;]*)") do
    if key == "a" then
      status.attuned = value == "1"
    elseif key == "l" then
      for map, killed in value:gmatch("(%d+)%.(%d+)") do
        status.locks[tonumber(map)] = tonumber(killed)
      end
    elseif key == "d" then
      status.dura = tonumber(value)
    elseif key == "f" then
      status.fire = tonumber(value)
    elseif key == "k" then
      status.flask = Unflag(value)
    elseif key == "o" then
      status.food = Unflag(value)
    end
  end
  return status
end

local function MyShortName()
  return Str(Ask(UnitName, "player"))
end

-- Sending -----------------------------------------------------------------------------------------------------------

local pendingStatus, pendingQuery = false, false

local function Send(text)
  local channel = C.GroupChannel()
  if not channel then
    return false
  end
  local send = C_ChatInfo and C_ChatInfo.SendAddonMessage or SendAddonMessage
  Ask(send, C.PREFIX, text, channel)
  return true
end

-- Your status to the group (also into your own list). Waits while you fight or chat is locked.
function C.SendStatus()
  local me = MyShortName()
  local body = C.StatusBody()
  if me then
    local status = C.ParseStatus(body)
    status.at = C.Now()
    C.status[me] = status
  end
  if C.ChatLocked() then
    pendingStatus = true
    return "queued"
  end
  return Send(VERSION .. ":S:" .. body) and "sent" or "nogroup"
end

-- The Raid check button: asks everyone (and sends yours).
function C.RequestCheck()
  if not C.GroupChannel() then
    return "nogroup"
  end
  if C.ChatLocked() then
    pendingQuery = true
    return "queued"
  end
  Send(VERSION .. ":Q")
  C.SendStatus()
  return "sent"
end

function C.SendCheckPending()
  if C.ChatLocked() then
    return
  end
  if pendingQuery then
    pendingQuery = false
    C.RequestCheck()
  elseif pendingStatus then
    pendingStatus = false
    C.SendStatus()
  end
end

-- A check message from a group member (RaidNotes.lua hands over the ones that aren't notes). Returns "query",
-- "status" or nil.
function C.OnCheckMessage(text, short)
  local kind, body = text:match("^" .. VERSION .. ":([QS]):?(.*)$")
  if kind == "Q" then
    if C.Settings().share then
      C.SendStatus()
    end
    return "query"
  elseif kind == "S" then
    local status = C.ParseStatus(body)
    status.at = C.Now()
    C.status[short] = status
    if C.RefreshWindow then
      C.RefreshWindow()
    end
    return "status"
  end
end

-- The group --------------------------------------------------------------------------------------------------------

-- The group's members: { { name, class, unit } } (you included), raid order.
function C.Members()
  local list = {}
  local raid = Ask(IsInRaid) == true
  local count = Num(Ask(GetNumGroupMembers)) or 0
  local function Add(unit)
    local name = Str(Ask(UnitName, unit))
    if name then
      local _, class = Ask(UnitClass, unit)
      list[#list + 1] = { name = name, class = Str(class), unit = unit }
    end
  end
  if raid then
    for index = 1, count do
      Add("raid" .. index)
    end
  else
    Add("player")
    for index = 1, math.max(0, count - 1) do
      Add("party" .. index)
    end
  end
  return list
end

-- The current raid's map (the one you are in), else nil: the check's "saved" column then shows every raid.
local function CheckRaid()
  local raid = C.CurrentRaid()
  return raid
end

-- The rows for the window's Raid check tab.
function C.CheckSpecs(specs, Heading)
  local raid = CheckRaid()
  Heading(specs, L["Raid check"], L["Click Ask the group to fill it."])
  local header = { text = "", color = "muted", cellWidth = 62, cells = {
    { L["Attuned##short"], "muted" }, { L["Saved##short"], "muted" },
    { L["Gear##durability"], "muted" }, { L["Fire##resistance"], "muted" }, { L["Flask##short"], "muted" },
    { L["Food##short"], "muted" } } }
  header.tip = function()
    local names = {}
    for _, each in ipairs(C.RAIDS) do
      names[#names + 1] = each.short
    end
    return { L["Raid check"], raid and L["Saved: bosses down in this raid this week."]
      or L["Saved: bosses down this week in %s."]:format(table.concat(names, " / ")),
      L["Gear: the most worn piece's durability."] }
  end
  specs[#specs + 1] = header
  local members = C.Members()
  if #members == 0 then
    members = { { name = MyShortName() or "?", unit = "player" } }
  end
  local missing = 0
  local me = MyShortName()
  for _, member in ipairs(members) do
    local status = C.status[member.name]
    if not status and member.name == me then
      status = C.ParseStatus(C.StatusBody()) -- (yours is known without asking)
    end
    local row = { text = member.name, cellWidth = 62, class = member.class }
    if not status then
      missing = missing + 1
      row.cells = { { L["no addon"], "muted" } }
    else
      local saved
      if raid then
        local killed = status.locks[raid.map] or 0
        saved = { killed > 0 and ("%d/%d"):format(killed, raid.bosses) or "-", killed > 0 and "warn" or "good" }
      else
        local parts = {}
        for _, each in ipairs(C.RAIDS) do
          parts[#parts + 1] = tostring(status.locks[each.map] or 0)
        end
        saved = { table.concat(parts, "/"), "text" }
      end
      local function YesNo(value)
        if value == nil then
          return { "?", "muted" }
        end
        return value and { L["yes"], "good" } or { L["no"], "bad" }
      end
      local dura = status.dura
      row.cells = {
        status.attuned and { L["yes"], "good" } or { L["no"], "bad" },
        saved,
        { dura and (dura .. "%") or "?", not dura and "muted" or dura < 25 and "bad" or dura < 60 and "warn" or "good" },
        { status.fire and tostring(status.fire) or "?", "text" },
        YesNo(status.flask),
        YesNo(status.food),
      }
    end
    specs[#specs + 1] = row
  end
  if missing > 0 then
    specs[#specs + 1] = { text = L["%d without Raid Ready or Codex (or not asked yet)."]:format(missing), color = "muted", gap = 4 }
  end
end
