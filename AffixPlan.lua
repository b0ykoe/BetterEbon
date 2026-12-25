-- BetterEbon - Affix Plan: the affixes on the worn gear, and which piece should carry which affix.
--
-- A piece takes only some kinds of affixes, an affix does not stack with itself, and only learned ones
-- can be engraved. The page finds the best way to spread them: worth most in total by AffixWorth.lua,
-- those with a star first, and nothing moves for a small gain, since every engraving costs gold.
-- The same plan made as if everything were learned at the highest rank tells what is worth getting.
-- It is engraved from here too, on the worn pieces, with the request the Enchanted Anvil sends. That
-- costs gold, so it only happens after a confirmation that names every step.
--
-- The plan is made when the page opens and when the gear, the learned affixes or a mark changes.

local _, BE = ...
local UI, A, S, W = BE.UI, BE.Affixes, BE.Summary, BE.Worth
local P = {}
BE.Plan = P

local ipairs, pairs, next, tonumber, type = ipairs, pairs, next, tonumber, type
local find, gmatch, format, concat = string.find, string.gmatch, string.format, table.concat
local huge, floor, sort = math.huge, math.floor, table.sort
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

-- What a place in the plan is worth, in hundredths of a point of AffixWorth.lua (0 to 100 points, twice
-- that on a two-handed weapon), and what comes on top of it.
local WORTH_STAR = 100000     -- outweighs everything else
local WORTH_STAY = 1000       -- nothing to engrave, or planned like that before: it does not change its mind halfway
local WORTH_PIECE = 10        -- same piece, better rank
local WORTH_GET = 500         -- what an affix that is still to be learned has to be better by
local FORBIDDEN = 1e9

local marks                   -- this character's: familyId -> 1 (star) or -1 (left out)
local character               -- "Name - Realm"
local last = {}               -- the plan before: familyId -> slot
local page

-- ---------------------------------------------------------------- gear --

-- The worn pieces: { slot, place, link, name, affix, takes, problem, doubled }.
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
        piece.doubled = ExtractionUI.IsTwoHandedForAffix(link)    -- the affix counts twice
      end
      gear[#gear + 1] = piece
    end
  end
  return gear
end

-- ---------------------------------------------------------------- plan --

-- Worth an engraving at all: good for something, or the player wants it.
local function isUseful(family) return marks[family.id] == 1 or W.Of(family) > 0 end

-- The rank an affix would have on a piece, nil where it cannot be, and whether it is there already.
-- worn: piece number -> rank it has there. known: the rank that is learned, or taken for learned.
-- One that is not learned, or of no use, can only stay where it is.
local function rankOn(family, worn, number, piece, known)
  local here = worn and worn[number]
  if here and (here >= known or not isUseful(family)) then return here, true end
  if known > 0 and isUseful(family) and find(piece.takes, family.category, 1, true) then return known, false end
  return here, true
end

local function valueOf(family, rank, piece)
  return floor(W.Of(family) * W.RANK[rank] * (piece.doubled and 200 or 100)) + rank
end

local function worthOf(family, worn, number, piece, known)
  local rank, stays = rankOn(family, worn, number, piece, known)
  if not rank then return nil end
  local worth = valueOf(family, rank, piece)
  if marks[family.id] == 1 then worth = worth + WORTH_STAR end
  if stays or last[family.id] == piece.slot then
    worth = worth + WORTH_STAY
  elseif worn and worn[number] then
    worth = worth + WORTH_PIECE
  end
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

-- Rows for the affixes worth getting, the most useful first: what gets a piece as soon as everything is
-- learned at the highest rank. now: familyId -> its value in the plan with what is learned.
local function findBetter(gear, wornOn, families, now)
  local worth, get = {}, {}
  for number, piece in ipairs(gear) do
    worth[number], get[number] = {}, {}
    for i, family in ipairs(families) do
      local worn, top = wornOn[family.id], #family.ranks
      local best = worthOf(family, worn, number, piece, family.known)
      if family.known < top then
        local better = worthOf(family, worn, number, piece, top)
        if better and better - WORTH_GET > (best or 0) then
          best, get[number][i] = better - WORTH_GET, true
        end
      end
      worth[number][i] = best
    end
  end
  local bags, rows = A.InBags(), {}
  for number, i in pairs(assign(#gear, #families, worth)) do
    if get[number][i] then
      local family, piece = families[i], gear[number]
      rows[#rows + 1] = {
        family = family, rank = #family.ranks, target = piece, bag = bags[family.id],
        gain = valueOf(family, #family.ranks, piece) - (now[family.id] or 0) + (marks[family.id] == 1 and WORTH_STAR or 0),
      }
    end
  end
  sort(rows, function(a, b)
    if a.gain ~= b.gain then return a.gain > b.gain end
    return a.family.name < b.family.name
  end)
  return rows
end

-- The plan as rows for the list, two lines that sum it up, and how many pieces are to be engraved.
local function makePlan()
  if W.Read(BE.db.planRole[character]) then last = {} end
  local gear, wornOn = readGear(), {}
  for number, piece in ipairs(gear) do
    if piece.affix then
      local id = piece.affix.familyId
      wornOn[id] = wornOn[id] or {}
      wornOn[id][number] = piece.affix.rank
    end
  end

  -- wanted: to be placed; useless: learned, but nothing for this role; possible: with those not learned yet
  local wanted, useless, leftOut, possible = {}, {}, {}, {}
  for _, family in ipairs(A.Families()) do
    if A.Mine(family) then
      if marks[family.id] == -1 then
        leftOut[#leftOut + 1] = family
      else
        local worn = wornOn[family.id]
        if worn or isUseful(family) then
          possible[#possible + 1] = family
          if worn or family.known > 0 then wanted[#wanted + 1] = family end
        elseif family.known > 0 then
          useless[#useless + 1] = family
        end
      end
    end
  end

  local worth = {}
  for number, piece in ipairs(gear) do
    worth[number] = {}
    for i, family in ipairs(wanted) do
      worth[number][i] = worthOf(family, wornOn[family.id], number, piece, family.known)
    end
  end
  local plan = assign(#gear, #wanted, worth)

  local rows, placed = {}, {}      -- placed: familyId -> what it is worth where it goes
  local count, changes, free, cost = 0, 0, 0, 0
  last = {}
  if #gear > 0 then rows[1] = { header = "Your gear", note = "engraved while you wear it, next to an Enchanted Anvil" } end
  for number, piece in ipairs(gear) do
    local family = wanted[plan[number]]
    local item = { piece = piece, family = family }
    if family then
      item.rank, item.stays = rankOn(family, wornOn[family.id], number, piece, family.known)
      placed[family.id], last[family.id] = valueOf(family, item.rank, piece), piece.slot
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
        rows[#rows + 1] = { family = family, rank = rank > 0 and rank or #family.ranks }
      end
    end
  end
  -- made like the plan will be once they are learned, with this one as the plan before
  local better = findBetter(gear, wornOn, possible, placed)
  if #better > 0 then
    rows[#rows + 1] = { header = "Worth getting", note = "the best first, an estimate for: " .. W.Label() }
    for _, item in ipairs(better) do rows[#rows + 1] = item end
  end
  section("No piece left for", "left click gives one a star: it gets its place first", wanted, placed)
  section("Nothing for your role", "left click gives one a star: it gets a place all the same", useless)
  section("Left out", "right click takes one back in", leftOut)

  if #gear == 0 or #A.Families() == 0 then return rows, "", 0 end
  local summary
  if #wanted == 0 then
    summary = "You have not learned any affix that is of use to you."
  elseif count == #wanted then
    summary = format("|cff40ff40All %d of your useful affixes fit|r", count)
  else
    summary = format("|cffffd100%d of your %d useful affixes fit|r", count, #wanted)
  end
  if free > 0 then summary = format("%s, %d %s still free", summary, free, free == 1 and "piece is" or "pieces are") end
  summary = summary .. "\n" .. (changes > 0 and format("%d to engrave, together %s", changes, S.Coins(cost)) or "Nothing to engrave")
  if #better > 0 then summary = format("%s, %d worth getting", summary, #better) end
  return rows, summary, changes
end

-- ------------------------------------------------------------- engrave --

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

local WORN = 255              -- the server's bag of the worn pieces; it counts their slots from 0
local REPLY_WAIT = 8          -- seconds
local STEP_GAP = 0.3          -- seconds between an answer and the next request

local job                     -- { steps, done, waiting, stopping } while engraving

local function finish(reason)
  local done, all = job.done, #job.steps
  job = nil
  BE.Cancel("plan.engrave")
  if done == all then
    BE.Print(format("%d %s engraved.", done, done == 1 and "affix" or "affixes"))
  else
    BE.Print(format("%d of %d affixes engraved. %s", done, all, reason or "The server refused the next one."))
  end
  P.Refresh()
end

-- One request at a time: the next one goes out after the server has said yes to the one before.
local function nextStep()
  local step = job.steps[job.done + 1]
  if GetInventoryItemLink("player", step.slot) ~= step.link then
    return finish(step.place .. " is not the same item any more.")
  elseif GetMoney() < step.cost then
    return finish("You do not have enough gold.")
  end
  job.waiting = true
  BE.After("plan.engrave", REPLY_WAIT, function() finish("The server did not answer.") end)
  ExtractionService.RequestApplyAffix(step.spell, WORN, step.slot - 1)
end

local function onReply(done, reason)
  if not job or not job.waiting then return end     -- engraved at the anvil's own window
  job.waiting = false
  if not done then return finish(reason) end
  BE.After("plan.gear", 0.6, P.Refresh)     -- the item link follows a moment after the answer
  job.done = job.done + 1
  if job.done == #job.steps or job.stopping then return finish("Stopped.") end
  BE.After("plan.engrave", STEP_GAP, nextStep)
  P.Refresh()
end

-- A request that is out cannot be taken back: its answer is still waited for.
local function stopEngraving()
  if job.waiting then job.stopping = true else finish("Stopped.") end
end

StaticPopupDialogs["BETTEREBON_ENGRAVE"] = {
  text = "Engrave your worn gear?\n\n%s\n\nCost: %s",
  button1 = YES, button2 = NO,
  OnAccept = function(_, steps)
    if job then return end
    job = { steps = steps, done = 0 }
    nextStep()
    P.Refresh()
  end,
  timeout = 0, whileDead = 1, hideOnEscape = 1, showAlert = 1,
}

-- The popup does exactly the steps it names, whatever the plan says meanwhile.
local function askToEngrave(items)
  local steps, lines, cost = {}, {}, 0
  for _, item in ipairs(items) do
    if item.piece and item.cost then
      local piece = item.piece
      steps[#steps + 1] = {
        slot = piece.slot, place = piece.place, link = piece.link, cost = item.cost,
        spell = item.family.ranks[item.rank].affix.id,
      }
      lines[#lines + 1] = piece.place .. ": |cff40ff40" .. nameOf(item.family, item.rank) .. "|r"
        .. (isLost(item) and "\n|cffff6060loses " .. A.NameOf(piece.affix) .. ", which you have not learned|r" or "")
      cost = cost + item.cost
    end
  end
  if #steps == 0 or job then return end
  if GetMoney() < cost then
    return BE.Print(format("Engraving that costs %s, you have %s.", S.Coins(cost), S.Coins(GetMoney())))
  end
  StaticPopup_Show("BETTEREBON_ENGRAVE", concat(lines, "\n"), S.Coins(cost), steps)
end

-- ---------------------------------------------------------------- page --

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
    local place = piece or item.target
    local doubled = place and place.doubled
    local worth = W.Of(family)
    if piece then
      GameTooltip:AddLine((item.stays and "Keep: " or "Engrave: ") .. nameOf(family, item.rank), 1, 0.82, 0)
    else
      GameTooltip:SetText(nameOf(family, item.rank), 1, 1, 1)
    end
    GameTooltip:AddLine(ExtractionUI.RenderAffixText(text, doubled) or text, 1, 0.5, 0, true)
    if not piece then
      GameTooltip:AddLine(format("%s: %s", KINDS[family.category], GOES_ON[family.category]), 0.7, 0.7, 0.7, true)
    end
    GameTooltip:AddLine(format("For %s: %s (%d of 100, an estimate)", W.Label(), W.Word(worth), worth), 0.75, 0.63, 0.38, true)
    if isLost(item) then
      GameTooltip:AddLine(format("You have not learned %s. Engraving over it loses it.", A.NameOf(piece.affix)), 1, 0.38, 0.38, true)
    end
    local mark = marks[family.id]
    GameTooltip:AddLine(" ")
    if item.target then
      GameTooltip:AddLine(format("Best on: %s%s", place.place, place.affix and ", now " .. A.NameOf(place.affix) or ""), 1, 0.82, 0)
      A.AddHowToGet(family, item.rank, item.bag)
      GameTooltip:AddLine("Left click: search the auction house", 0.1, 1, 0.1)
      GameTooltip:AddLine("Shift click: search all of its ranks", 0.1, 1, 0.1)
    else
      GameTooltip:AddLine(mark == 1 and "Left click: take the star away" or "Left click: star, gets its place first", 0.1, 1, 0.1)
    end
    GameTooltip:AddLine(mark == -1 and "Right click: take it back in" or "Right click: leave it out", 0.1, 1, 0.1)
  end
  GameTooltip:Show()
end

local function createRow(row)
  UI.ItemRow(row)
  row.engrave = UI.Button(row, "Engrave", 70, function() askToEngrave({ row.item }) end)
  row.engrave:SetHeight(16)
  row.engrave:SetPoint("TOPRIGHT", -2, -2)
  UI.Tip(row.engrave, "Engrave", "Engraves this affix on the piece while you wear it. Asks first.")
  row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  row:SetScript("OnClick", function(self, mouse)
    local family = self.item and self.item.family
    if not family then return end
    PlaySound("igMainMenuOptionCheckBoxOn")
    if self.item.target and mouse ~= "RightButton" then return A.SearchFor(family, not IsShiftKeyDown()) end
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
  elseif item.target then
    item.note = format("|cffc0a060for %s|r  %s", item.target.place, A.EffectOf(item.family.ranks[item.rank].affix))
  elseif item.family then
    item.note = format("|cffc0a060%s|r  %s", KINDS[item.family.category], GOES_ON[item.family.category])
  end
  local change = item.cost ~= nil
  UI.Show(row.engrave, change)
  row.engrave:SetActive(not job)
  row.name:SetPoint("TOPRIGHT", change and row.engrave or row.count, "TOPLEFT", -6, change and -1 or 0)
  if UI.FillItemRow(row, item) then return end
  local piece, family = item.piece, item.family
  local place = piece or item.target
  row.icon:SetTexture(piece and GetInventoryItemTexture("player", piece.slot) or family and family.icon)
  if family then
    row.name:SetText((marks[family.id] == 1 and STAR or "") .. nameOf(family, item.rank)
      .. (place and place.doubled and " |cff909090(doubled)|r" or ""))
  else
    row.name:SetText("|cff909090" .. (piece.affix and A.NameOf(piece.affix) or "-") .. "|r")
  end
  if item.target then
    row.count:SetText(item.bag and item.bag.rank > family.known and "|cff40ff40in your bags|r" or A.StateOf(family))
    row.price:SetText(S.PriceText(S.PriceOf(family.ranks[item.rank].key)))
  else
    row.count:SetText(item.stays and "|cff40ff40keep|r" or "")
    row.price:SetText(item.cost and S.Coins(item.cost) or "")
  end
end

function P.Refresh()
  if page and page:IsVisible() then page:Refresh() end
end

function P.BuildPage(parent, top)
  page = UI.Page(parent, top)
  local items, roles = {}, W.Roles()
  if roles then
    page:Add(UI.Cycle(page, "Role: ", 150, roles, function() return BE.db.planRole[character] or "auto" end, function(role)
      BE.db.planRole[character] = role ~= "auto" and role or nil
      P.Refresh()
    end, "What the affixes are rated for. Automatic goes by the talent tree with the most points.\nLeft click: next, right click: previous."), 0, 0)
  end
  local status = UI.Text(page, "GameFontHighlightSmall")
  status:SetPoint("TOPLEFT", 4, -28)
  status:SetPoint("TOPRIGHT", -4, -28)
  status:SetHeight(26)
  status:SetJustifyV("TOP")
  local clear = UI.Button(page, "Clear marks", 110, function()
    for id in pairs(marks) do marks[id] = nil end
    last = {}
    P.Refresh()
  end)
  clear:SetPoint("TOPRIGHT", 0, 0)
  UI.Tip(clear, "Clear marks", "Takes away every star and takes back in what was left out, for this character.")
  local engrave = UI.Button(page, "", 130, function()
    if job then stopEngraving() else askToEngrave(items) end
  end)
  engrave:SetPoint("RIGHT", clear, "LEFT", -6, 0)
  UI.Tip(engrave, "Engrave now", "Engraves the whole plan, piece by piece, while you wear it. Asks first and names the cost. Works next to an Enchanted Anvil, or anywhere with the Toolbelt's Portable Affix-Anvil.")
  local list = UI.List(page, 34, createRow, updateRow)
  list:SetPoint("TOPLEFT", 0, -58)
  list:SetPoint("BOTTOMRIGHT", 0, 0)

  function page:Refresh()
    self:Sync()
    local rows, summary, changes = makePlan()
    items = rows
    engrave:SetLabel(job and format("Stop (%d of %d)", job.done, #job.steps) or format("Engrave now (%d)", changes))
    engrave:SetActive(job ~= nil or changes > 0)
    clear:SetActive(next(marks) ~= nil)
    list:SetData(rows, true, "You wear nothing that could carry an affix.")
    status:SetText(#A.Families() == 0 and "Waiting for the server's list of affixes ..." or summary)
  end

  local function onGear(unit)
    if unit == "player" then BE.Once("plan.gear", 0.3, P.Refresh) end
  end
  local function onTalents() BE.Once("plan.gear", 0.3, P.Refresh) end
  local open = false
  page:SetScript("OnShow", function(self)
    if open then return end
    open = true
    A.Ensure()
    BE.On("UNIT_INVENTORY_CHANGED", onGear)
    BE.On("PLAYER_TALENT_UPDATE", onTalents)
    self:Refresh()
  end)
  page:SetScript("OnHide", function()
    if not open then return end
    open = false
    BE.Off("UNIT_INVENTORY_CHANGED", onGear)
    BE.Off("PLAYER_TALENT_UPDATE", onTalents)
    BE.Cancel("plan.gear")
  end)
  return page
end

BE.OnReady(function()
  character = (UnitName("player") or "?") .. " - " .. (GetRealmName() or "?")
  if type(BE.db.plan[character]) ~= "table" then BE.db.plan[character] = {} end
  marks = BE.db.plan[character]
  -- the server's UI calls these for every answer to an engraving
  if type(ExtractionUI) == "table" and ExtractionUI.OnApplySuccess and ExtractionUI.OnApplyFail then
    hooksecurefunc(ExtractionUI, "OnApplySuccess", function() onReply(true) end)
    hooksecurefunc(ExtractionUI, "OnApplyFail", function(reason) onReply(false, reason) end)
  end
end)
