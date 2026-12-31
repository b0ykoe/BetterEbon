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
-- What can be crafted is either bought ready made or crafted, or a part of each: whatever is cheapest and possible with
-- what is for sale, and what the player has already costs nothing. split() decides that, for the materials as well, step
-- by step. A right click says otherwise. Every other list goes by it, so they only name what this way needs.

local _, BE = ...
local UI, Q = BE.UI, BE.Quests
local S = {}
BE.Summary = S

local ipairs, pairs, tonumber, type = ipairs, pairs, tonumber, type
local time, GetTime = time, GetTime
local lower, match, gmatch, find, format = string.lower, string.match, string.gmatch, string.find, string.format
local max, min, ceil, floor = math.max, math.min, math.ceil, math.floor
local concat, sort, tinsert = table.concat, table.sort, table.insert
local GetItemCount, GetItemIcon = GetItemCount, GetItemIcon

local NAME_TRIES = 5        -- refreshes while item names are still on their way from the server
local SEARCH_KEPT = 300     -- seconds a click waits for the auction house to open
local PAGE_SIZE = 50        -- auctions in one answer; more is a full scan by another addon
local SCAN_KEPT = 300       -- seconds in which further pages count as the same search
local PRICE_DAYS = 30       -- older prices are thrown away at login
local PRICE_KEPT = 3600     -- seconds a lower price outlives a search that did not see every auction
local AMOUNT_KEPT = 86400   -- seconds after which nobody knows any more how many are for sale
local STEPS = 16            -- of the prices of an item, see summed()
local SAME_STEP = 1.05      -- up to this much more is still the same step
local WORTH_BOTH = 0.95     -- crafting a part and buying the others has to come to less than this much of doing only one

local cfg                   -- our settings, set at login

-- -------------------------------------------------------------- prices --

local prices                -- this realm's: lower case name -> { copper each (0 = none), time, all seen, last price
                            --   if there is none, amount = how many others sell, once all of them were seen,
                            --   steps = for how much, see summed() }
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

-- offers: [key] = { copper each, how many, copper each, how many, ... }, what others sell.
local function addOffer(offers, key, each, count)
  local list = offers[key]
  if not list then
    list = {}
    offers[key] = list
  end
  list[#list + 1] = each
  list[#list + 1] = count
end

local function addOffers(offers, more)
  for key, list in pairs(more) do
    for i = 1, #list, 2 do addOffer(offers, key, list[i], list[i + 1]) end
  end
end
S.AddOffer, S.AddOffers = addOffer, addOffers

local function byPrice(a, b) return a[1] < b[1] end

-- What is kept of such a list: how many there are, and the steps in which it gets more expensive, in the same form from
-- the cheapest on. So it is known what any number of them costs, and not only the first one. The steps only for what is
-- on our list: a scan of everything brings thousands of names.
local function summed(list, listed)
  local total, parts, steps = 0, {}, {}
  for i = 1, #list, 2 do
    total = total + list[i + 1]
    if listed then parts[#parts + 1] = { list[i], list[i + 1] } end
  end
  sort(parts, byPrice)
  for _, part in ipairs(parts) do
    local last = #steps
    if last > 0 and (part[1] <= steps[last - 1] * SAME_STEP or last >= 2 * STEPS) then
      local count = steps[last] + part[2]
      steps[last - 1] = ceil((steps[last - 1] * steps[last] + part[1] * part[2]) / count)
      steps[last] = count
    else
      steps[last + 1], steps[last + 2] = ceil(part[1]), part[2]
    end
  end
  return total, #steps > 0 and steps or nil
end

-- each = nil: nobody sells it. all: every auction of it was seen; else it may be cheaper on another page. list: what
-- others sell of it, see addOffer(); nil if that is not known.
local function store(key, each, now, all, list)
  local old = prices[key]
  local amount, steps
  if list then amount, steps = summed(list, isWanted(key)) end
  if each then BE.Trade.Price(key, each, all) end
  if not each then
    prices[key] = { 0, now, true, old and (old[1] > 0 and old[1] or old[4]) or nil }
  elseif all or not old or old[1] == 0 or each <= old[1] or now - old[2] > PRICE_KEPT then
    if not all and old and now - old[2] <= PRICE_KEPT then amount, steps = old.amount, old.steps end
    prices[key] = { ceil(each), now, all and true or false, amount = amount, steps = steps }
  end
end

local NONE = {}

-- What a scan of the whole auction house has seen, by key: the prices, and what is for sale, see addOffer(). all: it has
-- come to its end.
function S.StoreScan(lowest, offers, all)
  local now = time()
  for key, each in pairs(lowest) do
    if not find(key, "^affix:") then store(key, each, now, all, all and (offers[key] or NONE) or nil) end
  end
  for key in pairs(all and wanted or {}) do
    if not lowest[key] then store(key, nil, now, true) end
  end
  BE.Affixes.StorePrices(prices, lowest, nil, all)
  BE.Once("summary.prices", 0.1, showPrices)
end

-- A page of auctions arrived: remember the lowest buyout for one piece of what our list needs, of
-- the item that was searched by its full name, and of every affix. Of the items also how many there are, and for how
-- much.
local function readAuctions()
  if not prices or not query or BE.Market.ReadsAll() then return end
  local count, total = GetNumAuctionItems("list")
  if count > PAGE_SIZE then return end
  if not scan or scan.text ~= query.text or scan.total ~= total or GetTime() - scan.at > SCAN_KEPT then
    scan = { text = query.text, total = total, at = GetTime(), pages = {} }
  end
  local page, me = { count = count, lowest = {}, offers = {}, loaded = true }, UnitName("player")
  for i = 1, count do
    local name, _, amount, _, _, _, _, _, buyout, _, _, owner = GetAuctionItemInfo("list", i)
    if not name or name == "" then
      page.loaded = false
    elseif (buyout or 0) > 0 and (amount or 0) > 0 then
      local link = GetAuctionItemLink("list", i)
      local affix = BE.Affixes.Key(link)
      BE.Trade.Seen(lower(name), name, link)
      keepLowest(page.lowest, lower(name), buyout / amount)
      if owner ~= me then addOffer(page.offers, lower(name), buyout / amount, amount) end
      if affix then keepLowest(page.lowest, affix, buyout / amount) end
    end
  end
  scan.pages[query.page] = page

  local seen, loaded, lowest, offers = 0, true, {}, {}
  for _, part in pairs(scan.pages) do
    seen, loaded = seen + part.count, loaded and part.loaded
    for key, each in pairs(part.lowest) do keepLowest(lowest, key, each) end
    addOffers(offers, part.offers)
  end
  local all, now = seen >= total, time()
  local whole = all and loaded and not query.filtered
  for key, each in pairs(lowest) do
    if key == scan.text or isWanted(key) then store(key, each, now, all, whole and (offers[key] or NONE) or nil) end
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

-- They can be made from a lower kind, but hardly anybody does, so only if the prices say so: leather, Arcane Dust, Large
-- Prismatic Shards.
local GATHERED = {}
for id in gmatch("2318 2319 4234 4304 8170 21887 33568 22445 22449", "%d+") do GATHERED[tonumber(id)] = true end

-- Whether crafting an item is one of the ways to get it. Not if the player has said with a right click that it is bought.
-- What a quest wants always is; a material for it if that takes the same profession, or another one the character has.
-- skill: the profession a material is for; nil for what a quest wants.
local function canMake(id, recipe, skill)
  local choice
  if id then choice = cfg.make[id] end
  if not recipe or choice == false then return false end
  if not skill or choice and cfg.chains then return true end
  if not cfg.chains or BE.Vendor.Sells(id) then return false end
  if BE.Craft.Has(recipe.skill) then return BE.Craft.Able(recipe.skill, id) end
  return recipe.skill == skill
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
-- "only": { name, id, recipe, need, have, uses, wish = only the wishlist wants it }.
local function wantedItems(wishes)
  local items, byName, source = {}, {}, wishes == "only" and "none" or cfg.source
  local function want(name, need, have, title, times, wish)
    local key = lower(name)
    local item = byName[key]
    if not item then
      local recipe = wish or recipeOf(key)
      item = { name = name, id = recipe and recipe.id, recipe = recipe, wish = wish ~= nil, need = 0, have = 0,
        uses = {} }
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

-- ---------------------------------------------------------- cheapest way --

-- What buying an item comes to, looked up once: item.shop = { each = copper for the cheapest one, nil = not known;
-- steps = see summed(); sold = how many there are, nil = not known or without limit; mailed = bought, still in the mail }
local function shopOf(item)
  local shop = item.shop
  if shop then return shop end
  shop = { mailed = 0 }
  if BE.Vendor.Sells(item.id) then
    shop.each = BE.Vendor.Price(item.id) or 0      -- what no merchant was asked for yet costs next to nothing
  elseif item.name then
    local price = priceOf(item.name)
    shop.mailed, shop.sold = BE.Buy.Mailed(item.name), forSale(item.name)
    if price and price[1] > 0 then shop.each, shop.steps = price[1], price.steps end
  end
  item.shop = shop
  return shop
end

-- Copper for so many pieces, the cheapest ones first.
local function sumOf(shop, count)
  if count <= 0 then return 0 end
  local total, each, steps = 0, shop.each, shop.steps or {}
  for i = 1, #steps, 2 do
    local part = min(count, steps[i + 1])
    each = steps[i]
    total, count = total + part * each, count - part
    if count <= 0 then break end
  end
  return total + count * each
end

-- This and the next ones return copper, then the name of what there is too little of, then the name of what has no price
-- yet; both nil if all is well. This one: for so many pieces of an item, bought as they are.
local function buyAt(item, count)
  local shop = shopOf(item)
  count = count - shop.mailed
  if count <= 0 then return 0 end
  if shop.sold and shop.sold < count then return sumOf(shop, shop.sold), item.name end
  if not shop.each then return 0, nil, item.name or "?" end
  return sumOf(shop, count)
end

-- For other lists: copper for so many pieces, nil if there are too few or nobody knows.
function S.CostOf(id, name, count)
  local cost, few, blind = buyAt({ id = id, name = name }, count)
  return not few and not blind and cost or nil
end

local split

-- For the materials of so many crafts. Only what has to be got on top of what is there, and of what everything before
-- this item already takes, counts.
local function craftAt(item, crafts)
  local total, few, blind = 0, nil, nil
  item.busy = true
  for _, part in ipairs(crafts > 0 and item.parts or {}) do
    local mat = part[1]
    local before = max(0, mat.need - mat.have)
    local after = max(0, mat.need + crafts * part[2] - mat.have)
    if after > 0 then
      local _, cost, short, unseen = split(mat, after)
      if before > 0 and not short and not unseen then
        local _, spent = split(mat, before)
        cost = max(0, cost - spent)
      end
      total, few, blind = total + cost, few or short, blind or unseen
    end
  end
  item.busy = nil
  return total, few, blind
end

-- Copper for crafting so many times and buying the other pieces, nil if there is too little of something for that.
local function bothAt(item, missing, crafts)
  local cost, few = buyAt(item, missing - crafts * item.recipe.makes)
  if few then return nil end
  local own, short = craftAt(item, crafts)
  return not short and cost + own or nil
end

-- The best way to craft a part and buy the others: how often to craft, and copper; copper is nil if there is none.
-- all: crafts for all of it. thorough = false: the one that crafts the least will do.
local function mix(item, missing, all, thorough)
  local shop = shopOf(item)
  local least = shop.sold and max(0, all - floor((shop.sold + shop.mailed) / item.recipe.makes)) or 0
  local crafts, cost = least, bothAt(item, missing, least)
  local step = cost and thorough and all - least or 0
  while step >= 1 do                -- each piece costs more than the one before: so there is one best place to find
    local moved = false
    for side = -1, 1, 2 do
      local other = crafts + side * step
      local total = other >= least and other <= all and bothAt(item, missing, other)
      if total and total < cost then
        crafts, cost, moved = other, total, true
        break
      end
    end
    if not moved then step = floor(step / 2) end
  end
  return crafts, cost
end

-- The cheapest way to get so many pieces of an item: how often to craft it, the other pieces are bought. Then the three
-- values of buyAt(). thorough: for the lists, the others are only estimates on the way there. It also notes both ways:
-- item.buying and item.crafting, with these three values.
function split(item, missing, thorough)
  local cost, few, blind = buyAt(item, missing)
  if not item.parts or item.done or item.busy then return 0, cost, few, blind end
  local all = ceil(missing / item.recipe.makes)
  local own, short, unseen = craftAt(item, all)
  if thorough then item.buying, item.crafting = { cost, few, blind }, { own, short, unseen } end
  local canBuy, canCraft = not few and not blind, not short and not unseen
  local craft                       -- nil: neither will do for all of them
  if item.forced then
    craft = true
  elseif canBuy and (item.unable or cost == 0) then
    craft = false
  elseif canCraft and own == 0 then
    craft = true                    -- all of its materials are there
  elseif blind or unseen then       -- nobody knows yet what is cheaper
    if canBuy and short then
      craft = false
    elseif few and not short then
      craft = true
    else
      craft = item.usual
    end
  else
    if canBuy and (not canCraft or cost <= own) then
      craft = false
    elseif canCraft then
      craft = true
    end
    if thorough or craft == nil then
      local crafts, total = mix(item, missing, all, thorough)
      if total and (craft == nil or total < WORTH_BOTH * (craft and own or cost)) then return crafts, total end
    end
    if craft == nil then craft = item.usual end
  end
  if craft then return all, own, short, unseen end
  return 0, cost, few, blind
end

-- What a way costs, or why it does not do.
local function buyText(item)
  local cost, few, blind = item.buying[1], item.buying[2], item.buying[3]
  if blind then return "no price yet" end
  if few then return marked(item.shop.sold > 0 and "only " .. item.shop.sold or "none for sale") end
  return cost == 0 and item.shop.mailed > 0 and "in your mail" or coins(cost)
end

local function craftText(item)
  local cost, few, blind = item.crafting[1], item.crafting[2], item.crafting[3]
  if item.unable then return "not learned" end
  if few then return marked("too few " .. few) end
  if blind then return "no price yet" end
  return cost > 0 and coins(cost) or "free"
end

-- The line below its name: both ways to get it, the one that is taken in green, and what it is for.
local function noteOf(item, making)
  local uses = (item.mat and "for " or "") .. concat(item.uses, ", ")
  if not item.buying then return item.fixed and "your choice  " .. uses or uses end
  local function word(text, way, taken)
    return taken and not way[2] and not way[3] and "|cff40ff40" .. text .. "|r" or text
  end
  local ways
  if item.crafts > 0 and item.toBuy > 0 then
    ways = format("|cff40ff40buy|r %d, |cff40ff40craft|r %d: %s", item.toBuy, item.make, coins(item.cost))
  elseif item.id then
    ways = format("%s: %s, %s: %s", word("buy", item.buying, not making), buyText(item),
      word("craft", item.crafting, making), craftText(item))
  else                              -- an enchantment, nobody sells these
    ways = "craft: " .. craftText(item)
  end
  if making and item.short and not item.crafting[2] then ways = marked("too few " .. item.short) .. ", " .. ways end
  return ways .. (item.fixed and " (your choice)  " or "  ") .. uses
end

-- Everything the quests need and the cheapest way to get it, as lists: ready = what they want finished and is bought
-- like that, craft = what they want and is crafted, steps = the materials that are crafted, too, mats = those to buy or
-- gather, other = other items, fetch = what of all that has to be taken out of a bank, ask = what another character has
-- to send.
-- Something that is partly crafted and partly bought is in two of them: row.making = this is the part to craft,
-- row.pieces = how many.
-- order = all items there are, each before what it is made of, also what would be needed for a way that is not taken.
-- loading = names are still on their way. cost = copper for everything to buy, count = how many items that are, few and
-- blind = how many of them there are too few of, or without a price.
-- An item has: crafts = how often to craft it, make = how many pieces that brings of the missing ones, toBuy = how many
-- to buy, cost = copper for both; parts = { { material, how many for one craft }, ... } if it can be crafted;
-- mat = it is a material; both = a quest wants it, and it is a material as well; canSwitch = the player can say whether
-- it is crafted, fixed = and has done so; few = how many are for sale, if that is not enough; short = the name of what
-- there is too little of, itself or something it is made of; scan = its price matters.
-- wishes: with the wishlist, "only" = nothing else; others: what other characters have counts as well.
local function breakDown(wishes, others)
  local list = { ready = {}, craft = {}, steps = {}, mats = {}, other = {}, order = {}, loading = false,
    cost = 0, count = 0, few = 0, blind = 0 }
  local order, byId, byName = list.order, {}, {}
  local quests = wantedItems(wishes)

  -- skill: the profession it is a material for; nil for what a quest wants
  local function prepare(item, skill)
    local recipe, choice = item.recipe, nil
    if item.id then choice = cfg.make[item.id] end
    item.fixed = choice ~= nil and (not skill or cfg.chains)
    item.forced = choice or choice == nil and item.wish or false
    item.usual = not skill or not GATHERED[item.id]
    item.parts = canMake(item.id, recipe, skill) and {} or nil
    item.unable = recipe and not skill and not BE.Craft.Able(recipe.skill, item.id)
    item.canSwitch = recipe and item.id and (not skill or cfg.chains)
  end

  -- finds what an item can be made of, and that in turn, and puts it before all of them
  local function visit(item)
    item.seen = true
    for _, reagent in ipairs(item.parts and item.recipe.reagents or {}) do
      local id = reagent[1]
      local mat = byId[id]
      if not mat then
        local name = BE.ItemName(id)
        mat = name and byName[lower(name)]
        if not mat then
          mat = { id = id, name = name, recipe = recipeFor(id), mat = true, need = 0, have = 0, uses = {} }
          prepare(mat, item.recipe.skill)
        end
        mat.id = mat.id or id
        byId[id] = mat
      end
      item.parts[#item.parts + 1] = { mat, reagent[2] }
      if not mat.seen then visit(mat) end
    end
    tinsert(order, 1, item)
  end

  for _, item in ipairs(quests) do
    item.id = item.id or BE.Bank.IdOf(item.name) or others and BE.Chars.IdOf(item.name) or nil
    prepare(item)
    if cfg.chains or not item.recipe then           -- else, as a material it is not broken down
      byName[lower(item.name)] = item
      if item.id then byId[item.id] = item end
    end
  end
  for i = #quests, 1, -1 do
    if not quests[i].seen then visit(quests[i]) end
  end

  -- what is there of everything that may be needed
  for _, item in ipairs(order) do
    if item.open or not item.mat then locate(item, others) end
    if item.open or lacks(item) then
      for _, part in ipairs(item.parts or {}) do part[1].open = true end
    end
  end

  -- by now everything that needs an item comes before it, so its number is complete when it is its turn
  local stored = {}
  for _, item in ipairs(order) do
    local missing = item.need - item.have
    item.crafts, item.make, item.toBuy = 0, 0, 0
    if missing > 0 then
      item.crafts, item.cost = split(item, missing, true)
      item.make = item.crafts > 0 and min(missing, item.crafts * item.recipe.makes) or 0
      item.toBuy = missing - item.make
    end
    item.done = true
    item.scan = missing > 0 or item.scan and item.need == 0
    if item.scan and not item.name then list.loading = true end
    for _, part in ipairs(item.parts or {}) do
      local mat = part[1]
      if item.scan then mat.scan = true end
      if item.crafts > 0 and not mat.done then      -- done: two wishes are made of each other, the circle ends here
        mat.need, mat.both = mat.need + item.crafts * part[2], not mat.mat
        mat.uses[#mat.uses + 1] = format("%s x%d", item.name or "?", item.make)
      end
    end
    if item.need > 0 then
      if item.mat and cfg.mats or not item.mat and (cfg.finished or cfg.mats and item.both) then
        stored[#stored + 1] = item
      end
    end
  end

  -- the other way round, from the materials to what is made of them
  for i = #order, 1, -1 do
    local item = order[i]
    if item.toBuy > 0 then
      local drops = not item.mat and not item.recipe        -- most of these nobody can sell
      local cost, few, blind = buyAt(item, item.toBuy)
      if not BE.Vendor.Sells(item.id) then item.few = tooFew(item.name, item.toBuy) end
      if drops and item.few == 0 then item.few = nil end
      item.short = item.few and item.name
      if item.toBuy > item.shop.mailed and not (drops and (few or blind)) then
        list.cost, list.count = list.cost + cost, list.count + 1
        if few then list.few = list.few + 1 end
        if blind then list.blind = list.blind + 1 end
      end
    end
    if item.crafts > 0 then
      for _, part in ipairs(item.parts) do item.short = item.short or part[1].short end
    end
  end

  for _, item in ipairs(order) do
    local function add(part, making, pieces)
      local row = { making = making, pieces = pieces, note = noteOf(item, making) }
      part[#part + 1] = setmetatable(row, { __index = item })
    end
    -- what a quest wants as it is, and another one as a material, has only one row
    local asMat = item.mat or item.both and (not cfg.finished or cfg.mats and not item.recipe)
    if item.crafts > 0 then add(asMat and list.steps or list.craft, true, item.make) end
    if item.toBuy > 0 then
      add(asMat and list.mats or item.recipe and list.ready or list.other, false, item.toBuy)
    elseif asMat and item.need > 0 and item.crafts == 0 then
      add(list.mats, false, 0)
    end
  end
  list.fetch, list.ask = toFetch(stored)
  return list
end

-- What has to be crafted for the quests, or for the wishlist if wishes is "only", without what lies in the bags and
-- banks, and without what is cheaper to buy: item.recipe, item.crafts, item.uses, item.mat = it is a material. Each comes
-- before those it is made of. Then whether names are still loading, and how many items are to be bought ready made.
-- For this and the next two, the quest log has to be open, see QuestLog.lua.
function S.ToCraft(wishes)
  local list, items = breakDown(wishes), {}
  for _, item in ipairs(list.order) do
    if item.crafts > 0 then items[#items + 1] = item end
  end
  return items, list.loading, #list.ready
end

-- The rows below "Take out of the bank"; row.fetch = how many.
function S.ToFetch() return breakDown(cfg.wishes).fetch end

-- What neither the bags nor the banks have and is not to be crafted: item.toBuy = how many, item.uses.
-- others: what the other characters have counts as well.
function S.ToBuy(others)
  local items, byKey = {}, {}
  for _, item in ipairs(breakDown(cfg.wishes, others).order) do
    local key = item.toBuy > 0 and (item.id or item.name and lower(item.name))
    local known = key and byKey[key]
    if known then                   -- without craft chains, a material a quest also wants finished
      known.need, known.toBuy = known.need + item.need, known.toBuy + item.toBuy
      for _, use in ipairs(item.uses) do known.uses[#known.uses + 1] = use end
    elseif key then
      byKey[key] = item
      items[#items + 1] = item
    end
  end
  return items
end

-- How many of everything the quests and the wishlist want, what is there already included: by item id and by lower case
-- name. For CleanUp.lua, which leaves these alone.
function S.Needed()
  local needed = {}
  local function add(key, count) needed[key] = (needed[key] or 0) + count end
  for _, item in ipairs(breakDown(true).order) do
    if item.id then add(item.id, item.need) end
    if item.name then add(lower(item.name), item.need) end
  end
  return needed
end

local function byName(a, b) return a.name < b.name end

-- What of all that has to come from the auction house: { name, buy = how many }. The quest log does not have to be open
-- for this one.
function S.Missing()
  Q.Open()
  local items, list = S.ToBuy(cfg.others), {}
  Q.Close()
  for _, item in ipairs(items) do
    if item.name and not BE.Vendor.Sells(item.id) then list[#list + 1] = { name = item.name, buy = item.toBuy } end
  end
  sort(list, byName)
  return list
end

-- The names whose prices are kept with everything that is for sale.
local function remember(list)
  wanted = {}
  for _, item in ipairs(list.order) do
    if item.name and (item.scan or item.need > 0) then wanted[lower(item.name)] = true end
  end
end

local function counted(count, one, more) return format("%d %s", count, count == 1 and one or more) end

-- Rows for the list, a line that sums them up, and whether names are still loading.
local function collect()
  local list = breakDown(cfg.wishes, cfg.others)
  local vendor, auction = {}, {}
  for _, mat in ipairs(list.mats) do
    local part = BE.Vendor.Sells(mat.id) and vendor or auction
    part[#part + 1] = mat
  end
  remember(list)
  local rows = {}
  local function section(shown, title, note, items)
    if not shown or #items == 0 then return end
    sort(items, byNeed)
    local header, few = { header = title }, 0
    rows[#rows + 1] = header
    for _, item in ipairs(items) do
      rows[#rows + 1] = item
      if item.few and not item.making then few = few + 1 end
      item.take, item.buy = item.fetch or 0, item.pieces or 0
    end
    header.note = few > 0 and marked(format("%d of them: too few for sale", few)) or note
  end
  section(true, "Take out of the bank", "you have these, but not in your bags", list.fetch)
  section(true, "On your other characters", "send them, or put them in the Warband Bank there", list.ask)
  section(cfg.mats or cfg.finished, "Buy ready made", "what the quests want, better bought than crafted", list.ready)
  section(cfg.mats, "From a vendor", "a list of these comes up at the merchant who sells them", vendor)
  section(cfg.mats, "Materials", "to buy or gather, for everything you still have to craft", auction)
  section(cfg.mats, "Craft on the way", "materials you make yourself", list.steps)
  section(cfg.finished, "To craft", "what the quests want, better crafted than bought", list.craft)
  section(cfg.finished, "Other quest items", "wanted as they are; many of them only drop", list.other)

  local summary = #rows > 0 and "Click an item to get it, point at it to see how." or ""
  if list.count > 0 and list.blind == list.count then
    summary = "No prices yet: \"Scan quests\" finds the cheapest way."
  elseif list.count > 0 then
    summary = format("|cffffd100Cheapest way:|r %s for %s%s", coins(list.cost), counted(list.count, "item", "items"),
      list.few > 0 and marked(format(", %d too few", list.few))
        or list.blind > 0 and format(", %d without a price", list.blind) or "")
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

-- What opens the bank, a merchant or the auction house from the server's Toolbelt, nil if the character does not have it.
local function toolbelt(owned, opener)
  local service = ProjectEbonhold.ToolbeltService
  local state = service and service.GetState and service.GetState()
  return state and state.owned and state.owned[owned] and service[opener] or nil
end
S.Toolbelt = toolbelt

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

-- What a scan has shown: the cheapest way for the quests, and what there is too little of for it.
local function sayWay()
  local names, more = {}, 0
  Q.Open()
  local list = breakDown(cfg.wishes, cfg.others)
  Q.Close()
  if list.count > 0 then
    BE.Print(format("|cffffd100Cheapest way for your quests:|r buy %s for about %s%s%s.",
      counted(list.count, "item", "different items"), coins(list.cost),
      #list.ready > 0 and format(", %d of them ready made", #list.ready) or "",
      #list.craft > 0 and format(", and craft %s", counted(#list.craft, "item", "different items")) or ""))
  end
  for _, item in ipairs(list.order) do
    if item.few then
      if #names < SAID then
        names[#names + 1] = format("%s (%d of %d)", item.name, item.few, item.toBuy)
      else
        more = more + 1
      end
    end
  end
  if #names == 0 then return BE.Print("There is enough for sale of all that.") end
  BE.Print(format("%s %s%s.", marked("Too few for sale, however you do it:"), concat(names, ", "),
    more > 0 and ", and " .. more .. " more" or ""))
end

-- Looks up everything the quests still need, finished and as materials, also those of a way that is not taken so far.
-- Then the lists show the cheapest one.
function S.ScanQuests()
  if not BE.Market.IsOpen() then
    cfg.tab = "quests"
    return later({ scan = true }, "Your quests are scanned")
  end
  Q.Open()
  local list = breakDown(cfg.wishes, cfg.others)
  Q.Close()
  remember(list)
  local names, known = {}, {}
  for _, item in ipairs(list.order) do
    if item.scan and item.name and not known[item.name] and not BE.Vendor.Sells(item.id) then
      names[#names + 1] = item.name
      known[item.name] = true
    end
  end
  sort(names)
  BE.Market.ScanNames(names, sayWay)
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
  local price, sold = priceOf(item.name), forSale(item.name)
  local missing = item.toBuy > 0 and item.toBuy or item.need - item.have
  GameTooltip:AddLine("Auction house:", 1, 0.82, 0)
  if not price then
    GameTooltip:AddLine("No price yet, search it once.", 0.7, 0.7, 0.7)
  elseif price[1] == 0 then
    GameTooltip:AddDoubleLine("Nothing for sale", age(price[2]), 1, 1, 1, 0.7, 0.7, 0.7)
  else
    GameTooltip:AddDoubleLine(coins(price[1]) .. " each", age(price[2]), 1, 1, 1, 0.7, 0.7, 0.7)
    local cost = missing > 1 and S.CostOf(item.id, item.name, missing)
    if cost then GameTooltip:AddLine(format("%s for %d, the cheapest ones", coins(cost), missing), 1, 1, 1) end
    if sold then
      local text = format("%d for sale", sold)
      GameTooltip:AddLine(item.few and marked(text .. ", that is not enough") or text, 1, 1, 1)
    end
    if not price[3] then
      GameTooltip:AddLine("Not every page was looked at: there may be a cheaper one.", 0.7, 0.7, 0.7, true)
    end
  end
  if item.name then BE.Trade.AddLines(GameTooltip, item.name) end
end

-- Both ways to get what is missing of an item, for its tooltip.
local function addWays(item)
  if item.fixed then
    GameTooltip:AddLine(format("You have said with a right click: always %s it.", item.forced and "craft" or "buy"),
      0.7, 0.7, 0.7, true)
  end
  if not item.buying then return end
  GameTooltip:AddLine(format("The %d you miss:", item.need - item.have), 1, 0.82, 0)
  local both = item.crafts > 0 and item.toBuy > 0
  local function line(text, value, taken, way)
    local fine = taken and not (way and (way[2] or way[3]))
    GameTooltip:AddDoubleLine((fine and "|cff40ff40" or "") .. text, value, 1, 1, 1, 1, 1, 1)
  end
  if item.id then line("Buy all of them", buyText(item), not both and item.toBuy > 0, item.buying) end
  line("Craft all of them", craftText(item), not both and item.crafts > 0, item.crafting)
  if both then line(format("Buy %d and craft %d", item.toBuy, item.make), coins(item.cost), true) end
  if item.fixed then
    return
  elseif item.unable then
    GameTooltip:AddLine(format("You have not learned to make it (%s).", item.recipe.skill), 0.7, 0.7, 0.7, true)
  elseif item.wish then
    GameTooltip:AddLine("What is on your wishlist is always crafted.", 0.7, 0.7, 0.7, true)
  elseif item.buying[3] or item.crafting[3] then
    GameTooltip:AddLine(format("No price yet for %s. \"Scan quests\" finds the cheapest way.",
      item.crafting[3] or item.buying[3]), 0.7, 0.7, 0.7, true)
  end
  if item.crafts > 0 and item.short and not item.crafting[2] then
    GameTooltip:AddLine(marked(format("Together with the rest of the list there are too few %s for sale.", item.short)),
      1, 1, 1, true)
  end
end

-- For a right click: from now on what was bought is always crafted, or the other way round. The next one takes that back,
-- then it is the cheapest way again. Every list goes by it.
local function switch(item)
  if not item.canSwitch then return end
  PlaySound("igMainMenuOptionCheckBoxOn")
  GameTooltip:Hide()          -- another item may be in this row now
  if item.fixed then
    cfg.make[item.id] = nil
  else
    cfg.make[item.id] = not item.making
  end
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
    UI.ItemTip(self, item)
    if item.recipe then
      GameTooltip:AddLine(item.recipe.skill .. ", for each craft:", 1, 0.82, 0)
      for _, reagent in ipairs(item.recipe.reagents) do
        GameTooltip:AddLine(format("%dx %s", reagent[2], BE.ItemName(reagent[1]) or "..."), 1, 1, 1)
      end
    end
    UI.UseLines(item)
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
    if not item.fetch and not item.ask then
      addPriceLines(item)
      addWays(item)
    end
    UI.Hint(S.ActText(item))
    if item.canSwitch then
      UI.Hint(item.fixed and "Right click: go by what is cheapest again"
        or item.making and "Right click: always buy it, never craft it" or "Right click: always craft it, never buy it")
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
  elseif item.making then
    row.price:SetText("|cff909090" .. item.recipe.skill .. "|r")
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
  check("chains", "Craft chains", "Materials that you can craft yourself, for example bolts of cloth, are broken down "
    .. "into what they are made of if that is cheaper, and listed below \"Craft on the way\". A right click on an item "
    .. "says that you always craft or always buy it. Off: only what the recipe itself asks for.")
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

function S.Toggle()
  S.SetEnabled(not cfg.auction)
  BE.PrintState("The auction list", cfg.auction, "/be auction",
    not (pane and pane:IsVisible()) and "It comes up beside the auction house." or nil)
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
  UI.Head(pane, "Auction list", function() S.SetEnabled(false) end,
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

  dock = UI.Dock(AuctionFrame, "Auction list", "Lists what your quests need, the affixes you miss and "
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
