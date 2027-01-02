-- BetterEbon - Echo Draws: how often each echo was offered, as a help to choose what to banish.
--
-- A banish keeps an echo out of the draw for the rest of the run. It brings the most with those that come up often and
-- are of no use to the build of EchoBuild.lua: every card they no longer take can be one the build needs.
--
-- Counted is every card the draw has brought: for a level, a reroll or an Orb, and the one that comes for a banished
-- one. Not counted are a frozen card that comes back, a souvenir of the last build, which is no draw, and a choice the
-- server sends once more, as it does after a /reload.
--
-- Every quality of an echo is an echo of its own to the server, and nobody says whether a banish takes all of them. So
-- they are counted one by one; the page shows them as one echo and names the qualities.
--
-- The page shows it, and the tooltip of the server's own "Banish" button for its card. It also makes the list of "Auto
-- banish": what came up most and is not in the build. Nothing here banishes anything, EchoMatch.lua does that in its auto
-- mode if the player has turned it on for this character.
--
-- Every character counts for itself, and that list goes by all characters of its class together: the draw is the same for
-- them, so a new one does not begin at nothing. Other classes are offered other echoes and are left out. The numbers can be
-- exported (ShareBuild.lua) for another account or somebody else; imported ones count for the class as well, and are kept
-- apart from those that were counted here.

local _, BE = ...
local UI, E = BE.UI, BE.Echoes
local D = {}
BE.Draws = D

local ipairs, pairs, format, lower = ipairs, pairs, string.format, string.lower
local concat, sort, floor = table.concat, table.sort, math.floor

local CARDS = 6             -- so many card frames has the server's UI at most
local HEAD = 18             -- the heads of the columns
local BEST = 3              -- so many echoes the page names as the best to banish
local OFTEN = 2             -- how often one must have come up for that
local TOPS = { 5, 10, 20, 40 }      -- so many echoes the list of "Auto banish" can have, the second until the player chooses
local EXPORTED = 60         -- so many echoes of the statistics are exported, those that came up most

local data                  -- of this character: { class, run, now, all, last }. run = when the run began, now and all are the
                            -- counters of the run and of all runs, last = the spellIds of the last choice, by place,
                            -- ban = { on, top } for "Auto banish"
local together              -- the counter of all runs of all characters of this class, see addUp()
local shown                 -- the choice that was read last, as the table of the server's UI
local hooked = {}           -- the "Banish" buttons that have our lines in their tooltip
local page, list
local terms = {}            -- what is searched
local sortBy, down = "count", true

local function settings() return BE.db.draws end
local function service() return ProjectEbonhold.PerkService or {} end

-- { choices, cards, seen = { [spellId] = times } }
local function newCounter() return { choices = 0, cards = 0, seen = {} } end

-- The counter that was imported for this class, if there is one.
local function given() return settings().given[data.class] end

-- How often each echo came up in these counters, all of its qualities together, and in how many choices.
local function sumUp(counters)
  local sums, choices = {}, 0
  for _, counter in ipairs(counters) do
    choices = choices + counter.choices
    for id, times in pairs(counter.seen) do
      local key = E.KeyOf(id)
      sums[key] = (sums[key] or 0) + times
    end
  end
  return sums, choices
end

-- Whether all of these numbers can be a part of the others: then they are those of one of our characters, and would count twice.
-- It goes by the echo, not by the quality: an export has all of them under the best one.
local function isIn(counter, others)
  local sums, choices = sumUp(others)
  if counter.choices > choices then return false end
  for key, times in pairs((sumUp({ counter }))) do
    if times > (sums[key] or 0) then return false end
  end
  return true
end

-- Adds up what all characters of this class have counted, once at the login: from then on only this one counts.
local function addUp()
  local class, chars = data.class, settings().chars
  together = newCounter()
  for key, one in pairs(chars) do
    if not one.class then                -- it has counted before the class was kept here
      local known = BE.Chars.All()[key] or BE.Stats.Chars()[key]
      one.class = known and known.class
    end
    if one.class == class then
      together.choices, together.cards = together.choices + one.all.choices, together.cards + one.all.cards
      for id, times in pairs(one.all.seen) do together.seen[id] = (together.seen[id] or 0) + times end
    end
  end
  -- imported ones that ours have caught up with for every echo say nothing new any more
  if given() and isIn(given(), { together }) then settings().given[class] = nil end
  -- before the numbers were shared, each character had imported ones of its own, most of them from another one of ours
  for _, one in pairs(chars) do
    if one.class == class and one.given then
      if not isIn(one.given, { together, given() }) and one.given.choices > (given() or newCounter()).choices then
        settings().given[class] = one.given
      end
      one.given = nil
    end
  end
end

-- --------------------------------------------------------------- count --

-- A new run begins with new counters.
local function checkRun()
  local run = BE.Stats.Mine().run
  if data.run ~= run.at then data.run, data.now = run.at, newCounter() end
end

local function isRepeated(choice)
  if #data.last ~= #choice then return false end
  for i, card in ipairs(choice) do
    if data.last[i] ~= card.spellId then return false end
  end
  return true
end

-- Counts what is new in the choice on the table. A new choice is a new table; for a banished card the server's UI puts
-- another one into the same table.
local function countChoice(choice)
  local replaced = choice == shown
  shown = choice
  if isRepeated(choice) then return end
  checkRun()
  local fresh = 0
  for i, card in ipairs(choice) do
    local id = card.spellId
    local kept = card.isFrozen or card.isCarried or card.isGuaranteed or replaced and data.last[i] == id
    if not kept then
      fresh = fresh + 1
      for _, counter in ipairs({ data.now, data.all, together }) do counter.seen[id] = (counter.seen[id] or 0) + 1 end
    end
    data.last[i] = id
  end
  for i = #data.last, #choice + 1, -1 do data.last[i] = nil end
  for _, counter in ipairs({ data.now, data.all, together }) do
    counter.cards = counter.cards + fresh
    if fresh > 0 and not replaced then counter.choices = counter.choices + 1 end
  end
end

-- ---------------------------------------------------------------- read --

-- The echoes that are banished in this run: key of the echo -> quality -> 1.
local function listBanished()
  local banished = {}
  for _, id in ipairs(service().GetBanishedPerks and service().GetBanishedPerks() or {}) do
    local key = E.KeyOf(id)
    banished[key] = banished[key] or { id = id, stacks = {} }
    banished[key].stacks[E.QualityOf(id)] = 1
  end
  return banished
end

-- All qualities of an echo in a counter: how often together, and by quality.
local function countOf(counter, key)
  local count, stacks = 0, {}
  for id, times in pairs(counter.seen) do
    if E.KeyOf(id) == key then
      local quality = E.QualityOf(id)
      count, stacks[quality] = count + times, (stacks[quality] or 0) + times
    end
  end
  return count, stacks
end

-- "22 choices": an echo came up once in so many of them, on average.
local function onceIn(counter, count)
  if count == 0 then return "" end
  local every = floor(counter.choices / count + 0.5)
  return every > 1 and every .. " choices" or "each choice"
end

-- What the build makes of an echo: a text, and a number to sort by. echo: its entry of E.Compare(), if there is one.
local function standingOf(echo)
  if not echo or echo.want == 0 then return "|cffff6060not in the build|r", 0 end
  if echo.missing > 0 then return format("|cffffd100needs %d more|r", echo.missing), 4 end
  if echo.rising then return "|cffffd100needs it better|r", 3 end
  if echo.upgradeable > 0 then return "|cffc080ffupgradeable|r", 2 end
  return "|cff40ff40has enough|r", 1
end

local function compareRun() return E.FitsClass() and E.KnowsRun() and E.Compare() or nil end

-- The lines about an echo for a tooltip.
local function addLines(tip, key, state)
  local parts = { { "This run", data.now }, { "All runs", data.all } }
  if together.choices > data.all.choices then parts[3] = { "All of this class", together } end
  for _, part in ipairs(parts) do
    local count, stacks = countOf(part[2], key)
    local often = count > 0 and format("%dx, once in %s", count, onceIn(part[2], count)) or "not offered yet"
    tip:AddDoubleLine(part[1], often, 1, 0.82, 0, 1, 1, 1)
    if count > 0 then tip:AddDoubleLine(" ", E.ListQualities(stacks), 1, 1, 1, 1, 1, 1) end
  end
  local imported = given() and countOf(given(), key) or 0
  if imported > 0 then tip:AddDoubleLine("Imported numbers", imported .. "x", 1, 0.82, 0, 1, 1, 1) end
  if state then tip:AddDoubleLine("Your build", (standingOf(state.byKey[key])), 1, 0.82, 0, 1, 1, 1) end
end

-- -------------------------------------------------------- auto banish --

local function ban()
  if not data.ban then data.ban = { on = false, top = TOPS[2] } end
  return data.ban
end

-- The echoes that came up most for this class, with the imported numbers: { key, id, count }, the most frequent first.
local function mostOffered(skip)
  local byKey, sorted = {}, {}
  for _, counter in ipairs({ together, given() }) do
    for id, times in pairs(counter.seen) do
      local key = E.KeyOf(id)
      if not skip(key) then
        local entry = byKey[key]
        if not entry then
          entry = { key = key, id = id, count = 0 }
          byKey[key], sorted[#sorted + 1] = entry, entry
        end
        if E.QualityOf(id) > E.QualityOf(entry.id) then entry.id = id end
        entry.count = entry.count + times
      end
    end
  end
  sort(sorted, function(a, b)
    if a.count ~= b.count then return a.count > b.count end
    return a.key < b.key
  end)
  return sorted
end

-- Those of them that are not in the build, at most so many: state is what E.Compare() says, gone = listBanished() to leave those
-- out as well.
local function uselessOf(state, most, gone)
  local sorted = mostOffered(function(key)
    local echo = state.byKey[key]
    return echo ~= nil and echo.want > 0 or gone ~= nil and gone[key] ~= nil
  end)
  for i = #sorted, 1, -1 do
    if i > most or sorted[i].count < OFTEN then sorted[i] = nil end
  end
  return sorted
end

-- The list of "Auto banish" for the build.
local function banList(state) return uselessOf(state, ban().top) end

-- For EchoMatch.lua: whether it banishes by itself, and where an echo is on that list, with how often it came up.
function D.BansItself() return data ~= nil and ban().on end
function D.SetBansItself(on)
  ban().on = on
  D.Refresh()
  BE.Match.Refresh()
end
function D.PlaceOf(id, state)
  local key = E.KeyOf(id)
  for i, entry in ipairs(banList(state)) do
    if entry.key == key then return i, entry.count end
  end
end
D.BAN_TEXT = "Banishes an echo as soon as it is offered, if it is one of those that came up most for all your characters of this "
  .. "class and your build has none of it. Another card comes in its place, and that echo stays away for the rest of the run. It "
  .. "uses the banishes of the run until there are none left, and leaves frozen cards, souvenirs and the choice of your "
  .. "specialization alone.\n\nIt works while \"Auto\" of \"Match run\" runs. It is turned on for each character. The page "
  .. "\"Echo Draws\" shows the list."

local function export()
  local sorted = mostOffered(function() return false end)
  if #sorted == 0 then return nil, "nothing is counted yet." end
  local pieces, count = {}, math.min(#sorted, EXPORTED)
  for i = 1, count do pieces[i] = sorted[i].id .. "," .. sorted[i].count end
  local choices, set = together.choices + (given() and given().choices or 0), ban()
  return format("%d;%d;%d;%s", choices, set.on and 1 or 0, set.top, concat(pieces, ";")),
    format("the %d echoes that came up most for this class, in %d choices, auto banish is %s", count, choices,
      set.on and "on" or "off")
end

-- What ShareBuild.lua shows and gives to take(). new: the numbers of somebody else, nil if there is only the setting.
local function offer(on, top, new)
  local count = 0
  for _ in pairs(new and new.seen or {}) do count = count + 1 end
  return { given = new, on = on, top = top,
    text = new and format("%d echoes that came up most, in %d choices", count, new.choices)
      or format("\"Auto banish\" is %s, with the top %d", on and "on" or "off", top),
    effect = format("%s %s", new and format("Counts for the list of \"Auto banish\" of all your characters of this class, beside "
      .. "your own numbers%s.", given() and " and instead of those you have imported before" or "")
      or "Your characters of this class share their numbers already, so this is only about the setting.",
      on and "Turns \"Auto banish\" on for this character." or "\"Auto banish\" stays on or off as it is.") }
end

-- Another character of this class: its numbers count here already.
local function settingOf(who)
  local set = (settings().chars[who] or {}).ban
  return set and offer(set.on, set.top) or nil
end

-- setup: the template of ours it comes from, nil for a pasted code.
local function import(piece, class, setup)
  if class ~= select(2, UnitClass("player")) then return nil, BE.Share.OtherClass(class) end
  local choices, on, top, rest = piece:match("^(%d+);([01]);(%d+);(.+)$")
  if not choices then return nil, "This part cannot be read." end
  local seen, count = {}, 0
  for id, times in rest:gmatch("(%d+),(%d+)") do
    id, times = tonumber(id), tonumber(times)
    if count < EXPORTED and GetSpellInfo(id) then seen[id], count = math.min(times, 99999), count + 1 end
  end
  if count == 0 then return nil, "This part cannot be read." end
  local size = TOPS[2]
  for _, number in ipairs(TOPS) do
    if number == tonumber(top) then size = number end
  end
  local new = { choices = tonumber(choices), cards = 0, seen = seen }
  return offer(on == "1", size, not setup and not isIn(new, { together, given() }) and new or nil)
end

BE.Share.Add({ key = "bans", name = "Banish list", icon = "Interface\\Icons\\Spell_Shadow_Teleport", write = export,
  read = import, from = settingOf,
  tip = "Which echoes your characters of this class were offered most, and the setting of \"Auto banish\", which goes by it.",
  take = function(new)
    if new.given then settings().given[data.class] = new.given end
    data.ban = { on = new.on or ban().on, top = new.top }
    D.Refresh()
    BE.Match.Refresh()
  end })

-- ------------------------------------------------------------- tooltip --

local function showOnBanish(button)
  local id = button._card and button._card._spellId
  if not id or not GameTooltip:IsOwned(button) then return end
  checkRun()
  GameTooltip:AddLine(" ")
  GameTooltip:AddLine("How often you were offered " .. E.NameOf(id), 1, 1, 1)
  addLines(GameTooltip, E.KeyOf(id), compareRun())
  GameTooltip:Show()
end

-- The server's UI makes the frames of the cards when it needs them.
local function hookButtons()
  for n = 1, CARDS do
    local frame = _G["PerkChoice" .. n]
    local button = frame and frame.banishCardButton
    if button and not hooked[button] then
      hooked[button] = true
      button:HookScript("OnEnter", function(self) BE.Safe(showOnBanish, self) end)
    end
  end
end

local function read()
  local choice = service().GetCurrentChoice and service().GetCurrentChoice()
  if not choice or #choice == 0 then return end
  countChoice(choice)
  hookButtons()
  D.Refresh()
end

-- ---------------------------------------------------------------- page --

local COLUMNS = {
  { "Echo", key = "name", x = 8, width = 210, tip = "In the color of the best quality you were offered." },
  { "Offered", key = "count", right = 280, width = 60, tip = "How many cards were this echo, in any quality." },
  { "Once in", key = "often", right = 370, width = 80,
    tip = "In how many choices it came up once, on average. With few choices counted, that is mostly luck." },
  { "Qualities", key = "best", x = 390, width = 170, tip = "How many of those cards had which quality." },
  { "Your build", key = "standing", x = 570, width = 120,
    tip = "What the build of the page \"Echo Build\" makes of it. \"Upgradeable\" fits already, but can be offered in a "
      .. "better quality." },
  { "Banished", key = "banished", x = 700, width = 82, tip = "The quality you have banished in this run, or that it is on "
      .. "the list of \"Auto banish\"." },
}

local SHOWN = {
  { "all", "all echoes" }, { "out", "not in the build" }, { "build", "in the build" }, { "banished", "banished" },
}

-- One row for each echo that was offered or is banished.
local function collect(counter, state)
  local rows, byKey = {}, {}
  local function rowOf(id)
    local key = E.KeyOf(id)
    local row = byKey[key]
    if not row then
      local text, standing = standingOf(state and state.byKey[key])
      row = { key = key, id = id, count = 0, best = 0, stacks = {}, name = GetSpellInfo(id) or "Echo " .. id,
        text = state and text or "", standing = state and standing or 0 }
      byKey[key], rows[#rows + 1] = row, row
    end
    return row
  end
  for id, times in pairs(counter.seen) do
    local row, quality = rowOf(id), E.QualityOf(id)
    if quality >= row.best then row.id, row.best = id, quality end
    row.count, row.stacks[quality] = row.count + times, (row.stacks[quality] or 0) + times
  end
  for _, entry in pairs(listBanished()) do
    local row, names = rowOf(entry.id), {}
    for quality in pairs(entry.stacks) do names[#names + 1] = E.QualityName(quality) end
    row.gone, row.banished = concat(names, ", "), 1
  end
  return rows
end

local function isWanted(row, state)
  local show = settings().show
  if #terms > 0 and not BE.HasAll(lower(row.name), terms) then return false end
  if show == "banished" then return row.gone ~= nil end
  if show == "all" then return true end
  return state ~= nil and (row.standing == 0) == (show == "out")
end

local function sortRows(rows)
  -- the rarer an echo, the more choices it takes
  local key = sortBy == "often" and "count" or sortBy
  local downwards = down
  if sortBy == "often" then downwards = not down end
  sort(rows, function(a, b)
    local x, y = a[key] or 0, b[key] or 0
    if key == "name" then x, y = a.name, b.name end
    if x ~= y then
      if downwards then return x > y end
      return x < y
    end
    if a.count ~= b.count then return a.count > b.count end
    if a.name ~= b.name then return a.name < b.name end
    return a.key < b.key
  end)
end

-- "Best to banish: Swift Step (14x), ...": what came up most and is not in the build.
local function adviceOf(state)
  if not state then
    return "Paste a build for your class on the page \"Echo Build\", and this line names what is worth a banish."
  end
  local names = {}
  for i, entry in ipairs(uselessOf(state, BEST, listBanished())) do
    names[i] = format("%s (%dx)", E.NameOf(entry.id), entry.count)
  end
  if #names == 0 then return "No echo outside your build has come up twice yet." end
  return "Best to banish: " .. concat(names, ", ") .. ". They came up most for this class and are not in your build."
end

-- The same while "Auto banish" is on.
local function planOf(state)
  if not state then return "\"Auto banish\" needs a build for your class: paste one on the page \"Echo Build\"." end
  local listed, names = banList(state), {}
  if #listed == 0 then return "Auto banish: no echo outside your build has come up twice yet." end
  for i = 1, math.min(BEST, #listed) do names[i] = format("%s (%dx)", E.NameOf(listed[i].id), listed[i].count) end
  local more = #listed - #names
  return format("Auto banish: %s%s.%s", concat(names, ", "), more > 0 and " and " .. more .. " more" or "",
    BE.Match.RunsItself() and "" or " |cffff6060It waits for \"Auto\" on the bar of \"Match run\".|r")
end

local function banishesLeft()
  local run = ProjectEbonhold.PlayerRunService
  local left = run and run.GetCurrentData and (run.GetCurrentData() or {}).remainingBanishes
  return left and ", " .. BE.Count(left, "banish", "banishes") .. " left" or ""
end

-- The counter the button "Count" is set to, and its name for the line above the table.
local function counterShown()
  local span = settings().span
  if span == "class" then return together, "All characters of this class" end
  if span == "all" then return data.all, "All runs" end
  return data.now, "This run"
end

local function paint()
  if not page or not page:IsShown() then return end
  checkRun()
  page:Sync()                 -- the box is on the bar of "Match run" as well
  local counter, title = counterShown()
  local state, rows, most = compareRun(), {}, 1
  for _, row in ipairs(collect(counter, state)) do
    if isWanted(row, state) then rows[#rows + 1] = row end
    if row.count > most then most = row.count end
  end
  sortRows(rows)
  local items, listed = {}, {}
  if state and ban().on then
    for _, entry in ipairs(banList(state)) do listed[entry.key] = "|cffffd100on the list|r" end
  end
  for i, row in ipairs(rows) do
    items[i] = {
      cells = { E.NameOf(row.id), row.count, onceIn(counter, row.count), row.count > 0 and E.ListQualities(row.stacks) or "",
        row.text, row.gone or listed[row.key] or "" },
      share = row.count / most,
      tip = function(tip)
        tip:SetText(E.NameOf(row.id), 1, 1, 1)
        local effect = E.EffectOf(row.id)
        if effect then tip:AddLine(effect, 1, 0.82, 0, true) end
        tip:AddLine(" ")
        addLines(tip, row.key, state)
        if row.gone then tip:AddDoubleLine("Banished in this run", row.gone, 1, 0.82, 0, 1, 1, 1) end
      end,
    }
  end
  for i, head in ipairs(list.heads) do
    local active = COLUMNS[i].key == sortBy
    head.text:SetTextColor(1, active and 1 or 0.82, active and 1 or 0)
  end
  page.status:SetText(format("|cffffd100%s|r: %s with %s counted%s\n%s",
    title, BE.Count(counter.choices, "choice"), BE.Count(counter.cards, "new card"), banishesLeft(),
    ban().on and planOf(state) or adviceOf(state)))
  local show = settings().show
  local empty = counter.cards == 0 and "Nothing counted yet. From now on, every echo you are offered is counted here."
    or not state and (show == "out" or show == "build")
      and "There is no build for your class. Paste one on the page \"Echo Build\"."
    or "No echo fits."
  list:SetData(items, true, empty)
end

-- For Twink.lua.
local function lookShort()
  if not E.KnowsRun() then return { text = "Waiting for the server", more = "The server has not said yet which echoes you have." } end
  local state = compareRun()
  if not state then return { text = "Needs an echo build", more = planOf() } end
  local listed, names, step = banList(state), {}, BE.Match.Banishable()
  for i = 1, math.min(5, #listed) do names[i] = format("%s (%dx)", E.NameOf(listed[i].id), listed[i].count) end
  local item = { text = format("%d listed%s", #listed, banishesLeft()), label = "Show list", hint = "open the page with it",
    run = function() BE.OpenPage("draws") end,
    more = #names == 0 and "No echo outside your build has come up twice yet. The list fills up while you play, with any character "
      .. "of this class." or "Came up most for this class and not in your build: " .. concat(names, ", ") .. "." }
  if ban().on and not BE.Match.RunsItself() then
    item.more = item.more .. "\n\n|cffff6060It only banishes by itself while \"Auto\" of \"Match run\" runs.|r"
  end
  if step then
    item.text, item.more, item.now = "One of the cards is on it", step, true
    item.label, item.hint, item.run = "Banish", "banish it for this run", BE.Match.Banish
  end
  return item
end

BE.Twink.Add({ key = "bans", name = "Ban echoes", icon = "Interface\\Icons\\Spell_Shadow_Teleport", page = "draws",
  about = "Echoes that come up often and are not in your build, to keep them out of the draw for the rest of the run.",
  look = lookShort, auto = { get = D.BansItself, set = D.SetBansItself, tip = D.BAN_TEXT } })

-- For every change of the choice, the run or the build.
function D.Refresh()
  BE.Twink.Refresh("bans")
  if page and page:IsShown() then BE.Once("draws.page", 0.1, paint) end
end

local function onHead(number)
  local key = COLUMNS[number].key
  if sortBy == key then down = not down else sortBy, down = key, key ~= "name" and key ~= "often" end
  paint()
end

function D.BuildPage(parent, top)
  page = UI.Page(parent, top)
  local function choice(prefix, key, choices, tip, span)
    page:Put(UI.Choice(page, prefix, 0, choices, function() return settings()[key] end, function(value)
      settings()[key] = value
      paint()
    end, tip), span)
  end
  choice("Count: ", "span", { { "now", "this run" }, { "all", "all runs" },
    { "class", "all characters of this class", short = "all of this class" } },
    "The current run, all runs of this character since it is counted, or those of all your characters of this class. \"Auto "
      .. "banish\" and \"Best to banish\" always go by the class. What you had banished could not come up, so its number over all "
      .. "runs is too low.")
  choice("Show: ", "show", SHOWN, "\"Not in the build\" is what you can banish without a loss for your build.", 2)
  page:Put(UI.EditBox(page, 0, "Search an echo", function(text)
    terms = BE.ParseSearch(text)
    BE.Once("draws.page", 0.2, paint)
  end), 2)
  page:Put(UI.Check(page, "Auto banish", D.BansItself, D.SetBansItself, D.BAN_TEXT .. BE.Always.RISK))
  local sizes = {}
  for i, number in ipairs(TOPS) do sizes[i] = { number, "the top " .. number } end
  page:Put(UI.Choice(page, "List: ", 0, sizes, function() return ban().top end, function(value)
    ban().top = value
    paint()
    BE.Match.Refresh()
  end, "How many echoes \"Auto banish\" takes: those that came up most for all your characters of this class and are not in your "
    .. "build. A short list keeps the banishes for what comes up all the time. Each character has its own number."))
  page.status = page:Status(3)
  list = UI.Table(page, COLUMNS, page.y, onHead)
  page.y = page.y - HEAD
  page:Fill(list)
  page.Refresh = paint
  return page
end

BE.OnReady(function()
  local key = BE.me
  local chars = settings().chars
  chars[key] = chars[key] or { now = newCounter(), all = newCounter(), last = {} }
  data = chars[key]
  data.class = select(2, UnitClass("player"))
  addUp()
  -- with the next frame: by then the server's own UI has read the message, whoever of us got it first
  local function readSoon() BE.Once("draws.read", 0, read) end
  if not BE.OnServer("SEND_PLAYER_PERK_CHOICE", readSoon) then return end
  BE.OnServer("SEND_BANISH_REPLACEMENT_PERK", readSoon)
  BE.OnServer("SEND_PERK_BANISHED", D.Refresh)
  readSoon()
end)
