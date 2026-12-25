-- BetterEbon - Affix Plan: the affixes on the worn gear, and which piece should carry which affix.
--
-- A piece takes only some kinds of affixes, an affix does not stack with itself, and only learned ones
-- can be engraved. The page finds the best way to spread them: as many as possible get a piece, those
-- with a star first, then the ones worn already, then the higher ranks. What can stay stays.
-- Nothing is engraved from here, that is done at the Enchanted Anvil.
--
-- The plan is made when the page opens and when the gear, the learned affixes or a mark changes.

local _, BE = ...
local UI, A, S = BE.UI, BE.Affixes, BE.Summary
local P = {}
BE.Plan = P

local ipairs, pairs, next, tonumber, type = ipairs, pairs, next, tonumber, type
local find, gmatch, format, concat = string.find, string.gmatch, string.format, table.concat
local huge = math.huge
local GetItemInfo, GetInventoryItemLink = GetItemInfo, GetInventoryItemLink

local STAR = "|TInterface\\AddOns\\BetterEbon\\Textures\\Star:13:13|t "

-- the slots that can carry an affix, in the order of the character window
local SLOTS = {
  { 1, "Head" }, { 2, "Neck" }, { 3, "Shoulders" }, { 15, "Back" }, { 5, "Chest" }, { 9, "Wrists" },
  { 10, "Hands" }, { 6, "Waist" }, { 7, "Legs" }, { 8, "Feet" }, { 11, "Ring 1" }, { 12, "Ring 2" },
  { 13, "Trinket 1" }, { 14, "Trinket 2" }, { 16, "Main hand" }, { 17, "Off hand" }, { 18, "Ranged" },
}

-- The kinds each type of item takes, as in the server's UI (extraction.lua, SLOT_CATEGORIES):
-- 1 Offensive, 2 Defensive, 3 Resource, 4 Utility, 5 Mobility.
local TAKES = {
  INVTYPE_HEAD = "24", INVTYPE_SHOULDER = "24", INVTYPE_CHEST = "24", INVTYPE_ROBE = "24", INVTYPE_LEGS = "24",
  INVTYPE_CLOAK = "24", INVTYPE_WRIST = "24", INVTYPE_WAIST = "24", INVTYPE_HAND = "14", INVTYPE_FEET = "25",
  INVTYPE_FINGER = "13", INVTYPE_NECK = "13", INVTYPE_TRINKET = "12345",
  INVTYPE_WEAPON = "1", INVTYPE_WEAPONMAINHAND = "1", INVTYPE_WEAPONOFFHAND = "1", INVTYPE_2HWEAPON = "1",
  INVTYPE_SHIELD = "1", INVTYPE_HOLDABLE = "1",
  INVTYPE_RANGED = "12345", INVTYPE_RANGEDRIGHT = "12345", INVTYPE_THROWN = "12345", INVTYPE_RELIC = "12345",
}
local KINDS = { "Offensive", "Defensive", "Resource", "Utility", "Mobility" }
local GOES_ON = {
  "neck, hands, rings, trinkets, weapons, ranged",
  "head, shoulders, back, chest, wrists, waist, legs, feet, trinkets, ranged",
  "neck, rings, trinkets, ranged",
  "head, shoulders, back, chest, wrists, hands, waist, legs, trinkets, ranged",
  "feet, trinkets, ranged",
}

-- What a place in the plan is worth. Each line outweighs everything below it.
local WORTH_STAR = 100000
local WORTH_WORN = 2000       -- worn now, or placed by the plan before: it does not change its mind halfway
local WORTH_RANK = 100        -- per rank
local WORTH_STAY, WORTH_PIECE, WORTH_LAST = 3, 2, 1    -- nothing to do; same piece, better rank; as planned before
local FORBIDDEN = 1e9

local marks                   -- this character's: familyId -> 1 (star) or -1 (left out)
local last = {}               -- the plan before: familyId -> slot
local page

-- ---------------------------------------------------------------- gear --

-- The worn pieces: { slot, place, link, name, affix, takes, problem }.
local function readGear()
  local gear = {}
  for _, slot in ipairs(SLOTS) do
    local link = GetInventoryItemLink("player", slot[1])
    if link then
      local name, _, quality, _, _, _, _, _, equipLoc = GetItemInfo(link)
      local piece = { slot = slot[1], place = slot[2], link = link, name = name or "?", affix = A.Of(link), takes = "" }
      if not piece.affix and A.Random(link) ~= 0 then
        piece.problem = "Random enchantment: cannot be engraved"
      elseif (quality or 0) < 3 then
        piece.problem = "Only rare or better pieces take an affix"
      elseif not TAKES[equipLoc] then
        piece.problem = "Takes no affix"
      else
        piece.takes = TAKES[equipLoc]
      end
      gear[#gear + 1] = piece
    end
  end
  return gear
end

-- ---------------------------------------------------------------- plan --

-- The rank an affix would have on a piece, nil where it cannot be, and whether it is there already.
-- worn: piece number -> rank it has there. One that is not learned can only stay where it is.
local function rankOn(family, worn, number, piece)
  local here = worn and worn[number]
  if here and here >= family.known then return here, true end
  if family.known > 0 and find(piece.takes, family.category, 1, true) then return family.known, false end
  return here, true
end

local function worthOf(family, worn, number, piece)
  local rank, stays = rankOn(family, worn, number, piece)
  if not rank then return nil end
  local worth = rank * WORTH_RANK
  if marks[family.id] == 1 then worth = worth + WORTH_STAR end
  if worn or last[family.id] then worth = worth + WORTH_WORN end
  if worn and worn[number] then worth = worth + (stays and WORTH_STAY or WORTH_PIECE) end
  if last[family.id] == piece.slot then worth = worth + WORTH_LAST end
  return worth
end

-- The assignment worth most in total (Hungarian method). worth[row][column] is nil where the two do not
-- go together. Returns row -> column; a row may stay without one.
local function assign(rows, columns, worth)
  local width = columns + rows      -- one blank column for each row
  local u, v, owner, from = {}, {}, {}, {}
  for i = 0, rows do u[i] = 0 end
  for j = 0, width do v[j], owner[j] = 0, 0 end
  for i = 1, rows do
    local least, used, at = {}, {}, 0
    for j = 0, width do least[j] = huge end
    owner[0] = i
    repeat
      used[at] = true
      local row, delta, nearest = owner[at], huge, nil
      for j = 1, width do
        if not used[j] then
          local cost = 0
          if j <= columns then cost = worth[row][j] and -worth[row][j] or FORBIDDEN end
          cost = cost - u[row] - v[j]
          if cost < least[j] then least[j], from[j] = cost, at end
          if least[j] < delta then delta, nearest = least[j], j end
        end
      end
      for j = 0, width do
        if used[j] then
          u[owner[j]] = u[owner[j]] + delta
          v[j] = v[j] - delta
        else
          least[j] = least[j] - delta
        end
      end
      at = nearest
    until owner[at] == 0
    repeat
      local before = from[at]
      owner[at] = owner[before]
      at = before
    until at == 0
  end
  local result = {}
  for j = 1, columns do
    if owner[j] ~= 0 then result[owner[j]] = j end
  end
  return result
end

-- The plan as rows for the list, and two lines that sum it up.
local function makePlan()
  local gear, wornOn = readGear(), {}
  for number, piece in ipairs(gear) do
    if piece.affix then
      local id = piece.affix.familyId
      wornOn[id] = wornOn[id] or {}
      wornOn[id][number] = piece.affix.rank
    end
  end

  local wanted, leftOut = {}, {}
  for _, family in ipairs(A.Families()) do
    if A.Mine(family) and (family.known > 0 or wornOn[family.id]) then
      local list = marks[family.id] == -1 and leftOut or wanted
      list[#list + 1] = family
    end
  end

  local worth = {}
  for number, piece in ipairs(gear) do
    worth[number] = {}
    for i, family in ipairs(wanted) do
      worth[number][i] = worthOf(family, wornOn[family.id], number, piece)
    end
  end
  local plan = assign(#gear, #wanted, worth)

  local rows, placed = {}, {}
  local count, changes, free, cost = 0, 0, 0, 0
  last = {}
  if #gear > 0 then rows[1] = { header = "Your gear", note = "engrave the yellow ones at the Enchanted Anvil" } end
  for number, piece in ipairs(gear) do
    local family = wanted[plan[number]]
    local item = { piece = piece, family = family }
    if family then
      item.rank, item.stays = rankOn(family, wornOn[family.id], number, piece)
      placed[family.id], last[family.id] = true, piece.slot
      count = count + 1
      if not item.stays then
        item.cost = family.ranks[item.rank].affix.applyCost or 0
        changes, cost = changes + 1, cost + item.cost
      end
    elseif not piece.problem then
      free = free + 1
    end
    rows[#rows + 1] = item
  end

  local function section(title, note, families, filter)
    local header
    for _, family in ipairs(families) do
      if not filter or not filter[family.id] then
        if not header then
          header = { header = title, note = note }
          rows[#rows + 1] = header
        end
        local rank = family.known
        for _, worn in pairs(wornOn[family.id] or {}) do
          if worn > rank then rank = worn end
        end
        rows[#rows + 1] = { family = family, rank = rank }
      end
    end
  end
  section("No piece left for", "left click gives one a star: it gets its place first", wanted, placed)
  section("Left out", "right click takes one back in", leftOut)

  if #gear == 0 or #A.Families() == 0 then return rows, "" end
  local summary
  if #wanted == 0 then
    summary = "You have not learned any affix yet."
  elseif count == #wanted then
    summary = format("|cff40ff40All %d of your affixes fit|r", count)
  else
    summary = format("|cffffd100%d of your %d affixes fit|r", count, #wanted)
  end
  if free > 0 then summary = format("%s, %d %s still free", summary, free, free == 1 and "piece is" or "pieces are") end
  if changes > 0 then
    summary = format("%s\n%d to engrave, together %s", summary, changes, S.Coins(cost))
  elseif count > 0 then
    summary = summary .. "\nNothing to change."
  end
  return rows, summary
end

-- ---------------------------------------------------------------- page --

local function nameOf(family, rank) return family.ranks[rank].name end

-- The affix on a piece would be gone for good: it is not learned at that rank.
local function isLost(item)
  local affix = item.piece and item.piece.affix
  if not affix or item.stays or not item.family then return false end
  for _, family in ipairs(A.Families()) do
    if family.id == affix.familyId then return affix.rank > family.known end
  end
  return false
end

local function kindsOf(piece)
  local names = {}
  for kind in gmatch(piece.takes, "%d") do names[#names + 1] = KINDS[tonumber(kind)] end
  return concat(names, ", ")
end

local function showTip(self)
  local item = self.item
  if not item or item.header then return end
  local piece, family = item.piece, item.family
  GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
  if piece then
    GameTooltip:SetInventoryItem("player", piece.slot)
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine(piece.problem or "Takes: " .. kindsOf(piece), 0.7, 0.7, 0.7, true)
  end
  if family then
    local affix = family.ranks[item.rank].affix
    local text = ExtractionService.DisplayText(affix) or ""
    local doubled = piece and ExtractionUI.IsTwoHandedForAffix(piece.link)
    if piece then
      GameTooltip:AddLine((item.stays and "Keep: " or "Engrave: ") .. nameOf(family, item.rank), 1, 0.82, 0)
    else
      GameTooltip:SetText(nameOf(family, item.rank), 1, 1, 1)
    end
    GameTooltip:AddLine(ExtractionUI.RenderAffixText(text, doubled) or text, 1, 0.5, 0, true)
    if not piece then
      GameTooltip:AddLine(format("%s: %s", KINDS[family.category], GOES_ON[family.category]), 0.7, 0.7, 0.7, true)
    end
    if isLost(item) then
      GameTooltip:AddLine(format("You have not learned %s. Engraving over it loses it.", A.NameOf(piece.affix)), 1, 0.38, 0.38, true)
    end
    local mark = marks[family.id]
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine(mark == 1 and "Left click: take the star away" or "Left click: star, gets its place first", 0.1, 1, 0.1)
    GameTooltip:AddLine(mark == -1 and "Right click: take it back in" or "Right click: leave it out", 0.1, 1, 0.1)
  end
  GameTooltip:Show()
end

local function createRow(row)
  UI.ItemRow(row)
  row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  row:SetScript("OnClick", function(self, mouse)
    local family = self.item and self.item.family
    if not family then return end
    PlaySound("igMainMenuOptionCheckBoxOn")
    local mark = mouse == "RightButton" and -1 or 1
    if marks[family.id] == mark then mark = nil end
    marks[family.id] = mark
    last = {}
    GameTooltip:Hide()
    P.Refresh()
  end)
  row:SetScript("OnEnter", showTip)
  row:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

local function pieceNote(item)
  local piece = item.piece
  local note = "|cffc0a060" .. piece.place .. "|r  "
  if not item.family then return note .. (piece.problem or "free, takes " .. kindsOf(piece)) end
  if item.stays then return note .. piece.name end
  if not piece.affix then return note .. "has no affix yet" end
  return note .. "now " .. (isLost(item) and "|cffff6060" .. A.NameOf(piece.affix) .. ", not learned|r" or A.NameOf(piece.affix))
end

local function updateRow(row, item)
  if item.piece then
    item.note = pieceNote(item)
  elseif item.family then
    item.note = format("|cffc0a060%s|r  %s", KINDS[item.family.category], GOES_ON[item.family.category])
  end
  if UI.FillItemRow(row, item) then return end
  local piece, family = item.piece, item.family
  row.icon:SetTexture(piece and GetInventoryItemTexture("player", piece.slot) or family and family.icon)
  if family then
    row.name:SetText((marks[family.id] == 1 and STAR or "") .. nameOf(family, item.rank)
      .. (piece and ExtractionUI.IsTwoHandedForAffix(piece.link) and " |cff909090(doubled)|r" or ""))
  else
    row.name:SetText("|cff909090" .. (piece.affix and A.NameOf(piece.affix) or "-") .. "|r")
  end
  row.count:SetText(piece and family and (item.stays and "|cff40ff40keep|r" or "|cffffd100engrave|r") or "")
  row.price:SetText(item.cost and S.Coins(item.cost) or "")
end

function P.Refresh()
  if page and page:IsVisible() then page:Refresh() end
end

function P.BuildPage(parent, top)
  page = UI.Page(parent, top)
  local status = UI.Text(page, "GameFontHighlightSmall")
  status:SetPoint("TOPLEFT", 4, -2)
  status:SetPoint("TOPRIGHT", -120, -2)
  status:SetHeight(26)
  status:SetJustifyV("TOP")
  local clear = UI.Button(page, "Clear marks", 110, function()
    for id in pairs(marks) do marks[id] = nil end
    last = {}
    P.Refresh()
  end)
  clear:SetPoint("TOPRIGHT", 0, 0)
  UI.Tip(clear, "Clear marks", "Takes away every star and takes back in what was left out, for this character.")
  local list = UI.List(page, 34, createRow, updateRow)
  list:SetPoint("TOPLEFT", 0, -32)
  list:SetPoint("BOTTOMRIGHT", 0, 0)

  function page:Refresh()
    local rows, summary = makePlan()
    clear:SetActive(next(marks) ~= nil)
    list:SetData(rows, true, "You wear nothing that could carry an affix.")
    status:SetText(#A.Families() == 0 and "Waiting for the server's list of affixes ..." or summary)
  end

  local function onGear(unit)
    if unit == "player" then BE.Once("plan.gear", 0.3, P.Refresh) end
  end
  local open = false
  page:SetScript("OnShow", function(self)
    if open then return end
    open = true
    A.Ensure()
    BE.On("UNIT_INVENTORY_CHANGED", onGear)
    self:Refresh()
  end)
  page:SetScript("OnHide", function()
    if not open then return end
    open = false
    BE.Off("UNIT_INVENTORY_CHANGED", onGear)
    BE.Cancel("plan.gear")
  end)
  return page
end

BE.OnReady(function()
  local character = (UnitName("player") or "?") .. " - " .. (GetRealmName() or "?")
  if type(BE.db.plan[character]) ~= "table" then BE.db.plan[character] = {} end
  marks = BE.db.plan[character]
end)
