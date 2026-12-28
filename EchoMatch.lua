-- BetterEbon - Match run: brings the current run closer to the build of EchoBuild.lua, step by step.
--
-- With a build in place, every card of an echo choice has a button above it: take the card if the build still
-- needs it or if it is an upgrade, or redraw the choice if it needs none of them. An Orb of Lost Memories forgets
-- one stack of an echo and offers a new choice in its place; that step has no cards to sit on, so a small window
-- offers it, with its button where the one of the middle card is.
--
-- Two choices are special. A souvenir is an echo of the last finished build, with three hidden cards beside it: it
-- can be kept, or given up to see those, so there is one more button above them. And once in a run every card stands
-- for a specialization, whose echoes come up every 10 levels from then on: the buttons say of which the build needs
-- the most. For both the server's UI asks once more after the click.
--
-- Nothing happens by itself: the rules of the server forbid automation, so every step is a click of the player,
-- and the button names it before. All requests go through the server's own UI (PerkService, OrbService), whose
-- functions also tell us when something changed; nothing here polls.

local _, BE = ...
local UI, E = BE.UI, BE.Echoes
local M = {}
BE.Match = M

local _G, ipairs, pairs, type = _G, ipairs, pairs, type
local format, max, GetTime = string.format, math.max, GetTime

local MAX_LEVEL = 80        -- up to here every level brings a choice of its own
local ANSWER = 6            -- seconds the server gets for its answer
local SETTLE = 0.4          -- seconds after an answer: a choice and the list of echoes come one after the other
local GRACE = 0.45          -- seconds a button ignores clicks after its card came up, as the server's cards do
local CARDS = 6             -- so many card frames the server's UI creates at most: PerkChoice1, PerkChoice2, ...
local ABOVE = 26            -- from the top of a card to the middle of its button
local MIDDLE = 200 + ABOVE  -- from the middle of the screen to that of the middle card's button
local PITCH, GAP = 232, 30  -- from one card to the next, and the room that the souvenir has beside it in addition
local HIDDEN = 3            -- places for hidden cards, left of the souvenir; cards carried over take the first ones
local ASK_DRAW = "PROJECTEBONHOLD_MEMORY_DRAW"      -- the server's question before a souvenir is given up

local buttons = {}          -- number of the card frame -> our button above it
local hidden                -- the button above the hidden cards
local window                -- offers to forget an echo, while there is no choice
local active = false        -- whether the player has opened it; it steps aside for the cards
local folding = false       -- true while we hide it, not the player
local forget                -- the step its button does, nil if there is nothing to do
local waiting               -- the step the server has not answered yet: { done, reveal, recount, quiet, till, free }
local counted               -- the list of echoes from when the last choice was on the table
local refresh

local function service() return ProjectEbonhold.PerkService or {} end
local function perks() return ProjectEbonhold.Perks or {} end
local function orbs() return ProjectEbonhold.OrbService end

local function chargesLeft() return orbs() and orbs().GetCharges() or 0 end

-- The server's UI makes a new table for every list the server sends.
local function listNow() return service().GetGrantedPerks and service().GetGrantedPerks() end

local function choiceNow()
  local choice = service().GetCurrentChoice and service().GetCurrentChoice()
  return choice and #choice > 0 and choice or nil
end

-- Rerolls of the run. They redraw an ordinary choice, not one an Orb has brought.
local function rerollsLeft()
  local run = ProjectEbonhold.PlayerRunService
  local data = run and run.GetCurrentData and run.GetCurrentData() or {}
  return (data.totalRerolls or 0) - (data.usedRerolls or 0)
end

-- --------------------------------------------------------------- steps --
-- A step: { label, text, wanted, note, run(), done(), reveal, recount, asks }. Without run() its button only says why
-- there is none. The note stands above the button. asks: it only brings up a question of the server's UI, so there is no
-- answer to wait for. recount: it takes an echo away, so the list is asked for again.

-- The server's frame for a card of the choice.
local function frameOf(index)
  for n = 1, CARDS do
    local frame = _G["PerkChoice" .. n]
    if frame and frame.inUse and frame.perkIndex == index - 1 then return frame end
  end
end

local function takeStep(card, index, label, text)
  local before = E.StacksOf(card.spellId)
  return {
    label = label, text = text, wanted = true,
    run = function()
      local frame = frameOf(index)
      if not (frame and frame.DoSelect and frame._spellId == card.spellId) then
        return service().SelectPerk(card.spellId)
      end
      frame.DoSelect()                     -- what a click on the card does
      return perks().pendingSelectSpellId == card.spellId
    end,
    done = function() return E.StacksOf(card.spellId) > before end,
  }
end

-- For an echo the build wants more of.
local function neededStep(card, index, echo)
  local name = E.NameOf(card.spellId, card.quality)
  local text = format("Takes %s: the build wants %d, you have %d.", name, echo.want, echo.have)
  if not echo.asked[card.quality] then
    local top = 0
    for quality in pairs(echo.asked) do top = max(top, quality) end
    text = format("%s Its quality is %s than in the build.", text, card.quality < top and "lower" or "higher")
  end
  return takeStep(card, index, format("Take it (%d / %d)", echo.have, echo.want), text)
end

-- For an echo the build has enough of, but one stack of it in a lower quality than the card: weaker.
local function upgradeStep(card, index, weaker, state)
  local text = format("Takes %s: you have one that is only %s.", E.NameOf(card.spellId, card.quality), E.QualityName(weaker))
  if state.missing > 0 then
    text = text .. " Then you have one too many, and \"Match run\" can turn the weaker one into a new choice, for an Orb."
  else
    text = text .. " You keep the weaker one as well."
  end
  return takeStep(card, index, "Upgrade available", text)
end

-- A step that is answered with a new choice.
local function drawStep(label, text, run)
  local before = choiceNow()
  return {
    label = label, text = text, run = run, reveal = true,
    done = function()
      local now = choiceNow()
      return now ~= nil and now ~= before
    end,
  }
end

local function noStep(text) return { label = "Not needed", text = text } end

-- The same step with something changed.
local function with(step, changes)
  local own = {}
  for key, value in pairs(step) do own[key] = value end
  for key, value in pairs(changes) do own[key] = value end
  return own
end

-- The souvenir among the cards and its place, or nil.
local function souvenirOf(choice)
  for i, card in ipairs(choice) do
    if card.isGuaranteed then return card, i end
  end
end

-- One Orb for each redraw, whatever number the player has set for the server's own button.
local function redrawWithOrb()
  local orb = orbs()
  local spend = orb.GetRerollSpend()
  orb.SetRerollSpend(1)
  orb.RerollOffer()
  orb.SetRerollSpend(spend)
  return true
end

-- For a choice without anything the build needs. upgrade: whether one of the cards is one.
local function passStep(choice, state, upgrade)
  local take = upgrade and " Take the upgrade." or " Take any card."
  if state.missing == 0 then return noStep("The build needs nothing more that can be offered." .. take) end
  local none = upgrade and "The build needs none of these, but one is an upgrade." or "The build needs none of these."
  if souvenirOf(choice) then return noStep(none .. " Give the souvenir up to see the hidden cards.") end
  if orbs() and orbs().IsOfferPending() then
    if chargesLeft() == 0 then return noStep(none .. " You have no Orb left." .. take) end
    return drawStep("Redraw (1 Orb)", none .. " Redraws the choice for 1 Orb.", redrawWithOrb)
  end
  if rerollsLeft() > 0 then
    return drawStep("Reroll", none .. " Uses one of this run's rerolls.", function() return service().RequestReroll() end)
  end
  return noStep(none .. " This run has no reroll left." .. take .. " \"Match run\" can turn what is too many into a new "
    .. "choice later, for an Orb.")
end

-- For an echo the build has enough of, when the card is no upgrade: does the same as for a card the build does not
-- want at all, but says so.
local function overflowStep(echo, step)
  return with(step, {
    note = format("Overflow (%d / %d)", echo.have, echo.want),
    text = format("Your build wants %d of this echo, you have %d, and the card is no upgrade. %s", echo.want, echo.have,
      step.text),
  })
end

-- For the hidden cards beside a souvenir. needed, upgrade: whether the build wants a card that is already on the table.
-- choosing: the hidden ones decide the specialization. special: how many echoes of any the build is missing.
local function hiddenStep(souvenir, state, needed, upgrade, choosing, special)
  if not choosing then
    if needed then return noStep("The build needs what is on the table already. Keep it.") end
    if state.missing == 0 then
      return noStep("The build needs nothing more that can be offered. Take the souvenir, there is nothing to gain here.")
    end
  end
  local why = needed and "The build needs what is on the table." or upgrade and "The souvenir is an upgrade."
    or "The build does not need the souvenir."
  local what = choosing and format("Shows three echoes, each of another specialization. The one you take decides whose "
    .. "echoes you are offered every 10 levels, and the build is still missing %d of them.", special)
    or format("Shows three random echoes, and you take one of them. The build is still missing %d.", state.missing)
  local name = GetSpellInfo(souvenir.spellId)
  return {
    label = choosing and "Show the specs" or "Draw 3 cards", asks = true,
    wanted = special > 0 or not needed and not upgrade,
    text = format("%s %s You lose %s for this run. The server asks before.", why, what,
      E.NameOf(souvenir.spellId, souvenir.quality)),
    run = function()
      local dialog = StaticPopupDialogs[ASK_DRAW] and StaticPopup_Show(ASK_DRAW, name)
      if not dialog then return false end
      dialog:SetFrameStrata("FULLSCREEN_DIALOG")           -- above the cards, as the server's UI does it
      dialog:SetFrameLevel(600)
      return true
    end,
  }
end

-- When every card stands for a specialization: the one with the most echoes the build is missing.
local function specSteps(choice, state)
  local steps, counts, most = {}, {}, 0
  for i, card in ipairs(choice) do
    local _, family = E.SpecOf(card.spellId)
    counts[i] = family and E.MissingOf(state, family) or 0
    most = max(most, counts[i])
  end
  for i, card in ipairs(choice) do
    local spec, count = E.SpecOf(card.spellId), counts[i]
    if spec then
      local echo = state.byKey[E.KeyOf(card.spellId)]
      local text = format("Chooses %s for this run: every 10 levels you are offered three of its echoes. ", spec)
        .. (count == 0 and "The build needs none of them." or format("The build is still missing %d of them%s.", count,
        count == most and ", and no other card stands for more" or ""))
      if echo and echo.missing > 0 and not state.avoided[card.spellId] then
        text = format("%s It needs %s itself, too.", text, E.NameOf(card.spellId, card.quality))
      end
      steps[i] = {
        label = "Choose " .. spec, text = text .. " The server asks before.", asks = true,
        note = format("|cffffd100Build needs %d|r", count), wanted = count > 0 and count == most,
        run = function()
          local frame = frameOf(i)
          local click = frame and frame._spellId == card.spellId and frame.selectButton
          if not click then return false end
          click:Click()
          return true
        end,
      }
    end
  end
  return steps
end

-- What the button above each card does, by the card's place in the choice. hidden: the one above the hidden cards.
local function cardSteps(choice, state)
  local steps, needed, upgrade = {}, false, false
  local special = perks().currentSpecDraw
  local choosing = special ~= nil and special.chosen == 0
  local souvenir, place = souvenirOf(choice)
  if choosing and not souvenir then return specSteps(choice, state) end
  for i, card in ipairs(choice) do
    local echo = state.byKey[E.KeyOf(card.spellId)]
    if echo and echo.missing > 0 and not state.avoided[card.spellId] then
      steps[i], needed = neededStep(card, i, echo), true
    end
  end
  for i, card in ipairs(choice) do
    local echo = not steps[i] and state.byKey[E.KeyOf(card.spellId)]
    local weaker = echo and not state.avoided[card.spellId] and E.UpgradeOf(echo, card.quality)
    if weaker then
      steps[i], upgrade = upgradeStep(card, i, weaker, state), true
      steps[i].wanted = not needed           -- what is still missing goes first
    end
  end
  local other = needed and noStep("The build needs another one of these cards.") or passStep(choice, state, upgrade)
  for i, card in ipairs(choice) do
    if not steps[i] then
      local echo = state.byKey[E.KeyOf(card.spellId)]
      local full = echo and echo.want > 0 and not state.avoided[card.spellId]
      steps[i] = full and overflowStep(echo, other) or other
    end
  end
  if souvenir and #choice <= HIDDEN then
    local missing = choosing and E.MissingOf(state) or 0
    steps.hidden = hiddenStep(souvenir, state, needed, upgrade, choosing, missing)
    if choosing then
      -- A souvenir comes with every choice, a specialization only here. The server does not tell whether it asks again.
      steps[place] = with(steps[place], {
        wanted = steps[place].wanted and missing == 0,
        text = steps[place].text .. " It chooses no specialization: only the hidden cards do, and the server does not "
          .. "tell whether they come again.",
      })
    end
  end
  return steps
end

-- What the build wants least. Echoes that are not in it at all come first: one too many of a wanted echo still helps.
-- Among each of the two, the lowest quality.
local function leastWanted(state)
  local best
  for _, echo in ipairs(state.echoes) do
    if echo.extra > 0 and echo.weakest then
      local stray, bestStray = echo.want == 0, best and best.want == 0
      if not best or stray and not bestStray
        or stray == bestStray and echo.weakest.quality < best.weakest.quality then best = echo end
    end
  end
  return best
end

-- While there is no choice: which echo to forget for a new one, or nil and why there is none.
local function forgetStep(state)
  if state.missing == 0 then
    if state.closed == 0 then return nil, "|cff40ff40Done: this run has everything the build wants.|r" end
    return nil, format("|cff40ff40Done: you have all that can be offered.|r The other %d need a tome or are not "
      .. "in the draw.", state.closed)
  end
  local echo = leastWanted(state)
  if not echo then return nil, "There is nothing left to forget. Your next levels bring new choices." end
  if chargesLeft() == 0 then return nil, "You have no Orb of Lost Memories left." end
  local victim = echo.weakest
  local text = format("Forget one %s for 1 Orb and get a new choice. %s", E.NameOf(victim.id, victim.quality),
    echo.want == 0 and "It is not in your build."
      or format("Overflow: your build wants %d of it, you have %d.", echo.want, echo.have))
  if UnitLevel("player") < MAX_LEVEL then text = text .. " Your next levels bring choices without an Orb." end
  return with(drawStep("Forget it", text, function()
    orbs().ConfirmSpend(victim.id, 1)
    return true
  end), { recount = true })
end

-- Unfolds the cards of a new choice the player has just asked for; the server's UI may keep them behind a button.
local function reveal()
  local frame = _G.ProjectEbonholdPerkFrame
  if not (frame and frame:IsShown() and frame.perksHidden) then return end
  local choose = _G.PerkChooseButton
  local button = choose and choose:IsShown() and choose or _G.PerkHideButton
  if button then button:Click() end
end

-- Whether the last step is still on its way. Asks for the current state if no answer came.
local function isWaiting()
  if not waiting then return false end
  local now = GetTime()
  if not waiting.free and waiting.done() then
    waiting.free = now + SETTLE
    BE.After("match.wait", SETTLE, refresh)
    if waiting.reveal then reveal() end
    if waiting.recount and service().RequestGrantedPerks then service().RequestGrantedPerks() end
  end
  if now < (waiting.free or waiting.till) then return true end
  if not waiting.free then
    if not waiting.quiet then BE.Print("The server did not answer the last step.") end
    if service().RequestGrantedPerks then service().RequestGrantedPerks() end
    if orbs() then orbs().RequestCharges() end
  end
  waiting = nil
  return false
end

-- Does what the button says, and only that: the situation may have changed since it was written there.
local function act(step, shown)
  if step and step.run and shown and step.text == shown.text then
    if step.asks then
      if not step.run() then BE.Print("The server's UI is busy, try again.") end
    elseif step.run() then
      waiting = { done = step.done, reveal = step.reveal, recount = step.recount, till = GetTime() + ANSWER }
      BE.After("match.wait", ANSWER, refresh)
    else
      BE.Print("The server's UI is busy, try again.")
    end
  end
  refresh()
end

-- --------------------------------------------------------------- cards --

local function pressCard(button)
  if waiting or GetTime() < button.readyAt then return end
  local choice, index = choiceNow(), button:GetParent().perkIndex
  act(choice and index and E.FitsClass() and cardSteps(choice, E.Compare())[index + 1], button.step)
end

local function pressHidden(button)
  if waiting or GetTime() < button.readyAt then return end
  local choice = choiceNow()
  act(choice and E.FitsClass() and cardSteps(choice, E.Compare()).hidden, button.step)
end

local function newButton(frame, press)
  local button = UI.Button(frame, "", 150, press)
  button:SetPoint("CENTER", frame, "TOP", 0, ABOVE)
  button.note = UI.Text(button, "GameFontNormal", "CENTER")
  button.note:SetPoint("BOTTOM", button, "TOP", 0, 4)
  button.note:SetTextColor(1, 0.56, 0.25)
  button.readyAt = GetTime() + GRACE
  button:SetScript("OnShow", function(self) self.readyAt = GetTime() + GRACE end)
  return button
end

local function paintButton(button, frame, step, busy)
  button:SetFrameLevel(frame:GetFrameLevel() + 12)         -- above the card, which rises under the mouse
  button:SetLabel(step.label)
  button.note:SetText(step.note or "")
  button:SetSelected(step.wanted)
  button:SetActive(step.run ~= nil and not busy)
  UI.Tip(button, step.label, step.text)
  if GameTooltip:IsOwned(button) then button:GetScript("OnEnter")(button) end
end

local function paintCards(steps, busy)
  for n = 1, CARDS do
    local frame, button = _G["PerkChoice" .. n], buttons[n]
    local step = frame and frame.inUse and frame.perkIndex and steps[frame.perkIndex + 1]
    if step and not button then
      button = newButton(frame, pressCard)
      buttons[n] = button
    end
    if button then
      button.step = step
      UI.Show(button, step)
    end
    if step then paintButton(button, frame, step, busy) end
  end
end

-- The hidden cards have no names, so their button hangs on the souvenir, whose place beside them is always the same.
local function paintHidden(step, choice, busy)
  local _, place = souvenirOf(step and choice or {})
  local frame = place and frameOf(place)
  if frame and not hidden then hidden = newButton(frame, pressHidden) end
  if not hidden then return end
  hidden.step = frame and step
  if frame then
    local middle = (#choice - 1 + HIDDEN - 1) / 2          -- of the places from the first hidden card to the last
    hidden:SetParent(frame)
    hidden:ClearAllPoints()
    hidden:SetPoint("CENTER", frame, "TOP", (middle - HIDDEN) * PITCH - GAP, ABOVE)
    paintButton(hidden, frame, step, busy)
  end
  UI.Show(hidden, frame)
end

-- A card can also be taken with the server's own button. The choice is gone then before the new list of echoes is here,
-- and the window must not name the next one from the old list.
local function awaitList(choice)
  if choice then
    counted = listNow()
    return
  end
  local before = counted
  counted = nil
  if not before or not active or waiting and not waiting.free then return end      -- that one waits for the list, too
  waiting = { done = function() return listNow() ~= before end, quiet = true, till = GetTime() + ANSWER }
  BE.After("match.wait", ANSWER, refresh)
end

-- -------------------------------------------------------------- window --

local function buildWindow()
  local ui = ProjectEbonhold.PerkUI
  local scale = ui and ui.GetScale and ui.GetScale() or 1
  window = UI.Window(nil, "Match run to build", 400, 182)      -- no name: Escape is for the windows behind it
  window:ClearAllPoints()
  -- its button lies where the one of the middle card is
  window:SetPoint("BOTTOM", UIParent, "CENTER", 0, MIDDLE * scale - UI.FOOT - 11)
  window.numbers = UI.Text(window, "GameFontHighlightSmall")
  window.numbers:SetPoint("TOPLEFT", UI.PAD, -UI.TOP)
  window.numbers:SetPoint("TOPRIGHT", -UI.PAD, -UI.TOP)
  window.numbers:SetHeight(38)
  window.numbers:SetJustifyV("TOP")
  window.next = UI.Text(window, "GameFontHighlight")
  window.next:SetPoint("TOPLEFT", UI.PAD, -78)
  window.next:SetPoint("TOPRIGHT", -UI.PAD, -78)
  window.next:SetHeight(46)
  window.next:SetJustifyV("TOP")
  window.button = UI.Button(window, "", 150, function()
    if not waiting then act(E.FitsClass() and not choiceNow() and forgetStep(E.Compare()), forget) end
  end)
  window.button:SetPoint("BOTTOM", 0, UI.FOOT)
  window:SetScript("OnHide", function(self)
    if not folding and not self:IsShown() then active = false end        -- not when the whole UI is hidden
  end)
end

local function foldWindow()
  if not window then return end
  folding = true
  window:Hide()
  folding = false
end

local function paintWindow(state, busy)
  local why
  forget, why = forgetStep(state)
  local numbers = format("|cffffd100%s|r: %d of %d\n%d still missing", E.Title(), state.matched, state.want, state.missing)
  if state.closed > 0 then numbers = format("%s, %d can not be offered", numbers, state.closed) end
  numbers = format("%s, %d too many, %d %s", numbers, state.extra, chargesLeft(), chargesLeft() == 1 and "Orb" or "Orbs")
  local quality = E.QualityNote(state)
  window.numbers:SetText(numbers .. (quality and "\n" .. quality or ""))
  window.next:SetText(busy and "|cff909090Waiting for the server ...|r" or forget and forget.text or why)
  window.button:SetLabel(forget and forget.label or "Nothing to do")
  window.button:SetActive(forget ~= nil and not busy)
  window:Show()
end

function refresh()
  if not E.KnowsRun() then return end        -- just logged in: E.Refresh() calls again once the list is there
  local choice = choiceNow()
  if not E.FitsClass() then active, waiting = false, nil end
  awaitList(choice)
  if not (active or waiting or choice and E.FitsClass()) then
    paintCards({}, false)
    paintHidden()
    return foldWindow()
  end
  local busy = isWaiting()
  local state = E.Compare()
  local leaving = busy and not waiting.reveal and not waiting.free       -- a card is taken: they all fly off
  local steps = choice and not leaving and cardSteps(choice, state) or {}
  paintCards(steps, busy)
  paintHidden(steps.hidden, choice, busy)
  if choice or not active then return foldWindow() end
  -- after a card was taken the next choice may be on its way: no window for the blink of an eye
  if busy and not window:IsShown() then return end
  paintWindow(state, busy)
end

-- Starts to turn what is too many into new choices; a choice on the table comes first.
function M.Open()
  if not E.FitsClass() then return end
  if not window then buildWindow() end
  active = true
  if orbs() then orbs().RequestCharges() end
  if choiceNow() then reveal() end
  refresh()
  window:Raise()
end

-- For every change of the build, the run, the choice on screen or the Orbs.
function M.Refresh() BE.Once("match.refresh", 0.1, refresh) end

BE.OnReady(function()
  -- the server's UI calls these for a new choice or card, once a choice is made, and when the Orbs change;
  -- a new list of echoes arrives through EchoBuild.lua
  local ui = ProjectEbonhold.PerkUI
  if type(ui) ~= "table" then return end
  for _, name in ipairs({ "Show", "Hide", "UpdateSinglePerk", "RefreshBanishText" }) do
    if type(ui[name]) == "function" then hooksecurefunc(ui, name, M.Refresh) end
  end
  M.Refresh()
end)
