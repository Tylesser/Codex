local _, ns = ...

-- Wuber (curseforge.com/wow/addons/wuber, github.com/WuberAddon/wuber) next to Codex (2026-12-30). Wuber draws its
-- drivers as buttons on the world map's canvas (its UI/Map/Base.lua and Map.lua, 3.0.2): 500 levels above the canvas,
-- on OpenMap's map at least 10 above its art, its route line 3 lower. The game's own pin levels start at 2000, so what
-- Codex draws at those levels lay over Wuber's drivers and took their hover and clicks.
--
-- With Wuber loaded Codex's pins go just under Wuber's, with one exception: on the game's own zone maps the explored
-- pieces (level 2002) lie over everything at Wuber's levels, Wuber's drivers included. A pin of ours moved down there
-- would be gone and nobody would gain by it, so a pin on an explored piece keeps its level. Without Wuber every
-- function here leaves things as they are. Only our own frames are touched; nothing of Wuber's is read.

local W = {}
ns.wuber = W
ns.API.wuber = W -- for Codex_Skins (the quest pins)

W.ABOVE = 500 -- Wuber's pins above the canvas (its LEVEL_ABOVE)
W.ABOVE_ART = 10 -- and above OpenMap's art, at least
W.ROUTE = 3 -- its route line is this far under its pins

local function Readable(value)
  return value ~= nil and not (issecretvalue and issecretvalue(value))
end

local function Num(value)
  return Readable(value) and type(value) == "number" and value or nil
end

local function Ask(object, method, ...)
  local fn = type(object) == "table" and object[method]
  if type(fn) ~= "function" then
    return nil
  end
  local ok, value = pcall(fn, object, ...)
  return ok and value or nil
end

function W.On()
  return ns.IsAddOnLoaded("Wuber") and true or false
end

-- The highest level under everything Wuber draws on this map, and whether OpenMap's map shows.
local function Ceiling(map)
  local scroll = type(map) == "table" and map.ScrollContainer
  local canvas = Ask(map, "GetCanvas") or type(scroll) == "table" and scroll.Child
  local base = Num(Ask(canvas, "GetFrameLevel"))
  if not base then
    return nil
  end
  local level = base + W.ABOVE
  local art = ns.openMap.ArtTop()
  if art then
    level = math.max(level, art + W.ABOVE_ART)
  end
  return level - W.ROUTE - 1, art ~= nil
end

local cache = {}
-- The explored pieces the game draws on a map (canvas units), read once per frame; false when they can't be read.
local function Pieces(mapID)
  local now = GetTime()
  if cache.mapID == mapID and cache.time == now then
    return cache.list
  end
  local list = {}
  local ok, found = pcall(C_MapExplorationInfo and C_MapExplorationInfo.GetExploredMapTextures, mapID)
  if not ok or (found ~= nil and not Readable(found)) then
    list = false
  end
  for _, info in ipairs(list and found or {}) do
    local x, y = Num(info.offsetX), Num(info.offsetY)
    local w, h = Num(info.textureWidth), Num(info.textureHeight)
    if not (x and y and w and h) then
      list = false
      break
    end
    list[#list + 1] = { x, y, x + w, y + h }
  end
  cache.mapID, cache.time, cache.list = mapID, now, list
  return list
end

-- Whether a pin at x, y (canvas units, down) reaching `radius` round it touches an explored piece; unknown = yes.
local function OnExplored(map, x, y, radius)
  local mapID = Num(Ask(map, "GetMapID"))
  local list = mapID and Pieces(mapID)
  if not (list and x and y) then
    return true
  end
  for _, piece in ipairs(list) do
    if x + radius > piece[1] and x - radius < piece[3] and y + radius > piece[2] and y - radius < piece[4] then
      return true
    end
  end
  return false
end

-- The level for a pin of ours that would be at `level`. `under`: how many levels below the highest place under Wuber
-- (keeps our own kinds in order).
function W.Level(map, level, x, y, radius, under)
  if not W.On() then
    return level
  end
  local ceiling, openMap = Ceiling(map)
  if not ceiling or level <= ceiling - under then
    return level
  end
  if not openMap and OnExplored(map, x, y, radius or 0) then
    return level
  end
  return ceiling - under
end

-- Gives a pin ({ holder, pin }) its level for the place it has now; nothing without Wuber.
function W.Fit(map, entry, level, x, y, radius, under)
  if W.On() then
    level = W.Level(map, level, x, y, radius, under)
    entry.holder:SetFrameLevel(level)
    entry.pin:SetFrameLevel(level)
  end
end

-- Runs `fn` when the player explores more (a new explored piece would lie over a pin that was moved down).
local watchers = {}
function W.OnExplore(owner, fn)
  if watchers[owner] or not W.On() then
    return
  end
  watchers[owner] = fn
  if not W.events then
    W.events = CreateFrame("Frame")
    W.events:RegisterEvent("MAP_EXPLORATION_UPDATED")
    W.events:SetScript("OnEvent", function()
      cache.mapID = nil
      for _, run in pairs(watchers) do
        run()
      end
    end)
  end
end
