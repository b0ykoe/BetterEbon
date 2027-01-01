-- BetterEbon - Loot cards: disenchants all and everything of the server's loot card choices, one after the other.
--
-- The server's own "Card Loot Setting" can disenchant by itself, but only what is no upgrade, only the loot of bosses, and
-- nothing that is waiting already. This does it with every choice, upgrades and gear caches included: those that wait, and
-- those that come until it is stopped. Of each choice it takes the best piece; the server drops the others, as it does
-- with every pick.
--
-- That destroys things without a click for each one. So it only starts after a question that says all of this, a bar shows
-- it as long as it runs, and it does not survive a /reload. It stops when the cards are closed, when the player picks
-- another loot setting, and when something is not as expected. A choice with a piece that cannot be disenchanted is left
-- to the player.
--
-- It presses the "Disenchant" button of the server's own window (cache_cards.lua there), whose "Pass" button comes up with
-- each choice that can be made; nothing here polls. While it runs, the server's setting has to be "Always choose", or the
-- server would put upgrades into the bags before they get here. The player's own one comes back afterwards.

local _, BE = ...
local UI = BE.UI
local C = {}
BE.LootCards = C

local _G, ipairs, tonumber = _G, ipairs, tonumber
local format, max, sort = string.format, math.max, table.sort
local GetItemInfo = GetItemInfo

local WINDOW = "EbonholdCacheCards"                 -- the server's window with the cards. Its cards and buttons have no names
local BAG = "EbonholdLootCardsBag"                  -- its icon for choices that wait; only there while the window is closed
local CONFIRM = "EBONHOLD_LOOT_CARDS_DESTROY"       -- its question before a gear cache is disenchanted
local MODES = "EBONHOLD_LOOT_MODE"                  -- "Card Loot Setting" in the menu of the portrait
local MODE_MENU = "EbonholdLootCardsModeMenu"       -- the same as a menu of its own: /lootmode, right click on the bag
local ENTRY = "BETTEREBON_LOOT_ALL"                 -- ours in both
local ASK = "BETTEREBON_LOOT_ALL"
local LABEL = "Disenchant all and everything (BetterEbon)"
local PAUSE = 0.3           -- seconds a choice stays on the table: time to see it, and to stop
local ANSWER = 8            -- seconds the server gets for its answer

local character             -- "name - realm"
local on = false
local done = 0              -- choices disenchanted since it was started
local cards                 -- the item numbers of the choice the server has sent last
local left = 0              -- how many choices wait, that one included
local picking = false       -- true from a pick until the server's answer
local ours = false          -- whether that pick was ours
local told                  -- the choice we have said to be the player's
local mode                  -- the server's setting, 0 = always choose; nil until it has told
local sending = false       -- true while we change it, not the player
local hooked = false
local button, bar

local function settings() return BE.db.loot end

-- Another addon that picks these cards by itself: both at once would take what the other one is about to.
local function rival()
  local other = type(EbonAPI) == "table" and EbonAPI.LootCards
  return type(other) == "table" and type(other.IsSellLowerEnabled) == "function" and other.IsSellLowerEnabled()
end

local RISK = BE.Always.RISK
local NO_MODE = "The server has not sent your \"Card Loot Setting\" yet. Try again in a moment."      -- it comes back afterwards
local RIVAL = "EbonAPI picks loot cards by itself as well. Choose another \"Card Loot Setting\" first, then start this again."

local function setMode(value)
  sending = true
  ProjectEbonhold.sendToServer(ProjectEbonhold.CS.REQUEST_LOOT_CARDS_MODE, tostring(value))
  sending = false
end

-- The setting the player had before.
local function restoreMode()
  local before = settings().mode[character]
  settings().mode[character] = nil
  if before then setMode(before) end
end

-- ----------------------------------------------------------------- bar --

local function showHelp()
  GameTooltip:SetText("Disenchanting all and everything", 1, 0.82, 0)
  GameTooltip:AddLine("Every choice of loot cards is disenchanted by itself: those that wait, and those that come. Upgrades "
    .. "and gear caches, too.", 1, 1, 1, true)
  GameTooltip:AddLine("Closing the cards stops it as well.", 0.7, 0.7, 0.7, true)
end

local function paint()
  if on and not bar then
    bar = UI.Bar(22, settings(), showHelp, function() C.Stop("You closed the bar.") end, "Stops it.")
    bar:SetFrameStrata("FULLSCREEN")         -- above the cards: it can be stopped while they are there
    bar.text = UI.Text(bar, "GameFontHighlightSmall")
    bar.text:SetPoint("LEFT", 8, 0)
    bar.stop = UI.Button(bar, "Stop", 46, function() C.Stop("You turned it off.") end)
    bar.stop:SetHeight(18)
    bar.stop:SetPoint("RIGHT", -44, 0)
    UI.Tip(bar.stop, "Stop", "Loot cards are yours to choose again, by the \"Card Loot Setting\" you had before.",
      "Click: stop it")
  end
  if bar then
    bar.text:SetText(format("|cffff6060Disenchanting all|r: %d done, %d left", done, left))
    UI.Show(bar, on)
  end
  if button then UI.Show(button, not on) end
end

-- ---------------------------------------------------------------- steps --

-- keep: the player has chosen another setting, so the one from before does not come back.
function C.Stop(reason, keep)
  if not on then return end
  on = false
  BE.Cancel("loot.step")
  BE.Cancel("loot.answer")
  if keep then settings().mode[character] = nil else restoreMode() end
  BE.Print(format("Disenchanting everything stopped after %s. %s", BE.Count(done, "choice"), reason))
  paint()
end

-- The "Disenchant" buttons on screen, from left to right. Each hangs on its card, nothing else in the window does.
local function disenchantButtons(window)
  local list = {}
  for _, child in ipairs({ window:GetChildren() }) do
    local _, card = child:GetPoint(1)
    if child:IsObjectType("Button") and child:IsShown() and card and card:GetParent() == window then
      list[#list + 1] = child
    end
  end
  sort(list, function(a, b) return a:GetLeft() < b:GetLeft() end)
  return list
end

-- The card with the best materials: the highest quality, then the highest item level.
local function bestCard()
  local best, most = 1, -1
  for i, id in ipairs(cards) do
    local _, _, quality, level = GetItemInfo(id)
    local worth = (quality or 0) * 1000 + (level or 0)
    if worth > most then best, most = i, worth end
  end
  return best
end

local function step()
  local window = _G[WINDOW]
  -- not there, or it cannot be clicked: its next choice brings us back
  if not on or picking or not cards or not window or not window.pass:IsVisible() then return end
  if rival() then return C.Stop(RIVAL) end
  local list = disenchantButtons(window)
  if #list ~= #cards then
    if told ~= cards then
      told = cards
      BE.Print("Not everything here can be disenchanted. Choose yourself, then it goes on.")
    end
    return
  end
  picking, ours = true, true
  BE.After("loot.answer", ANSWER, function()
    picking, ours = false, false
    C.Stop("The server did not answer.")
  end)
  list[bestCard()]:Click()
  local dialog = StaticPopup_Visible(CONFIRM)          -- only for a gear cache; our own question has named them
  if dialog then _G[dialog .. "Button1"]:Click() end
end

-- "Pass" comes up: there is a choice, and it can be made.
local function onDealt()
  if on then BE.Once("loot.step", PAUSE, step) end
end

-- The bag is only there if the cards were closed, not after a pick.
local function stopIfClosed()
  local bag = _G[BAG]
  if bag and bag:IsShown() then C.Stop("You closed the cards.") end
end

-- The cards are gone. A moment later, because the server's window also closes when it refuses a pick, and that says why.
local function onClosed()
  picking = false
  if on then BE.After("loot.closed", 0, stopIfClosed) end
end

local function start()
  if on then return end
  if mode == nil then return BE.Print(NO_MODE) end
  if rival() then return BE.Print(RIVAL) end
  on, done, told = true, 0, nil
  if mode ~= 0 then
    settings().mode[character] = mode
    setMode(0)
  end
  paint()
  local window = _G[WINDOW]
  if window and window:IsVisible() then
    onDealt()
  elseif SlashCmdList.EBONHOLDCACHECARDS then
    SlashCmdList.EBONHOLDCACHECARDS("")                -- /cache: brings up what waits, also if it was closed before
  end
end

StaticPopupDialogs[ASK] = {
  text = "Disenchant all and everything?\n\n%s and every one that comes, until you stop it or log out. The best piece of "
    .. "each choice is disenchanted, the others are lost.\n\n|cffff6060Upgrades and gear caches, too.|r This cannot be "
    .. "undone." .. RISK,
  button1 = YES, button2 = NO,
  OnShow = function(self) self:SetFrameStrata("FULLSCREEN_DIALOG") end,           -- above the cards
  OnHide = function(self) self:SetFrameStrata("DIALOG") end,
  OnAccept = function() start() end,
  timeout = 0, whileDead = 1, hideOnEscape = 1, showAlert = 1,
}

function C.Ask()
  if on then return end
  if mode == nil then return BE.Print(NO_MODE) end
  if rival() then return BE.Print(RIVAL) end
  StaticPopup_Show(ASK, left == 0 and "Every choice of loot cards that waits" or left == 1 and "The choice that waits"
    or format("The %d choices that wait", left))
end

-- -------------------------------------------------------------- server --

-- The server's window is made with its first choice.
local function attach()
  local window = _G[WINDOW]
  if hooked or not (window and window.pass) then return end
  hooked = true
  window.pass:HookScript("OnShow", onDealt)
  window:HookScript("OnHide", onClosed)
  button = UI.GameButton(window.pass, "Disenchant all", 130, C.Ask, true)
  button:SetHeight(24)
  button:SetPoint("RIGHT", window.pass, "LEFT", -14, 0)
  UI.Tip(button, "Disenchant all and everything", "Disenchants every choice that waits and every one that comes, until you "
    .. "stop it or log out: the best piece of each, the others are lost. Upgrades and gear caches, too. It "
    .. "leaves a choice to you if something in it cannot be disenchanted.\n\nThe server's own \"Card Loot "
    .. "Setting\" keeps upgrades, but only counts for boss loot that is still to come." .. RISK, "Click: begin, it asks before")
  paint()
  if window.pass:IsVisible() then onDealt() end
end

local function attachSoon()
  if not hooked then BE.After("loot.attach", 0, attach) end
end

local function readChoice(body)
  local list, waiting = body:match("^OFFER|([^|]*)|%d|?(%d*)")
  if not list or picking then return end             -- while one is taken, the server's window ignores it as well
  cards = {}
  for id in (";" .. list):gmatch(";(%d+)~") do cards[#cards + 1] = tonumber(id) end
  left = (tonumber(waiting) or 0) + 1
  attachSoon()
end

local function onAnswer(reason)
  local mine = ours
  picking, ours = false, false
  BE.Cancel("loot.answer")
  if reason then return C.Stop(reason) end
  if mine then done = done + 1 end
  left = max(0, left - 1)
end

local function onMessage(body)
  local kind, value = body:match("^(%u+)|([^|]*)")
  if kind == "OFFER" then
    readChoice(body)
  elseif kind == "OK" then
    onAnswer()
  elseif kind == "SKIP" then
    onAnswer()
    left = tonumber(value) or 0
  elseif kind == "FAIL" then
    onAnswer(value == "bags" and "Your bags are full." or value == "disenchant" and "This cannot be disenchanted."
      or "This choice is no longer open.")
  elseif kind == "WAITING" then
    left = tonumber(value) or left
  elseif kind == "MODE" then
    mode = tonumber(value)
    if not on and settings().mode[character] then       -- logged out while it was running
      if mode ~= 0 then settings().mode[character] = nil end            -- and chosen anew since
      restoreMode()
    end
  end
  paint()
end

-- What the client asks of the server: a pick, or another setting.
local function onSent(id, body)
  local asks = ProjectEbonhold.CS
  if id == asks.REQUEST_LOOT_CARDS_PICK then
    picking = true
  elseif id == asks.REQUEST_LOOT_CARDS_MODE and not sending and type(body) == "string" and body:match("^%d$") then
    C.Stop("You chose another loot setting.", true)
  end
end

-- --------------------------------------------------------------- menus --

local MENU_TIP = "Every choice of loot cards, those that wait and those that come, until you stop it or log out. Upgrades and "
  .. "gear caches, too. It asks before it starts." .. RISK

-- The menu of the portrait: one more entry below the settings of the server, and the check mark at the one that counts.
local function addToPortrait()
  if type(UnitPopupMenus) ~= "table" or not UnitPopupMenus[MODES] then return end
  UnitPopupButtons[ENTRY] = { text = LABEL, dist = 0, tooltipText = MENU_TIP }
  local list = UnitPopupMenus[MODES]
  list[#list + 1] = ENTRY
  hooksecurefunc("UnitPopup_OnClick", function(self)
    if self.value == ENTRY then C.Ask() end
  end)
  hooksecurefunc("UnitPopup_ShowMenu", function()
    if not on or UIDROPDOWNMENU_MENU_LEVEL ~= 2 or UIDROPDOWNMENU_MENU_VALUE ~= MODES then return end
    for i = 1, UIDROPDOWNMENU_MAXBUTTONS do
      local line, check = _G["DropDownList2Button" .. i], _G["DropDownList2Button" .. i .. "Check"]
      if line and check and line:IsShown() then UI.Show(check, line.value == ENTRY) end
    end
  end)
end

-- The menu of its own is built anew each time it opens, from a list. We add to that list and open it once more.
local function addToMenu()
  hooksecurefunc("EasyMenu", function(list, frame, ...)
    if not frame or frame ~= _G[MODE_MENU] or type(list) ~= "table" or list.betterEbon then return end
    list.betterEbon = true
    local place = 2                                    -- the first line is a title, the next one ends the settings
    while list[place] and not list[place].isTitle do
      if on then list[place].checked = false end
      place = place + 1
    end
    table.insert(list, place, { text = LABEL, checked = on, func = C.Ask, tooltipTitle = LABEL, tooltipText = MENU_TIP,
      tooltipOnButton = true })
    CloseDropDownMenus()
    EasyMenu(list, frame, ...)
  end)
end

BE.OnReady(function()
  character = BE.me
  local asks = ProjectEbonhold.CS
  if type(asks) ~= "table" or not asks.REQUEST_LOOT_CARDS_PICK or not asks.REQUEST_LOOT_CARDS_MODE then return end
  if not BE.OnServer("SEND_LOOT_CARDS_OFFER", onMessage) then return end
  hooksecurefunc(ProjectEbonhold, "sendToServer", onSent)
  -- choices that came during a fight or an echo choice are shown after it, without a new message
  BE.On("PLAYER_REGEN_ENABLED", attachSoon)
  local own = ProjectEbonhold.LootCards
  if type(own) == "table" and type(own.EchoDone) == "function" then hooksecurefunc(own, "EchoDone", attachSoon) end
  addToPortrait()
  addToMenu()
end)
