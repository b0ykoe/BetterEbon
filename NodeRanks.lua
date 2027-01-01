-- BetterEbon - Node Ranks: what a node of the skill tree brings at any rank, and what the way there costs. A page for
-- every node with more than one rank (/be ranks), and lines for the tooltips of SkillTree.lua.
--
-- The tree itself only shows the rank you have. A node with a few ranks has a text of the client for each of them. The
-- endless ones have only one: there the values are computed like the tree does it for its tooltip
-- (addInfiniteSpellTooltip in skillTree.lua of the server's UI). Prices come from the tree. Below the node stand its
-- ranks, or how many raids it takes to pay for the one that was asked for, see RaidPay.lua.

local _, BE = ...
local UI, T = BE.UI, BE.Tree
local R = {}
BE.Ranks = R

local ipairs, tonumber = ipairs, tonumber
local floor, max, min = math.floor, math.max, math.min
local format, gmatch, lower = string.format, string.gmatch, string.lower
local concat, sort = table.concat, table.sort

local STEP = 10             -- the ranks worth a line in a tooltip are multiples of this
local LONGEST = 1000        -- the highest rank that can be asked for
local ROWS = 100            -- an endless node lists at least so many ranks
local HARDEST = 254         -- the last Torment there is
local GREEN = "|cff40ff40"

local page
local nodes, byId           -- every node with more than one rank, by name
local wanted, terms = "endless", {}
local selected              -- the node that is shown

-- ------------------------------------------------------------- numbers --

local function rules() return ProjectEbonhold.SkillTree.InfiniteTiers end
local function bridge() return ProjectEbonhold.SkillTree.RebuildBridge end
local function rankOf(id) return bridge().Rank(id) or 0 end
local function tr(text) return ProjectEbonhold.L[text] or text end
local function thousands(n) return bridge().FormatThousands(n) end

-- nil: there is no last one
local function lastRank(node)
  if node.infinite then return rules().MaxRank(node.id) end
  return #node.spells
end

-- Endless Growth: every rank gives a little more than the one before.
local function rampTotal(rank)
  local total = 0
  for r = 1, rank do total = total + (r <= 4 and 1 or min(20, 2 + floor((r - 5) / 3))) end
  return total
end

-- The value of one gain of a node, as text. all: the rank with the free ones of linked nodes, counted: held to what
-- the realm allows.
local function valueOf(gain, all, counted, each)
  if gain.lin or gain.geo then
    local more = gain.lin and 1 + gain.lin * all or gain.geo ^ all
    return "+" .. thousands((more * (gain.bump or 1) ^ floor(all / 10) - 1) * 100 + 0.5) .. "%"
  end
  return gain.ramp and rampTotal(counted) or (each or gain.amount) * counted
end

-- What an endless node brings at a rank: the text of the tree with the values of that rank, and only the values.
local function endlessAt(node, rank)
  local tiers, id = rules(), node.id
  local all = rank
  if tiers.BRANCH and tiers.BRANCH[id] and rank > 0 then
    all = rank + tiers.BranchBonus(id, function(other) return other == id and rank or rankOf(other) end)
  end
  local counted = tiers.CountedRank and tiers.CountedRank(id, all) or all
  local growing = tiers.TIER[id] == 3               -- a flat bonus first, later a part of the whole stat
  if growing then counted = tiers.EndlessFlatRank(all) end
  local each = tiers.FreshPctPerRank and tiers.FreshPctPerRank(id)

  local signs = {}                                  -- "%" where the text has one behind the value
  for sign in gmatch(node.computedDesc, "%%s(%%?)") do signs[#signs + 1] = sign end
  local values, short = {}, {}
  local stat = node.mainStat and utils.MainStatName()
  if stat then values[1] = stat end
  for _, gain in ipairs(node.gainsPerRank) do
    local value, place = valueOf(gain, all, counted, each), #values + 1
    local name = gain.label or stat
    values[place] = GREEN .. value .. "|r"
    if not each or #short == 0 then                 -- the same for all spells of the node: said once
      short[#short + 1] = value .. (signs[place] or "") .. (name and " " .. name or "")
    end
  end
  local text = format(tr(node.computedDesc), unpack(values))
  local more = growing and tiers.EndlessPct(rank) or 0
  if more > 0 then
    local whole = format("+%s%% %s", thousands(more), stat or node.gainsPerRank[1].label or "")
    text = format("%s Also %s%s|r.", text, GREEN, whole)
    short[#short + 1] = whole
  end
  return text, concat(short, ", ")
end

-- Returns the text, and the same as short as it can be said.
local function at(node, rank)
  if node.infinite and node.computedDesc and node.gainsPerRank then return endlessAt(node, rank) end
  local text = T.SpellText(node.spells[max(1, min(rank, #node.spells))])
  return text, text
end

-- What the ranks after `from` cost up to `to`.
local function costOf(node, from, to)
  local sum = 0
  for rank = from + 1, to do sum = sum + (bridge().Cost(node, rank) or 0) end
  return sum
end

local function icon(node) return bridge().CurrencyIcon(bridge().Currency(node)) end

-- ------------------------------------------------------------- tooltip --

local function build()
  if nodes then return end
  nodes, byId = {}, {}
  for _, node in ipairs(TalentDatabase and TalentDatabase[0] and TalentDatabase[0].nodes or {}) do
    local spells = node.spells or {}
    if (node.infinite or #spells > 1) and not node.isMultipleChoice then
      local name, _, picture = GetSpellInfo(spells[1] or 0)
      local entry = { node = node, icon = picture, name = node.title and tr(node.title) or name or "?" }
      entry.low = lower(entry.name)
      nodes[#nodes + 1], byId[node.id] = entry, entry
    end
  end
  sort(nodes, function(a, b)
    if a.name ~= b.name then return a.name < b.name end
    return a.node.id < b.node.id
  end)
end

-- Adds what higher ranks bring: the next step of ten, the one asked for on the page, and the last one. Returns true if
-- there was something to add.
function R.AddTo(tip, id)
  build()
  local entry = byId[id]
  if not entry then return false end
  local node, own = entry.node, rankOf(id)
  local last = lastRank(node)
  local ranks, added = {}, false
  local function add(rank)
    if not rank or rank <= own or last and rank > last or rank > LONGEST then return end
    for _, other in ipairs(ranks) do
      if other == rank then return end
    end
    ranks[#ranks + 1] = rank
  end
  if node.infinite then
    add((floor(own / STEP) + 1) * STEP)
    add(BE.db.tree.rank)
  end
  add(last)
  sort(ranks)
  local pool = bridge().Pool(bridge().Currency(node)) or 0
  for _, rank in ipairs(ranks) do
    local _, short = at(node, rank)
    if short ~= "" then
      if not added then tip:AddLine(" ") end
      added = true
      local cost = costOf(node, own, rank)
      tip:AddLine(format("|cffffd100Rank %d:|r %s  |cff%s%s|r %s", rank, short, pool >= cost and "40ff40" or "ff6060",
        BE.Short(cost), icon(node)), 1, 1, 1, true)
    end
  end
  return added
end

-- ---------------------------------------------------------------- page --

local KINDS = {
  { "endless", "endless" }, { "class", "your class" }, { "classes", "all classes" }, { "ranks", "several ranks" },
  { "all", "all" },
}
local BELOW = { { "ranks", "every rank" }, { "raids", "raids for it" } }
local CLASSES = { WARRIOR = 1, PALADIN = 2, HUNTER = 3, ROGUE = 4, PRIEST = 5, DEATHKNIGHT = 6, SHAMAN = 7, MAGE = 8,
  WARLOCK = 9, DRUID = 11 }

-- The class an endless node belongs to, nil for one that is there for everybody.
local function classOf(node)
  local tiers = rules()
  local branch = tiers.BRANCH and tiers.BRANCH[node.id]
  return tiers.CLASS_NODE[branch and branch.classNode or node.id]
end

local function passes(entry)
  if not BE.HasAll(entry.low, terms) then return false end
  if wanted == "all" then return true end
  if not entry.node.infinite then return wanted == "ranks" end
  local class = classOf(entry.node)
  if wanted == "class" then
    local _, own = UnitClass("player")
    return class == CLASSES[own]
  end
  return wanted == (class and "classes" or "endless")
end

local function createNode(row)
  row.icon = row:CreateTexture(nil, "ARTWORK")
  row.icon:SetSize(20, 20)
  row.icon:SetPoint("LEFT", 5, 0)
  row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  row.mark = row:CreateTexture(nil, "BACKGROUND")
  row.mark:SetAllPoints()
  row.mark:SetTexture(UI.ACCENT[1], UI.ACCENT[2], UI.ACCENT[3], 0.25)
  row.rank = UI.Text(row, "GameFontHighlightSmall", "RIGHT")
  row.rank:SetPoint("RIGHT", -5, 0)
  row.name = UI.Text(row, "GameFontHighlightSmall")
  row.name:SetPoint("LEFT", 32, 0)
  row.name:SetPoint("RIGHT", row.rank, "LEFT", -6, 0)
  row.name:SetHeight(12)
  row:SetScript("OnClick", function(self)
    selected = self.item
    page:Refresh(true)
  end)
  row:SetScript("OnEnter", function(self)
    if not self.item then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(self.item.name, 1, 0.82, 0)
    UI.Hint("Click: show its ranks")
    GameTooltip:Show()
  end)
  row:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

local function updateNode(row, entry)
  local own, last = rankOf(entry.node.id), lastRank(entry.node)
  row.icon:SetTexture(entry.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
  row.name:SetText(entry.name)
  row.rank:SetText(format("|cff%s%d%s|r", own == 0 and "909090" or last and own >= last and "40ff40" or "ffd100", own,
    last and "/" .. last or ""))
  UI.Show(row.mark, entry == selected)
end

local function createRank(row)
  row.rank = UI.Text(row, "GameFontHighlightSmall", "RIGHT")
  row.rank:SetPoint("RIGHT", row, "LEFT", 40, 0)
  row.sum = UI.Text(row, "GameFontHighlightSmall", "RIGHT")
  row.sum:SetPoint("RIGHT", -8, 0)
  row.cost = UI.Text(row, "GameFontHighlightSmall", "RIGHT")
  row.cost:SetPoint("RIGHT", -78, 0)
  row.text = UI.Text(row, "GameFontHighlightSmall")
  row.text:SetPoint("LEFT", 54, 0)
  row.text:SetPoint("RIGHT", -140, 0)
  row.text:SetHeight(12)
  row.mark = row:CreateTexture(nil, "BACKGROUND")
  row.mark:SetAllPoints()
  row.mark:SetTexture(UI.ACCENT[1], UI.ACCENT[2], UI.ACCENT[3], 0.25)
  row:SetScript("OnClick", function(self) page.SetRank(self.item.rank) end)
  row:SetScript("OnEnter", function(self)
    if not self.item then return end
    GameTooltip:SetOwner(self, "ANCHOR_CURSOR")
    GameTooltip:SetText(format("%s, rank %d", selected.name, self.item.rank), 1, 0.82, 0)
    GameTooltip:AddLine((at(selected.node, self.item.rank)), 1, 1, 1, true)
    UI.Hint("Click: show it above")
    GameTooltip:Show()
  end)
  row:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

local function updateRank(row, item)
  local _, short = at(selected.node, item.rank)
  row.rank:SetText(item.learned and GREEN .. item.rank .. "|r" or item.rank)
  row.text:SetText(short)
  row.cost:SetText(item.learned and "|cff909090learned|r" or BE.Short(item.cost))
  row.sum:SetText(item.learned and "" or BE.Short(item.sum))
  UI.Show(row.mark, item.rank == page.rank)
end

function R.BuildPage(parent, top)
  page = UI.Page(parent, top)
  build()
  local LEFT = 2 * page.cell + UI.GAP               -- the width of the list of the nodes
  local x = LEFT + UI.GAP

  page:Put(UI.EditBox(page, 0, "Search a node", function(text)
    terms = BE.ParseSearch(text)
    BE.After("ranks.search", 0.1, function() page:Refresh() end)
  end))
  page:Put(UI.Choice(page, "Nodes: ", 0, KINDS, function() return wanted end, function(value)
    wanted = value
    page:Refresh()
  end, "The endless ones, those of your class or of all classes, or the nodes that have a few ranks."))
  local box = page:Put(UI.EditBox(page, 0, "e.g. 25", function(text)
    local rank = tonumber(text)
    if rank then BE.db.tree.rank = max(1, min(LONGEST, floor(rank))) end
    page:Refresh(true)
  end, "Rank:"))
  box:SetMaxLetters(4)
  UI.Tip(page:Put(UI.Button(page, "10 ranks less", 0, function() page.SetRank(page.rank - STEP) end)), "10 ranks less",
    "Lowers the number in the box \"Rank\". Nothing is learned or taken back by that.", "Click: show 10 ranks less")
  UI.Tip(page:Put(UI.Button(page, "10 ranks more", 0, function() page.SetRank(page.rank + STEP) end)), "10 ranks more",
    "Raises the number in the box \"Rank\". Nothing is learned by that.", "Click: show 10 ranks more")
  page:Put(UI.Choice(page, "Show: ", 0, BELOW, function() return BE.db.tree.below end, function(value)
    BE.db.tree.below = value
    page:Refresh(true)
  end, "What stands below the node: all of its ranks, or how many raids it takes to pay for the rank you have typed in. "
    .. "Raids help with what costs Soul Shards or Soul Essence, for example Endless Harvest."))
  local torment = page:Put(UI.EditBox(page, 0, "e.g. 30", function(text)
    local number = tonumber(text)
    if number then BE.db.tree.torment = max(0, min(HARDEST, floor(number))) end
    page:Refresh(true)
  end, "Torment:"))
  torment:SetMaxLetters(3)
  UI.Tip(torment, "Torment", "Of the raids in the list. 0 is Normal. Above Torment 30 they pay the same as there.")
  page:Break()

  local list = UI.List(page, 24, createNode, updateNode)
  list:SetPoint("TOPLEFT", 0, page.y)
  list:SetPoint("BOTTOMLEFT", 0, 0)
  list:SetWidth(LEFT)

  local title = UI.Text(page, "GameFontNormalLarge")
  title:SetPoint("TOPLEFT", x, page.y - 2)
  local text = UI.Text(page, "GameFontHighlight")
  text:SetPoint("TOPLEFT", x, page.y - 26)
  text:SetPoint("TOPRIGHT", 0, page.y - 26)
  text:SetHeight(64)
  text:SetJustifyV("TOP")
  local price = UI.Text(page, "GameFontHighlightSmall")
  price:SetPoint("TOPLEFT", x, page.y - 94)
  price:SetPoint("TOPRIGHT", 0, page.y - 94)
  price:SetHeight(28)
  price:SetJustifyV("TOP")

  local headY, heads = page.y - 128, {}
  local function head(label, justify, place)
    local one = UI.Text(page, "GameFontNormalSmall", justify)
    heads[#heads + 1] = one
    one:SetPoint(justify == "RIGHT" and "TOPRIGHT" or "TOPLEFT", place, headY)
    one:SetText(label)
  end
  head("Rank", "LEFT", x + 18)
  head("What it brings", "LEFT", x + 57)
  head("Cost", "RIGHT", -92)
  head("All to here", "RIGHT", -22)
  local ranks = UI.List(page, 18, createRank, updateRank)
  ranks:SetPoint("TOPLEFT", x, headY - 16)
  ranks:SetPoint("BOTTOMRIGHT", 0, 0)
  local raids = BE.RaidPay.Build(page)
  raids:SetPoint("TOPLEFT", x, headY)
  raids:SetPoint("BOTTOMRIGHT", 0, 0)

  function page.SetRank(rank)
    local last = selected and lastRank(selected.node) or LONGEST
    box:SetText(max(1, min(last, rank)))
  end

  -- keep: the same nodes are listed as before
  function page:Refresh(keep)
    self:Sync()
    local found = {}
    for _, entry in ipairs(nodes) do
      if passes(entry) then found[#found + 1] = entry end
    end
    if not selected then
      local realm = ProjectEbonhold.RealmSkillTree
      selected = realm and byId[realm.harvestNodeId] or found[1] or nodes[1]
    end
    if not selected then return end
    local node = selected.node
    local own, last = rankOf(node.id), lastRank(node)
    self.rank = min(BE.db.tree.rank, last or LONGEST)
    list:SetData(found, keep, "No node with this name.")

    title:SetText(format("%s |cffffd100at rank %d|r", selected.name, self.rank))
    text:SetText((at(node, self.rank)))
    if self.rank <= own then
      price:SetText(format("You have rank %d.", own))
    else
      local cost, pool = costOf(node, own, self.rank), bridge().Pool(bridge().Currency(node)) or 0
      local line = format("From your rank %d: |cff%s%s|r %s   |cff909090You have|r %s", own,
        pool >= cost and "40ff40" or "ff6060", thousands(cost), icon(node), thousands(pool))
      if not skillTreeSearchBox then
        line = line .. "\n|cff909090Your own ranks are known once the skill tree was open or prepared.|r"
      end
      price:SetText(line)
    end

    local paying = BE.db.tree.below == "raids"
    for _, one in ipairs(heads) do UI.Show(one, not paying) end
    UI.Show(ranks, not paying)
    UI.Show(raids, paying)
    UI.Show(torment, paying)
    if paying then return raids:Refresh(costOf(node, own, self.rank), bridge().Currency(node), BE.db.tree.torment) end

    local rows, sum = {}, 0
    for rank = 1, last and min(last, LONGEST) or min(LONGEST, max(ROWS, self.rank + STEP, own + STEP)) do
      local cost = rank > own and bridge().Cost(node, rank) or 0
      sum = sum + cost
      rows[rank] = { rank = rank, cost = cost, sum = sum, learned = rank <= own }
    end
    local same = self.listed == selected
    self.listed = selected
    ranks:SetData(rows, same)
    if not same then ranks:ScrollTo(self.rank) end
  end

  box:SetText(BE.db.tree.rank)
  torment:SetText(BE.db.tree.torment)
  return page
end

-- The tree was painted again: a rank or what you can pay has changed.
function R.Refresh()
  if page and page:IsVisible() then BE.After("ranks", 0.2, function() page:Refresh(true) end) end
end
