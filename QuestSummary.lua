-- BetterEbon - Quest Summary: every item the quests and the wishlist of CraftList.lua ask for, broken down into
-- materials.
--
-- The same page (S.BuildPage) sits in the /be window, in the Hero's Call Board and beside the
-- auction house. A click on an item gets it from where the player is: out of the open bank (BankPull.lua), from the
-- open merchant (Vendor.lua), else it searches the auction house. S.Act() does that for other lists as well.
--
-- What crafted items are made of comes from Recipes.lua, what lies in the banks from Bank.lua, and what the other
-- characters have from Characters.lua. The page
-- reads the quest log and the bags when it opens and when one of them changes; nothing runs while it is
-- closed.
--
-- Prices are taken from the auction list on screen, whoever searched for it: the lowest buyout for
-- one piece. Nothing is searched here for the sake of a price, that is what the scan of Auction.lua is for.
-- Affixes.lua, EchoBuild.lua, AuctionBuy.lua and AuctionSell.lua share the prices, the search and the place beside
-- the auction house. There, a click on something that is missing searches it, and the page "Buy" goes on with it once the
-- player opens that.
--
-- A material that is crafted itself is broken down as well, step by step, see isMade(). A right click says otherwise.

local _, BE = ...
local UI, Q = BE.UI, BE.Quests
local S = {}
BE.Summary = S

local ipairs, pairs, tonumber, type = ipairs, pairs, tonumber, type
local time, GetTime = time, GetTime
local lower, match, gmatch, find, format = string.lower, string.match, string.gmatch, string.find, string.format
local max, min, ceil, floor = math.max, math.min, math.ceil, math.floor
local concat, sort, tremove, tinsert = table.concat, table.sort, table.remove, table.insert
local GetItemCount, GetItemIcon = GetItemCount, GetItemIcon

local NAME_TRIES = 5        -- refreshes while item names are still on their way from the server
local SEARCH_KEPT = 300     -- seconds a click waits for the auction house to open
local PAGE_SIZE = 50        -- auctions in one answer; more is a full scan by another addon
local SCAN_KEPT = 300       -- seconds in which further pages count as the same search
local PRICE_DAYS = 30       -- older prices are thrown away at login
local PRICE_KEPT = 3600     -- seconds a lower price outlives a search that did not see every auction
local AMOUNT_KEPT = 86400   -- seconds after which nobody knows any more how many are for sale

local cfg                   -- our settings, set at login

-- -------------------------------------------------------------- prices --

local prices                -- this realm's: lower case name -> { copper each (0 = none), time, all seen, last price
                            --   if there is none, amount = how many others sell, once all of them were seen }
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

-- How many of it are for sale, as of the last look at every auction; nil while that is not known.
local function forSale(name)
  local price = priceOf(name)
  if not price or time() - price[2] > AMOUNT_KEPT then return nil end
  return price[1] == 0 and 0 or price.amount
end

-- In the color for what there is too little of.
local function marked(text)
  local color = BE.Color("short")
  return format("|cff%02x%02x%02x%s|r", color[1] * 255, color[2] * 255, color[3] * 255, text)
end

-- How many are for sale if that is less than the missing ones, else nil. Those we have bought and not taken out of the
-- mail yet are not missing any more.
local function tooFew(name, missing)
  local sold = forSale(name)
  return sold and sold < missing - BE.Buy.Mailed(name) and sold or nil
end

-- The price for a row. few: what tooFew() says about it.
local function offerText(name, few)
  local price = priceOf(name)
  if not few then return priceText(price) end
  if few == 0 then return format("%s  |cff909090%s|r", marked("none"), age(price[2])) end
  return marked("only " .. few) .. "  " .. priceText(price)
end
S.TooFew, S.OfferText = tooFew, offerText

-- Copper for one piece, nil while unknown or when nobody sells it.
local function unitPrice(name)
  local price = priceOf(name)
  return price and price[1] > 0 and price[1] or nil
end

-- The same for an item, wherever it is sold.
local function eachOf(id, name) return BE.Vendor.Price(id) or unitPrice(name) end
S.Each = eachOf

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
S.IsWanted = isWanted

-- each = nil: nobody sells it. all: every auction of it was seen; else it may be cheaper on another page. amount: how
-- many are for sale, if that is known.
local function store(key, each, now, all, amount)
  local old = prices[key]
  if each then BE.Trade.Price(key, each, all) end
  if not each then
    prices[key] = { 0, now, true, old and (old[1] > 0 and old[1] or old[4]) or nil }
  elseif all or not old or old[1] == 0 or each <= old[1] or now - old[2] > PRICE_KEPT then
    if not all and old and now - old[2] <= PRICE_KEPT then amount = old.amount end
    prices[key] = { ceil(each), now, all and true or false, amount = amount }
  end
end

-- What a scan of the whole auction house has seen, by key: the prices, and how many. all: it has come to its end.
function S.StoreScan(lowest, amounts, all)
  local now = time()
  for key, each in pairs(lowest) do
    if not find(key, "^affix:") then store(key, each, now, all, all and (amounts[key] or 0) or nil) end
  end
  for key in pairs(all and wanted or {}) do
    if not lowest[key] then store(key, nil, now, true) end
  end
  BE.Affixes.StorePrices(prices, lowest, nil, all)
  BE.Once("summary.prices", 0.1, showPrices)
end

-- A page of auctions arrived: remember the lowest buyout for one piece of what our list needs, of
-- the item that was searched by its full name, and of every affix. Of the items also how many there are.
local function readAuctions()
  if not prices or not query or BE.Market.ReadsAll() then return end
  local count, total = GetNumAuctionItems("list")
  if count > PAGE_SIZE then return end
  if not scan or scan.text ~= query.text or scan.total ~= total or GetTime() - scan.at > SCAN_KEPT then
    scan = { text = query.text, total = total, at = GetTime(), pages = {} }
  end
  local page, me = { count = count, lowest = {}, amounts = {}, loaded = true }, UnitName("player")
  for i = 1, count do
    local name, _, amount, _, _, _, _, _, buyout, _, _, owner = GetAuctionItemInfo("list", i)
    if not name or name == "" then
      page.loaded = false
    elseif (buyout or 0) > 0 and (amount or 0) > 0 then
      local link = GetAuctionItemLink("list", i)
      local affix = BE.Affixes.Key(link)
      BE.Trade.Seen(lower(name), name, link)
      keepLowest(page.lowest, lower(name), buyout / amount)
      if owner ~= me then page.amounts[lower(name)] = (page.amounts[lower(name)] or 0) + amount end
      if affix then keepLowest(page.lowest, affix, buyout / amount) end
    end
  end
  scan.pages[query.page] = page

  local seen, loaded, lowest, amounts = 0, true, {}, {}
  for _, part in pairs(scan.pages) do
    seen, loaded = seen + part.count, loaded and part.loaded
    for key, each in pairs(part.lowest) do keepLowest(lowest, key, each) end
    for key, amount in pairs(part.amounts) do amounts[key] = (amounts[key] or 0) + amount end
  end
  local all, now = seen >= total, time()
  local whole = all and loaded and not query.filtered
  for key, each in pairs(lowest) do
    if key == scan.text or isWanted(key) then store(key, each, now, all, whole and (amounts[key] or 0) or nil) end
  end
  if whole and not lowest[scan.text]
    and (isWanted(scan.text) or prices[scan.text] or BE.Market.Asks(scan.text)) then
    store(scan.text, nil, now, true)
  end
  BE.Affixes.StorePrices(prices, lowest, scan.text, whole)
  BE.Once("summary.prices", 0.1, showPrices)
end
S.ReadPage = readAuctions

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
S.Recipe = recipeOf

local SMALL_SHARD = 22448   -- becomes a large one, and that small ones again: the only circle there is, it ends here
local keys                  -- [item id] = the key of its recipe in Recipes.lua, made at the first use

-- How a material is made, nil if nobody crafts it.
local function recipeFor(id)
  if not keys then
    keys = {}
    for key, data in pairs(BE.Recipes) do
      local item = type(data) == "table" and data.id or tonumber(match(data, "^%d+"))
      if not keys[item] or #key < #keys[item] then keys[item] = key end     -- "bolt ...", not "bolt ... x10"
    end
  end
  return id ~= SMALL_SHARD and keys[id] and recipeOf(keys[id]) or nil
end

-- They can be made from a lower kind, but hardly anybody does: leather, Arcane Dust, Large Prismatic Shards.
local GATHERED = {}
for id in gmatch("2318 2319 4234 4304 8170 21887 33568 22445 22449", "%d+") do GATHERED[tonumber(id)] = true end

-- Whether an item is crafted and not bought. What the player has said with a right click counts. Else what a quest wants
-- is crafted, and a material for it as well if that takes the same profession, or another one the character has.
-- skill: the profession a material is for; nil for what a quest wants.
local function isMade(id, recipe, skill)
  if not recipe then return false end
  local choice = cfg.make[id]
  if not skill then return choice ~= false end
  if not cfg.chains then return false end
  if choice ~= nil then return choice end
  return not GATHERED[id] and not BE.Vendor.Sells(id) and (recipe.skill == skill or BE.Craft.Has(recipe.skill))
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

-- Every item asked for, added up over the quests, and over the wishlist if wishes is set, or only over that if it is
-- "only": { name, id, recipe, need, have, uses }.
local function wantedItems(wishes)
  local items, byName, source = {}, {}, wishes == "only" and "none" or cfg.source
  local function want(name, need, have, title, times, wish)
    local key = lower(name)
    local item = byName[key]
    if not item then
      local recipe = wish or recipeOf(key)
      item = { name = name, id = recipe and recipe.id, recipe = recipe, need = 0, have = 0, uses = {} }
      byName[key] = item
      items[#items + 1] = item
    elseif wish and not item.recipe then      -- a quest wants it, but only the wishlist knows how it is made
      item.recipe, item.id = wish, item.id or wish.id
    end
    item.need = item.need + need * times
    item.have = max(item.have, have)
    item.uses[#item.uses + 1] = times > 1 and format("%s (%dx %d)", title, times, need)
      or format("%s (%d)", title, need)
  end

  for _, quest in ipairs(source ~= "none" and Q.Read() or {}) do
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
  if source == "custom" or source == "all" then
    local custom = BE.db.board.custom
    for _, quest in ipairs(BE.Board.Quests() or {}) do
      if quest.state == 0 and (source == "all" or custom[quest.questId]) then
        local need, name = match(quest.objectives or "", "^Bring (%d+) (.+) to the Call Board")
        if name then want(name, tonumber(need), 0, quest.title, turnIns(quest)) end
      end
    end
  end

  -- an entry of the wishlist has all that a recipe has; once the finished items are there, nothing is missing
  for _, wish in ipairs(wishes and BE.Craft.Wishes() or {}) do
    want(wish.id and BE.ItemName(wish.id) or wish.name, wish.count * wish.makes, 0, "Your wishlist", 1, wish)
  end
  return items
end

-- Where an item is: item.bags, item.stored and item.where (how many lie in the banks, and in which), and
-- item.have for all of them. The quest log counts only the bags. others: with item.far, how many the other characters
-- have, and item.holders, who; not for what a merchant sells, that is quicker to buy.
local function locate(item, others)
  item.bags = max(item.have, GetItemCount(item.id or item.name) or 0)
  item.stored, item.where = BE.Bank.Stored(item.id, item.name)
  item.have, item.far = item.bags + item.stored, 0
  if others and not BE.Vendor.Sells(item.id) then
    item.far, item.holders = BE.Chars.Elsewhere(item.id, item.name)
    item.have = item.have + item.far
  end
end

-- What has to be taken out of a bank, because the bags hold too few of it, and what of the rest another character has:
-- rows of their own, with row.fetch or row.ask = how many.
local function toFetch(items)
  local rows, byKey, ids = {}, {}, {}
  for _, item in ipairs(items) do
    if item.id and item.name then ids[lower(item.name)] = item.id end
  end
  for _, item in ipairs(items) do
    local key = item.id or ids[lower(item.name)] or lower(item.name)
    local row = byKey[key]
    if row then                 -- a quest wants it as it is, and another one as a material
      row.need = row.need + item.need
      for _, use in ipairs(item.uses) do row.uses[#row.uses + 1] = use end
    elseif item.stored > 0 or item.far > 0 then
      row = { id = item.id, name = item.name, recipe = item.recipe, need = item.need, have = item.bags,
        bags = item.bags, stored = item.stored, where = item.where, note = item.where, far = item.far,
        holders = item.holders, uses = {} }
      for i, use in ipairs(item.uses) do row.uses[i] = use end
      byKey[key] = row
      rows[#rows + 1] = row
    end
  end
  local fetch, ask = {}, {}
  for _, row in ipairs(rows) do
    local lack = row.need - row.bags
    local far = min(lack - row.stored, row.far)
    if min(lack, row.stored) > 0 then
      row.fetch = min(lack, row.stored)
      fetch[#fetch + 1] = row
    end
    if far > 0 then
      ask[#ask + 1] = { id = row.id, name = row.name, recipe = row.recipe, need = row.need, have = row.bags + row.stored,
        bags = row.bags, stored = row.stored, where = row.where, note = BE.Chars.Where(row.holders),
        holders = row.holders, uses = row.uses, ask = far }
    end
  end
  return fetch, ask
end

local makeCost

-- Copper for one piece of a material: what it is made of if it is crafted, else its price. nil while unknown.
local function materialCost(id, skill)
  local recipe = recipeFor(id)
  local cost = isMade(id, recipe, skill) and makeCost(recipe)
  return cost and cost / recipe.makes or eachOf(id, BE.ItemName(id))
end

-- What the materials for one craft cost; nil while one of them has no price. Vendor goods without one are left out: they
-- cost next to nothing.
function makeCost(recipe)
  local total = 0
  for _, reagent in ipairs(recipe.reagents) do
    local each = materialCost(reagent[1], recipe.skill)
    if each then
      total = total + reagent[2] * each
    elseif not BE.Vendor.Sells(reagent[1]) then
      return nil
    end
  end
  return total
end

-- Sets what the missing ones cost bought and crafted, and returns what is cheaper, "buy" or "craft"; nil while unknown.
local function compare(item, missing)
  local each, cost = unitPrice(item.name), makeCost(item.recipe)
  item.buyCost = each and each * missing
  item.craftCost = cost and cost > 0 and ceil(missing / item.recipe.makes) * cost or nil
  if not item.buyCost or not item.craftCost then return nil end
  return item.craftCost < item.buyCost and "craft" or "buy"
end

-- The line below its name: what it is for, and before that what the player should know about it.
local function noteOf(item, missing)
  local note = concat(item.uses, ", ")
  if item.mat then note = "for " .. note end
  if item.made then note = item.recipe.skill .. ":  " .. note end
  local better = item.canSwitch and missing > 0 and compare(item, missing)
  if better and (item.made or better == "craft") then note = format("|cff40ff40cheaper to %s|r  %s", better, note) end
  if item.made and item.short then note = marked("too few " .. item.short) .. "  " .. note end
  return note
end

-- Everything the quests need, as lists: craft = what they want crafted, steps = the materials that are crafted, too,
-- mats = those to buy or gather, other = other items, fetch = what of all that has to be taken out of a bank, ask = what
-- another character has to send. order = all but the last two, each before what it is made of. loading = names are still
-- on their way.
-- An item has: made = it is crafted; mat = it is a material; both = a quest wants it, and it is a material as well;
-- canSwitch = the player can say whether it is crafted; few = how many are for sale, if that is not enough; short = the
-- name of what there is too little of, itself or something it is made of.
-- wishes: with the wishlist, "only" = nothing else; others: what other characters have counts as well.
local function breakDown(wishes, others)
  local craft, steps, mats, other, order, byId = {}, {}, {}, {}, {}, {}
  local quests, stored = wantedItems(wishes), {}
  local loading = false

  -- finds what an item is made of, and that in turn, and puts it before all of them
  local function visit(item)
    item.seen = true
    for _, reagent in ipairs(item.made and item.recipe.reagents or {}) do
      local id = reagent[1]
      local mat = byId[id]
      if not mat then
        mat = { id = id, name = BE.ItemName(id), mat = true, need = 0, have = 0, uses = {} }
        mat.recipe = recipeFor(id)
        mat.made = mat.name ~= nil and isMade(id, mat.recipe, item.recipe.skill)      -- without a name it is loading
        mat.canSwitch = mat.recipe and cfg.chains
        byId[id] = mat
      end
      if not mat.seen then visit(mat) end
    end
    tinsert(order, 1, item)
  end

  for _, item in ipairs(quests) do
    item.id = item.id or BE.Bank.IdOf(item.name) or others and BE.Chars.IdOf(item.name) or nil
    item.made = isMade(item.id, item.recipe)
    item.canSwitch = item.recipe and item.id
    if item.made and item.id and cfg.chains then byId[item.id] = item end
  end
  for i = #quests, 1, -1 do
    if not quests[i].seen then visit(quests[i]) end
  end

  -- by now everything that needs an item comes before it, so its number is complete when it is its turn
  for _, item in ipairs(order) do
    item.done = true
    if item.need > 0 then
      locate(item, others)
      local missing = item.need - item.have
      if not item.name then loading = true end
      local part
      if item.mat or item.both and not cfg.finished then
        part = item.made and steps or mats
      elseif missing > 0 then
        part = item.made and craft or other
      end
      if part then part[#part + 1] = item end
      if missing > 0 and item.made then
        local crafts = ceil(missing / item.recipe.makes)
        for _, reagent in ipairs(item.recipe.reagents) do
          local mat = byId[reagent[1]]
          if not mat.done then                -- else two wishes are made of each other, and the circle ends here
            mat.need, mat.both = mat.need + crafts * reagent[2], not mat.mat
            mat.uses[#mat.uses + 1] = format("%s x%d", item.name, missing)
          end
        end
      end
    end
  end

  -- an item a quest wants as it is, and another quest as a material: one row
  for i = cfg.mats and #other or 0, 1, -1 do
    for _, mat in ipairs(mats) do
      if mat.name and lower(mat.name) == lower(other[i].name) then
        mat.need = mat.need + other[i].need
        for _, use in ipairs(other[i].uses) do mat.uses[#mat.uses + 1] = use end
        other[i].merged = true
        tremove(other, i)
        break
      end
    end
  end

  -- the other way round, from the materials to what is made of them
  for i = #order, 1, -1 do
    local item = order[i]
    local missing = item.need - item.have
    if missing > 0 and item.made then
      for _, reagent in ipairs(item.recipe.reagents) do item.short = item.short or byId[reagent[1]].short end
    elseif missing > 0 and not BE.Vendor.Sells(item.id) then
      item.few = tooFew(item.name, missing)
      if item.few == 0 and not item.mat then item.few = nil end      -- most of these nobody can sell
      item.short = item.few and item.name
    end
    if item.need > 0 then item.note = noteOf(item, missing) end
  end

  for _, item in ipairs(quests) do
    if (cfg.finished or cfg.mats and item.both) and not item.merged then stored[#stored + 1] = item end
  end
  for _, part in ipairs(cfg.mats and { steps, mats } or {}) do
    for _, mat in ipairs(part) do
      if mat.mat then stored[#stored + 1] = mat end
    end
  end
  local fetch, ask = toFetch(stored)
  return { craft = craft, steps = steps, mats = mats, other = other, fetch = fetch, ask = ask, order = order,
    loading = loading }
end

-- What has to be crafted for the quests, or for the wishlist if wishes is "only", without what lies in the bags and
-- banks: item.recipe, item.need - item.have, item.uses, item.mat = it is a material. Each comes before those it is made
-- of. Then whether names are still loading.
-- For this and the next two, the quest log has to be open, see QuestLog.lua.
function S.ToCraft(wishes)
  local list, items = breakDown(wishes), {}
  for _, item in ipairs(list.order) do
    if item.made and lacks(item) then items[#items + 1] = item end
  end
  return items, list.loading
end

-- The rows below "Take out of the bank"; row.fetch = how many.
function S.ToFetch() return breakDown(cfg.wishes).fetch end

-- Materials and other items that neither the bags nor the banks have: item.need - item.have, item.uses.
-- others: what the other characters have counts as well.
function S.ToBuy(others)
  local list = breakDown(cfg.wishes, others)
  local items, byKey = {}, {}
  for _, part in ipairs({ list.mats, list.other }) do
    for _, item in ipairs(part) do
      local key = item.id or item.name and lower(item.name)
      local known = key and byKey[key]
      if known then
        known.need = known.need + item.need
        for _, use in ipairs(item.uses) do known.uses[#known.uses + 1] = use end
      elseif key then
        byKey[key] = item
        items[#items + 1] = item
      end
    end
  end
  for i = #items, 1, -1 do
    if not lacks(items[i]) then tremove(items, i) end
  end
  return items
end

-- What of all that has to come from the auction house: { name, buy = how many }. crafted: also what is to be crafted, to
-- buy it finished. The quest log does not have to be open for this one.
function S.Missing(crafted)
  Q.Open()
  local items, list = S.ToBuy(cfg.others), {}
  for _, item in ipairs(crafted and breakDown(cfg.wishes, cfg.others).order or {}) do
    if item.made and lacks(item) then items[#items + 1] = item end
  end
  Q.Close()
  for _, item in ipairs(items) do
    if item.name and not BE.Vendor.Sells(item.id) then
      list[#list + 1] = { name = item.name, buy = item.need - item.have }
    end
  end
  sort(list, function(a, b) return a.name < b.name end)
  return list
end

-- Rows for the list, a line that sums them up, and whether names are still loading.
local function collect()
  local list = breakDown(cfg.wishes, cfg.others)
  local vendor, auction = {}, {}
  for _, mat in ipairs(list.mats) do
    local part = BE.Vendor.Sells(mat.id) and vendor or auction
    part[#part + 1] = mat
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
    local header, few = { header = title }, 0
    rows[#rows + 1] = header
    for _, item in ipairs(items) do
      rows[#rows + 1] = item
      if item.few then few = few + 1 end
      item.take, item.buy = item.fetch or 0, (item.fetch or item.ask) and 0 or max(0, item.need - item.have)
      if counted and lacks(item) then
        local each = eachOf(item.id, item.name)
        missing = missing + 1
        if each then priced, cost = priced + 1, cost + each * (item.need - item.have) end
      end
    end
    header.note = few > 0 and marked(format("%d of them: too few for sale", few)) or note
  end
  section(true, "Take out of the bank", "you have these, but not in your bags", list.fetch)
  section(true, "On your other characters", "send them, or put them in the Warband Bank there", list.ask)
  section(cfg.mats, "From a vendor", "a list of these comes up at the merchant who sells them", vendor, true)
  section(cfg.mats, "Materials", "to buy or gather, for everything you still have to craft", auction, true)
  -- the materials and what is made of them are not added together
  section(cfg.mats, "Craft on the way", "materials you make yourself, right click to buy them", list.steps)
  section(cfg.finished, "To craft", "what the quests want finished - or buy it ready made", list.craft, not cfg.mats)
  section(cfg.finished, "Other quest items", "wanted as they are; many of them only drop", list.other, not cfg.mats)

  local summary = #rows > 0 and "Click an item to get it, point at it to see how." or ""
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
  return rows, summary, list.loading
end

-- ------------------------------------------------------- auction house --

local pane, dock                -- our list beside the auction house, and our icon in its window
local waiting                   -- what was clicked before the auction house was open: { name, count, since }, or
                                --   { scan = true, since }

-- The client limits how often it may ask: wait for the next free moment.
local function send(name)
  if not AuctionFrameBrowse:IsVisible() or BrowseName:GetText() ~= name then return end
  if CanSendAuctionQuery("list") then
    AuctionFrameBrowse_Search()
  else
    BE.After("summary.search", 0.2, function() send(name) end)
  end
end

-- What opens the bank or the auction house from the server's Toolbelt, nil if the character does not have it.
local function toolbelt(owned, opener)
  local service = ProjectEbonhold.ToolbeltService
  local state = service and service.GetState and service.GetState()
  return state and state.owned and state.owned[owned] and service[opener] or nil
end

-- For a click while the auction house is closed: opens it, or waits until the player does. what: see waiting; text: what
-- happens then.
local function later(what, text)
  what.since = GetTime()
  waiting = what
  local open = toolbelt("auction", "OpenAuctionHouse")
  if open then open() else BE.Print(text .. " as soon as you open the auction house.") end
end

-- Whether the page "Buy" is on the screen.
local function isBuying() return pane ~= nil and pane:IsVisible() and cfg.tab == "buy" end

-- tab: the page of our list beside the auction house that belongs to the search. count: so many are missing. The page
-- "Buy" is told about that, but never comes up by itself.
local function search(name, tab, count)
  if count and isBuying() then tab = "buy" end
  cfg.tab = tab
  if AuctionFrame and AuctionFrame:IsVisible() then
    -- the same list is beside the auction house: do not cover the results with the big window
    if pane then
      pane:Select(tab)
      if pane:IsVisible() and BetterEbonWindow then BetterEbonWindow:Hide() end
      if tab == "buy" then return BE.Buy.Start(name, count) end
      if count then BE.Buy.Suggest(name, count) end
    end
    if not AuctionFrameBrowse:IsVisible() then AuctionFrameTab_OnClick(AuctionFrameTab1) end
    AuctionFrameBrowse_Reset(BrowseResetButton)
    BrowseName:SetText(name)
    AuctionFrameBrowse.page = 0
    FauxScrollFrame_SetOffset(BrowseScrollFrame, 0)
    return send(name)
  end
  later({ name = name, count = count }, format("\"%s\" is searched", name))
end
S.Search = search

local SAID = 6                  -- items the chat names, at most

-- What a scan has shown to be too little for the quests.
local function sayTooFew()
  local names, more = {}, 0
  Q.Open()
  local list = breakDown(cfg.wishes, cfg.others)
  Q.Close()
  for _, item in ipairs(list.order) do
    if item.few and not item.merged then
      if #names < SAID then
        names[#names + 1] = format("%s (%d of %d)", item.name, item.few, item.need - item.have)
      else
        more = more + 1
      end
    end
  end
  if #names == 0 then return BE.Print("There is enough for sale of all materials you still have to buy.") end
  BE.Print(format("%s %s%s.", marked("Too few for sale:"), concat(names, ", "),
    more > 0 and ", and " .. more .. " more" or ""))
end

-- Looks up everything the quests still need, finished or as materials. Then the lists mark what there is too little of.
function S.ScanQuests()
  if not BE.Market.IsOpen() then
    cfg.tab = "quests"
    return later({ scan = true }, "Your quests are scanned")
  end
  local names, known = {}, {}
  for _, item in ipairs(S.Missing(true)) do
    if not known[item.name] then names[#names + 1] = item.name end
    known[item.name] = true
  end
  BE.Market.ScanNames(names, sayTooFew)
end

-- What a click on an item does, wherever it is listed. item: id, name, take = how many of the missing ones lie in the
-- banks, buy = how many have to be bought; ask = how many another character has to send, then only that counts.
local function plan(item)
  if item.ask then return AuctionFrame and AuctionFrame:IsVisible() and "search" or "holder" end
  if item.take > 0 and BE.Pull.IsOpen() then return "take" end
  if BE.Vendor.Quote(item.id, item.name, item.buy) then return "buy" end
  if AuctionFrame and AuctionFrame:IsVisible() then return "search" end
  if item.take > 0 then return toolbelt("bank", "OpenBank") and "open" or "bank" end
  if item.buy > 0 and BE.Vendor.Sells(item.id) then return "vendor" end
  return "search"
end

local HINTS = {
  open = "Click: open your bank",
  bank = "Open your bank, then a click here takes it out",
  vendor = "Open a merchant who sells it, then a click here buys it",
  search = "Click: search the auction house",
  holder = "Click: show the character who has most of it",
}

-- How many of an item a click looks for in the auction house, nil if none are missing.
local function lacking(item)
  local count = item.buy > 0 and item.buy or item.ask or 0
  return count > 0 and count or nil
end

-- The same in words, for the tooltip.
function S.ActText(item)
  local what = plan(item)
  if what == "search" and isBuying() and lacking(item) then
    return format("Click: look for %d of them in the auction house", lacking(item))
  end
  if what == "take" then return format("Click: take %d out of the bank", item.take) end
  if what == "buy" then
    local pieces, cost = BE.Vendor.Quote(item.id, item.name, item.buy)
    return format("Click: buy %d for %s", pieces, coins(cost))
  end
  return HINTS[what]
end

function S.Act(item)
  local what = plan(item)
  if what == "take" then
    BE.Pull.Take(item)
  elseif what == "buy" then
    BE.Vendor.Buy(item.id, item.name, item.buy)
  elseif what == "open" then
    toolbelt("bank", "OpenBank")()
  elseif what == "holder" then
    BE.CharactersPage.Show(item.holders[1].key, item.id)
  elseif what == "search" then
    if item.name then search(item.name, "quests", lacking(item)) end
  else
    BE.Print(format("%s: %s.", item.name or "This item", HINTS[what]))
  end
end

-- ---------------------------------------------------------------- page --

local function addPriceLines(item)
  local price, missing, sold = priceOf(item.name), item.need - item.have, forSale(item.name)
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
    if sold then
      local text = format("%d for sale", sold)
      GameTooltip:AddLine(item.few and marked(text .. ", that is not enough") or text, 1, 1, 1)
    end
    if not price[3] then
      GameTooltip:AddLine("Not every page was looked at: there may be a cheaper one.", 0.7, 0.7, 0.7, true)
    end
  end
  if item.name then BE.Trade.AddLines(GameTooltip, item.name) end
  if item.made and item.short then
    GameTooltip:AddLine(marked(format("Too few %s for sale to craft it.", item.short)), 1, 1, 1, true)
  end
  if item.craftCost then
    GameTooltip:AddLine(format("%s for the materials of those %d", coins(item.craftCost), missing), 1, 1, 1)
  elseif item.made and missing > 0 then
    GameTooltip:AddLine("Search each of its materials once to compare the cost.", 0.7, 0.7, 0.7, true)
  end
end

-- For a right click: from now on what was bought is crafted, or the other way round. Every list goes by it.
local function switch(item)
  if not item.canSwitch then return end
  PlaySound("igMainMenuOptionCheckBoxOn")
  GameTooltip:Hide()          -- another item may be in this row now
  cfg.make[item.id] = not item.made
  S.Refresh()
end

local function createRow(row)
  UI.ItemRow(row)
  row.mark = row:CreateTexture(nil, "ARTWORK")        -- too little of it is for sale
  row.mark:SetPoint("TOPLEFT", 0, -2)
  row.mark:SetPoint("BOTTOMLEFT", 0, 2)
  row.mark:SetWidth(3)
  row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  row:SetScript("OnClick", function(self, mouse)
    local item = self.item
    if not item or item.header or not item.name then return end
    if mouse == "RightButton" then return switch(item) end
    if item.id and IsModifiedClick("CHATLINK") then
      local _, link = GetItemInfo(item.id)
      if link and ChatEdit_InsertLink(link) then return end
    end
    PlaySound("igMainMenuOptionCheckBoxOn")
    S.Act(item)
  end)
  row:SetScript("OnEnter", function(self)
    local item = self.item
    if not item or item.header then return end
    self.priced = not item.fetch and not item.ask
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
    GameTooltip:AddLine(format("You have %d in your bags%s.", item.bags, item.stored > 0 and ", " .. item.where or ""),
      0.7, 0.7, 0.7, true)
    if item.holders and #item.holders > 0 then
      GameTooltip:AddLine("On your other characters:", 1, 0.82, 0)
      BE.Chars.AddHolders(GameTooltip, item.holders)
    end
    if not BE.Bank.Seen() then
      GameTooltip:AddLine("Open your bank once, then the Extended Bank and the Warband Bank count, too.",
        0.7, 0.7, 0.7, true)
    end
    if BE.Vendor.Sells(item.id) then
      local each = BE.Vendor.Price(item.id)
      GameTooltip:AddLine(each and format("Sold by vendors, %s each.", coins(each)) or "Sold by trade vendors.",
        0.4, 0.65, 1)
    end
    if not item.fetch and not item.ask then addPriceLines(item) end
    UI.Hint(S.ActText(item))
    if item.canSwitch then
      UI.Hint(item.made and "Right click: buy it instead of crafting it"
        or "Right click: craft it, and list what it is made of")
    end
    GameTooltip:Show()
  end)
  row:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

local function updateRow(row, item)
  UI.Show(row.mark, item.short)
  if item.short then row.mark:SetTexture(unpack(BE.Color("short"))) end
  if UI.FillItemRow(row, item) then return end
  local each = BE.Vendor.Price(item.id)
  if item.fetch then
    row.price:SetText(format("|cff80d6a0take %d|r", item.fetch))
  elseif item.ask then
    row.price:SetText(format("|cffc8a0ffsend %d|r", item.ask))
  elseif BE.Vendor.Sells(item.id) then
    row.price:SetText((each and item.buy > 0 and coins(each * item.buy) .. "  " or "") .. "|cff60a0ffvendor|r")
  else
    row.price:SetText(offerText(item.name, item.few))
  end
  row.icon:SetTexture(item.id and GetItemIcon(item.id) or item.recipe and item.recipe.icon
    or "Interface\\Icons\\INV_Misc_QuestionMark")
  row.count:SetText(format("|cff%s%d|r / %d", lacks(item) and "ff6060" or "40ff40", item.have, item.need))
  row.name:SetText(item.name or "|cff909090loading ...|r")
end

local SOURCES = {
  { "log", "my quest log" },
  { "custom", "quest log + Custom List", short = "log + custom" },
  { "all", "quest log + all craft contracts", short = "log + contracts" },
}

local views = {}

-- fn runs with every refresh of the pages, for others who show the same.
function S.Watch(fn) views[#views + 1] = fn end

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

  page:Put(UI.Choice(page, "Quests: ", 0, SOURCES,
    function() return cfg.source end,
    function(value) change("source", value) end,
    "Which quests are added up. The contracts of the Hero's Call Board can be included before you accept them, to shop ahead."))
  page:Put(BE.Market.QuestScan(page))
  page:Break()
  local function check(key, label, tip)
    page:Put(UI.Check(page, label,
      function() return cfg[key] end,
      function(value) change(key, value) end, tip))
  end
  check("mats", "Show mats", "The materials for everything you still have to craft.")
  check("finished", "Show finished items", "What the quests want handed in: crafted items and all others.")
  check("limit", "Up to the daily limit",
    "Counts every contract as often as you can still turn it in today, a weekly one this week, for example 2x 10. Off: every contract counts once.")
  check("wishes", "Wishlist", "Also what the wishlist beside the profession window needs, until you have the finished items.")
  check("others", "Other characters", "Also what your other characters on this realm had in their bags and banks when "
    .. "you last played them, if it can be sent. It counts as if you had it, and a list of its own says who has it.")
  check("chains", "Craft chains", "Materials that are crafted themselves, for example bolts of cloth, are broken down "
    .. "into what they are made of, and listed below \"Craft on the way\". A right click on an item says whether you craft "
    .. "or buy it. Off: only what the recipe itself asks for.")
  local status = page:Status()
  local list = page:Fill(UI.List(page, 34, createRow, updateRow))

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
  { "quests", "Quests", function(top) return S.BuildPage(pane, top) end },
  { "affixes", "Affixes", function(top) return BE.Affixes.BuildPage(pane, top) end },
  { "echoes", "Echoes", function(top) return BE.Echoes.BuildPage(pane, top) end },
  { "buy", "Buy", function(top) return BE.Buy.BuildPage(pane, top) end },
  { "sell", "Sell", function(top) return BE.Sell.BuildPage(pane, top) end },
}

function S.IsEnabled() return cfg.auction end

function S.SetEnabled(on)
  cfg.auction = on and true or false
  if not pane then return end
  UI.Show(pane, cfg.auction)
  dock:SetSelected(cfg.auction)
end

local function buildPane()
  pane = CreateFrame("Frame", "BetterEbonAuctionPane", AuctionFrame)
  pane:Hide()
  pane:SetSize(330, 428)
  pane.inner = 330 - 2 * UI.PAD
  pane:SetPoint("TOPLEFT", AuctionFrame, "TOPRIGHT", 4, -12)
  pane:SetClampedToScreen(true)
  pane:EnableMouse(true)
  UI.Skin(pane)
  UI.Head(pane, "BetterEbon", function() S.SetEnabled(false) end,
    "Turns the list off. Our icon beside the cross of the auction house brings it back.")
  UI.Version(pane).short = true               -- it shares the line with the scan
  UI.PaintVersions()
  BE.Market.BuildScan(pane)

  local pages, labels, tabs = {}, {}, nil
  for i, info in ipairs(TABS) do labels[i] = info[2] end
  function pane:Select(tab)
    cfg.tab = tab
    for i, info in ipairs(TABS) do
      local open = info[1] == tab
      if open then tabs:Select(i) end
      if open and not pages[i] then pages[i] = info[3](UI.TOP + UI.LINE) end
      if pages[i] then UI.Show(pages[i], open) end
    end
  end
  tabs = UI.Tabs(pane, UI.TOP, pane.inner, labels, function(number) pane:Select(TABS[number][1]) end)

  dock = UI.Dock(AuctionFrame, "Shopping at the auction house", "Lists what your quests need, the affixes you miss and "
    .. "the tomes of your echo build. Buys up to a limit, helps to sell, and scans prices.",
    "Click: turn the list on or off", function() S.SetEnabled(not cfg.auction) end)
end

-- a moment after the event: the game loads and opens its window in the same event
BE.On("AUCTION_HOUSE_SHOW", function()
  BE.After("summary.auction", 0.1, function()
    if not (AuctionFrame and AuctionFrame:IsVisible()) then return end
    if not pane then buildPane() end
    pane:Select(cfg.tab)
    S.SetEnabled(cfg.auction)
    local wish = waiting
    waiting = nil
    if not wish or GetTime() - wish.since >= SEARCH_KEPT then return end
    if wish.scan then S.ScanQuests() else search(wish.name, cfg.tab, wish.count) end
  end)
end)

BE.OnColor(function() S.Refresh() end)
