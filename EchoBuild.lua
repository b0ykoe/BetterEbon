-- BetterEbon - Echo Build: how far the current run is from a build, which of its echoes cannot be offered
-- yet, and the tomes that unlock them. EchoMatch.lua goes on from here and brings the run closer to it.
--
-- A build is pasted as the code of the Echo Journal ("EBH1:...") or as a link of the website's Echo
-- Builder; the server's own UI reads both. Most echoes are in the draw from the start. The others need a
-- Tome of Echo: an item certain enemies drop and players sell. Using it puts the echo into the draw.
-- Which tomes this character has learned and who drops them comes from the server's UI, too.
--
-- Every quality of an echo is an echo of its own to the server, tied to the others by its group. Here they
-- count as the same one: a common Swift Step does for a rare one, the difference is only noted.
--
-- The player can change single echoes of the build. The pasted code stays as it is, the changes are kept beside it, and
-- everything here and in the other files gets the build with the changes in it. EchoChange.lua is the list for that.
--
-- Echoes of the build can be marked as mandatory with a star, in any quality. The page, the info bar and "Match run" say
-- which of them the run has. "Match run" takes them first, and never gives one up to get it better.
--
-- The same page (E.BuildPage) sits in the /be window and beside the auction house. Search, prices and
-- that place belong to QuestSummary.lua.

local _, BE = ...
local UI, S, A = BE.UI, BE.Summary, BE.Affixes
local E = {}
BE.Echoes = E

local ipairs, pairs, type = ipairs, pairs, type
local lower, format, match, sort = string.lower, string.format, string.match, table.sort
local concat, min, max, band = table.concat, math.min, math.max, bit.band
local GetItemCount, GetItemInfo, GetSpellInfo = GetItemCount, GetItemInfo, GetSpellInfo

local TOME_OFFSET = 100000  -- a tome's item number is that of its echo plus this
local NAME_TRIES = 5        -- refreshes while the names of tomes are still on their way from the server
local QUALITIES = { [0] = "common", "uncommon", "rare", "epic", "legendary" }
E.QUALITIES = QUALITIES
local NO_BUILD = "|cffff6060This is neither a build code (EBH1:...) nor a link of the Echo Builder.|r"
local EMPTY = "Paste an echo build above: the in-game code or the link from the website's Echo Builder, "
  .. "or the code \"Export\" gives you in the Echo Journal."

local character, class      -- "name - realm", and its class: one of the two has the build, see owner()
local base                  -- the build as it was pasted, nil without one: { name, class, echoes = { { spellId, quality,
                            -- stacks, avoid } } }
local pasted = {}           -- spellId -> how many stacks of exactly this echo it wants
local changes = {}          -- spellId -> how many the player wants instead, 0 = none of it
local build                 -- the same as base with these changes in it
local starred = {}          -- spellId -> true: marked as mandatory
local musts = {}            -- the same by keyOf(): in whatever quality
local mustState             -- what the run has of them: { hits, total, list = { entries of compare() } }, nil without any
local seen = {}             -- [keyOf()] = whether the run had it when it was last looked at
local staying = false       -- true while a star was clicked: more rows above it must not move it away
local wanted = {}           -- lower case names of the tomes still to be learned
local database = {}         -- the server's list of every echo, by spellId
local unread                -- the empty list of this run's echoes the server's UI starts with

local function service() return ProjectEbonhold.PerkService or {} end

local function parse(text)
  local read = service().ImportEchoLoadout
  return read and read(text) or nil
end

-- Whether QuestSummary.lua should remember the price of an item with this lower case name.
function E.Wants(name) return wanted[name] end

-- An echo's quality counts from 0 = common, an item's from 0 = poor.
local function colored(name, quality)
  return (ITEM_QUALITY_COLORS[quality + 1] or ITEM_QUALITY_COLORS[1]).hex .. name .. "|r"
end

local function qualityOf(id, quality) return database[id] and database[id].quality or quality or 0 end
E.QualityOf = qualityOf

-- The name in the color of its quality.
function E.NameOf(id, quality) return colored(GetSpellInfo(id) or "Echo " .. id, qualityOf(id, quality)) end

-- -------------------------------------------------------------- change --

local function applyChanges()
  pasted, build, musts, seen = {}, nil, {}, {}
  if not base then return end
  for id in pairs(starred) do musts[database[id] and database[id].groupId or -id] = true end
  build = { name = base.name, class = base.class, echoes = {} }
  for _, part in ipairs(base.echoes) do
    local id = part.spellId
    if not part.avoid then pasted[id] = (pasted[id] or 0) + part.stacks end
    if not changes[id] then build.echoes[#build.echoes + 1] = part end
  end
  for id, stacks in pairs(changes) do
    if stacks > 0 then
      build.echoes[#build.echoes + 1] = { spellId = id, quality = qualityOf(id), stacks = stacks }
    end
  end
end

-- Under what the build and the changes in it are saved: all characters of a class share one, unless the player wants an own
-- one for this character.
local function owner() return BE.db.echoOwn[character] and character or "class:" .. class end

-- Gives another owner the build of this one, with the changes in it.
local function copyBuild(from, to)
  local code = BE.db.echoBuild[from]
  BE.db.echoBuild[to] = code
  for _, all in ipairs({ BE.db.echoChanges, BE.db.echoMust }) do
    local mine = code and all[from] and all[from][code]
    if mine then
      local copy = {}
      for id, value in pairs(mine) do copy[id] = value end
      all[to] = all[to] or {}
      all[to][code] = copy
    end
  end
end

-- What is kept beside a build, by its owner and its code; nil for nothing.
local function keep(all, code, value)
  all[owner()] = all[owner()] or {}
  all[owner()][code] = value and next(value) and value or nil
end

-- Reads the code that is saved, and what the player has changed in that build.
local function loadBuild()
  local code, saved, stars = BE.db.echoBuild[owner()], BE.db.echoChanges[owner()], BE.db.echoMust[owner()]
  base = type(code) == "string" and parse(code) or nil
  changes = base and saved and saved[code] or {}
  starred = base and stars and stars[code] or {}
  applyChanges()
end

-- The changes are kept by the code of the build: they are back when it is pasted again.
local function saveChanges(reset)
  keep(BE.db.echoChanges, BE.db.echoBuild[owner()], changes)
  applyChanges()
  BE.Match.Stop("You changed the build.")
  E.Refresh(reset)
end

-- How many stacks of exactly this echo the build wants, and how many it did when it was pasted.
function E.StacksWanted(id)
  local before = pasted[id] or 0
  return changes[id] or before, before
end

-- Every echo of the pasted build, and those the player has changed.
function E.ListWanted()
  local ids = {}
  for id in pairs(pasted) do ids[#ids + 1] = id end
  for id in pairs(changes) do
    if not pasted[id] then ids[#ids + 1] = id end
  end
  return ids
end

-- As many stacks of it as a run can have.
function E.MostOf(id) return max(database[id] and database[id].maxStack or 1, pasted[id] or 0) end

-- The build should want so many stacks more of exactly this echo, or less.
function E.ChangeStacks(id, more)
  if not base then return end
  local now, before = E.StacksWanted(id)
  local stacks = max(0, min(E.MostOf(id), now + more))
  if stacks == now then return end
  changes[id] = stacks ~= before and stacks or nil
  saveChanges()
end

-- Back to the build as it was pasted.
function E.UndoChanges()
  if not next(changes) then return end
  changes = {}
  saveChanges(true)
end

-- All stacks the build wants, all it did when it was pasted, and how many echoes the player has changed.
function E.CountWanted()
  local now, before, changed = 0, 0, 0
  for _, part in ipairs(build and build.echoes or {}) do
    if not part.avoid then now = now + part.stacks end
  end
  for _, stacks in pairs(pasted) do before = before + stacks end
  for _ in pairs(changes) do changed = changed + 1 end
  return now, before, changed
end

-- ------------------------------------------------------------- compare --

-- What all qualities of an echo have in common. An unknown echo stands for itself.
local function keyOf(id) return database[id] and database[id].groupId or -id end
E.KeyOf = keyOf

-- Whether the player has marked this echo as mandatory, in whatever quality.
function E.IsMust(id) return musts[keyOf(id)] == true end

-- inPlace: the rows of the page must not move under the mouse.
function E.ToggleMust(id, inPlace)
  if not base then return end
  local key, on = keyOf(id), not E.IsMust(id)
  for other in pairs(starred) do
    if keyOf(other) == key then starred[other] = nil end
  end
  if on then starred[id] = true end
  musts[key], seen[key] = on or nil, nil
  keep(BE.db.echoMust, BE.db.echoBuild[owner()], starred)
  staying = inPlace
  E.Refresh()
  staying = false
end

local groups                -- groupId -> the spellIds in it, put together on first use

local function membersOf(id)
  if not groups then
    groups = {}
    for other, entry in pairs(database) do
      local group = entry.groupId
      if group then
        groups[group] = groups[group] or {}
        groups[group][#groups[group] + 1] = other
      end
    end
  end
  return groups[keyOf(id)] or { id }
end

-- Calls fn(spellId, quality, stacks, permanent) for what the current run has.
local function eachInRun(fn)
  local svc = service()
  for _, echoes in pairs(svc.GetGrantedPerks and svc.GetGrantedPerks() or {}) do
    for _, echo in ipairs(echoes) do fn(echo.spellId, qualityOf(echo.spellId, echo.quality), echo.stack or 1, false) end
  end
  for _, echo in ipairs(svc.GetLockedPerks and svc.GetLockedPerks() or {}) do
    fn(echo.spellId, qualityOf(echo.spellId, echo.quality), echo.stack or 1, true)
  end
end

-- Whether the server has told which echoes this run has: about a second after the login, with a list of its own.
-- Until then it looks as if the run had none, and the build would seem to need all of them.
function E.KnowsRun()
  local svc = service()
  return not svc.GetGrantedPerks or svc.GetGrantedPerks() ~= unread
end

-- Stacks of exactly this echo in the current run.
function E.StacksOf(id)
  local stacks = 0
  eachInRun(function(other, _, count) if other == id then stacks = stacks + count end end)
  return stacks
end

-- What this run has of an echo in any quality: quality -> stacks.
function E.HeldOf(id)
  local held, key = {}, keyOf(id)
  eachInRun(function(other, quality, count)
    if keyOf(other) == key then held[quality] = (held[quality] or 0) + count end
  end)
  return held
end

-- One tome can stand for the echoes of several classes; the server's UI then marks the one it is numbered after.
local function isLearned(id, entry, learned) return learned[id] or learned[entry.requiredSpell - TOME_OFFSET] end

-- Why this echo cannot be offered: "gone", "class", "banished", "tome" or "off"; nil if it can.
local function obstacleOf(id, learned, banished)
  local entry, svc = database[id], service()
  if not entry or entry.disabled or (entry.classMask or 0) == 0 then return "gone" end
  if band(entry.classMask, A.MyClass()) == 0 then return "class" end
  if banished[id] then return "banished" end
  if not entry.isTome then return nil end
  if not isLearned(id, entry, learned) then return "tome" end
  return svc.IsTomeEchoDisabled and svc.IsTomeEchoDisabled(id) and "off" or nil
end

-- What that depends on beside the echo: the tomes that are learned, and what is banished in this run.
local function readLimits()
  local svc, banished = service(), {}
  for _, id in ipairs(svc.GetBanishedPerks and svc.GetBanishedPerks() or {}) do banished[id] = true end
  return svc.GetDiscoveredEchoes and svc.GetDiscoveredEchoes() or {}, banished
end

-- Whether the server has this echo for our class, no matter if its tome is learned.
function E.IsForClass(id)
  local obstacle = obstacleOf(id, {}, {})
  return obstacle ~= "gone" and obstacle ~= "class"
end

-- Which stacks of an echo fill the places the build has for it, and which are over; both by quality -> stacks. The
-- permanent ones keep their place, the best of the others get the rest: an Orb takes the lowest first.
local function splitStacks(echo)
  local kept, over, places = {}, {}, echo.want
  for quality = #QUALITIES, 0, -1 do
    kept[quality] = min(places, (echo.held[quality] or 0) - (echo.free[quality] or 0))
    places = places - kept[quality]
  end
  for quality = #QUALITIES, 0, -1 do
    local stays = min(places, echo.free[quality] or 0)
    places = places - stays
    kept[quality] = kept[quality] + stays
    over[quality] = (echo.held[quality] or 0) - kept[quality]
  end
  return kept, over
end

-- Sorts the stacks that are kept by the quality the build names: the same, a higher or a lower one.
local function compareQuality(echo, kept)
  local open, other = {}, {}
  local function add(side, quality, count)
    local stacks = echo.stacks[side]
    stacks[quality] = (stacks[quality] or 0) + count
    echo[side] = echo[side] + count
  end
  for quality = #QUALITIES, 0, -1 do
    local x, y = echo.asked[quality] or 0, kept[quality]
    local both = min(x, y)
    if both > 0 then add("same", quality, both) end
    for _ = 1, x - both do open[#open + 1] = quality end
    for _ = 1, y - both do other[#other + 1] = quality end
  end
  for i = 1, min(#open, #other) do add(other[i] < open[i] and "lower" or "higher", other[i], 1) end
end

-- The best quality in which the draws can bring an echo, or nil if they cannot bring it at all.
local function bestOffer(echo, avoided, learned, banished)
  local best
  for _, id in ipairs(membersOf(echo.id)) do
    if not avoided[id] and not obstacleOf(id, learned, banished) then best = max(best or 0, qualityOf(id)) end
  end
  return best
end

-- Finds the stacks that fit the build, but could be better still. A permanent one cannot be replaced.
local function findUpgradeable(echo, kept)
  for quality = 0, (echo.best or 0) - 1 do
    local free = kept[quality] - ((echo.held[quality] or 0) - (echo.free[quality] or 0))
    local count = min(free, (echo.stacks.same[quality] or 0) + (echo.stacks.higher[quality] or 0))
    if count > 0 then
      echo.stacks.upgradeable[quality], echo.upgradeable = count, echo.upgradeable + count
    end
  end
end

-- Build and run side by side. echoes: one entry for each echo of either, whatever its quality:
--   id, want, have, missing, extra   stacks
--   open                             it is missing, and the draws can still bring it
--   best                             the best quality in which they can, nil if they cannot
--   loose, weakest                   stacks an Orb can forget, and the one of the lowest quality: { id, quality }
--   free                             the same stacks by quality
--   asked, held, ids                 the qualities of both, and the spellId of each that is held
--   same, higher, lower              how many stacks have the quality of the build, a better or a worse one
--   stacks                           those three and "over", what is too many, by quality
--   rising                           the draws can bring something better for one of the lower ones
--   upgradeable                      how many of the same and higher ones the draws can bring better, also in stacks
--   must                             the player has marked it as mandatory
-- The sums of all echoes are in state; what is too many is overflow there if the build wants the echo, else wrong.
-- extra: as many of both as an Orb can forget. rising: as many of the lower ones as the draws can bring better.
-- musts, hits: how many echoes are mandatory, and of how many of these the run has all stacks.
local function compare()
  local learned, banished = readLimits()
  local avoided = {}
  local state = { echoes = {}, byKey = {}, avoided = avoided, want = 0, matched = 0, missing = 0, closed = 0,
    extra = 0, same = 0, higher = 0, lower = 0, rising = 0, upgradeable = 0, overflow = 0,
    wrong = 0, musts = 0, hits = 0 }
  local function echoOf(id)
    local key = keyOf(id)
    local echo = state.byKey[key]
    if not echo then
      echo = { id = id, want = 0, have = 0, loose = 0, asked = {}, held = {}, free = {}, ids = {},
        same = 0, higher = 0, lower = 0, upgradeable = 0,
        stacks = { same = {}, higher = {}, lower = {}, upgradeable = {} } }
      state.byKey[key], state.echoes[#state.echoes + 1] = echo, echo
    end
    return echo
  end
  for _, part in ipairs(build.echoes) do
    if part.avoid then
      avoided[part.spellId] = true
    else
      local echo, quality = echoOf(part.spellId), qualityOf(part.spellId, part.quality)
      echo.want, echo.asked[quality] = echo.want + part.stacks, (echo.asked[quality] or 0) + part.stacks
    end
  end
  eachInRun(function(id, quality, stacks, permanent)
    local echo = echoOf(id)
    echo.have, echo.held[quality] = echo.have + stacks, (echo.held[quality] or 0) + stacks
    echo.ids[quality] = id
    if permanent then return end
    echo.loose, echo.free[quality] = echo.loose + stacks, (echo.free[quality] or 0) + stacks
    if not echo.weakest or quality < echo.weakest.quality then echo.weakest = { id = id, quality = quality } end
  end)

  for _, echo in ipairs(state.echoes) do
    echo.missing, echo.extra = max(0, echo.want - echo.have), max(0, echo.have - echo.want)
    echo.must = echo.want > 0 and musts[keyOf(echo.id)] == true
    if echo.must then
      state.musts, state.hits = state.musts + 1, state.hits + (echo.missing == 0 and 1 or 0)
    end
    local kept, over = splitStacks(echo)
    echo.stacks.over = over
    compareQuality(echo, kept)
    echo.best = echo.want > 0 and bestOffer(echo, avoided, learned, banished) or nil
    echo.open = echo.missing > 0 and echo.best ~= nil
    findUpgradeable(echo, kept)
    state.upgradeable = state.upgradeable + echo.upgradeable
    state.want, state.matched = state.want + echo.want, state.matched + min(echo.want, echo.have)
    state.missing = state.missing + (echo.open and echo.missing or 0)
    state.closed = state.closed + (echo.open and 0 or echo.missing)
    state.extra = state.extra + min(echo.extra, echo.loose)
    state.same, state.higher, state.lower = state.same + echo.same, state.higher + echo.higher, state.lower + echo.lower
    echo.rising = echo.best ~= nil and E.Raises(echo, echo.best)
    if echo.rising then state.rising = state.rising + echo.lower end
    local surplus = echo.want > 0 and "overflow" or "wrong"
    state[surplus] = state[surplus] + echo.extra
  end
  return state, learned, banished
end
E.Compare = compare

-- "3 of 5 mandatory", green once the run has them all; "" without any.
function E.MustText(state)
  if state.musts == 0 then return "" end
  return format("|cff%s%d of %d mandatory|r", state.hits == state.musts and "40ff40" or "ffd100", state.hits, state.musts)
end

-- What the run has of the mandatory echoes, for the info bar: see mustState.
function E.Musts() return mustState end

-- Looks at them anew, and says in the chat when one of them has come.
local function checkMusts()
  mustState = nil
  if not (build and next(musts) and E.FitsClass() and E.KnowsRun()) then return end
  local state = compare()
  if state.musts == 0 then return end
  mustState = { hits = state.hits, total = state.musts, list = {} }
  for _, echo in ipairs(state.echoes) do
    if echo.must then
      mustState.list[#mustState.list + 1] = echo
      local key, hit = keyOf(echo.id), echo.missing == 0
      if hit and seen[key] == false then
        BE.Print(format("Mandatory echo: you have %s now. %s", E.NameOf(echo.id), state.hits == state.musts
          and "|cff40ff40That was the last one.|r" or format("%d of %d.", state.hits, state.musts)))
      end
      seen[key] = hit
    end
  end
end

function E.QualityName(quality) return colored(QUALITIES[quality] or "other", quality) end

-- Whether one more stack of this quality is an upgrade for an echo the build has enough of: returns the quality of
-- the stack that could go for it. The build has a place for so many stacks. The permanent ones keep theirs, the best
-- of the others get the rest; the lowest among those is the one to beat.
function E.UpgradeOf(echo, quality)
  local places = echo.want - (echo.have - echo.loose)
  if echo.want == 0 or echo.missing > 0 or places <= 0 then return nil end
  for held = #QUALITIES, 0, -1 do
    places = places - (echo.free[held] or 0)
    if places <= 0 then return held < quality and held or nil end
  end
end

-- Whether an echo the build is missing has a place for one more stack of this quality that the build does not want better.
function E.HasPlaceFor(echo, quality)
  for asked, count in pairs(echo.asked) do
    if asked <= quality and count > (echo.held[asked] or 0) then return true end
  end
  return false
end

-- Whether such an upgrade helps with what is of a lower quality than in the build, and is not only better than the build.
function E.Raises(echo, quality)
  for held in pairs(echo.stacks.lower) do
    if held < quality then return E.UpgradeOf(echo, quality) ~= nil end
  end
  return false
end

-- The specialization an echo belongs to, the way the server's UI reads it: "Fire", "Mage - Fire"; nil without one.
function E.SpecOf(id)
  for _, family in ipairs(database[id] and database[id].families or {}) do
    local spec = match(family, "^.+ %- (.+)$")
    if spec then return spec, family end
  end
end

-- How many stacks from a specialization, or from any without family, the build still misses, as far as the draws can
-- bring them. Second value: how many of these are of mandatory echoes.
function E.MissingOf(state, family)
  local count, must = 0, 0
  for _, echo in ipairs(state.echoes) do
    local _, own = E.SpecOf(echo.id)
    if echo.open and own and own == (family or own) then
      count, must = count + echo.missing, must + (echo.must and echo.missing or 0)
    end
  end
  return count, must
end

-- "8 same, 3 better, 5 missing, 2 overflow, 1 wrong": the run beside the build, in stacks. Missing is what the draws
-- can still bring.
function E.Numbers(state)
  local text = format("|cff40ff40%d same|r, |cff60c0ff%d better|r", state.same, state.higher)
  if state.lower > 0 then text = format("%s, |cffc0c0c0%d lower|r", text, state.lower) end
  return format("%s, |cffffd100%d missing|r, |cffff9040%d overflow|r, |cffff6060%d wrong|r", text, state.missing,
    state.overflow, state.wrong)
end

-- The line below those numbers: how many of the same and better ones could be better still, or "" without any.
function E.UpgradeLine(state)
  if state.upgradeable == 0 then return "" end
  return format("|cffc080ff%d upgradeable|r: they fit, but can be offered in a better quality\n", state.upgradeable)
end

-- "2x upgradeable: can be offered as rare", or nil.
function E.UpgradeNote(item)
  if item.upgradeable == 0 then return nil end
  return format("|cffc080ff%dx upgradeable|r: can be offered as %s", item.upgradeable, E.QualityName(item.best))
end

-- "1x lower, 2x higher quality than in the build", or nil without a difference.
function E.QualityNote(item)
  local parts = {}
  if item.lower > 0 then parts[1] = format("|cffff9040%dx lower|r", item.lower) end
  if item.higher > 0 then parts[#parts + 1] = format("|cff60c0ff%dx higher|r", item.higher) end
  return #parts > 0 and concat(parts, ", ") .. " quality than in the build" or nil
end

-- A build for this character's class: all others would throw the whole run away.
function E.FitsClass() return build ~= nil and A.ClassMask(build.class) == A.MyClass() end
function E.Title() return build and build.name or "" end

-- ------------------------------------------------------------- collect --

-- Who drops the tome of an echo, in the server's words; often kept with another quality of the echo.
local function sourceOf(id, entry)
  local byEcho, byGroup = ProjectEbonhold.PerkDropSources, ProjectEbonhold.PerkDropSourceByGroup
  return byEcho and byEcho[id] or byGroup and entry.groupId and byGroup[entry.groupId] or "the server names no source"
end

local function byQuality(a, b)
  if a.quality ~= b.quality then return a.quality > b.quality end
  return a.name < b.name
end

-- What is still missing first.
local function byHit(a, b)
  local hitA, hitB = a.echo.missing == 0, b.echo.missing == 0
  if hitA ~= hitB then return hitB end
  return byQuality(a, b)
end

-- echo: its entry of compare(). count: the right side of the row.
local function newItem(id, echo, note, count)
  local name, _, icon = GetSpellInfo(id)
  return { id = id, name = name or "Echo " .. id, icon = icon, quality = qualityOf(id), echo = echo,
    note = note, count = count }
end
E.NewItem = newItem

local OBSTACLES = {
  gone = "the server has taken it out",
  class = "only for other classes",
  banished = "you have banished it in this run",
  tome = "needs its Tome of Echo",
  off = "its tome is disabled in the Echo Journal",
}

-- Why an echo cannot be offered now, or nil if it can.
function E.ObstacleOf(id) return OBSTACLES[obstacleOf(id, readLimits()) or ""] end

-- "2 rare, 1 common"
local function listQualities(stacks)
  local parts = {}
  for quality = #QUALITIES, 0, -1 do
    if stacks[quality] then parts[#parts + 1] = stacks[quality] .. " " .. colored(QUALITIES[quality], quality) end
  end
  return #parts > 0 and concat(parts, ", ") or "none"
end
E.ListQualities = listQualities

-- Adds a row for each quality of these stacks.
local function addStacks(items, echo, side, note)
  for quality, count in pairs(echo.stacks[side]) do
    if count > 0 then
      local permanent = side == "over" and count > (echo.free[quality] or 0)
      items[#items + 1] = newItem(echo.ids[quality], echo,
        permanent and "permanent: only you can take it out, in the Echo Journal" or note, count .. "x")
    end
  end
end

-- Rows for the list, up to four lines that sum them up, whether names are still loading, and how many of the rows are for what
-- is mandatory.
local function collect()
  local state, learned, banished = compare()
  local locked, off, out = {}, {}, {}
  local same, better, weaker, upgradeable, missing, overflow, wrong, must = {}, {}, {}, {}, {}, {}, {}, {}
  local owned, priced, cost, loading = 0, 0, 0, false
  wanted = {}
  -- what cannot be offered, by the quality the build names: each has its own tome
  for _, part in ipairs(build.echoes) do
    local id = part.spellId
    local echo = not part.avoid and state.byKey[keyOf(id)]
    local obstacle = echo and echo.missing > 0 and not echo.open and obstacleOf(id, learned, banished)
    if obstacle == "tome" then
      local tome = database[id].requiredSpell
      local item = newItem(id, echo, sourceOf(id, database[id]))
      item.tome, item.tomeName = tome, BE.ItemName(tome)
      item.bags = GetItemCount(tome) or 0
      item.bank = (GetItemCount(tome, true) or 0) - item.bags
      item.count = item.bags > 0 and "|cff40ff40in your bags|r" or item.bank > 0 and "|cff40ff40in your bank|r"
        or "|cffff6060locked|r"
      locked[#locked + 1] = item
      if item.tomeName then wanted[lower(item.tomeName)] = true else loading = true end
      local price = S.PriceOf(item.tomeName)
      if item.bags + item.bank > 0 then
        owned = owned + 1
      elseif price and price[1] > 0 then
        priced, cost = priced + 1, cost + price[1]
      end
    elseif obstacle == "off" then
      off[#off + 1] = newItem(id, echo, "the tome is learned, but disabled", "|cffffd100disabled|r")
    elseif obstacle then
      out[#out + 1] = newItem(id, echo, OBSTACLES[obstacle])
    end
  end
  for _, echo in ipairs(state.echoes) do
    if echo.must then
      local obstacle = echo.missing > 0 and not echo.open and obstacleOf(echo.id, learned, banished)
      must[#must + 1] = newItem(echo.id, echo, format("the build wants %d, you have %d%s", echo.want, echo.have,
        obstacle and ", " .. OBSTACLES[obstacle] or ""), echo.missing == 0 and "|cff40ff40hit|r"
        or echo.have > 0 and format("|cffffd100%d of %d|r", echo.have, echo.want) or "|cffff6060missing|r")
      must[#must].pinned = true
    end
    if echo.want == 0 then
      addStacks(wrong, echo, "over", "not in the build")
    else
      local amount = format("the build wants %d, you have %d", echo.want, echo.have)
      local asked = "in the build: " .. listQualities(echo.asked)
      addStacks(same, echo, "same", amount)
      addStacks(better, echo, "higher", asked)
      addStacks(weaker, echo, "lower", asked)
      if echo.upgradeable > 0 then
        addStacks(upgradeable, echo, "upgradeable", format("can be offered as %s, %s", E.QualityName(echo.best), asked))
      end
      addStacks(overflow, echo, "over", amount)
      if echo.missing > 0 and echo.open then
        missing[#missing + 1] = newItem(echo.id, echo, amount, echo.missing .. "x")
      end
    end
  end

  local rows = {}
  local function section(title, note, items, stacks, order)
    if #items == 0 then return end
    sort(items, order or byQuality)
    rows[#rows + 1] = { header = stacks and format("%s (%d)", title, stacks) or title, note = note }
    for _, item in ipairs(items) do rows[#rows + 1] = item end
  end
  section(format("Mandatory: %d of %d hit", state.hits, state.musts), "what you have marked with a star, listed below as well",
    must, nil, byHit)
  local top = #rows
  section("Still locked", "never offered before you use the tome", locked)
  section("Switched off", "enable them in the Echo Journal, at level 1", off)
  section("Not offered", "and no tome changes that", out)
  section("Same as in the build", "the quality fits, too", same, state.same)
  section("Better than in the build", "of a higher quality", better, state.higher)
  section("Lower than in the build", "they count, but a better one is an upgrade", weaker, state.lower)
  section("Upgradeable", "counted above, but can be offered better", upgradeable, state.upgradeable)
  section("Missing", "in the draw, but not in this run yet", missing, state.missing)
  section("Overflow", "in the build, but more than it wants", overflow, state.overflow)
  section("Wrong", "not in the build, \"Match run\" forgets them first", wrong, state.wrong)

  local summary = format("|cffffd100%s|r: %d of %d in this run", build.name, state.matched, state.want)
  if not E.FitsClass() then
    summary = format("%s, |cffff6060made for: %s|r", summary, LOCALIZED_CLASS_NAMES_MALE[build.class] or build.class)
  elseif state.closed > 0 then
    summary = format("%s, %d cannot be offered", summary, state.closed)
  end
  summary = summary .. "\n" .. E.Numbers(state) .. "\n" .. E.UpgradeLine(state)
  if #locked == 0 then
    summary = summary .. "|cff40ff40You have learned every tome it needs.|r"
  else
    summary = format("%s|cffff6060%s to learn|r", summary, BE.Count(#locked, "tome"))
    if owned > 0 then summary = format("%s, |cff40ff40you own %d|r", summary, owned) end
    if priced > 0 then
      summary = format("%s, %d for sale: about %s", summary, priced, S.Coins(cost))
    elseif #locked > owned then
      summary = summary .. ". Click one to search it."
    end
  end
  return rows, summary, loading, top
end

-- ---------------------------------------------------------------- page --

-- What the echo does, as the server's UI tells it; nil while the client does not know.
local function effectOf(id)
  local read = type(utils) == "table" and utils.GetSpellDescription
  local text = read and read(id, 4000, 1) or ""
  local none = "Click for details"
  if text == "" or text == none or text == ProjectEbonhold.L[none] then return nil end
  return text
end
E.EffectOf = effectOf

local function showTip(self)
  local item = self.item
  if not item or item.header then return end
  GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
  GameTooltip:SetText(colored(item.name, item.quality), 1, 1, 1)
  local effect = effectOf(item.id)
  if effect then GameTooltip:AddLine(effect, 1, 0.82, 0, true) end
  GameTooltip:AddLine(" ")
  GameTooltip:AddDoubleLine("In the build", listQualities(item.echo.asked), 1, 0.82, 0, 1, 1, 1)
  GameTooltip:AddDoubleLine("In this run", listQualities(item.echo.held), 1, 0.82, 0, 1, 1, 1)
  for _, id in ipairs(membersOf(item.id)) do
    if changes[id] then
      GameTooltip:AddDoubleLine("Changed by you", format("%d %s, pasted: %d", changes[id], E.QualityName(qualityOf(id)),
        pasted[id] or 0), 1, 0.82, 0, 1, 1, 1)
    end
  end
  if item.tome then
    local price = S.PriceText(S.PriceOf(item.tomeName))
    GameTooltip:AddLine(item.tomeName or "Tome of Echo", 1, 0.82, 0)
    GameTooltip:AddLine(item.note, 1, 1, 1, true)
    if item.bags > 0 then
      GameTooltip:AddLine("It is in your bags: use it to learn it.", 0.25, 1, 0.25)
    elseif item.bank > 0 then
      GameTooltip:AddLine("It is in your bank.", 0.25, 1, 0.25)
    end
    GameTooltip:AddDoubleLine("Auction house", price ~= "" and price or "not searched yet", 1, 1, 1, 0.7, 0.7, 0.7)
    UI.Hint("Click: search the auction house")
  else
    GameTooltip:AddLine(item.note, 0.7, 0.7, 0.7, true)
  end
  if E.FitsClass() then UI.Hint("Right click: change it in the build") end
  GameTooltip:Show()
end

-- The star that marks the echo of a row as mandatory, here and in EchoChange.lua.
function E.AddStar(row)
  UI.RowStar(row, function(item) E.ToggleMust(item.id, not item.pinned) end, "Mandatory",
    "An echo your build must have, in any quality. The top of this list, the info bar and the Twink helper say which of them "
      .. "this run has, and the chat tells you when one has come. \"Match run\" takes them first and never gives one up to get "
      .. "it better.", "Click: not mandatory any more", "Click: mark it as mandatory")
end

-- change(item): a right click.
local function createRow(row, change)
  UI.ItemRow(row)
  E.AddStar(row)
  row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  row:SetScript("OnClick", function(self, button)
    local item = self.item
    if not item or item.header then return end
    if button == "RightButton" then return change(item) end
    if not item.tome then return end
    if IsModifiedClick("CHATLINK") then
      local _, link = GetItemInfo(item.tome)
      if link and ChatEdit_InsertLink(link) then return end
    end
    PlaySound("igMainMenuOptionCheckBoxOn")
    S.Search(item.tomeName or "Tome of Echo: " .. item.name, "echoes")
  end)
  row:SetScript("OnEnter", showTip)
  row:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

local function updateRow(row, item)
  row:SetStar(nil)
  if UI.FillItemRow(row, item) then return end
  if item.echo.want > 0 then row:SetStar(E.IsMust(item.id)) end
  row.icon:SetTexture(item.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
  row.name:SetText(colored(item.name, item.quality) .. (item.tome and item.echo.want > 1 and " x" .. item.echo.want or ""))
  row.price:SetText(item.tome and S.PriceText(S.PriceOf(item.tomeName)) or "")
  row.count:SetText(item.count or "")
end

local views = {}

-- Brings every page that is on screen up to date; reset = back to the top of the list.
function E.Refresh(reset)
  checkMusts()
  for i = 1, #views do views[i](reset) end
  BE.Match.Refresh()
  BE.Marks.Refresh()
  BE.Draws.Refresh()
end

-- code: one that parse() can read, or nil for no build.
local function setBuild(code)
  BE.db.echoBuild[owner()] = code
  loadBuild()
  BE.Match.Stop("You changed the build.")
  E.Refresh(true)
end

-- code: the build that was there when it was asked about.
StaticPopupDialogs["BETTEREBON_ECHOES_CLEAR"] = {
  text = "Forget the echo build for %s?\n\nThe echoes you have stay.",
  button1 = YES, button2 = NO,
  OnAccept = function(_, code)
    if BE.db.echoBuild[owner()] == code then setBuild(nil) end
  end,
  timeout = 0, whileDead = 1, hideOnEscape = 1,
}

-- The one the player turns to begins with a copy, if it has no build yet; both are kept.
local function setOwn(on)
  local before = owner()
  BE.db.echoOwn[character] = on
  if owner() == before then return end
  if not BE.db.echoBuild[owner()] then copyBuild(before, owner()) end
  loadBuild()
  BE.Match.Stop("You changed the build.")
  E.Refresh(true)
end

local function classPlural()
  local name = UnitClass("player")
  return "all " .. name .. "s"
end

-- ------------------------------------------------------ export and import --

local function echoes(n) return BE.Count(n, "echo", "echoes") end

-- What another character of this class has: the same text as write() makes for this one.
local function writeOf(who)
  local whose = BE.db.echoOwn[who] and who or "class:" .. class
  local code = BE.db.echoBuild[whose]
  if type(code) ~= "string" then return nil, "no build." end
  local pieces, saved = { BE.Share.Escape(code) }, BE.db.echoChanges[whose]
  for id, stacks in pairs(saved and saved[code] or {}) do pieces[#pieces + 1] = id .. "," .. stacks end
  local stars = BE.db.echoMust[whose]
  for id in pairs(stars and stars[code] or {}) do pieces[#pieces + 1] = "m" .. id end
  return concat(pieces, ";")
end

local function count(list)
  local n = 0
  for _ in pairs(list) do n = n + 1 end
  return n
end

-- For ShareBuild.lua: "code;spellId,stacks;...;mSpellId;...", the code as it was pasted, what the player has changed, and what
-- is mandatory.
local function write(who)
  if who then return writeOf(who) end
  if not build then return nil, "no build." end
  if not E.FitsClass() then return nil, "the build is not for your class." end
  local pieces = { BE.Share.Escape(BE.db.echoBuild[owner()]) }
  for id, stacks in pairs(changes) do pieces[#pieces + 1] = id .. "," .. stacks end
  for id in pairs(starred) do pieces[#pieces + 1] = "m" .. id end
  return concat(pieces, ";"), format("%s, %s%s", E.Title(), echoes((E.CountWanted())),
    next(starred) and format(", %d mandatory", count(starred)) or "")
end

local function read(piece)
  local code, rest = piece:match("^([^;]*)(.*)$")
  code = BE.Share.Unescape(code)
  local pastedBuild = code ~= "" and parse(code)
  if not pastedBuild then return nil, "This part cannot be read." end
  if A.ClassMask(pastedBuild.class) ~= A.MyClass() then return nil, BE.Share.OtherClass(pastedBuild.class or "?") end
  local all, data = 0, { code = code, changes = {}, musts = {} }
  for _, part in ipairs(pastedBuild.echoes) do
    if not part.avoid then all = all + part.stacks end
  end
  for id, stacks in rest:gmatch(";(%d+),(%d+)") do
    id, stacks = tonumber(id), tonumber(stacks)
    if database[id] then data.changes[id] = min(stacks, max(database[id].maxStack or 1, 1)) end
  end
  for id in rest:gmatch(";m(%d+)") do
    id = tonumber(id)
    if database[id] then data.musts[id] = true end
  end
  data.text = format("%s, %s%s%s", BE.Share.Plain(pastedBuild.name or ""), echoes(all),
    next(data.changes) and " and a few changes" or "", next(data.musts) and format(", %d mandatory", count(data.musts)) or "")
  local whose = BE.db.echoOwn[character] and "this character" or classPlural()
  if build and BE.db.echoBuild[owner()] == code then
    data.effect = format("%s have this build already. Its changes and stars become the same.", whose:gsub("^%l", string.upper))
    if BE.db.echoOwn[character] then data.effect = data.effect:gsub(" have ", " has ", 1) end
  else
    data.effect = format("Becomes the echo build of %s%s.", whose, build and ", instead of the one you have" or "")
  end
  return data
end

BE.Share.Add({ key = "echoes", name = "Echoes", icon = "Interface\\Icons\\INV_Misc_Rune_01", write = write, read = read,
  tip = "Your echo build, with what you have changed in it and what is mandatory.",
  take = function(data)
    keep(BE.db.echoChanges, data.code, data.changes)
    keep(BE.db.echoMust, data.code, data.musts)
    setBuild(data.code)
  end })

-- ----------------------------------------------------------------- page --

function E.BuildPage(parent, top)
  local page = UI.Page(parent, top, parent.inner < 400 and 3 or nil)      -- beside the auction house there is less room
  local timer = "echoes." .. parent:GetName()
  local tries, failed = 0, false
  local changing, searched = false, ""       -- whether the list to change the build is open, and what is searched in it
  local pinned = 0                           -- how many rows at the top are for what is mandatory

  local function refreshShown(reset)
    if page:IsVisible() then page:Refresh(reset) end
  end
  views[#views + 1] = refreshShown

  local box
  -- its text is a build, or what is searched while the build is being changed
  box = UI.PasteBox(page, "Paste a build code or link", timer .. ".code", function(text)
    if text ~= "" and parse(text) then       -- also while the box is there to search
      tries, failed, changing = 0, false, false
      box:SetText("")
      box:ClearFocus()
      return setBuild(text)
    end
    if changing then
      if text == searched then return end
      searched = text
      return refreshShown(true)
    end
    failed = text ~= ""
    refreshShown()
  end)
  -- name: the echo to begin with.
  local function setChanging(value, name)
    changing, searched, failed = value, name or "", false
    box:SetText(searched)
    box:ClearFocus()
    refreshShown(true)
  end
  local function changeOne(item)
    if not E.FitsClass() then return end
    PlaySound("igMainMenuOptionCheckBoxOn")
    GameTooltip:Hide()
    setChanging(true, item.name)
  end
  page:Put(box, page.columns > 3 and page.columns - 3 or 3)
  local change = page:Put(UI.Button(page, "", 0, function() setChanging(not changing) end))
  local match = page:Put(UI.Button(page, "Match run", 0, function() BE.Match.Open() end))
  local clear = page:Put(UI.Button(page, "", 0, function()
    if changing then return BE.EchoChange.AskToUndo() end
    StaticPopup_Show("BETTEREBON_ECHOES_CLEAR", BE.db.echoOwn[character] and "this character" or classPlural(), nil,
      BE.db.echoBuild[owner()])
  end))
  UI.Tip(match, "Match run", "Turns echoes the build does not want into new choices, one Orb of Lost Memories "
    .. "and one click each. The buttons above the cards of a choice take what the build needs, or redraw it. "
    .. "Every step is shown before you click. \"Auto\" on its bar does them by itself, as far as you allow.",
    "Click: show or hide its window")
  local shared = page:Put(UI.Choice(page, "For: ", 0, { { false, classPlural() }, { true, "this character" } },
    function() return BE.db.echoOwn[character] or false end, setOwn,
    "Whose build this is. One for the class is there on all of its characters on this account, with your changes in it, and "
    .. "new ones have it at once. One for this character is only its own. You can go back and forth, both are kept."))
  local status = page:Status(4)
  local list = page:Fill(UI.List(page, 34, function(row) createRow(row, changeOne) end, updateRow))
  local choices = page:Fill(BE.EchoChange.NewList(page))         -- in the same place, while the build is being changed

  local function paintButtons()
    local _, _, changed = E.CountWanted()
    shared:Sync()
    change:SetLabel(changing and "Done" or changed > 0 and format("Change build (%d)", changed) or "Change build")
    change:SetSelected(changing)
    change:SetActive(E.FitsClass())
    match:SetActive(E.FitsClass())
    clear:SetLabel(changing and "Undo changes" or "Clear build")
    if changing then
      UI.Tip(change, "Done", "Back to the list that compares your run with the build. What you have changed is saved already.",
        "Click: back to the run")
      clear:SetActive(changed > 0)
      UI.Tip(clear, "Undo changes", "Goes back to the build as you pasted it.", "Click: undo them, it asks before")
      box.hint:SetText("Search an echo")
    else
      UI.Tip(change, "Change build", "Adds single echoes to the build, or takes some out. The build you pasted is kept, so you "
        .. "can undo it. \"Match run\", the marks and all numbers go by the changed build.", "Click: show the list for it")
      clear:SetActive(build ~= nil)
      UI.Tip(clear, "Clear build", format("Forgets the build for %s. What you have changed in it is back when you paste the same "
        .. "code again.", BE.db.echoOwn[character] and "this character" or classPlural()), "Click: forget it, it asks before")
      box.hint:SetText(build and "Build saved, paste another one" or "Paste a build code or link")
    end
  end

  function page:Refresh(reset)
    if changing and not E.FitsClass() then       -- cleared on the other page
      changing = false
      box:SetText("")
    end
    paintButtons()
    UI.Show(choices, changing)
    UI.Show(list, not changing)
    if changing then
      -- the rows stay where they are while the player clicks on them
      if reset then choices:Search(searched) else choices:Refresh() end
      return status:SetText(BE.EchoChange.Status())
    end
    local rows, summary, loading, top = {}, "", false, 0
    if build then rows, summary, loading, top = collect() end
    if staying then list.offset = max(0, list.offset + top - pinned) end
    pinned = top
    list:SetData(rows, not reset, EMPTY)
    status:SetText(failed and NO_BUILD or summary)
    if loading and tries < NAME_TRIES then
      tries = tries + 1
      BE.After(timer .. ".names", 1, refreshShown)
    end
  end

  local function onBags() BE.Once(timer, 0.3, refreshShown) end
  local open = false
  page:SetScript("OnShow", function(self)
    if open then return end
    open, tries = true, 0
    BE.On("BAG_UPDATE", onBags)
    self:Refresh(changing)          -- the build may be another one by now
  end)
  page:SetScript("OnHide", function()
    if not open then return end
    open = false
    BE.Off("BAG_UPDATE", onBags)
    BE.Cancel(timer)
    BE.Cancel(timer .. ".names")
    BE.Cancel(timer .. ".code")
  end)
  return page
end

BE.OnReady(function()
  database = ProjectEbonhold.PerkDatabase or {}
  character = BE.me
  class = select(2, UnitClass("player"))
  local builds, forClass = BE.db.echoBuild, "class:" .. class
  if BE.db.echoOwn[character] == nil then
    -- Builds were for one character each before. The first of a class gives it to the others; one that has another build
    -- than its class keeps it.
    local mine = builds[character]
    if mine and not builds[forClass] then copyBuild(character, forClass) end
    BE.db.echoOwn[character] = mine ~= nil and builds[forClass] ~= mine
  end
  loadBuild()
  if builds[owner()] and not base then
    BE.Print("The saved echo build cannot be read. Paste it again: /be echoes")
  end
  local svc = service()
  unread = svc.GetGrantedPerks and svc.GetGrantedPerks()
  if unread and next(unread) then unread = nil end
  -- the server's UI calls this when a tome is learned, enabled or disabled and when an echo is taken
  local journal = ProjectEbonhold.EchoJournal
  if type(journal) == "table" and type(journal.OnDataChanged) == "function" then
    hooksecurefunc(journal, "OnDataChanged", function() BE.Once("echoes.data", 0.1, E.Refresh) end)
  end
  -- but not when the first list after the login is empty
  local run, known = ProjectEbonhold.PlayerRunUI, false
  if type(run) == "table" and type(run.UpdateGrantedPerks) == "function" then
    hooksecurefunc(run, "UpdateGrantedPerks", function()
      if known or not E.KnowsRun() then return end
      known = true
      BE.Once("echoes.data", 0.1, E.Refresh)
    end)
  end
end)
