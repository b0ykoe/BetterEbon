-- BetterEbon - Clean Up Bags: sells, destroys or breaks down what the player has marked.
--
-- Three pages with the same list. A click marks an item, for this character and for good: the next one of it is marked as
-- well. It is marked for one of the three, never for two.
--
-- "Sell" lists what a merchant buys. There, one click sells every marked stack, one after the other, from the page or from
-- the button below his window. Both say before what that is.
--
-- "Destroy" lists everything, what is worth nothing first. One click opens a window with all that is marked, and only its
-- button destroys it, exactly what it has named. If the bags or the marks have changed meanwhile, it asks again.
--
-- "Break Down" lists what this character can mill, prospect or disenchant. BreakDown.lua knows what that is, and has the
-- button that does it; the list, the marks and what is protected are from here.
--
-- reasonOf() says what is protected: no page offers it, and there is no way around that here. Everything is looked at
-- once more right before it is sold or destroyed.

local _, BE = ...
local UI, A, S, Q = BE.UI, BE.Affixes, BE.Summary, BE.Quests
local C = {}
BE.Clean = C

local ipairs, pairs, tonumber, type, select, setmetatable = ipairs, pairs, tonumber, type, select, setmetatable
local match, lower, format = string.match, string.lower, string.format
local max, min, sort = math.max, math.min, table.sort
local GetItemInfo, GetContainerItemLink, GetContainerItemInfo = GetItemInfo, GetContainerItemLink, GetContainerItemInfo

local SELL, DESTROY, BREAK, KEEP = 1, 2, 3, -1      -- the marks of the player
local MARKED = { [SELL] = "marked to be sold", [DESTROY] = "marked to be destroyed", [BREAK] = "marked to be broken down" }
local HINTS = { [SELL] = "Click: mark it, to be sold at a merchant", [DESTROY] = "Click: mark it, to be destroyed",
  [BREAK] = "Click: mark it, to be broken down" }
local EPIC = 4
local LEGENDARY = 5         -- the merchants of the server do not take these in bulk either
local HEARTHSTONE = 6948
local QUEST = select(12, GetAuctionItemClasses())
local STEP = 0.15           -- seconds between two stacks: the server drops clients that flood it
local SETTLE = 1            -- seconds after the last one until we look at what is gone
local BUYBACK = 12          -- what a merchant keeps to buy back
local SHOWN = 15            -- stacks in a tooltip
local KEY = "item:(%d+:%-?%d+:%-?%d+:%-?%d+:%-?%d+:%-?%d+:%-?%d+)"      -- item, enchantment, four gems, affix

local QUALITIES = { { -1, "all" }, { 0, "poor" }, { 1, "common" }, { 2, "uncommon" }, { 3, "rare" }, { 4, "epic" } }

local cfg                   -- our settings, set at login
local marks                 -- this character's: key of an item -> SELL, DESTROY, BREAK or KEEP
local sellPage, destroyPage, breakPage
local button                -- the one below the merchant's window
local open = false          -- a merchant is there
local watching = 0          -- how many of the pages, the merchant and the bar of BreakDown.lua want to know about the bags
local stacks = {}           -- what lies in the bags, see readBags
local toSell, toDestroy, toBreak = {}, {}, {}       -- the marked ones of them
local worth = 0             -- copper for all that is to be sold
local run                   -- while it sells or destroys: { mark = which of the two, list, at, ending, reason }

-- ----------------------------------------------------------- protected --

-- The places in the bags that are locked in the server's own bags.
local function lockedPlaces()
  local dragon = DragonUI
  if type(dragon) ~= "table" or not dragon.IsModuleEnabled or not dragon:IsModuleEnabled("bagsort") then return {} end
  return dragon:GetModuleConfig("bagsort").lockedSlots or {}
end

-- What the player has protected from the server's own junk sale: [item id] = true.
local function neverSold()
  local scrap = type(ProjectEbonholdDB) == "table" and ProjectEbonholdDB.scrap
  return type(scrap) == "table" and scrap.neverSell or {}
end

-- [item id] = true for what belongs to a set of the game's equipment manager.
local function setItems()
  local ids = {}
  if not GetEquipmentSetItemIDs then return ids end
  for i = 1, GetNumEquipmentSets() do
    for _, id in pairs(GetEquipmentSetItemIDs((GetEquipmentSetInfo(i))) or {}) do ids[id] = true end
  end
  return ids
end

-- [affix family] = the rank that is learned; nil as long as the server's list is not there.
local function learnedRanks()
  local families, ranks = A.Families(), {}
  if #families == 0 then return nil end
  for _, family in ipairs(families) do ranks[family.id] = family.known end
  return ranks
end

-- Bought for something else than money a short time ago: it can still be given back for that.
local function canReturn(bag, slot)
  local money, honor, arena, items, left = GetContainerItemPurchaseInfo(bag, slot)
  return left ~= nil and (money or 0) + (honor or 0) + (arena or 0) + (items or 0) > 0
end

-- Why a stack is left alone, nil if nothing speaks against it. wanted: a quest or the wishlist counts on it.
local function reasonOf(stack, kind, facts, wanted)
  if marks[stack.key] == KEEP then return "you want to keep it" end
  if not kind then return "the game does not know it yet" end
  if facts.locked[stack.bag .. ":" .. stack.slot] then return "its place in your bags is locked" end
  if facts.never[stack.id] then return "you have protected it with Alt + click in your bags" end
  if stack.id == HEARTHSTONE then return "your way home" end
  if stack.quality >= LEGENDARY then return "legendary or an heirloom" end
  local isQuest, starts = GetContainerItemQuestInfo(stack.bag, stack.slot)
  if kind == QUEST or isQuest or starts then return "it belongs to a quest" end
  if wanted then return "your quests or your wishlist need it" end
  if facts.sets[stack.id] then return "part of an equipment set" end
  if A.Random(stack.link) > 0 then
    if not facts.learned then return "the server's list of affixes is not there yet" end
    local affix = A.Of(stack.link)
    if affix and affix.rank > (facts.learned[affix.familyId] or 0) then
      return format("you have not learned its affix, %s", A.NameOf(affix))
    end
  end
  if canReturn(stack.bag, stack.slot) then return "you can still give it back for what it cost" end
end

-- ---------------------------------------------------------------- bags --

-- Copper for one at the auction house, the item or its affix, whatever brings more; 0 if that is not known or it is bound.
local function auctionPrice(bag, slot, link, name)
  local best = 0
  for _, key in ipairs({ name, A.Key(link) }) do
    local price = S.PriceOf(key)
    best = max(best, price and (price[1] > 0 and price[1] or price[4]) or 0)
  end
  return best > 0 and not BE.IsBound(bag, slot, link) and best or 0
end

-- { bag, slot, link, id, key, name, icon, quality, count, vendor = copper for one at a merchant, each = the same at the
-- auction house, worth = all of it at the better one of them, why = see reasonOf, how and no = what it can be broken down
-- by, and why not right now, see BE.Break.HowOf }. key: the item with its affix, enchantment and gems, so that the mark of a
-- plain one never counts for one the player has improved.
local function readBags()
  local found, left = {}, {}
  local needed = S.Needed()
  local facts = { locked = lockedPlaces(), never = neverSold(), sets = setItems(), learned = learnedRanks() }
  for bag = 0, NUM_BAG_SLOTS do
    for slot = 1, GetContainerNumSlots(bag) do
      local link = GetContainerItemLink(bag, slot)
      local id = link and tonumber(match(link, "item:(%d+)"))
      if id then
        local _, _, quality, _, _, kind, _, _, _, icon, vendor = GetItemInfo(link)
        local texture, count = GetContainerItemInfo(bag, slot)
        local name = match(link, "%[(.-)%]") or "?"
        local stack = { bag = bag, slot = slot, link = link, id = id, key = match(link, KEY) or link, name = name,
          text = lower(name), icon = icon or texture, quality = quality or 0, count = max(1, count or 1),
          vendor = vendor or 0, each = auctionPrice(bag, slot, link, name) }
        stack.worth = max(stack.vendor, stack.each) * stack.count
        -- only as many as are needed; what is left over is free
        left[id] = left[id] or needed[id] or needed[stack.text] or 0
        local wanted = left[id] > 0
        left[id] = left[id] - stack.count
        stack.why = reasonOf(stack, kind, facts, wanted)
        stack.how, stack.no = BE.Break.HowOf(stack, kind)
        found[#found + 1] = stack
      end
    end
  end
  return found
end

local function look()
  stacks, toSell, toDestroy, toBreak, worth = readBags(), {}, {}, {}, 0
  for _, stack in ipairs(stacks) do
    local mark = not stack.why and marks[stack.key]
    if mark == SELL and stack.vendor > 0 then
      toSell[#toSell + 1] = stack
      worth = worth + stack.vendor * stack.count
    elseif mark == DESTROY then
      toDestroy[#toDestroy + 1] = stack
    elseif mark == BREAK and stack.how and not stack.no then
      toBreak[#toBreak + 1] = stack
    end
  end
end

-- Whether a stack still lies where it was seen, and whether the game holds it back right now.
local function isThere(stack)
  local _, count, locked = GetContainerItemInfo(stack.bag, stack.slot)
  return GetContainerItemLink(stack.bag, stack.slot) == stack.link and max(1, count or 1) == stack.count, locked
end

local function anyMarked()
  for _, mark in pairs(marks) do
    if mark == SELL then return true end
  end
  return false
end

-- ----------------------------------------------------------------- run --
-- Sells or destroys a list of stacks, one after the other.

local paintButtons

local function atMerchant() return open and MerchantFrame:IsShown() and true or false end

local function finish()
  local list, reason, selling = run.list, run.reason, run.mark == SELL
  local gone, copper = 0, 0
  for _, stack in ipairs(list) do
    if stack.sent and not isThere(stack) then
      gone, copper = gone + 1, copper + stack.vendor * stack.count
    end
  end
  run = nil
  local text = selling and "Nothing was sold." or "Nothing was destroyed."
  if gone > 0 then
    text = selling and format("Sold %s for %s.", BE.Count(gone, "stack"), S.Coins(copper))
      or format("Destroyed %s.", BE.Count(gone, "stack"))
  end
  if gone < #list then
    text = format("%s %d of %d are still in your bags: %s", text, #list - gone, #list,
      reason or selling and "the merchant did not take them." or "the server did not allow it.")
  end
  BE.Print(text)
  paintButtons()
  C.Refresh()
end

-- The last one is on its way: look at the bags once the server has answered.
local function endRun(reason)
  if run.ending then return end
  run.ending, run.reason = true, reason
  BE.After("clean.run", SETTLE, finish)
  paintButtons()
end

-- Onto the cursor and away with it, but only if it is really this one.
local function destroy(stack)
  PickupContainerItem(stack.bag, stack.slot)
  local kind, id = GetCursorInfo()
  local right = kind == "item" and id == stack.id
  if right then DeleteCursorItem() end
  ClearCursor()
  return right
end

local function step()
  if not run or run.ending then return end
  -- away from a merchant the call that sells would use the item instead
  if run.mark == SELL and not atMerchant() then return endRun("you left the merchant.") end
  if GetCursorInfo() or SpellIsTargeting() then return endRun("you hold something.") end
  run.at = run.at + 1
  local stack = run.list[run.at]
  if not stack then return endRun() end
  local there, locked = isThere(stack)
  if there and not locked and marks[stack.key] == run.mark then
    if run.mark == SELL then
      UseContainerItem(stack.bag, stack.slot)
      stack.sent = true
    else
      stack.sent = destroy(stack)
    end
  end
  paintButtons()
  BE.After("clean.run", STEP, step)
end

local function start(mark, list)
  run = { mark = mark, list = list, at = 0 }
  step()
end

-- A second click on the button of a run stops it. Returns whether there is one, of whatever kind.
local function stopRun(mark)
  if run and run.mark == mark then endRun("you stopped it.") end
  return run ~= nil
end

-- One click for everything that is marked to be sold.
local function onSell()
  if stopRun(SELL) then return end
  if not atMerchant() then
    local vendor = S.Toolbelt("vendor", "OpenMerchant")
    if vendor then return vendor() end
    return BE.Print("Go to a merchant, then a click sells what you have marked.")
  end
  local count, copper = #toSell, worth
  look()
  -- never something else than the button said
  if #toSell == 0 or #toSell ~= count or worth ~= copper then return C.Refresh() end
  start(SELL, toSell)
end

-- ---------------------------------------------------------------- rows --

local function fits(stack, terms)
  return (cfg.quality < 0 or stack.quality == cfg.quality) and BE.HasAll(stack.text, terms)
end

-- One row for each item, however many stacks there are of it: total = pieces, places = stacks, sum = what all of it is
-- worth. An item has two rows, if the quests need only a part of it.
local function join(list)
  local rows, byKey = {}, {}
  for _, stack in ipairs(list) do
    local key = stack.key .. (stack.why or "")
    local row = byKey[key]
    if not row then
      row = setmetatable({ total = 0, places = 0, sum = 0 }, { __index = stack })
      byKey[key] = row
      rows[#rows + 1] = row
    end
    row.total, row.places, row.sum = row.total + stack.count, row.places + 1, row.sum + stack.worth
  end
  return rows
end

local function byQuality(a, b)
  if a.quality ~= b.quality then return a.quality < b.quality end
  if a.name ~= b.name then return a.name < b.name end
  if a.key ~= b.key then return a.key < b.key end
  return (a.why or "") < (b.why or "")
end

local function cheapFirst(a, b)
  if a.sum ~= b.sum then return a.sum < b.sum end
  return byQuality(a, b)
end

local function dearFirst(a, b)
  if a.sum ~= b.sum then return a.sum > b.sum end
  return byQuality(a, b)
end

-- Whether a stack belongs on the page for this mark.
local function isFor(stack, mark)
  if mark == SELL then return stack.vendor > 0 end
  return mark == DESTROY or stack.how ~= nil
end

local function pageRows(mark, terms)
  local shown, nothing, free, kept, rows = {}, {}, {}, {}, {}
  local byKind = {}                     -- for the page "Break Down": [one of its kinds] = its rows
  for _, kind in ipairs(BE.Break.KINDS) do byKind[kind] = {} end
  for _, stack in ipairs(stacks) do
    if isFor(stack, mark) and fits(stack, terms) then shown[#shown + 1] = stack end
  end
  for _, row in ipairs(join(shown)) do
    local group = row.why and kept or mark == BREAK and byKind[row.how] or row.worth == 0 and nothing or free
    group[#group + 1] = row
  end
  local function add(title, note, list, order)
    if #list == 0 then return end
    sort(list, order)
    rows[#rows + 1] = { header = title, note = note }
    for _, row in ipairs(list) do rows[#rows + 1] = row end
  end
  add("Worth nothing", "no merchant buys it, and no price at the auction house is known", nothing, byQuality)
  if mark == BREAK then
    for _, kind in ipairs(BE.Break.KINDS) do add(kind.title, kind.about, byKind[kind], byQuality) end
  elseif mark == SELL then
    add("In your bags", "click what the merchant shall get", free, byQuality)
  else
    add("Worth something", "the cheapest first; most of it a merchant would buy", free, cheapFirst)
  end
  add("Protected", "left alone here, point at one to see why", kept, byQuality)
  return rows
end

local function priceNote(item)
  if item.each > item.vendor then
    return format("|cffffd100auction house: %s%s|r", S.Coins(item.each), item.total > 1 and " each" or "")
  end
  return item.places > 1 and BE.Count(item.places, "stack") or ""
end

local function noteOf(item, mark)
  if item.why then return item.why end
  local other = marks[item.key]
  if other and other ~= mark then return MARKED[other] end
  if mark == BREAK then return BE.Break.NoteOf(item, priceNote(item)) end
  return priceNote(item)
end

local function fillRow(row, item, note, copper)
  row.icon:SetTexture(item.icon)
  row.name:SetText(item.link)
  row.note:SetText(note)
  row.count:SetText(item.total > 1 and "x" .. item.total or "")
  row.price:SetText(copper > 0 and S.Coins(copper) or "|cff909090nothing|r")
end

local function showTip(row)
  local item, mark = row.item, row.mark
  if not item or item.header then return end
  GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
  GameTooltip:SetBagItem(item.bag, item.slot)
  if mark then                          -- not in the question before destroying
    GameTooltip:AddLine(" ")
    if item.why then
      GameTooltip:AddLine("Protected: " .. item.why .. ".", 1, 0.55, 0.25, true)
    else
      UI.Hint(marks[item.key] == mark and "Click: take the mark back" or HINTS[mark])
    end
    UI.Hint(marks[item.key] == KEEP and "Right click: no longer protect it" or "Right click: always keep it")
    UI.Hint("Shift click: link it in the chat")
  end
  GameTooltip:Show()
end

local function hideTip() GameTooltip:Hide() end

local function onRow(row, mouse)
  local item, mark = row.item, row.mark
  if not item or item.header then return end
  if mouse == "RightButton" then
    mark = KEEP
  elseif IsModifiedClick() then
    return HandleModifiedItemClick(item.link)
  elseif item.why then
    return
  end
  PlaySound("igMainMenuOptionCheckBoxOn")
  marks[item.key] = marks[item.key] ~= mark and mark or nil
  C.Refresh()
end

local function createRow(row)
  UI.ItemRow(row)
  row:SetScript("OnEnter", showTip)
  row:SetScript("OnLeave", hideTip)
end

local function buildList(page, mark)
  return UI.List(page, 34, function(row)
    createRow(row)
    row.mark = mark
    row.check = mark == DESTROY and UI.AbandonMark(row) or UI.CheckMark(row)
    row.check:SetPoint("RIGHT", -5, 0)
    row.check:EnableMouse(false)
    row.count:ClearAllPoints()
    row.count:SetPoint("TOPRIGHT", -34, -3)
    row.price:ClearAllPoints()
    row.price:SetPoint("TOPRIGHT", -34, -19)
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    row:SetScript("OnClick", onRow)
  end, function(row, item)
    UI.Show(row.check, not item.header and not item.why)
    if UI.FillItemRow(row, item) then return end
    fillRow(row, item, noteOf(item, mark), mark == SELL and item.vendor * item.total or item.sum)
    row.check:SetChecked(marks[item.key] == mark)
  end)
end

-- ------------------------------------------------------------ question --
-- Before anything is destroyed: a window with all of it, the most valuable first.

local dialog

local function sameStacks(a, b)
  if #a ~= #b then return false end
  for i, one in ipairs(a) do
    local two = b[i]
    if one.bag ~= two.bag or one.slot ~= two.slot or one.link ~= two.link or one.count ~= two.count then return false end
  end
  return true
end

local ask

-- Destroys exactly what the window has named, or asks again.
local function onYes()
  local named = dialog.items
  dialog:Hide()
  if run then return end
  look()
  if sameStacks(named, toDestroy) then return start(DESTROY, toDestroy) end
  BE.Print("Your bags or your marks have changed, nothing was destroyed.")
  C.Refresh()
  if #toDestroy > 0 then ask() end
end

local function buildDialog()
  dialog = UI.Window("BetterEbonDestroyDialog", "Destroy what is marked", 440, 420)
  dialog:SetFrameStrata("FULLSCREEN_DIALOG")           -- above the page it belongs to
  dialog.text = UI.Text(dialog, "GameFontHighlight")
  dialog.text:SetPoint("TOPLEFT", UI.PAD, -UI.TOP - 4)
  dialog.text:SetPoint("TOPRIGHT", -UI.PAD, -UI.TOP - 4)
  dialog.list = UI.List(dialog, 34, createRow, function(row, item)
    UI.FillItemRow(row, item)
    fillRow(row, item, priceNote(item), item.sum)
  end)
  dialog.list:SetPoint("TOPLEFT", UI.PAD, -84)
  dialog.list:SetPoint("BOTTOMRIGHT", -UI.PAD, UI.FOOT + UI.LINE)
  dialog.yes = UI.Button(dialog, "", 205, onYes)
  dialog.yes:SetPoint("BOTTOMLEFT", UI.PAD, UI.FOOT)
  UI.Tip(dialog.yes, "Destroy all", "Destroys every stack of this list, one after the other. Nobody can bring them back.",
    "Click: destroy them")
  dialog.no = UI.Button(dialog, "Cancel", 205, function() dialog:Hide() end)
  dialog.no:SetPoint("BOTTOMRIGHT", -UI.PAD, UI.FOOT)
  UI.Tip(dialog.no, "Cancel", "Nothing is destroyed, and your marks stay.", "Click: close this window")
end

function ask()
  if not dialog then buildDialog() end
  local rows, sum = join(toDestroy), 0
  sort(rows, dearFirst)
  for _, row in ipairs(rows) do sum = sum + row.sum end
  dialog.items = toDestroy
  dialog.text:SetText(format("Destroy %s%s?\n|cffff6060Nothing brings them back.|r", BE.Count(#toDestroy, "stack"),
    sum > 0 and format(", worth about %s,", S.Coins(sum)) or ""))
  dialog.yes:SetLabel(format("Destroy all (%d)", #toDestroy))
  dialog:Show()
  dialog.list:SetData(rows)
end

local function onDestroy()
  if stopRun(DESTROY) then return end
  look()
  if #toDestroy > 0 then ask() end
  C.Refresh()
end

-- ------------------------------------------------------------- refresh --

-- The label of a button while its run goes on.
local function runLabel(mark)
  if not run or run.mark ~= mark then return nil end
  if run.ending then return mark == SELL and "Selling ..." or "Destroying ..." end
  return format("Stop (%d / %d)", run.at, #run.list)
end

function paintButtons()
  local selling, destroying = runLabel(SELL), runLabel(DESTROY)
  local count = #toSell
  if button then
    button:SetLabel(selling or count > 0 and format("Sell marked (%d)", count) or "Clean up bags")
    button:SetSelected(selling ~= nil or count > 0)
    button:SetActive(not destroying)
    button.tipTitle = (selling or count > 0) and "Sell marked" or "Clean up bags"
    button.tipHint = selling and "Click: stop" or count > 0 and "Click: sell all of it\nRight click: choose what to sell"
      or "Click: choose what to sell"
  end
  if sellPage then
    local act, vendor = sellPage.act, count > 0 and not atMerchant() and S.Toolbelt("vendor", "OpenMerchant") ~= nil
    act:SetLabel(selling or vendor and "Open vendor" or format("Sell marked (%d)", count))
    act:SetActive(selling ~= nil or not run and count > 0 and (vendor or atMerchant()))
    act.tipHint = selling and "Click: stop" or count == 0 and "Mark something in the list first"
      or vendor and "Click: open the vendor of your Toolbelt" or atMerchant() and "Click: sell all of it"
      or "You need a merchant for it"
  end
  if destroyPage then
    local act = destroyPage.act
    act:SetLabel(destroying or format("Destroy marked (%d)", #toDestroy))
    act:SetActive(destroying ~= nil or not run and #toDestroy > 0)
    act.tipHint = destroying and "Click: stop" or #toDestroy == 0 and "Mark something in the list first"
      or "Click: show the list, and ask"
  end
  if breakPage then
    local act, shown = breakPage.act, BE.Break.IsOpen()
    act:SetLabel(shown and "Hide the bar" or "Show the bar")
    act:SetSelected(shown)
    act:SetActive(shown or #toBreak > 0)
    act.tipTitle = shown and "Hide the bar" or "Show the bar"
    act.tipHint = shown and "Click: hide it" or #toBreak == 0 and "Mark something in the list first"
      or "Click: show it, and close this window"
  end
  BE.Break.Paint(toBreak)
end

-- reset: back to the top of the list.
function C.Refresh(reset)
  for _, page in pairs({ sellPage, destroyPage, breakPage }) do
    if page:IsVisible() then return page:Refresh(reset) end
  end
  local breaking = BE.Break.IsOpen()
  if not (breaking or open and button and cfg.button) then return end
  if breaking or anyMarked() then look() else toSell, worth = {}, 0 end
  paintButtons()
end

local function refreshSoon()
  if watching > 0 then BE.Once("clean.refresh", 0.3, C.Refresh) end
end

-- Quests below a collapsed header count, too: they are open as long as somebody looks.
local function watch()
  watching = watching + 1
  if watching > 1 then return end
  Q.Open()
  A.Ensure()
  BE.ForgetBound()
  BE.Break.Forget()
  BE.On("BAG_UPDATE", refreshSoon)
  BE.On("QUEST_LOG_UPDATE", refreshSoon)
end

local function unwatch()
  watching = watching - 1
  if watching > 0 then return end
  BE.Off("BAG_UPDATE", refreshSoon)
  BE.Off("QUEST_LOG_UPDATE", refreshSoon)
  BE.Cancel("clean.refresh")
  Q.Close()
end

-- --------------------------------------------------------------- pages --

local SELL_TEXT = "Sells every stack you have marked for this character, one after the other. What is protected stays. You can "
  .. "buy things back at the merchant until you leave."

-- What a click would sell, for the tooltip of both buttons.
local function addMarked()
  if run or #toSell == 0 then return end
  GameTooltip:AddLine(" ")
  for i = 1, min(#toSell, SHOWN) do
    local stack = toSell[i]
    GameTooltip:AddDoubleLine(stack.count > 1 and format("%s x%d", stack.link, stack.count) or stack.link,
      S.Coins(stack.vendor * stack.count), 1, 1, 1, 1, 1, 1)
  end
  if #toSell > SHOWN then GameTooltip:AddLine(format("and %d more", #toSell - SHOWN), 0.7, 0.7, 0.7) end
  GameTooltip:AddDoubleLine("All of it", S.Coins(worth), 1, 0.82, 0, 1, 1, 1)
  if #toSell > BUYBACK then
    GameTooltip:AddLine(format("A merchant keeps only the last %d to buy back.", BUYBACK), 1, 0.55, 0.25, true)
  end
end

-- The pages are the same but for their mark. all: the name and the tooltip of the button that marks many, and which rows
-- it takes; act: the same for the one that does it, and its click; status() -> the line above the list; more(page): puts
-- other controls below these.
local function buildPage(parent, top, mark, all, act, status, empty, more)
  local page = UI.Page(parent, top)
  local terms, timer = {}, "clean.search" .. mark
  page:Put(UI.EditBox(page, 0, "Search name", function(text)
    terms = BE.ParseSearch(text)
    BE.After(timer, 0.1, function()
      if page:IsVisible() then page:Refresh(true) end
    end)
  end))
  page:Put(UI.Choice(page, "Quality: ", 0, QUALITIES, function() return cfg.quality end, function(value)
    cfg.quality = value
    page:Refresh(true)
  end, "Only items of this quality, on all tabs. What you have marked counts in any case."))
  local many = page:Put(UI.Button(page, all[1], 0, function()
    for _, row in ipairs(page.list.data) do
      if not row.header and not row.why and not marks[row.key] and all[3](row) then marks[row.key] = mark end
    end
    C.Refresh()
  end))
  UI.Tip(many, all[1], all[2], "Click: mark them")
  local none = page:Put(UI.Button(page, "Unmark all", 0, function()
    for key, one in pairs(marks) do
      if one == mark then marks[key] = nil end
    end
    C.Refresh()
  end))
  UI.Tip(none, "Unmark all", "Takes back every mark of this tab, also of items that are not in the bags right now. What you "
    .. "always keep stays protected.", "Click: take them back")
  page.act = page:Put(UI.Button(page, "", 0, act[3]))
  UI.Tip(page.act, act[1], act[2])
  if more then more(page) end
  local line = page:Status(2)
  page.list = page:Fill(buildList(page, mark))

  function page:Refresh(reset)
    look()
    self:Sync()
    self.list:SetData(pageRows(mark, terms), not reset, empty)
    self.list:RefreshTip(showTip)
    line:SetText(status() .. "\n|cff909090A mark stays for this character: the next one of the same item is marked, too.|r")
    paintButtons()
  end

  local shown = false
  page:SetScript("OnShow", function()
    if shown then return end
    shown = true
    watch()
  end)
  page:SetScript("OnHide", function()
    if not shown then return end
    shown = false
    BE.Cancel(timer)
    if dialog then dialog:Hide() end
    unwatch()
  end)
  return page
end

function C.BuildPage(parent, top)
  sellPage = buildPage(parent, top, SELL,
    { "Mark all shown", "Marks everything the search and the quality leave in the list, but not what is known to bring more at the "
      .. "auction house.", function(row) return row.each <= row.vendor end },
    { "Sell marked", SELL_TEXT, onSell },
    function()
      if #toSell == 0 then return "Nothing in your bags is marked to be sold." end
      return format("|cffffd100Marked: %s for %s|r%s", BE.Count(#toSell, "stack"), S.Coins(worth),
        atMerchant() and "" or ", to be sold at the next merchant with a click")
    end, "Nothing in your bags that a merchant buys and that fits.")
  sellPage.act.tipMore = addMarked
  return sellPage
end

function C.BuildDestroy(parent, top)
  destroyPage = buildPage(parent, top, DESTROY,
    { "Mark worthless", "Marks what the search and the quality leave below \"Worth nothing\": no merchant buys it, and no price "
      .. "at the auction house is known.", function(row) return row.worth == 0 end },
    { "Destroy marked", "Destroys every stack you have marked for this character, one after the other. Before that a window "
      .. "lists all of them and asks. What is protected stays.", onDestroy },
    function()
      if #toDestroy == 0 then return "Nothing in your bags is marked to be destroyed." end
      return format("|cffff6060Marked: %s to be destroyed.|r You see the list before it happens.", BE.Count(#toDestroy, "stack"))
    end, "Nothing in your bags fits.")
  return destroyPage
end

function C.BuildBreak(parent, top)
  breakPage = buildPage(parent, top, BREAK,
    { "Mark all shown", "Marks everything the search and the quality leave in the list, but no epic gear: that takes a click on "
      .. "each.", function(row) return not row.no and (row.how.takes > 1 or row.quality < EPIC) end },
    { "Show the bar", "A bar on the screen with one button. It names what comes next of all you have marked, and each click on "
      .. "it, each press of your key or turn of the mouse wheel does one step. The game does not let an addon go on by itself. "
      .. "What is protected stays.", function()
      local shown = BE.Break.IsOpen()
      BE.Break.SetOpen(not shown)
      if not shown and BE.Break.IsOpen() then BE.TogglePage("breakdown") end        -- the bar would lie behind it
    end },
    function()
      local text = BE.Break.Status(toBreak)
      if not text then return "Nothing in your bags is marked to be broken down." end
      return format("|cffffd100Marked: %s|r, one click for each", text)
    end, "Nothing in your bags that this character can mill, prospect or disenchant, and that fits.",
    function(page) page:Put(BE.Break.KeyButton(page)) end)
  return breakPage
end

-- ------------------------------------------------------ for BreakDown.lua --

C.Watch, C.Unwatch, C.IsThere = watch, unwatch, isThere

function C.Unmark(key)
  marks[key] = nil
  C.Refresh()
end

-- ------------------------------------------------------------ merchant --

local function buildButton()
  if button then return end
  button = UI.GameButton(MerchantFrame, "", 140, function(_, mouse)
    if run or #toSell > 0 and mouse ~= "RightButton" then return onSell() end
    BE.OpenPage("clean")
  end)
  button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  button:SetPoint("LEFT", MerchantFrameTab2, "RIGHT", 8, 0)
  UI.Tip(button, "Clean up bags", SELL_TEXT)
  button.tipMore = addMarked
  paintButtons()
end

local function onShow()
  if open then return end               -- the server may send the list of an open merchant again
  open = true
  watch()
  if cfg.button then buildButton() end
  refreshSoon()
end

local function onClose()
  if not open then return end
  open = false
  if run and run.mark == SELL then endRun("you left the merchant.") end
  unwatch()
  C.Refresh()
end

function C.IsEnabled() return cfg.button end

function C.SetEnabled(on)
  cfg.button = on
  if on and open then buildButton() end
  if button then UI.Show(button, on) end
  C.Refresh()
end

BE.OnReady(function()
  cfg = BE.db.clean
  if type(cfg.marks[BE.me]) ~= "table" then cfg.marks[BE.me] = {} end
  marks = cfg.marks[BE.me]
  BE.On("MERCHANT_SHOW", onShow)
  BE.On("MERCHANT_CLOSED", onClose)
  S.Watch(refreshSoon)
end)
