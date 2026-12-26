-- BetterEbon - Quest Summary: every item the quests ask for, broken down into materials.
--
-- The same page (S.BuildPage) sits in the /be window, in the Hero's Call Board and beside the
-- auction house. A click on an item searches the auction house for it.
--
-- What crafted items are made of comes from Recipes.lua. The page reads the quest log and the bags
-- when it opens and when one of them changes; nothing runs while it is closed.
--
-- Prices are taken from the auction list on screen, whoever searched for it: the lowest buyout for
-- one piece. Nothing is searched for the sake of a price. Affixes.lua and EchoBuild.lua share the prices,
-- the search and the place beside the auction house.

local _, BE = ...
local UI, Q = BE.UI, BE.Quests
local S = {}
BE.Summary = S

local ipairs, pairs, tonumber, type = ipairs, pairs, tonumber, type
local time, GetTime = time, GetTime
local lower, match, gmatch, format = string.lower, string.match, string.gmatch, string.format
local max, ceil, floor = math.max, math.ceil, math.floor
local concat, sort = table.concat, table.sort
local GetItemCount, GetItemIcon = GetItemCount, GetItemIcon

local NAME_TRIES = 5        -- refreshes while item names are still on their way from the server
local SEARCH_KEPT = 300     -- seconds a click waits for the auction house to open
local PAGE_SIZE = 50        -- auctions in one answer; more is a full scan by another addon
local SCAN_KEPT = 300       -- seconds in which further pages count as the same search
local PRICE_DAYS = 30       -- older prices are thrown away at login

local cfg                   -- our settings, set at login

-- Sold by trade vendors without limit: no need to pay auction house prices.
local VENDOR = {}
for id in gmatch("3371 3372 8925 18256 40411 2320 2321 4291 8343 14341 38426 2880 3466 3857 18567 "
    .. "4470 11291 2678 2692 3713 2604 2605 2324 2325 6260 4340 4341 4342 6261 4289 30817 159 1179 "
    .. "4399 4400 10647 39354 10648 39501 39502 17034 17035", "%d+") do
  VENDOR[tonumber(id)] = true
end

-- -------------------------------------------------------------- prices --

local prices                -- this realm's: lower case name -> { copper each (0 = none), time, all seen }
local wanted = {}           -- lower case names on our list
local query, scan           -- what the auction list was asked for; the pages of it seen so far

-- 12g 50s, 3s 20c, 7c: two kinds of coins are enough to compare.
local GOLD, SILVER, COPPER = "|cffffd100g|r", "|cffc7c7cfs|r", "|cffeda55fc|r"

local function coins(copper)
  copper = floor(copper + 0.5)
  local big, small, bigCoin, smallCoin = floor(copper / 100), copper % 100, SILVER, COPPER
  if big >= 100 then
    big, small, bigCoin, smallCoin = floor(big / 100), big % 100, GOLD, SILVER
  end
  if big == 0 then return small .. smallCoin end
  return small > 0 and big .. bigCoin .. " " .. small .. smallCoin or big .. bigCoin
end

local function age(since)
  local seconds = time() - since
  if seconds < 90 then return "now" end
  if seconds < 5400 then return ceil(seconds / 60) .. "m" end
  if seconds < 129600 then return floor(seconds / 3600 + 0.5) .. "h" end
  return floor(seconds / 86400 + 0.5) .. "d"
end

local function priceOf(name) return name and prices and prices[lower(name)] or nil end

-- "12s 50c  2h"; ~ while not every auction of it was seen.
local function priceText(price)
  if not price then return "" end
  if price[1] == 0 then return "|cff909090none  " .. age(price[2]) .. "|r" end
  return format("%s%s  |cff909090%s|r", price[3] and "" or "~", coins(price[1]), age(price[2]))
end

S.Coins, S.PriceOf, S.PriceText = coins, priceOf, priceText

-- Copper for one piece, nil while unknown or when nobody sells it.
local function unitPrice(name)
  local price = priceOf(name)
  return price and price[1] > 0 and price[1] or nil
end

local function keepLowest(lowest, key, each)
  if not lowest[key] or each < lowest[key] then lowest[key] = each end
end

local function showPrices()
  S.Refresh()
  BE.Affixes.Refresh()
  BE.Plan.Refresh()
  BE.Echoes.Refresh()
end

local function isWanted(name) return wanted[name] or BE.Echoes.Wants(name) end

-- A page of auctions arrived: remember the lowest buyout for one piece of what our list needs, of
-- the item that was searched by its full name, and of every affix.
local function readAuctions()
  if not prices or not query then return end
  local count, total = GetNumAuctionItems("list")
  if count > PAGE_SIZE then return end
  if not scan or scan.text ~= query.text or scan.total ~= total or GetTime() - scan.at > SCAN_KEPT then
    scan = { text = query.text, total = total, at = GetTime(), pages = {} }
  end
  local page, loaded = { count = count, lowest = {} }, true
  for i = 1, count do
    local name, _, amount, _, _, _, _, _, buyout = GetAuctionItemInfo("list", i)
    if not name or name == "" then
      loaded = false
    elseif (buyout or 0) > 0 and (amount or 0) > 0 then
      local affix = BE.Affixes.Key(GetAuctionItemLink("list", i))
      keepLowest(page.lowest, lower(name), buyout / amount)
      if affix then keepLowest(page.lowest, affix, buyout / amount) end
    end
  end
  scan.pages[query.page] = page

  local seen, lowest = 0, {}
  for _, part in pairs(scan.pages) do
    seen = seen + part.count
    for key, each in pairs(part.lowest) do keepLowest(lowest, key, each) end
  end
  local all, now = seen >= total, time()
  for key, each in pairs(lowest) do
    if key == scan.text or isWanted(key) then prices[key] = { ceil(each), now, all } end
  end
  if all and loaded and not query.filtered and isWanted(scan.text) and not lowest[scan.text] then
    prices[scan.text] = { 0, now, true }
  end
  BE.Affixes.StorePrices(prices, lowest, scan.text, all and loaded and not query.filtered)
  BE.Once("summary.prices", 0.1, showPrices)
end

local function above(value, limit) return (tonumber(value) or limit) > limit end

local function onQuery(name, minLevel, maxLevel, slot, class, subclass, page, usable, quality)
  query = {
    text = lower(BE.Trim(name)), page = tonumber(page) or 0,
    filtered = above(minLevel, 0) or above(maxLevel, 0) or above(slot, 0) or above(class, 0)
      or above(subclass, 0) or usable == 1 or usable == true or above(quality, -1),
  }
end

BE.OnReady(function()
  cfg = BE.db.summary
  local realm = GetRealmName() or "?"
  if type(BE.db.prices[realm]) ~= "table" then BE.db.prices[realm] = {} end
  prices = BE.db.prices[realm]
  local oldest = time() - PRICE_DAYS * 86400
  for key, price in pairs(prices) do
    if price[2] < oldest then prices[key] = nil end
  end
  hooksecurefunc("QueryAuctionItems", onQuery)
  BE.On("AUCTION_ITEM_LIST_UPDATE", readAuctions)
end)

-- ------------------------------------------------------------- collect --

-- The entry of Recipes.lua for a lower case item name, unpacked on first use.
local function recipeOf(name)
  local data = BE.Recipes[name]
  if type(data) ~= "string" then return data end
  local id, makes, skill, list = match(data, "^(%d+);(%d+);([^;]+);(.+)$")
  local recipe = { id = tonumber(id), makes = tonumber(makes), skill = skill, reagents = {} }
  for reagent, count in gmatch(list, "(%d+)x(%d+)") do
    recipe.reagents[#recipe.reagents + 1] = { tonumber(reagent), tonumber(count) }
  end
  BE.Recipes[name] = recipe
  return recipe
end

local function lacks(item) return item.need > item.have end

local function byNeed(a, b)
  if lacks(a) ~= lacks(b) then return lacks(a) end
  local x, y = a.name or "", b.name or ""
  if x ~= y then return x < y end
  return (a.id or 0) < (b.id or 0)
end

-- How often a contract can still be turned in before its limit resets, one in progress included.
local function turnIns(contract)
  if not contract or not cfg.limit then return 1 end
  return max(1, (contract.max or 1) - (contract.done or 0))
end

-- Whether the list depends on the Call Board, not just on the quest log.
function S.UsesBoard() return cfg ~= nil and (cfg.limit or cfg.source ~= "log") end

-- Every item asked for, added up over the quests: { name, id, recipe, need, have, uses }.
local function wantedItems()
  local items, byName, source = {}, {}, cfg.source
  local function want(name, need, have, title, times)
    local key = lower(name)
    local item = byName[key]
    if not item then
      local recipe = recipeOf(key)
      item = { name = name, id = recipe and recipe.id, recipe = recipe, need = 0, have = 0, uses = {} }
      byName[key] = item
      items[#items + 1] = item
    end
    item.need = item.need + need * times
    item.have = max(item.have, have)
    item.uses[#item.uses + 1] = times > 1 and format("%s (%dx %d)", title, times, need)
      or format("%s (%d)", title, need)
  end

  for _, quest in ipairs(Q.Read()) do
    if not quest.header and not quest.failed then
      for _, line in ipairs(quest.lines or {}) do
        local name, have, need = match(line[1], "^(.+):%s*(%d+)%s*/%s*(%d+)%s*$")
        -- the name is blank until the client has loaded the item; a log update follows then
        name = name and BE.Trim(name) or ""
        if name ~= "" and (line[3] == "item" or BE.Recipes[lower(name)]) then
          want(name, tonumber(need), tonumber(have), quest.title, turnIns(BE.Board.Quest(quest.id)))
        end
      end
    end
  end

  -- contracts not accepted yet, to shop ahead; accepted ones are in the quest log
  if source ~= "log" then
    local custom = BE.db.board.custom
    for _, quest in ipairs(BE.Board.Quests() or {}) do
      if quest.state == 0 and (source == "all" or custom[quest.questId]) then
        local need, name = match(quest.objectives or "", "^Bring (%d+) (.+) to the Call Board")
        if name then want(name, tonumber(need), 0, quest.title, turnIns(quest)) end
      end
    end
  end
  return items
end

-- What the materials for the missing ones cost; nil while one of them has no price. Vendor goods
-- without one are left out: they cost next to nothing.
local function craftCost(item)
  local crafts, total = ceil((item.need - item.have) / item.recipe.makes), 0
  for _, reagent in ipairs(item.recipe.reagents) do
    local each = unitPrice(BE.ItemName(reagent[1]))
    if each then
      total = total + crafts * reagent[2] * each
    elseif not VENDOR[reagent[1]] then
      return nil
    end
  end
  return total > 0 and total or nil
end

-- Rows for the list, a line that sums them up, and whether names are still loading.
local function collect()
  local craft, other, mats, byId = {}, {}, {}, {}
  local loading = false

  for _, item in ipairs(wantedItems()) do
    if item.id then item.have = max(item.have, GetItemCount(item.id, true) or 0) end
    local missing = item.need - item.have
    if missing > 0 and item.recipe then
      craft[#craft + 1] = item
      item.note = item.recipe.skill .. ":  " .. concat(item.uses, ", ")
      local each = unitPrice(item.name)
      item.buyCost, item.craftCost = each and each * missing, craftCost(item)
      if item.buyCost and item.craftCost then
        item.note = format("|cff40ff40cheaper to %s|r  %s",
          item.craftCost < item.buyCost and "craft" or "buy", item.note)
      end
      local crafts = ceil(missing / item.recipe.makes)
      for _, reagent in ipairs(item.recipe.reagents) do
        local id = reagent[1]
        local mat = byId[id]
        if not mat then
          mat = { id = id, name = BE.ItemName(id), need = 0, have = GetItemCount(id, true) or 0, uses = {} }
          byId[id] = mat
          mats[#mats + 1] = mat
          if not mat.name then loading = true end
        end
        mat.need = mat.need + crafts * reagent[2]
        mat.uses[#mat.uses + 1] = format("%s x%d", item.name, missing)
      end
    elseif missing > 0 then
      other[#other + 1] = item
      item.note = concat(item.uses, ", ")
    end
  end

  -- an item a quest wants as it is, and another quest as a material: one row
  for i = cfg.mats and #other or 0, 1, -1 do
    for _, mat in ipairs(mats) do
      if mat.name and lower(mat.name) == lower(other[i].name) then
        mat.need = mat.need + other[i].need
        for _, use in ipairs(other[i].uses) do mat.uses[#mat.uses + 1] = use end
        table.remove(other, i)
        break
      end
    end
  end

  for _, mat in ipairs(mats) do
    mat.note = (VENDOR[mat.id] and "|cff60a0ffvendor|r  " or "") .. "for " .. concat(mat.uses, ", ")
  end

  wanted = {}
  local rows = {}
  local missing, priced, cost = 0, 0, 0
  local function section(shown, title, note, items, counted)
    for _, item in ipairs(items) do
      if item.name then wanted[lower(item.name)] = true end
    end
    if not shown or #items == 0 then return end
    sort(items, byNeed)
    rows[#rows + 1] = { header = title, note = note }
    for _, item in ipairs(items) do
      rows[#rows + 1] = item
      if counted and lacks(item) then
        local each = unitPrice(item.name)
        missing = missing + 1
        if each then priced, cost = priced + 1, cost + each * (item.need - item.have) end
      end
    end
  end
  section(cfg.mats, "Materials", "to buy or gather, for everything you still have to craft", mats, true)
  -- the materials and what is made of them are not added together
  section(cfg.finished, "To craft", "what the quests want finished - or buy it ready made", craft, not cfg.mats)
  section(cfg.finished, "Other quest items", "wanted as they are; many of them only drop", other, not cfg.mats)

  local summary = #rows > 0 and "Click an item to search the auction house." or ""
  if missing > 0 then
    summary = format("|cffff6060%d %s%s missing|r", missing, cfg.mats and "material" or "item", missing == 1 and "" or "s")
    if priced == missing then
      summary = format("%s, together about %s", summary, coins(cost))
    elseif priced > 0 then
      summary = format("%s, %d of them about %s", summary, priced, coins(cost))
    else
      summary = summary .. ". Click one to search it."
    end
  end
  return rows, summary, loading
end

-- ------------------------------------------------------- auction house --

local pane                      -- our list beside the auction house
local waiting, waitingSince     -- a search clicked before the auction house was open

-- The client limits how often it may ask: wait for the next free moment.
local function send(name)
  if not AuctionFrameBrowse:IsVisible() or BrowseName:GetText() ~= name then return end
  if CanSendAuctionQuery("list") then
    AuctionFrameBrowse_Search()
  else
    BE.After("summary.search", 0.2, function() send(name) end)
  end
end

-- tab: the page of our list beside the auction house that belongs to the search.
local function search(name, tab)
  cfg.tab = tab
  if AuctionFrame and AuctionFrame:IsVisible() then
    -- the same list is beside the auction house: do not cover the results with the big window
    if pane then
      pane:Select(tab)
      if pane:IsVisible() and BetterEbonWindow then BetterEbonWindow:Hide() end
    end
    if not AuctionFrameBrowse:IsVisible() then AuctionFrameTab_OnClick(AuctionFrameTab1) end
    AuctionFrameBrowse_Reset(BrowseResetButton)
    BrowseName:SetText(name)
    AuctionFrameBrowse.page = 0
    FauxScrollFrame_SetOffset(BrowseScrollFrame, 0)
    return send(name)
  end
  waiting, waitingSince = name, GetTime()
  local toolbelt = ProjectEbonhold.ToolbeltService
  local state = toolbelt and toolbelt.GetState and toolbelt.GetState()
  if state and state.owned and state.owned.auction then
    toolbelt.OpenAuctionHouse()
  else
    BE.Print(format("\"%s\" is searched as soon as you open the auction house.", name))
  end
end
S.Search = search

-- ---------------------------------------------------------------- page --

local function addPriceLines(item)
  local price, missing = priceOf(item.name), item.need - item.have
  GameTooltip:AddLine("Auction house:", 1, 0.82, 0)
  if not price then
    GameTooltip:AddLine("No price yet, search it once.", 0.7, 0.7, 0.7)
  elseif price[1] == 0 then
    GameTooltip:AddDoubleLine("Nothing for sale", age(price[2]), 1, 1, 1, 0.7, 0.7, 0.7)
  else
    GameTooltip:AddDoubleLine(coins(price[1]) .. " each", age(price[2]), 1, 1, 1, 0.7, 0.7, 0.7)
    if missing > 1 then
      GameTooltip:AddLine(format("%s for the %d you miss", coins(price[1] * missing), missing), 1, 1, 1)
    end
    if not price[3] then
      GameTooltip:AddLine("Not every page was looked at: there may be a cheaper one.", 0.7, 0.7, 0.7, true)
    end
  end
  if item.recipe and item.craftCost then
    GameTooltip:AddLine(format("%s for the materials of those %d", coins(item.craftCost), missing), 1, 1, 1)
  elseif item.recipe then
    GameTooltip:AddLine("Search each of its materials once to compare the cost.", 0.7, 0.7, 0.7, true)
  end
end

local function createRow(row)
  UI.ItemRow(row)
  row:SetScript("OnClick", function(self)
    local item = self.item
    if not item or item.header or not item.name then return end
    if item.id and IsModifiedClick("CHATLINK") then
      local _, link = GetItemInfo(item.id)
      if link and ChatEdit_InsertLink(link) then return end
    end
    PlaySound("igMainMenuOptionCheckBoxOn")
    search(item.name, "quests")
  end)
  row:SetScript("OnEnter", function(self)
    local item = self.item
    if not item or item.header then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    if item.id then
      GameTooltip:SetHyperlink("item:" .. item.id)
    else
      GameTooltip:SetText(item.name or "?", 1, 0.82, 0)
    end
    GameTooltip:AddLine(" ")
    if item.recipe then
      GameTooltip:AddLine(item.recipe.skill .. ", for each craft:", 1, 0.82, 0)
      for _, reagent in ipairs(item.recipe.reagents) do
        GameTooltip:AddLine(format("%dx %s", reagent[2], BE.ItemName(reagent[1]) or "..."), 1, 1, 1)
      end
    end
    GameTooltip:AddLine("Needed for:", 1, 0.82, 0)
    for _, use in ipairs(item.uses) do GameTooltip:AddLine(use, 1, 1, 1) end
    if item.id then
      local bags, all = GetItemCount(item.id) or 0, GetItemCount(item.id, true) or 0
      GameTooltip:AddLine(format("You have %d in your bags and %d in the bank.", bags, all - bags), 0.7, 0.7, 0.7, true)
      if VENDOR[item.id] then GameTooltip:AddLine("Sold by trade vendors.", 0.4, 0.65, 1) end
    end
    addPriceLines(item)
    GameTooltip:AddLine("Click: search the auction house", 0.1, 1, 0.1)
    GameTooltip:Show()
  end)
  row:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

local function updateRow(row, item)
  if UI.FillItemRow(row, item) then return end
  row.price:SetText(priceText(priceOf(item.name)))
  row.icon:SetTexture(item.id and GetItemIcon(item.id) or "Interface\\Icons\\INV_Misc_QuestionMark")
  row.count:SetText(format("|cff%s%d|r / %d", lacks(item) and "ff6060" or "40ff40", item.have, item.need))
  row.name:SetText(item.name or "|cff909090loading ...|r")
end

local SOURCES = {
  { "log", "my quest log" },
  { "custom", "quest log + Custom List" },
  { "all", "quest log + all craft contracts" },
}

local views = {}

-- Brings every page that is on screen up to date.
function S.Refresh()
  for i = 1, #views do views[i]() end
end

local function change(key, value)
  cfg[key] = value
  if S.UsesBoard() then BE.Board.Refresh(60) end
  S.Refresh()
end

function S.BuildPage(parent, top)
  local page = UI.Page(parent, top)
  local timer = "summary." .. parent:GetName()
  local tries = 0

  page:Add(UI.Cycle(page, "Quests: ", 300, SOURCES,
    function() return cfg.source end,
    function(value) change("source", value) end,
    "Which quests are added up. The contracts of the Hero's Call Board can be included before you accept them, to shop ahead."), 0, 0)
  local function check(key, label, x, y, tip)
    page:Add(UI.Check(page, label,
      function() return cfg[key] end,
      function(value) change(key, value) end, tip), x, y)
  end
  check("mats", "Show mats", 0, -25, "The materials for everything you still have to craft.")
  check("finished", "Show finished items", 112, -25, "What the quests want handed in: crafted items and all others.")
  check("limit", "Up to the daily limit, e.g. 2x 10", 0, -47,
    "Counts every contract as often as you can still turn it in today, a weekly one this week. Off: every contract counts once.")
  local status = UI.Text(page, "GameFontHighlightSmall")
  status:SetPoint("TOPLEFT", 4, -74)
  status:SetPoint("TOPRIGHT", -4, -74)
  status:SetHeight(12)
  local list = UI.List(page, 34, createRow, updateRow)
  list:SetPoint("TOPLEFT", 0, -91)
  list:SetPoint("BOTTOMRIGHT", 0, 0)

  local function refreshShown()
    if page:IsVisible() then page:Refresh() end
  end
  views[#views + 1] = refreshShown

  function page:Refresh()
    self:Sync()
    local rows, summary, loading = collect()
    list:SetData(rows, true, (cfg.mats or cfg.finished) and "These quests ask for no items you still need."
      or "Check \"Show mats\" or \"Show finished items\".")
    status:SetText(summary)
    if loading and tries < NAME_TRIES then
      tries = tries + 1
      BE.After(timer .. ".names", 1, refreshShown)
    end
  end

  -- collapsed areas of the quest log are open while the page is on screen
  local function onChange() BE.Once(timer, 0.3, refreshShown) end
  local open = false
  page:SetScript("OnShow", function(self)
    if open then return end
    open, tries = true, 0
    Q.Open()
    BE.On("QUEST_LOG_UPDATE", onChange)
    BE.On("BAG_UPDATE", onChange)
    if S.UsesBoard() then BE.Board.Refresh(60) end
    self:Refresh()
  end)
  page:SetScript("OnHide", function()
    if not open then return end
    open = false
    BE.Off("QUEST_LOG_UPDATE", onChange)
    BE.Off("BAG_UPDATE", onChange)
    BE.Cancel(timer)
    BE.Cancel(timer .. ".names")
    Q.Close()
  end)
  return page
end

-- -------------------------------------------- beside the auction house --

local TABS = {
  { "quests", "Quest Summary", function() return S.BuildPage(pane, 36) end },
  { "affixes", "Affixes", function() return BE.Affixes.BuildPage(pane, 36) end },
  { "echoes", "Echo Build", function() return BE.Echoes.BuildPage(pane, 36) end },
}

local function buildPane()
  pane = CreateFrame("Frame", "BetterEbonAuctionPane", AuctionFrame)
  pane:Hide()
  pane:SetSize(330, 424)
  pane:SetPoint("TOPLEFT", AuctionFrame, "TOPRIGHT", 4, -12)
  pane:SetClampedToScreen(true)
  pane:EnableMouse(true)
  UI.Skin(pane)
  UI.Version(pane)

  local pages, tabs = {}, {}
  for i, info in ipairs(TABS) do
    tabs[i] = UI.Button(pane, info[2], 90, function() pane:Select(info[1]) end)
    tabs[i]:SetPoint("TOPLEFT", 12 + (i - 1) * 94, -9)
  end
  function pane:Select(tab)
    cfg.tab = tab
    for i, info in ipairs(TABS) do
      local open = info[1] == tab
      tabs[i]:SetSelected(open)
      if open and not pages[i] then pages[i] = info[3]() end
      if pages[i] then UI.Show(pages[i], open) end
    end
  end

  local function setShown(shown)
    cfg.auction = shown
    UI.Show(pane, shown)
  end
  local close = CreateFrame("Button", nil, pane, "UIPanelCloseButton")
  close:SetPoint("TOPRIGHT", 2, 2)
  close:SetScript("OnClick", function() setShown(false) end)

  local button = CreateFrame("Button", nil, AuctionFrame, "UIPanelButtonTemplate")
  button:SetSize(116, 20)
  button:SetPoint("RIGHT", AuctionFrameCloseButton, "LEFT", 2, 0)
  button:SetFrameLevel(AuctionFrame:GetFrameLevel() + 3)
  button:SetText("BetterEbon")
  button:SetScript("OnClick", function()
    PlaySound("igMainMenuOptionCheckBoxOn")
    setShown(not pane:IsShown())
  end)
end

-- a moment after the event: the game loads and opens its window in the same event
BE.On("AUCTION_HOUSE_SHOW", function()
  BE.After("summary.auction", 0.1, function()
    if not (AuctionFrame and AuctionFrame:IsVisible()) then return end
    if not pane then buildPane() end
    pane:Select(cfg.tab)
    UI.Show(pane, cfg.auction)
    local name = waiting
    waiting = nil
    if name and GetTime() - waitingSince < SEARCH_KEPT then search(name, cfg.tab) end
  end)
end)
