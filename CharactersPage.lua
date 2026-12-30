-- BetterEbon - Characters: the page of the BetterEbon window (/be chars) with all characters of the account in one table.
-- A click on one shows below it what it wears, what lies in its bags and banks, and the player's note about it. A search
-- finds an item on all of them, and "Valuables" lists what could be sold. What is shown was collected by Characters.lua.

local _, BE = ...
local UI, C, F = BE.UI, BE.Chars, BE.Friends
local G = {}
BE.CharactersPage = G

local ipairs, pairs = ipairs, pairs
local format, match, sort = string.format, string.match, table.sort
local floor = math.floor

local HEAD = 18             -- the heads of the columns
local DETAIL = 276          -- the height of the part below the table
local COLUMN, PIECE = 258, 27       -- the room of a worn piece: width and height
local IN_COLUMN = 6         -- pieces below each other
local RAID, RAIDS_IN_COLUMN = 20, 8 -- the height of a raid, and how many are below each other
local MOST_RAIDS = 24       -- as many as there is room for
local ICON, STEP = 28, 31   -- a bag or an item, and from one to the next
local IN_LINE = 24          -- items beside each other
local FIRST_LINE = 16       -- bags in the first line, beside the free slots; the next one has as many as items
local BAGS = FIRST_LINE + IN_LINE
local IN_TIP = 20           -- items in the tooltip of a bag
local TIGHT = 5             -- free slots from which on the number is yellow
local ASK = 20              -- unknown items the server is asked for at once
local UNKNOWN = "Interface\\Icons\\INV_Misc_QuestionMark"
local LOCKED = "Your account has not unlocked it yet."
local NO_COLOR = { r = 0.35, g = 0.35, b = 0.38 }       -- the client does not know the item yet
local GRAY = "|cff909090"

local page, list, detail, forget, box, results, valuables
local terms = {}            -- what is searched for
local valuing = false       -- the list shows what could be sold, and for how much
local lit                   -- the items of the bag the mouse is on; the others are dimmed
local selected              -- key of the character shown below the table
local view = 1              -- what of it: 1 = its gear, then the PLACES, then its raids

-- key: what a click on its head sorts by, see valueOf
local COLUMNS = {
  { "Name", key = "name", x = 8, width = 134, tip = "In the color of the class." },
  { "Item level", key = "itemLevel", right = 214, width = 62,
    tip = "The average of the worn gear, as in the character window. Empty slots count as 0. Point at a character to see "
      .. "the item level of each piece." },
  { "Level", key = "level", right = 262, width = 38, tip = "The level at its last logout." },
  { "Gear", key = "open", x = 280, width = 70,
    tip = "Whether the character wears its gear: equipped, how many slots are empty, or stripped." },
  { "Gold", key = "gold", right = 424, width = 66, tip = "The gold the character carries." },
  { "Bonus", key = "bonus", right = 478, width = 48,
    tip = "What the contracts of the Spirit Healer add to its next offering." },
  { "Ashes", key = "ashes", right = 534, width = 48, tip = "Soul Ashes of the run. An offering adds the bonus to them." },
  { "Offerings", key = "offerings", right = 602, width = 62,
    tip = "How many offerings it has left this week. They are all back on Tuesday, 3:00 UTC." },
  { "Raids", key = "raids", right = 650, width = 40,
    tip = "In how many raids it can still loot a boss, and of how many. Raids have no ID here: each boss can be looted "
      .. "once a week. They are all back on Tuesday, 3:00 UTC." },
  { "Note", key = "note", x = 668, width = 112, tip = "What you have written about it, see below." },
}

-- key, name, what to do to see it, and for the part of it that is no bag: name and icon
local PLACES = {
  { "bags", "Bags", "Log in once with this character to see its bags.",
    "Backpack", "Interface\\Buttons\\Button-Backpack-Up" },
  { "bank", "Bank", "Open the bank once with this character to see it here.",
    "The bank itself", "Interface\\Icons\\INV_Box_02" },
  { "extended", "Extended Bank", "Open the bank once with this character to see it here." },
  { "warband", "Warband Bank", "Open the bank once with any character of this realm to see it here." },
}

local RAIDS = #PLACES + 2   -- the last view

-- The currencies of the skill tree, and how the line about the run calls them.
local POOLS = { { "ash", "Ashes" }, { "shard", "Shards" }, { "essence", "Essence" }, { "artisan", "Artisan Souls" } }

-- ---------------------------------------------------------------- text --

local function gray(text) return GRAY .. text .. "|r" end

-- The name of an item from its link, in the color of its quality.
local function nameOf(link)
  local color, name = match(link, "|c(%x+)|H.-|h%[(.-)%]")
  return name and "|c" .. color .. name .. "|r" or link
end

local function qualityOf(link)
  local r, g, b = match(link, "|c%x%x(%x%x)(%x%x)(%x%x)")
  if not r then return 0.4, 0.4, 0.4 end
  return tonumber(r, 16) / 255, tonumber(g, 16) / 255, tonumber(b, 16) / 255
end

local function gearText(char)
  local state, open = C.GearState(char)
  if not state then return gray("log in once") end
  if state == "equipped" then return "|cff40ff40equipped|r" end
  if state == "stripped" then return "|cffff6060stripped|r" end
  return format("|cffffd100%d empty|r", open)
end

local function placeOf(char, key)
  if key == "warband" then return C.Warband(char.realm) end
  return char[key]
end

local function freeText(place)
  if not place then return gray("not seen yet") end
  if place.locked then return gray("locked") end
  if place.size == 0 then return gray("no bags") end
  local color = place.free == 0 and "|cffff6060" or place.free <= TIGHT and "|cffffd100" or "|cffffffff"
  return format("%s%d|r %s", color, place.free, gray(format("of %d free", place.size)))
end

-- From when that is, and for the Warband Bank who has seen it.
local function agoText(place) return UI.Ago(place.at) .. (place.by and " by " .. place.by or "") end

local function seenText(char)
  if char == C.Mine() then return "the character you play" end
  return char.seen and "last played " .. UI.Ago(char.seen) or "not played with this version yet"
end

local function classText(char)
  local class = char.class and LOCALIZED_CLASS_NAMES_MALE[char.class] or ""
  return char.level and format("level %d %s", char.level, class) or class
end

local function runText(char)
  local parts = {}
  if char.ashes then parts[#parts + 1] = BE.Stats.Short(char.ashes) .. " Ashes" end
  if char.shards then parts[#parts + 1] = BE.Stats.Short(char.shards) .. " Shards" end
  if char.multiplier then parts[#parts + 1] = format("%+.0f%% Ashes", char.multiplier * 100) end
  if char.bonus then parts[#parts + 1] = format("%.0f%% contract bonus", char.bonus) end
  local text = #parts > 0 and gray("Run: ") .. table.concat(parts, ", ") or ""
  local pools, free = C.Pools(char.realm), {}
  if not pools then return text end
  for i, info in ipairs(POOLS) do free[i] = BE.Stats.Short(pools[info[1]] or 0) .. " " .. info[2] end
  return text .. gray("    Free on the account: ") .. table.concat(free, ", ")
end

-- ------------------------------------------------------------- the table --

-- What a character has in a column, to sort by; nil if it is not known.
local function valueOf(char, key)
  if key == "offerings" then return (C.Offerings(char)) end
  if key == "raids" then return (BE.Raids.Count(char)) end
  return char[key]
end

local function cellsOf(char)
  local left, most = C.Offerings(char)
  local free, raids = BE.Raids.Count(char)
  return {
    UI.ClassIcon(char.class, 12) .. " " .. UI.ClassName(char.name, char.class),
    char.itemLevel and "|cffffd100" .. char.itemLevel .. "|r" or "",
    char.level or "",
    gearText(char),
    char.gold and C.Gold(char.gold) or "",
    char.bonus and format("%.0f%%", char.bonus) or "",
    char.ashes and BE.Stats.Short(char.ashes) or "",
    left and (left > 0 and format("%d/%d", left, most) or gray(format("0/%d", most))) or "",
    free and (free > 0 and format("%d/%d", free, raids) or gray(format("0/%d", raids))) or "",
    char.note or "",
  }
end

local function showTip(char, tip)
  local function line(label, value) tip:AddDoubleLine(label, value, 0.7, 0.7, 0.7, 1, 1, 1) end
  tip:SetText(char.name, 1, 0.82, 0)
  tip:AddLine(classText(char) .. ", " .. char.realm, 1, 1, 1)
  tip:AddLine(seenText(char), 0.7, 0.7, 0.7)
  if char.note then tip:AddLine("\"" .. char.note .. "\"", 1, 0.82, 0, true) end
  local sum = 0
  for _, slot in ipairs(char.gear and C.SLOTS or {}) do
    local link = char.gear[slot.id]
    local level = link and C.LevelOf(char, slot.id)
    sum = sum + (level or 0)
    if link then
      line(slot.name, nameOf(link) .. "  |cffffd100" .. (level or "?") .. "|r")
    elseif slot.id == C.OFF then
      line(slot.name, gray("empty, does not count"))
    else
      line(slot.name, gray("empty") .. "  |cffff60600|r")
    end
  end
  if char.itemLevel and char.gear then
    tip:AddDoubleLine("Item level", format("%d / %d slots = %d", sum, C.SlotsOf(char), char.itemLevel),
      1, 0.82, 0, 1, 0.82, 0)
  end
  for _, place in ipairs(PLACES) do
    if place[1] ~= "warband" and char[place[1]] then line(place[2], freeText(char[place[1]])) end
  end
  local free, raids = BE.Raids.Count(char)
  if free then line("Raids", format("%d of %d with a boss to loot", free, raids)) end
  UI.Hint("Click: show its gear, bags, banks and raids below", tip)
end

-- --------------------------------------------------------------- icons --

local function hover(frame)
  frame:SetScript("OnEnter", function(self)
    if not self.fill then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    self:fill(GameTooltip)
    GameTooltip:Show()
  end)
  frame:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

local function createIcon(parent, size)
  local icon = CreateFrame("Button", nil, parent)
  icon:SetSize(size or ICON, size or ICON)
  icon.texture = icon:CreateTexture(nil, "ARTWORK")
  icon.texture:SetPoint("TOPLEFT", 1, -1)
  icon.texture:SetPoint("BOTTOMRIGHT", -1, 1)
  icon.size = icon:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
  icon.size:SetPoint("BOTTOMRIGHT", -1, 2)
  hover(icon)
  return icon
end

local function paintIcon(icon, texture, r, g, b, empty)
  UI.Skin(icon, 0, 0, 0, 1)
  icon:SetBackdropBorderColor(r, g, b, 1)
  icon.texture:SetTexture(texture or UNKNOWN)
  if empty then icon.texture:SetTexCoord(0, 1, 0, 1) else icon.texture:SetTexCoord(0.07, 0.93, 0.07, 0.93) end
  icon.texture:SetAlpha(empty and 0.35 or 1)
end

-- ---------------------------------------------------------------- gear --

local function fillPiece(piece, tip)
  if piece.link then
    tip:SetHyperlink(piece.link)
    return UI.Hint("Shift click: link it in the chat", tip)
  end
  tip:SetText(piece.slot.name, 1, 0.82, 0)
  tip:AddLine("Nothing there.", 0.7, 0.7, 0.7)
end

-- A worn piece: its icon, its name, and below it the slot, the item level and the affix.
local function createPiece(parent, i, slot)
  local piece = CreateFrame("Button", nil, parent)
  piece:SetSize(COLUMN - 6, PIECE - 1)
  piece:SetPoint("TOPLEFT", floor((i - 1) / IN_COLUMN) * COLUMN, -((i - 1) % IN_COLUMN) * PIECE)
  piece:SetHighlightTexture("Interface\\Buttons\\WHITE8X8")
  piece:GetHighlightTexture():SetVertexColor(1, 1, 1, 0.07)
  piece.icon = createIcon(piece, PIECE - 2)
  piece.icon:SetPoint("LEFT")
  piece.icon:EnableMouse(false)
  for number, key in ipairs({ "name", "note" }) do
    local text = UI.Text(piece, "GameFontHighlightSmall")
    text:SetPoint("TOPLEFT", PIECE + 4, 12 - number * 13)
    text:SetSize(COLUMN - PIECE - 12, 12)
    piece[key] = text
  end
  piece.slot, piece.fill = slot, fillPiece
  hover(piece)
  piece:SetScript("OnClick", function(self)
    if self.link and IsModifiedClick() then HandleModifiedItemClick(self.link) end
  end)
  return piece
end

local function paintPiece(piece, char)
  local slot = piece.slot
  local link = char.gear and char.gear[slot.id]
  piece.link = link
  if not link then
    paintIcon(piece.icon, slot.empty, 0.25, 0.25, 0.28, true)
    piece.name:SetText(gray(slot.name))
    return piece.note:SetText(gray(char.gear and "empty" or "not seen yet"))
  end
  paintIcon(piece.icon, GetItemIcon(link), qualityOf(link))
  piece.name:SetText(nameOf(link))
  local level, affix = C.LevelOf(char, slot.id), BE.Affixes.Of(link)
  piece.note:SetText(gray(slot.name .. (level and ", item level " .. level or "")
    .. (affix and ", |r|cffffd100" .. BE.Affixes.NameOf(affix) or "")))
end

-- ------------------------------------------------------ bags and banks --

-- The bags of a place, equal ones together, the largest first: { id, size, count }.
local function kindsOf(place)
  local kinds, known = {}, {}
  for _, bag in ipairs(place and place.bags or {}) do
    local key = bag[1] .. ":" .. bag[2]
    if not known[key] then
      known[key] = { id = bag[1], size = bag[2], count = 0 }
      kinds[#kinds + 1] = known[key]
    end
    known[key].count = known[key].count + 1
  end
  sort(kinds, function(a, b)
    if a.size ~= b.size then return a.size > b.size end
    return a.id < b.id
  end)
  return kinds
end

local function bagName(kind) return kind.id > 0 and BE.ItemName(kind.id) or "A bag" end

-- Every bag in its order, the backpack or the bank itself first.
local function bagsOf(place)
  local bags = { place and place.own }
  for _, bag in ipairs(place and place.bags or {}) do bags[#bags + 1] = bag end
  return bags
end

-- [item id] = how many, as a list: the best quality first. Names the client does not know yet are asked for, a few at a
-- time, and the page is painted again once they are there.
local function sortedItems(items)
  local all, asked = {}, 0
  for id, count in pairs(items or {}) do
    local name, _, quality = GetItemInfo(id)
    if not name and asked < ASK then
      local _, new = BE.ItemName(id)
      if new then asked = asked + 1 end
    end
    all[#all + 1] = { id = id, count = count, name = name or "", quality = quality or -1 }
  end
  if asked > 0 then BE.Once("chars.names", 1, G.Refresh) end
  sort(all, function(a, b)
    if a.quality ~= b.quality then return a.quality > b.quality end
    if a.name ~= b.name then return a.name < b.name end
    return a.id < b.id
  end)
  return all
end

-- The tooltip of a bag: all that is in it.
local function fillBag(icon, tip)
  local bag, info = icon.bag, icon.info
  tip:SetText(icon.own and info[4] or bagName({ id = bag[1] }), 1, 0.82, 0)
  if not bag.items then
    tip:AddLine(format("%d slots", bag[2]), 1, 1, 1)
    return tip:AddLine("What is in it is not known yet. " .. info[3], 0.7, 0.7, 0.7, true)
  end
  tip:AddLine(format("%d of %d slots free", bag.free or 0, bag[2]), 1, 1, 1)
  local items = sortedItems(bag.items)
  if #items == 0 then return tip:AddLine("Nothing in there.", 0.7, 0.7, 0.7) end
  for i, item in ipairs(items) do
    if i > IN_TIP then
      tip:AddLine(format("and %d more", #items - IN_TIP), 0.7, 0.7, 0.7)
      break
    end
    local color = ITEM_QUALITY_COLORS[item.quality] or NO_COLOR
    tip:AddDoubleLine(item.name ~= "" and item.name or "loading ...", item.count, color.r, color.g, color.b, 1, 1, 1)
  end
end

-- The tooltip of a place: every bag in it, the empty bag slots, and from when that is.
local function fillPlace(line, tip)
  local place = line.place
  tip:SetText(line.info[2], 1, 0.82, 0)
  if not place then return tip:AddLine(line.info[3], 1, 1, 1, true) end
  if place.locked then return tip:AddLine(LOCKED, 1, 1, 1, true) end
  for _, kind in ipairs(kindsOf(place)) do
    tip:AddDoubleLine((kind.count > 1 and kind.count .. "x " or "") .. bagName(kind), kind.size .. " slots",
      1, 1, 1, 0.7, 0.7, 0.7)
  end
  local open = (place.slots or 0) - #place.bags
  if open > 0 then
    tip:AddLine(format("%d %s without a bag", open, open == 1 and "bag slot" or "bag slots"), 1, 0.82, 0)
  end
  if place.gold then tip:AddDoubleLine("Gold in the Warband Bank", C.Gold(place.gold), 0.7, 0.7, 0.7, 1, 1, 1) end
  tip:AddLine("As of " .. agoText(place) .. ".", 0.7, 0.7, 0.7)
  if place.by then tip:AddLine("All your characters share it. This is the newest look at it.", 0.7, 0.7, 0.7, true) end
end

local function fillItem(icon, tip)
  tip:SetHyperlink("item:" .. icon.item.id)
  UI.Hint("Shift click: link it in the chat", tip)
end

local function onItem(icon)
  local _, link = GetItemInfo(icon.item.id)
  if link and IsModifiedClick() then HandleModifiedItemClick(link) end
end

local function createItems(row)
  row:EnableMouse(false)
  row.icons = {}
  for i = 1, IN_LINE do
    local icon = createIcon(row)
    icon:SetPoint("LEFT", (i - 1) * STEP, 0)
    icon.fill = fillItem
    icon:SetScript("OnClick", onItem)
    row.icons[i] = icon
  end
end

local function paintItems(row, items)
  for i, icon in ipairs(row.icons) do
    local item = items[i]
    icon.item = item
    UI.Show(icon, item)
    if item then
      local color = ITEM_QUALITY_COLORS[item.quality] or NO_COLOR
      paintIcon(icon, GetItemIcon(item.id), color.r, color.g, color.b)
      icon.size:SetText(item.count > 1 and BE.Short(item.count) or "")
      icon:SetAlpha((not lit or lit[item.id]) and 1 or 0.2)
    end
  end
end

-- The same as lines for the list.
local function linesOf(items)
  local lines = {}
  for i, item in ipairs(sortedItems(items)) do
    local at = floor((i - 1) / IN_LINE) + 1
    lines[at] = lines[at] or {}
    lines[at][(i - 1) % IN_LINE + 1] = item
  end
  return lines
end

-- The bags of a place beside each other, and all that is in them below. While the mouse is on a bag, the items that are
-- not in it are dimmed.
local function createPlace(box)
  local view = CreateFrame("Frame", nil, box)
  local line = CreateFrame("Frame", nil, view)
  line:SetPoint("TOPLEFT")
  line:SetPoint("TOPRIGHT")
  line:EnableMouse(true)
  line.free = UI.Text(line, "GameFontHighlightSmall", "RIGHT")
  line.free:SetPoint("TOPRIGHT", 0, -8)
  line.more = UI.Text(line, "GameFontDisableSmall")
  line.more:SetPoint("TOPLEFT", FIRST_LINE * STEP + 2, -8)
  line.icons = {}
  local function light(items)
    lit = items
    view.list:Refresh()
  end
  for i = 1, BAGS do
    local icon, second = createIcon(line), i > FIRST_LINE
    icon:SetPoint("TOPLEFT", (second and i - FIRST_LINE - 1 or i - 1) * STEP, second and -STEP or 0)
    icon.fill = fillBag
    icon:HookScript("OnEnter", function(self) light(self.bag and self.bag.items) end)
    icon:HookScript("OnLeave", function() light(nil) end)
    line.icons[i] = icon
  end
  line:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_CURSOR")
    fillPlace(self, GameTooltip)
    GameTooltip:Show()
  end)
  line:SetScript("OnLeave", function() GameTooltip:Hide() end)
  view.line = line
  view.list = UI.List(view, STEP, createItems, paintItems)
  view.list:SetPoint("BOTTOMRIGHT")
  return view
end

local function paintPlace(view, char, info)
  local place, line = placeOf(char, info[1]), view.line
  local bags = bagsOf(place)
  line.place, line.info = place, info
  line.free:SetText(freeText(place) .. (place and gray(", " .. agoText(place)) or ""))
  line.more:SetText(#bags > BAGS and "+" .. #bags - BAGS or "")
  for i, icon in ipairs(line.icons) do
    local bag = bags[i]
    icon.bag, icon.info, icon.own = bag, info, bag and bag == place.own
    UI.Show(icon, bag)
    if bag then
      local id = bag[1]
      if id > 0 then BE.ItemName(id) end                 -- so that its tooltip knows the name
      paintIcon(icon, icon.own and info[5] or id > 0 and GetItemIcon(id), 0.35, 0.35, 0.38)
      icon.size:SetText(bag[2])
    end
  end
  local height = #bags > FIRST_LINE and STEP + ICON or ICON
  line:SetHeight(height)
  view.list:SetPoint("TOPLEFT", 0, -height - 6)

  local items = C.Items(char, info[1])
  local key = selected .. info[1]
  if view.key ~= key then lit = nil end
  view.list:SetData(linesOf(items), view.key == key,
    place and place.locked and LOCKED or items and "Nothing in there." or info[3])
  view.key = key
end

-- --------------------------------------------------------------- raids --

local function fillRaid(cell, tip)
  local raid = cell.one.raid
  tip:SetText(raid.name, 1, 0.82, 0)
  if raid.ilvl then tip:AddLine("Item level " .. raid.ilvl .. " on Normal", 1, 1, 1) end
  for _, boss in ipairs(raid.bosses) do
    local looted = BE.Raids.IsLooted(cell.char, boss)
    tip:AddDoubleLine(boss.name, looted and gray("looted") or "|cff40ff40free|r", 1, 1, 1, 1, 1, 1)
  end
  tip:AddLine("They are all back on Tuesday, 3:00 UTC.", 0.7, 0.7, 0.7)
end

-- Every raid with how much of it is left.
local function createRaids(box)
  local view = CreateFrame("Frame", nil, box)
  view.empty = UI.Text(view, "GameFontDisableSmall")
  view.empty:SetPoint("TOPLEFT", 0, -4)
  view.cells = {}
  for i = 1, MOST_RAIDS do
    local cell = CreateFrame("Frame", nil, view)
    cell:SetSize(COLUMN - 24, RAID)
    cell:SetPoint("TOPLEFT", floor((i - 1) / RAIDS_IN_COLUMN) * COLUMN, -((i - 1) % RAIDS_IN_COLUMN) * RAID)
    cell:EnableMouse(true)
    cell.state = UI.Text(cell, "GameFontHighlightSmall", "RIGHT")
    cell.state:SetPoint("RIGHT")
    cell.name = UI.Text(cell, "GameFontHighlightSmall")
    cell.name:SetPoint("LEFT")
    cell.fill = fillRaid
    hover(cell)
    view.cells[i] = cell
  end
  return view
end

local function paintRaids(view, char)
  local raids = BE.Raids.Of(char)
  view.empty:SetText(raids and "" or (char.level or 0) < BE.Raids.LEVEL and "It needs level 80 for the raids."
    or "Log in once with this character to see its raids.")
  for i, cell in ipairs(view.cells) do
    local one = raids and raids[i]
    cell.one, cell.char = one, char
    UI.Show(cell, one)
    if one then
      cell.name:SetText(one.raid.name)
      cell.state:SetText(BE.Raids.State(one))
    end
  end
end

-- ---------------------------------------------------- below the table --

local function chosen() return C.All()[selected] end

local function friendOf(char)
  return char.realm == C.Mine().realm and F.Mine()[char.name] or nil
end

local function createDetail(parent)
  local box = CreateFrame("Frame", nil, parent)
  UI.Skin(box, 0.04, 0.04, 0.05, 0.9, 0.20)
  box.name = UI.Text(box, "GameFontNormal")
  box.name:SetPoint("TOPLEFT", UI.PAD, -8)
  box.seen = UI.Text(box, "GameFontDisableSmall", "RIGHT")
  box.seen:SetPoint("TOPRIGHT", -UI.PAD, -9)
  box.run = UI.Text(box, "GameFontHighlightSmall")
  box.run:SetPoint("TOPLEFT", UI.PAD, -26)
  box.run:SetSize(parent.inner - 2 * UI.PAD, 12)

  local labels = { "Gear" }
  for i, info in ipairs(PLACES) do labels[i + 1] = info[2] end
  labels[RAIDS] = "Raids"
  box.tabs = UI.Tabs(box, 44, parent.inner - 2 * UI.PAD, labels, function(number)
    view = number
    G.Refresh()
  end)

  box.gear, box.pieces = CreateFrame("Frame", nil, box), {}
  for i, slot in ipairs(C.SLOTS) do box.pieces[i] = createPiece(box.gear, i, slot) end
  box.place, box.raids = createPlace(box), createRaids(box)
  for _, part in ipairs({ box.gear, box.place, box.raids }) do
    part:SetPoint("TOPLEFT", UI.PAD, -72)
    part:SetPoint("BOTTOMRIGHT", -UI.PAD, 38)
  end

  box.note = UI.EditBox(box, 380, "Your note, for example: needs gear", function(text)
    local char = chosen()
    if not char then return end
    text = BE.Trim(text)
    char.note = text ~= "" and text or nil
    BE.Once("chars.note", 0.3, G.Refresh)
  end)
  box.note:SetPoint("BOTTOMLEFT", UI.PAD, 8)
  box.note:SetScript("OnEscapePressed", box.note.ClearFocus)       -- it must not empty the note
  box.share = UI.Check(box, "Linked friends see this character", function()
    local own = friendOf(chosen())
    return own and not own.hidden
  end, function(value) F.SetHidden(chosen().name, not value) end,
    "Friends you are linked with see its name, level and class, and when it is online. Off: they do not even learn that "
      .. "it is yours.")
  box.share:SetPoint("LEFT", box.note, "RIGHT", 14, 0)
  return box
end

local function paintDetail()
  local char = chosen()
  detail.name:SetText(UI.ClassName(char.name, char.class) .. "  " .. gray(classText(char)
    .. (char.itemLevel and ", item level " .. char.itemLevel or "")))
  detail.seen:SetText(seenText(char))
  detail.run:SetText(runText(char))
  detail.tabs:Select(view)
  UI.Show(detail.gear, view == 1)
  UI.Show(detail.place, view > 1 and view < RAIDS)
  UI.Show(detail.raids, view == RAIDS)
  if view == 1 then
    for _, piece in ipairs(detail.pieces) do paintPiece(piece, char) end
  elseif view == RAIDS then
    paintRaids(detail.raids, char)
  else
    paintPlace(detail.place, char, PLACES[view - 1])
  end
  if detail.note.key ~= selected then       -- not while somebody types in it
    detail.note.key = selected
    detail.note.last = char.note or ""      -- setting it is not typing
    detail.note:SetText(char.note or "")
    detail.note:SetCursorPosition(0)
    detail.note:ClearFocus()
  end
  UI.Show(detail.share, friendOf(char))
  if friendOf(char) then detail.share:Sync() end
  UI.Show(forget, char ~= C.Mine())
end

-- -------------------------------------------------------------- search --

-- Shows what a character has in a place, "bags", "bank", "extended" or "warband", or its "raids".
local function open(key, place)
  selected, valuing = key, false
  if place == "raids" then view = RAIDS end
  for i, info in ipairs(PLACES) do
    if info[1] == place then view = i + 1 end
  end
  terms = {}
  box.last = ""                             -- emptying it is not typing
  box:SetText("")
  box:ClearFocus()
  G.Refresh()
end

-- Where a character has an item, in the order of PLACES.
local function firstPlace(char, id)
  for _, info in ipairs(PLACES) do
    local items = C.Items(char, info[1])
    if items and items[id] then return info[1] end
  end
end

local function openItem(item)
  local holder = item.holders[1]
  if holder.char then return open(holder.key, firstPlace(holder.char, item.id)) end
  local mine = C.Mine()
  for key, char in pairs(C.All()) do        -- the Warband Bank: everybody of that realm shows it
    if char.realm == holder.name and (char == mine or char.realm ~= mine.realm) then return open(key, "warband") end
  end
end

-- From the lists of what the quests need: a character and one of its items.
function G.Show(key, id)
  if not page or not page:IsVisible() then BE.OpenPage("characters") end
  if C.All()[key] then open(key, firstPlace(C.All()[key], id)) end
end

-- From the info bar: the raids of the character that is played.
function G.ShowRaids()
  if not page or not page:IsVisible() then BE.OpenPage("characters") end
  for key, char in pairs(C.All()) do
    if char == C.Mine() then return open(key, "raids") end
  end
end

-- What an item of the valuables would bring.
local function addWorth(tip, item)
  tip:AddLine(" ")
  if not item.each then
    tip:AddLine("No price is known yet. A scan beside the auction house brings it.", 0.7, 0.7, 0.7, true)
  else
    local exact, own = BE.Market.Exact, item.own
    local label = item.price[1] > 0 and "Lowest price, each" or "Nobody sells it. It was, each"
    tip:AddDoubleLine(own and label or label .. ", for any item with this affix", exact(item.each), 1, 1, 1, 1, 1, 1)
    if item.total > 1 then tip:AddDoubleLine("All " .. item.total, exact(item.worth), 1, 1, 1, 1, 1, 1) end
    tip:AddLine("Seen " .. UI.Ago(item.price[2]) .. (item.price[3] and "." or ", but not every auction was looked at."),
      0.7, 0.7, 0.7, true)
    if own then BE.Trade.AddLines(tip, item.base) end
  end
  tip:AddLine(" ")
end

local function createFound(row)
  UI.ItemRow(row)
  row:SetScript("OnEnter", function(self)
    if not self.item then return end
    self.priced = valuing
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetHyperlink(self.item.link or "item:" .. self.item.id)
    if valuing then addWorth(GameTooltip, self.item) else GameTooltip:AddLine(" ") end
    C.AddHolders(GameTooltip, self.item.holders)
    UI.Hint("Click: show it there")
    UI.Hint("Shift click: link it in the chat")
    GameTooltip:Show()
  end)
  row:SetScript("OnLeave", function() GameTooltip:Hide() end)
  row:SetScript("OnClick", function(self)
    if not self.item then return end
    if IsModifiedClick() then return onItem(self) end
    openItem(self.item)
  end)
end

local function paintFound(row, item)
  local name, _, quality = GetItemInfo(item.id)
  local color = ITEM_QUALITY_COLORS[quality] or NO_COLOR
  UI.FillItemRow(row, item)
  row.icon:SetTexture(GetItemIcon(item.id) or UNKNOWN)
  row.name:SetText(item.name or name or "")
  row.name:SetTextColor(color.r, color.g, color.b)
  if not valuing then
    row.count:SetText(item.total)
    return row.price:SetText("")
  end
  row.count:SetText(item.each and C.Gold(item.worth) or gray("no price yet"))
  row.price:SetText(item.each and format("%d x %s", item.total, BE.Stats.Money(item.each)) or item.total)
end

-- asked: how many names were asked for, so that they are there in a moment
local function fillResults(found, asked, emptyText)
  results:SetData(found, results.terms == terms and results.valuing == valuing, emptyText)
  results.terms, results.valuing = terms, valuing
  if asked > 0 then BE.Once("chars.names", 1, G.Refresh) end
end

local function paintResults()
  local found, unknown, asked = C.Find(terms)
  for _, item in ipairs(found) do item.note, item.name = C.Where(item.holders), GetItemInfo(item.id) or "" end
  sort(found, function(a, b)
    if a.name ~= b.name then return a.name < b.name end
    return a.id < b.id
  end)
  page.status:SetText(format("%d %s found, as of the last look at each of your bags and banks.%s", #found,
    #found == 1 and "item" or "items", asked > 0 and format(" %d names are still loading.", unknown) or ""))
  fillResults(found, asked, "None of your characters has that.")
end

-- "57 things for 12,345g together, at the lowest prices seen. 7 characters have not opened their bank yet."
local function paintValuables()
  local found, sum, _, asked = C.Valuables(terms)
  local priced, closed, realm = 0, 0, C.Mine().realm
  for _, item in ipairs(found) do
    item.note = C.Where(item.holders)
    if item.each then priced = priced + 1 end
  end
  for _, char in pairs(C.All()) do
    if char.realm == realm and not char.bank then closed = closed + 1 end
  end
  page.status:SetText(format("%d %s for %s together, at the lowest prices seen.", priced,
    priced == 1 and "thing" or "things", C.Gold(sum)) .. (closed > 0 and format(
    " |cffffd100%d %s not opened %s bank yet:|r what is in there is missing.", closed,
    closed == 1 and "character has" or "characters have", closed == 1 and "its" or "their") or ""))
  fillResults(found, asked, #terms > 0 and "Nothing like that is worth selling."
    or "No prices yet. Open the auction house and click \"Scan prices\" in the list beside it.")
end

-- ---------------------------------------------------------------- page --

StaticPopupDialogs["BETTEREBON_CHAR_FORGET"] = {
  text = "Take %s off your characters?\n\nWhat was remembered about it is gone, your note as well. Its statistics stay. "
    .. "If you play the character again, it is back.",
  button1 = YES, button2 = NO,
  OnAccept = function(_, key) C.Forget(key) end,
  timeout = 0, whileDead = 1, hideOnEscape = 1,
}

local function onHead(number)
  local settings, key = C.Settings(), COLUMNS[number].key
  if settings.sort == key then
    settings.down = not settings.down
  else
    settings.sort, settings.down = key, key ~= "name" and key ~= "note"
  end
  G.Refresh()
end

local function sorted()
  local settings, chars = C.Settings(), {}
  for key, char in pairs(C.All()) do
    chars[#chars + 1] = { key = key, char = char, value = valueOf(char, settings.sort) }
  end
  sort(chars, function(a, b)
    if a.value == b.value then return a.key < b.key end
    if a.value == nil or b.value == nil then return b.value == nil end       -- what is not known comes last
    if settings.down then return a.value > b.value end
    return a.value < b.value
  end)
  return chars
end

-- "10 characters with 12,345g together, 2,000g in the Warband Bank, 31 offerings left this week."
local function sumOf(chars)
  local gold, left = 0, 0
  for _, one in ipairs(chars) do
    gold, left = gold + (one.char.gold or 0), left + (C.Offerings(one.char) or 0)
  end
  local warband = C.Warband()
  return format("%d %s with %s together%s, %d %s left this week. Click one to see what it has.",
    #chars, #chars == 1 and "character" or "characters", C.Gold(gold),
    warband and (warband.gold or 0) > 0 and format(", %s in the Warband Bank", C.Gold(warband.gold)) or "",
    left, left == 1 and "offering" or "offerings")
end

function G.Refresh()
  if not page or not page:IsShown() then return end
  local searching = #terms > 0 or valuing
  valuables:SetSelected(valuing)
  for _, head in ipairs(list.heads) do UI.Show(head, not searching) end
  UI.Show(list, not searching)
  UI.Show(detail, not searching)
  UI.Show(results, searching)
  if searching then
    forget:Hide()
    if valuing then return paintValuables() end
    return paintResults()
  end
  local all, rows, chars = C.All(), {}, sorted()
  if not all[selected] then
    for _, one in ipairs(chars) do
      if one.char == C.Mine() then selected = one.key end
    end
  end
  for i, one in ipairs(chars) do
    rows[i] = {
      cells = cellsOf(one.char),
      share = one.key == selected and 1 or 0,
      tip = function(tip) showTip(one.char, tip) end,
      click = function()
        selected = one.key
        G.Refresh()
      end,
    }
  end
  for i, head in ipairs(list.heads) do
    local active = COLUMNS[i].key == C.Settings().sort
    head.text:SetTextColor(1, active and 1 or 0.82, active and 1 or 0)
  end
  page.status:SetText(sumOf(chars))
  list:SetData(rows, true)
  paintDetail()
end

function G.BuildPage(parent, top)
  page = UI.Page(parent, top)
  page.status = page:Status()
  results = page:Fill(UI.List(page, 34, createFound, paintFound))
  results:Hide()
  list = UI.Table(page, COLUMNS, page.y, onHead)
  page.y = page.y - HEAD
  page:Fill(list, DETAIL + UI.GAP)
  detail = createDetail(page)
  detail:SetPoint("BOTTOMLEFT")
  detail:SetPoint("BOTTOMRIGHT")
  detail:SetHeight(DETAIL)
  forget = UI.Button(page, "Remove character", 130, function()
    local dialog = StaticPopup_Show("BETTEREBON_CHAR_FORGET", chosen().name)
    if dialog then dialog.data = selected end
  end)
  forget:SetPoint("TOPRIGHT", 0, top - 14)                -- beside the name of the page
  box = UI.EditBox(page, 210, "Search an item on all characters", function(text)
    terms = BE.ParseSearch(text)
    BE.Once("chars.search", 0.2, G.Refresh)
  end)
  box:SetPoint("RIGHT", forget, "LEFT", -UI.GAP, 0)
  valuables = UI.Button(page, "Valuables", 90, function()
    valuing = not valuing
    G.Refresh()
  end)
  valuables:SetPoint("RIGHT", box, "LEFT", -UI.GAP, 0)
  UI.Tip(valuables, "Valuables", "What in the bags and banks of all your characters would bring more at the auction "
    .. "house than at a merchant, the most valuable first, and where it is. The prices are those of your searches and "
    .. "scans there.\n\nBound items are left out. Rare items without a price stand at the end.",
    "Click: show or hide it")
  BE.Summary.Watch(function()                             -- new prices
    if valuing then BE.Once("chars.worth", 0.3, G.Refresh) end
  end)
  UI.Tip(forget, "Remove character",
    "Takes the chosen character off this list, for example after you have deleted it. Asks first.")

  page.Refresh = G.Refresh
  function page:OnClose() detail.note:ClearFocus() end
  return page
end

C.OnChange(G.Refresh)
