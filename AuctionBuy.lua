-- BetterEbon - Buying at the auction house, up to an amount or an amount of gold: the page "Buy" of the list beside it.
--
-- One click buys one auction, and the button says before which one: how many and for how much. The next one comes up by
-- itself, always the one that costs least for each piece that is still wanted, but it is never bought without another
-- click. At a limit the button turns gray.
--
-- An auction can only be bought while the page it is on is shown. So the page looks for it there first, and asks for
-- the right one if it is not. Auction.lua does the searching.

local _, BE = ...
local UI, S, M = BE.UI, BE.Summary, BE.Market
local B = {}
BE.Buy = B

local ipairs, tonumber, next = ipairs, tonumber, next
local lower, match, gsub, format = string.lower, string.match, string.gsub, string.format
local min, max, floor, sort = math.min, math.max, math.floor, table.sort
local GetTime, GetMoney, GetItemCount = GetTime, GetMoney, GetItemCount

local ANSWER_WAIT = 6       -- seconds for the server's yes or no to a purchase
local CLICK_GAP = 0.4       -- a double click must not buy the next one as well, which may cost more
local MAX_GONE = 3          -- auctions in a row that are not there any more: then everything is searched again
local HEAD = 18

local page, list, button, status
local nameBox, amountBox, goldBox, eachBox
local strict = false        -- no stack that goes over the amount
local deal                  -- what is being bought: { name, text, offers, find, bought, spent, ... }
                            --   next, why: the auction for the next click, or why there is none
                            --   ready: it is on the page that is shown; from: when a click counts again
                            --   chosen: what the player has picked in the list; waits: the search it waits for
                            --   fresh: the page that is shown does not have what we have bought; gone: see MAX_GONE
                            --   again: it was searched again because of that, once is enough without a click
local pending               -- the purchase that is on its way: { deal, offer, money, count }
local mail = {}             -- [lower case name] = { count, have }: bought and not taken out of the mail yet
local visited = {}          -- [lower case name] = true: what was looked for since the auction house was opened
local suggested             -- what was clicked in another list last: { name, count }; this page begins with it

-- -------------------------------------------------------------- limits --

local function amount() return tonumber(match(amountBox:GetText(), "%d+") or "") end
local function gold() return M.Copper(goldBox:GetText()) end
local function mostEach() return M.Copper(eachBox:GetText()) end

-- How many of an item we have bought that are still in the mail, as far as we can tell from the bags.
local function inMail(name)
  local one = mail[lower(name)]
  if not one then return 0 end
  local have = GetItemCount(name) or 0
  if have > one.have then one.count = max(0, one.count - (have - one.have)) end
  one.have = have
  return one.count
end
B.Mailed = inMail

-- Whether an auction is within the limits: nil, or which one it breaks.
local function breaks(offer, left)
  local each, most = mostEach(), gold()
  if offer.mine then return "mine" end
  if each and offer.each > each then return "each" end
  if most and deal.spent + offer.buyout > most then return "gold" end
  if strict and left and offer.count > left then return "more" end
end

-- What to buy next: the auction that costs least for each piece still wanted. nil, and why there is none.
local function choose()
  local left, best, cost, why, cheapest = amount(), nil, nil, nil, nil
  left = left and left - deal.bought
  if left and left <= 0 then return nil, "amount" end
  for _, offer in ipairs(deal.offers) do
    local limit = breaks(offer, left)
    if limit then
      if limit ~= "mine" and (not cheapest or offer.each < cheapest) then cheapest, why = offer.each, limit end
    else
      if deal.chosen and offer.count == deal.chosen.count and offer.buyout == deal.chosen.buyout then return offer end
      local each = offer.buyout / min(offer.count, left or offer.count)
      if not best or each < cost or each == cost and offer.count > best.count then best, cost = offer, each end
    end
  end
  if best then return best end
  return nil, why or "none"
end

-- ----------------------------------------------------------------- find --

local paint, prepare

-- Where such an auction is on the page that is shown. Two of the same size and price are the same to us.
local function place(offer)
  local me = UnitName("player")
  for i = 1, (GetNumAuctionItems("list")) do
    local name, _, count, _, _, _, _, _, buyout, _, _, owner = GetAuctionItemInfo("list", i)
    if name and lower(name) == deal.text and count == offer.count and buyout == offer.buyout and owner ~= me then
      return i
    end
  end
end

local function remove(from, offer)
  for i, one in ipairs(from.offers) do
    if one == offer then return table.remove(from.offers, i) end
  end
end

local function search()
  local mine = deal
  deal.next, deal.why, deal.ready, deal.lost, deal.chosen, deal.gone = nil, nil, false, false, nil, 0
  deal.waits = {}
  local waits = deal.waits
  deal.find = M.Find(deal.name, function(find, why)
    if deal ~= mine or deal.waits ~= waits then return end
    if find.done then
      deal.waits, deal.lost = nil, why ~= nil
      deal.fresh = true
      return prepare()
    end
    paint()
  end)
  deal.offers = deal.find.offers
  if not AuctionFrameBrowse:IsVisible() then AuctionFrameTab_OnClick(AuctionFrameTab1) end
  paint()
end

-- Asks for the page the auction was on. Each one that is bought moves those behind it, so then the page before it.
local function look(offer, number)
  local mine, waits = deal, {}
  deal.waits = waits
  paint()
  M.Page(deal.name, number, function(_, why)
    if deal ~= mine or deal.waits ~= waits then return end
    deal.waits, deal.lost = nil, why ~= nil
    if why then return paint() end
    deal.fresh = true
    if not place(offer) then
      if number > 0 and number == offer.page then return look(offer, number - 1) end
      deal.gone = deal.gone + 1
      if deal.gone >= MAX_GONE and not deal.again then
        deal.again = true
        return search()
      elseif deal.gone >= MAX_GONE then
        deal.lost = true
        return paint()
      end
      remove(deal, offer)                     -- somebody else has it
    end
    prepare()
  end)
end

-- Brings up the next auction. It buys nothing.
function prepare()
  deal.ready = false
  if pending or deal.lost or deal.waits then return paint() end
  deal.next, deal.why = choose()
  if not deal.next then return paint() end
  if not (deal.fresh and place(deal.next)) then return look(deal.next, deal.next.page) end
  deal.ready, deal.from = true, GetTime() + CLICK_GAP
  paint()
end

-- Looks for an item. Of the same one as before it goes on counting, unless that was done.
local function begin(name)
  name = BE.Trim(match(name, "%[(.-)%]") or name)
  if name == "" or not M.IsOpen() then return end
  if pending then return end
  local done = deal and deal.why == "amount"
  if not deal or deal.text ~= lower(name) or done then
    deal = { name = name, text = lower(name), bought = 0, spent = 0, offers = {} }
  end
  visited[deal.text], deal.again = true, nil
  search()
end

-- From a list, while this page is not on screen: it looks for the item once the player opens it.
function B.Suggest(name, count) suggested = { name = name, count = count } end

-- From a list: name, and how many of it are missing. Those in the mail are taken off.
function B.Start(name, count)
  if pending then return end
  suggested = nil
  local mailed = inMail(name)
  deal = nil
  nameBox:SetText(name)
  amountBox:SetText(count and max(0, count - mailed) or "")
  begin(name)
  if deal then
    deal.mailed = mailed
    paint()
  end
end

-- The next item of the page "Quests" that was not looked for yet.
local function startNext()
  for _, item in ipairs(S.Missing()) do
    if not visited[lower(item.name)] then return B.Start(item.name, item.buy) end
  end
  BE.Print("That was everything on the page \"Quests\".")
end

-- ----------------------------------------------------------------- buy --

local GONE, OTHER = {}, {}
for _, name in ipairs({ "ERR_ITEM_NOT_FOUND", "ERR_AUCTION_HIGHER_BID", "ERR_AUCTION_BID_OWN", "ERR_AUCTION_MIN_BID",
  "ERR_AUCTION_BID_INCREMENT", "ERR_AUCTION_DATABASE_ERROR" }) do
  if _G[name] then GONE[_G[name]] = true end
end
for _, name in ipairs({ "ERR_NOT_ENOUGH_MONEY", "ERR_ITEM_MAX_COUNT", "ERR_AUCTION_HOUSE_DISABLED" }) do
  if _G[name] then OTHER[_G[name]] = true end
end

local onAnswer, onError, onMoney

-- The purchase is through, or it is not. gone: because the auction is not there any more.
local function settle(ok, gone)
  local was = pending
  pending = nil
  BE.Cancel("buy.answer")
  BE.Off("CHAT_MSG_SYSTEM", onAnswer)
  BE.Off("UI_INFO_MESSAGE", onAnswer)
  BE.Off("UI_ERROR_MESSAGE", onError)
  BE.Off("PLAYER_MONEY", onMoney)
  local at = was.deal
  at.chosen = nil
  if ok then
    local count = inMail(at.name)
    mail[at.text] = { count = count + was.offer.count, have = GetItemCount(at.name) or 0 }
    at.bought, at.spent, at.gone = at.bought + was.offer.count, at.spent + was.offer.buyout, 0
    at.again = nil
  end
  if ok or gone then remove(at, was.offer) end
  if deal ~= at then return end
  paint()
  BE.After("buy.next", 0.3, function()
    if deal ~= at or pending then return end
    -- the game takes what was bought off the page by itself; if it does not, the page has to be asked for again
    deal.fresh = (GetNumAuctionItems("list")) < was.count
    prepare()
  end)
end

function onAnswer(text)
  if text == ERR_AUCTION_BID_PLACED or text == format(ERR_AUCTION_WON_S, pending.deal.name) then settle(true) end
end

function onError(text)
  if GONE[text] then settle(false, true) elseif OTHER[text] then settle(false) end
end

-- The gold says it for certain.
local function isPaid() return pending.money - GetMoney() == pending.offer.buyout end

function onMoney()
  if isPaid() then settle(true) end
end

local function buy()
  if not deal or pending or deal.waits then return end
  if deal.lost then
    deal.again = nil
    return search()
  end
  local offer = deal.next
  if not offer or not deal.ready or GetTime() < deal.from then return end
  local index = place(offer)
  if not index then                           -- another page is shown by now: bring it up again, for another click
    deal.fresh = false
    return prepare()
  end
  if offer.buyout > GetMoney() then return UIErrorsFrame:AddMessage(ERR_NOT_ENOUGH_MONEY, 1, 0.1, 0.1) end
  pending = { deal = deal, offer = offer, money = GetMoney(), count = (GetNumAuctionItems("list")) }
  deal.ready = false
  BE.On("CHAT_MSG_SYSTEM", onAnswer)
  BE.On("UI_INFO_MESSAGE", onAnswer)
  BE.On("UI_ERROR_MESSAGE", onError)
  BE.On("PLAYER_MONEY", onMoney)
  BE.After("buy.answer", ANSWER_WAIT, function() settle(isPaid()) end)
  PlaceAuctionBid("list", index, offer.buyout)
  paint()
end

-- ---------------------------------------------------------------- page --

local WHY = {
  amount = "You have as many as you wanted.",
  gold = "The next one would go over your gold limit.",
  each = "Nothing left at your price for each.",
  more = "Only bigger stacks than you still want are left.",
  none = "Nobody sells it right now, or only for bids.",
}

local function describe()
  if not deal then return "Type an item, or click one on the page \"Quests\" and come back." end
  local want, most = amount(), gold()
  local text = format("Bought |cffffffff%d%s|r for |cffffffff%s%s|r.", deal.bought, want and " of " .. want or "",
    M.Exact(deal.spent), most and " of " .. M.Exact(most) or "")
  if deal.bought > 0 then
    text = text .. " It comes by mail."
  elseif (deal.mailed or 0) > 0 then
    text = text .. format(" %d more are in your mail.", deal.mailed)
  end
  local below
  if pending and pending.deal == deal then
    below = "Buying ..."
  elseif deal.lost then
    below = "The search was stopped."
  elseif deal.waits then
    below = deal.find.done and "Looking for the next one ..."
      or format("Looking at page %d of %d ...", min(deal.find.page + 1, max(1, deal.find.pages)), max(1, deal.find.pages))
  elseif deal.next then
    local over = want and deal.next.count - (want - deal.bought) or 0
    below = format("Next: %s each.%s", M.Exact(deal.next.each),
      over > 0 and format(" |cffffd100%d more than you still want.|r", over) or "")
    if deal.next.buyout > GetMoney() then below = below .. " |cffff6060You do not have that much gold.|r" end
  else
    below = WHY[deal.why] or ""
  end
  return text .. "\n" .. below
end

-- The auctions, those of the same size and price in one row.
local function rows()
  local groups, order = {}, {}
  for _, offer in ipairs(deal and deal.offers or {}) do
    local key = offer.count .. ":" .. offer.buyout .. (offer.mine and ":mine" or "")
    local group = groups[key]
    if not group then
      group = { offer = offer, times = 0 }
      groups[key] = group
      order[#order + 1] = group
    end
    group.times = group.times + 1
  end
  sort(order, function(a, b)
    if a.offer.each ~= b.offer.each then return a.offer.each < b.offer.each end
    if a.offer.count ~= b.offer.count then return a.offer.count > b.offer.count end
    return a.offer.mine and not b.offer.mine or false
  end)
  local want, now = amount(), deal and not deal.waits and deal.next
  local left = want and deal and want - deal.bought
  for i, group in ipairs(order) do
    local offer = group.offer
    local limit = breaks(offer, left)
    local color = limit and "|cff909090" or "|cffffffff"
    order[i] = {
      cells = { format("%s%d x %d|r%s", color, group.times, offer.count, offer.mine and "  |cff40ff40yours|r" or ""),
        limit and gsub(M.Exact(offer.each, true), "^(.*)$", "|cff909090%1|r") or M.Exact(offer.each),
        limit and gsub(M.Exact(offer.buyout, true), "^(.*)$", "|cff909090%1|r") or M.Exact(offer.buyout) },
      share = now and now.count == offer.count and now.buyout == offer.buyout and not offer.mine and 1 or 0,
      click = not limit and function()
        if pending or not deal or deal.waits then return end
        PlaySound("igMainMenuOptionCheckBoxOn")
        deal.chosen = offer
        prepare()
      end or nil,
      tip = function(tip)
        tip:SetText(format("%d x %d %s", group.times, offer.count, deal.name), 1, 0.82, 0)
        tip:AddDoubleLine("Each", M.Exact(offer.each), 1, 1, 1, 1, 1, 1)
        tip:AddDoubleLine("One auction", M.Exact(offer.buyout), 1, 1, 1, 1, 1, 1)
        if group.times > 1 then
          tip:AddDoubleLine("All of them", M.Exact(offer.buyout * group.times), 1, 1, 1, 1, 1, 1)
        end
        if limit then
          tip:AddLine(limit == "mine" and "You sell these yourself." or "Outside of your limits.", 0.7, 0.7, 0.7)
        else
          UI.Hint("Click: buy one of these next", tip)
        end
      end,
    }
  end
  return order
end

function paint()
  if not page or not page:IsVisible() then return end
  status:SetText(describe())
  local offer, label, active = deal and deal.next, "Buy", false
  if pending then
    label = "Buying ..."
  elseif deal and deal.lost then
    label, active = "Search again", true
  elseif deal and deal.waits then
    label = "Looking ..."
  elseif offer then
    label, active = format("Buy %d for %s", offer.count, M.Exact(offer.buyout)), offer.buyout <= GetMoney()
  end
  button:SetLabel(label)
  button:SetActive(active)
  if label == "Search again" then
    UI.Tip(button, label, "The search was stopped, or the auctions it has found are gone.", "Click: search")
  else
    UI.Tip(button, "Buy", "Buys exactly this auction. Then the next one comes up, the cheapest that is within your limits.",
      "Click: buy this one")
  end
  list:SetData(rows(), true, deal and (deal.waits and "Looking ..." or "Nothing for sale.") or "")
end

-- After a limit was changed.
local function renew()
  if not deal then return paint() end
  deal.chosen = nil
  if pending or deal.waits then return paint() end
  prepare()
end

local function renewSoon() BE.Once("buy.limits", 0.3, renew) end

-- Enter begins the search, wherever it is pressed.
local function box(label, hint, tip, onChanged)
  local field = UI.EditBox(page, 0, hint, onChanged, label)
  field:SetScript("OnEnterPressed", function(self)
    self:ClearFocus()
    begin(nameBox:GetText())
  end)
  UI.Tip(field, gsub(label, ":$", ""), tip)
  return field
end

function B.BuildPage(parent, top)
  page = UI.Page(parent, top)
  nameBox = page:Put(box("Item:", "its full name", "The full name of the item. Click one on the page \"Quests\" "
    .. "before you come here, and it is filled in with the amount you miss.", function() end), 2)
  amountBox = page:Put(box("Amount:", "no limit", "It ends once you have bought that many. The last stack may have more, "
    .. "if that is the cheapest way.", renewSoon))
  goldBox = page:Put(box("Gold:", "no limit", "It never spends more than that on this item. 50 or 50g is gold, 20s is "
    .. "silver.", renewSoon))
  eachBox = page:Put(box("Each:", "any price", "The most you want to pay for one piece, for example 17s 50c.", renewSoon))
  page:Put(UI.Check(page, "Not one more", function() return strict end, function(value)
    strict = value
    renew()
  end, "Leaves out stacks that have more than you still want."))
  UI.Tip(page:Put(UI.Button(page, "Search", 0, function() begin(nameBox:GetText()) end)), "Search",
    "Looks at every auction of this item. Do it again when some time has gone by.", "Click: search")
  UI.Tip(page:Put(UI.Button(page, "Next of my quests", 0, startNext)), "Next of my quests",
    "Looks up the next item of the page \"Quests\" that you have not looked for yet, with the amount you miss.",
    "Click: look it up")
  status = page:Status(3)
  button = page:Put(UI.Button(page, "Buy", 0, buy), 2)
  page:Break()
  list = UI.Table(page, { { "Auctions", x = 6, width = 110 }, { "Each", right = 196, width = 80 },
    { "Buyout", right = 284, width = 80 } }, page.y)
  page.y = page.y - HEAD
  page:Fill(list)
  page.Refresh = paint
  page:SetScript("OnShow", function(self)
    self:Sync()
    BE.On("PLAYER_MONEY", paint)
    paint()
    if suggested and M.IsOpen() then B.Start(suggested.name, suggested.count) end
  end)
  page:SetScript("OnHide", function() BE.Off("PLAYER_MONEY", paint) end)
  return page
end

-- -------------------------------------------------------------- events --

BE.On("AUCTION_HOUSE_CLOSED", function()
  suggested = nil
  if deal then deal.ready, deal.lost = false, true end
end)

BE.On("AUCTION_HOUSE_SHOW", function() visited = {} end)
