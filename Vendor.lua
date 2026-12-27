-- BetterEbon - Vendor goods: which materials merchants sell and for how much, and a list beside the merchant of what
-- is still missing and sold right here.
--
-- A click on a row buys that one item, as many as are missing, and the row says before how many and for how much.
-- Nothing is bought by itself, and nothing that costs more than money.
--
-- What is missing comes from QuestSummary.lua. Prices are noted at every merchant, for its lists.

local _, BE = ...
local UI, Q = BE.UI, BE.Quests
local V = {}
BE.Vendor = V

local ipairs, pairs, tonumber, type, next = ipairs, pairs, tonumber, type, next
local match, gmatch, lower, format = string.match, string.gmatch, string.lower, string.format
local ceil, max, min = math.ceil, math.max, math.min
local GetItemCount, GetItemIcon, GetTime = GetItemCount, GetItemIcon, GetTime

local CALLS = 10            -- purchases sent with one click, each up to a full stack
local ARRIVE = 5            -- seconds in which what was bought should be in the bags
local LINK_TRIES = 4        -- looks at a merchant whose items the client does not know yet

-- Sold by trade vendors without limit, known from the start: no need to pay auction house prices.
local TRADE = {}
for id in gmatch("3371 3372 8925 18256 40411 2320 2321 4291 8343 14341 38426 2880 3466 3857 18567 "
    .. "4470 11291 2678 2692 3713 2604 2605 2324 2325 6260 4340 4341 4342 6261 4289 30817 159 1179 "
    .. "4399 4400 10647 39354 10648 39501 39502 17034 17035", "%d+") do
  TRADE[tonumber(id)] = true
end

local open = false          -- a merchant is open
local offers = {}           -- what he sells for money: [item id] and [lower case name]
                            --   = { id, name, index, price, batch, stock, most }; price is for a batch
local materials             -- [item id] = true for everything in Recipes.lua something is made of
local bought = {}           -- [item id or name] = { at, count }: how many there should be once it has arrived
local side, dock            -- the list, and our icon in the merchant's window
local asked = false         -- opened by hand: it stays, even if there is nothing to buy
local tries = 0

-- -------------------------------------------------------------- prices --

function V.Sells(id) return id ~= nil and (TRADE[id] or BE.db.vendor[id] ~= nil) or false end

-- Copper for one, nil if it was not seen at a merchant yet.
function V.Price(id) return id and BE.db.vendor[id] or nil end

local function notePrices()
  for key, offer in pairs(offers) do
    if key == offer.id and offer.stock < 0 and (materials[key] or TRADE[key]) then
      BE.db.vendor[key] = ceil(offer.price / offer.batch)
    end
  end
end

-- Once, at the first merchant. Then the prices of the open one are noted.
local function collectMaterials()
  if materials then return notePrices() end
  local found, name, data = {}, nil, nil
  BE.Work("vendor.materials", function()
    name, data = next(BE.Recipes, name)
    if not name then
      materials = found
      notePrices()
      BE.Summary.Refresh()
      return true
    end
    if type(data) == "string" then
      for id in gmatch(data, "(%d+)x%d+") do found[tonumber(id)] = true end
    else
      for _, reagent in ipairs(data.reagents) do found[reagent[1]] = true end
    end
    return false
  end)
end

-- ----------------------------------------------------------------- buy --

-- What a purchase would be: pieces, copper, batches, the offer. nil if the open merchant does not sell it.
function V.Quote(id, name, amount)
  if not open or amount <= 0 then return nil end
  local offer = id and offers[id] or name and offers[lower(name)]
  if not offer then return nil end
  local batches = min(ceil(amount / offer.batch), offer.batch > 1 and CALLS or CALLS * offer.most)
  if offer.stock >= 0 then batches = min(batches, offer.stock) end
  if batches <= 0 then return nil end
  return batches * offer.batch, batches * offer.price, batches, offer
end

local read

function V.Buy(id, name, amount)
  local pieces, cost, batches, offer = V.Quote(id, name, amount)
  if not pieces then return end
  local item = offer.id or offer.name
  local count, last = GetItemCount(item) or 0, bought[item]
  -- a second click must not buy again what is still on its way
  if last and GetTime() - last.at < ARRIVE and count < last.count then return end
  local now, _, price, batch = GetMerchantItemInfo(offer.index)
  if now ~= offer.name or price ~= offer.price or batch ~= offer.batch then return read() end
  if cost > GetMoney() then return UIErrorsFrame:AddMessage(ERR_NOT_ENOUGH_MONEY, 1, 0.1, 0.1) end

  bought[item] = { at = GetTime(), count = count + pieces }
  if offer.batch > 1 then
    for _ = 1, batches do BuyMerchantItem(offer.index) end
  else
    while batches > 0 do
      local part = min(batches, offer.most)
      BuyMerchantItem(offer.index, part)
      batches = batches - part
    end
  end
end

-- ---------------------------------------------------------------- list --

local function missing()
  local rows = {}
  for _, item in ipairs(BE.Summary.ToBuy()) do
    item.buy = item.need - item.have
    item.pieces, item.cost = V.Quote(item.id, item.name, item.buy)
    if item.pieces then rows[#rows + 1] = item end
  end
  return rows
end

local function showTip(row)
  local item = row.item
  if not item then return end
  GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
  if item.id then
    GameTooltip:SetHyperlink("item:" .. item.id)
  else
    GameTooltip:SetText(item.name, 1, 0.82, 0)
  end
  GameTooltip:AddLine(" ")
  GameTooltip:AddLine(format("You have %d of %d, the banks included.", item.have, item.need), 0.7, 0.7, 0.7)
  GameTooltip:AddLine("Needed for:", 1, 0.82, 0)
  for _, use in ipairs(item.uses) do GameTooltip:AddLine(use, 1, 1, 1) end
  UI.Hint(format("Click: buy %d for %s", item.pieces, BE.Summary.Coins(item.cost)))
  GameTooltip:Show()
end

local function createRow(row)
  UI.ItemRow(row)
  row:SetScript("OnClick", function(self)
    if not self.item then return end
    PlaySound("igMainMenuOptionCheckBoxOn")
    V.Buy(self.item.id, self.item.name, self.item.buy)
  end)
  row:SetScript("OnEnter", showTip)
  row:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

local function updateRow(row, item)
  UI.FillItemRow(row, item)
  row.icon:SetTexture(item.id and GetItemIcon(item.id) or "Interface\\Icons\\INV_Misc_QuestionMark")
  row.name:SetText(item.name or "...")
  row.note:SetText(format("%d / %d", item.have, item.need))
  row.count:SetText("buy " .. item.pieces)
  row.price:SetText(BE.Summary.Coins(item.cost))
end

local function paint()
  local on = BE.db.summary.vendor
  if dock then dock:SetSelected(on) end
  local rows = open and on and missing() or {}
  if #rows == 0 and not (open and on and asked) then
    if side then side:Hide() end
    return
  end
  if not side then
    side = UI.Side("Your shopping list", createRow, updateRow, function() V.SetEnabled(false) end,
      "Turns the list off. Our icon beside the cross of the merchant's window brings it back.")
  end
  side:Open(MerchantFrame, rows, "Nothing here that you still need.")
  for _, row in ipairs(side.list.rows) do
    if row.item and GameTooltip:IsOwned(row) then showTip(row) end
  end
end

local function buildDock()
  dock = UI.Dock(MerchantFrame, "Your shopping list", "What your quests and your wishlist still need and this merchant "
    .. "sells. It comes up by itself when there is something.", "Click: turn the list on or off", function()
      asked = not (side and side:IsShown())
      V.SetEnabled(asked)
    end)
end

local function refreshSoon()
  if open then BE.Once("vendor.paint", 0.2, paint) end
end

-- ------------------------------------------------------------ merchant --

function read()
  if not open then return end
  local known = true
  offers = {}
  for index = 1, GetMerchantNumItems() do
    local name, _, price, batch, stock, _, extended = GetMerchantItemInfo(index)
    local id = tonumber(match(GetMerchantItemLink(index) or "", "item:(%d+)"))
    if not name or not id then known = false end
    if name and (price or 0) > 0 and not extended then
      local offer = {
        id = id, name = name, index = index, price = price, batch = max(1, batch or 1), stock = stock or -1,
        most = max(1, GetMerchantItemMaxStack(index) or 1),
      }
      offers[lower(name)] = offer
      if id then offers[id] = offer end
    end
  end
  collectMaterials()
  if not known and tries < LINK_TRIES then
    tries = tries + 1
    BE.After("vendor.read", 0.5, read)
  end
  BE.Summary.Refresh()      -- the prices, and what a click does; our own list as well
end

local function onShow()
  if not open then
    open, asked = true, false
    if not dock then buildDock() end
    Q.Open()                -- quests below a collapsed header count, too
    BE.On("BAG_UPDATE", refreshSoon)
    BE.On("QUEST_LOG_UPDATE", refreshSoon)
    if BE.Summary.UsesBoard() then BE.Board.Refresh(60) end
  end
  tries = 0
  BE.Once("vendor.read", 0.1, read)
end

local function onClose()
  if not open then return end
  open, offers, bought = false, {}, {}
  BE.Off("BAG_UPDATE", refreshSoon)
  BE.Off("QUEST_LOG_UPDATE", refreshSoon)
  BE.Cancel("vendor.read")
  BE.Cancel("vendor.paint")
  if side then side:Hide() end
  Q.Close()
  BE.Summary.Refresh()
end

-- /be vendor
function V.IsEnabled() return BE.db.summary.vendor end

function V.SetEnabled(value)
  BE.db.summary.vendor = value
  paint()
end

function V.Toggle()
  V.SetEnabled(not V.IsEnabled())
  BE.PrintState("The shopping list at merchants", V.IsEnabled(), "/be vendor",
    not (side and side:IsShown()) and "It comes up beside a merchant who sells something you still need." or nil)
end

BE.OnReady(function()
  BE.On("MERCHANT_SHOW", onShow)
  BE.On("MERCHANT_UPDATE", function() if open then BE.Once("vendor.read", 0.1, read) end end)
  BE.On("MERCHANT_CLOSED", onClose)
  BE.Summary.Watch(refreshSoon)
end)
