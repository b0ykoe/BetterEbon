-- BetterEbon - Auction house, the records: what every item was bought and sold for, and how its price went from day to
-- day. The view "Auctions" of StatsPage.lua shows both.
--
-- A trade is counted when its gold moves, which Stats.lua says: a buyout and a deposit at once, a sale when its gold is
-- taken out of the mail. Such a mail does not say how many pieces were sold, so the size of every auction of ours is
-- remembered when it is posted, or seen in the game's list of our own auctions.
--
-- Prices come in with every search and scan, whoever has started it, and nothing is looked up for them. For each day the
-- lowest one is kept: DAILY days one by one, before that the lowest of each week, and nothing older than KEEP days.

local _, BE = ...
local S = BE.Stats
local T = {}
BE.Trade = T

local ipairs, pairs, tonumber, type = ipairs, pairs, tonumber, type
local lower, match, gmatch, gsub, find, format = string.lower, string.match, string.gmatch, string.gsub, string.find,
  string.format
local floor, max, min = math.floor, math.max, math.min
local concat, tremove = table.concat, table.remove
local GetTime, time = GetTime, time

local KEEP, DAILY = 90, 30
local EPOCH = 20000         -- days are counted from this one after 1970 on, to keep the numbers short
local REPLY = 15            -- seconds in which gold that goes belongs to what was clicked
local POSTED_DAYS = 35      -- an auction lasts two days at most, its mail thirty

local history               -- this realm's: lower case name or "affix:<id>" -> "item id;Name;day:copper,day:copper,..."
local posted                -- this realm's: "buyout:Name" -> { pieces, time }
local names = {}            -- the same keys -> "item id;Name", of what was seen since the login
local queue = {}            -- the same keys -> the lowest price that still has to be written down
local waiting = {}          -- the keys of the queue, as a list
local buys = {}             -- buyouts that are on their way: { name, count, price, at }
local posting               -- what was posted last: { name, size, at, said = messages about it, done = auctions counted }
local slot                  -- the name of what is or was last in the game's sell slot

-- -------------------------------------------------------------- prices --

local function today() return floor(S.Midnight(0) / 86400 + 0.49) - EPOCH end

-- A time on that day, for date().
local function timeOf(day) return (day + EPOCH) * 86400 + 43200 end

-- What a key is called, before its first price is noted. link: of the item, if it is one.
function T.Seen(key, name, link)
  if not names[key] then names[key] = (link and match(link, "item:(%d+)") or 0) .. ";" .. gsub(name, ";", "") end
end

local function write(key, each, now)
  each = max(1, floor(each + 0.5))
  local old = history[key]
  local day, copper = match(old or "", "(%d+):(%d+)$")
  if tonumber(day) == now then
    if each < tonumber(copper) then history[key] = gsub(old, "%d+$", each) end
    return
  end
  local points, week = {}, nil
  for at, price in gmatch(match(old or "", "^[^;]*;[^;]*;(.*)$") or "", "(%d+):(%d+)") do
    at, price = tonumber(at), tonumber(price)
    local age, last = now - at, points[#points]
    if age > DAILY and age <= KEEP and last and week == floor(at / 7) then
      if price < last[2] then last[1], last[2] = at, price end
    elseif age <= KEEP then
      points[#points + 1] = { at, price }
      week = floor(at / 7)
    end
  end
  points[#points + 1] = { now, each }
  for i, point in ipairs(points) do points[i] = point[1] .. ":" .. point[2] end
  history[key] = (names[key] or match(old or "", "^[^;]*;[^;]*") or "0;" .. key) .. ";" .. concat(points, ",")
end

-- After a scan of the whole auction house there are thousands of them, so the worker does it.
local function writeNext()
  local key = tremove(waiting)
  if not key then return true end
  write(key, queue[key], today())
  queue[key] = nil
end

-- Notes the price of one piece, in copper. Of several on one day the lowest one stays.
-- all: every auction was looked at. If not, there may be cheaper ones, so only a price below the last one counts.
function T.Price(key, each, all)
  if not history then return end
  local noted = queue[key]
  if noted and each >= noted then return end
  if not noted then
    local last = not all and history[key] and tonumber(match(history[key], "(%d+)$"))
    if last and each >= last then return end
    waiting[#waiting + 1] = key
    if #waiting == 1 then BE.Work("market.prices", writeNext) end
  end
  queue[key] = each
end

local function eachPoint(text, fn)
  for day, copper in gmatch(match(text, "^[^;]*;[^;]*;(.*)$") or "", "(%d+):(%d+)") do
    fn(tonumber(day), tonumber(copper))
  end
end

-- { key, name, id = of the item or nil, price, ago = days since it was seen, change = against a week before that, 0.1 for
-- 10% more, or nil }; nil without a price.
function T.Latest(key, now)
  local text = history[key]
  if not text then return nil end
  local id, name = match(text, "^(%d+);([^;]*)")
  local day, copper = match(text, "(%d+):(%d+)$")
  day, copper, id = tonumber(day), tonumber(copper), tonumber(id)
  local before
  eachPoint(text, function(at, price)
    if at <= day - 7 then before = price end
  end)
  return { key = key, name = name, id = id and id > 0 and id or nil, price = copper, ago = (now or today()) - day,
    change = before and copper / before - 1 or nil }
end

-- Of all items whose name has these terms, see BE.ParseSearch.
function T.List(terms)
  local list, now = {}, today()
  for key, text in pairs(history) do
    if BE.HasAll(lower(match(text, "^%d+;([^;]*)") or ""), terms) then list[#list + 1] = T.Latest(key, now) end
  end
  return list
end

-- The price for each of the last `days` days, the oldest first; a day without one has that of the last day it was seen.
-- Then for each of them how many days before it that was.
function T.Course(key, days)
  local values, old, now = {}, {}, today()
  local first = now - days + 1
  eachPoint(history[key] or "", function(day, copper)
    local i = max(1, day - first + 1)
    values[i], old[i] = copper, first + i - 1 - day
  end)
  for i = 2, days do
    if not values[i] and values[i - 1] then values[i], old[i] = values[i - 1], old[i - 1] + 1 end
  end
  return values, old
end

function T.TimeOf(days, i) return timeOf(today() - days + i) end

-- The lowest, the highest and the average price of the last `days` days, and on how many of them it was seen.
function T.Range(key, days)
  local low, high, sum, count, now = nil, nil, 0, 0, today()
  eachPoint(history and history[key] or "", function(day, copper)
    if now - day >= days then return end
    low, high, sum, count = min(low or copper, copper), max(high or copper, copper), sum + copper, count + 1
  end)
  return low, high, count > 0 and sum / count or nil, count
end

-- The same for a tooltip. name: of an item.
function T.AddLines(tip, name)
  local low, high, average, count = T.Range(lower(name), DAILY)
  if count < 2 then return end
  local coins = BE.Summary.Coins
  tip:AddDoubleLine("Last " .. DAILY .. " days", coins(low) .. " to " .. coins(high), 0.7, 0.7, 0.7, 1, 1, 1)
  tip:AddDoubleLine("On average", coins(average), 0.7, 0.7, 0.7, 1, 1, 1)
end

-- -------------------------------------------------------------- trades --

local function remember(name, buyout, size) posted[(buyout or 0) .. ":" .. name] = { size, time() } end

-- The full name and the pieces of an auction of ours, by what its mail says; without the pieces if we never saw it. The
-- mail may leave out the end of a name, such as the affix.
local function ours(name, buyout)
  local one = posted[buyout .. ":" .. name]
  if one then return name, one[1] end
  local start = buyout .. ":" .. name
  for key, other in pairs(posted) do
    if find(key, start, 1, true) == 1 then return match(key, "^%d+:(.+)$"), other[1] end
  end
  return name
end

local function onPost(_, buyout, _, size)
  if not slot then return end
  size = max(1, size or 1)
  remember(slot, buyout, size)
  posting = { name = slot, size = size, at = GetTime(), said = 0, done = 0 }
end

-- So many auctions of what was posted last are up. Of several stacks the client may count them, or say each, or both.
local function onUp(count)
  if not posting or GetTime() - posting.at > REPLY then return end
  posting.at = GetTime()
  local more = count - posting.done
  if more <= 0 then return end
  posting.done = count
  S.AddTrade(posting.name, { pa = more, pn = more * posting.size })
end

local function onSaid(text)
  if text ~= ERR_AUCTION_STARTED or not posting then return end
  posting.said = posting.said + 1
  onUp(posting.said)
end

-- Bids are left out: whether one wins turns out much later.
local function onBid(kind, index, price)
  local name, _, count, _, _, _, _, _, buyout = GetAuctionItemInfo(kind, index)
  if not name or (buyout or 0) == 0 or (price or 0) < buyout then
    posting = nil               -- what a bid costs is no deposit
    return
  end
  T.Seen(lower(name), name, GetAuctionItemLink(kind, index))
  buys[#buys + 1] = { name = name, count = max(1, count or 1), price = buyout, at = GetTime() }
end

-- Gold has moved for the auction house. sale: { name, buyout } if it came from there.
-- Counters of an item: ba, bn, bg = auctions, pieces and copper of what was bought; sa, sn, sg of what was sold, and su,
-- the part of sg without a number of pieces; pa, pn = auctions and pieces that were posted; d = deposits.
local function onGold(change, sale)
  local now = GetTime()
  if sale then
    if not sale.name then return end
    local name, size = ours(sale.name, sale.buyout)
    return S.AddTrade(name, { sa = 1, sn = size, sg = change, su = not size and change or nil })
  end
  for i = #buys, 1, -1 do
    if now - buys[i].at > REPLY then tremove(buys, i) end
  end
  for i, buy in ipairs(buys) do
    if buy.price == -change then
      tremove(buys, i)
      return S.AddTrade(buy.name, { ba = 1, bn = buy.count, bg = buy.price })
    end
  end
  if posting and now - posting.at < REPLY then
    posting.at = now
    S.AddTrade(posting.name, { d = -change })
  end
end

local function readOwned()
  for i = 1, (GetNumAuctionItems("owner")) do
    local name, _, count, _, _, _, _, _, buyout = GetAuctionItemInfo("owner", i)
    if name and name ~= "" and (count or 0) > 0 then remember(name, buyout, count) end
  end
end

-- --------------------------------------------------------------- start --

BE.OnReady(function()
  local realm = GetRealmName() or "?"
  if type(BE.db.market[realm]) ~= "table" then BE.db.market[realm] = { prices = {}, posted = {} } end
  history, posted = BE.db.market[realm].prices, BE.db.market[realm].posted
  local now, oldest = today(), time() - POSTED_DAYS * 86400
  for key, text in pairs(history) do
    if now - (tonumber(match(text, "(%d+):%d+$")) or 0) > KEEP then history[key] = nil end
  end
  for key, one in pairs(posted) do
    if one[2] < oldest then posted[key] = nil end
  end

  S.OnTrade(onGold)
  hooksecurefunc("StartAuction", onPost)
  hooksecurefunc("PlaceAuctionBid", onBid)
  BE.On("NEW_AUCTION_UPDATE", function() slot = GetAuctionSellItemInfo() or slot end)
  BE.On("AUCTION_OWNED_LIST_UPDATE", function() BE.Once("market.owned", 0.5, readOwned) end)
  BE.On("CHAT_MSG_SYSTEM", onSaid)
  BE.On("AUCTION_MULTISELL_UPDATE", function(done) onUp(done or 0) end)
  BE.On("PLAYER_LOGOUT", function()
    local now = today()
    for key, each in pairs(queue) do write(key, each, now) end
  end)
end)
