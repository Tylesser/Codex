local _, ns = ...

-- OpenMap (curseforge.com/wow/addons/openmap, MIT) next to Codex (2026-12-17, a player's request on CurseForge).
-- OpenMap draws every zone as one map inside the game's world map: its art is a layer on the map canvas, the map
-- underneath ("host" here: what WorldMapFrame:GetMapID() says) quietly follows the view, and the view reaches past
-- that map's edge into its neighbours. Codex's pins are frames of ours on the same canvas, so on that map they need:
--   * a place from OpenMap's own geometry, also for spots on the neighbouring zones (0-1 = the host map's
--     rectangle, and past it): O.Rect, O.Project, O.Near
--   * a frame level above its art: O.FrameLevel
--   * the map under the cursor from OpenMap, not from the host map: O.CursorMap
-- Only OpenMap's public API is used (the global OpenMapAPI: "for other addons", versioned, read-only); every
-- function answers nil / false without OpenMap, with its map switched off and on maps it leaves to the game
-- (dungeons, battlegrounds), and Codex then does what it always did. In a fight OpenMap shows its map on a frame of
-- its own over the game's canvas, which the API doesn't give: our pins are back when the fight ends.

local O = {}
ns.openMap = O
ns.API.openMap = O -- for Codex_Skins (the quest pins)

O.NEAR = 0.85 -- pins this far (in host map widths / heights) past the host map's edge: what the view can reach
              -- before OpenMap puts another map underneath

local function Readable(value)
  return value ~= nil and not (issecretvalue and issecretvalue(value))
end

local function Num(value)
  return Readable(value) and type(value) == "number" and value or nil
end

local function Pass(ok, ...)
  if ok then
    return ...
  end
  return nil
end

local function Call(name, ...)
  local api = _G.OpenMapAPI
  local fn = type(api) == "table" and api[name]
  if type(fn) ~= "function" then
    return nil
  end
  return Pass(pcall(fn, ...))
end

-- Whether the world map shows OpenMap's map now.
function O.On()
  return Call("IsStitched") == true
end

-- A spot (0-1) of the map `mapID` on the host map: u, v (0-1 on it, outside that beyond its edge), or nil.
function O.Project(mapID, x, y, host)
  if not O.On() then
    return nil
  end
  local u, v = Call("WorldFromMap", mapID, x, y)
  u, v = Num(u), Num(v)
  if not (u and v) then
    return nil
  end
  u, v = Call("MapFromWorld", host, u, v)
  u, v = Num(u), Num(v)
  if u and v then
    return u, v
  end
  return nil
end

-- The rectangle of the map `mapID` on the host map: left, right, top, bottom, or nil.
function O.Rect(mapID, host)
  local left, top = O.Project(mapID, 0, 0, host)
  local right, bottom = O.Project(mapID, 1, 1, host)
  if left and right and right > left and bottom > top then
    return left, right, top, bottom
  end
  return nil
end

-- Whether a spot of the host map can come into view while that map is underneath.
function O.Near(u, v)
  return u >= -O.NEAR and u <= 1 + O.NEAR and v >= -O.NEAR and v <= 1 + O.NEAR
end

-- The highest level of OpenMap's art while its map shows, else nil.
function O.ArtTop()
  return O.On() and Num(Call("ArtTopLevel")) or nil
end

-- The frame level of one of the game's pin kinds, above OpenMap's art in any case; nil when its map isn't shown.
function O.FrameLevel(map, kind)
  if not O.On() then
    return nil
  end
  local top = O.ArtTop()
  local manager = type(map) == "table" and type(map.GetPinFrameLevelsManager) == "function"
    and Pass(pcall(map.GetPinFrameLevelsManager, map))
  local level
  if type(manager) == "table" and type(manager.GetValidFrameLevel) == "function" then
    level = Num(Pass(pcall(manager.GetValidFrameLevel, manager, kind)))
  end
  if top then
    return math.max(level or 0, top + 1)
  end
  return level
end

-- The zone or city under the cursor on OpenMap's map, or nil (cursor elsewhere, over the sea's world map: 947).
function O.CursorMap()
  local u, v = Call("CursorPosition")
  u, v = Num(u), Num(v)
  if not (u and v) then
    return nil
  end
  return Num(Call("MapAt", u, v))
end

-- Runs `fn` when the world map changes between OpenMap's map and the game's (a frame later: OpenMap tells it in the
-- middle of the game's own map change). `owner`: a table, one callback each.
function O.OnChange(owner, fn)
  local api = _G.OpenMapAPI
  if type(api) ~= "table" or type(api.RegisterCallback) ~= "function" then
    return false
  end
  return (pcall(api.RegisterCallback, owner, "OpenMap_StitchedChanged", function()
    C_Timer.After(0, fn)
  end))
end
