-- BetterEbon - BetterSkillTree: searches names AND descriptions of the Soul Ash skill tree.
--
-- The game's search box runs over all ~1900 nodes on every keystroke and builds two endless
-- animations per hit. This one takes its place:
--   * the texts are read once per session, a few per frame, while the tree is open
--   * a search starts when typing pauses and only touches nodes whose look changes
--   * hits get a ring and a halo made once per node; one slow timer lets all of them pulse
--   * the list only owns the rows that are visible
-- Nodes can have a ring, for one of the reasons in RINGS: marked by the player, can be learned now, stays when
-- you Prestige and more. Which of them are on and their colors are chosen on the page "Colors". What stays also
-- has a star among the hits. The class constellations stay as a whole: they get no ring for it, but the star.
-- The tooltip of a node with several ranks also says what all the missing ones cost together and what higher
-- ranks bring (NodeRanks.lua), the one of a class how many Soul Ashes it still needs for its last level.
-- The game also builds the tree itself only when it is opened for the first time, which shows an
-- empty window for seconds. That build is started in the background after the login.

local _, BE = ...
local T = {}
BE.Tree = T

local pairs, ipairs, type = pairs, ipairs, type
local lower, find, gsub, sub, format, concat = string.lower, string.find, string.gsub, string.sub, string.format, table.concat
local max, min, huge = math.max, math.min, math.huge
local sort = table.sort

local TYPING_PAUSE = 0.15
local DIM = 0.1
local VEIL = 0.65              -- darkness over the links and the background during a search
local PULSE_LIMIT = 600        -- more hits than this glow without pulsing
local BUILD_DELAY = 6          -- seconds after the login
local LIST_WIDTH = 398
local ENDLESS = 1000           -- a node with more ranks than this has no last one
local READABLE_ZOOM = 0.55
local GLOW = "Interface\\AddOns\\BetterEbon\\Textures\\Glow"
local RING = "Interface\\AddOns\\BetterEbon\\Textures\\Ring"
local KEPT_RING = "Interface\\AddOns\\BetterEbon\\Textures\\Kept"
local STAR = "Interface\\AddOns\\BetterEbon\\Textures\\Star"
local STAR_TEXT = "|T" .. STAR .. ":13:13|t "

-- What a node is paid with: name, colour, icon.
local CURRENCIES = {
  ash = { "Soul Ashes", "ffd100", "Interface\\Icons\\inv_soulash" },
  shard = { "Soul Shards", "6fc8ff", "Interface\\Icons\\inv_10_jewelcrafting3_soulcage_frost" },
  essence = { "Soul Essence", "c98bff", "Interface\\Icons\\inv_misc_supersoulash" },
  artisan = { "Artisan Soul", "5fe0c8", "Interface\\Icons\\ability_argus_soulbombdebufflarge" },
}
local PLACE = { ash = 1, shard = 2, essence = 3, artisan = 4 }      -- by price they stay apart: an Ash is no Essence
local FINISHED = 10            -- added to that for nodes with nothing left to learn

local cfg
local box, nativeBox, panel
local index                    -- one entry per node, in tree order
local namesDone, textsDone = false, false
local nameAt, nodeAt, spellAt = 0, 1, 0
local results, current = {}, 0
local terms, searched = {}, ""
local look = {}                -- nodeId -> "dim" | "hit"; nil = untouched
local glows = {}               -- nodeId -> { button, halo, ring, key }
local learnedFilter, treeFilter, keptOnly = "all", "all", false
local kept = {}                -- nodeId -> true: stays when you Prestige
local rings = {}                -- nodeId -> its ring; ring.reason = why it is there, nil = hidden
local paintedAt = 0             -- goes up with every change of a setting or color: all hits are painted again

-- --------------------------------------------------------------- index --

local function tr(text)
  local L = ProjectEbonhold.L
  return L and L[text] or text
end

local function clean(text)
  text = gsub(text or "", "|c%x%x%x%x%x%x%x%x", "")
  text = gsub(text, "|r", "")
  return (gsub(text, "%s+", " "))
end

local function spellText(spellId)
  local reader = type(utils) == "table" and utils.GetSpellSearchText
  return reader and clean(reader(spellId)) or ""
end

local function buildEntries()
  index = {}
  local nodes = TalentDatabase and TalentDatabase[0] and TalentDatabase[0].nodes or {}
  for i = 1, #nodes do
    local node = nodes[i]
    -- the two marks behind the tree's own line "Stays when you Prestige"
    kept[node.id] = (node.permanent or node.infinite) and true or nil
    index[i] = { id = node.id, spells = node.spells or {}, classId = node.classId, node = node,
      currency = CURRENCIES[node.currency] and node.currency or "ash", names = "", desc = "" }
  end
end

-- First pass: names, so the search answers at once. A few hundred nodes per frame.
local function readNames()
  for _ = 1, 10 do
    nameAt = nameAt + 1
    local entry = index[nameAt]
    if not entry then return true end
    local names, seen = {}, {}
    for _, spellId in ipairs(entry.spells) do
      local name = GetSpellInfo(spellId)
      if name and not seen[name] then
        seen[name] = true
        names[#names + 1] = name
      end
    end
    local title = entry.node.title and tr(entry.node.title)
    if title and not seen[title] then table.insert(names, 1, title) end
    entry.name = names[1] or "?"
    entry.names = lower(concat(names, "\n"))
  end
end

-- Second pass: one description per step, the slow part (the client lays out a tooltip for each).
local function readText()
  local entry = index[nodeAt]
  if not entry then return true end
  spellAt = spellAt + 1
  local spellId = entry.spells[spellAt]
  if spellId then
    local text = spellText(spellId)
    if entry.desc == "" then entry.desc = text end
    entry.raw = entry.raw and entry.raw .. "\n" .. text or text
    return
  end
  -- endless nodes: the tree shows its own sentence with the value of the current rank
  if entry.node.computedDesc then
    local text = gsub(gsub(tr(entry.node.computedDesc), "%%s", "X"), "%%%%", "%%")
    entry.desc = text
    entry.raw = (entry.raw or "") .. "\n" .. text
  end
  entry.all = entry.names .. "\n" .. lower(entry.raw or "")
  entry.raw, entry.node = nil, nil
  nodeAt, spellAt = nodeAt + 1, 0
end

local search

local function runIndex()
  if textsDone or not index then return end
  BE.Work("tree.index", function()
    if not namesDone then
      namesDone = readNames() or false
      if namesDone and #terms > 0 then search() end
    elseif readText() then
      textsDone = true
      if #terms > 0 then search() end
      return true
    end
  end)
end

-- ----------------------------------------------------------- highlight --

local glowZoom, glowLimit, glowKey = 1, 10, ""
local veil, pulsing

local function makeGlow(button, stays)
  local glow = { button = button }
  glow.halo = button:CreateTexture(nil, "BACKGROUND")
  glow.halo:SetTexture(GLOW)
  glow.halo:SetPoint("CENTER", button, "CENTER", 0, 0)
  glow.ring = button:CreateTexture(nil, "OVERLAY")
  glow.ring:SetTexture(RING)
  glow.ring:SetBlendMode("ADD")
  glow.ring:SetPoint("CENTER", button, "CENTER", 0, 0)
  if stays then
    glow.star = button:CreateTexture(nil, "OVERLAY")
    glow.star:SetTexture(STAR)
    glow.star:SetPoint("CENTER", button, "TOPRIGHT", 1, 1)
  end
  return glow
end

-- Zoomed out, a glow keeps a minimum size on the screen, so hits stand out in the whole tree.
local function glowSize(base, factor, pixels)
  return min(max(base * factor, pixels / glowZoom), base * glowLimit)
end

local function paint(nodeId, want)
  local button = _G["skillTreeNode" .. nodeId]
  if not button then return end
  button:SetAlpha(want == "dim" and DIM or 1)
  local glow = glows[nodeId]
  if want == "hit" and cfg.found then
    if not glow then
      glow = makeGlow(button, kept[nodeId])
      glows[nodeId] = glow
    end
    if glow.key ~= glowKey then
      glow.key = glowKey
      -- the stored size: reading the geometry of a hidden node wakes its layout up
      local base = button._size or 30
      local halo, ring = glowSize(base, 3.4, 60), glowSize(base, 1.7, 30)
      glow.halo:SetSize(halo, halo)
      glow.ring:SetSize(ring, ring)
      local color = BE.Color(cfg.foundKept and kept[nodeId] and "foundKept" or "found")
      glow.halo:SetVertexColor(color[1], color[2], color[3])
      glow.ring:SetVertexColor(color[1], color[2], color[3])
      if glow.star then
        local star = glowSize(base, 0.6, 14)
        glow.star:SetSize(star, star)
      end
    end
    glow.halo:SetAlpha(1)
    glow.halo:Show()
    glow.ring:Show()
    if glow.star then glow.star:Show() end
  elseif glow then
    glow.key = glowKey
    glow.halo:Hide()
    glow.ring:Hide()
    if glow.star then glow.star:Hide() end
  end
  look[nodeId] = want
end

local rankOf

local function paidWith(currency)
  return function(entry) return entry.currency == currency and not entry.classId end
end

-- Why a node has a ring. It has only one: the first of these that is turned on and fits. The key is that of the setting
-- and of the color. The state of a node is what the tree itself paints it by.
local RINGS = {
  { "mine", function(entry) return cfg.marks[entry.id] end },
  { "ready", function(_, button) return button.state == "ready" end },
  { "started", function(entry)
    local rank, most = rankOf(entry)
    return rank > 0 and rank < most and most <= ENDLESS
  end },
  { "learned", function(_, button) return button.state == "active" end },
  { "kept", function(entry) return kept[entry.id] and not entry.classId end },
  { "essence", paidWith("essence") }, { "artisan", paidWith("artisan") }, { "shard", paidWith("shard") },
}

local function reasonFor(entry, button)
  for i = 1, #RINGS do
    local key = RINGS[i][1]
    if cfg[key] and RINGS[i][2](entry, button) then return key end
  end
end

-- Looks through all nodes, a few per frame. A ring is made once; from then on it is a part of the node, which hides,
-- moves and dims it along, and it is only touched when its reason or the colors change.
local function updateRings()
  if not index then return end
  local at, version = 0, paintedAt
  BE.Work("tree.rings", function()
    for _ = 1, 10 do
      at = at + 1
      local entry = index[at]
      if not entry then return true end
      local ring, button = rings[entry.id], _G["skillTreeNode" .. entry.id]
      local reason = button and reasonFor(entry, button)
      if reason and not ring then
        ring = { art = button:CreateTexture(nil, "BORDER") }
        ring.art:SetTexture(KEPT_RING)
        ring.art:SetPoint("CENTER", button, "CENTER", 0, 0)
        local size = (button._size or 30) * 1.6        -- just outside of the tree's own frame
        ring.art:SetSize(size, size)
        rings[entry.id] = ring
      end
      if ring and (ring.reason ~= reason or ring.version ~= version) then
        ring.reason, ring.version = reason, version
        BE.UI.Show(ring.art, reason)
        if reason then
          local color = BE.Color(reason)
          ring.art:SetVertexColor(color[1], color[2], color[3])
        end
      end
    end
  end)
end

-- The tree has painted its nodes again: a rank, a price or what you can pay has changed.
local function onTreePainted()
  BE.Ranks.Refresh()
  if not index or not skillTreeFrame:IsVisible() then return end
  if cfg.ready or cfg.started or cfg.learned then BE.After("tree.rings", 0.2, updateRings) end
end

local function pulseStep(self, elapsed)
  self.time = self.time + elapsed
  if self.time < self.next then return end
  self.next = self.time + 0.05
  local alpha = 0.75 + 0.25 * math.cos(self.time * 5)
  for i = 1, #results do
    local glow = glows[results[i].id]
    if glow and glow.button:IsShown() then glow.halo:SetAlpha(alpha) end
  end
end

local function backdropFor(active)
  if active and not pulsing then
    -- the links are drawn on the canvas itself, the nodes are frames above it
    veil = skillTreeCanvas:CreateTexture(nil, "ARTWORK")
    veil:SetAllPoints(skillTreeCanvas)
    veil:SetTexture(0, 0, 0, VEIL)
    pulsing = CreateFrame("Frame", nil, skillTreeFrame)
    pulsing:SetScript("OnUpdate", pulseStep)
  end
  if not pulsing then return end
  BE.UI.Show(veil, active and cfg.dim)
  pulsing.time, pulsing.next = 0, 0
  BE.UI.Show(pulsing, active and cfg.found and cfg.pulse and #results > 0 and #results <= PULSE_LIMIT)
end

local function highlight(active)
  local want = {}
  if active then
    glowZoom = max(0.05, skillTreeCanvas:GetScale())
    glowLimit = #results > 200 and 4 or 10       -- many hits: smaller, or they melt together
    glowKey = format("%.2f/%d/%d", glowZoom, glowLimit, paintedAt)
    if cfg.dim then
      for i = 1, #index do want[index[i].id] = "dim" end
    end
    for i = 1, #results do want[results[i].id] = "hit" end
  end
  backdropFor(active)
  local queue, n = {}, 0
  for i = 1, #index do
    local id = index[i].id
    local glow, hit = glows[id], want[id] == "hit"
    if want[id] ~= look[id] or hit and (glow and glow.key ~= glowKey or not glow and cfg.found) then
      n = n + 1
      queue[n] = id
    end
  end
  if n == 0 then return BE.StopWork("tree.paint") end
  local at = 0
  BE.Work("tree.paint", function()
    for _ = 1, 10 do
      at = at + 1
      if at > n then return true end
      paint(queue[at], want[queue[at]])
    end
  end)
end

local function onZoom()
  BE.After("tree.zoom", 0.1, function()
    if #terms > 0 and index then highlight(true) end
  end)
end

-- -------------------------------------------------------------- search --

local function hasAll(text) return BE.HasAll(text, terms) end

rankOf = function(entry)
  if entry.classId then
    local class = ProjectEbonhold.ClassTree
    return class and class.Has(entry.id) and 1 or 0, 1
  end
  local bridge = ProjectEbonhold.SkillTree and ProjectEbonhold.SkillTree.RebuildBridge
  if not bridge then return 0, 1 end
  return bridge.Rank(entry.id) or 0, bridge.MaxRank(entry.id) or 1
end

-- What the next rank costs; nil once every rank is learned.
local function nextCost(entry)
  local bridge = ProjectEbonhold.SkillTree and ProjectEbonhold.SkillTree.RebuildBridge
  local button = bridge and bridge.NodeButton(entry.id)
  local rank, most = rankOf(entry)
  if not button or rank >= most then return nil end
  return bridge.Cost(button, rank + 1) or 0
end

-- "match" is the order in which they were found: those with the word in the name first, then in the order of the tree.
local function sortResults()
  local order = cfg.order
  if order == "match" or #results < 2 then return end
  local found, group, cost = {}, {}, {}
  for i = 1, #results do
    local entry = results[i]
    local price = nextCost(entry)
    found[entry], cost[entry] = i, price or huge
    group[entry] = PLACE[entry.currency] + (price and 0 or FINISHED)
    if order == "ready" then
      local button = _G["skillTreeNode" .. entry.id]
      if button and button.state == "ready" then group[entry] = group[entry] - FINISHED end
    end
  end
  sort(results, function(a, b)
    if order == "name" and a.name ~= b.name then return (a.name or "") < (b.name or "") end
    if group[a] ~= group[b] then return group[a] < group[b] end
    if cost[a] ~= cost[b] then
      if order == "dear" then return cost[a] > cost[b] end
      return cost[a] < cost[b]
    end
    return found[a] < found[b]
  end)
end

local function passes(entry)
  if keptOnly and not kept[entry.id] then return false end
  if treeFilter == "class" then
    if not entry.classId then return false end
  elseif treeFilter ~= "all" and (entry.classId or entry.currency ~= treeFilter) then
    return false
  end
  if learnedFilter == "all" then return true end
  if learnedFilter == "mine" then return cfg.marks[entry.id] end
  if learnedFilter == "ready" then
    local button = _G["skillTreeNode" .. entry.id]
    return button and button.state == "ready"
  end
  return (rankOf(entry) > 0) == (learnedFilter == "yes")
end

local refreshPanel

search = function()
  searched = box and box:GetText() or ""
  terms = BE.ParseSearch(searched)
  results, current = {}, 0
  if not index then return end
  local active = #terms > 0
  if active then
    local byText = {}
    for i = 1, #index do
      local entry = index[i]
      if hasAll(entry.names) then
        if passes(entry) then results[#results + 1] = entry end
      elseif cfg.descriptions and entry.all and hasAll(entry.all) then
        if passes(entry) then byText[#byText + 1] = entry end
      end
    end
    for i = 1, #byText do results[#results + 1] = byText[i] end
    sortResults()
  end
  highlight(active)
  refreshPanel()
end

local function searchSoon() BE.After("tree.search", TYPING_PAUSE, search) end

-- -------------------------------------------------------------- camera --

local pulse

local function markNode(button)
  if not cfg.flash then return end
  if not pulse then
    pulse = CreateFrame("Frame", nil, skillTreeCanvas)
    local ring = pulse:CreateTexture(nil, "OVERLAY")
    ring:SetTexture(GLOW)
    ring:SetBlendMode("ADD")
    ring:SetAllPoints()
    pulse.ring = ring
    local group = pulse:CreateAnimationGroup()
    group:SetLooping("BOUNCE")
    local fade = group:CreateAnimation("Alpha")
    fade:SetChange(-0.8)
    fade:SetDuration(0.4)
    pulse.group = group
  end
  local size, color = (button._size or 30) * 3.4, BE.Color("flash")
  pulse.ring:SetVertexColor(color[1], color[2], color[3])
  pulse:ClearAllPoints()
  pulse:SetSize(size, size)
  pulse:SetPoint("CENTER", button, "CENTER", 0, 0)
  pulse:SetFrameLevel(button:GetFrameLevel() + 5)
  pulse:Show()
  pulse.group:Play()
  BE.After("tree.pulse", 3, function()
    pulse.group:Stop()
    pulse:Hide()
  end)
end

-- Middle of the part of the view the result list does not cover.
local function center(button)
  local scroll = skillTreeScroll
  local zoom = skillTreeCanvas:GetScale()
  local width, height = scroll:GetWidth(), scroll:GetHeight()
  local free = width - (panel and panel:IsShown() and LIST_WIDTH + 12 or 0)
  scroll:SetHorizontalScroll(max(0, button._cx - free / (2 * zoom)))
  scroll:SetVerticalScroll(max(0, -button._cy - height / (2 * zoom)))
  -- the tree's own handler clamps the view and shows the nodes that came into it
  local onSize = scroll:GetScript("OnSizeChanged")
  if onSize then
    scroll._w, scroll._h = width, height
    onSize(scroll, width, height)
  end
end

local flight = CreateFrame("Frame")
flight:Hide()
flight:SetScript("OnUpdate", function(self)
  if not skillTreeFrame:IsVisible() then return self:Hide() end
  local wheel = skillTreeScroll:GetScript("OnMouseWheel")
  if self.zooms > 0 and wheel and skillTreeCanvas:GetScale() < READABLE_ZOOM then
    self.zooms = self.zooms - 1
    wheel(skillTreeScroll, 1)
  else
    -- the client refreshes the scroll range one frame after a zoom: centre once more after it
    self.settle = self.settle - 1
  end
  center(self.button)
  if self.settle <= 0 then self:Hide() end
end)

local function flyTo(entry)
  local button = _G["skillTreeNode" .. entry.id]
  if not button or not button._cx then return end
  flight.button, flight.zooms, flight.settle = button, 30, 2
  flight:Show()
  markNode(button)
end

local function goTo(position)
  if #results == 0 then return end
  current = (position - 1) % #results + 1
  flyTo(results[current])
  refreshPanel(true)
end

-- --------------------------------------------------------- until maxed --

-- What all missing ranks of a node cost together, as a line for its tooltip. nil if only one is missing,
-- the tooltip has that price already, and for endless nodes.
local function untilMaxed(nodeId)
  local bridge = ProjectEbonhold.SkillTree and ProjectEbonhold.SkillTree.RebuildBridge
  local button = bridge and bridge.NodeButton(nodeId)
  if not button or button.classId or button.isMultipleChoice then return nil end
  local rank, most = bridge.Rank(nodeId) or 0, bridge.MaxRank(nodeId) or 1
  if most - rank < 2 or most > ENDLESS then return nil end
  local currency, cost = bridge.Currency(button), 0
  for missing = rank + 1, most do cost = cost + (bridge.Cost(button, missing) or 0) end
  return format("%s until maxed: |cff%s%s|r %s", tr((CURRENCIES[currency] or CURRENCIES.ash)[1]),
    bridge.Pool(currency) >= cost and "00ff00" or "ffd100", bridge.FormatThousands(cost), bridge.CurrencyIcon(currency))
end

-- Adds what higher ranks bring and cost, or only that line. Returns true if there was something to add.
local function addRanks(tip, nodeId)
  if cfg.ranks and BE.Ranks.AddTo(tip, nodeId) then return true end
  local line = untilMaxed(nodeId)
  if line then tip:AddLine(line, 1, 1, 1) end
  return line
end

-- The tree fills the tooltip of a node in one go, when the mouse enters it and after every click: owner,
-- text, rank and price, Show, then the hints. Our line goes in at that first Show, right below the price.
local function extendTooltip(tip)
  local node
  hooksecurefunc(tip, "SetOwner", function(_, owner) node = owner end)
  hooksecurefunc(tip, "Show", function(self)
    local id = node and node.id
    node = nil                   -- once for each owner; the Show below comes through here too
    if id and addRanks(self, id) then self:Show() end
  end)
end

-- -------------------------------------------------------- class levels --

-- The tooltip of a class is complete when we get it, and lines can only be added at its end. So all of it is
-- written once more, with ours below the threshold of the next level.
local function extendClassTooltip(classId)
  local class = ProjectEbonhold.ClassTree
  local missing = class.AshesForLevel(class.MAX_LEVEL) - (class.ashes[classId] or 0)
  if missing <= 0 then return end
  local tip, title = GameTooltip, tr("Next level at")
  local lines, count, place = {}, tip:NumLines(), nil
  for i = 1, count do
    local left, right = _G["GameTooltipTextLeft" .. i], _G["GameTooltipTextRight" .. i]
    local line = { text = left:GetText() or " ", color = { left:GetTextColor() } }
    if right:IsShown() then line.right, line.rightColor = right:GetText(), { right:GetTextColor() } end
    lines[i] = line
    if line.text == title then place = i end
  end
  if not place then return end
  tip:ClearLines()
  for i = 1, count do
    local line = lines[i]
    local r, g, b = line.color[1], line.color[2], line.color[3]
    if line.right then
      tip:AddDoubleLine(line.text, line.right, r, g, b, line.rightColor[1], line.rightColor[2], line.rightColor[3])
    else
      tip:AddLine(line.text, r, g, b, i == count)      -- only the explanation at the end is wrapped
    end
    if i == place then
      tip:AddDoubleLine(format("Still needed for level %d", class.MAX_LEVEL), ProjectEbonhold.FormatThousands(missing),
        1, 1, 1, 1, 0.82, 0)
    end
  end
  tip:Show()
end

-- The icons of the classes are made with the tree. Each has a level bar with the same tooltip.
local function hookClasses()
  for classId, hub in pairs(ProjectEbonhold.ClassTree.hubs) do
    if not hub.betterEbon then
      hub.betterEbon = true
      local function onEnter() extendClassTooltip(classId) end
      hub:HookScript("OnEnter", onEnter)
      if hub.bar then hub.bar:HookScript("OnEnter", onEnter) end
    end
  end
end

-- --------------------------------------------------------- result list --

local function classTag(classId)
  local class = ProjectEbonhold.ClassTree
  local hubs = TalentDatabase[0].classHubs
  local color = hubs and hubs[classId] and hubs[classId].color
  return format("|cff%s%s|r", type(color) == "string" and string.match(color, "%x%x%x%x%x%x") or "ffffff",
    class and class.ClassName(classId) or "Class")
end

local function rankText(entry)
  local rank, most = rankOf(entry)
  if entry.classId then return rank > 0 and "|cff40ff40learned|r" or "" end
  local color = rank <= 0 and "909090" or rank >= most and "40ff40" or "ffd100"
  if most > ENDLESS then return format("|cff%srank %d|r", color, rank) end
  return format("|cff%s%d/%d|r", color, rank, most)
end

-- Price of the next rank with the icon of its currency; "" once every rank is learned.
local function priceText(entry)
  local cost = nextCost(entry)
  return cost and format("|T%s:12:12|t %s ", CURRENCIES[entry.currency][3], BE.Short(cost)) or ""
end

local function infoText(entry)
  local currency = CURRENCIES[entry.currency]
  local kind = entry.classId and classTag(entry.classId) or format("|cff%s%s|r", currency[2], tr(currency[1]))
  return priceText(entry) .. kind .. "  " .. rankText(entry)
end

-- The description from shortly before the first searched word on, with that word coloured.
local function snippet(entry)
  local desc = entry.desc
  if desc == "" then return textsDone and "" or "..." end
  local low = lower(desc)
  for i = 1, #terms do
    local from, to = find(low, terms[i], 1, true)
    if from then
      local start = 1
      if from > 70 then start = (find(desc, " ", from - 40, true) or 0) + 1 end
      if start > from then start = from end
      return (start > 1 and "... " or "") .. sub(desc, start, from - 1)
        .. "|cffffd100" .. sub(desc, from, to) .. "|r" .. sub(desc, to + 1)
    end
  end
  return desc
end

local function createRow(row)
  row.icon = row:CreateTexture(nil, "ARTWORK")
  row.icon:SetSize(32, 32)
  row.icon:SetPoint("LEFT", 4, 0)
  row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  row.mark = row:CreateTexture(nil, "BACKGROUND")
  row.mark:SetAllPoints()
  local accent = BE.UI.ACCENT
  row.mark:SetTexture(accent[1], accent[2], accent[3], 0.18)
  row.info = BE.UI.Text(row, "GameFontHighlightSmall", "RIGHT")
  row.info:SetPoint("TOPRIGHT", -4, -4)
  row.name = BE.UI.Text(row, "GameFontNormal")
  row.name:SetPoint("TOPLEFT", 42, -3)
  row.name:SetPoint("TOPRIGHT", row.info, "TOPLEFT", -6, 1)
  row.name:SetHeight(14)
  row.desc = BE.UI.Text(row, "GameFontHighlightSmall")
  row.desc:SetPoint("TOPLEFT", 42, -18)
  row.desc:SetPoint("BOTTOMRIGHT", -4, 3)
  row.desc:SetJustifyV("TOP")
  row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  row:SetScript("OnClick", function(self, mouse)
    if mouse == "RightButton" then return T.Mark(self.item.id) end
    for i = 1, #results do
      if results[i] == self.item then return goTo(i) end
    end
  end)
  row:SetScript("OnEnter", function(self)
    local spellId = self.item and self.item.spells[1]
    if not spellId then return end
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:SetHyperlink("spell:" .. spellId)
    addRanks(GameTooltip, self.item.id)
    if kept[self.item.id] then GameTooltip:AddLine(STAR_TEXT .. "Stays when you Prestige", 0.35, 0.9, 1) end
    BE.UI.Hint("Click: show it in the tree")
    BE.UI.Hint(cfg.marks[self.item.id] and "Right click: take its mark away" or "Right click: mark it in the tree")
    GameTooltip:Show()
  end)
  row:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

local function updateRow(row, entry)
  local _, _, icon = GetSpellInfo(entry.spells[1] or 0)
  row.icon:SetTexture(icon or "Interface\\Icons\\INV_Misc_QuestionMark")
  local name, mine = entry.name or "?", cfg.marks[entry.id] and BE.Color("mine")
  if mine then name = format("|cff%02x%02x%02x%s|r", mine[1] * 255, mine[2] * 255, mine[3] * 255, name) end
  row.name:SetText((kept[entry.id] and STAR_TEXT or "") .. name)
  row.info:SetText(infoText(entry))
  row.desc:SetText(snippet(entry))
  BE.UI.Show(row.mark, results[current] == entry)
end

local function buildPanel()
  local UI = BE.UI
  panel = CreateFrame("Frame", "BetterEbonTreeResults", skillTreeFrame)
  panel:SetFrameLevel(skillTreeFrame:GetFrameLevel() + 60)   -- above the nodes and their badges
  panel:SetWidth(LIST_WIDTH)
  panel:SetPoint("TOPRIGHT", skillTreeScroll, "TOPRIGHT", -6, -6)
  panel:SetPoint("BOTTOMRIGHT", skillTreeScroll, "BOTTOMRIGHT", -6, 6)
  panel:EnableMouse(true)
  panel:EnableMouseWheel(true)       -- the wheel must not zoom the tree behind the list
  panel:SetScript("OnMouseWheel", function() end)
  UI.Skin(panel)
  UI.Head(panel, "", function() box:SetText("") end, "Ends the search.")
  UI.Version(panel)

  panel.inner = LIST_WIDTH - 2 * UI.PAD
  local page = UI.Page(panel, UI.TOP)
  panel.page = page
  page:Show()
  page:Put(UI.Choice(page, "Show: ", 0,
    { { "all", "all" }, { "no", "not learned" }, { "yes", "learned" }, { "ready", "can learn now" },
      { "mine", "marked by you" } },
    function() return learnedFilter end,
    function(value) learnedFilter = value; search() end,
    "Limits the results. A right click on a node in the list marks it."))
  page:Put(UI.Choice(page, "Cost: ", 0,
    { { "all", "all" }, { "ash", "Soul Ashes" }, { "shard", "Soul Shards" }, { "essence", "Soul Essence" },
      { "artisan", "Artisan Soul" }, { "class", "class trees" } },
    function() return treeFilter end,
    function(value) treeFilter = value; search() end,
    "Limits the results to nodes paid with one currency, or to the class constellations."))
  page:Put(UI.Choice(page, "Sort by: ", 0,
    { { "match", "best match" }, { "ready", "can learn now" }, { "cheap", "cheapest first" },
      { "dear", "most expensive first" }, { "name", "name" } },
    function() return cfg.order end,
    function(value) cfg.order = value; search() end,
    "The order of the results, and of the steps with Enter. The price is that of the next rank. Each currency is sorted "
      .. "for itself, and what has nothing left to learn comes last."), 2)
  page:Put(UI.Check(page, "Search descriptions",
    function() return cfg.descriptions end,
    function(value) cfg.descriptions = value; search() end,
    "Off: only the names are searched."))
  page:Put(UI.Check(page, STAR_TEXT .. "Only what stays",
    function() return keptOnly end,
    function(value) keptOnly = value; search() end,
    "Only nodes that stay when you Prestige. They have a star here."))
  panel.list = page:Fill(UI.List(page, 46, createRow, updateRow))
end

refreshPanel = function(keep)
  if #terms == 0 or not cfg.list then
    if panel then panel:Hide() end
    return
  end
  if not panel then buildPanel() end
  panel.page:Sync()
  local text = format("%d result%s", #results, #results == 1 and "" or "s")
  if cfg.descriptions and not textsDone then
    text = text .. format("  |cff909090(reading descriptions: %d%%)|r", (nodeAt - 1) * 100 / max(1, #index))
  elseif not keptOnly then
    local stay = 0
    for i = 1, #results do
      if kept[results[i].id] then stay = stay + 1 end
    end
    if stay > 0 then text = format("%s, %s%d of them stay%s", text, STAR_TEXT, stay, stay == 1 and "s" or "") end
  end
  panel.title:SetText(text)
  panel:Show()
  panel.list:SetData(results, keep, "Nothing found")
end

-- ------------------------------------------------------------ search box --

local function buildBox()
  skillTreeScroll:HookScript("OnMouseWheel", onZoom)
  box = CreateFrame("EditBox", "BetterEbonTreeSearch", nativeBox:GetParent(), "ezCollectionsSearchBoxTemplate")
  box:SetAllPoints(nativeBox)
  box:SetFrameLevel(nativeBox:GetFrameLevel())
  box:SetAutoFocus(false)
  box:SetMaxLetters(60)
  -- HookScript: the template's own handlers run the icon, the hint and the clear button
  local last = ""
  box:HookScript("OnTextChanged", function(self)
    local text = self:GetText()
    if text == last then return end
    last = text
    if text == "" then
      BE.Cancel("tree.search")
      search()
    else
      searchSoon()
    end
  end)
  box:HookScript("OnEscapePressed", function(self) self:SetText("") end)
  box:HookScript("OnEnterPressed", function(self)
    if self:GetText() ~= searched then
      BE.Cancel("tree.search")
      search()
    end
    if #results == 0 then return end
    goTo(current + 1)
    self:SetFocus()              -- the template drops the focus; Enter again = next result
  end)
  box:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText("Search names and descriptions", 1, 0.82, 0)
    GameTooltip:AddLine("Every word must occur. Use \"quotes\" for an exact phrase.", 1, 1, 1, true)
    BE.UI.Hint("Enter: show the next result in the tree")
    GameTooltip:Show()
  end)
  box:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

-- Shown while the tree is opened before it is complete.
local notice

local function showNotice(shown)
  if shown and not notice then
    notice = CreateFrame("Frame", nil, skillTreeFrame)
    notice:SetFrameLevel(skillTreeFrame:GetFrameLevel() + 60)
    notice:SetSize(300, 30)
    notice:SetPoint("CENTER")
    local text = BE.UI.Text(notice, "GameFontNormalLarge", "CENTER")
    text:SetPoint("CENTER")
    text:SetText("Building the skill tree ...")
  end
  if notice then BE.UI.Show(notice, shown) end
end

-- The tree is built over many frames; its search box is one of the last pieces. Only looked for
-- while the tree is open.
local function attach()
  if not skillTreeFrame:IsVisible() then return end
  nativeBox = _G.skillTreeSearchBox
  showNotice(not nativeBox)
  if not nativeBox then return BE.After("tree.attach", 0.2, attach) end
  if not index then buildEntries() end
  updateRings()
  if not cfg.enabled then
    if box then box:Hide() end
    nativeBox:Show()
    return
  end
  if not box then buildBox() end
  nativeBox:SetText("")
  nativeBox:Hide()
  box:Show()
  runIndex()
end

local function onHide()
  BE.Cancel("tree.attach")
  BE.StopWork("tree.index")      -- goes on where it stopped at the next opening
  flight:Hide()
  if box then
    BE.Cancel("tree.search")
    box:SetText("")
    box:ClearFocus()
    search()                     -- a hidden box reports its new text late: clear the marks now
  end
end

-- Gives a node the mark of the player, or takes it away.
function T.Mark(nodeId)
  cfg.marks[nodeId] = not cfg.marks[nodeId] or nil
  updateRings()
  if #terms > 0 then
    if learnedFilter == "mine" then search() else refreshPanel(true) end
  end
end

-- A setting or a color was changed in the options.
function T.Changed()
  paintedAt = paintedAt + 1
  if box and not cfg.enabled then box:SetText("") end
  if skillTreeFrame and skillTreeFrame:IsVisible() then
    attach()
    if box then search() end
  end
end

-- The game starts its build in the window's OnShow and lets it run on when the window is closed
-- meanwhile. Calling that handler for the hidden window does the same without opening it.
local nativeShow

local function prebuild()
  if not cfg.prebuild or _G.skillTreeSearchBox or skillTreeFrame:IsVisible() then return end
  if InCombatLockdown() or UnitAffectingCombat("player") then
    return BE.After("tree.prebuild", 10, prebuild)
  end
  nativeShow(skillTreeFrame)
end

T.SpellText = spellText        -- for NodeRanks.lua

BE.OnReady(function()
  cfg = BE.db.tree
  if not skillTreeFrame then return end
  BE.OnColor(T.Changed)
  if type(refreshAccessibility) == "function" then hooksecurefunc("refreshAccessibility", onTreePainted) end
  nativeShow = skillTreeFrame:GetScript("OnShow")
  if nativeShow then BE.After("tree.prebuild", BUILD_DELAY, prebuild) end
  skillTreeFrame:HookScript("OnShow", function() BE.After("tree.attach", 0.05, attach) end)
  skillTreeFrame:HookScript("OnHide", onHide)
  if skillTreeFrame:IsVisible() then attach() end
  if skillTreeCurrentRankTooltip then extendTooltip(skillTreeCurrentRankTooltip) end
  local class = ProjectEbonhold.ClassTree
  if class and class.CreateHubs and class.hubs then
    hooksecurefunc(class, "CreateHubs", hookClasses)
    hookClasses()                -- in case the tree is there already
  end
end)
