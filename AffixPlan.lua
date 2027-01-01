-- BetterEbon - Affix Plan: the affixes on the worn gear, and which piece should carry which affix.
--
-- A piece takes only some kinds of affixes, an affix does not stack with itself, and only learned ones
-- can be engraved. The page finds the best way to spread them: worth most in total by AffixWorth.lua,
-- those on the wishlist first, and nothing moves for a small gain, since every engraving costs gold.
-- The same plan made as if everything were learned at the highest rank tells what is worth getting.
-- Any affix can go on the wishlist, learned or not: the search above the list finds them all, and AffixPaste.lua reads a
-- whole list of them. Such a list can say which rank is enough; without that it is the highest.
-- A wish can have a place of its own, chosen in its row: it goes there if anything can. Without one the plan decides, and
-- AffixWorth.lua names those that belong on a two-handed weapon.
-- It is engraved from here too, on the worn pieces, with the request the Enchanted Anvil sends. That
-- costs gold, so it only happens after a confirmation that names every step.
--
-- The plan is made when the page opens and when the gear, the learned affixes or a mark changes.

local _, BE = ...
local UI, A, S, W = BE.UI, BE.Affixes, BE.Summary, BE.Worth
local P = {}
BE.Plan = P

local ipairs, pairs, next, select, tonumber, type = ipairs, pairs, next, select, tonumber, type
local find, gmatch, format, concat = string.find, string.gmatch, string.format, table.concat
local huge, floor, min, sort = math.huge, math.floor, math.min, table.sort
local GetItemInfo, GetInventoryItemLink = GetItemInfo, GetInventoryItemLink

local STAR = "|TInterface\\AddOns\\BetterEbon\\Textures\\Star:13:13|t "

-- the slots that can carry an affix, in the order of the character window, each with a type of item that goes there
local SLOTS = {
  { 1, "Head", "INVTYPE_HEAD" }, { 2, "Neck", "INVTYPE_NECK" }, { 3, "Shoulders", "INVTYPE_SHOULDER" },
  { 15, "Back", "INVTYPE_CLOAK" }, { 5, "Chest", "INVTYPE_CHEST" }, { 9, "Wrists", "INVTYPE_WRIST" },
  { 10, "Hands", "INVTYPE_HAND" }, { 6, "Waist", "INVTYPE_WAIST" }, { 7, "Legs", "INVTYPE_LEGS" },
  { 8, "Feet", "INVTYPE_FEET" }, { 11, "Ring 1", "INVTYPE_FINGER" }, { 12, "Ring 2", "INVTYPE_FINGER" },
  { 13, "Trinket 1", "INVTYPE_TRINKET" }, { 14, "Trinket 2", "INVTYPE_TRINKET" }, { 16, "Main hand", "INVTYPE_WEAPON" },
  { 17, "Off hand", "INVTYPE_WEAPON" }, { 18, "Ranged", "INVTYPE_RANGED" },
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

-- for AffixCopy.lua
P.TAKES, P.KINDS, P.GOES_ON = TAKES, KINDS, GOES_ON

-- What a place in the plan is worth, in hundredths of a point of AffixWorth.lua (0 to 100 points, twice
-- that on a two-handed weapon), and what comes on top of it.
local WORTH_WISH = 1e7        -- on the wishlist: outweighs everything else, also the places of all other wishes together
local WORTH_PLACE = 50000     -- on the slot the player has chosen for it: outweighs every rating
local WORTH_TWO_HANDS = 15000 -- at the highest rank, for those of W.WantsTwoHands() on a two-handed weapon
local WORTH_STAY = 1000       -- nothing to engrave, or planned like that before: it does not change its mind halfway
local WORTH_PIECE = 10        -- same piece, better rank
local WORTH_GET = 500         -- what an affix that is still to be learned has to be better by
local WISHED = 80             -- points a wish has at least: what a build needs is good, whatever our rating says
local FORBIDDEN = 1e9

local marks                   -- this character's: familyId -> 1 (on the wishlist) or -1 (left out)
local asked                   -- this character's: familyId -> the rank a pasted list wants, of those on the wishlist
local places                  -- this character's: familyId -> the slot the player wants it on, of those on the wishlist
local weaponWish = false      -- whether an affix for weapons is on the wishlist
local pieceOn = {}            -- slot -> what is worn there, as readGear() has it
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

-- -------------------------------------------------------------- places --

local AUTOMATIC = { false, "automatic" }
local CHOICES = {}            -- slot -> its entry in the list of places: { slot, name and what is special there, short = name }
for _, slot in ipairs(SLOTS) do CHOICES[slot[1]] = { slot[1], slot[2], short = slot[2] } end

local function fits(family, slot) return find(TAKES[slot[3]], family.category, 1, true) ~= nil end

-- Takes note of what is worn where.
local function readPlaces(gear)
  pieceOn = {}
  for _, piece in ipairs(gear) do pieceOn[piece.slot] = piece end
  for _, slot in ipairs(SLOTS) do
    local piece, name = pieceOn[slot[1]], slot[2]
    CHOICES[slot[1]][2] = (not piece or piece.takes == "") and "|cff909090" .. name .. " (nothing for it now)|r"
      or piece.doubled and name .. " |cff909090(doubled)|r" or name
  end
end

-- Fills choices, a table for UI.Choice, with the places an affix can have.
local function listPlaces(choices, family)
  wipe(choices)
  choices[1] = AUTOMATIC
  for _, slot in ipairs(SLOTS) do
    if fits(family, slot) then choices[#choices + 1] = CHOICES[slot[1]] end
  end
end

-- The name of the slot the player has chosen for an affix, if it goes on another piece or on none.
local function missedPlace(family, piece)
  local slot = places[family.id]
  return slot and not (piece and piece.slot == slot) and CHOICES[slot].short or nil
end

-- ---------------------------------------------------------------- plan --

local function isWished(family) return marks[family.id] == 1 end

-- The rank to get of an affix, and whether that is still to be done.
local function goalOf(family) return isWished(family) and asked[family.id] or #family.ranks end
local function isMissing(family) return family.known < goalOf(family) end

-- for the list in Affixes.lua: whether it is on the wishlist and still missing, and the rank if a pasted list names one
function P.IsMissing(family)
  if not isWished(family) or not isMissing(family) then return false end
  return true, asked[family.id]
end

-- Worth an engraving at all: good for something, or the player wants it.
local function isUseful(family) return isWished(family) or W.Of(family) > 0 end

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
  local points = W.Of(family)
  if isWished(family) and points < WISHED then points = WISHED end
  return floor(points * W.RANK[rank] * (piece.doubled and 200 or 100)) + rank
end

-- What comes on top where an affix belongs: on the slot the player has chosen, else on a two-handed weapon if it is one of
-- those. One nobody has asked for does not take that place from a wish, or from a role it is of little use to.
local function placeWorth(family, rank, piece)
  local slot = places[family.id]
  if slot then return slot == piece.slot and WORTH_PLACE or 0 end
  if not piece.doubled or not W.WantsTwoHands(family) then return 0 end
  if not isWished(family) and (weaponWish or W.Of(family) < WISHED) then return 0 end
  return floor(WORTH_TWO_HANDS * W.RANK[rank])
end

local function worthOf(family, worn, number, piece, known)
  local rank, stays = rankOn(family, worn, number, piece, known)
  if not rank then return nil end
  local worth = valueOf(family, rank, piece) + placeWorth(family, rank, piece)
  if isWished(family) then worth = worth + WORTH_WISH end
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
-- learned at the highest rank, or the one that is enough. now: familyId -> its value in the plan with what is learned.
local function findBetter(gear, wornOn, families, now, bags)
  local worth, get = {}, {}
  for number, piece in ipairs(gear) do
    worth[number], get[number] = {}, {}
    for i, family in ipairs(families) do
      local worn, top = wornOn[family.id], goalOf(family)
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
  local rows = {}
  for number, i in pairs(assign(#gear, #families, worth)) do
    if get[number][i] then
      local family, piece = families[i], gear[number]
      local top = goalOf(family)
      rows[#rows + 1] = {
        family = family, rank = top, target = piece, bag = bags[family.id],
        gain = valueOf(family, top, piece) - (now[family.id] or 0),
      }
    end
  end
  sort(rows, function(a, b)
    if a.gain ~= b.gain then return a.gain > b.gain end
    return a.family.name < b.family.name
  end)
  return rows
end

-- The plan as rows for the list, two lines that sum it up, how many pieces are to be engraved, and what that costs.
local function makePlan()
  local gear, wornOn = readGear(), {}
  readPlaces(gear)
  for number, piece in ipairs(gear) do
    if piece.affix then
      local id = piece.affix.familyId
      wornOn[id] = wornOn[id] or {}
      wornOn[id][number] = piece.affix.rank
    end
  end

  -- wanted: to be placed; useless: learned, but nothing for this role; possible: with those not learned yet
  local wishes, wanted, useless, leftOut, possible = {}, {}, {}, {}, {}
  weaponWish = false
  for _, family in ipairs(A.Families()) do
    if A.Mine(family) then
      if isWished(family) then
        wishes[#wishes + 1] = family
        weaponWish = weaponWish or family.category == 1
      end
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

  local gearRows, placed, placeOf = {}, {}, {}   -- by familyId: what it is worth where it goes, and that row
  local count, changes, free, cost = 0, 0, 0, 0
  last = {}
  for number, piece in ipairs(gear) do
    local family = wanted[plan[number]]
    local item = { piece = piece, family = family }
    if family then
      item.rank, item.stays = rankOn(family, wornOn[family.id], number, piece, family.known)
      placed[family.id], last[family.id], placeOf[family.id] = valueOf(family, item.rank, piece), piece.slot, item
      count = count + 1
      if not item.stays then
        item.cost = family.ranks[item.rank].affix.applyCost or 0
        changes, cost = changes + 1, cost + item.cost
      end
    elseif not piece.problem then
      free = free + 1
    end
    gearRows[number] = item
  end
  -- made like the plan will be once they are learned, with this one as the plan before
  local bags = A.InBags()
  local better = findBetter(gear, wornOn, possible, placed, bags)

  local rows = {}
  local function add(title, note, items)
    if #items == 0 then return end
    rows[#rows + 1] = { header = title, note = note }
    for _, item in ipairs(items) do rows[#rows + 1] = item end
  end
  local toGet, others, wishRows, worn, missing = {}, {}, {}, 0, 0
  for _, item in ipairs(better) do
    if isWished(item.family) then toGet[item.family.id] = item else others[#others + 1] = item end
  end
  for i, family in ipairs(wishes) do
    local at = placeOf[family.id]
    local item = toGet[family.id] or { family = family, bag = bags[family.id],
      rank = at and at.rank or family.known > 0 and family.known or goalOf(family) }
    item.wish, item.at = true, at
    if at and at.stays then worn = worn + 1 end
    if isMissing(family) then missing = missing + 1 end
    wishRows[i] = item
  end
  add("Your wishlist", format("%d of %d on your gear, %s, right click takes one off", worn, #wishes,
    missing > 0 and missing .. " to learn" or "all learned"), wishRows)
  add("Your gear", "engraved while you wear it, next to an Enchanted Anvil", gearRows)
  add("Worth getting", "the best first, an estimate for: " .. W.Label(), others)

  local function section(title, note, families, filter)
    local header
    for _, family in ipairs(families) do
      if not filter or not (filter[family.id] or isWished(family)) then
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
  section("No piece left for", "click puts one on your wishlist: it gets its place first", wanted, placed)
  section("Nothing for your role", "click puts one on your wishlist: it gets a place all the same", useless)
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
  if free > 0 then summary = format("%s, %s still free", summary, BE.Count(free, "piece is", "pieces are")) end
  summary = summary .. "\n" .. (changes > 0 and format("%d to engrave, together %s", changes, S.Coins(cost)) or "Nothing to engrave")
  if #better > 0 then summary = format("%s, %d worth getting", summary, #better) end
  return rows, summary, changes, cost
end

-- Every affix of the class that fits the search, by kind, to choose the wishes from, and two lines on top.
local function findAffixes(terms)
  local bags, rows, wishes = A.InBags(), {}, 0
  for kind, title in ipairs(KINDS) do
    local header
    for _, family in ipairs(A.Families()) do
      if family.category == kind and A.Mine(family) then
        if isWished(family) then wishes = wishes + 1 end
        if BE.HasAll(family.text, terms) then
          if not header then
            header = { header = title, note = "goes on " .. GOES_ON[kind] }
            rows[#rows + 1] = header
          end
          rows[#rows + 1] = { family = family, rank = #family.ranks, found = true, bag = bags[family.id] }
        end
      end
    end
  end
  return rows, format("Click what your build needs: it goes on your wishlist and gets its place in the plan first."
    .. "\n%d on your wishlist", wishes)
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

-- for AffixCopy.lua: only one of the two asks the server at a time
function P.Busy() return job ~= nil end

local function finish(reason)
  local done, all = job.done, #job.steps
  job = nil
  BE.Cancel("plan.engrave")
  if done == all then
    BE.Print(BE.Count(done, "affix", "affixes") .. " engraved.")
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
    if job or BE.Copy.Busy() then return end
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
  if #steps == 0 or job or BE.Copy.Busy() then return end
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
    local place = piece or item.target or item.at and item.at.piece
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
    local mark, missing, goal = marks[family.id], isMissing(family), goalOf(family)
    GameTooltip:AddLine(" ")
    if item.target then
      GameTooltip:AddLine(format("Best on: %s%s", place.place, place.affix and ", now " .. A.NameOf(place.affix) or ""), 1, 0.82, 0)
    end
    if missing and (item.target or item.wish or item.found) then A.AddHowToGet(family, goal, item.bag) end
    if item.wish and asked[family.id] then
      GameTooltip:AddLine(format("Your list asks for rank %d of %d.", goal, #family.ranks), 1, 0.82, 0)
    end
    local missed = item.wish and missedPlace(family, place)
    if missed then
      local there = pieceOn[places[family.id]]
      GameTooltip:AddLine(format("You want it on: %s. %s", missed, there and find(there.takes, family.category, 1, true)
        and "It is not learned yet, or another wish needs that place." or "What you wear there does not take it."), 1, 0.38, 0.38,
        true)
    end
    if not (item.target or item.wish) then
      UI.Hint(mark == 1 and "Click: take it off your wishlist" or "Click: put it on your wishlist")
    elseif missing then
      UI.Hint("Click: search the auction house")
      if goal == #family.ranks then UI.Hint("Shift click: search all of its ranks") end
    end
    UI.Hint(item.wish and "Right click: take it off your wishlist"
      or mark == -1 and "Right click: take it back in" or "Right click: leave it out")
  end
  GameTooltip:Show()
end

-- The wishlist or what is left out changed.
local function onMarks()
  last = {}
  P.Refresh()
  A.Refresh()
end

-- For AffixPaste.lua. Puts { family, rank or nil, place } on the wishlist; replace: and takes everything else off it.
-- place: a slot, false for none, nil to keep the one it has.
function P.SetWishes(items, replace)
  local before = {}
  for id, mark in pairs(marks) do
    if mark == 1 then
      before[id] = places[id]
      if replace then marks[id], asked[id], places[id] = nil, nil, nil end
    end
  end
  for _, item in ipairs(items) do
    local id, place = item.family.id, item.place
    if place == nil then place = before[id] end
    marks[id], asked[id], places[id] = 1, item.rank, place or nil
  end
  onMarks()
end

-- For the same: how many are on the wishlist without those in `known`, a table by familyId.
function P.CountOthers(known)
  local count = 0
  for id, mark in pairs(marks) do
    if mark == 1 and not known[id] then count = count + 1 end
  end
  return count
end

-- For ShareBuild.lua: "familyId,rank,slot;familyId,rank,slot ...", without a rank where it is the highest, and without a slot
-- where the plan decides. Versions before 1.34.0 do not write the slot, and read over it. who: another character, nil for the
-- one that is played.
local function write(who)
  local pieces, ranks, slots = {}, BE.db.planRank[who or character] or {}, BE.db.planPlace[who or character] or {}
  for id, mark in pairs(BE.db.plan[who or character] or {}) do
    if mark == 1 then
      pieces[#pieces + 1] = BE.Share.Escape(tostring(id)) .. "," .. (ranks[id] or "") .. "," .. (slots[id] or "")
    end
  end
  if #pieces == 0 then return nil, "nothing is on your wishlist." end
  return concat(pieces, ";"), BE.Count(#pieces, "affix", "affixes")
end

-- The slot with that number if the affix can have it, else false.
local function placeFrom(family, number)
  for _, slot in ipairs(SLOTS) do
    if slot[1] == tonumber(number) and fits(family, slot) then return slot[1] end
  end
  return false
end

local function read(piece)
  local families, byId = A.Families(), {}
  if #families == 0 then
    A.Ensure()
    return nil, "The server has not sent its list of affixes yet. Try again in a moment.", true
  end
  for _, family in ipairs(families) do byId[tostring(family.id)] = family end
  local wishes, names, others, placed = {}, {}, 0, 0
  for id, rank, more in piece:gmatch("([^;,]+),(%d*)([^;]*)") do
    local family = byId[BE.Share.Unescape(id)]
    if family and A.Mine(family) then
      rank = tonumber(rank)
      local place                        -- nil: the code is from a version that did not know of places
      if more ~= "" then place = placeFrom(family, more:match("^,(%d+)$")) end
      if place then placed = placed + 1 end
      wishes[#wishes + 1] = { family = family, rank = rank and family.ranks[rank] and rank or nil, place = place }
      names[#names + 1] = family.name
    else
      others = others + 1
    end
  end
  if #wishes == 0 then return nil, others > 0 and "Your class can use none of these affixes." or "This part cannot be read." end
  local more, have = #names - 6, P.CountOthers({})
  return { wishes = wishes, text = concat(names, ", ", 1, min(6, #names)) .. (more > 0 and " and " .. more .. " more" or ""),
    effect = format("Becomes your wishlist%s.%s%s", have > 0 and format(", instead of the %d on it now", have) or "",
      placed > 0 and " " .. BE.Count(placed, "affix has its own place.", "affixes have their own places.") or "",
      others > 0 and format(" %d of them are only for other classes and stay out.", others) or "") }
end

BE.Share.Add({ key = "affixes", name = "Affix wishes", icon = "Interface\\Icons\\INV_Enchant_ShardBrilliantLarge", write = write,
  read = read, tip = "The affixes on the wishlist of your affix plan, with the ranks and the places you want.",
  take = function(data) P.SetWishes(data.wishes, true) end })

local PLACE_WIDTH = 130       -- of the button in the row of a wish that chooses its place

local function createRow(row)
  UI.ItemRow(row)
  row.engrave = UI.Button(row, "Engrave", 70, function() askToEngrave({ row.item }) end)
  row.engrave:SetHeight(16)
  row.engrave:SetPoint("TOPRIGHT", -2, -2)
  UI.Tip(row.engrave, "Engrave", "Engraves this affix on the piece while you wear it.", "Click: engrave it, it asks before")
  row.places = {}
  row.place = UI.Choice(row, "Place: ", PLACE_WIDTH, row.places, function()
    return row.item and row.item.family and places[row.item.family.id] or false
  end, function(slot)
    local family = row.item and row.item.family
    if not family or not isWished(family) then return end
    places[family.id] = slot or nil
    onMarks()
  end, "The piece you want this affix on. It goes there if what you wear there takes it, whatever our rating says. \"Automatic\" "
    .. "leaves it to the plan: Devastation goes on a two-handed weapon, where every affix counts twice, and the others where "
    .. "all of them together do the most for you.")
  row.place:SetPoint("RIGHT", -4, 0)
  row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  row:SetScript("OnClick", function(self, mouse)
    local item = self.item
    local family = item and item.family
    if not family then return end
    PlaySound("igMainMenuOptionCheckBoxOn")
    local mark = mouse == "RightButton" and -1 or 1
    if mark == 1 and (item.target or item.wish) then
      -- "IV or better" has no name of its own to search for
      if isMissing(family) then A.SearchFor(family, not IsShiftKeyDown() and goalOf(family) == #family.ranks) end
      return
    end
    if item.wish or marks[family.id] == mark then mark = nil end
    marks[family.id], asked[family.id], places[family.id] = mark, nil, nil
    GameTooltip:Hide()
    onMarks()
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

-- The line below the name, for a row without a piece.
local function affixNote(item)
  local family = item.family
  local effect = A.EffectOf(family.ranks[item.rank].affix)
  local piece = item.target or item.at and item.at.piece
  local missed = item.wish and piece and missedPlace(family, piece)
  missed = missed and "|cffff6060, not on " .. missed or ""
  if item.target then return format("|cffc0a060for %s%s|r  %s", piece.place, missed, effect) end
  if item.found then return effect end
  if item.wish then
    return (piece and "|cffc0a060on " .. piece.place .. missed or "|cffff6060no piece left for it") .. "|r  " .. effect
  end
  return format("|cffc0a060%s|r  %s", KINDS[family.category], GOES_ON[family.category])
end

-- The right side of a row for something to get: how far it is, and the price of the rank it needs or a better one.
local function setProgress(row, item)
  local family, at = item.family, not item.target and item.at
  if at then
    row.count:SetText(at.stays and "|cff40ff40worn|r" or "|cffffd100to engrave|r")
  else
    row.count:SetText(item.bag and item.bag.rank > family.known and "|cff40ff40in your bags|r" or A.StateOf(family, goalOf(family)))
  end
  local price
  if not at and isMissing(family) then price = select(2, A.FindOffer(family, goalOf(family))) end
  row.price:SetText(S.PriceText(price))
end

local function updateRow(row, item)
  if item.piece then
    item.note = pieceNote(item)
  elseif item.family then
    item.note = affixNote(item)
  end
  local change, right = item.cost ~= nil, item.wish and -PLACE_WIDTH - 12 or -4
  UI.Show(row.engrave, change)
  row.engrave:SetActive(not job)
  UI.Show(row.place, item.wish)
  if item.wish then
    listPlaces(row.places, item.family)
    row.place:Sync()
  end
  row.count:SetPoint("TOPRIGHT", right, -3)
  row.price:SetPoint("TOPRIGHT", right, -19)
  row.name:SetPoint("TOPRIGHT", change and row.engrave or row.count, "TOPLEFT", -6, change and -1 or 0)
  if UI.FillItemRow(row, item) then return end
  local piece, family = item.piece, item.family
  local place = piece or item.target or item.at and item.at.piece
  row.icon:SetTexture(piece and GetInventoryItemTexture("player", piece.slot) or family and family.icon)
  if family then
    row.name:SetText((isWished(family) and STAR or "") .. nameOf(family, item.rank)
      .. (item.wish and not item.at and isMissing(family) and item.rank == goalOf(family) and item.rank < #family.ranks
        and " |cff909090or better|r" or "")
      .. (place and place.doubled and " |cff909090(doubled)|r" or "")
      .. (item.found and marks[family.id] == -1 and " |cff909090(left out)|r" or ""))
  else
    row.name:SetText("|cff909090" .. (piece.affix and A.NameOf(piece.affix) or "-") .. "|r")
  end
  if item.target or item.wish or item.found then
    setProgress(row, item)
  else
    row.count:SetText(item.stays and "|cff40ff40keep|r" or "")
    row.price:SetText(item.cost and S.Coins(item.cost) or "")
  end
end

function P.Refresh()
  if page and page:IsVisible() then page:Refresh() end
  BE.Twink.Refresh("affixes")
end

-- The rating of the affixes goes by the role; the plan begins anew with another one.
local function readRole()
  if W.Read(BE.db.planRole[character]) then last = {} end
end

-- For Twink.lua.
local function lookShort()
  if job then
    return { text = format("Engraving %d of %d", job.done + 1, #job.steps), label = "Stop", run = stopEngraving,
      hint = "stop after this one" }
  end
  if #A.Families() == 0 then
    A.Ensure()
    return { text = "Waiting for the server", more = "The server has not sent its list of affixes yet." }
  end
  readRole()
  local rows, summary, changes, cost = makePlan()
  if summary == "" then return { text = "No gear for it yet", more = "You wear nothing that could carry an affix." } end
  if changes > 0 then
    return { text = format("%d to engrave, %s", changes, S.Coins(cost)), more = summary .. ".\n\nWorks next to an Enchanted "
      .. "Anvil, or anywhere with the Toolbelt's Portable Affix-Anvil.", now = true, label = "Engrave " .. changes,
      hint = "see what it does, it asks before", run = function() askToEngrave((makePlan())) end }
  end
  return { text = "Nothing to engrave", more = summary .. ".", done = true }
end

BE.Twink.Add({ key = "affixes", name = "Affixes", icon = "Interface\\Icons\\Trade_Engraving", page = "plan", calm = true,
  about = "The learned affixes on your worn gear, by the page \"Affix Plan\": your wishlist first, then what is worth most for "
    .. "your role.", look = lookShort, events = { "UNIT_INVENTORY_CHANGED", "PLAYER_TALENT_UPDATE" } })

StaticPopupDialogs["BETTEREBON_CLEAR_MARKS"] = {
  text = "Empty your wishlist (%d) and take back in what you left out (%d)?",
  button1 = YES, button2 = NO,
  OnAccept = function()
    for id in pairs(marks) do marks[id], asked[id], places[id] = nil, nil, nil end
    onMarks()
  end,
  timeout = 0, whileDead = 1, hideOnEscape = 1,
}

local function askToClear()
  local wishes, leftOut = 0, 0
  for _, mark in pairs(marks) do
    if mark == 1 then wishes = wishes + 1 else leftOut = leftOut + 1 end
  end
  StaticPopup_Show("BETTEREBON_CLEAR_MARKS", wishes, leftOut)
end

function P.BuildPage(parent, top)
  page = UI.Page(parent, top)
  local items, roles = {}, W.Roles()
  local terms, browsing = {}, false      -- the search, and whether all affixes are shown without one
  if roles then
    page:Put(UI.Choice(page, "Role: ", 0, roles, function() return BE.db.planRole[character] or "auto" end, function(role)
      BE.db.planRole[character] = role ~= "auto" and role or nil
      P.Refresh()
    end, "What the affixes are rated for. Automatic goes by the talent tree with the most points."))
  end
  local clear = UI.Button(page, "Clear marks", 0, askToClear)
  UI.Tip(clear, "Clear marks", "Empties the wishlist and takes back in what was left out, for this character.",
    "Click: clear them, it asks before")
  local engrave = UI.Button(page, "", 0, function()
    if job then stopEngraving() else askToEngrave(items) end
  end)
  local box = UI.EditBox(page, 0, "Search to add a wish", function(text)
    terms = BE.ParseSearch(text)
    BE.After("plan.search", 0.1, function()
      if page:IsVisible() then page:Refresh(true) end
    end)
  end)
  local function stopChoosing()
    terms, browsing = {}, false
    box:SetText("")
    box:ClearFocus()
  end
  local browse = UI.Button(page, "", 0, function()
    if browsing or #terms > 0 then stopChoosing() else browsing = true end
    page:Refresh(true)
  end)
  local paste = UI.Button(page, "Paste a list", 0, function()
    stopChoosing()
    page:Refresh(true)
    BE.AffixPaste.Open()
  end)
  UI.Tip(paste, "Paste a list", "Reads a list of affixes from a guide or a chat, one for each line, and makes it your "
    .. "wishlist. You see first what it has read, and what it has not recognized.", "Click: open the window for it")
  page:Put(box)
  page:Put(browse)
  page:Put(paste)
  page:Put(engrave)
  page:Put(clear)
  local status = page:Status(2)
  local list = page:Fill(UI.List(page, 34, createRow, updateRow))

  -- reset: back to the top of the list
  function page:Refresh(reset)
    readRole()
    self:Sync()
    local choosing = browsing or #terms > 0
    local rows, summary, changes
    if choosing then rows, summary = findAffixes(terms) else rows, summary, changes = makePlan() end
    items = choosing and {} or rows
    browse:SetLabel(choosing and "Done" or "Browse affixes")
    if choosing then
      UI.Tip(browse, "Done", "Back to your plan. What you have marked is on the wishlist already.", "Click: back to the plan")
    else
      UI.Tip(browse, "Browse affixes", "Every affix your class can use, to choose your wishes from.", "Click: show them")
    end
    if job then
      UI.Tip(engrave, "Stop", "Ends it after the piece it is at. What is engraved already stays.", "Click: stop it")
    else
      UI.Tip(engrave, "Engrave now", "Engraves the whole plan, piece by piece, while you wear it. Works next to an Enchanted Anvil, "
        .. "or anywhere with the Toolbelt's Portable Affix-Anvil.", "Click: see the plan and what it costs, it asks before")
    end
    engrave:SetLabel(job and format("Stop (%d of %d)", job.done, #job.steps)
      or choosing and "Engrave now" or format("Engrave now (%d)", changes))
    engrave:SetActive(job ~= nil or (changes or 0) > 0)
    clear:SetActive(next(marks) ~= nil)
    list:SetData(rows, not reset, choosing and "No affix matches." or "You wear nothing that could carry an affix.")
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
    BE.Cancel("plan.search")
    stopChoosing()               -- opens with the plan the next time
  end)
  return page
end

BE.OnReady(function()
  character = BE.me
  if type(BE.db.plan[character]) ~= "table" then BE.db.plan[character] = {} end
  marks = BE.db.plan[character]
  if type(BE.db.planRank[character]) ~= "table" then BE.db.planRank[character] = {} end
  asked = BE.db.planRank[character]
  if type(BE.db.planPlace[character]) ~= "table" then BE.db.planPlace[character] = {} end
  places = BE.db.planPlace[character]
  -- the server's UI calls these for every answer to an engraving
  if type(ExtractionUI) == "table" and ExtractionUI.OnApplySuccess and ExtractionUI.OnApplyFail then
    hooksecurefunc(ExtractionUI, "OnApplySuccess", function() onReply(true) end)
    hooksecurefunc(ExtractionUI, "OnApplyFail", function(reason) onReply(false, reason) end)
  end
end)
