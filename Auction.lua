-- BetterEbon - Auction house: looks through every page of a search, for AuctionBuy.lua and AuctionSell.lua, and scans
-- prices, those of a list of items or of the whole auction house.
--
-- All of this only reads. A scan begins with a click and ends with one, with any other search, or with the window of the
-- auction house. It asks for one page after the other, as soon as the game allows the next question, and through the
-- game's own search: its window shows what we look at. The game could also send everything at once, but so many auctions
-- in one answer can throw the player off the server.
--
-- The prices are kept in QuestSummary.lua, which reads along with every search, whoever has started it.

local _, BE = ...
local UI, S = BE.UI, BE.Summary
local M = {}
BE.Market = M

local ipairs, tonumber, select, pairs = ipairs, tonumber, select, pairs
local lower, gsub, gmatch, match, format = string.lower, string.gsub, string.gmatch, string.match, string.format
local ceil, floor, min, max = math.ceil, math.floor, math.min, math.max
local concat = table.concat
local GetTime, GetItemInfo = GetTime, GetItemInfo

local PAGE_SIZE = 50
local MAX_PAGES = 60                -- of one item
local STEP = 0.1                    -- seconds between two looks for the answer, while there is a question
local NAME_WAIT, NAME_TRIES = 0.25, 6      -- for names the client has to ask for
local ANSWER_WAIT = 15              -- seconds
local ASK_AGAIN = 2                 -- times a scan asks for the same page again before it gives up
local TIME_FROM = 3                 -- pages or items it takes to tell how long the rest will need

local job                   -- what runs right now: { kind, text, page, pages, seen, fn, ... }
                            --   kind: "find" = all auctions of one item; "page" = only one page of them;
                            --     "names" = the prices of a list; "all" = those of the whole auction house
                            --   sent, got, at, tries: the question that is on its way; shown: the text in the search box
                            --   total: how many auctions the search has, known with its first page; since: its start
                            --   lowest, sold: of the whole auction house, by lower case name, see S.AddOffer(); part:
                            --     what is sold on the page that is shown; after: runs once a list has come to its end
local asking = false        -- the question that goes out now is ours
local watchers = {}

-- --------------------------------------------------------------- money --

local COINS = { { 10000, "g", "|cffffd100g|r" }, { 100, "s", "|cffc7c7cfs|r" }, { 1, "c", "|cffeda55fc|r" } }

-- Every coin of it, as whoever pays wants to know: "3g 40s 12c". plain: without colors, for an input box.
function M.Exact(copper, plain)
  local parts = {}
  copper = floor(copper + 0.5)
  for _, coin in ipairs(COINS) do
    local count = floor(copper / coin[1])
    copper = copper - count * coin[1]
    if count > 0 then parts[#parts + 1] = count .. coin[plain and 2 or 3] end
  end
  return #parts > 0 and concat(parts, " ") or 0 .. COINS[3][plain and 2 or 3]
end

local SMALLER = { g = "s", s = "c", c = "c" }

-- What the player has typed: "12g 50s", "12g50", "17s", or "1.5" for gold. nil for nothing.
function M.Copper(text)
  local total, before
  for number, coin in gmatch(lower((gsub(text or "", ",", "."))), "([%d%.]+)%s*([gsc]?)") do
    number = tonumber(number)
    if number then
      if coin == "" then coin = before and SMALLER[before] or "g" end
      before = coin
      total = (total or 0) + number * (coin == "s" and 100 or coin == "c" and 1 or 10000)
    end
  end
  return total and floor(total + 0.5)
end

-- ---------------------------------------------------------------- read --

-- fn runs whenever a search or a scan begins, gets on, or ends.
function M.OnChange(fn) watchers[#watchers + 1] = fn end

local function changed()
  for i = 1, #watchers do watchers[i]() end
end

function M.IsOpen() return AuctionFrame ~= nil and AuctionFrame:IsVisible() and true or false end
function M.IsBusy() return job ~= nil end

-- Whether every auction there is goes by: then QuestSummary.lua leaves the prices to us.
function M.ReadsAll() return job ~= nil and job.kind == "all" end

-- Whether the prices of a list are looked up, and it is the turn of this name.
function M.Asks(name) return job ~= nil and job.kind == "names" and job.text == name end

local function keepLowest(lowest, key, each)
  if not lowest[key] or each < lowest[key] then lowest[key] = each end
end

-- count: how many of them the player could buy.
local function notePrice(index, name, each, count)
  local lowest, part = job.lowest, job.part
  local link = GetAuctionItemLink("list", index)
  local affix, slot = BE.Affixes.Key(link), link and select(9, GetItemInfo(link))
  if affix then keepLowest(lowest, affix, each) end
  -- of gear only what is wanted or what a character has: there are too many names, and each is for sale once
  if not slot or slot == "" or slot == "INVTYPE_BAG" or S.IsWanted(lower(name))
    or BE.Chars.Owns(tonumber(match(link, "item:(%d+)"))) then
    BE.Trade.Seen(lower(name), name, link)
    keepLowest(lowest, lower(name), each)
    if count > 0 then S.AddOffer(part, lower(name), each, count) end
  end
end

-- Reads the page that is shown. Returns whether the client knew everything on it, how many auctions it has, and how many
-- there are in all.
local function readPage()
  local me, count, total = UnitName("player"), GetNumAuctionItems("list")
  local loaded, offers = true, {}
  job.part = {}
  for i = 1, count do
    local name, _, amount, _, _, _, _, _, buyout, _, _, owner = GetAuctionItemInfo("list", i)
    if not name or name == "" then
      loaded = false
    elseif (buyout or 0) > 0 and (amount or 0) > 0 then
      if job.kind == "all" then
        notePrice(i, name, buyout / amount, owner ~= me and amount or 0)
      elseif job.kind == "find" and lower(name) == job.text then
        if job.owners and not owner then loaded = false end
        offers[#offers + 1] = { count = amount, buyout = buyout, each = buyout / amount, page = job.page,
          mine = owner == me }
      end
    end
  end
  job.offers = offers
  return loaded, count, total
end

-- ----------------------------------------------------------------- ask --

local WHY = {
  closed = " The auction house was closed.", other = " Another search came in between.",
  silent = " The auction house does not answer.",
}

local function sayScan(done, why)
  if done.kind == "all" then
    local prices = 0
    for _ in pairs(done.lowest) do prices = prices + 1 end
    BE.Print(why and format("Scan stopped after %d of %d pages.%s The prices it has seen are kept.", done.page,
      done.pages, WHY[why] or "") or format("The whole auction house: %d auctions on %d pages, %d prices. That took %s.",
      done.seen, done.pages, prices, BE.Stats.Time(GetTime() - done.since)))
  else
    local sold = 0
    for i = 1, why and done.i - 1 or #done.names do
      local price = S.PriceOf(done.names[i])
      if price and price[1] > 0 then sold = sold + 1 end
    end
    BE.Print(format("%s %d of %s for sale.", why and "Scan stopped." .. (WHY[why] or "") or "Scan done:", sold,
      BE.Count(#done.names, "item is", "items are")))
    if done.after and not why then done.after() end
  end
end

-- why: what has stopped it; nil if it has come to its end.
local function finish(why)
  local done = job
  job = nil
  BE.Cancel("auction.step")
  if done.kind == "all" then S.StoreScan(done.lowest, done.sold, not why) end
  if done.kind == "all" and not why then BE.db.summary.scanTook = floor(GetTime() - done.since) end
  if done.fn then
    if done.find then done.find.done, done.find.stopped = true, why end
    done.fn(done.find, why)
  elseif why ~= "replaced" then
    sayScan(done, why)
  end
  changed()
end

-- Through the fields of the game's own search, so that its window shows it and its buttons go on from there.
local function ask()
  if not job.shown or job.page == 0 then
    AuctionFrameBrowse_Reset(BrowseResetButton)
    BrowseName:SetText(job.text)
    FauxScrollFrame_SetOffset(BrowseScrollFrame, 0)
  end
  AuctionFrameBrowse.page = job.page
  job.shown = BrowseName:GetText()
  job.sent, job.got, job.at, job.tries = true, false, GetTime(), 0
  asking = true
  BE.Safe(AuctionFrameBrowse_Search)
  asking = false
  job.again = AuctionFrameBrowse.page ~= job.page       -- after another search the game begins with the first page
end

-- On to the next page or the next item. False at the end.
local function advance()
  if job.kind == "page" then return false end
  if job.page + 1 < job.pages then
    job.page = job.page + 1
    return true
  end
  local name = job.names and job.names[job.i + 1]
  if not name then return false end
  job.i, job.text, job.page = job.i + 1, lower(name), 0
  return true
end

local step

local function wait(seconds) BE.After("auction.step", seconds or STEP, step) end

function step()
  if not job then return end
  if not M.IsOpen() then return finish("closed") end
  if job.sent then
    if not job.got or not CanSendAuctionQuery("list") then
      if GetTime() - job.at <= ANSWER_WAIT then return wait() end
      job.lost = (job.lost or 0) + 1
      if job.fn or job.lost > ASK_AGAIN then return finish("silent") end
      job.sent, job.at = false, GetTime()
      return wait()
    end
    job.lost = nil
    if not job.again then
      local loaded, count, total = readPage()
      if not loaded and job.tries < NAME_TRIES then
        job.tries = job.tries + 1
        return wait(NAME_WAIT)
      end
      if job.tries > 0 then S.ReadPage() end              -- it could not count what had no name yet
      S.AddOffers(job.sold, job.part)
      job.seen, job.total, job.pages = job.seen + count, total, count > 0 and ceil(total / PAGE_SIZE) or 0
      if job.kind ~= "all" then job.pages = min(job.pages, MAX_PAGES) end
      if job.find then
        local offers = job.find.offers
        for _, offer in ipairs(job.offers) do offers[#offers + 1] = offer end
        job.find.page, job.find.pages = job.page + 1, job.pages
      end
      if not advance() then return finish() end
      local now = job
      if job.find then job.fn(job.find) end
      changed()
      if job ~= now then return end
    end
    job.sent = false
  end
  -- the player types something of their own
  if job.shown and BrowseName:GetText() ~= job.shown then return finish("other") end
  if CanSendAuctionQuery("list") then
    ask()
  elseif job.lost and GetTime() - job.at > ANSWER_WAIT then
    return finish("silent")
  end
  wait()
end

local function start(new)
  if job then finish("replaced") end
  job = new
  job.page, job.pages, job.seen, job.since = job.page or 0, 1, 0, GetTime()
  job.sold, job.part = {}, {}
  wait(0)
  changed()
end

-- Looks for every auction of an item with a buyout. fn(find) runs after each page and at the end. find: { offers, page,
-- pages, done, stopped = why it did not get to the end }; an offer: { count, buyout, each, page, mine }.
-- owners: it matters which of them are ours.
function M.Find(name, fn, owners)
  local find = { offers = {}, page = 0, pages = 1 }
  start({ kind = "find", text = lower(name), fn = fn, find = find, owners = owners })
  return find
end

-- Shows one page of the auctions of an item. fn(nil, why): it is there, or why not.
function M.Page(name, page, fn) start({ kind = "page", text = lower(name), page = page, fn = fn }) end

function M.Stop()
  if job then finish("stopped") end
end

-- ---------------------------------------------------------------- scan --

-- after: runs once every one of them was looked up.
function M.ScanNames(names, after)
  if #names == 0 then return BE.Print("Nothing to scan: the list is empty.") end
  start({ kind = "names", names = names, i = 1, text = lower(names[1]), after = after })
end

function M.ScanAll() start({ kind = "all", text = "", lowest = {} }) end

-- How far the scan is: how many pages or items it is through with, and of how many; nil without one. How many pages there
-- are comes with the first one, until then it is 0.
local function progress()
  if not job or job.fn then return nil end
  if job.names then return job.i - 1, #job.names end
  return job.page, job.total and job.pages or 0
end

local function minutes(seconds)
  return seconds < 60 and "less than a minute" or format("about %d min", ceil(seconds / 60))
end

-- How many seconds the rest of the scan takes, going by what it has done so far; nil while that says too little.
local function timeLeft()
  local done, all = progress()
  if not done or done < TIME_FROM or all == 0 then return nil end
  return (GetTime() - job.since) / done * (all - done)
end

-- The lines of the button's tooltip that change.
local function addProgress()
  local done, all = progress()
  if not done or all == 0 then return end
  if job.names then
    GameTooltip:AddLine(format("Item %d of %d: %s", done + 1, all, job.names[job.i]), 1, 0.82, 0)
  else
    GameTooltip:AddLine(format("Page %d of %d, %d auctions in all", done + 1, all, job.total), 1, 0.82, 0)
  end
  GameTooltip:AddDoubleLine("Going on for", minutes(GetTime() - job.since), 0.7, 0.7, 0.7, 1, 1, 1)
  local left = timeLeft()
  if left then GameTooltip:AddDoubleLine("Time left", minutes(left), 0.7, 0.7, 0.7, 1, 1, 1) end
end

local menu

local function openMenu(button)
  if menu and menu:IsShown() then return menu:Hide() end
  if not menu then
    menu = UI.Menu("BetterEbonScan", "Scan prices of", 190)
    local function add(label, tip, run)          -- it begins with the click
      local choice = menu:Put(UI.Button(menu, label, 0, function()
        menu:Hide()
        run()
      end))
      UI.Tip(choice, label, tip, "Click: scan it")
      return choice
    end
    add("What you still need", "Everything on the page \"Quests\", ready made and as materials. Then it shows the "
      .. "cheapest way.", S.ScanQuests)
    add("What is in your bags", "Everything you could sell. The page \"Sell\" shows the prices.",
      function() BE.Sell.Names(M.ScanNames) end)
    add("What your characters have", "Everything in the bags and banks of all of them that could be sold. "
      .. "\"Valuables\" on the page \"Characters\" shows what it is worth.", function() M.ScanNames(BE.Chars.Names()) end)
    local whole = add("The whole auction house", "Page by page, which can take some minutes. You can go on with "
      .. "something else, but a search of yours ends it. Of gear, only affixes and what your characters have count.",
      M.ScanAll)
    whole.tipMore = function()
      local took = BE.db.summary.scanTook
      if took then GameTooltip:AddDoubleLine("The last one took", minutes(took), 0.7, 0.7, 0.7, 1, 1, 1) end
    end
    menu:SetHeight(33 + 4 * 25)
  end
  menu:ClearAllPoints()
  menu:SetPoint("BOTTOMRIGHT", button, "TOPRIGHT", 0, 4)
  GameTooltip:Hide()
  menu:Show()
end

-- A button that begins a scan with run(button), and stops the one that is running. label, text and hint: for the time
-- without one; onPaint(button): after its label has changed.
local function scanButton(parent, label, text, hint, run, onPaint)
  local button = UI.Button(parent, "", 90, function(self)
    if progress() then M.Stop() else run(self) end
  end)
  button.tipMore = addProgress
  local function paint()
    local done, all = progress()
    if done then
      local left = timeLeft()
      button:SetLabel("Stop  |cff909090" .. (all > 0 and format("%d / %d", done + 1, all) or "...") .. "|r"
        .. (left and (left < 60 and "  < 1 min" or format("  ~%d min", ceil(left / 60))) or ""))
      UI.Tip(button, "Scan", "It asks for one page after the other. What it has seen is kept.", "Click: stop it")
    else
      button:SetLabel(label)
      UI.Tip(button, label, text, hint)
    end
    if onPaint then onPaint(button) end
    if GameTooltip:IsOwned(button) then button:GetScript("OnEnter")(button) end      -- it is read right now
  end
  M.OnChange(paint)
  paint()
  return button
end

-- In the lower right corner of the list beside the auction house, with a menu of what to scan.
function M.BuildScan(parent)
  local button = scanButton(parent, "Scan prices", "Searches one item after the other and remembers what they cost. It "
    .. "buys nothing.", "Click: choose what", openMenu, function(self)
      self:SetWidth(max(90, self.text:GetStringWidth() + 16))
    end)
  button:SetHeight(18)
  button:SetPoint("BOTTOMRIGHT", -UI.PAD, 4)
end

-- On the page "Quests".
function M.QuestScan(page)
  return scanButton(page, "Scan quests", "Looks up what your quests want at the auction house, ready made and all the "
    .. "materials for it, with prices and how many there are. Then this page shows the cheapest way that is possible: "
    .. "what to buy, and what to craft. It buys nothing.", "Click: begin", S.ScanQuests)
end

-- -------------------------------------------------------------- events --

BE.OnReady(function()
  BE.On("AUCTION_ITEM_LIST_UPDATE", function()
    if job and job.sent then job.got = true end
  end)
  BE.On("AUCTION_HOUSE_CLOSED", function()
    if job then finish("closed") end
  end)
  hooksecurefunc("QueryAuctionItems", function()
    if job and not asking then finish("other") end
  end)
end)
