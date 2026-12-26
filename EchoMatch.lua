-- BetterEbon - Match run: brings the current run closer to the build of EchoBuild.lua, step by step.
--
-- With a build in place, every card of an echo choice has a button above it: take the card if the build still
-- needs it or if it is an upgrade, or redraw the choice if it needs none of them. An Orb of Lost Memories forgets one stack of an echo
-- and offers a new choice in its place; that step has no cards to sit on, so a small window offers it, with its
-- button where the one of the middle card is.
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

local buttons = {}          -- number of the card frame -> our button above it
local window                -- offers to forget an echo, while there is no choice
local active = false        -- whether the player has opened it; it steps aside for the cards
local folding = false       -- true while we hide it, not the player
local forget                -- the step its button does, nil if there is nothing to do
local waiting               -- the step the server has not answered yet: { done, reveal, till, free }
local refresh

local function service() return ProjectEbonhold.PerkService or {} end
local function perks() return ProjectEbonhold.Perks or {} end
local function orbs() return ProjectEbonhold.OrbService end

local function chargesLeft() return orbs() and orbs().GetCharges() or 0 end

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
-- A step: { label, text, wanted, note, run(), done(), reveal }. Without run() its button only says why there is none.
-- The note stands above the button.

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
  for _, card in ipairs(choice) do
    if card.isGuaranteed then
      return noStep(none .. " One is a memory of your last build, and another one gives it up.")
    end
  end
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
  local own = {}
  for key, value in pairs(step) do own[key] = value end
  own.note = format("Overflow (%d / %d)", echo.have, echo.want)
  own.text = format("Your build wants %d of this echo, you have %d, and the card is no upgrade. %s", echo.want, echo.have,
    step.text)
  return own
end

-- What the button above each card does, by the card's place in the choice.
local function cardSteps(choice, state)
  local steps, needed, upgrade = {}, false, false
  local special = perks().currentSpecDraw
  if special and special.chosen == 0 then return steps end     -- decides the specialization: the player's own choice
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
  return steps
end

-- What the build wants least: the lowest quality of an echo there is too many of.
local function weakest(state)
  local best
  for _, echo in ipairs(state.echoes) do
    if echo.extra > 0 and echo.weakest and (not best or echo.weakest.quality < best.quality) then best = echo.weakest end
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
  local victim = weakest(state)
  if not victim then return nil, "There is nothing left to forget. Your next levels bring new choices." end
  if chargesLeft() == 0 then return nil, "You have no Orb of Lost Memories left." end
  local text = format("Forget one %s for 1 Orb and get a new choice.", E.NameOf(victim.id, victim.quality))
  if UnitLevel("player") < MAX_LEVEL then text = text .. " Your next levels bring choices without an Orb." end
  return drawStep("Forget it", text, function()
    orbs().ConfirmSpend(victim.id, 1)
    return true
  end)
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
  end
  if now < (waiting.free or waiting.till) then return true end
  if not waiting.free then
    BE.Print("The server did not answer the last step.")
    if service().RequestGrantedPerks then service().RequestGrantedPerks() end
    if orbs() then orbs().RequestCharges() end
  end
  waiting = nil
  return false
end

-- Does what the button says, and only that: the situation may have changed since it was written there.
local function act(step, shown)
  if step and step.run and shown and step.text == shown.text then
    if step.run() then
      waiting = { done = step.done, reveal = step.reveal, till = GetTime() + ANSWER }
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

local function newButton(frame)
  local button = UI.Button(frame, "", 150, pressCard)
  button:SetPoint("CENTER", frame, "TOP", 0, ABOVE)
  button.note = UI.Text(button, "GameFontNormal", "CENTER")
  button.note:SetPoint("BOTTOM", button, "TOP", 0, 4)
  button.note:SetTextColor(1, 0.56, 0.25)
  -- a gray button tells in its tooltip why
  if button.SetMotionScriptsWhileDisabled then button:SetMotionScriptsWhileDisabled(true) end
  button.readyAt = GetTime() + GRACE
  button:SetScript("OnShow", function(self) self.readyAt = GetTime() + GRACE end)
  return button
end

local function paintCards(steps, busy)
  for n = 1, CARDS do
    local frame, button = _G["PerkChoice" .. n], buttons[n]
    local step = frame and frame.inUse and frame.perkIndex and steps[frame.perkIndex + 1]
    if step and not button then
      button = newButton(frame)
      buttons[n] = button
    end
    if button then
      button.step = step
      UI.Show(button, step)
    end
    if step then
      button:SetFrameLevel(frame:GetFrameLevel() + 12)         -- above the card, which rises under the mouse
      button:SetLabel(step.label)
      button.note:SetText(step.note or "")
      button:SetSelected(step.wanted)
      button:SetActive(step.run ~= nil and not busy)
      UI.Tip(button, step.label, step.text)
      if GameTooltip:IsOwned(button) then button:GetScript("OnEnter")(button) end
    end
  end
end

-- -------------------------------------------------------------- window --

local function buildWindow()
  local ui = ProjectEbonhold.PerkUI
  local scale = ui and ui.GetScale and ui.GetScale() or 1
  window = UI.Window(nil, "Match run to build", 400, 168)      -- no name: Escape is for the windows behind it
  window:ClearAllPoints()
  window:SetPoint("BOTTOM", UIParent, "CENTER", 0, MIDDLE * scale - 23)
  window.numbers = UI.Text(window, "GameFontHighlightSmall")
  window.numbers:SetPoint("TOPLEFT", 12, -36)
  window.numbers:SetPoint("TOPRIGHT", -12, -36)
  window.numbers:SetHeight(38)
  window.numbers:SetJustifyV("TOP")
  window.next = UI.Text(window, "GameFontHighlight")
  window.next:SetPoint("TOPLEFT", 12, -78)
  window.next:SetPoint("TOPRIGHT", -12, -78)
  window.next:SetHeight(46)
  window.next:SetJustifyV("TOP")
  window.button = UI.Button(window, "", 150, function()
    if not waiting then act(E.FitsClass() and not choiceNow() and forgetStep(E.Compare()), forget) end
  end)
  window.button:SetPoint("BOTTOM", 0, 12)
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
  if not (active or waiting or choice and E.FitsClass()) then
    paintCards({}, false)
    return foldWindow()
  end
  local busy = isWaiting()
  local state = E.Compare()
  local leaving = busy and not waiting.reveal and not waiting.free       -- a card is taken: they all fly off
  paintCards(choice and not leaving and cardSteps(choice, state) or {}, busy)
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
