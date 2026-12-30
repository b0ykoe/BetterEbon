-- BetterEbon - Affix List: reads a pasted list of affixes and makes it the wishlist of AffixPlan.lua.
--
-- Such lists come out of chats and guides: one affix for each line, some with a rank behind it, some with a
-- comment. A name that is misspelled is taken for the one affix that comes closest. If more than one could be
-- meant, or none, the line is not taken but shown on top with what it could be, to be corrected in the text;
-- the others are taken all the same. A row says what it was read from whenever a line holds more than a name.
--
-- The text is read again a moment after it has changed. Nothing is on the wishlist before a click.

local _, BE = ...
local UI, A, P, S = BE.UI, BE.Affixes, BE.Plan, BE.Summary
local L = {}
BE.AffixPaste = L

local ipairs, tostring = ipairs, tostring
local lower, gsub, match, gmatch, find, sub = string.lower, string.gsub, string.match, string.gmatch, string.find, string.sub
local byte, format, concat = string.byte, string.format, table.concat
local min, abs, huge = math.min, math.abs, math.huge

local RANKS = { i = 1, ii = 2, iii = 3, iv = 4, v = 5, ["1"] = 1, ["2"] = 2, ["3"] = 3, ["4"] = 4, ["5"] = 5 }
local RANK_WORDS = { rank = true, rk = true, level = true, lvl = true, tier = true, rang = true, stufe = true }
local LONGEST = 6             -- words of a text that are compared with a name: the longest has five
local UNKNOWN = "Interface\\Icons\\INV_Misc_QuestionMark"
local HOW = "Click here and paste a list of affixes with Ctrl+V, one for each line.\n\nA rank behind a name is the one you "
  .. "want, for example \"Speed IV\". Without one it is the highest.\n\nComments are left out, and small mistakes in a name "
  .. "are corrected."

local character               -- "Name - Realm"
local window, field, list, status, use, add
local result                  -- what the text holds, see read()

-- --------------------------------------------------------------- names --

-- Only small letters, numbers and single spaces; without a number, a bullet or "of" in front.
local function plainOf(text)
  text = gsub(lower(text), "\226\128[\152\153]", "")       -- the curved apostrophes
  text = gsub(text, "['`]", "")
  text = gsub(text, "%[[ x]?%]", " ")                      -- a box to check
  text = gsub(text, "&", " and ")
  text = BE.Trim(gsub(text, "[^a-z0-9]+", " "))
  text = gsub(text, "^%d+x? ", "")
  return (gsub(text, "^of ", ""))
end

local names, readFrom = {}, nil     -- { family, plain, key = without spaces, mine }; the affixes they are from

local function readNames()
  local families = A.Families()
  if families == readFrom then return end
  names, readFrom = {}, families
  for _, family in ipairs(families) do
    local mine = A.Mine(family)
    local function put(name)
      local plain = plainOf(name)
      if #plain > 2 then                  -- nothing is left of letters that are not Latin
        names[#names + 1] = { family = family, plain = plain, key = gsub(plain, " ", ""), mine = mine }
      end
      return plain
    end
    local name = put(family.name)
    local shown = gsub(A.NameOf(family.ranks[1].affix) or "", " %a+$", "")       -- in the language of the player
    if plainOf(shown) ~= name then put(shown) end
  end
end

-- The affix a text begins with, and what follows its name. The longest name counts: "Reaping Arc" is not "Reaping".
local function begins(text)
  local best
  for _, name in ipairs(names) do
    local plain = name.plain
    if (text == plain or sub(text, 1, #plain + 1) == plain .. " ") and (not best or #plain > #best.plain) then
      best = name
    end
  end
  if best then return best.family, sub(text, #best.plain + 2) end
end

-- How many mistakes make one text out of the other: a letter too many, one missing, a wrong one, or two that have
-- changed places. nil for more than `most`.
local function mistakes(a, b, most)
  local wide = #b
  if abs(#a - wide) > most then return nil end
  local before, last = nil, {}
  for j = 0, wide do last[j] = j end
  for i = 1, #a do
    local letter, now, least = byte(a, i), { [0] = i }, i
    for j = 1, wide do
      local other = byte(b, j)
      local count = min(last[j] + 1, now[j - 1] + 1, last[j - 1] + (letter == other and 0 or 1))
      if before and j > 1 and letter == byte(b, j - 1) and byte(a, i - 1) == other then
        count = min(count, before[j - 2] + 1)
      end
      now[j] = count
      if count < least then least = count end
    end
    if least > most then return nil end
    before, last = last, now
  end
  return last[wide] <= most and last[wide] or nil
end

-- A short name has to be nearly right, and so has one that begins with another letter.
local function allowed(text, key)
  if #key < 8 or byte(text) ~= byte(key) then return 1 end
  return #key < 14 and 2 or 3
end

-- For a text that begins with no name: the affix of the class that is meant, what follows it, and whether its name was
-- misspelled. Only if a single one comes closest; else two nil, whether some are close, and the names it could be.
local function guess(text)
  local close, seen, least = {}, {}, huge
  local function put(family, rest)
    if seen[family.id] then return end
    seen[family.id] = true
    close[#close + 1] = { family = family, rest = rest }
  end

  local joined, from, count = "", 1, 0
  for word in gmatch(text, "%S+") do       -- without the spaces, so that "Iron Hide" is Ironhide
    count = count + 1
    if count > LONGEST then break end
    joined, from = joined .. word, from + #word + 1
    for _, name in ipairs(names) do
      local wrong = name.mine and mistakes(joined, name.key, min(least, allowed(joined, name.key)))
      if wrong then
        if wrong < least then close, seen, least = {}, {}, wrong end
        put(name.family, sub(text, from))
      end
    end
  end

  -- only the first words of a name: "Overwhelming IV"
  if #close == 0 then
    local start, rest = match(text, "^(.+) (%w+)$")
    if not start or not RANKS[rest] then start, rest = text, "" end
    if #start >= 4 then
      for _, name in ipairs(names) do
        if name.mine and sub(name.plain, 1, #start + 1) == start .. " " then put(name.family, rest) end
      end
    end
  end
  if #close == 1 then return close[1].family, close[1].rest, least > 0 end

  -- somewhere in the text: worth naming, but not clear enough to take it
  local near = #close > 0
  if not near then
    for _, name in ipairs(names) do
      if name.mine and find(" " .. text .. " ", " " .. name.plain .. " ", 1, true) then put(name.family) end
    end
  end
  local maybe = {}
  for i = 1, min(3, #close) do maybe[i] = close[i].family.name end
  return nil, nil, near, maybe
end

-- ---------------------------------------------------------------- list --

local function goesOn(text) return find(text, "^and ") or find(text, "^or ") end

-- The rank at the beginning of what follows a name, or nil, and what comes after it. A number or a single "I" could
-- belong to a comment: it only counts if nothing else follows, or after the word "rank".
local function rankOf(rest)
  local word, after = match(rest, "^(%S+) ?(.*)$")
  if not word then return nil, "" end
  local said = RANK_WORDS[word]
  if said then word, after = match(after, "^(%S+) ?(.*)$") end
  local rank = word and RANKS[match(word, "^[rt](%d)$") or word]
  if rank and (said or after == "" or goesOn(after) or not find(word, "^[i%d]$")) then return rank, after end
  return nil, rest
end

-- The affixes a line names: { family, rank or nil, guessed, source }. More than one if they are separated, "Speed, Warding"
-- or "Speed and Warding", and what stands before one may be its slot, "Head: Warding". source: the line, if there is more
-- in it. Also what is not clear in it, { unknown, maybe = the names that could be meant }.
local function readLine(line)
  local family, rest = begins(plainOf(line))
  if family then
    local rank, more = rankOf(rest)
    if more == "" then return { { family = family, rank = rank } }, {} end
  end

  local found, maybe, unclear, odd = {}, {}, {}, false
  local function take(text)
    local affix, behind = begins(text)
    local guessed, could
    if not affix then affix, behind, guessed, could = guess(text) end
    if not affix then
      odd = true
      if guessed then unclear[#unclear + 1] = { unknown = text, maybe = could } end
      for _, name in ipairs(could) do maybe[#maybe + 1] = name end
      return
    end
    local rank, more = rankOf(behind)
    local other = goesOn(more) and match(more, "^%a+ (.+)$")
    if more ~= "" and not other then
      odd = true
      if #found > 0 then return end        -- a comment that begins like an affix
    end
    found[#found + 1] = { family = affix, rank = rank, guessed = guessed }
    if other then take(other) end
  end

  local text = gsub(line, "%b()", function(inside)
    inside = sub(inside, 2, -2)
    local rank, more = rankOf(plainOf(inside))
    if rank and more == "" then return " " .. inside .. " " end
    odd = true
    return " "
  end)
  if find(text, "(", 1, true) then text, odd = gsub(text, "%(.*$", ""), true end     -- never closed
  text = gsub(text, "\226\128[\147\148]", " - ")           -- the long dashes
  text = gsub(text, "%s%-+%s", "\n")
  for part in gmatch(text, "[^,;:/|+=<>\t\n]+") do
    part = plainOf(part)
    if part ~= "" then take(part) end
  end
  for _, item in ipairs(found) do
    if odd or item.guessed then item.source = BE.Trim(line) end
  end
  if #found == 0 then unclear = { { unknown = BE.Trim(line), maybe = maybe } } end
  return found, unclear
end

-- What the text holds: `wishes` in its order, `byId` the same by familyId, what is `unknown`, and what is of no use because
-- it is there `twice` or `foreign` to the class.
local function read(text)
  readNames()
  local all = { wishes = {}, byId = {}, unknown = {}, twice = {}, foreign = {} }
  if #names == 0 then return all end
  for line in gmatch(text, "[^\r\n]+") do
    if find(line, "%w") then
      local found, unclear = readLine(line)
      for _, item in ipairs(unclear) do all.unknown[#all.unknown + 1] = item end
      for _, item in ipairs(found) do
        local family = item.family
        local to = all.wishes
        if not A.Mine(family) then
          to = all.foreign
        elseif all.byId[family.id] then
          to = all.twice
        else
          all.byId[family.id] = item
        end
        if item.rank then item.rank = min(item.rank, #family.ranks) end
        to[#to + 1] = item
      end
    end
  end
  return all
end

-- -------------------------------------------------------------- window --

local function goalOf(item) return item.rank or #item.family.ranks end

local function nameOf(item)
  local name = item.family.ranks[goalOf(item)].name
  return item.rank and name or (gsub(name, " %a+$", ""))
end

-- Rows for the list, what needs a look first, and two lines that sum them up.
local function collect()
  local rows, right, guessed, learned = {}, {}, {}, 0
  for _, item in ipairs(result.wishes) do
    local to = item.guessed and guessed or right
    to[#to + 1] = item
    if item.family.known >= goalOf(item) then learned = learned + 1 end
    item.note = item.source and "|cffc0a060from|r  " .. item.source
      or A.EffectOf(item.family.ranks[goalOf(item)].affix)
  end
  for _, item in ipairs(result.unknown) do
    item.note = #item.maybe > 0 and "could be " .. concat(item.maybe, " or ") or "no affix has a name like that"
  end
  for _, item in ipairs(result.twice) do item.note = "on the list already, it does not stack with itself" end
  for _, item in ipairs(result.foreign) do item.note = "only for: " .. item.family.owner end

  local function section(title, note, items)
    if #items == 0 then return end
    rows[#rows + 1] = { header = title, note = note }
    for _, item in ipairs(items) do rows[#rows + 1] = item end
  end
  section("Not recognized", "left out, correct them in the text", result.unknown)
  section("Corrected", "look whether these are the ones that are meant", guessed)
  section("Recognized", format("%d %s", #right, #right == 1 and "affix" or "affixes"), right)
  section("Twice", "only the first one counts", result.twice)
  section("Of no use to your class", "left out", result.foreign)

  if #rows == 0 then return rows, "" end
  local all = #result.wishes
  local summary = format("|cffffd100%d %s on the list|r, %d of them learned", all, all == 1 and "affix" or "affixes", learned)
  if #guessed > 0 then summary = format("%s, |cffffd100%d corrected|r", summary, #guessed) end
  if #result.unknown > 0 then summary = format("%s, |cffff6060%d not recognized|r", summary, #result.unknown) end
  local others = P.CountOthers(result.byId)
  if all > 0 and others > 0 then
    summary = format("%s\n\"Use as wishlist\" takes %d other %s off your wishlist, \"Add to wishlist\" keeps %s.",
      summary, others, others == 1 and "affix" or "affixes", others == 1 and "it" or "them")
  elseif all > 0 then
    summary = summary .. "\nThe plan gives them their places first. What else you have learned goes on the pieces left free."
  end
  return rows, summary, others
end

local function refresh(reset)
  if not window or not window:IsShown() then return end
  result = read(field:GetText())
  local rows, summary, others = collect()
  list:SetData(rows, not reset, #names == 0 and "Waiting for the server's list of affixes ..."
    or "What is read from your list shows up here.")
  status:SetText(summary)
  use:SetActive(#result.wishes > 0)
  add:SetActive(#result.wishes > 0 and (others or 0) > 0)
end

-- for Affixes.lua: the learned affixes have arrived, or there is a new one
function L.Refresh() refresh() end

-- The game may put a long text in piece by piece, so it is read a moment later.
local function onText(text)
  BE.db.planText[character] = text ~= "" and text or nil
  BE.After("affixlist.read", 0.2, function() refresh(true) end)
end

local function apply(replace)
  refresh()                   -- the text may have changed just now
  if #result.wishes == 0 then return end
  P.SetWishes(result.wishes, replace)
  local count, left = P.CountOthers({}), {}
  for i, item in ipairs(result.unknown) do left[i] = "\"" .. item.unknown .. "\"" end
  BE.Print(format("%d %s on your wishlist for the affix plan now.%s", count, count == 1 and "affix is" or "affixes are",
    #left > 0 and " |cffff6060Not recognized and left out:|r " .. concat(left, ", ") or ""))
  window:Hide()
end

local function showTip(self)
  local item = self.item
  if not item or item.header then return end
  GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
  if item.unknown then
    GameTooltip:SetText(item.unknown, 1, 0.38, 0.38, 1, true)
    GameTooltip:AddLine(#item.maybe > 0 and "More than one affix could be meant, or its name is only a part of the line. "
      .. "Correct it in the text: " .. concat(item.maybe, " or ") .. "."
      or "No affix has a name like that. Correct it in the text, or leave it: the others are taken all the same.", 1, 1, 1, true)
    return GameTooltip:Show()
  end
  local family, goal = item.family, goalOf(item)
  local affix = family.ranks[goal].affix
  local text = ExtractionService.DisplayText(affix) or ""
  GameTooltip:SetText(nameOf(item), 1, 1, 1)
  GameTooltip:AddLine(ExtractionUI.RenderAffixText(text, false) or text, 1, 0.5, 0, true)
  GameTooltip:AddLine(format("%s: %s", P.KINDS[family.category], P.GOES_ON[family.category]), 0.7, 0.7, 0.7, true)
  if item.source then GameTooltip:AddLine("Read from: " .. item.source, 0.75, 0.63, 0.38, true) end
  if A.Mine(family) and family.known < goal then
    GameTooltip:AddLine(" ")
    A.AddHowToGet(family, goal)
  end
  GameTooltip:Show()
end

local function createRow(row)
  UI.ItemRow(row)
  row:SetScript("OnEnter", showTip)
  row:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

local function updateRow(row, item)
  if UI.FillItemRow(row, item) then return end
  row.count:SetText("")
  row.price:SetText("")
  if item.unknown then
    row.icon:SetTexture(UNKNOWN)
    row.name:SetText("|cffff6060" .. item.unknown .. "|r")
    return
  end
  local family = item.family
  row.icon:SetTexture(family.icon)
  row.name:SetText(nameOf(item))
  if result.byId[family.id] ~= item then return end
  row.count:SetText(A.StateOf(family, goalOf(item)))
  if family.known < goalOf(item) then
    local _, price = A.FindOffer(family, goalOf(item))
    row.price:SetText(S.PriceText(price))
  end
end

local HEIGHT = 360            -- of the text and of the list beside it

local function build()
  window = UI.Window("BetterEbonAffixList", "Affix list", 700, UI.TOP + HEIGHT + 58 + UI.FOOT)
  local page = UI.Page(window, UI.TOP, 4)
  field = page:Put(UI.TextBox(page, 0, HEIGHT, HOW, onText), 2)
  list = page:Put(UI.List(page, 34, createRow, updateRow), 2)
  list:SetHeight(HEIGHT)
  page:Break(HEIGHT + UI.GAP - UI.LINE)
  status = page:Status(2)
  use = page:Put(UI.Button(page, "Use as wishlist", 0, function() apply(true) end))
  add = page:Put(UI.Button(page, "Add to wishlist", 0, function() apply(false) end))
  local clear = page:Put(UI.Button(page, "Clear text", 0, function()
    field:SetText("")
    onText("")
    field:Focus()
  end))
  UI.Tip(use, "Use as wishlist", "Makes this list the wishlist of your affix plan: its affixes get their places first. What "
    .. "else is on the wishlist is taken off, what you have left out of the plan stays out. Nothing is engraved by that.")
  UI.Tip(add, "Add to wishlist", "Puts these affixes on the wishlist, too, and keeps what is on it.")
  UI.Tip(clear, "Clear text", "Empties the box to paste another list. Your wishlist stays as it is.")
  page:Show()
  window:SetScript("OnHide", function() BE.Cancel("affixlist.read") end)
end

function L.Open()
  if not window then build() end
  if window:IsShown() then return window:Hide() end
  A.Ensure()
  local text = tostring(BE.db.planText[character] or "")
  window:Show()
  window:Raise()
  field:SetText(text)
  if text == "" then field:Focus() end
  refresh(true)
end

BE.OnReady(function()
  character = (UnitName("player") or "?") .. " - " .. (GetRealmName() or "?")
end)
