local addonName, ns = ...
local L = ns.L

-- Bags module, part 3d: the characters overview (2026-12-20, the user's "do all" of the competitor list; OneForAll's
-- "Characters"). `/codex alts`, the bag window's character menu and the Bags page open `CodexBagsAlts`: every
-- character Codex knows (CodexDB.bags.characters) with level, gold, rested XP, average item level of the saved
-- gear, free bag and bank slots, professions with skill (and crafting cooldowns from the Professions module's data,
-- when there are any) and when it was last seen. Columns sort by a click on their header (`altsSort`,
-- `altsDescending`). This character's level, XP, rested XP, resting and professions are written into its bag
-- record at login, on their events and at logout. Rested XP of the others is estimated from when they were last
-- seen (5 % of a level per 8 hours resting, a quarter of that elsewhere, at most 150 %).

local B = ns.bags
local UI = ns.UI

local AL = {}
B.alts = AL

AL.REST_PER_SECOND = 0.05 / 28800 -- of a level, while resting
AL.REST_CAP = 1.5

local function Readable(value)
  return B.Readable(value)
end

local function Num(value)
  if type(value) == "number" and Readable(value) then
    return value
  end
  return nil
end

local function Str(value)
  if type(value) == "string" and value ~= "" and Readable(value) then
    return value
  end
  return nil
end

local function Ask(fn, ...)
  if type(fn) ~= "function" then
    return nil
  end
  -- (n kept: GetProfessions returns nils between its indices)
  local result = { n = 0 }
  local function Pack(...)
    result.n = select("#", ...)
    for index = 1, result.n do
      result[index] = (select(index, ...))
    end
  end
  Pack(pcall(fn, ...))
  if not result[1] then
    return nil
  end
  return unpack(result, 2, result.n)
end

-- Recording ------------------------------------------------------------------------------------------------------

-- { { name, rank, max, line, icon } }: primary professions first, then the secondary ones (the skill list's
-- professions headers, by the game's own header names, when GetProfessions isn't there).
function AL.ReadProfessions()
  local list = {}
  if type(GetProfessions) == "function" and type(GetProfessionInfo) == "function" then
    local indices = { Ask(GetProfessions) }
    for slot = 1, 6 do
      local index = Num(indices[slot])
      if index then
        local name, icon, rank, max, _, _, line = Ask(GetProfessionInfo, index)
        if Str(name) and Num(rank) then
          list[#list + 1] = { name = name, rank = rank, max = Num(max), line = Num(line),
            icon = Num(icon) or Str(icon) }
        end
      end
    end
    if #list > 0 then
      return list
    end
  end
  local primary, secondary = Str(TRADE_SKILLS), Str(SECONDARY_SKILLS)
  local header
  for index = 1, Num(Ask(GetNumSkillLines)) or 0 do
    local name, isHeader, _, rank, _, _, max = Ask(GetSkillLineInfo, index)
    if isHeader then
      header = Str(name)
    elseif Str(name) and Num(rank) and header ~= nil and (header == primary or header == secondary) then
      list[#list + 1] = { name = name, rank = rank, max = Num(max) }
    end
  end
  return list
end

-- This character's level, XP and professions into its bag record.
function AL.Record()
  local me = B.Me()
  me.level = Num(Ask(UnitLevel, "player")) or me.level
  local xp, xpMax = Num(Ask(UnitXP, "player")), Num(Ask(UnitXPMax, "player"))
  if xp and xpMax then
    me.xp, me.xpMax = xp, xpMax
    me.rested = Num(Ask(GetXPExhaustion)) or 0
  end
  local atMax = Ask(IsPlayerAtEffectiveMaxLevel)
  if Readable(atMax) and type(atMax) == "boolean" then
    me.maxLevel = atMax or nil
  end
  local resting = Ask(IsResting)
  if Readable(resting) then
    me.resting = resting == true or nil
  end
  local professions = AL.ReadProfessions()
  if #professions > 0 then
    me.professions = professions
  end
  me.seen = time()
  return me
end

-- Reading a record -------------------------------------------------------------------------------------------------

-- Rested XP as a share of a level (1 = 100 %), estimated up to now for other characters; nil at max level or unknown.
function AL.Rested(char, mine)
  if not char or char.maxLevel or not Num(char.xpMax) or char.xpMax <= 0 then
    return nil
  end
  local share = (Num(char.rested) or 0) / char.xpMax
  if not mine and Num(char.seen) then
    local rate = AL.REST_PER_SECOND * (char.resting and 1 or 0.25)
    share = share + math.max(0, time() - char.seen) * rate
  end
  return math.min(AL.REST_CAP, share)
end

local function ItemLevelOf(link)
  if C_Item and C_Item.GetDetailedItemLevelInfo then
    local level = Num(Ask(C_Item.GetDetailedItemLevelInfo, link))
    if level then
      return level
    end
  end
  if C_Item and C_Item.GetItemInfo then
    local level = Num(select(4, Ask(C_Item.GetItemInfo, link)))
    if level then
      return level
    end
  end
  local id = B.ItemID(link)
  if id and C_Item and C_Item.RequestLoadItemDataByID then
    pcall(C_Item.RequestLoadItemDataByID, id)
  end
  return nil
end

AL.SKIP_SLOTS = { [0] = true, [4] = true, [19] = true } -- ammo, shirt, tabard

-- Average item level of the saved gear (a two-handed weapon counts for both hands), or nil.
function AL.ItemLevel(char)
  local sum, count = 0, 0
  local equipped = char and char.equipped or {}
  for slot, link in pairs(equipped) do
    if not AL.SKIP_SLOTS[slot] and type(link) == "string" then
      local level = ItemLevelOf(link)
      if level then
        sum, count = sum + level, count + 1
        if slot == 16 and not equipped[17] and C_Item and C_Item.GetItemInfoInstant then
          local equipLoc = select(4, Ask(C_Item.GetItemInfoInstant, link))
          if equipLoc == "INVTYPE_2HWEAPON" then
            sum, count = sum + level, count + 1
          end
        end
      end
    end
  end
  if count == 0 then
    return nil
  end
  return math.floor(sum / count + 0.5)
end

-- free, size of a saved container set (nil, nil when never seen).
function AL.Slots(containers)
  if type(containers) ~= "table" then
    return nil, nil
  end
  local _, free, size = B.SavedEntries(containers)
  return free, size
end

-- The Professions module's crafting cooldowns of one character: { ready, total, next (seconds to the next one) }.
function AL.Cooldowns(key)
  local P = ns.professions
  if not (P and type(P.CooldownCharacters) == "function" and ns.db and ns.db.professions) then
    return nil
  end
  local ok, list = pcall(P.CooldownCharacters)
  if not ok or type(list) ~= "table" then
    return nil
  end
  local now = time()
  for _, char in ipairs(list) do
    if char.key == key then
      local result = { ready = 0, total = 0, names = {} }
      for _, group in ipairs(char.groups or {}) do
        result.total = result.total + 1
        local left = (group.readyAt or 0) - now
        if left <= 0 then
          result.ready = result.ready + 1
        elseif not result.next or left < result.next then
          result.next = left
        end
        result.names[#result.names + 1] = { name = group.names and group.names[1] or "?", left = left }
      end
      return result.total > 0 and result or nil
    end
  end
  return nil
end

-- One row per known character: { key, mine, level, money, rested, ilvl, bagFree, bagSize, bankFree, bankSize, seen,
-- professions, cooldowns }.
function AL.Rows()
  local rows = {}
  local mine = B.PlayerKey()
  for _, key in ipairs(B.CharacterKeys(true)) do
    local char = B.Character(key)
    local row = { key = key, mine = key == mine, level = Num(char.level), money = Num(char.money) or 0,
      rested = AL.Rested(char, key == mine), ilvl = AL.ItemLevel(char), professions = char.professions or {},
      seen = key == mine and time() or Num(char.seen) or Num(char.updated) }
    row.bagFree, row.bagSize = AL.Slots(char.bags)
    row.bankFree, row.bankSize = AL.Slots(char.bank)
    row.cooldowns = AL.Cooldowns(key)
    rows[#rows + 1] = row
  end
  AL.Sort(rows)
  return rows
end

AL.SORTS = {
  name = function(row) return nil end, -- by key only
  level = function(row) return row.level end,
  money = function(row) return row.money end,
  rested = function(row) return row.rested end,
  ilvl = function(row) return row.ilvl end,
  bags = function(row) return row.bagFree end,
  bank = function(row) return row.bankFree end,
  seen = function(row) return row.seen end,
}

-- By the chosen column (unknown values last either way), then by key.
function AL.Sort(rows)
  local db = B.DB()
  local column = AL.SORTS[db.altsSort] and db.altsSort or "name"
  local value, down = AL.SORTS[column], db.altsDescending and true or false
  table.sort(rows, function(a, b)
    local va, vb = value(a), value(b)
    if va ~= vb then
      if va == nil or vb == nil then
        return vb == nil
      end
      if down then
        return va > vb
      end
      return va < vb
    end
    if down and column == "name" then
      return a.key > b.key
    end
    return a.key < b.key
  end)
  return rows
end

-- A click on a column's header: that column, or the other way round when it is already the one.
function AL.SetSort(column)
  local db = B.DB()
  if not AL.SORTS[column] then
    return
  end
  if db.altsSort == column then
    db.altsDescending = not db.altsDescending
  else
    db.altsSort = column
    -- numbers start with the most, names with A
    db.altsDescending = column ~= "name"
  end
  AL.Refresh()
end

-- Texts ------------------------------------------------------------------------------------------------------------

local function Percent(share)
  return share and (math.floor(share * 100 + 0.5) .. "%") or "-"
end

local function SlotsText(free, size)
  if not free then
    return "-"
  end
  return free .. " / " .. size
end

function AL.ProfessionText(row)
  local parts = {}
  for _, prof in ipairs(row.professions) do
    parts[#parts + 1] = prof.name .. " " .. prof.rank
  end
  return #parts > 0 and table.concat(parts, ", ") or "-"
end

function AL.CooldownText(row)
  local cd = row.cooldowns
  if not cd then
    return nil
  end
  if cd.ready > 0 then
    return L["%d ready##cooldowns"]:format(cd.ready)
  end
  local P = ns.professions
  local left = cd.next or 0
  local when = P and type(P.CooldownTime) == "function" and P.CooldownTime(left)
    or L["%dh"]:format(math.ceil(left / 3600))
  return L["next in %s"]:format(when)
end

function AL.ShowRowTooltip(owner, row)
  GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
  GameTooltip:AddLine(B.ColoredName(row.key))
  if row.level then
    GameTooltip:AddDoubleLine(L["Level"], tostring(row.level), 0.8, 0.8, 0.8, 1, 1, 1)
  end
  GameTooltip:AddDoubleLine(L["Gold"], ns.Money(row.money), 0.8, 0.8, 0.8, 1, 1, 1)
  if row.rested then
    GameTooltip:AddDoubleLine(L["Rested"], Percent(row.rested), 0.8, 0.8, 0.8, 1, 1, 1)
    if not row.mine then
      GameTooltip:AddLine(L["Rested XP of other characters is estimated from when they were last seen."], 0.6, 0.6, 0.6, true)
    end
  end
  for _, prof in ipairs(row.professions) do
    GameTooltip:AddDoubleLine(prof.name, prof.max and (prof.rank .. " / " .. prof.max) or tostring(prof.rank),
      1, 0.82, 0, 1, 1, 1)
  end
  local cd = row.cooldowns
  if cd then
    local P = ns.professions
    for _, entry in ipairs(cd.names) do
      local left = entry.left <= 0 and L["Ready"]
        or (P and type(P.CooldownTime) == "function" and P.CooldownTime(entry.left) or "")
      GameTooltip:AddDoubleLine("  " .. entry.name, left, 0.8, 0.8, 0.8, 1, 1, 1)
    end
  end
  GameTooltip:Show()
end

-- The window -------------------------------------------------------------------------------------------------------

-- Columns: key, header text, x, width, justify. Professions take what is left before "Last seen".
AL.COLUMNS = {
  { key = "name", text = L["Name"], x = 0, width = 170 },
  { key = "level", text = L["Level"], x = 176, width = 44, justify = "RIGHT" },
  { key = "money", text = L["Gold"], x = 226, width = 120, justify = "RIGHT" },
  { key = "rested", text = L["Rested"], x = 352, width = 56, justify = "RIGHT" },
  { key = "ilvl", text = L["Item level"], x = 414, width = 70, justify = "RIGHT" },
  { key = "bags", text = L["Bags"], x = 490, width = 70, justify = "RIGHT" },
  { key = "bank", text = L["Bank"], x = 566, width = 70, justify = "RIGHT" },
  { key = "profs", text = L["Professions"], x = 648, width = 196 },
  { key = "seen", text = L["Last seen"], x = 850, width = 70, justify = "RIGHT" },
}
AL.WIDTH = 920 + 32
AL.HEIGHT = 420

local win

local function Cell(row, column)
  local text = UI.Text(row, "body", 12, column.key == "name" and "text" or "bright")
  text:SetPoint("LEFT", row, "LEFT", 4 + column.x, 0)
  text:SetWidth(column.width)
  text:SetJustifyH(column.justify or "LEFT")
  text:SetWordWrap(false)
  return text
end

local function UpdateRow(row, data)
  row.data = data
  local cells = row.cells
  cells.name:SetText(B.ColoredName(data.key) .. (data.mine and (" |cff999999" .. L["(you)"] .. "|r") or ""))
  cells.level:SetText(data.level and tostring(data.level) or "-")
  cells.money:SetText(ns.Money(data.money))
  cells.rested:SetText(Percent(data.rested))
  cells.ilvl:SetText(data.ilvl and tostring(data.ilvl) or "-")
  cells.bags:SetText(SlotsText(data.bagFree, data.bagSize))
  cells.bank:SetText(SlotsText(data.bankFree, data.bankSize))
  local profs = AL.ProfessionText(data)
  local cd = AL.CooldownText(data)
  cells.profs:SetText(cd and (profs .. "  |cff999999" .. cd .. "|r") or profs)
  cells.seen:SetText(data.mine and L["now"] or (data.seen and L["%s ago"]:format(ns.Age(data.seen)) or "-"))
end

local function HeaderText(column)
  local db = B.DB()
  if db.altsSort == column.key then
    return column.text .. (db.altsDescending and " v" or " ^")
  end
  return column.text
end

function AL.Create()
  if win then
    return win
  end
  B.DB()
  win = B.NewWindow("CodexBagsAlts", "altsPoint", { "CENTER", "CENTER", 0, 60 })
  win:SetSize(AL.WIDTH, AL.HEIGHT)
  B.TitleBar(win)
  win.title:SetText(L["Characters"])
  win.headers = {}
  local top = -(5 + 36 + 10)
  for _, column in ipairs(AL.COLUMNS) do
    local header = CreateFrame("Button", nil, win)
    header:SetSize(column.width, 20)
    header:SetPoint("TOPLEFT", win, "TOPLEFT", 16 + 6 + column.x, top)
    header.text = UI.Text(header, "head", 11, "muted")
    header.text:SetAllPoints()
    header.text:SetJustifyH(column.justify or "LEFT")
    header.text:SetWordWrap(false)
    header.column = column
    if AL.SORTS[column.key] then
      header:SetScript("OnClick", function(self)
        AL.SetSort(self.column.key)
      end)
      local glow = header:CreateTexture(nil, "HIGHLIGHT")
      glow:SetAllPoints()
      UI.SetColor(glow, ns.Theme().accent, 0.1)
    end
    win.headers[#win.headers + 1] = header
  end
  win.list = UI.List(win, {
    rowHeight = 24,
    CreateRow = function(row)
      row.cells = {}
      for _, column in ipairs(AL.COLUMNS) do
        row.cells[column.key] = Cell(row, column)
      end
      row:SetScript("OnEnter", function(self)
        if self.data then
          AL.ShowRowTooltip(self, self.data)
        end
      end)
      row:SetScript("OnLeave", GameTooltip_Hide)
      row:SetScript("OnClick", function(self)
        -- that character's bags in the bag window (not while Baganator has the bags: Codex's window isn't made)
        if self.data and B.running then
          B.CreateWindow()
          if B.Window() and B.View(self.data.key, false) and not B.Window():IsShown() then
            B.Window():Show()
          end
        end
      end)
    end,
    UpdateRow = UpdateRow,
  })
  win.list:SetPoint("TOPLEFT", win, "TOPLEFT", 16, top - 24)
  win.list:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", -16, 40)
  win.total = UI.Text(win, "body", 12, "bright")
  win.total:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", -18, 14)
  win.total:SetJustifyH("RIGHT")
  win.note = UI.Text(win, "body", 11, "muted")
  win.note:SetPoint("BOTTOMLEFT", win, "BOTTOMLEFT", 18, 14)
  win.note:SetPoint("RIGHT", win.total, "LEFT", -12, 0)
  win.note:SetWordWrap(false)
  win.note:SetText(B.running and L["Click a column to sort, a character to see their bags."]
    or L["Click a column to sort."])
  win:SetScript("OnShow", function()
    AL.Refresh()
  end)
  win:SetScript("OnHide", function()
    GameTooltip_Hide()
  end)
  B.Scalable(win, "bagsAlts")
  return win
end

function AL.Refresh()
  if not (win and win:IsShown()) then
    return
  end
  for _, header in ipairs(win.headers) do
    header.text:SetText(HeaderText(header.column))
  end
  local rows = AL.Rows()
  win.list:SetItems(rows)
  local total = 0
  for _, row in ipairs(rows) do
    total = total + row.money
  end
  win.total:SetText(L["Total: %s"]:format(ns.Money(total)))
  win.rows = rows
end

function AL.Toggle()
  AL.Create()
  if win:IsShown() then
    win:Hide()
  else
    AL.Record()
    win:Show()
  end
  return win
end

function AL.Window()
  return win
end

-- Start-up -----------------------------------------------------------------------------------------------------

local EVENTS = { "PLAYER_ENTERING_WORLD", "PLAYER_LEVEL_UP", "PLAYER_XP_UPDATE", "UPDATE_EXHAUSTION",
  "PLAYER_UPDATE_RESTING", "SKILL_LINES_CHANGED", "PLAYER_LOGOUT" }

function AL.Enable()
  if AL.frame then
    return
  end
  AL.frame = CreateFrame("Frame")
  for _, event in ipairs(EVENTS) do
    pcall(AL.frame.RegisterEvent, AL.frame, event)
  end
  AL.frame:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LEVEL_UP" or event == "PLAYER_ENTERING_WORLD" then
      C_Timer.After(1, AL.Record) -- the new level / the professions arrive a moment later
    else
      AL.Record()
    end
    if event ~= "PLAYER_LOGOUT" then
      AL.Refresh()
    end
  end)
  ns.On("BAGS_CHANGED", function()
    AL.Refresh()
  end)
end
