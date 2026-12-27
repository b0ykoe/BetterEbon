-- BetterEbon - Pull from bank: a button below the bank that takes out what the quests and the wishlist need.
--
-- What to take is the list "Take out of the bank" of QuestSummary.lua, as it is at the click. The personal bank
-- comes first, then the Extended Bank and the Warband Bank. One stack is moved at a time, the next one only after
-- the server has answered. The button stops it, and so does whatever else moves items in the meantime.
--
-- Of the last stack only as many are taken as are still needed. Should the server not split a stack of its own two
-- banks, the whole stack is taken.
--
-- P.Take() takes out a single item, for a click on it in one of our lists. One of them is here, beside the bank.

local _, BE = ...
local UI, B, Q = BE.UI, BE.Bank, BE.Quests
local P = {}
BE.Pull = P

local _G, ipairs, pairs, tonumber, select, GetTime = _G, ipairs, pairs, tonumber, select, GetTime
local match, lower, format, min = string.match, string.lower, string.format, math.min
local GetContainerNumSlots, GetContainerItemLink = GetContainerNumSlots, GetContainerItemLink
local GetContainerItemInfo, GetItemInfo, GetItemIcon = GetContainerItemInfo, GetItemInfo, GetItemIcon

local BANK_BAGS = { -1, 5, 6, 7, 8, 9, 10, 11 }
local OWN = "own"           -- the personal bank
local PLACES = { OWN, B.EXTENDED, B.WARBAND }
local TIMEOUT = 3           -- seconds the server gets for an answer
local AGAIN = 0.2           -- seconds until the next look, if no event comes before
local TABS = { "ExtBankBankTab3", "ExtBankFrameTab3" }    -- the last tab below each of the server's bank windows
local TAB_TRIES = 5         -- the tabs come up a moment after the bank, the first time
local SHOWN = 15            -- items in the tooltip

local buttons = {}          -- name of the tab -> our button beside it
local atBank = false
local rows = {}             -- what there is to take
local run                   -- while it works: { list, at, home, moved, move, asked, since, whole }
                            -- list = { id, name, left }; at = index in PLACES; home = the bank to pick at the end

-- ---------------------------------------------------------------- bags --

local function isIt(entry, link)
  local id, name = match(link, "item:(%d+).-%[(.-)%]")
  if entry.id then return tonumber(id) == entry.id end
  return name ~= nil and lower(name) == lower(entry.name)
end

-- Where this many of an item fit into the bags: on a stack of it, else in an empty slot that takes it.
local function room(item, entry, amount)
  local most, family = select(8, GetItemInfo(item)) or 1, GetItemFamily(item) or 0
  local emptyBag, emptySlot
  for bag = 0, 4 do
    local free, kind = GetContainerNumFreeSlots(bag)
    local takes = (free or 0) > 0 and (not kind or kind == 0 or bit.band(kind, family) > 0)
    for slot = 1, GetContainerNumSlots(bag) or 0 do
      local link = GetContainerItemLink(bag, slot)
      if link then
        local _, count, locked = GetContainerItemInfo(bag, slot)
        if not locked and (count or 1) + amount <= most and isIt(entry, link) then return bag, slot end
      elseif takes and not emptyBag then
        emptyBag, emptySlot = bag, slot
      end
    end
  end
  return emptyBag, emptySlot
end

-- --------------------------------------------------------------- stacks --

-- The smallest stack that is enough, else the biggest: as few moves as possible.
local function better(count, best, left)
  if not best then return true end
  if count >= left then return best < left or count < best end
  return best < left and count > best
end

local function findStack(place, entry)
  local best
  local function offer(stack)
    if better(stack.count, best and best.count, entry.left) then best = stack end
  end
  if place == OWN then
    for _, bag in ipairs(BANK_BAGS) do
      for slot = 1, GetContainerNumSlots(bag) or 0 do
        local link = GetContainerItemLink(bag, slot)
        if link and isIt(entry, link) then
          local _, count, locked = GetContainerItemInfo(bag, slot)
          if not locked then offer({ bag = bag, slot = slot, link = link, count = count or 1 }) end
        end
      end
    end
  elseif entry.id then
    for spot, count in pairs(B.Stacks(place, entry.id)) do
      offer({ bank = place, spot = spot, count = count })
    end
  end
  return best
end

-- How many of the stack are still there, and whether one of its two slots waits for the server.
local function remains(move)
  if move.bank then return B.Stacks(move.bank, move.entry.id)[move.spot] or 0, false end
  local link = GetContainerItemLink(move.bag, move.slot)
  local _, count, locked = GetContainerItemInfo(move.bag, move.slot)
  local target = select(3, GetContainerItemInfo(move.toBag, move.toSlot))
  if not link or not isIt(move.entry, link) then count = 0 end
  return count or 1, locked or target
end

-- ----------------------------------------------------------------- run --

local paint

local function stop(reason)
  if not run then return end
  local done, left = run, 0
  run = nil
  BE.Cancel("bank.pull")
  B.Finish(atBank and done.home or nil)
  for _, entry in ipairs(done.list) do
    if entry.left > 0 then left = left + 1 end
  end
  local text = done.moved == 0 and "Took nothing out of the bank."
    or format("Took %d item%s out of the bank.", done.moved, done.moved == 1 and "" or "s")
  if left > 0 then
    text = format("%s %d of %d kinds are not complete: %s", text, left, #done.list, reason)
  end
  BE.Print(text)
  paint()
  BE.Once("bank.button", 0.3, paint)
end

-- Sends one stack on its way.
local function move(entry, stack)
  local amount = stack.bank and run.whole and stack.count or min(entry.left, stack.count)
  local bag, slot = room(stack.link or entry.id, entry, amount)
  if not bag then return stop("your bags are full.") end
  stack.entry, stack.since, stack.toBag, stack.toSlot = entry, GetTime(), bag, slot
  stack.part = amount < stack.count
  run.move = stack

  if stack.bank then
    B.Take(stack.spot, stack.part and amount or 0)
  else
    if stack.part then
      SplitContainerItem(stack.bag, stack.slot, amount)
    else
      PickupContainerItem(stack.bag, stack.slot)
    end
    if CursorHasItem() then PickupContainerItem(bag, slot) end
    if CursorHasItem() then
      ClearCursor()
      return stop("an item could not be put into your bags.")
    end
  end
end

-- Whether the last move is through. If not, it is looked at again, or given up.
local function settled()
  local last = run.move
  if not last then return true end
  local rest, locked = remains(last)
  if rest < last.count and not locked then
    last.entry.left = last.entry.left - (last.count - rest)
    run.moved = run.moved + last.count - rest
    run.move = nil
    return true
  end
  if GetTime() - last.since < TIMEOUT then return false end
  if last.bank and last.part then
    run.whole, run.move = true, nil       -- it does not split stacks: take whole ones
    return true
  end
  stop("the server did not hand it out.")
  return false
end

-- Whether there is something to take in one of the server's banks, and it is picked and read.
-- Returns "skip", "wait" or "ready".
local function prepare(bank)
  local wanted = false
  for _, entry in ipairs(run.list) do
    if entry.left > 0 and B.Has(bank, entry.id) then wanted = true end
  end
  if not wanted then return "skip" end
  if B.IsReady(bank) then return "ready" end
  if run.asked ~= bank then
    run.asked, run.since = bank, GetTime()
    B.Show(bank)
  elseif GetTime() - run.since > TIMEOUT then
    return "skip"
  end
  return "wait"
end

local function step()
  if not run then return end
  if not settled() then
    if run then BE.After("bank.pull", AGAIN, step) end
    return
  end
  if CursorHasItem() then return stop("you hold an item.") end
  while PLACES[run.at] do
    local place = PLACES[run.at]
    local state = place == OWN and "ready" or prepare(place)
    if state == "wait" then return BE.After("bank.pull", AGAIN, step) end
    if state == "ready" then
      for _, entry in ipairs(run.list) do
        local stack = entry.left > 0 and findStack(place, entry)
        if stack then
          move(entry, stack)
          if run then BE.After("bank.pull", AGAIN, step) end
          return
        end
      end
    end
    run.at = run.at + 1
  end
  stop("the rest was not found.")
end

local function onNews()
  if run then BE.Once("bank.pull", 0.05, step) end
end

local function begin(items)
  run = { list = items, at = 1, home = B.Begin(), moved = 0 }
  paint()
  step()
end

local function start()
  rows = BE.Summary.ToFetch()
  if #rows == 0 then
    paint()
    return BE.Print("Your banks have nothing you still need in your bags.")
  end
  local items = {}
  for i, row in ipairs(rows) do items[i] = { id = row.id, name = row.name, left = row.fetch } end
  begin(items)
end

function P.IsOpen() return atBank end

-- item.take = how many
function P.Take(item)
  if atBank and not run then begin({ { id = item.id, name = item.name, left = item.take } }) end
end

-- ---------------------------------------------------------------- list --

local side
local docks = {}            -- name of the tab -> our icon in the window it belongs to
local asked = false         -- opened by hand: it stays, even if there is nothing to take

local function showRowTip(row)
  local item = row.item
  if not item then return end
  GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
  if item.id then
    GameTooltip:SetHyperlink("item:" .. item.id)
  else
    GameTooltip:SetText(item.name or "...", 1, 0.82, 0)
  end
  GameTooltip:AddLine(" ")
  GameTooltip:AddLine(format("You need %d and have %d in your bags.", item.need, item.have), 0.7, 0.7, 0.7)
  GameTooltip:AddLine("Needed for:", 1, 0.82, 0)
  for _, use in ipairs(item.uses) do GameTooltip:AddLine(use, 1, 1, 1) end
  if not run then UI.Hint(format("Click: take %d out", item.fetch)) end
  GameTooltip:Show()
end

local function createRow(row)
  UI.ItemRow(row)
  row:SetScript("OnClick", function(self)
    local item = self.item
    if not item then return end
    PlaySound("igMainMenuOptionCheckBoxOn")
    P.Take({ id = item.id, name = item.name, take = item.fetch })
  end)
  row:SetScript("OnEnter", showRowTip)
  row:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

local function updateRow(row, item)
  UI.FillItemRow(row, item)
  row.icon:SetTexture(item.id and GetItemIcon(item.id) or "Interface\\Icons\\INV_Misc_QuestionMark")
  row.name:SetText(item.name or "...")
  row.note:SetText(item.where)
  row.count:SetText(format("%d / %d", item.have, item.need))
  row.price:SetText(format("|cff80d6a0take %d|r", item.fetch))
end

-- The one of the server's bank windows that is open.
local function bankWindow()
  for _, name in ipairs(TABS) do
    local tab = _G[name]
    if tab and tab:IsVisible() then return tab:GetParent() end
  end
end

local function paintList()
  local on, frame = BE.db.summary.bank, atBank and bankWindow()
  for _, dock in pairs(docks) do dock:SetSelected(on) end
  if not (on and frame) or #rows == 0 and not asked then
    if side then side:Hide() end
    return
  end
  if not side then
    side = UI.Side("Take out of the bank", createRow, updateRow, function() P.SetEnabled(false) end,
      "Turns the list off. Our icon beside the cross of the bank brings it back.")
  end
  side:Open(frame, rows, "Nothing in here that you need.")
  for _, row in ipairs(side.list.rows) do
    if row.item and GameTooltip:IsOwned(row) then showRowTip(row) end
  end
end

local function buildDock(name, frame)
  docks[name] = UI.Dock(frame, "Take out of the bank", "What your quests and your wishlist need and only your banks "
    .. "have. It comes up by itself when there is something.", "Click: turn the list on or off", function()
      asked = not (side and side:IsShown())
      P.SetEnabled(asked)
    end)
end

-- /be bank
function P.IsEnabled() return BE.db.summary.bank end

function P.SetEnabled(value)
  BE.db.summary.bank = value
  if atBank then paint() end
end

function P.Toggle()
  P.SetEnabled(not P.IsEnabled())
  BE.PrintState("The list at the bank", P.IsEnabled(), "/be bank",
    not (side and side:IsShown()) and "It comes up beside the bank when something in it is needed." or nil)
end

-- -------------------------------------------------------------- button --

local function showTip(self)
  GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
  GameTooltip:SetText("Pull from bank", 1, 0.82, 0)
  if run then
    UI.Hint("Click: stop")
    return GameTooltip:Show()
  end
  GameTooltip:AddLine("Puts into your bags what your quests and your wishlist need and only your banks have: quest "
    .. "items, and the materials for what you still have to craft.", 1, 1, 1, true)
  GameTooltip:AddLine(" ")
  for i = 1, min(#rows, SHOWN) do
    local row = rows[i]
    GameTooltip:AddDoubleLine(format("%dx %s", row.fetch, row.name or "..."), row.where, 1, 1, 1, 0.7, 0.7, 0.7)
  end
  if #rows > SHOWN then GameTooltip:AddLine(format("and %d more", #rows - SHOWN), 0.7, 0.7, 0.7) end
  if #rows == 0 then
    GameTooltip:AddLine("There is nothing to take right now.", 0.7, 0.7, 0.7)
  else
    GameTooltip:AddLine("What counts is set in the Quest Summary: /be mats", 0.7, 0.7, 0.7, true)
    UI.Hint("Click: take them out")
  end
  GameTooltip:Show()
end

local function onClick()
  if run then stop("you stopped it.") else start() end
end

function paint()
  if not atBank then return end
  if not run then rows = BE.Summary.ToFetch() end
  for _, button in pairs(buttons) do
    button:SetLabel(run and "Stop" or format("Pull from bank (%d)", #rows))
    button:SetSelected(run ~= nil or #rows > 0)
    if GameTooltip:IsOwned(button) then showTip(button) end
  end
  paintList()
end

-- The button is a child of the tab beside it, so it moves, shows and hides together with it.
local function dress()
  local all = true
  for i, name in ipairs(TABS) do
    local tab = _G[name]
    if tab and not buttons[name] then
      local button = UI.GameButton(tab, "", 130, onClick)
      button:SetPoint("LEFT", tab, "RIGHT", 8, 0)
      button:HookScript("OnEnter", showTip)
      -- the other bank window has opened: the list goes there
      button:HookScript("OnShow", function() BE.Once("bank.list", 0, paint) end)
      buttons[name] = button
      buildDock(name, tab:GetParent())
      paint()
    elseif not tab and i == 1 then
      all = false
    end
  end
  return all
end

-- -------------------------------------------------------------- events --

local function refreshSoon()
  if atBank and not run then BE.Once("bank.button", 0.3, paint) end
end

local function onChange()
  onNews()
  refreshSoon()
end

local function onOpen()
  if not atBank then
    atBank, asked = true, false
    Q.Open()                -- quests below a collapsed header count, too
    BE.On("BAG_UPDATE", onChange)
    BE.On("PLAYERBANKSLOTS_CHANGED", onChange)
    BE.On("QUEST_LOG_UPDATE", refreshSoon)
    if BE.Summary.UsesBoard() then BE.Board.Refresh(60) end
  end
  local tries = 0
  local function look()
    tries = tries + 1
    if not dress() and tries < TAB_TRIES then BE.After("bank.dress", 0.5, look) end
  end
  BE.After("bank.dress", 0.2, look)
  refreshSoon()
end

local function onClose()
  if not atBank then return end
  atBank = false
  stop("you left the bank.")
  if side then side:Hide() end
  BE.Off("BAG_UPDATE", onChange)
  BE.Off("PLAYERBANKSLOTS_CHANGED", onChange)
  BE.Off("QUEST_LOG_UPDATE", refreshSoon)
  BE.Cancel("bank.button")
  BE.Cancel("bank.dress")
  BE.Cancel("bank.list")
  Q.Close()
end

BE.OnReady(function()
  B.onRead = onNews
  B.onOther = function()
    if not run then return end
    run.home = nil          -- what was picked just now stays
    stop("something else used the bank.")
  end
  BE.Summary.Watch(refreshSoon)
  BE.On("BANKFRAME_OPENED", onOpen)
  BE.On("BANKFRAME_CLOSED", onClose)
  if type(ExtBank_Open) == "function" then hooksecurefunc("ExtBank_Open", function() BE.Safe(dress) end) end
end)
