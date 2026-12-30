-- BetterEbon - Affixes: the affixes still to be learned, as a shopping list.
--
-- An affix is learned by extracting an item that carries it, and whatever the item is does not
-- matter: the page wants the cheapest one. Which affixes there are and which are learned comes from
-- the server's own UI (ExtractionService, the list behind its Affix Book).
--
-- The same page (A.BuildPage) sits in the /be window and beside the auction house. Search, prices and
-- that place belong to QuestSummary.lua. An item with an affix is named after it, "... of Speed V", so
-- the auction house finds it by name.

local _, BE = ...
local UI, S = BE.UI, BE.Summary
local A = {}
BE.Affixes = A

local ipairs, pairs, tonumber, type, select = ipairs, pairs, tonumber, type, select
local time = time
local lower, match, find, gsub, format = string.lower, string.match, string.find, string.gsub, string.format
local sort, ceil = table.sort, math.ceil
local GetContainerNumSlots, GetContainerItemLink = GetContainerNumSlots, GetContainerItemLink

local KEY = "affix:"        -- + enchantId: where the price of an affix is kept
local PRICE_KEPT = 3600     -- seconds a lower price outlives a search that did not see every auction
local ROMAN = { "I", "II", "III", "IV", "V" }

local RANKS = { { 5, "V" }, { 4, "IV or better" }, { 3, "III or better" }, { 2, "II or better" }, { 1, "any" } }
local KINDS = { { 0, "all" }, { 1, "Offensive" }, { 2, "Defensive" }, { 3, "Resource" }, { 4, "Utility" }, { 5, "Mobility" } }

-- the server's class masks
local CLASSES = {
  WARRIOR = 1, PALADIN = 2, HUNTER = 4, ROGUE = 8, PRIEST = 16,
  DEATHKNIGHT = 32, SHAMAN = 64, MAGE = 128, WARLOCK = 256, DRUID = 1024,
}

local cfg                   -- our settings, set at login
local myClass               -- our bit of the class masks

-- ------------------------------------------------------------ affixes --

local families, source = {}, nil     -- one entry per affix with its five ranks; the list they were read from

-- "Fury Warrior", or "" for an affix every class can use.
local function ownerOf(affix)
  for class, mask in pairs(CLASSES) do
    if mask == affix.classMask then
      local name = LOCALIZED_CLASS_NAMES_MALE[class] or class
      return (affix.spec or "") ~= "" and affix.spec .. " " .. name or name
    end
  end
  return ""
end

-- What it does, without the server's markers, the range of all ranks and "(Does not stack)".
local function effectOf(affix)
  local text = ExtractionService.DisplayText(affix) or ""
  text = gsub(text, "%s*@range@.-@range@", "")
  text = gsub(text, "@value@(.-)@value@", "%1")
  return (gsub(text, "%s*%b()%s*$", ""))
end

-- The server's list is a new table each time it arrives, after the login and after an extraction.
local function readFamilies()
  local list = ExtractionService and ExtractionService.learnedAffixes
  if type(list) ~= "table" or list == source then return families end
  source, families = list, {}
  local byId = {}
  for _, affix in ipairs(list) do
    local family = byId[affix.familyId]
    if not family then
      family = {
        id = affix.familyId, name = affix.familyName, icon = affix.icon, category = affix.category,
        classMask = affix.classMask or 0, spec = affix.spec, owner = ownerOf(affix), known = 0, ranks = {},
      }
      byId[affix.familyId] = family
      families[#families + 1] = family
    end
    family.ranks[affix.rank] = {
      affix = affix,
      name = ExtractionService.DisplayName(affix),
      key = KEY .. affix.enchantId,
      suffix = lower("of " .. affix.name),
      fee = affix.extractCost or 0,
    }
    if affix.learned and affix.rank > family.known then family.known = affix.rank end
  end
  for _, family in ipairs(families) do
    local top = family.ranks[#family.ranks]
    family.text = lower(top.affix.name .. " " .. top.name .. " " .. family.owner .. " " .. effectOf(top.affix))
  end
  sort(families, function(a, b) return a.name < b.name end)
  return families
end

-- The random enchantment of an item, 0 without one: the seventh number of its link. An affix is one.
local function randomOf(link)
  return tonumber(link and match(link, "item:%-?%d+:%-?%d+:%-?%d+:%-?%d+:%-?%d+:%-?%d+:(%-?%d+)") or 0)
end

-- The server's entry of the affix an item carries, or nil.
local function affixOf(link)
  local id = randomOf(link)
  return id > 0 and ExtractionService and ExtractionService.affixByEnchant[id] or nil
end

local function isMine(family) return family.classMask == 0 or bit.band(family.classMask, myClass) ~= 0 end

-- for AffixPlan.lua and AffixCopy.lua
A.RANKS, A.KINDS = RANKS, KINDS
A.Families, A.Of, A.Random, A.Mine, A.EffectOf = readFamilies, affixOf, randomOf, isMine, effectOf

-- for EchoBuild.lua, the echoes have the same masks: the bit of a class ("ROGUE"), and ours
function A.ClassMask(class) return CLASSES[class] or 0 end
function A.MyClass() return myClass end

function A.NameOf(affix) return ExtractionService.DisplayName(affix) end

-- The server sends its list once after the login. Asks again should it have been lost.
function A.Ensure()
  if #readFamilies() == 0 and ExtractionService then ExtractionService.RequestLearnedAffixes() end
end

-- The best rank of every affix in the bags: familyId -> { rank, link }.
local function inBags()
  local found = {}
  for bag = 0, NUM_BAG_SLOTS do
    for slot = 1, GetContainerNumSlots(bag) do
      local link = GetContainerItemLink(bag, slot)
      local affix = affixOf(link)
      if affix and (not found[affix.familyId] or found[affix.familyId].rank < affix.rank) then
        found[affix.familyId] = { rank = affix.rank, link = link }
      end
    end
  end
  return found
end
A.InBags = inBags

-- -------------------------------------------------------------- prices --

-- Where the price of the affix on this item is kept, nil without an affix.
function A.Key(link)
  local affix = affixOf(link)
  return affix and KEY .. affix.enchantId
end

-- lowest: the lowest buyouts of the search for `text`, by key. complete: every auction it finds was
-- seen. That tells about all auctions of an affix only if the search finds every item named after it.
-- text = nil: it was the whole auction house.
function A.StorePrices(prices, lowest, text, complete)
  local now = time()
  for _, family in ipairs(readFamilies()) do
    for _, entry in ipairs(family.ranks) do
      local each, old = lowest[entry.key], prices[entry.key]
      local all = complete and (not text or text ~= "" and find(entry.suffix, text, 1, true) ~= nil)
      if each then
        BE.Trade.Seen(entry.key, entry.name)
        BE.Trade.Price(entry.key, each, all)
        if all or not old or old[1] == 0 or each <= old[1] or now - old[2] > PRICE_KEPT then
          prices[entry.key] = { ceil(each), now, all and true or false }
        end
      elseif all then
        prices[entry.key] = { 0, now, true }
      end
    end
  end
end

-- ------------------------------------------------------------- collect --

-- What the rank `want` or a better one costs: the rank for sale that costs least, extraction included, its price, and
-- the cost of both. Without one for sale: `want`, and "none" as the price if every rank has been searched.
local function findOffer(family, want)
  local best, bestPrice, cost, searched = want, nil, nil, true
  for rank = want, #family.ranks do
    local entry = family.ranks[rank]
    local price = S.PriceOf(entry.key)
    if not price then
      searched = false
    elseif price[1] > 0 and (not cost or price[1] + entry.fee < cost) then
      best, bestPrice, cost = rank, price, price[1] + entry.fee
    end
  end
  if not bestPrice and searched then bestPrice = S.PriceOf(family.ranks[want].key) end
  return best, bestPrice, cost
end
A.FindOffer = findOffer

-- A row for an affix that is missing in the rank `want`. held: an item in the bags teaches it, there is nothing to buy.
local function newItem(family, bag, want)
  local item = { family = family, want = want, bag = bag, held = bag and bag.rank >= want }
  if item.held then
    item.rank = bag.rank
  else
    item.rank, item.price, item.cost = findOffer(family, want)
  end
  item.name = family.ranks[item.rank].name
  if not item.held and not item.cost and want < #family.ranks then
    item.name = want == 1 and gsub(item.name, " %a+$", "") or item.name .. " |cff909090or better|r"
  end
  item.note = (family.owner ~= "" and "|cffc0a060" .. family.owner .. "|r  " or "")
    .. effectOf(family.ranks[item.rank].affix)
  return item
end

-- Rows for the list, and two lines that sum them up.
local function collect(terms)
  local bags, held, groups = inBags(), {}, {}
  local total, missing, priced, buy, extract = 0, 0, 0, 0, 0
  for _, family in ipairs(readFamilies()) do
    if (cfg.category == 0 or family.category == cfg.category)
        and (not cfg.class or isMine(family))
        and BE.HasAll(family.text, terms) then
      total = total + 1
      -- a pasted list can name the rank it wants
      local wished, asked = BE.Plan.IsMissing(family)
      local want = asked or cfg.rank
      if family.known < want then
        local item = newItem(family, bags[family.id], want)
        local group = held
        missing = missing + 1
        if not item.held then
          local key = wished and "wished" or family.category
          group = groups[key] or {}
          groups[key] = group
          if item.cost then
            priced, buy = priced + 1, buy + item.price[1]
            extract = extract + family.ranks[item.rank].fee
          end
        end
        group[#group + 1] = item
      end
    end
  end

  local rows = {}
  local function section(title, note, items)
    if not items or #items == 0 then return end
    rows[#rows + 1] = { header = title, note = note or format("%d missing", #items) }
    for _, item in ipairs(items) do rows[#rows + 1] = item end
  end
  section("In your bags", "extract them at the Enchanted Anvil to learn them", held)
  section("On your wishlist", nil, groups.wished)
  for i = 2, #KINDS do section(KINDS[i][2], nil, groups[KINDS[i][1]]) end

  if total == 0 then return rows, "" end
  if missing == 0 then return rows, format("|cff40ff40You have all %d of them.|r", total) end
  local summary = format("|cffff6060%d of %d missing|r", missing, total)
  if #held > 0 then summary = format("%s, |cff40ff40%d of them in your bags|r", summary, #held) end
  if priced > 0 then
    summary = format("%s\n%d for sale: about %s, and %s to extract them", summary, priced, S.Coins(buy), S.Coins(extract))
  elseif missing > #held then
    summary = summary .. "\nClick an affix to search the auction house."
  end
  return rows, summary
end

-- ---------------------------------------------------------------- page --

-- Searches the auction house for an affix. top: only for its highest rank.
function A.SearchFor(family, top)
  -- without a number the search finds every rank
  S.Search("of " .. (top and family.ranks[#family.ranks].affix.name or family.name), "affixes")
end

-- What is known of an affix, how it is learned and what each better rank costs, for a tooltip.
function A.AddHowToGet(family, rank, bag)
  if family.known > 0 then
    GameTooltip:AddLine(format("You have rank %s.", ROMAN[family.known]), 1, 1, 1)
  else
    GameTooltip:AddLine("You have no rank of it yet.", 1, 1, 1)
  end
  if bag and bag.rank > family.known then
    GameTooltip:AddLine("In your bags: " .. bag.link, 1, 1, 1)
  end
  GameTooltip:AddLine(format("Learned by extracting any item with it. That destroys the item and costs %s for rank %s.",
    S.Coins(family.ranks[rank].fee), ROMAN[rank]), 0.7, 0.7, 0.7, true)
  GameTooltip:AddLine("Auction house:", 1, 0.82, 0)
  for better = family.known + 1, #family.ranks do
    local price = S.PriceText(S.PriceOf(family.ranks[better].key))
    GameTooltip:AddDoubleLine("Rank " .. ROMAN[better], price ~= "" and price or "not searched yet", 1, 1, 1, 0.7, 0.7, 0.7)
  end
end

-- How far it is learned, for the right side of a row. goal: the rank that is enough, if it is not the highest.
function A.StateOf(family, goal)
  if family.known > 0 then
    return format("|cff%shave %s|r", family.known >= (goal or #family.ranks) and "40ff40" or "ffd100", ROMAN[family.known])
  end
  return "|cffff6060not learned|r"
end

local function showTip(self)
  local item = self.item
  if not item or item.header then return end
  local family = item.family
  local entry = family.ranks[item.rank]
  local text = ExtractionService.DisplayText(entry.affix) or ""
  GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
  GameTooltip:SetText(entry.name, 1, 1, 1)
  GameTooltip:AddLine(ExtractionUI.RenderAffixText(text, false) or text, 1, 0.5, 0, true)
  if family.owner ~= "" then GameTooltip:AddLine("For: " .. family.owner, 0.75, 0.63, 0.38) end
  GameTooltip:AddLine(" ")
  A.AddHowToGet(family, item.rank, item.bag)
  UI.Hint("Click: search the auction house")
  if item.want == #family.ranks then UI.Hint("Right click: search all of its ranks") end
  GameTooltip:Show()
end

local function createRow(row)
  UI.ItemRow(row)
  row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  row:SetScript("OnClick", function(self, mouse)
    local item = self.item
    if not item or item.header then return end
    PlaySound("igMainMenuOptionCheckBoxOn")
    A.SearchFor(item.family, mouse ~= "RightButton" and item.want == #item.family.ranks)
  end)
  row:SetScript("OnEnter", showTip)
  row:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

local function updateRow(row, item)
  if UI.FillItemRow(row, item) then return end
  row.icon:SetTexture(item.family.icon)
  row.name:SetText(item.name)
  row.price:SetText(S.PriceText(item.price))
  row.count:SetText(item.held and "|cff40ff40in your bags|r" or A.StateOf(item.family))
end

local views = {}

-- Brings every page that is on screen up to date; reset = back to the top of the list.
function A.Refresh(reset)
  for i = 1, #views do views[i](reset) end
end

function A.BuildPage(parent, top)
  local page = UI.Page(parent, top)
  local timer = "affixes." .. parent:GetName()
  local terms = {}

  local function get(key) return function() return cfg[key] end end
  local function set(key)
    return function(value)
      cfg[key] = value
      A.Refresh(true)
    end
  end
  local function refreshShown(reset)
    if page:IsVisible() then page:Refresh(reset) end
  end
  views[#views + 1] = refreshShown

  page:Put(UI.Choice(page, "Rank: ", 0, RANKS, get("rank"), set("rank"),
    "The rank you want. An affix is on the list until you have learned this rank or a higher one."))
  page:Put(UI.Choice(page, "Kind: ", 0, KINDS, get("category"), set("category"), "The kinds of the Affix Book."))
  page:Put(UI.EditBox(page, 0, "Search name or effect", function(text)
    terms = BE.ParseSearch(text)
    BE.After(timer .. ".search", 0.1, function() refreshShown(true) end)
  end))
  page:Put(UI.Check(page, "Only my class", get("class"), set("class"),
    "Leaves out affixes only other classes can use. All your characters share what one of them learned."))
  local status = page:Status(2)
  local list = page:Fill(UI.List(page, 34, createRow, updateRow))

  function page:Refresh(reset)
    self:Sync()
    local rows, summary = collect(terms)
    list:SetData(rows, not reset, #families == 0 and "Waiting for the server's list of affixes ..."
      or summary == "" and "No affix matches." or "Nothing is missing here.")
    status:SetText(summary)
  end

  local function onBags() BE.Once(timer, 0.3, refreshShown) end
  local open = false
  page:SetScript("OnShow", function(self)
    if open then return end
    open = true
    A.Ensure()
    BE.On("BAG_UPDATE", onBags)
    self:Refresh()
  end)
  page:SetScript("OnHide", function()
    if not open then return end
    open = false
    BE.Off("BAG_UPDATE", onBags)
    BE.Cancel(timer)
    BE.Cancel(timer .. ".search")
  end)
  return page
end

local function onLearned()
  A.Refresh()
  BE.Plan.Refresh()
  BE.AffixPaste.Refresh()
  BE.Copy.Refresh()
end

BE.OnReady(function()
  cfg = BE.db.affixes
  myClass = CLASSES[select(2, UnitClass("player"))] or 0
  -- the server's UI calls this each time the list of learned affixes arrives
  if type(ExtractionUI) == "table" and type(ExtractionUI.OnLearnedAffixesReceived) == "function" then
    hooksecurefunc(ExtractionUI, "OnLearnedAffixesReceived", function() BE.Once("affixes.learned", 0.1, onLearned) end)
  end
end)
