local _, root = ...
-- Buff Tracker's ns, or Codex's codex.buffs (its `codex` field is Codex's ns): this file is the same in both
local inCodex = type(root.buffs) == "table" and root.buffs.codex == root
local ns = inCodex and root.buffs or root
local L = root.L

-- Sharing a tracked list (2026-12-03, the user's request): the tracked buffs as a text string to paste into another
-- character's Buff Tracker or Codex (the same format in both), and back.
--
-- Format: "BTL1:" + base64 of our own plain serialization + ":" + an 8-digit checksum, like Codex's profiles
-- (Profiles.lua CDX1). Serialization: S<length>:<text>, N<number>;, B1 / B0, T<key><value>...E. Read with our own
-- parser, never loadstring. The value is { v = 1, e = { entry... }, row = conditions or nil }; an entry keeps
-- n = name, m = mode, i = item, k = kind, a = aura, s = slot, x = enchant, w = wear, l = alert, c = icon,
-- r = its own conditions (Conditions.lua's shape, zones included). Everything is checked on import: types,
-- lengths, known modes / kinds / places / groups / talents / roles, zone keys; one wrong field refuses the string.

ns.LIST_PREFIX = "BTL1:"
local VERSION = 1
local MAX_TEXT = 30000
local MAX_ENTRIES = 60
local MAX_ZONES = 40
local MAX_DEPTH = 6
local MAX_NODES = 4000

-- Serialization ------------------------------------------------------------------------------------------------

local function Write(value, out, depth)
  local kind = type(value)
  if kind == "string" then
    out[#out + 1] = "S" .. #value .. ":" .. value
  elseif kind == "number" then
    if value ~= value or value == math.huge or value == -math.huge then
      return false
    end
    local whole = math.floor(value) == value and math.abs(value) < 2 ^ 52
    out[#out + 1] = "N" .. (whole and ("%d"):format(value) or ("%.17g"):format(value)) .. ";"
  elseif kind == "boolean" then
    out[#out + 1] = value and "B1" or "B0"
  elseif kind == "table" then
    if depth >= MAX_DEPTH then
      return false
    end
    out[#out + 1] = "T"
    local keys = {}
    for key in pairs(value) do
      if type(key) ~= "string" and type(key) ~= "number" then
        return false
      end
      keys[#keys + 1] = key
    end
    table.sort(keys, function(a, b)
      if type(a) == type(b) then
        return a < b
      end
      return type(a) == "number"
    end)
    for _, key in ipairs(keys) do
      if not Write(key, out, depth + 1) or not Write(value[key], out, depth + 1) then
        return false
      end
    end
    out[#out + 1] = "E"
  else
    return false
  end
  return true
end

local function Read(raw, pos, depth, budget)
  budget.nodes = budget.nodes + 1
  if budget.nodes > MAX_NODES then
    return nil
  end
  local tag = raw:sub(pos, pos)
  if tag == "S" then
    local digits, start = raw:match("^(%d+):()", pos + 1)
    if not digits or #digits > 5 then
      return nil
    end
    local stop = start + tonumber(digits) - 1
    if stop > #raw then
      return nil
    end
    return raw:sub(start, stop), stop + 1
  elseif tag == "N" then
    local digits, after = raw:match("^([%-%d%.eE%+]+);()", pos + 1)
    local number = digits and #digits <= 24 and tonumber(digits)
    if not number or number ~= number or number == math.huge or number == -math.huge then
      return nil
    end
    return number, after
  elseif tag == "B" then
    local flag = raw:sub(pos + 1, pos + 1)
    if flag == "1" then
      return true, pos + 2
    elseif flag == "0" then
      return false, pos + 2
    end
    return nil
  elseif tag == "T" then
    if depth >= MAX_DEPTH then
      return nil
    end
    local out = {}
    pos = pos + 1
    while true do
      local mark = raw:sub(pos, pos)
      if mark == "E" then
        return out, pos + 1
      elseif mark == "" then
        return nil
      end
      local key, value
      key, pos = Read(raw, pos, depth + 1, budget)
      if (type(key) ~= "string" and type(key) ~= "number") or out[key] ~= nil then
        return nil
      end
      value, pos = Read(raw, pos, depth + 1, budget)
      if value == nil then
        return nil
      end
      out[key] = value
    end
  end
  return nil
end

local ALPHABET = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local CHAR, INDEX = {}, {}
for index = 1, 64 do
  local char = ALPHABET:sub(index, index)
  CHAR[index - 1] = char
  INDEX[char] = index - 1
end

local function Encode64(raw)
  local out = {}
  for index = 1, #raw, 3 do
    local a, b, c = raw:byte(index, index + 2)
    local n = a * 65536 + (b or 0) * 256 + (c or 0)
    out[#out + 1] = CHAR[math.floor(n / 262144)] .. CHAR[math.floor(n / 4096) % 64]
      .. (b and CHAR[math.floor(n / 64) % 64] or "=") .. (c and CHAR[n % 64] or "=")
  end
  return table.concat(out)
end

local function Decode64(text)
  if #text == 0 or #text % 4 ~= 0 then
    return nil
  end
  local out = {}
  for index = 1, #text, 4 do
    local s3, s4 = text:sub(index + 2, index + 2), text:sub(index + 3, index + 3)
    local v1, v2 = INDEX[text:sub(index, index)], INDEX[text:sub(index + 1, index + 1)]
    local v3, v4 = INDEX[s3], INDEX[s4]
    local last = index + 3 == #text
    if not v1 or not v2 then
      return nil
    end
    if not v3 and not (last and s3 == "=" and s4 == "=") then
      return nil
    end
    if not v4 and not (last and s4 == "=") then
      return nil
    end
    local n = v1 * 262144 + v2 * 4096 + (v3 or 0) * 64 + (v4 or 0)
    out[#out + 1] = string.char(math.floor(n / 65536)) .. (v3 and string.char(math.floor(n / 256) % 256) or "")
      .. (v4 and string.char(n % 256) or "")
  end
  return table.concat(out)
end

local function Checksum(raw)
  local a, b = 1, 0
  for index = 1, #raw do
    a = (a + raw:byte(index)) % 65521
    b = (b + a) % 65521
  end
  return ("%04x%04x"):format(b, a)
end

-- Checks -------------------------------------------------------------------------------------------------------

local function Integer(value, low, high)
  return type(value) == "number" and math.floor(value) == value and value >= low and value <= high
end

local function Text(value, most)
  return type(value) == "string" and #value >= 1 and #value <= most and not value:find("|", 1, true)
    and not value:find("[%c]")
end

local function Keys(list)
  local keys = {}
  for _, item in ipairs(list or {}) do
    keys[item.key] = true
  end
  return keys
end

local SET_LISTS = { places = "PLACES", groups = "GROUPS", talents = "TALENTS", roles = "ROLES" }
local CONDITION_FIELDS = { places = true, groups = true, talents = true, roles = true, combat = true, zones = true }
local MODES = {}
for _, mode in ipairs(ns.MODES) do
  MODES[mode] = true
end
local KINDS = { worn = true, stock = true, aura = true, flask = true, food = true }
local ITEMLESS = { flask = true, food = true } -- (Items.lua's raid buffs: any flask / food buff, no item)
local ENTRY_FIELDS = { n = true, m = true, i = true, k = true, a = true, s = true, x = true, w = true, l = true,
  c = true, r = true }

-- A condition set from an import, as Conditions.lua keeps it, or nil when anything is wrong.
local function CleanConditions(value)
  if type(value) ~= "table" then
    return nil
  end
  local out = ns.CopyConditions(nil)
  for field, item in pairs(value) do
    if not CONDITION_FIELDS[field] then
      return nil
    end
    if SET_LISTS[field] then
      if type(item) ~= "table" then
        return nil
      end
      local known = Keys(ns[SET_LISTS[field]])
      out[field] = out[field] or {}
      for key, flag in pairs(item) do
        if not known[key] or flag ~= false then
          return nil
        end
        out[field][key] = false
      end
    elseif field == "combat" then
      if item ~= "in" and item ~= "out" then
        return nil
      end
      out.combat = item
    elseif field == "zones" then
      if type(item) ~= "table" then
        return nil
      end
      local zones, count = {}, 0
      for key, name in pairs(item) do
        count = count + 1
        if count > MAX_ZONES or type(key) ~= "string" or not key:match("^[mi]%d%d?%d?%d?%d?%d?%d?%d?$")
          or not Text(name, 80) then
          return nil
        end
        zones[key] = name
      end
      out.zones = next(zones) and zones or nil
    end
  end
  return out
end

-- Conditions to export: only what Conditions.lua's shape holds.
local function ExportConditions(conditions)
  if type(conditions) ~= "table" then
    return nil
  end
  local out = {}
  for field in pairs(SET_LISTS) do
    if type(conditions[field]) == "table" then
      for key, flag in pairs(conditions[field]) do
        if flag == false then
          out[field] = out[field] or {}
          out[field][key] = false
        end
      end
    end
  end
  if conditions.combat == "in" or conditions.combat == "out" then
    out.combat = conditions.combat
  end
  if type(conditions.zones) == "table" and next(conditions.zones) then
    out.zones = {}
    for key, name in pairs(conditions.zones) do
      out.zones[key] = name
    end
  end
  return out
end

-- One imported entry as a tracked entry, or nil when anything is wrong.
local function CleanEntry(value)
  if type(value) ~= "table" then
    return nil
  end
  for field in pairs(value) do
    if not ENTRY_FIELDS[field] then
      return nil
    end
  end
  if not Text(value.n, 100) or not MODES[value.m] then
    return nil
  end
  local entry = { name = value.n, mode = value.m }
  if value.i ~= nil then
    if not Integer(value.i, 1, 99999999) then
      return nil
    end
    entry.item = value.i
  end
  if value.k ~= nil then
    if not KINDS[value.k] then
      return nil
    end
    if ITEMLESS[value.k] then
      if entry.item or entry.name ~= ns.KIND_KEYS[value.k] then
        return nil
      end
    elseif not entry.item then
      return nil
    end
    entry.kind = value.k
  end
  if value.a ~= nil then
    if not Integer(value.a, 1, 999999999) or entry.kind ~= "aura" then
      return nil
    end
    entry.aura = value.a
  elseif entry.kind == "aura" then
    return nil
  end
  if value.s ~= nil then
    if value.s ~= 16 and value.s ~= 17 then
      return nil
    end
    entry.slot = value.s
  end
  if value.x ~= nil then
    if not Integer(value.x, 1, 999999) or not entry.slot then
      return nil
    end
    entry.enchant = value.x
  end
  if value.w ~= nil then
    if value.w ~= true then
      return nil
    end
    entry.wear = true
  end
  if value.l ~= nil then
    if value.l ~= true then
      return nil
    end
    entry.alert = true
  end
  if value.c ~= nil then
    if not Integer(value.c, 1, 999999999) then
      return nil
    end
    entry.icon = value.c
  end
  if ITEMLESS[entry.kind] and not entry.icon and ns.KindIcon then
    entry.icon = ns.KindIcon(entry.kind) -- (a path or a file ID: only file IDs travel in the string)
  end
  if value.r ~= nil then
    entry.conditions = CleanConditions(value.r)
    if not entry.conditions then
      return nil
    end
  end
  return entry
end

-- Export and import ---------------------------------------------------------------------------------------------

-- Any plain value as a list string (ExportList; tests build broken lists with it).
function ns.EncodeListValue(value)
  local out = {}
  if not Write(value, out, 0) then
    return nil
  end
  local raw = table.concat(out)
  return ns.LIST_PREFIX .. Encode64(raw) .. ":" .. Checksum(raw)
end

-- The tracked list (and the row's own rules) as a string.
function ns.ExportList()
  local entries = {}
  for _, entry in ipairs(ns.db.tracked) do
    local item = { n = entry.name, m = entry.mode, i = entry.item, k = entry.kind, a = entry.aura, s = entry.slot,
      x = entry.enchant, w = entry.wear and true or nil, l = entry.alert and true or nil,
      c = type(entry.icon) == "number" and entry.icon or nil, r = ExportConditions(entry.conditions) }
    entries[#entries + 1] = item
  end
  return ns.EncodeListValue({ v = VERSION, e = entries, row = ExportConditions(ns.db.conditions) }), #entries
end

local DAMAGED = L["The list string is damaged: copy the whole string again."]

-- A list string back to { entries = { entry... }, row = conditions or nil }, or nil and why.
function ns.DecodeList(text)
  if type(text) ~= "string" then
    return nil, L["Paste a list string first."]
  end
  text = text:gsub("%s+", "")
  if text == "" then
    return nil, L["Paste a list string first."]
  end
  if #text > MAX_TEXT then
    return nil, L["That is too long to be a tracked list."]
  end
  local version = text:match("^BTL(%d+):")
  if not version then
    return nil, L["That isn't a tracked list string (they start with BTL1:)."]
  end
  if tonumber(version) ~= VERSION then
    return nil, L["That list comes from a newer version. Update and try again."]
  end
  local body, sum = text:sub(#ns.LIST_PREFIX + 1):match("^([A-Za-z0-9%+/=]+):(%x%x%x%x%x%x%x%x)$")
  if not body then
    return nil, DAMAGED
  end
  local raw = Decode64(body)
  if not raw or Checksum(raw) ~= sum:lower() then
    return nil, DAMAGED
  end
  local value, after = Read(raw, 1, 0, { nodes = 0 })
  if type(value) ~= "table" or after ~= #raw + 1 or value.v ~= VERSION or type(value.e) ~= "table" then
    return nil, DAMAGED
  end
  for key in pairs(value) do
    if key ~= "v" and key ~= "e" and key ~= "row" then
      return nil, DAMAGED
    end
  end
  local count = 0
  for _ in pairs(value.e) do
    count = count + 1
  end
  if count > MAX_ENTRIES then
    return nil, L["That list is too long."]
  end
  for key in pairs(value.e) do
    if not Integer(key, 1, count) then
      return nil, DAMAGED -- (entries 1 to n, no holes)
    end
  end
  local list, seen = { entries = {} }, {}
  for index = 1, count do
    local entry = CleanEntry(value.e[index])
    if not entry then
      return nil, L["Entry %d of the list isn't valid."]:format(index)
    end
    local key = entry.name:lower()
    if not seen[key] then
      seen[key] = true
      list.entries[#list.entries + 1] = entry
    end
  end
  if value.row ~= nil then
    list.row = CleanConditions(value.row)
    if not list.row then
      return nil, DAMAGED
    end
  end
  return list
end

-- Imports a list string. mode "replace": the list (and the row's rules) replace yours; "merge": entries you don't
-- track yet are added. Returns added, skipped (already tracked), or nil and why.
function ns.ImportList(text, mode)
  local list, reason = ns.DecodeList(text)
  if not list then
    return nil, reason
  end
  local added, skipped = 0, 0
  if mode == "replace" then
    ns.db.tracked = {}
    for key in pairs(ns.state) do
      ns.state[key] = nil
    end
    if list.row then
      ns.db.conditions = list.row
    end
  end
  for _, entry in ipairs(list.entries) do
    if ns.IsTracked(entry.name) then
      skipped = skipped + 1
    else
      table.insert(ns.db.tracked, entry)
      added = added + 1
    end
  end
  ns.Changed()
  return added, skipped
end
