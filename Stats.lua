-- BetterEbon - Statistics: records what every character earns, how long that takes, and where. StatsPage.lua shows it.
--
-- Everything is counted when it happens, from events and from the messages of the server to its own UI; nothing polls.
-- Each gain goes into several counters at once: those of the character, the day, the hour, the session, the run, and
-- of the dungeon or portal the character is in. So every view only has to read, and nothing is estimated later.
--
-- Counters, all in one flat table (missing = 0):
--   t   seconds played            afk seconds away, not in t     co  seconds in combat
--   m   Soul Ash multiplier x seconds it was known (mt); the average is m / mt
--   xp  experience                l   levels
--   a   Soul Ashes of the run     as  of them paid in the run    s, ss  the same for Soul Shards           o  Orbs
--   ab  Soul Ashes taken from the run to the account             ax  what the contract bonus added to them there
--   at  Soul Ashes spent in the skill tree                       sb, sx, st  the same for Soul Shards
--   g   gold looted and rewarded  gv  sold to merchants          au  sold at the auction house (all in copper)
--   om  spent at merchants        oa  spent at the auction house oo  spent on anything else
--   k   kills of the group        kb  killing blows of our own   b   bosses               d  deaths
--   dn  dungeons cleared          rd  raids cleared              bg  battlegrounds        p  portals won
--   c   board contracts           h   Spirit Healer contracts    q   quests               ac achievements
--   sk  skill ups                 re  reputation                 cr  items crafted
--   i   items looted              i2 to i5 of them uncommon to legendary                  v  what merchants pay for them
--   n   how often (only of a kind of activity)                   w   seconds on the way to a portal (only of those)
--
-- char.week[0 to 167] has the same counters for every hour of the week, from Monday 0:00 on.
--
-- A bucket is { c = counters, kind = { [kind] = counters }, tier = { [Torment, 0 = none] = counters } }. Those of the
-- character, a day and the session may have trade = { [item name] = counters }, too, see AuctionLog.lua.

local _, BE = ...
local S = {}
BE.Stats = S

local ipairs, pairs, tonumber, type = ipairs, pairs, tonumber, type
local GetTime, time, date, strsplit = GetTime, time, date, strsplit
local match, gmatch, gsub, format = string.match, string.gmatch, string.gsub, string.format
local floor, min, max, abs = math.floor, math.min, math.max, math.abs
local tremove = table.remove
local UnitXP, UnitXPMax, UnitLevel, GetMoney = UnitXP, UnitXPMax, UnitLevel, GetMoney

local MAX_LEVEL = 80
local KEEP_HOURS, KEEP_DAYS = 72, 120
local KEEP_LOG, KEEP_RUNS, KEEP_SESSIONS, KEEP_DROPS = 500, 100, 100, 100
local RETURN = 600          -- seconds outside after which a dungeon that was not cleared is over
local PAUSE = 600           -- seconds offline that still belong to the same session
local SHORT = 60            -- a visit shorter than this and without a kill is not worth an entry
local DRAINED = 902052      -- the debuff "Drained by the Rift" that comes with the fight at a Demonic Portal
local DRAINED_FOR = 900     -- seconds it lasts, and the longest way to a portal that counts
local PORTAL = 240          -- seconds from its first sign on: the fight is 45, then the server lets us stay for 180
local FIGHT = 50            -- seconds before that sign that are looked at, should it only come after the fight
local OPENED = 100          -- the same if we have seen the player open the portal
local ENOUGH = 3            -- kills that make a fight
local AWAY = 100            -- yards: whoever is that far away has left the fight
local CACHE = "Champion's Cache"    -- the chest for everyone who has survived
local LINGER = 15           -- seconds after its loot until the portal is over
local LOOKING = 60          -- the longest a loot window holds that up
local TOGETHER = 3          -- seconds in which the messages about one offering arrive
local PRESTIGE = 10         -- the same for a Prestige

local PLACES = { party = "dungeon", raid = "raid", pvp = "pvp", arena = "pvp" }

S.KINDS = {
  world = "Open world", town = "Towns and inns", dungeon = "Dungeons", raid = "Raids", pvp = "Battlegrounds",
  portal = "Demonic Portals", board = "Hero's Call Board", healer = "Spirit Healer",
}

local db, char              -- BE.db.stats, and what it has of this character
local targets = {}          -- the counters every gain goes into right now
local kind = "world"        -- what the character is doing: "world" | "town" | "dungeon" | "raid" | "pvp" | "portal"
local tier = 0              -- the Torment that counts here
local weekHour              -- the hour of the week
local hour, hourEnds, day   -- hours since 1970, the time() at which this one is over, and the day as 20261231
local act                   -- the dungeon, raid, battleground or portal the character is in: an entry of the log
local portal                -- the last portal until its cache has been opened; act as long as the player is there
local portalAt              -- GetTime() of its first sign
local openedAt              -- GetTime() at which the player has last opened a portal
local begun = false         -- what came before that first sign has been looked at
local here                  -- where the portal is: { x, y } in yards
local casting               -- the spell that is opening the cache right now
local way = 0               -- seconds in the open world since the last one of these
local recent = {}           -- gains in the open world of the last seconds: { at, key, amount }
local located = false       -- the first loading screen is over
local settledAt = 0         -- GetTime() up to which the time is counted
local afk, fighting, multiplier = false, false, nil
local level, xp, xpMax = 1, 0, 0
local money, ashes, shards, orbs
local privateUntil = 0      -- gold that moves before this is only moved, not earned or spent
local sales = {}            -- [copper] = the auctions in the mail that bring that, once they are taken: { name, buyout }
local trader                -- see S.OnTrade
local handedIn              -- the title of the quest that is being turned in
local states, done = {}, {} -- of the contracts: [key] = state, and how often it was turned in

-- ------------------------------------------------------------- numbers --

local UNITS = { { 1e12, "T" }, { 1e9, "B" }, { 1e6, "M" }, { 1e3, "k" } }

function S.Short(n)
  local sign = n < 0 and "-" or ""
  n = abs(n)
  for _, unit in ipairs(UNITS) do
    if n >= unit[1] then
      n = n / unit[1]
      return sign .. (gsub(format(n >= 100 and "%.0f" or "%.1f", n), "%.0$", "")) .. unit[2]
    end
  end
  return sign .. (gsub(format(n < 10 and "%.1f" or "%.0f", n), "%.0$", ""))
end

function S.Time(seconds)
  seconds = floor(seconds + 0.5)
  if seconds >= 3600 then return format("%d h %02d min", floor(seconds / 3600), floor(seconds % 3600 / 60)) end
  return format("%d:%02d", floor(seconds / 60), seconds % 60)
end

function S.Money(copper)
  local sign = copper < 0 and "-" or ""
  copper = abs(copper)
  local gold = floor(copper / 10000)
  if gold >= 1000 then return sign .. S.Short(gold) .. "g" end
  local silver, rest = floor(copper % 10000 / 100), floor(copper % 100)
  if gold >= 1 then return format(silver > 0 and "%s%dg %ds" or "%s%dg", sign, gold, silver) end
  if silver >= 1 then return format(rest > 0 and "%s%ds %dc" or "%s%ds", sign, silver, rest) end
  return format("%s%dc", sign, rest)
end

-- "in", "out" and "net" are gold, "bank" and "shardbank" what has reached the account; every other key is a counter.
function S.Value(c, key)
  if key == "bank" then return (c.ab or 0) + (c.ax or 0) end
  if key == "shardbank" then return (c.sb or 0) + (c.sx or 0) end
  if key == "in" then return (c.g or 0) + (c.gv or 0) + (c.au or 0) end
  if key == "out" then return (c.om or 0) + (c.oa or 0) + (c.oo or 0) end
  if key == "net" then return S.Value(c, "in") - S.Value(c, "out") end
  return c[key] or 0
end

-- The seconds a gain took; the way to a portal is part of it.
function S.Span(c) return (c.t or 0) + (c.w or 0) end

function S.TierName(number) return number > 0 and "Torment " .. number or "No Torment" end

-- The first second of the day, `ago` days before today.
function S.Midnight(ago)
  local now = date("*t")
  local noon = time({ year = now.year, month = now.month, day = now.day, hour = 12 })
  local before = date("*t", noon - (ago or 0) * 86400)
  return time({ year = before.year, month = before.month, day = before.day, hour = 0 })
end

local function weekHourOf(at) return (tonumber(date("%w", at)) + 6) % 7 * 24 + tonumber(date("%H", at)) end

local function dayOf(at) return tonumber(date("%Y%m%d", at)) end
S.DayOf = dayOf

local function rest() return IsResting() and "town" or "world" end

-- ------------------------------------------------------------ counting --

local function bucket() return { c = {}, kind = {}, tier = {} } end

local function child(list, key)
  local found = list[key]
  if not found then
    found = {}
    list[key] = found
  end
  return found
end

local function today()
  if not char.days[day] then char.days[day] = bucket() end
  return char.days[day]
end

local function thisHour()
  if not char.hours[hour] then char.hours[hour] = { c = {}, kind = {} } end
  return char.hours[hour]
end

local function retarget()
  targets = {}
  local function put(c) targets[#targets + 1] = c end
  for _, b in ipairs({ char.total, today(), char.session }) do
    put(b.c)
    put(child(b.kind, kind))
    put(child(b.tier, tier))
  end
  local h = thisHour()
  put(h.c)
  put(child(h.kind, kind))
  put(char.run.c)
  put(child(char.week, weekHour))
  if act then put(act.c) end
end

local function put(key, amount, into)
  into = into or targets
  for i = 1, #into do
    local c = into[i]
    c[key] = (c[key] or 0) + amount
  end
end

local function prune(list, keep)
  while #list > keep do tremove(list, 1) end
end

-- ------------------------------------------------------------- records --

local BEST = { "a", "s", "xp", "in", "k" }

local function best(key, value, what)
  local old = char.best[key]
  if value > 0 and (not old or value > old.v) then char.best[key] = { v = value, at = time(), what = what } end
end

local function judge()
  for _, key in ipairs(BEST) do
    best("hour." .. key, S.Value(thisHour().c, key))
    best("day." .. key, S.Value(today().c, key))
  end
  best("session", S.Value(char.session.c, "t"))
end

-- ---------------------------------------------------------------- time --

-- From now on the gains belong to this hour and its day. Forgets what has become too old.
local function openHour(number)
  hour, hourEnds, day, weekHour = number, (number + 1) * 3600, dayOf(number * 3600), weekHourOf(number * 3600)
  local oldest = dayOf(S.Midnight(KEEP_DAYS))
  for key in pairs(char.hours) do
    if key < hour - KEEP_HOURS then char.hours[key] = nil end
  end
  for key in pairs(char.days) do
    if key < oldest then char.days[key] = nil end
  end
  retarget()
end

local function spend(passed)
  if passed <= 0 then return end
  settledAt = settledAt + passed
  if afk then return put("afk", passed) end
  put("t", passed)
  if fighting then put("co", passed) end
  if multiplier then
    put("mt", passed)
    put("m", passed * multiplier)
  end
  if kind == "world" then way = way + passed end
end

-- Counts the time up to now, each hour for itself. Whatever changes where the time goes has to call this first.
local function settle()
  local now, at = GetTime(), time()
  while at >= hourEnds do
    spend(now - settledAt - (at - hourEnds))
    judge()
    openHour(hour + 1)
  end
  spend(now - settledAt)
end

local leavePortal

local function isAway()
  local x, y = BE.Portals.Position()
  return x and here and (x - here.x) ^ 2 + (y - here.y) ^ 2 > AWAY * AWAY
end

local function add(key, amount)
  if amount == 0 then return end
  if time() >= hourEnds then settle() end
  if portal and act == portal and isAway() then leavePortal() end
  put(key, amount)
  if S.Changed then S.Changed() end
  if kind ~= "world" then return end
  local now = GetTime()
  while recent[1] and recent[1][1] < now - OPENED do tremove(recent, 1) end
  recent[#recent + 1] = { now, key, amount }
end

local function switch(to)
  if to == kind then return end
  settle()
  kind = to
  retarget()
end

-- -------------------------------------------------------------- the log --

local function merge(into, from)
  for key, value in pairs(from) do into[key] = (into[key] or 0) + value end
end
S.Merge = merge

local function buckets() return { char.total, today(), char.session } end

-- Adds to the counters of an item of the auction house. AuctionLog.lua says which there are.
function S.AddTrade(name, gains)
  if not char then return end
  settle()
  for _, b in ipairs(buckets()) do merge(child(child(b, "trade"), name), gains) end
  if S.Changed then S.Changed() end
end

-- whole: a portal that was counted with its cache and is known by its zone; those from before that are not.
-- full: with the place of the portal on the map of its zone.
local function titleOf(entry, full)
  local name = entry.whole and "Portal: " .. entry.zone or entry.name
  if full and entry.map then name = name .. " (" .. entry.map .. ")" end
  return name .. ((entry.tier or 0) > 0 and ", Torment " .. entry.tier or "")
end
S.TitleOf = titleOf

-- "Utgarde Keep, Torment 3: cleared in 12:34. 1.2M experience, 45.1k Soul Ashes, 35g 10s. 214k Soul Ashes an hour."
local function report(entry)
  if not db.chat or entry.kind == "board" or entry.kind == "healer" or entry.kind == "pvp" then return end
  local c, got = entry.c, {}
  local income = S.Value(c, "in")
  if (c.xp or 0) > 0 then got[#got + 1] = S.Short(c.xp) .. " experience" end
  if (c.a or 0) > 0 then got[#got + 1] = S.Short(c.a) .. " Soul Ashes" end
  if (c.s or 0) > 0 then got[#got + 1] = S.Short(c.s) .. " Soul Shards" end
  if income > 0 then got[#got + 1] = S.Money(income) end
  if #got == 0 then return end
  local text = format("|cffffd100%s|r: %s. %s.", titleOf(entry, true),
    entry.kind == "portal" and (entry.won and "won" or "lost")
      or entry.done and "cleared in " .. S.Time(entry.done) or S.Time(c.t or 0) .. ", not cleared",
    table.concat(got, ", "))
  local key, label = "xp", " experience an hour."
  if (c.a or 0) > 0 then key, label = "a", " Soul Ashes an hour." end
  if S.Span(c) >= SHORT and (c[key] or 0) > 0 then
    text = text .. " " .. S.Short(c[key] * 3600 / S.Span(c)) .. label
  end
  BE.Print(text)
end

-- Adds an entry to what its place has brought so far. list[key] is a dungeon, a contract, the portals of a zone, or a
-- single portal: that one has its id as `spot`, and `map` says where in the zone it is.
local function sumUp(list, key, entry, single)
  local place, times = list[key], entry.n or 1
  if not place then
    place = { kind = entry.kind, name = entry.name, tier = entry.tier, n = 0, won = 0, c = {} }
    if entry.whole then place.whole, place.zone = true, entry.zone end
    if single then place.spot, place.map = entry.spot, entry.map end
    list[key] = place
  end
  place.n = place.n + times
  if entry.won then place.won = place.won + times end
  if entry.done and (not place.best or entry.done < place.best) then place.best, place.bestAt = entry.done, time() end
  merge(place.c, entry.c)
end

-- An entry is over: into the log, into the sums of its place, and into the chat.
local function close(entry, quiet)
  local c, contract = entry.c, entry.kind == "board" or entry.kind == "healer"
  if not contract and entry.kind ~= "portal" and (c.t or 0) < SHORT and not c.k then return end
  entry.left, entry.sure, entry.seen = nil, nil, nil
  char.log[#char.log + 1] = entry
  prune(char.log, KEEP_LOG)

  local times = entry.n or 1
  for _, b in ipairs(buckets()) do
    local sum = child(b.kind, entry.kind)
    sum.n = (sum.n or 0) + times
    if c.w then sum.w = (sum.w or 0) + c.w end
  end

  sumUp(char.places, entry.kind .. "|" .. (entry.whole and entry.zone or entry.name) .. "|" .. (entry.tier or 0), entry)
  if entry.spot then sumUp(char.spots, entry.spot .. "|" .. (entry.tier or 0), entry, true) end

  if not contract then
    for _, value in ipairs(BEST) do best("one." .. value, S.Value(c, value), titleOf(entry, true)) end
  end
  if not quiet then report(entry) end
end

-- ----------------------------------------------- dungeons, raids, battles --

local function closeOpen(quiet)
  BE.Cancel("stats.open")
  local entry = char.open
  char.open = nil
  if entry then close(entry, quiet) end
end

-- Out of an instance. One that was not cleared stays open for a while: the player may only have died.
local function leave()
  if not act or act == portal then return end
  settle()
  if kind == "pvp" then add("bg", 1) end
  local entry = act
  entry.left = time()
  act, way = nil, 0
  if entry.won or entry.kind == "pvp" then
    closeOpen()
  else
    BE.After("stats.open", RETURN, function() closeOpen() end)
  end
end

local closePortal

local function enter(to, name)
  settle()
  if portal then closePortal() end
  local entry = char.open
  if entry and (entry.kind ~= to or entry.name ~= name or (entry.won and located)) then
    closeOpen()
    entry = nil
  end
  BE.Cancel("stats.open")
  if not entry then
    entry = { kind = to, name = name, tier = tier, at = time(), c = {} }
    char.open = entry
  end
  entry.left = nil
  act, kind, way = entry, to, 0
  retarget()
end

-- "<name>|<raid>|<Torment>|<cleared>|<shards>|<orbs>|<cache>|<its level>|<boss>~<dead>~<looted>;..."
local function onTracker(body)
  if not act or (kind ~= "dungeon" and kind ~= "raid") then return end
  local _, _, torment, cleared, _, _, _, _, list = strsplit("|", body)
  if not list then return end
  act.tier, act.sure = tonumber(torment) or 0, true
  local dead, all = 0, 0
  for state in gmatch(list, "~([01])~") do
    all = all + 1
    if state == "1" then dead = dead + 1 end
  end
  if act.dead and dead > act.dead then add("b", dead - act.dead) end
  act.dead, act.all = dead, all
  if cleared ~= "1" then
    act.seen = true             -- so it is our own doing once it is cleared
  elseif act.seen and not act.won then
    settle()
    act.won, act.done = true, act.c.t or 0
    add(kind == "raid" and "rd" or "dn", 1)
  end
end

-- ------------------------------------------------------------- portals --
-- The player clicks a portal and offers half of their life, survives the horde for 45 seconds, and opens the Champion's
-- Cache. The server says which portal it was, and a debuff tells about the fight, too; whichever comes first is our first
-- sign. Neither says when the fight began. If we have seen the click, that was the beginning; the click alone proves
-- nothing, the portal may have refused. Otherwise: if hardly anything died after the sign, but a lot right before it, the
-- sign came at the end. Then what the open world has got of the fight moves over to the portal.
--
-- The portal is over once its cache has been looted. Whoever leaves without that can still open it later: the portal
-- waits for it, and meanwhile everything counts to the open world.

local readXP

-- Moves what the last seconds before the first sign have brought from the open world to the portal.
local function moveOver(seconds)
  local function shift(key, amount)
    portal.c[key] = (portal.c[key] or 0) + amount
    for _, b in ipairs({ char.total, today(), char.session, thisHour() }) do
      local from, to = child(b.kind, "world"), child(b.kind, "portal")
      from[key] = (from[key] or 0) - amount
      to[key] = (to[key] or 0) + amount
    end
  end
  for _, gain in ipairs(recent) do
    if gain[1] >= portalAt - seconds then shift(gain[2], gain[3]) end
  end
  local before = min(seconds, portal.c.w or 0)
  shift("t", before)
  portal.c.w = portal.c.w - before
end

local function lookBack()
  local kills = 0
  for _, gain in ipairs(recent) do
    if gain[2] == "k" and gain[1] >= portalAt - FIGHT then kills = kills + gain[3] end
  end
  if (portal.c.k or 0) < ENOUGH and kills >= ENOUGH then moveOver(FIGHT) end
end

-- From now on the gains belong to the portal, or to the open world again.
local function step(into)
  settle()
  act, kind = into, into and "portal" or rest()
  retarget()
end

local function stepOut()
  if act ~= portal then return end
  if not begun then lookBack() end
  begun, recent = true, {}
  step(nil)
  way = 0
end

-- The cache is opened like any chest: a cast that has its name, then the loot. Some chests are opened without their name;
-- the one under the mouse has it.
local function isCache(name)
  if name and name ~= "" then return name == CACHE end
  return GameTooltip:IsShown() and GameTooltipTextLeft1:GetText() == CACHE
end

local function onCache()
  casting = nil
  if act and act ~= portal then return end
  portal.opened = true
  if act ~= portal then step(portal) end
  BE.After("stats.portal", LINGER, leavePortal)
end

local function onCast(unit, spell, _, name)
  if unit == "player" then casting = isCache(name) and spell or nil end
end

local function onCastDone(unit, spell)
  if unit == "player" and casting and casting == spell then onCache() end
end

-- The bodies at the portal are part of it as well, so their loot may take a moment longer.
local function isLooting() return portal.opened and act == portal and GetTime() - portalAt < PORTAL end

local function onLootOpened()
  if casting or isCache() then onCache() end
  if isLooting() then BE.After("stats.portal", LOOKING, leavePortal) end
end

local function onLootClosed()
  if isLooting() then BE.After("stats.portal", LINGER, leavePortal) end
end

local CACHE_EVENTS = {
  UNIT_SPELLCAST_SENT = onCast, UNIT_SPELLCAST_SUCCEEDED = onCastDone, LOOT_OPENED = onLootOpened,
  LOOT_CLOSED = onLootClosed,
}

function closePortal()
  BE.Cancel("stats.portal")
  if not portal then return end
  stepOut()
  for event, fn in pairs(CACHE_EVENTS) do BE.Off(event, fn) end
  local entry, c = portal, portal.c
  entry.won = entry.opened or (not c.d and (entry.tier == 0 or (c.s or 0) > 0)) or false
  entry.opened = nil
  if entry.won then
    step(entry)
    put("p", 1)
    step(nil)
  end
  portal, here, casting = nil, nil, nil
  close(entry)
end

-- The fight is over for the player, but maybe the cache is still to come.
function leavePortal()
  if not portal or act ~= portal then return end
  BE.Cancel("stats.portal")
  stepOut()
  if portal.opened or portal.c.d then
    closePortal()
  else
    BE.After("stats.portal", DRAINED_FOR, closePortal)
  end
end

local function setSpot(id)
  local spot = BE.Portals.Find(id)
  if spot then
    portal.spot, portal.map, here = spot.id, spot.map, spot
  elseif not here then
    local x, y = BE.Portals.Position()
    here = x and { x = x, y = y }
  end
  portal.zone = spot and spot.zone or portal.zone or GetRealZoneText() or "?"
end

-- id: which portal it is; only the server tells that, not the debuff.
local function startPortal(id)
  local now = GetTime()
  if portalAt and now - portalAt < DRAINED_FOR / 2 then     -- the second sign of the same fight
    if portal and id then setSpot(id) end
    return
  end
  if portal then closePortal() end
  if act then return end
  readXP()
  settle()
  portalAt = now
  portal = { kind = "portal", name = "Demonic Portal", whole = true, tier = tier, at = time(),
    c = { w = min(way, DRAINED_FOR) } }
  setSpot(id)
  step(portal)
  begun = openedAt and now - openedAt < OPENED or false
  if begun then moveOver(now - openedAt) end
  for event, fn in pairs(CACHE_EVENTS) do BE.On(event, fn) end
  BE.After("stats.portal", PORTAL, leavePortal)
end

-- "<map>|<id>"
local function onUsed(body) startPortal(tonumber(match(body, "^%d+|(%d+)$"))) end

-- Only a debuff that has just begun is a sign; an old one shows up again after a loading screen.
local function onDrained()
  for i = 1, 40 do
    local name, _, _, _, _, _, ends, _, _, _, id = UnitDebuff("player", i)
    if not name then return end
    if id == DRAINED then
      if ends - GetTime() > DRAINED_FOR - 20 then startPortal() end
      return
    end
  end
end

local function onGossip()
  local name = UnitName("npc")
  if name and (name == "Demonic Portal" or name == ProjectEbonhold.L["Demonic Portal"]) then openedAt = GetTime() end
end

-- Whoever dies is out at once; a moment later the last gains have come in.
local function onDeath()
  add("d", 1)
  if portal and act == portal then BE.After("stats.portal", 2, leavePortal) end
end

-- --------------------------------------------------------------- place --

local function locate()
  if located then
    readXP()
  else
    money, xp, xpMax = GetMoney(), UnitXP("player"), UnitXPMax("player")
  end
  settle()
  local inside, place = IsInInstance()
  local to = inside and PLACES[place]
  if to then
    local name = GetInstanceInfo()
    if not name or name == "" then return BE.Once("stats.place", 1, locate) end
    enter(to, name)
  else
    leave()
    if act and isAway() then leavePortal() end
    if not act then
      kind = rest()
      retarget()
    end
  end
  located = true
end

local function onRest()
  if not act then switch(rest()) end
end

local function readTier()
  local service = ProjectEbonhold.HardmodeService
  local now = service and service.GetEffectiveDifficulty and max(0, (service.GetEffectiveDifficulty() or 1) - 1) or 0
  if act and not act.sure then act.tier = now end
  if now == tier then return end
  settle()
  tier = now
  retarget()
end

local function onTier() BE.Once("stats.tier", 0.1, readTier) end

-- ----------------------------------------------------- experience, runs --
-- A run is one life of the character: from level 1 until it starts over. lv = seconds each level took.

local function startRun(at)
  local _, class = UnitClass("player")
  char.run = { at = time(), from = at, top = at, class = class, c = {}, lv = {}, mark = 0 }
  if at > 1 or UnitXP("player") > 0 then char.run.part = at end    -- we have not seen all of this level
end

local function endRun()
  local run = char.run
  if (run.c.t or 0) >= SHORT then
    run.e, run.mark = time(), nil
    char.runs[#char.runs + 1] = run
    prune(char.runs, KEEP_RUNS)
  end
end

local function levelUp(to)
  settle()
  local run = char.run
  local played = run.c.t or 0
  run.lv[level] = played - (run.mark or 0)
  run.mark, run.top = played, to
  add("l", to - level)
  if to >= MAX_LEVEL and not run.done then
    run.done = played
    if db.chat then
      BE.Print(format("Level %d after |cffffd100%s|r played, from level %d on.", to, S.Time(played), run.from))
    end
  end
end

function readXP()
  BE.Cancel("stats.xp")
  local newLevel, newXP, newMax = UnitLevel("player"), UnitXP("player"), UnitXPMax("player")
  if newLevel < 1 then return end
  if newMax > 0 then db.need[newLevel] = newMax end
  if newLevel < level then
    settle()
    endRun()
    startRun(newLevel)
    retarget()
  elseif newLevel > level then
    local gained = xpMax - xp + newXP
    for skipped = level + 1, newLevel - 1 do gained = gained + (db.need[skipped] or 0) end
    add("xp", max(0, gained))
    levelUp(newLevel)
  elseif newXP > xp then
    add("xp", newXP - xp)
  end
  level, xp, xpMax = newLevel, newXP, newMax
  char.level = level
end

-- Level and experience change one after the other, so both are read together a moment later.
local function onXP() BE.Once("stats.xp", 0.3, readXP) end

local function onLevel(unit)
  if unit == "player" then onXP() end
end

-- ---------------------------------------------------------- soul ashes --
--
-- They and the Soul Shards go in a circle: a run collects them, an offering or the end of the run takes them to the
-- account and adds the contract bonus, and there the skill tree spends them.

-- [currency] = the counters for what the account got from the run, for the bonus on it, and for what the tree and the
-- run itself have cost
local CIRCLE = { ash = { "ab", "ax", "at", "as" }, shard = { "sb", "sx", "st", "ss" } }

local balance               -- of the account, see BE.Chars.Balance(); nil until the server has said it
local moved                 -- what has just moved: { into = counters, [currency] = { offered =, arrived =, spent = } }
local ignoreUntil = 0       -- GetTime() up to which nothing of that counts

-- The run is emptied in one message, what arrives comes in another one: the difference is the bonus.
local function account()
  local now = moved
  moved = nil
  if not now then return end
  local function book(key, amount)
    if amount ~= 0 then put(key, amount, now.into) end
  end
  for name, keys in pairs(CIRCLE) do
    local offered, arrived = now[name].offered, now[name].arrived
    if arrived == 0 then arrived = offered end          -- the balance is not known yet, so the bonus is not either
    local bonus = offered > 0 and max(0, arrived - offered) or 0
    book(keys[1], arrived - bonus)
    book(keys[2], bonus)
    book(keys[3], now[name].spent)
  end
  if S.Changed then S.Changed() end
end

-- It counts where the character is right now, even if a new run has begun until account() is there.
local function move(name, what, amount)
  if amount == 0 or GetTime() < ignoreUntil then return end
  if time() >= hourEnds then settle() end
  if not moved then
    moved = { into = targets }
    for currency in pairs(CIRCLE) do moved[currency] = { offered = 0, arrived = 0, spent = 0 } end
  end
  moved[name][what] = moved[name][what] + amount
  BE.After("stats.account", TOGETHER, account)
end

local function setBalance(name, free, banked)
  local old = balance[name]
  local arrived = max(0, banked - old[2])
  move(name, "arrived", arrived)
  move(name, "spent", arrived - (free - old[1]))
  old[1], old[2] = free, banked
end

local function onBalance(now)
  if not now then return end
  if not balance then
    balance = now
    return
  end
  for name in pairs(CIRCLE) do setBalance(name, now[name][1], now[name][2]) end
end

-- After "Apply Changes" the server only says that it worked. What is left then stands in the window of the tree, less the
-- class nodes that are still picked there.
local function readTree()
  local tree, classes = ProjectEbonhold.SkillTree, ProjectEbonhold.ClassTree
  local left = tree and tree.RebuildBridge and tree.RebuildBridge.Pool
  if not (balance and left) then return end
  for name in pairs(CIRCLE) do
    local free = left(name)
    if free and name == "ash" and classes and classes.PendingCost then free = free + classes.PendingCost() end
    if free then setBalance(name, free, balance[name][2]) end
  end
end

local function onApplied(body)
  if body == "1" then BE.Once("stats.applied", 0.1, readTree) end       -- the window reads it too, maybe after us
end

-- A Prestige takes everything. That is neither spent nor offered.
local function onPrestige(body)
  if not match(body, "^OK") then return end
  ignoreUntil, moved = GetTime() + PRESTIGE, nil
  BE.Cancel("stats.account")
end

-- empty: the run has no Soul Ashes left, so they went to the account. A resurrection or the anchor only take a part.
local function onHeld(name, key, before, now, empty)
  if not before or not now or now == before then return end
  if now > before then return add(key, now - before) end
  if empty then return move(name, "offered", before - now) end
  add(CIRCLE[name][4], before - now)
end

-- "<Soul Ashes of the run>;...;<20th: its Soul Shards>;..."
local function onRun(body)
  local fields = { strsplit(";", body) }
  local a, s = tonumber(fields[1]), tonumber(fields[20])
  onHeld("ash", "a", ashes, a, a == 0)
  onHeld("shard", "s", shards, s, a == 0)
  ashes, shards = a or ashes, s or shards
end

local function setMultiplier(value)
  if not value then return end
  settle()
  multiplier = value
  best("multiplier", value)
end

local function onOrbs(body)
  local held = tonumber((strsplit(",", body)))
  if not held then return end
  if orbs and held > orbs then add("o", held - orbs) end
  orbs = held
end

-- ---------------------------------------------------------------- gold --

local function isOpen(name)
  local frame = _G[name]
  return frame and frame:IsVisible()
end

local function onMoney()
  local now = GetMoney()
  local change = now - (money or now)
  money = now
  if change == 0 or not located then return end
  if sales[change] and sales[change][1] then
    add("au", change)
    if trader then trader(change, tremove(sales[change], 1)) end
    return
  end
  -- mail, trade and the shared banks only move gold around
  if GetTime() < privateUntil or isOpen("MailFrame") or isOpen("TradeFrame") or isOpen("GuildBankFrame")
    or isOpen("ExtBankFrame") then return end
  if change > 0 then return add(isOpen("MerchantFrame") and "gv" or "g", change) end
  local at = isOpen("MerchantFrame") and "om" or isOpen("AuctionFrame") and "oa" or "oo"
  add(at, -change)
  if at == "oa" and trader then trader(change) end
end

-- fn(change, sale) runs whenever gold has gone to the auction house, or has come from there: then with { name, buyout }
-- of what was sold, as its mail says it. For AuctionLog.lua.
function S.OnTrade(fn) trader = fn end

local function onMoved() privateUntil = GetTime() + 1 end

local function onMail(index)
  local invoice, name, _, _, buyout = GetInboxInvoiceInfo(index)
  if invoice ~= "seller" then return end
  local _, _, _, _, copper = GetInboxHeaderInfo(index)
  if not copper or copper <= 0 then return end
  sales[copper] = sales[copper] or {}
  sales[copper][#sales[copper] + 1] = { name = name, buyout = buyout or 0 }
end

-- Sold without a merchant: the gold has come in as looted.
local function onSold(copper)
  if not copper or copper <= 0 or isOpen("MerchantFrame") then return end
  add("g", -copper)
  add("gv", copper)
end

-- ----------------------------------------------------------- chat lines --

-- A text of the client with %s and %d as a pattern that finds them.
local function patternOf(text)
  if not text then return nil end
  text = gsub(text, "%%%d%$", "%%")
  text = gsub(text, "[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0")
  text = gsub(text, "%%%%s", "(.+)")
  return "^" .. gsub(text, "%%%%d", "(%%d+)")
end

local LOOT_MANY, LOOT_ONE = patternOf(LOOT_ITEM_SELF_MULTIPLE), patternOf(LOOT_ITEM_SELF)
local MADE_MANY, MADE_ONE = patternOf(LOOT_ITEM_CREATED_SELF_MULTIPLE), patternOf(LOOT_ITEM_CREATED_SELF)
local SKILL, REPUTATION = patternOf(ERR_SKILL_UP_SI), patternOf(FACTION_STANDING_INCREASED)

local function onLoot(text)
  local link, count = match(text, LOOT_MANY)
  if not link then link = match(text, LOOT_ONE) end
  if not link then
    link, count = match(text, MADE_MANY)
    if link or match(text, MADE_ONE) then add("cr", tonumber(count) or 1) end
    return
  end
  local id = tonumber(match(link, "item:(%d+)"))
  if not id then return end
  count = tonumber(count) or 1
  add("i", count)
  local _, full, quality, _, _, _, _, _, _, _, price = GetItemInfo(id)
  if not quality then return end
  if quality >= 2 and quality <= 5 then add("i" .. quality, count) end
  add("v", (price or 0) * count)
  if quality >= 4 then
    char.drops[#char.drops + 1] = { kind = "drop", name = full, at = time(), tier = tier,
      zone = act and act ~= portal and act.name or GetRealZoneText() }
    prune(char.drops, KEEP_DROPS)
  end
end

local function onSystem(text)
  if not handedIn or text ~= format(ERR_QUEST_COMPLETE_S, handedIn) then return end
  handedIn = nil
  add("q", 1)
end

local function onSkill(text)
  if match(text, SKILL) then add("sk", 1) end
end

local function onFaction(text)
  local _, amount = match(text, REPUTATION)
  if amount then add("re", tonumber(amount)) end
end

-- ----------------------------------------------------------- contracts --
-- What a contract brings has already been counted where it was turned in; its entry in the log says how much of that
-- was the contract's. Several of them run at once, so their time is not added up.

local function contract(kindOf, key, title, torment, count, gains)
  local from = char.taken[key]
  char.taken[key] = nil
  settle()
  add(kindOf == "board" and "c" or "h", count)
  local took = from and (char.total.c.t or 0) - from
  for _, b in ipairs(buckets()) do merge(child(b.kind, kindOf), gains) end
  gains.t = took and took > 0 and took or nil
  close({ kind = kindOf, name = title, tier = torment, at = time(), won = true, n = count, c = gains })
end

local function track(key, state)
  if state > 0 and states[key] == 0 then
    settle()
    char.taken[key] = char.total.c.t or 0
  elseif state == 0 then
    char.taken[key] = nil
  end
  states[key] = state
end

local function gain(amount) return amount and amount > 0 and amount or nil end

local function onBoard()
  local board = ProjectEbonhold.Callboard.board
  if not board then return end
  for _, quest in ipairs(board.quests) do
    local key = quest.id
    local before = done[key]
    if before and quest.done > before then
      contract("board", key, quest.title, 0, quest.done - before, { xp = gain(quest.xp), g = gain(quest.copper),
        a = gain(quest.ashes), s = gain(quest.shards), o = gain(quest.orbs) })
    end
    done[key] = quest.done
    track(key, quest.state)
  end
end

local function onHealer()
  local contracts = ProjectEbonhold.Contracts
  if not contracts or not contracts.received then return end
  for _, one in ipairs(contracts.list) do
    local key = "h" .. one.key
    if one.state == 2 and states[key] and states[key] ~= 2 then
      contract("healer", key, one.title ~= "" and one.title or one.name, one.torment, 1, {})
    end
    track(key, one.state)
  end
end

-- ----------------------------------------------------------- combat log --
-- Thousands of lines in a fight, so this one does without BE.On and looks at nothing but the kind of line first.

local combat = CreateFrame("Frame")
local MINE = COMBATLOG_OBJECT_AFFILIATION_MINE
local band = bit.band

combat:SetScript("OnEvent", function(_, _, _, what, _, _, flags, target, _, _, spell)
  if what == "PARTY_KILL" then
    add("k", 1)
    if band(flags or 0, MINE) > 0 then add("kb", 1) end
  elseif what == "SPELL_AURA_APPLIED" and spell == DRAINED and target == UnitGUID("player") then
    BE.Once("stats.drained", 0.1, onDrained)
  end
end)

-- ------------------------------------------------------------- session --

local function newSession()
  char.session = bucket()
  char.session.at = time()
end

local function archive()
  local old = char.session
  if (old.c.t or 0) >= SHORT then
    char.sessions[#char.sessions + 1] = { at = old.at, e = old.e or time(), c = old.c, kind = old.kind }
    prune(char.sessions, KEEP_SESSIONS)
  end
end

-- Starts to measure anew; the session so far stays in the list.
function S.NewSession()
  if not char then return end
  S.Update()
  archive()
  newSession()
  retarget()
end

-- --------------------------------------------------------- for the page --

-- S.Changed, if the page has set it, runs after every gain.
function S.Mine() return char end
function S.Chars() return db.chars end

-- Counts everything up to this moment. Call it before reading.
function S.Update()
  if not char then return end
  readXP()
  settle()
  judge()
end

-- "Here 12 times so far, on average 21k Soul Ashes, 160 Soul Shards and 3g 20s of loot.", or nil. Of all characters.
function S.PortalText(zone)
  local n, c = 0, {}
  for _, one in pairs(db and db.chars or {}) do
    for _, place in pairs(one.places) do
      if place.whole and place.zone == zone then
        n = n + place.won
        merge(c, place.c)
      end
    end
  end
  if n == 0 then return nil end
  return format("%s: won %s so far, on average %s Soul Ashes, %s Soul Shards and loot worth %s.", zone,
    BE.Count(n, "time"), S.Short((c.a or 0) / n), S.Short((c.s or 0) / n), S.Money((c.v or 0) / n))
end

function S.Forget(key)
  if db.chars[key] ~= char then db.chars[key] = nil end
end

function S.IsChatty() return BE.db.stats.chat end
function S.SetChatty(on) BE.db.stats.chat = on and true or false end

-- --------------------------------------------------------------- start --

local LISTS = { "days", "hours", "places", "spots", "best", "taken", "log", "runs", "sessions", "drops" }

local function onLogout()
  account()
  S.Update()
  if portal then closePortal() end
  char.session.e = time()
  if act then act.left = time() end
end

local function load()
  db = BE.db.stats
  local name, realm = UnitName("player") or "?", GetRealmName() or "?"
  local key = name .. " - " .. realm
  char = db.chars[key]
  if not char then
    char = { since = time() }
    db.chars[key] = char
  end
  char.name, char.realm = name, realm
  char.class = select(2, UnitClass("player"))
  for _, list in ipairs(LISTS) do char[list] = char[list] or {} end
  char.total = char.total or bucket()
  if not char.week then                 -- it is new: begin with the hours that are still there
    char.week = {}
    for number, b in pairs(char.hours) do merge(child(char.week, weekHourOf(number * 3600)), b.c) end
  end

  settledAt = GetTime()
  afk, fighting = UnitIsAFK("player") and true or false, UnitAffectingCombat("player") and true or false
  level, xp, xpMax, money = UnitLevel("player"), UnitXP("player"), UnitXPMax("player"), GetMoney()
  if char.run and level < (char.level or 1) then
    endRun()
    char.run = nil
  end
  if not char.run then startRun(level) end
  char.run.top = max(char.run.top, level)
  char.level = level
  if not char.session then
    newSession()
  elseif time() - (char.session.e or 0) > PAUSE then
    archive()
    newSession()
  end
  kind = rest()
  openHour(floor(time() / 3600))

  local open = char.open
  if open then
    local out = time() - (open.left or 0)
    if out > RETURN then closeOpen(true) else BE.After("stats.open", RETURN - out, function() closeOpen() end) end
  end
end

local function listen()
  BE.On("PLAYER_ENTERING_WORLD", locate)
  BE.On("PLAYER_UPDATE_RESTING", onRest)
  BE.On("PLAYER_LOGOUT", onLogout)
  BE.On("PLAYER_XP_UPDATE", onXP)
  BE.On("PLAYER_LEVEL_UP", onXP)
  BE.On("UNIT_LEVEL", onLevel)
  BE.On("PLAYER_MONEY", onMoney)
  BE.On("MAIL_CLOSED", onMoved)
  BE.On("TRADE_CLOSED", onMoved)
  BE.On("GUILDBANKFRAME_CLOSED", onMoved)
  BE.On("PLAYER_DEAD", onDeath)
  BE.On("ACHIEVEMENT_EARNED", function() add("ac", 1) end)
  BE.On("CHAT_MSG_LOOT", onLoot)
  BE.On("CHAT_MSG_SYSTEM", onSystem)
  BE.On("CHAT_MSG_SKILL", onSkill)
  BE.On("CHAT_MSG_COMBAT_FACTION_CHANGE", onFaction)
  BE.On("PLAYER_REGEN_DISABLED", function()
    settle()
    fighting = true
  end)
  BE.On("PLAYER_REGEN_ENABLED", function()
    settle()
    fighting = false
  end)
  BE.On("PLAYER_FLAGS_CHANGED", function(unit)
    if unit ~= "player" then return end
    settle()
    afk = UnitIsAFK("player") and true or false
  end)
  combat:RegisterEvent("COMBAT_LOG_EVENT_UNFILTERED")

  hooksecurefunc("SelectGossipOption", onGossip)
  hooksecurefunc("GetQuestReward", function() handedIn = GetTitleText() end)
  hooksecurefunc("TakeInboxMoney", onMail)
  hooksecurefunc("AutoLootMailItem", onMail)
end

local function listenToServer()
  local run = EbonholdPlayerRunData
  if type(run) == "table" then
    ashes, shards = run.soulPoints, run.soulShards
    setMultiplier(run.soulPointsMultiplier)
  end
  readTier()
  BE.OnServer("SEND_PLAYER_RUN_DATA", onRun)
  BE.OnServer("SEND_PLAYER_SOUL_POINTS_MULTIPLIER", function(body) setMultiplier(tonumber(body)) end)
  BE.OnServer("SEND_PLAYER_UPDATED_COMMITTED_SOUL_POINTS", function(body) onBalance(BE.Chars.Balance(body)) end)
  BE.OnServer("SEND_LOADOUTS", function(body) onBalance(BE.Chars.Balance(body, true)) end)
  BE.OnServer("SEND_SKILL_TREE_UPDATE_SPELL_CAST_RESULT", onApplied)
  BE.OnServer("SEND_PRESTIGE_RESULT", onPrestige)
  BE.OnServer("SEND_ORB_CHARGES", onOrbs)
  BE.OnServer("SEND_HARDMODE_DATA", onTier)
  BE.OnServer("SEND_HARDMODE_SET_RESULT", onTier)
  BE.OnServer("SEND_INSTANCE_TORMENT", onTier)
  BE.OnServer("SEND_INSTANCE_TRACKER", onTracker)
  BE.OnServer("SEND_TORMENT_PORTAL_USED", onUsed)
  BE.OnServer("SEND_CONTRACTS", function() BE.Once("stats.healer", 0.1, onHealer) end)
  BE.OnServer("SEND_JUNK_SOLD", function(body) onSold(tonumber(match(body, "^%d+|(%d+)$"))) end)
  BE.OnServer("SEND_TOOLBELT_RESULT", function(body) onSold(tonumber(match(body, "^SELL,%d+,(%d+)"))) end)
  local board = ProjectEbonhold.Callboard
  if type(board) == "table" and board.OnChanged then
    board.OnChanged(function(event)
      if event == "board" then BE.Safe(onBoard) end
    end)
  end
end

-- Once a day: keeps the saved file small. It has every second with all its decimals, so they are cut to one. And what is
-- too old goes for every character: openHour() only does that for the one that is played. All of it is in one function,
-- because Lua allows no more than 200 local names in a file, and this one is close to that.
local function tidy()
  local seconds = { "t", "co", "afk", "w", "m", "mt" }
  local oldest = { days = dayOf(S.Midnight(KEEP_DAYS)), hours = hour - KEEP_HOURS }
  local tierless = dayOf(S.Midnight(65))       -- days from which on the Torment is kept: no view looks further back at that

  local function round(value) return floor(value * 10 + 0.5) / 10 end

  local function roundAll(c)
    for _, key in ipairs(seconds) do
      if type(c[key]) == "number" then c[key] = round(c[key]) end
    end
  end

  local function shorten(entry)
    if type(entry.c) == "table" then roundAll(entry.c) end
    for _, part in ipairs({ "kind", "tier" }) do
      if type(entry[part]) == "table" then             -- of an entry of the log it is a word or a number
        for _, c in pairs(entry[part]) do roundAll(c) end
      end
    end
    if type(entry.lv) == "table" then
      for number, value in pairs(entry.lv) do
        if type(value) == "number" then entry.lv[number] = round(value) end
      end
    end
  end

  local todo = {}
  for _, one in pairs(db.chars) do
    for _, name in ipairs({ "days", "hours", "sessions", "log", "runs" }) do
      if one[name] then todo[#todo + 1] = { one[name], name } end
    end
  end
  BE.Work("stats.tidy", function()
    local job = tremove(todo)
    if not job then
      db.tidied = day
      return true
    end
    local list, name = job[1], job[2]
    for key, entry in pairs(list) do
      if oldest[name] and key < oldest[name] then
        list[key] = nil
      else
        if name == "days" and key < tierless then entry.tier = nil end
        shorten(entry)
      end
    end
  end)
end

BE.OnReady(function()
  load()
  listen()
  listenToServer()
  if db.tidied ~= day then BE.Once("stats.tidy", 20, tidy) end
end)
