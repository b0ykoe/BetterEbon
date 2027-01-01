-- BetterEbon - Selling at the auction house: the page "Sell" of the list beside it.
--
-- It lists what is in the bags and can be sold. A click on an item puts it into the game's own form, looks at what
-- others ask for it, and fills in stacks and prices, which the player can still change there. A second click, on a
-- button that says before how many and for how much, creates the auctions: all stacks of this one item, the way the
-- game's own button does it. Of several picked items the next one comes into the form by itself after that, and waits
-- there: each item is posted by a click of its own, never without one.
--
-- The price is never filled in below what the player has set for the item, nor below what a merchant pays.

local _, BE = ...
local UI, S, M = BE.UI, BE.Summary, BE.Market
local L = {}
BE.Sell = L

local ipairs = ipairs
local lower, match, gsub, format = string.lower, string.match, string.gsub, string.format
local min, max, floor, ceil, sort = math.min, math.max, math.floor, math.ceil, table.sort
local GetItemInfo, GetContainerItemLink, GetContainerItemInfo = GetItemInfo, GetContainerItemLink, GetContainerItemInfo

local CUT = 0.05            -- what the auction house keeps of a sale
local POST_WAIT = 8         -- seconds without a sign from the server
local NEXT_WAIT = 0.6       -- seconds until the next picked item, and before its button works: nobody clicks unseen
local PER_ITEM = 1          -- the game's form: prices for one piece, not for a stack
local COPPER, CUSTOM = -1, -2       -- cfg.below, if it is not percent
local TIMES = { { 1, AUCTION_DURATION_ONE }, { 2, AUCTION_DURATION_TWO }, { 3, AUCTION_DURATION_THREE } }

local cfg                   -- our settings, set at login
local page, list, status, button, side, leastBox, cutBox
local items = {}            -- what is in the bags and can be sold, see readBags
local item                  -- the one in the form, one of these with more:
                            --   find: the search for it; other, mine: the lowest price of others and of ours, for one
                            --   old: the last price known before; size, each: what we have filled in; why: see WHY
                            --   queued: it came up by itself; fresh: just now, so its button does not work yet
local picked = {}           -- [lower case item name] = true: to be sold one after the other
local upNext                -- the one of them that comes up by itself
local coming                -- true between two of them
local posting               -- what is being posted: { name, key, size, number, done }
local last                  -- a line about the one before

-- ---------------------------------------------------------------- bags --

-- What a merchant would have to pay less than, so that selling here brings more.
local function floorOf(one) return ceil(one.vendor / (1 - CUT)) end

local function known(price)
  if not price then return nil end
  return price[1] > 0 and price[1] or price[4]
end

-- { name, key, icon, quality, count, stack = the most in one, vendor = copper for one, affix, gear, bag, slot }: the
-- names as the auction house writes them, with the affix.
local function readBags()
  local found, byName = {}, {}
  for bag = 0, NUM_BAG_SLOTS do
    for slot = 1, GetContainerNumSlots(bag) do
      local link = GetContainerItemLink(bag, slot)
      local name = link and match(link, "%[(.-)%]")
      if name and not BE.IsBound(bag, slot, link) then
        local _, count = GetContainerItemInfo(bag, slot)
        local one = byName[name]
        if not one then
          local _, _, quality, _, _, _, _, stack, equip, icon, vendor = GetItemInfo(link)
          one = { name = name, key = lower(name), icon = icon, quality = quality or 1, count = 0, stack = stack or 1,
            vendor = vendor or 0, affix = BE.Affixes.Key(link), bag = bag, slot = slot,
            gear = (equip or "") ~= "" and equip ~= "INVTYPE_BAG" }
          byName[name] = one
          found[#found + 1] = one
        end
        one.count = one.count + max(1, count or 1)
      end
    end
  end
  for _, one in ipairs(found) do
    one.each = known(S.PriceOf(one.name))
    one.worth = max(one.each or 0, one.vendor) * one.count
  end
  sort(found, function(a, b)
    if a.worth ~= b.worth then return a.worth > b.worth end
    return a.name < b.name
  end)
  return found
end

-- How many are picked, besides the one in the form.
local function waitingItems()
  local count = 0
  for _, one in ipairs(items) do
    if picked[one.key] and not (item and item.key == one.key) then count = count + 1 end
  end
  return count
end

-- The names of all of them, for a scan.
function L.Names(fn)
  local names = {}
  for i, one in ipairs(readBags()) do names[i] = one.name end
  fn(names)
end

-- --------------------------------------------------------------- price --

local WHY = {
  below = "Filled in %s each, %s below the cheapest.",
  same = "Filled in %s each, like the cheapest.",
  cut = "Filled in %s each. Type into \"Less\" what to take off.",
  much = "Filled in %s each: \"Less\" is more than it costs.",
  mine = "Filled in %s each, like your own auctions.",
  old = "Filled in %s each, what it cost the last time.",
  affix = "Filled in %s each, what its affix costs.",
  least = "Filled in %s each, your lowest price.",
  vendor = "Filled in %s each, so it brings more than a merchant.",
}

-- What the player has typed into "Less": percent and copper for one piece, one of them 0. nil if it is neither.
local function readCut(text)
  if match(text, "%%") then
    local percent = tonumber((gsub(match(text, "[%d%.,]+") or "", ",", ".")))
    if percent and percent > 0 and percent < 100 then return percent, 0 end
    return nil
  end
  local copper = M.Copper(text)
  if copper and copper > 0 then return 0, copper end
end

-- What is as much below the cheapest offer as the player wants, and why.
local function undercut(cheapest)
  local percent, copper = cfg.below, 0
  if percent == COPPER then
    percent, copper = 0, 1
  elseif percent == CUSTOM then
    percent, copper = readCut(cfg.cut)
    if not percent then return cheapest, "cut" end
    if copper >= cheapest then return cheapest, "much" end
  end
  if percent == 0 and copper == 0 then return cheapest, "same" end
  return min(ceil(cheapest) - 1, cheapest * (1 - percent / 100) - copper), "below"
end

-- What to ask for one piece, and why; nil if nothing is known.
local function suggest()
  local each, why
  if item.mine and (not item.other or item.mine <= item.other) then
    each, why = floor(item.mine + 0.5), "mine"             -- never below ourselves
  elseif item.other then
    each, why = undercut(item.other)
    each = max(1, floor(each))
  elseif item.old then
    each, why = item.old, "old"
  elseif item.affix then
    each, why = known(S.PriceOf(item.affix)), "affix"
  end
  local least, vendor = cfg.least[item.key] or 0, floorOf(item)
  if (each or 0) < least and least >= vendor then return least, "least" end
  if each and each < vendor then return vendor, "vendor" end
  return each, why
end

-- ---------------------------------------------------------------- form --

local paint, refresh, goOn

-- What the form says right now: pieces in a stack, stacks, copper for one stack.
local function readForm()
  local size, number = AuctionsStackSizeEntry:GetNumber(), AuctionsNumStacksEntry:GetNumber()
  local buyout = MoneyInputFrame_GetCopper(BuyoutPrice)
  if AuctionFrameAuctions.priceType == PER_ITEM then buyout = buyout * size end
  return size, number, buyout
end

local function fillPrice()
  item.each, item.why = suggest()
  if not item.each then return end
  AuctionFrameAuctions.priceType = PER_ITEM
  UIDropDownMenu_SetSelectedValue(PriceDropDown, PER_ITEM)
  UIDropDownMenu_SetText(PriceDropDown, AUCTION_PRICE_PER_ITEM)
  MoneyInputFrame_SetCopper(StartPrice, item.each)
  MoneyInputFrame_SetCopper(BuyoutPrice, item.each)
end

-- The size of a stack for every item that has not been posted in another one.
local function usualSize(one) return min(cfg.size or one.stack, one.stack) end

-- As many stacks as the player wants, or as there are pieces for.
local function fillStacks()
  item.size = min(cfg.stack[item.key] or usualSize(item), item.stack, item.count)
  local most = floor(item.count / item.size)
  if item.gear then most = 1 end                -- the game could take a piece with another affix for the second one
  AuctionsStackSizeEntry:SetNumber(item.size)
  AuctionsNumStacksEntry:SetNumber(min(cfg.number or most, most))
end

-- After one of the two settings for them was changed.
local function stacksAgain()
  if item and GetAuctionSellItemInfo() and not posting then fillStacks() end
  paint()
end

-- The form and the page show the same time.
local function setTime(time)
  cfg.time = time
  AuctionFrameAuctions.duration = time
  UIDropDownMenu_SetSelectedValue(DurationDropDown, time)
  UIDropDownMenu_SetText(DurationDropDown, TIMES[time][2])
  UpdateDeposit()
end

-- After a setting was changed: again, unless the player has typed a price of their own.
local function fillAgain()
  if item and item.find and item.find.done and not posting then
    local size, _, buyout = readForm()
    if buyout == (item.each or 0) * size then fillPrice() end
  end
  paint()
end

local function look()
  local mine = item
  mine.find, mine.failed, mine.other, mine.mine = nil, false, nil, nil
  mine.find = M.Find(mine.name, function(find, why)
    if item ~= mine or mine.find ~= find then return end
    if find.done then
      mine.failed = why ~= nil
      for _, offer in ipairs(find.offers) do
        local whose = offer.mine and "mine" or "other"
        if not mine[whose] or offer.each < mine[whose] then mine[whose] = offer.each end
      end
      fillPrice()
      if mine.queued then
        if not mine.each and not mine.failed and waitingItems() > 0 then
          BE.Print(format("No price is known for %s, it is left out.", mine.name))
          picked[mine.key] = nil
          BE.After("sell.next", 0.1, goOn)
        else
          mine.fresh = true
          BE.After("sell.fresh", NEXT_WAIT, function()
            mine.fresh = false
            paint()
          end)
        end
      end
    end
    paint()
  end, true)
end

-- Something has come into the game's sell slot, through a click here or by the player's own hand, or it has gone.
local function onSlot()
  if posting or not page:IsVisible() then return end
  local name, _, _, _, _, _, _, stack, total = GetAuctionSellItemInfo()
  if not name then
    item = nil
    leastBox:SetText("")
    return refresh()
  end
  local key, before = lower(name), item
  item = nil
  items = readBags()
  for _, one in ipairs(items) do
    if one.key == key then item = one end
  end
  if not item then return paint() end
  item.stack, item.count = max(1, stack or item.stack), max(1, min(item.count, total or item.count))
  item.queued = upNext == key
  last = nil
  fillStacks()
  local least = cfg.least[key]
  leastBox:SetText(least and M.Exact(least, true) or "")
  item.old = before and before.key == key and before.old or item.each
  item.each = nil
  look()
  refresh()
end

local function onSlotSoon() BE.After("sell.slot", 0.05, onSlot) end

-- The page has come up: what the player has typed into the form for the same item stays.
local function onPage()
  local name = GetAuctionSellItemInfo()
  if name and item and item.key == lower(name) then return paint() end
  onSlotSoon()
end

local function emptyForm()
  ClearCursor()
  if not GetAuctionSellItemInfo() then return end
  ClickAuctionSellItemButton()
  ClearCursor()
end

-- A click on an item of the list: into the form with it. queued: it was picked, and it is its turn.
local function choose(one, queued)
  if posting or not M.IsOpen() then return end
  upNext, coming = queued and one.key or nil, false
  BE.Cancel("sell.next")
  if not AuctionFrameAuctions:IsVisible() then AuctionFrameTab_OnClick(AuctionFrameTab3) end
  if item and item.key == one.key and GetAuctionSellItemInfo() then return onSlotSoon() end      -- look again
  emptyForm()
  PickupContainerItem(one.bag, one.slot)
  ClickAuctionSellItemButton()
  ClearCursor()
  onSlotSoon()
end

-- ---------------------------------------------------------------- pick --

-- Puts the next picked item into the form, the most valuable first. That posts nothing.
function goOn()
  coming = false
  if posting or not M.IsOpen() or not page:IsVisible() then return end
  items = readBags()
  for _, one in ipairs(items) do
    if picked[one.key] then return choose(one, true) end
  end
end

local function skip()
  if posting then return end
  picked[item.key] = nil
  if waitingItems() > 0 then return goOn() end
  upNext = nil
  emptyForm()
  onSlotSoon()
end

-- Everything with a price that brings more than a merchant.
local function pickAll()
  local any = false
  for _, one in ipairs(items) do
    if one.each and one.each >= floorOf(one) then picked[one.key], any = true, true end
  end
  if not any then
    BE.Print("Nothing here has a price that beats a merchant. \"Scan prices\" can look up what is in your bags.")
  end
  refresh()
end

local function pick(key, on)
  picked[key] = on or nil
  refresh()
end

-- Ctrl + click on an item in the bags. Alt + click is taken: it locks the slot in the bags of the server.
local function onBagClick(self, mouse)
  if mouse ~= "LeftButton" or not IsControlKeyDown() or IsShiftKeyDown() or IsAltKeyDown() then return end
  if not page:IsVisible() then return end
  local bag, slot = self:GetParent():GetID(), self:GetID()
  local link = bag >= 0 and bag <= NUM_BAG_SLOTS and GetContainerItemLink(bag, slot)
  local name = link and match(link, "%[(.-)%]")
  if not name then return end
  local key = lower(name)
  for _, one in ipairs(items) do
    if one.key == key then
      PlaySound("igMainMenuOptionCheckBoxOn")
      return pick(key, not picked[key])
    end
  end
  BE.Print(format("%s cannot be sold here.", link))
end

-- ---------------------------------------------------------------- post --

local ERRORS = {}
for _, name in ipairs({ "ERR_AUCTION_BAG", "ERR_AUCTION_BOUND_ITEM", "ERR_AUCTION_CONJURED_ITEM", "ERR_AUCTION_LOOT_ITEM",
  "ERR_AUCTION_DATABASE_ERROR", "ERR_AUCTION_ENOUGH_ITEMS", "ERR_AUCTION_HOUSE_DISABLED", "ERR_NOT_ENOUGH_MONEY",
  "ERR_AUCTION_LIMITED_DURATION_ITEM", "ERR_AUCTION_QUEST_ITEM", "ERR_AUCTION_REPAIR_ITEM", "ERR_ITEM_NOT_FOUND",
  "ERR_AUCTION_USED_CHARGES", "ERR_AUCTION_WRAPPED_ITEM" }) do
  if _G[name] then ERRORS[_G[name]] = true end
end

local onCreated, onProgress, onFailure, onError

-- why: what the game has said against it.
local function settle(why)
  local was = posting
  posting, item, upNext = nil, nil, nil
  BE.Cancel("sell.posted")
  BE.Off("CHAT_MSG_SYSTEM", onCreated)
  BE.Off("AUCTION_MULTISELL_UPDATE", onProgress)
  BE.Off("AUCTION_MULTISELL_FAILURE", onFailure)
  BE.Off("UI_ERROR_MESSAGE", onError)
  if was.done >= was.number then
    picked[was.key] = nil
    if waitingItems() > 0 then
      coming = true
      BE.After("sell.next", NEXT_WAIT, goOn)
    end
    last = format("|cff40ff40Posted %d x %d %s.|r", was.number, was.size, was.name)
  else
    last = format("|cffff6060%d of %d stacks of %s posted.|r %s", was.done, was.number, was.name, why
      or "Click it again for the rest.")
  end
  leastBox:SetText("")
  BE.After("sell.slot", 0.5, onSlot)           -- by then the game has emptied the slot, unless something is left in it
  refresh()
end

local function onSign() BE.After("sell.posted", POST_WAIT, settle) end

local function advance(done)
  posting.done = max(posting.done, done)
  if posting.done >= posting.number then return settle() end
  onSign()
  paint()
end

function onCreated(text)
  if text ~= ERR_AUCTION_STARTED then return end
  posting.created = posting.created + 1
  advance(posting.created)
end

function onProgress(done) advance(done or 0) end

function onFailure() settle() end

function onError(text)
  if ERRORS[text] then settle(text) end
end

-- Whether the button may be clicked, else what is in the way.
local function check()
  if posting then return false, format("Posting %d of %d ...", min(posting.done + 1, posting.number), posting.number) end
  if not item then
    local count = waitingItems()
    if count == 0 then return false, "Post" end
    if coming then return false, "Next ..." end
    return true, count == 1 and "Start with the picked item" or format("Start with the %d picked items", count)
  end
  if not item.find or not item.find.done then return false, "Looking ..." end
  local size, number, buyout = readForm()
  if size == 0 or number == 0 then return false, "Type how many" end
  if buyout == 0 then return false, "Type a buyout price" end
  if buyout < (cfg.least[item.key] or 0) * size then return false, "Below your lowest price" end
  if CalculateAuctionDeposit(AuctionFrameAuctions.duration, size * number) > GetMoney() then
    return false, "Not enough gold for the deposit"
  end
  if AuctionsCreateAuctionButton:IsEnabled() ~= 1 then return false, "The form is not complete" end
  if size == 1 then
    return not item.fresh, format("Post %d for %s%s", number, M.Exact(buyout), number > 1 and " each" or "")
  end
  return not item.fresh, format("Post %d x %d for %s a stack", number, size, M.Exact(buyout))
end

local function post()
  if not check() then return end
  if not item then return goOn() end
  local name = GetAuctionSellItemInfo()
  if not name or lower(name) ~= item.key then return onSlotSoon() end
  local size, number = readForm()
  if size ~= item.size then cfg.stack[item.key] = size ~= usualSize(item) and size or nil end    -- typed into the form
  posting = { name = item.name, key = item.key, size = size, number = number, done = 0, created = 0 }
  BE.On("CHAT_MSG_SYSTEM", onCreated)
  BE.On("AUCTION_MULTISELL_UPDATE", onProgress)
  BE.On("AUCTION_MULTISELL_FAILURE", onFailure)
  BE.On("UI_ERROR_MESSAGE", onError)
  onSign()
  AuctionsCreateAuctionButton_OnClick()
  paint()
end

-- ---------------------------------------------------------------- page --

local function describe()
  if posting then return format("Posting %d x %d %s.", posting.number, posting.size, posting.name) end
  if not item then
    return (last and last .. "\n" or "") .. "Click an item to sell it. Tick several, also with Ctrl + click in your "
      .. "bags, to sell one after the other."
  end
  local find, text = item.find, nil
  if not find or not find.done then
    return format("%s\nLooking at page %d of %d ...", item.name, find and min(find.page + 1, max(1, find.pages)) or 1,
      find and max(1, find.pages) or 1)
  end
  if item.other or item.mine then
    local cheapest, pieces = min(item.other or item.mine, item.mine or item.other), 0
    for _, offer in ipairs(find.offers) do
      if offer.each <= cheapest * 1.05 then pieces = pieces + offer.count end
    end
    text = format("Cheapest: |cffffffff%s|r each, %d at about that.", M.Exact(cheapest), pieces)
  else
    text = "Nobody sells it right now."
  end
  if item.failed then text = text .. " |cffffd100Not all pages were seen.|r" end
  text = text .. "\n" .. (item.each
    and format(WHY[item.why], M.Exact(item.each), M.Exact(max(1, (item.other or 0) - item.each)))
    or "No price is known: type one into the form.")
  local size, number, buyout = readForm()
  if size > 0 and number > 0 and buyout > 0 then
    if buyout * (1 - CUT) < item.vendor * size then
      text = text .. format("\n|cffff6060A merchant pays more: %s each.|r", M.Exact(item.vendor))
    else
      text = text .. format("\nDeposit %s. You get %s if all is sold.",
        M.Exact(CalculateAuctionDeposit(AuctionFrameAuctions.duration, size * number)),
        M.Exact(buyout * number * (1 - CUT)))
    end
  end
  local count = waitingItems()
  if count > 0 then text = text .. format("\n|cffffd100%d more picked after this one.|r", count) end
  return text
end

-- What the small button beside "Post" does right now: its name, the click, and its tooltip.
local SIDES = {
  skip = { "Skip", skip, "Leaves this item out and goes on with the next one you have picked.", "Click: skip it" },
  none = { "Pick none", function()
    picked = {}
    refresh()
  end, "Takes back the check of every item in the list below.", "Click: pick none" },
  all = { "Pick all", pickAll, "Everything that has a price and brings more than a merchant pays. Then each comes into "
    .. "the form one after the other, and you post it or skip it.", "Click: pick them" },
}

local function sideNow()
  return SIDES[item and picked[item.key] and "skip" or waitingItems() > 0 and "none" or "all"]
end

function paint()
  if not page or not page:IsVisible() then return end
  local ready, label = check()
  status:SetText(describe())
  button:SetLabel(label)
  button:SetActive(ready)
  local does = sideNow()
  side:SetLabel(does[1])
  side:SetActive(not posting)
  UI.Tip(side, does[1], does[3], does[4])
end

function refresh()
  if not page or not page:IsVisible() then return end
  items = readBags()
  list:SetData(items, true, "Nothing in your bags can be sold here.")
  paint()
end

local function refreshSoon() BE.Once("sell.bags", 0.2, refresh) end
local function paintSoon() BE.Once("sell.form", 0.05, paint) end

local function createRow(row)
  UI.ItemRow(row)
  row.priced = true
  row.icon:SetPoint("LEFT", 26, 0)
  row.check = UI.CheckMark(row, 22)
  row.check:SetPoint("LEFT", 2, 0)
  row.check:SetScript("OnClick", function(self)
    PlaySound("igMainMenuOptionCheckBoxOn")
    if row.item then pick(row.item.key, self:GetChecked() and true or false) end
  end)
  row.check:SetScript("OnEnter", function() row:GetScript("OnEnter")(row) end)          -- the tooltip of the row says what it does
  row.check:SetScript("OnLeave", function() GameTooltip:Hide() end)
  row:SetScript("OnClick", function(self)
    if not self.item then return end
    PlaySound("igMainMenuOptionCheckBoxOn")
    choose(self.item)
  end)
  row:SetScript("OnEnter", function(self)
    local one = self.item
    if not one then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetBagItem(one.bag, one.slot)
    GameTooltip:AddLine(" ")
    local price = S.PriceOf(one.name)
    if price and price[1] > 0 then
      GameTooltip:AddDoubleLine("Auction house, each", M.Exact(price[1]), 1, 1, 1, 1, 1, 1)
    elseif price and price[4] then
      GameTooltip:AddDoubleLine("Nobody sells it. It was, each", M.Exact(price[4]), 1, 1, 1, 1, 1, 1)
    end
    BE.Trade.AddLines(GameTooltip, one.name)
    local affix = one.affix and known(S.PriceOf(one.affix))
    if affix then GameTooltip:AddDoubleLine("Anything with its affix", M.Exact(affix), 1, 1, 1, 1, 1, 1) end
    if one.vendor > 0 then
      GameTooltip:AddDoubleLine("Merchant, each", M.Exact(one.vendor), 1, 1, 1, 1, 1, 1)
    end
    if cfg.stack[one.key] then
      GameTooltip:AddDoubleLine("Your stacks of it", cfg.stack[one.key], 1, 1, 1, 1, 1, 1)
    end
    if cfg.least[one.key] then
      GameTooltip:AddDoubleLine("Your lowest price, each", M.Exact(cfg.least[one.key]), 1, 1, 1, 1, 1, 1)
    end
    UI.Hint("Click: into the form with it, and see what others ask")
    UI.Hint("Its box, or Ctrl + click in your bags: pick it, to sell several one after the other")
    GameTooltip:Show()
  end)
  row:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

local function updateRow(row, one)
  local note
  if item and item.key == one.key then
    note = "|cffffd100in the form|r"
  elseif one.each and one.each < floorOf(one) then
    note = "|cffff6060a merchant pays more|r"
  elseif one.each then
    note = "together about " .. S.Coins(one.each * one.count)
  else
    note = "no price yet"
  end
  one.note = note
  UI.FillItemRow(row, one)
  row.name:SetPoint("TOPLEFT", 60, -3)
  row.note:SetPoint("TOPLEFT", 60, -19)
  row.check:SetChecked(picked[one.key] and true or false)
  row.icon:SetTexture(one.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
  row.count:SetText(one.count)
  row.price:SetText(S.PriceText(S.PriceOf(one.name)))
  row.name:SetText((ITEM_QUALITY_COLORS[one.quality] or ITEM_QUALITY_COLORS[1]).hex .. one.name .. "|r")
end

local BELOW = {
  { 0, "the same" }, { COPPER, "1 copper less" }, { 1, "1% less" }, { 5, "5% less" }, { CUSTOM, "custom" },
}

-- Puts something into a box without that counting as typed by the player.
local function show(box, text)
  box.last = text
  box:SetText(text)
end

-- A box for a number that is kept for all items. key: where, in cfg.
local function numberBox(label, hint, key, tip, onTyped)
  local box = UI.EditBox(page, 0, hint, function(text)
    local number = tonumber(text)
    cfg[key] = number and number > 0 and number or nil
    if onTyped then onTyped() end
    BE.After("sell.stacks", 0.5, stacksAgain)
  end, label .. ":")
  box:SetNumeric(true)
  box:SetMaxLetters(4)
  UI.Tip(box, label, tip)
  show(box, cfg[key] and tostring(cfg[key]) or "")
  return page:Put(box, 2)
end

function L.BuildPage(parent, top)
  page = UI.Page(parent, top, 4)
  page:Put(UI.Choice(page, "Price: ", 0, BELOW, function() return cfg.below end, function(value)
    cfg.below = value
    page:Sync()
    if value == CUSTOM and cfg.cut == "" then cutBox:SetFocus() end
    fillAgain()
  end, "What is filled in, next to the cheapest offer of somebody else. It never goes below your own auctions. "
    .. "\"custom\" takes off what you type into \"Less\"."), 2)
  cutBox = UI.EditBox(page, 0, "10% or 50s", function(text)
    cfg.cut = text
    if text ~= "" then cfg.below = CUSTOM end
    page:Sync()
    BE.After("sell.cut", 0.5, fillAgain)
  end, "Less:")
  function cutBox:Sync() self:SetAlpha(cfg.below == CUSTOM and 1 or 0.5) end
  UI.Tip(cutBox, "Less", "How much below the cheapest offer you want to be, for one piece: percent, for example 10%, or "
    .. "coins, for example 50s or 1g 20s. A number alone is gold. Typing here sets the price to \"custom\".")
  page:Put(cutBox, 2)
  show(cutBox, cfg.cut)
  numberBox("Stacks", "all", "number", "How many stacks are filled in at most, for example 10. With fewer pieces in your "
    .. "bags it is as many as they make. Gear is always one at a time.")
  numberBox("Size", "biggest", "size", "How many pieces go into a stack, for example 20. An item you have posted in "
    .. "another size through the form keeps that one, until you type here while it is in the form.", function()
    if item then cfg.stack[item.key] = nil end
  end)
  leastBox = page:Put(UI.EditBox(page, 0, "any", function(text)
    if not item then return end
    local least = M.Copper(text)
    cfg.least[item.key] = least and least > 0 and least or nil
    BE.Once("sell.least", 0.3, fillAgain)
  end, "Lowest:"), 2)
  UI.Tip(leastBox, "Lowest price", "The least you want for one piece of this item, for example 17s 50c. It is "
    .. "remembered, and nothing is posted below it.")
  page:Put(UI.Choice(page, "Time: ", 0, TIMES, function() return AuctionFrameAuctions.duration end, setTime,
    "How long the auctions run. It is remembered. The longer, the higher the deposit."), 2)
  if AuctionFrameAuctions.duration ~= cfg.time then setTime(cfg.time) end
  status = page:Status(5)
  button = page:Put(UI.Button(page, "Post", 0, post), 3)
  UI.Tip(button, "Post", "Creates the auctions the way the form on the left says. You can still change everything there: "
    .. "stacks, prices and how long. Of several picked items the next one comes up after that, for a click of its own.",
    "Click: post this one")
  side = page:Put(UI.Button(page, "", 0, function() sideNow()[2]() end))
  list = page:Fill(UI.List(page, 34, createRow, updateRow))
  page.Refresh = refresh
  S.Watch(refreshSoon)                               -- new prices

  hooksecurefunc("UpdateDeposit", paintSoon)         -- stacks and duration
  hooksecurefunc("ContainerFrameItemButton_OnModifiedClick", onBagClick)
  hooksecurefunc("DurationDropDown_OnClick", function()
    cfg.time = AuctionFrameAuctions.duration
    page:Sync()
  end)
  for _, coin in ipairs({ "Gold", "Silver", "Copper" }) do
    _G["BuyoutPrice" .. coin]:HookScript("OnTextChanged", paintSoon)
    _G["StartPrice" .. coin]:HookScript("OnTextChanged", paintSoon)
  end

  page:SetScript("OnShow", function(self)
    self:Sync()
    BE.On("BAG_UPDATE", refreshSoon)
    BE.On("NEW_AUCTION_UPDATE", onSlotSoon)
    refresh()
    onPage()
  end)
  page:SetScript("OnHide", function()
    BE.Off("BAG_UPDATE", refreshSoon)
    BE.Off("NEW_AUCTION_UPDATE", onSlotSoon)
  end)
  return page
end

-- -------------------------------------------------------------- events --

BE.OnReady(function() cfg = BE.db.sell end)

BE.On("AUCTION_HOUSE_SHOW", BE.ForgetBound)

BE.On("AUCTION_HOUSE_CLOSED", function()
  if posting then settle("The auction house was closed.") end
  BE.Cancel("sell.next")
  item, last, coming = nil, nil, false
end)
