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
-- Every step is a click of the player, and the button names it before. Only "Auto" on the bar does them by itself: it
-- has to be started by hand, spends no more Orbs and rerolls than the player allows, does not survive a /reload, and
-- stops when something is not as expected or the player takes a step. If the player wants it, it also takes the best card
-- of a choice where nothing fits, so that it does not wait at every level, and decides about souvenirs: it keeps one the build
-- needs, and gives up any other for the hidden cards, without the question of the server's UI. With a box of its own it chooses
-- the specialization as well, unless two of them are worth the same to the build.
--
-- "Hide this session" keeps the cards off the screen as long as "Auto" decides about them. They are only put away: nothing of the
-- server's settings is changed, and its own PerkUI.Show() brings them back, as soon as the player has to decide or "Auto" ends.
--
-- "Auto" goes on in a fight as well. Should the server leave a step there without an answer, it rests until the fight is over
-- instead of stopping. The server's UI takes no other reroll before it has the answer to the last one, so it is asked for the
-- choice again then.
--
-- With "Auto banish" (EchoDraws.lua) it banishes the cards that come up most and are not in the build before it takes one, as
-- long as the run has banishes left.
--
-- All requests go through the server's own UI (PerkService, OrbService), whose functions also tell us when something
-- changed; nothing here polls.

local _, BE = ...
local UI, E = BE.UI, BE.Echoes
local M = {}
BE.Match = M

local _G, ipairs, pairs, type = _G, ipairs, pairs, type
local format, max, GetTime = string.format, math.max, GetTime

local MAX_LEVEL = 80        -- up to here every level brings a choice of its own
local ANSWER = 6            -- seconds the server gets for its answer
local SETTLE = 0.4          -- seconds after an answer, at most: a choice and the list of echoes come one after the other
local REVEAL = 0.1          -- seconds the server's UI gets to unfold new cards by itself
local GRACE = 0.45          -- seconds a button ignores clicks after its card came up, as the server's cards do
local AUTO_PAUSE = 0.4      -- seconds the auto mode leaves new cards on the table: time for the rerolls left to arrive, and
                            -- to stop it. Without cards there is none, SETTLE has passed by then
local RESERVE = 10          -- Orbs the auto mode must have left to give up an echo of the build: it has to find it again
local CARDS = 6             -- so many card frames the server's UI creates at most: PerkChoice1, PerkChoice2, ...
local ABOVE = 26            -- from the top of a card to the middle of its button
local MIDDLE = 200 + ABOVE  -- from the middle of the screen to that of the middle card's button
local PITCH, GAP = 232, 30  -- from one card to the next, and the room that the souvenir has beside it in addition
local HIDDEN = 3            -- places for hidden cards, left of the souvenir; cards carried over take the first ones
local ASK_DRAW = "PROJECTEBONHOLD_MEMORY_DRAW"      -- the server's question before a souvenir is given up
local ASK_SPEC = "PROJECTEBONHOLD_SPEC_CONFIRM"     -- and before a specialization is chosen

local buttons = {}          -- number of the card frame -> our button above it
local hidden                -- the button above the hidden cards
local window                -- offers to forget an echo, while there is no choice
local active = false        -- whether the player has opened it; it steps aside for the cards
local folding = false       -- true while we hide it, not the player
local forget                -- the step its button does, nil if there is nothing to do
local waiting               -- the step the server has not answered yet: { done, reveal, recount, quiet, till, free,
                            -- choice, list, hit, banish, fight }; choice and list are what was there before the answer,
                            -- fight = it was done in one
local counted               -- the list of echoes from when the last choice was on the table
local bar                   -- what the auto mode may spend, and the button that starts and stops it
local auto                  -- while it runs: { orbs, rerolls, hits, once, waits, rests, scene, unfolded, spared }; the first two are
                            -- what it may still spend, hits the cards it took for the build, once is true if the next of them
                            -- ends it, waits says what it waits for, rests is true after a step without an answer until the fight
                            -- is over, the others are choices it has seen. spared = the one where a banish did not work,
                            -- open = the one that stays on the screen although the player hides the cards
local hides = false         -- whether the player wants no cards on the screen while that mode runs, until the next /reload
local concealed             -- the choice whose cards are put away for that, nil while they are where the server's UI has them
local acting = false        -- true while the auto mode does a step, not the player
local given                 -- { key, quality, missing } of an echo of the build that was forgotten to get it better, until its
                            -- place is filled again. missing = how many the build was missing before that
local refresh

local function settings() return BE.db.match end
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

local function banishesLeft()
  local run = ProjectEbonhold.PlayerRunService
  return (run and run.GetCurrentData and run.GetCurrentData() or {}).remainingBanishes or 0
end

-- --------------------------------------------------------------- steps --
-- A step: { label, text, wanted, note, run(), done(), reveal, recount, asks }. Without run() its button only says why
-- there is none. The note stands above the button. asks: it only brings up a question of the server's UI, so there is no
-- answer to wait for. recount: it takes an echo away, so the list is asked for again. spends: "orbs" or "rerolls", one.
-- gives: it forgets an echo of the build, see given. falls: takes something worse for its place than what was there. even: takes
-- nothing better than that, so it is no hit of the auto mode. stray: takes a card the build has no use for, no hit either, nor is
-- banish, nor blind: it gives a souvenir up for the hidden cards. must: for an echo the player has marked as mandatory, it goes
-- before all others. lasting: it chooses the specialization of the run; told = that in short.

local function areFolded()
  local frame = _G.ProjectEbonholdPerkFrame
  return frame and frame:IsShown() and frame.perksHidden
end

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
      local frame = not (concealed or areFolded()) and frameOf(index)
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
  local step = takeStep(card, index, format("Take it (%d / %d)", echo.have, echo.want), text)
  if echo.must then step.must, step.note, step.text = true, "|cffffd100Mandatory|r", "Mandatory. " .. text end
  return step
end

-- Whether a new choice can bring the run closer to the build: something is missing, or is there in a lower quality.
local function canGain(state) return state.missing + state.rising > 0 end

-- For an echo the build has enough of, but one stack of it in a lower quality than the card: weaker.
local function upgradeStep(card, index, weaker, state)
  local text = format("Takes %s: you have one that is only %s.", E.NameOf(card.spellId, card.quality), E.QualityName(weaker))
  if state.missing > 0 or state.rising > 1 then         -- else there may be nothing left to match after this one
    text = text .. " Then you have one too many, and \"Match run\" can turn the weaker one into a new choice, for an Orb."
  else
    text = text .. " You keep the weaker one as well."
  end
  return takeStep(card, index, "Upgrade available", text)
end

-- A step that is answered with a new choice.
local function drawStep(label, text, spends, run)
  local before = choiceNow()
  return {
    label = label, text = text, run = run, reveal = true, spends = spends,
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

-- For a choice without anything the build needs. upgrade: whether one of the cards is one. falls: whether the build needs one,
-- but it is worse than what was given up.
local function passStep(choice, state, upgrade, falls)
  local take = upgrade and " Take the upgrade." or falls and " Take it all the same." or " Take any card."
  if not canGain(state) then return noStep("The build needs nothing more that can be offered." .. take) end
  local none = upgrade and "The build needs none of these, but one is an upgrade."
    or falls and "What the build needs of these is worse than what you gave up." or "The build needs none of these."
  if souvenirOf(choice) then return noStep(none .. " Give the souvenir up to see the hidden cards.") end
  if orbs() and orbs().IsOfferPending() then
    if chargesLeft() == 0 then return noStep(none .. " You have no Orb left." .. take) end
    return drawStep("Redraw (1 Orb)", none .. " Redraws the choice for 1 Orb.", "orbs", redrawWithOrb)
  end
  if rerollsLeft() > 0 then
    return drawStep("Reroll", none .. " Uses one of this run's rerolls.", "rerolls",
      function() return service().RequestReroll() end)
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
    if not canGain(state) then
      return noStep("The build needs nothing more that can be offered. Take the souvenir, there is nothing to gain here.")
    end
  end
  local why = needed and "The build needs what is on the table." or upgrade and "The souvenir is an upgrade."
    or "The build does not need the souvenir."
  local what = choosing and format("Shows three echoes, each of another specialization. The one you take decides whose "
    .. "echoes you are offered every 10 levels, and the build is still missing %d of them.", special)
    or "Shows three random echoes, and you take one of them. " .. (state.missing > 0
      and format("The build is still missing %d.", state.missing)
      or format("Nothing is missing, but %d can still get better.", state.rising))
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

-- The same as a step of the auto mode, without the question. The cards that are on the screen do it with their own animation; that
-- would never end while they are put away, so the server is asked directly then. why: the end of the sentence that says it.
local function giveUpStep(step, souvenir, why)
  local text = format("Gives up the souvenir %s for three new cards: %s", E.NameOf(souvenir.spellId, souvenir.quality), why)
  return with(drawStep(step.label, text, nil, function()
    local question, request = StaticPopupDialogs[ASK_DRAW], ProjectEbonhold.CS.REQUEST_PERK_MEMORY_DRAW
    if concealed and request then
      ProjectEbonhold.sendToServer(request, "")
    elseif not concealed and question and question.OnAccept then
      StaticPopup_Hide(ASK_DRAW)               -- the player may have it open
      question.OnAccept()
    else
      return false
    end
    return true
  end), { blind = true })
end

-- When every card stands for a specialization: the one with the most echoes the build is missing.
local function specSteps(choice, state)
  local steps, counts, musts, most, mostMust = {}, {}, {}, 0, 0
  for i, card in ipairs(choice) do
    local _, family = E.SpecOf(card.spellId)
    counts[i], musts[i] = 0, 0
    if family then counts[i], musts[i] = E.MissingOf(state, family) end
    mostMust = max(mostMust, musts[i])
  end
  -- what is mandatory goes first
  for i in ipairs(choice) do
    if musts[i] == mostMust then most = max(most, counts[i]) end
  end
  for i, card in ipairs(choice) do
    local spec, count = E.SpecOf(card.spellId), counts[i]
    if spec then
      local echo = state.byKey[E.KeyOf(card.spellId)]
      local text = format("Chooses %s for this run: every 10 levels you are offered three of its echoes. ", spec)
        .. (count == 0 and "The build needs none of them." or format("The build is still missing %d of them%s.", count,
        musts[i] > 0 and format(", %d of a mandatory echo", musts[i]) or count == most and mostMust == 0
        and ", and no other card stands for more" or ""))
      if echo and echo.missing > 0 and not state.avoided[card.spellId] then
        text = format("%s It needs %s itself, too.", text, E.NameOf(card.spellId, card.quality))
      end
      steps[i] = {
        label = "Choose " .. spec, text = text .. " The server asks before.", asks = true,
        told = format("Chooses %s for this run: your build is still missing %d of its echoes%s.", spec, count,
          musts[i] > 0 and format(", %d of a mandatory one", musts[i]) or ""),
        note = format("|cffffd100Build needs %d%s|r", count, musts[i] > 0 and ", " .. musts[i] .. " mandatory" or ""),
        wanted = count > 0 and count == most and musts[i] == mostMust,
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

-- Whether the build needs this card, but is no better off with it than with the echo that was given up for it. What is mandatory
-- counts in any quality.
local function isNoGain(card, echo)
  return given ~= nil and card.quality <= given.quality and not echo.must and not E.HasPlaceFor(echo, card.quality)
end

-- What the button above each card does, by the card's place in the choice. hidden: the one above the hidden cards.
local function cardSteps(choice, state)
  local steps, needed, upgrade, falls = {}, false, false, false
  local special = perks().currentSpecDraw
  local choosing = special ~= nil and special.chosen == 0
  local souvenir, place = souvenirOf(choice)
  if choosing and not souvenir then return specSteps(choice, state) end
  for i, card in ipairs(choice) do
    local echo = state.byKey[E.KeyOf(card.spellId)]
    if echo and echo.missing > 0 and not state.avoided[card.spellId] then
      steps[i] = neededStep(card, i, echo)
      steps[i].even = isNoGain(card, echo)
      if steps[i].even and card.quality < given.quality then
        steps[i].falls, falls = true, true
        steps[i].text = format("%s You gave up %s that was %s.", steps[i].text,
          given.key == E.KeyOf(card.spellId) and "one" or "another echo", E.QualityName(given.quality))
      else
        needed = true
      end
    end
  end
  local must = false
  for _, step in pairs(steps) do must = must or step.must and not step.falls end
  if must then
    for _, step in pairs(steps) do step.wanted = step.must == true and not step.falls end
  end
  for i, card in ipairs(choice) do
    local echo = not steps[i] and state.byKey[E.KeyOf(card.spellId)]
    local weaker = echo and not state.avoided[card.spellId] and E.UpgradeOf(echo, card.quality)
    if weaker then
      steps[i], upgrade = upgradeStep(card, i, weaker, state), true
      steps[i].wanted = not needed           -- what is still missing goes first
      steps[i].rises = E.Raises(echo, card.quality)
    end
  end
  local other = needed and noStep("The build needs another one of these cards.") or passStep(choice, state, upgrade, falls)
  for i, card in ipairs(choice) do
    if steps[i] and steps[i].falls then steps[i].wanted = not (needed or upgrade or other.run) end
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

-- When nothing else is left to forget: the lowest stack of those the build wants better, as far as the draws can bring that.
-- It is missing then until they do. Never one that is mandatory.
local function lowestRising(state)
  local best, lowest
  for _, echo in ipairs(state.echoes) do
    if echo.best and not echo.must then
      for quality in pairs(echo.stacks.lower) do
        if quality < echo.best and (echo.free[quality] or 0) > 0 and (not best or quality < lowest) then
          best, lowest = echo, quality
        end
      end
    end
  end
  return best and { id = best.ids[lowest], quality = lowest }
end

-- While there is no choice: which echo to forget for a new one, or nil and why there is none.
local function forgetStep(state)
  if not canGain(state) then
    local lower = state.lower > 0 and format(" %d are of a lower quality than in the build, but the draws bring none better.",
      state.lower) or ""
    if state.closed == 0 then return nil, "|cff40ff40Done: this run has everything the build wants.|r" .. lower end
    return nil, format("|cff40ff40Done: you have all that can be offered.|r The other %d need a tome or are not "
      .. "in the draw.%s", state.closed, lower)
  end
  local echo, grown = leastWanted(state), UnitLevel("player") >= MAX_LEVEL
  -- As long as levels bring choices, these go for what is missing. After the last one that can stay so forever: a build that was
  -- exported with the permanent echoes of its player has more of them than a run without these can hold.
  local victim = echo and echo.weakest or (grown or state.missing == 0) and lowestRising(state) or nil
  if not victim and state.missing == 0 then
    return nil, format("Nothing is missing, but %d could still get better. There is nothing left to forget for a new choice.",
      state.rising)
  end
  if not victim and grown then
    return nil, format("Still missing: %d. But there is nothing left to forget for a new choice.%s", state.missing,
      state.lower > 0 and " What is of a lower quality is mandatory, permanent or not offered better." or "")
  end
  if not victim then return nil, "There is nothing left to forget. Your next levels bring new choices." end
  if chargesLeft() == 0 then return nil, "You have no Orb of Lost Memories left." end
  local text = format("Forget one %s for 1 Orb and get a new choice. %s", E.NameOf(victim.id, victim.quality),
    not echo and "Nothing else is left to forget: your build wants it better, " .. (state.missing == 0
      and "but it is missing until the draws bring it again." or "or one that is still missing instead.")
      or echo.want == 0 and "It is not in your build."
      or format("Overflow: your build wants %d of it, you have %d.", echo.want, echo.have))
  if UnitLevel("player") < MAX_LEVEL then
    text = text .. " Your next levels bring choices without an Orb."
  elseif echo and state.missing == 0 then
    text = format("%s Nothing is missing, but %d can still get better.", text, state.rising)
  end
  return with(drawStep("Forget it", text, "orbs", function()
    orbs().ConfirmSpend(victim.id, 1)
    return true
  end), { recount = true, gives = not echo and { key = E.KeyOf(victim.id), quality = victim.quality, missing = state.missing }
    or nil })
end

-- Unfolds the cards of a new choice the player has just asked for; the server's UI may keep them behind a button.
local function reveal()
  if not areFolded() then return end
  local choose = _G.PerkChooseButton
  local button = choose and choose:IsShown() and choose or _G.PerkHideButton
  if button then button:Click() end
end

-- Puts the cards of this choice away. Without its "Select an Echo" the server's UI does not unfold them by itself either.
local function conceal(choice)
  local frame, choose = _G.ProjectEbonholdPerkFrame, _G.PerkChooseButton
  if concealed == choice or not frame then return end
  concealed = choice
  frame:Hide()
  if choose then choose:Hide() end
end

-- Brings them back, and they stay then.
local function unconceal()
  local choice = concealed
  concealed = nil
  if not choice or choice ~= choiceNow() then return end
  if auto then auto.open = choice end
  ProjectEbonhold.PerkUI.Show(choice)
  reveal()
end

local function hitsOf(count) return BE.Count(count, "hit") end

local function stopAuto(reason)
  if not auto then return end
  BE.Print(format("Auto stopped after %s. %s", hitsOf(auto.hits), reason))
  auto = nil
  BE.Cancel("match.auto")
  unconceal()
  M.Refresh()
end

-- For a changed build: what was wanted a moment ago may be the next to be forgotten.
M.Stop = stopAuto

-- Asks for all that an answer would have brought.
local function askAgain()
  for _, name in ipairs({ "RequestGrantedPerks", "RequestChoice" }) do
    if service()[name] then service()[name]() end
  end
  if orbs() then orbs().RequestCharges() end
end

-- The fight is over: with the choice as the server has it now, and not before that is here.
local function wake()
  auto.rests = nil
  local before = choiceNow()
  if waiting or not before or not service().RequestChoice then return end
  service().RequestChoice()
  waiting = { done = function() return choiceNow() ~= before end, quiet = true, till = GetTime() + ANSWER, choice = before }
  BE.After("match.wait", ANSWER, refresh)
end

-- A step of the auto mode has come to nothing. fight: it was done in one, so it may work after that.
local function giveUp(text, reason, fight)
  askAgain()
  if not (auto and fight) then
    BE.Print(text)
    return stopAuto(reason)
  end
  BE.Print(text .. " Auto goes on once the fight is over.")
  auto.rests = true
  if not InCombatLockdown() then wake() end
end

-- Whether all that the next step builds on is here: a new choice, and a new list where one was asked for. A reroll
-- does not change the list, so its cards need no wait.
local function isSettled()
  local choice = choiceNow()
  return choice ~= nil and choice ~= waiting.choice and not (waiting.recount and listNow() == waiting.list)
end

-- Whether the last step is still on its way. Asks for the current state if no answer came.
local function isWaiting()
  if not waiting then return false end
  local now = GetTime()
  if not waiting.free and waiting.done() then
    waiting.free, waiting.list = now + SETTLE, listNow()
    if waiting.hit and auto then
      auto.hits = auto.hits + 1
      if auto.once then stopAuto("That was the hit you wanted it to stop on.") end
    end
    BE.After("match.wait", SETTLE, refresh)          -- also when it is settled before: the rerolls left may come later
    if waiting.reveal then BE.After("match.reveal", REVEAL, reveal) end
    if waiting.recount and service().RequestGrantedPerks then service().RequestGrantedPerks() end
  end
  if waiting.free and isSettled() then
    waiting = nil
    return false
  end
  if now < (waiting.free or waiting.till) then return true end
  local last = waiting
  waiting = nil
  if last.free then return false end
  if last.banish and auto then
    auto.spared = last.choice               -- it goes on with the cards as they are
  elseif not last.quiet then
    giveUp("The server did not answer the last step.", "It does not go on without an answer.", last.fight)
    return waiting ~= nil
  end
  if service().RequestGrantedPerks then service().RequestGrantedPerks() end
  if orbs() then orbs().RequestCharges() end
  return false
end

-- Does what the button says, and only that: the situation may have changed since it was written there.
-- byItself: a step of the auto mode, not a click.
local function act(step, shown, byItself)
  if step and step.run and shown and step.text == shown.text then
    acting = byItself or false
    local sent = step.run()
    acting = false
    if not sent and step.banish and byItself then
      auto.spared = choiceNow()
    elseif not sent and byItself then
      giveUp("The server's UI is busy.", "You can start it again.", InCombatLockdown())
    elseif not sent then
      askAgain()
      BE.Print("The server's UI is busy, try again.")
    elseif not step.asks then
      if byItself and step.spends then auto[step.spends] = auto[step.spends] - 1 end
      -- what cannot be taken back, and what nobody has seen; but not every redraw
      if step.banish or step.blind or step.lasting or concealed and not step.spends then BE.Print(step.text) end
      if step.gives then given = step.gives end
      waiting = { done = step.done, reveal = step.reveal, recount = step.recount, till = GetTime() + ANSWER,
        choice = choiceNow(), hit = byItself and not (step.spends or step.stray or step.even or step.banish or step.blind),
        banish = step.banish, fight = InCombatLockdown() }
      BE.After("match.wait", ANSWER, refresh)
    end
  end
  refresh()
end

-- ---------------------------------------------------------------- auto --

-- For a choice where nothing fits: the card of the highest quality, among equals one of an echo the build has already. Not
-- what the build avoids; nil if that is all there is.
local function strayStep(choice, state)
  local best, most
  for i, card in ipairs(choice) do
    if not state.avoided[card.spellId] then
      local echo = state.byKey[E.KeyOf(card.spellId)]
      local worth = card.quality * 2 + (echo and echo.want > 0 and 1 or 0)
      if not best or worth > most then best, most = i, worth end
    end
  end
  if not best then return nil end
  local card = choice[best]
  return with(takeStep(card, best, "Take it", format("Takes %s: nothing here fits, and it is the best of them.",
    E.NameOf(card.spellId, card.quality))), { stray = true })
end

-- Of the cards on the list of "Auto banish" the one that comes up most; nil if there is none.
local function banishStep(choice, state)
  local special = perks().currentSpecDraw
  if banishesLeft() <= 0 or special and special.chosen == 0 then return nil end        -- these are for the specialization
  local best, first, often
  for i, card in ipairs(choice) do
    -- the server only takes the first three
    if i <= 3 and not (card.isFrozen or card.isCarried or card.isGuaranteed or card.justFrozen) then
      local place, count = BE.Draws.PlaceOf(card.spellId, state)
      if place and (not best or place < first) then best, first, often = i, place, count end
    end
  end
  if not best then return nil end
  local card = choice[best]
  local id = card.spellId
  return {
    label = "Banish", banish = true,
    text = format("Banishes %s for this run: it came up %d times, and your build has none of it.", E.NameOf(id, card.quality),
      often),
    run = function() return service().BanishPerk(best - 1) end,
    done = function() return card.spellId ~= id end,       -- the server's UI puts the new card into the same place
  }
end

-- For the choice of the specialization: the one the build is missing the most echoes of, without the question of the server's UI.
-- A souvenir that hides them goes first, as the mark above the cards has it: one echo is worth less than a specialization. Only a
-- mandatory one is not given up like that. Or nil and what the player has to decide.
local function autoSpec(choice, state)
  local yours = "Your turn: choose your specialization"
  if not settings().spec then return nil, yours end
  local steps = cardSteps(choice, state)
  local souvenir, place = souvenirOf(choice)
  if souvenir then
    local missing, keep = E.MissingOf(state), steps[place]
    if missing == 0 and keep.wanted and keep.run then return keep end
    if missing == 0 or not steps.hidden then return nil, yours end
    if keep.must then return nil, "Your turn: mandatory souvenir, or the specs" end
    return giveUpStep(steps.hidden, souvenir, format("they choose the specialization, and your build is missing %d of these "
      .. "echoes.", missing))
  end
  local best
  for i in ipairs(choice) do
    if steps[i] and steps[i].wanted then
      if best then return nil, "Your turn: two specializations are equal" end
      best = i
    end
  end
  local card = best and choice[best]
  if not card or state.avoided[card.spellId] then return nil, yours end
  local echo = state.byKey[E.KeyOf(card.spellId)]
  local step = takeStep(card, best, steps[best].label, steps[best].told)
  return with(step, { lasting = true, stray = not (echo and echo.missing > 0), run = function()
    StaticPopup_Hide(ASK_SPEC)                 -- the player may have it open
    return step.run()
  end })
end

-- For a choice: first what is to be banished, then the best card the build needs, else the best upgrade, first for what is
-- lower than in the build, else a redraw or the hidden cards beside a souvenir, else any card if the player wants that. Or nil and
-- what the player has to decide.
local function autoCard(choice, state)
  local special = perks().currentSpecDraw
  if special and special.chosen == 0 then return autoSpec(choice, state) end
  local souvenir = souvenirOf(choice)
  if souvenir and not settings().souvenir then return nil, "Your turn: the souvenir, or the hidden cards" end
  local steps, best, most, redraw, worse = cardSteps(choice, state), nil, nil, nil, nil
  local ban = BE.Draws.BansItself() and auto.spared ~= choice and banishStep(choice, state)
  if ban then return ban end
  for i, card in ipairs(choice) do
    local step = steps[i]
    local worth = card.quality + (step.rises and 10 or 0)
    if step.wanted and step.run and (not best or worth > most) then best, most = step, worth end
    if step.spends then redraw = step end
    if step.falls then worse = step end
  end
  if best then return best end
  if redraw and auto[redraw.spends] > 0 then return redraw end
  if steps.hidden and steps.hidden.run then
    return giveUpStep(steps.hidden, souvenir, "your build does not need it.")
  end
  if worse then return worse end               -- still closer to the build than without it
  if not settings().stray then return nil, "Your turn: nothing here fits, take a card" end
  local stray = strayStep(choice, state)
  return stray, not stray and "Your turn: your build avoids all of these" or nil
end

-- The next step of the auto mode. Or nil, what it waits for, and whether that is the end.
local function autoPlan(choice, state)
  if auto.rests then return nil, "Waits for the end of the fight" end
  if choice then return autoCard(choice, state) end
  local step, why = forgetStep(state)
  local short = step ~= nil and step.gives ~= nil and auto.orbs < RESERVE
  if step and auto.orbs > 0 and not short then return step end
  -- a build that is complete ends it, unless it is to take the cards of the levels still to come as well
  if UnitLevel("player") < MAX_LEVEL and (settings().stray or canGain(state) and not short) then
    return nil, "Waits for the choice of your next level"
  end
  if short then
    why = format("Only echoes of your build are left to forget. It does that with %d Orbs or more, to find them again.",
      RESERVE)
  elseif step then
    why = "It has spent the Orbs you allowed."
  end
  return nil, why, true
end

local function autoStep()
  if not auto or waiting then return end
  local choice = choiceNow()
  local step = autoPlan(choice, E.Compare())
  if not step then return refresh() end          -- something has changed in the meantime: the bar says so
  if choice and areFolded() then
    if auto.unfolded == choice then return stopAuto("You have folded the cards.") end
    auto.unfolded = choice
    reveal()                    -- the player sees what it takes, and can stop it
    return BE.After("match.auto", AUTO_PAUSE, autoStep)
  end
  act(step, step, true)
end

-- What it waits for, as the end of a sentence of ours: some of these texts have a full stop of their own.
local function waitsFor() return auto and auto.waits and (auto.waits:gsub("%.$", "")) end

-- What the auto mode makes of the situation. The pause before a step begins anew for new cards.
local function drive(choice, state)
  if not auto then return end
  local step, why, over = autoPlan(choice, state)
  if over then return stopAuto(why) end
  local scene = choice or false
  if not step or auto.scene ~= scene then BE.Cancel("match.auto") end
  auto.waits, auto.scene = not step and why or nil, scene
  if step then BE.Once("match.auto", choice and AUTO_PAUSE or 0, autoStep) end
  if not choice or auto.rests then return end
  if not step then
    unconceal()                                -- the player has to decide
  elseif hides and auto.open ~= choice then
    conceal(choice)
  end
end

local function toggleAuto()
  if auto then return stopAuto("You turned it off.") end
  local limits = settings()
  auto = { orbs = limits.orbs, rerolls = limits.rerolls, hits = 0 }
  BE.Print(format("Auto: brings your run closer to the build by itself, for up to %s and %s.",
    BE.Count(auto.orbs, "Orb"), BE.Count(auto.rerolls, "reroll")))
  refresh()
end

-- Whether "Auto" matches the run now.
function M.RunsItself() return auto ~= nil end

-- Whether the auto mode takes the best card where nothing fits. For its bar and the page "Options".
function M.TakesStray() return settings().stray end
function M.SetTakesStray(value)
  settings().stray = value
  M.Refresh()               -- it may be waiting for the player with just such a choice
end

-- Whether it decides about a souvenir, for the same two.
M.SOUVENIR_TEXT = "A souvenir is an echo of your last finished build, with three hidden cards beside it. \"Auto\" keeps it if your "
  .. "build needs it or if it is an upgrade. Any other it gives up for the three cards, without asking you.\n\nA souvenir that is "
  .. "given up is lost for this run, and only comes back once that build is finished again.\n\n|cffff9040The rules of the server "
  .. "forbid automation. This is newer than what the GMs have looked at so far. Use it at your own risk.|r"
function M.TakesSouvenirs() return settings().souvenir end
function M.SetTakesSouvenirs(value)
  settings().souvenir = value
  M.Refresh()
end

-- And whether it chooses the specialization.
M.SPEC_TEXT = "Once in a run every card stands for a specialization. \"Auto\" takes the one your build is missing the most echoes "
  .. "of, mandatory ones first. If a souvenir hides these cards, it gives that up without asking, even if your build needs it: a "
  .. "specialization brings more than one echo.\n\nIt waits for you if the souvenir is mandatory, if two specializations are equal, "
  .. "or if your build needs none or avoids the echo on the card.\n\nThe choice holds for the whole run."
  .. "\n\n|cffff9040The rules of the server forbid automation. This is newer than what the GMs have looked at so far. Use it at your "
  .. "own risk.|r"
function M.TakesSpec() return settings().spec end
function M.SetTakesSpec(value)
  settings().spec = value
  M.Refresh()
end

-- The player takes, redraws or forgets something: the auto mode steps back, unless it waits for just that.
local function onPlayerStep()
  if auto and not acting and not auto.waits then stopAuto("You took a step yourself.") end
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

-- What a click does, in the words of the button.
local function stepHint(step)
  local text = step.label:gsub(" %(.-%)$", "")          -- without its numbers
  return "Click: " .. text:sub(1, 1):lower() .. text:sub(2)
end

local function paintButton(button, frame, step, busy)
  button:SetFrameLevel(frame:GetFrameLevel() + 12)         -- above the card, which rises under the mouse
  button:SetLabel(step.label)
  button.note:SetText(step.note or "")
  button:SetSelected(step.wanted)
  button:SetActive(step.run ~= nil and not busy)
  UI.Tip(button, step.label, step.text, stepHint(step))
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
  if not before or not (active or auto) or waiting and not waiting.free then return end   -- that one waits for it, too
  waiting = { done = function() return listNow() ~= before end, quiet = true, till = GetTime() + ANSWER }
  BE.After("match.wait", ANSWER, refresh)
end

-- -------------------------------------------------------------- window --

local function buildWindow()
  local ui = ProjectEbonhold.PerkUI
  local scale = ui and ui.GetScale and ui.GetScale() or 1
  window = UI.Window(nil, "Match run", 400, 194)      -- no name: Escape is for the windows behind it
  window:ClearAllPoints()
  -- its button lies where the one of the middle card is
  window:SetPoint("BOTTOM", UIParent, "CENTER", 0, MIDDLE * scale - UI.FOOT - 11)
  window.numbers = UI.Text(window, "GameFontHighlightSmall")
  window.numbers:SetPoint("TOPLEFT", UI.PAD, -UI.TOP)
  window.numbers:SetPoint("TOPRIGHT", -UI.PAD, -UI.TOP)
  window.numbers:SetHeight(50)
  window.numbers:SetJustifyV("TOP")
  window.next = UI.Text(window, "GameFontHighlight")
  window.next:SetPoint("TOPLEFT", UI.PAD, -90)
  window.next:SetPoint("TOPRIGHT", -UI.PAD, -90)
  window.next:SetHeight(46)
  window.next:SetJustifyV("TOP")
  window.button = UI.Button(window, "", 150, function()
    if not waiting then act(E.FitsClass() and not choiceNow() and forgetStep(E.Compare()), forget) end
  end)
  window.button:SetPoint("BOTTOM", 0, UI.FOOT)
  window:SetScript("OnHide", function(self)
    if folding or self:IsShown() then return end         -- it steps aside, or the whole UI is hidden
    active = false
    M.Refresh()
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
  local must = E.MustText(state)
  local numbers = format("|cffffd100%s|r: %d of %d%s\n%s\n%s%d can be forgotten, %s", E.Title(), state.matched, state.want,
    must ~= "" and ", " .. must or "", E.Numbers(state), E.UpgradeLine(state), state.extra,
    BE.Count(chargesLeft(), "Orb"))
  if state.closed > 0 then numbers = format("%s, %d cannot be offered", numbers, state.closed) end
  window.numbers:SetText(numbers)
  window.next:SetText(busy and "|cff909090Waiting for the server ...|r" or forget and forget.text or why)
  window.button:SetLabel(forget and forget.label or "Nothing to do")
  window.button:SetActive(forget ~= nil and not busy)
  window.button.tipHint = forget and stepHint(forget)
  UI.Tip(window.button, forget and forget.label or "Nothing to do", forget and forget.text or why)
  window:Show()
end

-- ----------------------------------------------------------------- bar --

local function closeBar()
  stopAuto("You closed the bar.")
  active = false
  refresh()
end

local function showHelp()
  GameTooltip:SetText("Match run", 1, 0.82, 0)
  GameTooltip:AddLine("\"Auto\" does the steps of \"Match run\" by itself, until it has spent what you allow here. A hit "
    .. "is a card it took because your build needs it, or as an upgrade. One that is no better than the echo it has just forgotten "
    .. "for it is none.", 1, 1, 1, true)
end

-- Whether "Auto" stops with its next hit; each start begins without.
local function toggleOnce(button)
  if not auto then return end
  auto.once = not auto.once
  refresh()
  if GameTooltip:IsOwned(button) then button:GetScript("OnEnter")(button) end         -- its "Click: ..." has changed
end

local function toggleHides(button)
  hides = not hides
  if not hides then unconceal() end
  refresh()
  if GameTooltip:IsOwned(button) then button:GetScript("OnEnter")(button) end
end

-- A box for how many of something the auto mode may spend; empty is none.
local function limitBox(key, label, width, tip)
  local box = UI.EditBox(bar, width, "0", function(text) settings()[key] = tonumber(text) or 0 end, label)
  box:SetNumeric(true)
  box:SetMaxLetters(3)
  box:SetText(tostring(settings()[key]))
  UI.Tip(box, label .. " at most", tip)
  return box
end

-- No higher than this: below it stands the headline of the server's UI for the choice of a specialization.
local function buildBar()
  bar = UI.Bar(120, settings(), showHelp, closeBar, "Closes \"Match run\" and stops \"Auto\".")
  bar:SetFrameStrata("FULLSCREEN")         -- above the cards: it can be stopped while they are there
  bar.text = UI.Text(bar, "GameFontHighlightSmall")
  bar.text:SetPoint("TOPLEFT", 8, -7)
  bar.text:SetPoint("TOPRIGHT", -44, -7)
  bar.text:SetHeight(12)
  bar.auto = UI.Button(bar, "", 62, toggleAuto)
  bar.auto:SetPoint("BOTTOMLEFT", 8, 77)
  bar.auto.tip = "Takes the cards your build needs, then upgrades, and redraws a choice without either. Without a "
    .. "choice it forgets echoes that are wrong or overflow, the lowest quality first. Once there are none, it goes on with the "
    .. "lowest ones your build wants better, as long as it may spend " .. RESERVE .. " Orbs or more. A choice where "
    .. "nothing fits, a souvenir and the choice of your specialization are left to you, unless you check the boxes below."
    .. "\n\nIt stops when the build is complete, when it has spent what you allow, when you take a step yourself or change the "
    .. "build, or with another click. If it takes the best card when nothing fits, a complete build only ends it at level "
    .. MAX_LEVEL .. ". It goes on in a fight. Should the "
    .. "server not answer there, it waits until that is over." .. BE.Always.RISK
  bar.orbs = limitBox("orbs", "Orbs", 80, "So many Orbs of Lost Memories \"Auto\" may spend each time you start it, to forget "
    .. "echoes and to redraw what comes for them.")
  bar.orbs:SetPoint("LEFT", bar.auto, "RIGHT", UI.GAP, 0)
  bar.rerolls = limitBox("rerolls", "Rerolls", 92, "So many rerolls of this run \"Auto\" may use each time you start it.")
  bar.rerolls:SetPoint("LEFT", bar.orbs, "RIGHT", UI.GAP, 0)
  bar.state = UI.Text(bar, "GameFontHighlightSmall")
  bar.state:SetPoint("LEFT", bar.auto, "RIGHT", UI.GAP, 0)
  bar.state:SetSize(244, 12)
  bar.stray = UI.Check(bar, "Take the best card when nothing fits", M.TakesStray, M.SetTakesStray,
    "For leveling. When your build needs none of the cards and \"Auto\" may not redraw them any more, it takes the one of "
      .. "the highest quality instead of waiting for you. It goes on like that up to level " .. MAX_LEVEL .. ", even once "
      .. "your build is complete.\n\nWith 0 Orbs it only takes cards and forgets nothing. Cards your build avoids are still left "
      .. "to you, and without the boxes below a souvenir and the choice of your specialization as well.")
  bar.stray:SetPoint("BOTTOMLEFT", 8, 56)
  bar.souvenir = UI.Check(bar, "Decide about souvenirs", M.TakesSouvenirs, M.SetTakesSouvenirs, M.SOUVENIR_TEXT)
  bar.souvenir:SetPoint("BOTTOMLEFT", 8, 38)
  bar.spec = UI.Check(bar, "Choose the specialization", M.TakesSpec, M.SetTakesSpec, M.SPEC_TEXT)
  bar.spec:SetPoint("BOTTOMLEFT", 8, 20)
  bar.hide = UI.Button(bar, "Hide this session", 112, toggleHides)
  bar.hide:SetPoint("BOTTOMRIGHT", -8, 30)
  bar.ban = UI.Check(bar, "Auto banish what comes up most", BE.Draws.BansItself, BE.Draws.SetBansItself,
    BE.Draws.BAN_TEXT .. BE.Always.RISK)
  bar.ban:SetPoint("BOTTOMLEFT", 8, 2)
  bar.once = UI.Button(bar, "Stop on next hit", 112, toggleOnce)
  bar.once:SetPoint("BOTTOMRIGHT", -8, 5)
end

local function paintBar()
  if active and not bar then buildBar() end
  if not bar then return end
  local limited = auto ~= nil
  bar.auto:SetLabel(auto and "Stop" or "Auto")
  bar.auto:SetSelected(auto)
  UI.Tip(bar.auto, auto and "Stop" or "Auto", bar.auto.tip, auto and "Click: stop it" or "Click: start it")
  bar.stray:Sync()
  bar.ban:Sync()
  bar.souvenir:Sync()
  bar.spec:Sync()
  bar.hide:SetSelected(hides)
  UI.Tip(bar.hide, "Hide this session", "Keeps the cards off your screen while \"Auto\" runs. It chooses all the same, and the chat "
    .. "says what it takes, gives up or banishes. The cards come up when it is your turn, and when \"Auto\" ends. "
    .. "It stays like this until you click again, reload or log out.", hides and "Click: show the cards again"
    or "Click: hide the cards")
  bar.once:SetActive(auto)
  bar.once:SetSelected(auto and auto.once)
  UI.Tip(bar.once, "Stop on next hit", "\"Auto\" goes on until it has taken the next card your build needs, or an upgrade, and stops "
    .. "then. So it does not end between forgetting an echo and the card for it. It can stop before that, for example when it has "
    .. "spent what you allow.", auto and auto.once and "Click: go on after the next hit" or "Click: stop on the next hit")
  UI.Show(bar.orbs, not limited)
  UI.Show(bar.rerolls, not limited)
  UI.Show(bar.state, limited)
  if auto then
    bar.text:SetText(format("|cff40ff40%s|r, left to spend: %s, %s", hitsOf(auto.hits),
      BE.Count(auto.orbs, "Orb"), BE.Count(auto.rerolls, "reroll")))
    bar.state:SetText(auto.waits and "|cffffd100" .. auto.waits .. "|r"
      or auto.once and "Matching your run until the next hit ..." or hides and "Matching your run, cards hidden ..."
      or "Matching your run ...")
  else
    bar.text:SetText("|cffffd100Match run|r by itself, for at most:")
  end
  UI.Show(bar, active)
end

function refresh()
  BE.Twink.Refresh("echoes")
  BE.Twink.Refresh("bans")
  if not E.KnowsRun() then return end        -- just logged in: E.Refresh() calls again once the list is there
  local choice = choiceNow()
  if not E.FitsClass() then
    active, waiting = false, nil
    stopAuto("There is no build for your class.")
  end
  awaitList(choice)
  if not (active or waiting or auto or choice and E.FitsClass()) then
    paintCards({}, false)
    paintHidden()
    paintBar()
    return foldWindow()
  end
  local busy = isWaiting()
  local state = E.Compare()
  -- a card is taken: they all fly off
  local leaving = busy and not (waiting.reveal or waiting.free or waiting.banish)
  -- it is back, or another one the build was missing has its place; or this is not the same run or build any more
  if given and not choice and not busy and state.missing ~= given.missing + 1 then given = nil end
  local steps = choice and not leaving and cardSteps(choice, state) or {}
  paintCards(steps, busy)
  paintHidden(steps.hidden, choice, busy)
  if not busy then drive(choice, state) end
  paintBar()
  if choice or auto or not active then return foldWindow() end
  -- after a card was taken the next choice may be on its way: no window for the blink of an eye
  if busy and not window:IsShown() then return end
  paintWindow(state, busy)
end

local function open()
  if not window then buildWindow() end
  active = true
  if orbs() then orbs().RequestCharges() end
end

-- Starts to turn what is too many into new choices; a choice on the table comes first.
function M.Open()
  if not E.FitsClass() then return end
  open()
  unconceal()
  if choiceNow() then reveal() end
  refresh()
  window:Raise()
end

-- "Auto" for the Twink helper. Its bar comes up with it: that says what it does, and stops it.
function M.SetRunsItself(value)
  if value == M.RunsItself() then return end
  if value then
    if not E.KnowsRun() then return BE.Print("The server has not said yet which echoes you have.") end
    if not E.FitsClass() then return BE.Print("There is no echo build for your class yet.") end
    open()
  end
  toggleAuto()
end

-- For the button "Banish" of the Twink helper: what it would do with the cards on the table, and doing it.
local function banishNow()
  local choice = not waiting and choiceNow()
  return choice and E.FitsClass() and banishStep(choice, E.Compare()) or nil
end
function M.Banishable()
  local step = banishNow()
  return step and step.text
end
function M.Banish()
  local step = banishNow()
  act(step, step)
end

-- For Twink.lua.
local function lookShort()
  if not E.KnowsRun() then return { text = "Waiting for the server", more = "The server has not said yet which echoes you have." } end
  if not E.FitsClass() then
    return { text = "No build yet", more = "There is no echo build for your class yet. Paste one, or take over the setup of "
      .. "another character.", label = "Paste build", hint = "open the page for it", run = function() BE.OpenPage("echoes") end }
  end
  local state = E.Compare()
  local must = E.MustText(state)
  local item = { text = format("%d of %d", state.matched, state.want),
    more = format("%s: %d of %d in this run.\n%s%s", E.Title(), state.matched, state.want, E.Numbers(state),
      must ~= "" and "\n" .. must or "") }
  local waits = waitsFor()
  if auto then item.more = format("%s\n\n%s.", item.more, waits or "Matching your run") end
  local step, why = forgetStep(state)
  local choice = choiceNow()
  if not step and not choice then
    if not (waits and why:find(waits, 1, true)) then item.more = item.more .. "\n\n" .. why end
    item.done = not canGain(state) and state.closed == 0
  end
  if choice then
    item.text, item.now = item.text .. ", a choice is open", true
    item.label, item.hint, item.run = "Show cards", "show the cards, with what your build needs above them", M.Open
  elseif auto then                        -- it does the steps, so there is no window for them
    item.label, item.hint, item.run = "Stop auto", "stop it", function() M.SetRunsItself(false) end
  elseif step then
    item.now, item.more = true, item.more .. "\n\n" .. step.text
    item.label, item.hint, item.run = "Match run", "open its window, every step takes a click there", M.Open
  elseif UnitLevel("player") < MAX_LEVEL and (settings().stray or canGain(state)) then
    item.more = item.more .. "\n\n\"Auto\" takes the cards of your next levels by itself." .. BE.Always.RISK
    item.label, item.hint, item.run = "Start auto", "start it", function() M.SetRunsItself(true) end
  end
  if state.musts > 0 and not choice then
    item.text = format("%s, %d of %d mandatory", item.text, state.hits, state.musts)
  end
  return item
end

BE.Twink.Add({ key = "echoes", name = "Echoes", icon = "Interface\\Icons\\INV_Misc_Rune_01", page = "echoes",
  about = "The echoes of your run, by the build you have pasted.", look = lookShort,
  auto = { get = M.RunsItself, set = M.SetRunsItself,
    tip = "\"Auto\" of \"Match run\": takes the cards your build needs, then upgrades, and uses Orbs and rerolls for them. Its bar "
      .. "comes up with it and says how many of these it may spend. It goes on in a fight.\n\nIt is off again once you close that "
      .. "bar, take a step yourself, or reload, and when there is nothing left to do." } })

-- For every change of the build, the run, the choice on screen or the Orbs. At once if a step waits for just that.
function M.Refresh() BE.Once("match.refresh", waiting and 0 or 0.1, refresh) end

-- For new cards: with the next frame, so that they come up with their buttons.
local function refreshCards() BE.Once("match.refresh", 0, refresh) end

-- A new choice is about to come up, or the same one once more.
local function onShow()
  local choice = choiceNow()
  concealed = nil
  if auto and hides and choice and auto.open ~= choice then conceal(choice) end
  refreshCards()
end

-- One card has changed, after a banish. If the cards are folded, the server's UI shows this one again without a picture: it
-- could not be seen, but clicked.
local function refreshCard(index)
  local frame = areFolded() and type(index) == "number" and frameOf(index + 1)
  if frame then frame:Hide() end
  refreshCards()
end

BE.OnReady(function()
  BE.On("PLAYER_REGEN_ENABLED", function()
    if not auto then return end
    auto.unfolded = nil             -- cards folded away for the fight are no reason to stop
    if auto.rests then wake() end
    M.Refresh()
  end)
  -- the server's UI calls these for a new choice or card, once a choice is made, and when the Orbs change;
  -- a new list of echoes arrives through EchoBuild.lua, and a little sooner through the journal if a step waits for it
  local ui = ProjectEbonhold.PerkUI
  if type(ui) ~= "table" then return end
  for name, update in pairs({ Show = onShow, UpdateSinglePerk = refreshCard, Hide = M.Refresh,
    RefreshBanishText = M.Refresh }) do
    if type(ui[name]) == "function" then hooksecurefunc(ui, name, update) end
  end
  local journal = ProjectEbonhold.EchoJournal
  if type(journal) == "table" and type(journal.OnDataChanged) == "function" then
    hooksecurefunc(journal, "OnDataChanged", function()
      if waiting then refreshCards() end
    end)
  end
  for part, names in pairs({ [service()] = { "SelectPerk", "RequestReroll", "BanishPerk", "FreezePerk" },
    [orbs() or {}] = { "RerollOffer", "ConfirmSpend", "ConfirmSpendMarked", "ConfirmUpgrade" } }) do
    for _, name in ipairs(names) do
      if type(part[name]) == "function" then hooksecurefunc(part, name, onPlayerStep) end
    end
  end
  M.Refresh()
end)
