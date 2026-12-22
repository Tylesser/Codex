local addonName, ns = ...
local L = ns.L

-- Crafters in your guild (2026-12-20, the user's "do all" after a look at other crafting addons): every Trade Crier
-- or Codex user shares what the character's recipes make (C.Products, learned from the own profession windows in
-- CrierWatch.lua) with the guild and the group through hidden addon messages. A window (C.ShowCrafters,
-- "/crier crafters") finds who can make an item, online players first, with a Whisper button; item tooltips get a
-- "Crafted by" line. This file is shared byte for byte by the standalone addon (TradeCrier/CrierCrafters.lua) and
-- Codex (Modules/Crier/CrierCrafters.lua), after CrierWatch.lua; change both together.
--
-- Messages (prefix C.CRAFT_PREFIX, channel GUILD or the group's: never a public channel, never a whisper),
-- "<version>:<kind>:<body>":
--   1:S:<stamp>:<count>          "I share; my list is <stamp>" (at login, on joining a group, as the answer to Q)
--   1:Q                          "say your stamps": every sharing player answers with S after a random 2-8 s
--   1:R:<Name-Realm>             "send <Name-Realm>'s list": only that player answers (with L, on that channel);
--                                others who wanted it too wait for that answer instead of asking again
--   1:L:<stamp>:<i>:<n>:<ids>    part i of n of a full list: item IDs in base 36, separated by commas
--   1:X                          "I stopped sharing": forget my list
-- The stamp is a hash of the sorted item IDs (C.CraftStamp): a list arrives only when it changed. Our own full
-- list goes out at most once in C.CRAFT_FULL_GAP (requests and changes wait and go out together), one message every
-- C.CRAFT_SEND_GAP seconds (the game throttles addon messages per prefix; a throttled one is sent again later).
-- Nothing is sent in combat or while the game locks chat (C_ChatInfo.InChatMessagingLockdown): it waits; a message
-- the game refuses for a throttle or a lockdown (SendAddonMessage's result) is sent again later. What arrives may be secret then (CHAT_MSG_ADDON): dropped
-- unread. Lists are kept per realm with the time they were last confirmed (C.DB().realms[realm]; the key "realms"
-- keeps them out of Codex profiles, Profiles.lua SKIP_ANY) and forgotten after C.CRAFT_KEEP (14 days). Your own characters' lists are kept too
-- (mine = true), never sent for them.

local C = ns.crier

C.CRAFT_DEFAULTS = {
  craftShare = true, -- send what this character makes to the guild and group
  craftTooltip = true, -- "Crafted by" in item tooltips
}
for key, value in pairs(C.CRAFT_DEFAULTS) do
  C.DEFAULTS[key] = value
end
C.CRAFT_PREFIX = "TylesserCraft" -- (16 characters at most)
C.CRAFT_VERSION = "1"
C.CRAFT_KEEP = 14 * 86400 -- a list not confirmed for this long is forgotten
C.CRAFT_FULL_GAP = 300 -- our full list at most this often
C.CRAFT_CHANGE_DELAY = 30 -- a changed list waits this long (several profession windows in a row: one send)
C.CRAFT_ASK_GAP = 600 -- "say your stamps" at most this often
C.CRAFT_SEND_GAP = 1.2 -- seconds between two messages of ours
C.CRAFT_MAX_BODY = 225 -- bytes of item IDs per message (an addon message holds 255)
C.CRAFT_MAX_ITEMS = 2000
C.CRAFT_MAX_PARTS = 64
C.CRAFT_MAX_CRAFTERS = 500 -- per realm; the oldest go first
C.CRAFT_PART_WAIT = 120 -- an incomplete list is dropped after this many seconds
C.CRAFT_TOOLTIP_NAMES = 4
C.CRAFT_CHANNELS = { GUILD = true, PARTY = true, RAID = true, INSTANCE_CHAT = true }

local VERSION = C.CRAFT_VERSION
local DIGITS = "0123456789abcdefghijklmnopqrstuvwxyz"

local function Now()
  return time()
end

local function Ask(fn, ...)
  if type(fn) ~= "function" then
    return nil
  end
  local ok, a, b, c, d, e, f, g, h, i, j, k = pcall(fn, ...)
  if ok then
    return a, b, c, d, e, f, g, h, i, j, k
  end
end

local function Secret(value)
  if issecretvalue then
    local ok, secret = pcall(issecretvalue, value)
    if ok and secret then
      return true
    end
  end
  if canaccessvalue then
    local ok, readable = pcall(canaccessvalue, value)
    if ok and not readable then
      return true
    end
  end
  return false
end

local function PlainString(value)
  if type(value) == "string" and not Secret(value) and value ~= "" then
    return value
  end
end

local function Random(low, high)
  local roll = math.random and math.random() or 0.5
  return low + (high - low) * roll
end

local function After(seconds, fn)
  if C_Timer and C_Timer.After then
    C_Timer.After(seconds, fn)
  else
    fn()
  end
end

-- Names --------------------------------------------------------------------------------------------------

local function RealmText(value)
  value = PlainString(value)
  value = value and value:gsub("[%s%-]", "") or ""
  return value ~= "" and value ~= "?" and value or nil
end

-- The realm, or nil. Since the hotfix of 2026-11-20 Forever can give "" for both names: then the last one seen (the
-- host's C.HostRealm, optional, or db.lastRealm).
local function Realm()
  local db = C.DB()
  local realm = RealmText(Ask(GetNormalizedRealmName)) or RealmText(Ask(GetRealmName))
    or RealmText(Ask(C.HostRealm)) or RealmText(db.lastRealm)
  if realm and db.lastRealm ~= realm then
    db.lastRealm = realm
  end
  return realm
end

-- "Name" (your realm) or "Name-Realm" -> "Name-Realm"
function C.CraftFullName(name)
  name = PlainString(name)
  if not name then
    return nil
  end
  if name:find("-", 1, true) then
    return name
  end
  local realm = Realm()
  return realm and (name .. "-" .. realm) or name
end
local FullName = C.CraftFullName

-- Whether two "Name-Realm" texts are one character (the first word of the name; the realm when both have one).
local function SameName(a, b)
  if type(a) ~= "string" or type(b) ~= "string" then
    return false
  end
  local nameA, realmA = a:lower():match("^([^%-]+)%-?(.*)$")
  local nameB, realmB = b:lower():match("^([^%-]+)%-?(.*)$")
  if not (nameA and nameB) or nameA:match("^(%S+)") ~= nameB:match("^(%S+)") then
    return false
  end
  return realmA == "" or realmB == "" or realmA == realmB
end

local function OwnFull()
  return FullName(Ask(UnitName, "player"))
end

-- As players see it: "Name" on your realm, "Name-Realm" from another.
function C.CraftShortName(full)
  if type(Ambiguate) == "function" then
    local short = PlainString(Ask(Ambiguate, full, "none"))
    if short then
      return short
    end
  end
  local realm = Realm()
  if realm and full:sub(-(#realm + 1)) == "-" .. realm then
    return full:sub(1, -(#realm + 2))
  end
  return full
end

-- Encoding -----------------------------------------------------------------------------------------------

function C.Base36(number)
  number = math.floor(tonumber(number) or 0)
  if number <= 0 then
    return "0"
  end
  local out = ""
  while number > 0 do
    local digit = number % 36
    out = DIGITS:sub(digit + 1, digit + 1) .. out
    number = math.floor(number / 36)
  end
  return out
end

-- A list's stamp: a hash of its sorted item IDs, in base 36.
function C.CraftStamp(items)
  local hash = #items
  for _, itemID in ipairs(items) do
    hash = (hash * 31 + itemID) % 2147483629
  end
  return C.Base36(hash)
end

-- What this character makes: sorted item IDs (C.Products, CrierWatch.lua).
function C.OwnCrafts()
  local items = {}
  for itemID in pairs(C.Products()) do
    if type(itemID) == "number" and itemID > 0 and #items < C.CRAFT_MAX_ITEMS then
      items[#items + 1] = itemID
    end
  end
  table.sort(items)
  return items
end

-- A full list as messages: { "1:L:<stamp>:1:<n>:<ids>", ... }
function C.EncodeCrafts(items)
  local stamp = C.CraftStamp(items)
  local bodies, body = {}, ""
  for _, itemID in ipairs(items) do
    local code = C.Base36(itemID)
    if body ~= "" and #body + #code + 1 > C.CRAFT_MAX_BODY then
      bodies[#bodies + 1] = body
      body = ""
    end
    body = body == "" and code or (body .. "," .. code)
  end
  if body ~= "" then
    bodies[#bodies + 1] = body
  end
  local messages = {}
  for index, each in ipairs(bodies) do
    messages[index] = ("%s:L:%s:%d:%d:%s"):format(VERSION, stamp, index, #bodies, each)
  end
  return messages, stamp
end

local function DecodeItems(body, into)
  for code in (body or ""):gmatch("[^,]+") do
    local itemID = tonumber(code, 36)
    if itemID and itemID > 0 and itemID < 100000000 and #into < C.CRAFT_MAX_ITEMS then
      into[#into + 1] = itemID
    end
  end
end

-- The directory --------------------------------------------------------------------------------------------

local index -- [itemID] = { entry, ... } or nil (to build)

-- This realm's lists: [lower-case Name-Realm] = { name = "Name-Realm", time, stamp, items = { itemID, ... },
-- guild = true (heard in guild chat), mine = true (one of your own characters) }
function C.Crafters()
  local db = C.DB()
  if type(db.realms) ~= "table" then
    db.realms = {}
  end
  local realm = Realm() or "?"
  if type(db.realms[realm]) ~= "table" then
    db.realms[realm] = {}
  end
  local list, unknown = db.realms[realm], db.realms["?"]
  if realm ~= "?" and type(unknown) == "table" then
    -- lists kept while the game gave no realm (2026-12-22): this realm's now, the newer of two for one character
    for _, entry in pairs(unknown) do
      if type(entry) == "table" and type(entry.name) == "string" then
        entry.name = FullName(entry.name) or entry.name
        local key = entry.name:lower()
        local other = type(list[key]) == "table" and list[key] or nil
        local keep = other and (tonumber(other.time) or 0) >= (tonumber(entry.time) or 0) and other or entry
        keep.mine = entry.mine or (other and other.mine) or nil
        keep.guild = entry.guild or (other and other.guild) or nil
        list[key] = keep
      end
    end
    db.realms["?"] = nil
    index = nil
  end
  return list
end

-- Forgets lists older than C.CRAFT_KEEP (your own characters' stay) and broken entries, on every realm.
function C.PruneCrafters()
  C.Crafters()
  local removed = 0
  for _, list in pairs(C.DB().realms) do
    if type(list) == "table" then
      for key, entry in pairs(list) do
        local broken = type(entry) ~= "table" or type(entry.items) ~= "table" or type(entry.name) ~= "string"
          or type(entry.time) ~= "number"
        if broken or (not entry.mine and Now() - entry.time > C.CRAFT_KEEP) then
          list[key] = nil
          removed = removed + 1
        end
      end
    end
  end
  if removed > 0 then
    index = nil
  end
  return removed
end

local function Changed()
  index = nil
  if C.RefreshCrafters then
    C.RefreshCrafters()
  end
end

local function Store(full, items, stamp, guild, mine)
  local list = C.Crafters()
  local key = full:lower()
  local old = list[key]
  list[key] = { name = full, time = Now(), stamp = stamp, items = items,
    guild = (guild or (old and old.guild)) and true or nil, mine = mine or nil }
  -- room for the newest: the oldest others go
  local count, oldest, oldestKey = 0, nil, nil
  for each, entry in pairs(list) do
    count = count + 1
    if not entry.mine and (not oldest or entry.time < oldest) then
      oldest, oldestKey = entry.time, each
    end
  end
  if count > C.CRAFT_MAX_CRAFTERS and oldestKey and oldestKey ~= key then
    list[oldestKey] = nil
  end
  Changed()
end

-- Your own character's list in the directory (for your other characters' tooltips).
function C.StoreOwnCrafts()
  local full = OwnFull()
  if not full then
    return
  end
  local items = C.OwnCrafts()
  local key = full:lower()
  if #items == 0 then
    if C.Crafters()[key] then
      C.Crafters()[key] = nil
      Changed()
    end
    return
  end
  local stamp = C.CraftStamp(items)
  local old = C.Crafters()[key]
  if old and old.mine and old.stamp == stamp then
    old.time = Now()
    return
  end
  Store(full, items, stamp, false, true)
end

local function Index()
  if index then
    return index
  end
  index = {}
  for _, entry in pairs(C.Crafters()) do
    if type(entry) == "table" and type(entry.items) == "table" then
      for _, itemID in ipairs(entry.items) do
        local list = index[itemID]
        if not list then
          list = {}
          index[itemID] = list
        end
        list[#list + 1] = entry
      end
    end
  end
  return index
end

function C.CraftCounts()
  local crafters, items = 0, 0
  for _ in pairs(C.Crafters()) do
    crafters = crafters + 1
  end
  for _ in pairs(Index()) do
    items = items + 1
  end
  return crafters, items
end

-- Who is online now -----------------------------------------------------------------------------------------

local online, onlineTime -- [lower-case Name-Realm] = true
local rosterAsked = 0

local function GroupUnits()
  local units = {}
  if Ask(IsInRaid) then
    for number = 1, (tonumber((Ask(GetNumGroupMembers))) or 0) do
      units[#units + 1] = "raid" .. number
    end
  else
    for number = 1, 4 do
      units[#units + 1] = "party" .. number
    end
  end
  return units
end

function C.CraftOnline()
  if online and onlineTime == Now() then
    return online
  end
  online, onlineTime = {}, Now()
  if Ask(IsInGuild) then
    local total = tonumber((Ask(GetNumGuildMembers))) or 0
    for number = 1, math.min(total, 1000) do
      local name, _, _, _, _, _, _, _, isOnline = Ask(GetGuildRosterInfo, number)
      local full = FullName(name)
      if full and isOnline == true then
        online[full:lower()] = true
      end
    end
  end
  for _, unit in ipairs(GroupUnits()) do
    if Ask(UnitExists, unit) == true and Ask(UnitIsConnected, unit) == true then
      local full = FullName(Ask(GetUnitName, unit, true))
      if full then
        online[full:lower()] = true
      end
    end
  end
  return online
end

-- Fresh guild online states (the answer is GUILD_ROSTER_UPDATE), at most every 15 s.
function C.AskRoster()
  if Ask(IsInGuild) and C_GuildInfo and C_GuildInfo.GuildRoster and Now() - rosterAsked >= 15 then
    rosterAsked = Now()
    Ask(C_GuildInfo.GuildRoster)
  end
end

-- { { entry, online = true|false }, ... } for an item: online first, then guild, then by name; never this character.
function C.CraftersOf(itemID)
  local out = {}
  local list = type(itemID) == "number" and Index()[itemID]
  if not list then
    return out
  end
  local me = (OwnFull() or ""):lower()
  local now = C.CraftOnline()
  for _, entry in ipairs(list) do
    local key = entry.name:lower()
    if key ~= me then
      out[#out + 1] = { entry = entry, online = now[key] or false }
    end
  end
  table.sort(out, function(a, b)
    if a.online ~= b.online then
      return a.online
    end
    if (a.entry.guild or false) ~= (b.entry.guild or false) then
      return a.entry.guild or false
    end
    return a.entry.name:lower() < b.entry.name:lower()
  end)
  return out
end

-- Sending ------------------------------------------------------------------------------------------------

local queue = {} -- { { text, channel }, ... }
local pumping = false
local lastFull, lastAsk, lastSharedStamp = nil, nil, nil
local stampSent = {} -- [channel] = time of our last S there
local wantFull, wantStamp = {}, {} -- [channel] = true
local fullTimer, stampTimer = false, false
local asking = {} -- [lower-case name] = { channel, full }: an R we mean to send
local asked = {} -- [lower-case name] = time an R for them was heard or sent
local parts = {} -- [lower-case name] = { stamp, n, got, parts, time, skip }
local wasInGroup, wasInGuild = false, false

function C.CraftBlocked()
  if Ask(InCombatLockdown) then
    return true
  end
  local chat = C_ChatInfo
  -- (not AreOutgoingAddonChatMessagesRestricted: Forever's docs say it is false only where addons may send chat,
  -- "tournament realms allow it", so it may be true on every normal realm and would block for good; addon messages
  -- go out there. A refused message comes back as SendAddonMessage's result instead, see Pump.)
  local check = chat and chat.InChatMessagingLockdown
  return check ~= nil and Ask(check) == true
end

local function GroupChannel()
  local instance = LE_PARTY_CATEGORY_INSTANCE
  if instance and Ask(IsInGroup, instance) and not Ask(IsInGroup, LE_PARTY_CATEGORY_HOME) then
    return "INSTANCE_CHAT"
  end
  if Ask(IsInRaid) then
    return "RAID"
  end
  return Ask(IsInGroup) and "PARTY" or nil
end
C.CraftGroupChannel = GroupChannel

-- Where we may send now: GUILD in a guild, the group's channel in a group.
local function Channels()
  local out = {}
  if Ask(IsInGuild) then
    out[#out + 1] = "GUILD"
  end
  local group = GroupChannel()
  if group then
    out[#out + 1] = group
  end
  return out
end

-- A group channel asked for earlier is today's group channel (a party may have become a raid).
local function Current(channel)
  if channel == "GUILD" then
    return Ask(IsInGuild) and "GUILD" or nil
  end
  return GroupChannel()
end

-- SendAddonMessage's results that mean "not now": the message goes back to the front of the queue and waits this
-- many seconds (Enum.SendAddonMessageResult in Forever's ChatConstantsDocumentation: AddonMessageThrottle 3,
-- ChannelThrottle 8, AddOnMessageLockdown 11).
local function RetryAfter(result)
  local codes = Enum and Enum.SendAddonMessageResult or {}
  if result == (codes.AddOnMessageLockdown or 11) then
    return 10
  elseif result == (codes.AddonMessageThrottle or 3) or result == (codes.ChannelThrottle or 8) then
    return C.CRAFT_SEND_GAP
  end
end

local function Pump()
  pumping = false
  if #queue == 0 then
    return
  end
  if C.CraftBlocked() then
    pumping = true
    After(10, Pump) -- (PLAYER_REGEN_ENABLED pumps too)
    return
  end
  local send = C_ChatInfo and C_ChatInfo.SendAddonMessage or SendAddonMessage
  local item = table.remove(queue, 1)
  if send and C.CRAFT_CHANNELS[item.channel] then
    local ok, result = pcall(send, C.CRAFT_PREFIX, item.text, item.channel)
    local wait = ok and type(result) == "number" and RetryAfter(result)
    if wait then
      table.insert(queue, 1, item)
      pumping = true
      After(wait, Pump)
      return
    end
  end
  if #queue > 0 then
    pumping = true
    After(C.CRAFT_SEND_GAP, Pump)
  end
end

local function Queue(text, channel)
  channel = Current(channel)
  if not channel or #queue >= 200 then
    return false
  end
  for _, item in ipairs(queue) do
    if item.text == text and item.channel == channel then
      return true -- (already waiting)
    end
  end
  queue[#queue + 1] = { text = text, channel = channel }
  if not pumping then
    pumping = true
    After(0, Pump)
  end
  return true
end
C.CraftQueue = queue -- (tests)

-- Whether this character shares: the option is on and its recipes make something.
function C.SharesCrafts()
  return C.Settings().craftShare ~= false and next(C.Products()) ~= nil
end

local function SendFull()
  fullTimer = false
  if not next(wantFull) then
    return
  end
  if lastFull and Now() - lastFull < C.CRAFT_FULL_GAP then
    fullTimer = true
    After(C.CRAFT_FULL_GAP - (Now() - lastFull), SendFull)
    return
  end
  local channels = wantFull
  wantFull = {}
  if not C.SharesCrafts() then
    return
  end
  local messages, stamp = C.EncodeCrafts(C.OwnCrafts())
  local sent = false
  for channel in pairs(channels) do
    for _, text in ipairs(messages) do
      sent = Queue(text, channel) or sent
    end
  end
  if sent then
    lastFull, lastSharedStamp = Now(), stamp
  end
end

-- Our full list on `channel` (each a channel name) after `delay` seconds at the soonest, at most once in
-- C.CRAFT_FULL_GAP; wishes that come in meanwhile go out together.
function C.WantFullList(channels, delay)
  for _, channel in ipairs(channels) do
    wantFull[channel] = true
  end
  if fullTimer or not next(wantFull) then
    return
  end
  fullTimer = true
  local wait = delay or 2
  if lastFull then
    wait = math.max(wait, C.CRAFT_FULL_GAP - (Now() - lastFull))
  end
  After(wait, SendFull)
end

local function SendStamps()
  stampTimer = false
  local channels = wantStamp
  wantStamp = {}
  if not C.SharesCrafts() then
    return
  end
  local items = C.OwnCrafts()
  local text = ("%s:S:%s:%d"):format(VERSION, C.CraftStamp(items), #items)
  for channel in pairs(channels) do
    if not stampSent[channel] or Now() - stampSent[channel] >= 10 then
      if Queue(text, channel) then
        stampSent[channel] = Now()
      end
    end
  end
end

-- "My list is <stamp>" on `channels` after a random wait between `low` and `high` seconds.
function C.WantStamp(channels, low, high)
  for _, channel in ipairs(channels) do
    wantStamp[channel] = true
  end
  if stampTimer or not next(wantStamp) then
    return
  end
  stampTimer = true
  After(Random(low or 2, high or 8), SendStamps)
end

-- "Say your stamps" on `channels` (at most every C.CRAFT_ASK_GAP unless `force`). Returns whether it asked.
function C.AskCrafters(channels, force)
  channels = channels or Channels()
  if #channels == 0 or (not force and lastAsk and Now() - lastAsk < C.CRAFT_ASK_GAP) then
    return false
  end
  lastAsk = Now()
  for _, channel in ipairs(channels) do
    Queue(VERSION .. ":Q", channel)
  end
  return true
end

-- The "ask again" button: never more than once a minute.
function C.AskCraftersNow()
  if lastAsk and Now() - lastAsk < 60 then
    return false
  end
  C.AskRoster()
  return C.AskCrafters(nil, true)
end

local function SendAsks()
  for key, wish in pairs(asking) do
    asking[key] = nil
    if not asked[key] or Now() - asked[key] >= C.CRAFT_FULL_GAP then
      asked[key] = Now()
      Queue(("%s:R:%s"):format(VERSION, wish.full), wish.channel)
    end
  end
end

local function WantList(key, full, channel)
  if asked[key] and Now() - asked[key] < C.CRAFT_FULL_GAP then
    return
  end
  local first = next(asking) == nil
  asking[key] = { full = full, channel = channel }
  if first then
    After(Random(1, 5), SendAsks)
  end
end

-- Our list changed (a profession window learned recipes): kept for our other characters, and sent when it differs
-- from what we shared last.
function C.CraftsChanged()
  C.StoreOwnCrafts()
  if not C.craftStarted then
    return
  end
  local items = C.OwnCrafts()
  if C.Settings().craftShare == false then
    return
  end
  if #items == 0 then
    if lastSharedStamp then
      for _, channel in ipairs(Channels()) do
        Queue(VERSION .. ":X", channel)
      end
      lastSharedStamp = nil
    end
    return
  end
  if C.CraftStamp(items) ~= lastSharedStamp then
    C.WantFullList(Channels(), C.CRAFT_CHANGE_DELAY)
  end
end

-- The share option was switched: on = our stamp (others ask for the list), off = "forget mine".
function C.CraftShareChanged()
  if not C.craftStarted then
    return
  end
  if C.Settings().craftShare == false then
    wantFull, wantStamp = {}, {}
    for _, channel in ipairs(Channels()) do
      Queue(VERSION .. ":X", channel)
    end
    lastSharedStamp = nil
  else
    C.WantStamp(Channels(), 1, 2)
  end
end

-- Receiving ----------------------------------------------------------------------------------------------

-- A message (CHAT_MSG_ADDON). Returns what it was (tests): "S", "Q", "R", "L" (a part), "list" (a whole list
-- stored), "X" or nil.
function C.CraftReceive(prefix, text, channel, sender)
  if Secret(prefix) or Secret(text) or Secret(channel) or Secret(sender) then
    return nil -- (chat lockdown: unread)
  end
  if prefix ~= C.CRAFT_PREFIX or type(text) ~= "string" or type(channel) ~= "string" then
    return nil
  end
  if not C.CRAFT_CHANNELS[channel] then
    return nil -- (a whisper or anything else: not ours)
  end
  local full = FullName(sender)
  if not full or SameName(full, OwnFull() or "") then
    return nil
  end
  local version, kind, body = text:match("^(%d+):(%u):?(.*)$")
  if version ~= VERSION then
    return nil
  end
  local key = full:lower()
  local list = C.Crafters()
  local guild = channel == "GUILD"
  if kind == "Q" then
    C.WantStamp({ channel }, 2, 8)
    return "Q"
  elseif kind == "S" then
    local stamp, count = body:match("^([0-9a-z]+):(%d+)$")
    if not stamp then
      return nil
    end
    local entry = list[key]
    if entry and entry.stamp == stamp then
      entry.time = Now()
      if guild and not entry.guild then
        entry.guild = true
      end
      return "S"
    end
    if tonumber(count) > 0 then
      WantList(key, full, channel)
    end
    return "S"
  elseif kind == "R" then
    local target = body:match("^(%S+)$")
    if not target then
      return nil
    end
    if SameName(target, OwnFull() or "") then
      if C.SharesCrafts() then
        C.WantFullList({ channel }, 1)
      end
    else
      local other = (FullName(target) or target):lower()
      asked[other] = Now() -- someone asked already: their answer comes to us too
      asking[other] = nil
    end
    return "R"
  elseif kind == "L" then
    local stamp, part, total, ids = body:match("^([0-9a-z]+):(%d+):(%d+):(.*)$")
    part, total = tonumber(part), tonumber(total)
    if not stamp or part < 1 or total < 1 or part > total or total > C.CRAFT_MAX_PARTS then
      return nil
    end
    asking[key] = nil
    asked[key] = Now()
    local entry = list[key]
    local buffer = parts[key]
    if not buffer or buffer.stamp ~= stamp or buffer.total ~= total or Now() - buffer.time > C.CRAFT_PART_WAIT then
      buffer = { stamp = stamp, total = total, got = 0, parts = {}, time = Now(),
        skip = entry ~= nil and entry.stamp == stamp }
      parts[key] = buffer
    end
    if buffer.skip then
      -- (a list we have already)
      if entry then
        entry.time = Now()
        if guild then
          entry.guild = true
        end
      end
      return "L"
    end
    if not buffer.parts[part] then
      buffer.parts[part] = ids
      buffer.got = buffer.got + 1
    end
    if buffer.got < total then
      return "L"
    end
    parts[key] = nil
    local items = {}
    for number = 1, total do
      DecodeItems(buffer.parts[number], items)
    end
    table.sort(items)
    if #items == 0 or C.CraftStamp(items) ~= stamp then
      return nil -- (broken on the way)
    end
    Store(full, items, stamp, guild, false)
    return "list"
  elseif kind == "X" then
    if list[key] and not list[key].mine then
      list[key] = nil
      Changed()
    end
    parts[key], asking[key] = nil, nil
    return "X"
  end
  return nil
end

-- Item names -------------------------------------------------------------------------------------------------

local names = {} -- [itemID] = name (from the game)
local nameWait = false

local function ItemName(itemID)
  if names[itemID] then
    return names[itemID]
  end
  local name = C_Item and PlainString(Ask(C_Item.GetItemNameByID, itemID))
  if not name then
    name = PlainString(Ask(GetItemInfo, itemID))
  end
  if name then
    names[itemID] = name
  elseif C_Item and C_Item.RequestLoadItemDataByID then
    Ask(C_Item.RequestLoadItemDataByID, itemID)
  end
  return name
end
C.CraftItemName = ItemName

local function ItemLink(itemID)
  local _, link = Ask(C_Item and C_Item.GetItemInfo or GetItemInfo, itemID)
  return PlainString(link) or ItemName(itemID) or tostring(itemID)
end

local function ItemIcon(itemID)
  return (C_Item and Ask(C_Item.GetItemIconByID, itemID)) or Ask(GetItemIcon, itemID) or C.ICON
end

-- Search ------------------------------------------------------------------------------------------------

-- Rows for a search: { { itemID, name, entry, online }, ... }, online crafters first, then by item and crafter.
-- An item link searches that item; otherwise the words are looked for in the item names (C.Lower: any language).
-- Fewer than two letters: nothing.
function C.CraftResults(query)
  query = PlainString(query) or ""
  local out = {}
  local wanted = tonumber(query:match("|Hitem:(%d+)") or query:match("^%s*item:(%d+)"))
  local words
  if not wanted then
    words = C.Lower(query):gsub("^%s+", ""):gsub("%s+$", "")
    if #words < 2 then
      return out
    end
  end
  for itemID in pairs(Index()) do
    local match = wanted == itemID
    local name
    if not wanted then
      name = ItemName(itemID)
      match = name ~= nil and C.Lower(name):find(words, 1, true) ~= nil
    end
    if match then
      name = name or ItemName(itemID) or ("item:" .. itemID)
      for _, crafter in ipairs(C.CraftersOf(itemID)) do
        out[#out + 1] = { itemID = itemID, name = name, entry = crafter.entry, online = crafter.online }
      end
    end
  end
  table.sort(out, function(a, b)
    if a.online ~= b.online then
      return a.online
    end
    if a.name ~= b.name then
      return a.name < b.name
    end
    return a.entry.name:lower() < b.entry.name:lower()
  end)
  return out
end

-- The text Whisper puts in the chat box for an item.
function C.CraftAskText(itemID)
  return L["Hi! Could you craft %s for me?"]:format(ItemLink(itemID))
end

-- Opens the chat box with a whisper to `full` asking for the item. Sends nothing: Enter does.
function C.WhisperCrafter(full, itemID)
  full = PlainString(full)
  if not full then
    return false
  end
  local text = C.CraftAskText(itemID)
  if type(ChatFrameUtil) == "table" and type(ChatFrameUtil.SendTellWithMessage) == "function" then
    return (pcall(ChatFrameUtil.SendTellWithMessage, full, text))
  elseif type(ChatFrame_OpenChat) == "function" then
    return (pcall(ChatFrame_OpenChat, "/w " .. full .. " " .. text))
  end
  return false
end

-- The tooltip line --------------------------------------------------------------------------------------------

function C.CraftTooltipText(itemID)
  local crafters = C.CraftersOf(itemID)
  if #crafters == 0 then
    return nil
  end
  local shown = {}
  for number = 1, math.min(#crafters, C.CRAFT_TOOLTIP_NAMES) do
    local crafter = crafters[number]
    local name = C.CraftShortName(crafter.entry.name)
    shown[number] = crafter.online and ("|cffffffff" .. name .. "|r") or ("|cff9d9d9d" .. name .. "|r")
  end
  local names = table.concat(shown, ", ")
  if #crafters > C.CRAFT_TOOLTIP_NAMES then
    names = L["%s and %d more"]:format(names, #crafters - C.CRAFT_TOOLTIP_NAMES)
  end
  return L["Crafted by: %s"]:format(names)
end

local function ItemOf(tooltip, data)
  if type(data) == "table" and type(data.id) == "number" and not Secret(data.id) then
    return data.id
  end
  if tooltip.GetItem then
    local _, link = Ask(tooltip.GetItem, tooltip)
    link = PlainString(link)
    return link and tonumber(link:match("item:(%d+)"))
  end
end

function C.AddCraftTooltip(tooltip, data)
  if not (C.craftStarted and C.Settings().craftTooltip ~= false) or type(tooltip) ~= "table" then
    return
  end
  if tooltip.IsForbidden and Ask(tooltip.IsForbidden, tooltip) then
    return
  end
  local name = tooltip.GetName and Ask(tooltip.GetName, tooltip)
  if name ~= nil and (Secret(name) or name:find("Shopping", 1, true)) then
    return -- (the comparison tooltips beside the main one)
  end
  local itemID = ItemOf(tooltip, data)
  local text = itemID and C.CraftTooltipText(itemID)
  if text then
    local accent = C.Accent and C.Accent() or { 1, 0.82, 0 }
    tooltip:AddLine(text, accent[1], accent[2], accent[3], true)
  end
end

local function InstallTooltip()
  if C.craftTooltipInstalled then
    return
  end
  local function Safe(tooltip, data)
    local ok, err = pcall(C.AddCraftTooltip, tooltip, data)
    if not ok and geterrorhandler then
      geterrorhandler()(err)
    end
  end
  if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType
    and Enum.TooltipDataType.Item then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, Safe)
    C.craftTooltipInstalled = true
  elseif GameTooltip and GameTooltip.HookScript then
    pcall(GameTooltip.HookScript, GameTooltip, "OnTooltipSetItem", Safe)
    C.craftTooltipInstalled = true
  end
end

-- The options ---------------------------------------------------------------------------------------------

-- What each host's options page shows for this part (labels through C.CraftLabel).
C.CRAFT_CHECKS = {
  { key = "craftShare", label = "Share what this character can make with my guild and group" },
  { key = "craftTooltip", label = "Show who can make an item in its tooltip" },
}

function C.CraftLabel(text)
  local shown = {
    ["Share what this character can make with my guild and group"] = L["Share what this character can make with my guild and group"],
    ["Show who can make an item in its tooltip"] = L["Show who can make an item in its tooltip"],
  }
  return shown[text] or text
end

-- A check on a host's page was clicked.
function C.SetCraftOption(key, on)
  C.Settings()[key] = on and true or false
  if key == "craftShare" then
    C.CraftShareChanged()
  end
end

function C.CraftStatus()
  local crafters, items = C.CraftCounts()
  local mine = #C.OwnCrafts()
  local own = mine == 0 and L["Open your profession windows once so others can see what you make."]
    or L["You share %d items your recipes make."]:format(mine)
  if C.Settings().craftShare == false then
    own = L["You don't share what you make."]
  end
  return L["Lists from %d players (%d items)."]:format(crafters, items) .. " " .. own
end

-- The window ---------------------------------------------------------------------------------------------

local ROWS, ROW_HEIGHT, WIDTH = 12, 24, 500
local window

local function MakeButton(parent, width, height, text)
  local button = CreateFrame("Button", nil, parent)
  button:SetSize(width, height)
  button.label = button:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  button.label:SetPoint("CENTER")
  button.label:SetText(text)
  button.SetText = function(self, value)
    self.label:SetText(value)
  end
  button.GetText = function(self)
    return self.label:GetText()
  end
  if C.Look then
    C.Look(button)
  end
  return button
end

local function NewBox(parent, width, height)
  if C.NewEditBox then
    return C.NewEditBox(parent, width, height)
  end
  local box = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
  box:SetSize(width, height)
  box:SetAutoFocus(false)
  return box
end

function C.RefreshCrafters()
  if not window or not window:IsShown() then
    return
  end
  local query = window.search:GetText() or ""
  local results = C.CraftResults(query)
  window.results = results
  local maxOffset = math.max(0, #results - ROWS)
  window.offset = math.max(0, math.min(window.offset or 0, maxOffset))
  for number, row in ipairs(window.rows) do
    local result = results[number + window.offset]
    row:SetShown(result ~= nil)
    row.result = result
    if result then
      row.icon:SetTexture(ItemIcon(result.itemID))
      row.item:SetText(result.name)
      row.who:SetText(C.CraftShortName(result.entry.name))
      if result.online then
        row.who:SetTextColor(0.3, 1, 0.3)
        row.state:SetText(L["online"])
      else
        row.who:SetTextColor(0.62, 0.62, 0.62)
        row.state:SetText("")
      end
      row.whisper:SetShown(result.online)
    end
  end
  local letters = #C.Lower(query):gsub("%s", "")
  window.hint:SetShown(letters < 2 and not query:find("|Hitem:", 1, true))
  window.empty:SetShown(#results == 0 and not window.hint:IsShown())
  window.more:SetText(#results > ROWS and L["%d of %d (scroll for more)"]:format(
    math.min(ROWS, #results - window.offset), #results) or "")
  window.status:SetText(C.CraftStatus())
end

function C.ShowCrafters()
  if not window then
    window = C.PickerPanel(C.BUTTON_NAME .. "Crafters") -- (Alt + drag scaling: id crierCrafters)
    window:SetSize(WIDTH, 112 + ROWS * ROW_HEIGHT)
    window:SetPoint("CENTER", UIParent, "CENTER", 0, 80)
    window:SetMovable(true)
    window:RegisterForDrag("LeftButton")
    window:SetScript("OnDragStart", window.StartMoving)
    window:SetScript("OnDragStop", window.StopMovingOrSizing)
    local accent = C.Accent and C.Accent() or { 1, 0.82, 0 }
    window.title = window:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    window.title:SetPoint("TOPLEFT", 12, -10)
    window.title:SetText(L["Crafters"])
    window.title:SetTextColor(accent[1], accent[2], accent[3])
    window.close = MakeButton(window, 20, 20, "x")
    window.close:SetPoint("TOPRIGHT", -8, -6)
    window.close:SetScript("OnClick", function()
      window:Hide()
    end)
    window.ask = MakeButton(window, 90, 20, L["Ask again"])
    window.ask:SetPoint("RIGHT", window.close, "LEFT", -6, 0)
    window.ask:SetScript("OnClick", function()
      if C.AskCraftersNow() then
        C.Say(L["Asked your guild and group for their lists."])
      end
    end)
    window.search = NewBox(window, WIDTH - 40, 22)
    window.search:SetPoint("TOPLEFT", 18, -36)
    window.search:SetScript("OnTextChanged", function()
      window.offset = 0
      C.RefreshCrafters()
    end)
    window.search:SetScript("OnEscapePressed", window.search.ClearFocus)
    window.search:SetScript("OnEnterPressed", window.search.ClearFocus)
    C.WatchLinks(function()
      return window.search
    end)
    window.hint = window:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    window.hint:SetPoint("TOPLEFT", 14, -68)
    window.hint:SetWidth(WIDTH - 28)
    window.hint:SetJustifyH("LEFT")
    window.hint:SetText(L["Type an item or recipe name, or shift-click an item, to see who in your guild and group can make it."])
    window.empty = window:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    window.empty:SetPoint("TOPLEFT", 14, -68)
    window.empty:SetWidth(WIDTH - 28)
    window.empty:SetJustifyH("LEFT")
    window.empty:SetText(L["No one shares a recipe for that yet. Guild and group members with Trade Crier or Codex show up here."])
    window.rows = {}
    for number = 1, ROWS do
      local row = CreateFrame("Button", nil, window)
      row:SetSize(WIDTH - 24, ROW_HEIGHT - 2)
      row:SetPoint("TOPLEFT", 12, -64 - (number - 1) * ROW_HEIGHT)
      row.icon = row:CreateTexture(nil, "ARTWORK")
      row.icon:SetSize(18, 18)
      row.icon:SetPoint("LEFT", 0, 0)
      row.item = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
      row.item:SetPoint("LEFT", 24, 0)
      row.item:SetWidth(200)
      row.item:SetJustifyH("LEFT")
      row.item:SetWordWrap(false)
      row.who = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
      row.who:SetPoint("LEFT", 230, 0)
      row.who:SetWidth(120)
      row.who:SetJustifyH("LEFT")
      row.who:SetWordWrap(false)
      row.state = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
      row.state:SetPoint("LEFT", 352, 0)
      row.state:SetWidth(50)
      row.state:SetJustifyH("LEFT")
      row.whisper = MakeButton(row, 70, 20, L["Whisper##button"])
      row.whisper:SetPoint("RIGHT", 0, 0)
      row.whisper:SetScript("OnClick", function()
        if row.result then
          C.WhisperCrafter(row.result.entry.name, row.result.itemID)
        end
      end)
      row:SetScript("OnEnter", function(self)
        if self.result and GameTooltip then
          GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
          if GameTooltip.SetItemByID then
            GameTooltip:SetItemByID(self.result.itemID)
          else
            GameTooltip:AddLine(self.result.name)
          end
          GameTooltip:Show()
        end
      end)
      row:SetScript("OnLeave", function()
        if GameTooltip then
          GameTooltip:Hide()
        end
      end)
      window.rows[number] = row
    end
    window:EnableMouseWheel(true)
    window:SetScript("OnMouseWheel", function(_, delta)
      window.offset = (window.offset or 0) - (delta or 0) * 3
      C.RefreshCrafters()
    end)
    window.more = window:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    window.more:SetPoint("BOTTOMRIGHT", -12, 30)
    window.status = window:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    window.status:SetPoint("BOTTOMLEFT", 12, 10)
    window.status:SetWidth(WIDTH - 24)
    window.status:SetJustifyH("LEFT")
    window:HookScript("OnShow", function()
      C.AskRoster()
      C.AskCrafters() -- (at most every ten minutes)
      C.RefreshCrafters()
    end)
  end
  window:Show()
  C.RefreshCrafters()
  C.craftersWindow = window
  return window
end

-- Start --------------------------------------------------------------------------------------------------

local function Hello()
  local channels = Channels()
  if #channels == 0 then
    return
  end
  if C.SharesCrafts() then
    C.WantStamp(channels, 0, 1)
  end
  C.AskCrafters(channels)
end

local CRAFT_EVENTS = { "CHAT_MSG_ADDON", "GROUP_ROSTER_UPDATE", "PLAYER_GUILD_UPDATE", "GUILD_ROSTER_UPDATE",
  "PLAYER_REGEN_ENABLED", "GET_ITEM_INFO_RECEIVED" }

function C.CraftEvent(event, ...)
  if event == "CHAT_MSG_ADDON" then
    local prefix, text, channel, sender = ...
    C.CraftReceive(prefix, text, channel, sender)
  elseif event == "GROUP_ROSTER_UPDATE" then
    online = nil
    local group = GroupChannel()
    if group and not wasInGroup then
      -- just joined: our stamp to the group, theirs to us
      After(Random(3, 6), function()
        local now = GroupChannel()
        if now then
          if C.SharesCrafts() then
            C.WantStamp({ now }, 0, 1)
          end
          C.AskCrafters({ now }, true)
        end
      end)
    end
    wasInGroup = group ~= nil
  elseif event == "PLAYER_GUILD_UPDATE" then
    local inGuild = Ask(IsInGuild) and true or false
    if inGuild and not wasInGuild then
      After(Random(5, 10), Hello)
    end
    wasInGuild = inGuild
  elseif event == "GUILD_ROSTER_UPDATE" then
    online = nil
    C.RefreshCrafters()
  elseif event == "PLAYER_REGEN_ENABLED" then
    if #queue > 0 and not pumping then
      pumping = true
      After(1, Pump)
    end
  elseif event == "GET_ITEM_INFO_RECEIVED" then
    if window and window:IsShown() and not nameWait then
      nameWait = true
      After(0.5, function()
        nameWait = false
        C.RefreshCrafters()
      end)
    end
  end
end

-- From C.Start (Crier.lua), once.
function C.StartCrafters()
  if C.craftStarted then
    return
  end
  C.craftStarted = true
  local register = C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix or RegisterAddonMessagePrefix
  if register then
    pcall(register, C.CRAFT_PREFIX)
  end
  C.PruneCrafters()
  C.StoreOwnCrafts()
  -- what we have now is announced at login (S): others ask for it when theirs differs, so only a change is sent
  local own = C.OwnCrafts()
  lastSharedStamp = #own > 0 and C.CraftStamp(own) or nil
  wasInGroup = GroupChannel() ~= nil
  wasInGuild = Ask(IsInGuild) and true or false
  -- a learned list (CrierWatch.lua's C.StoreProducts) may be one to send
  if not C.craftHooked and type(C.StoreProducts) == "function" then
    C.craftHooked = true
    local store = C.StoreProducts
    C.StoreProducts = function(...)
      store(...)
      C.CraftsChanged()
    end
  end
  C.craftEvents = CreateFrame("Frame")
  for _, event in ipairs(CRAFT_EVENTS) do
    pcall(C.craftEvents.RegisterEvent, C.craftEvents, event)
  end
  C.craftEvents:SetScript("OnEvent", function(_, event, ...)
    C.CraftEvent(event, ...)
  end)
  InstallTooltip()
  After(Random(15, 25), Hello) -- (after the login burst)
end
