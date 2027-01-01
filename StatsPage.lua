-- BetterEbon - Statistics: the page of the BetterEbon window (/be stats) that shows what Stats.lua has counted. Its views
-- are listed in VIEWS at the end; all of them read the same counters, only "Raids" shows what Raids.lua knows. The
-- charts are those of Charts.lua.
--
-- While it is open, a gain brings it up to date, at most every few seconds.

local _, BE = ...
local UI, S = BE.UI, BE.Stats
local G = {}
BE.StatsPage = G

local ipairs, pairs, next, time, date = ipairs, pairs, next, time, date
local floor, max, min, abs = math.floor, math.max, math.min, math.abs
local format, match, gsub, sort = string.format, string.match, string.gsub, table.sort

local INNER = 800           -- the width of a page, see Panel.lua
local HEAD = 52             -- the name of the page above our tabs, see there as well
local TABS = UI.LINE + 6    -- the tabs below that, as on the other pages
local TOP = HEAD + TABS + UI.LINE     -- of a view: below the tabs and the filters
local VIEW = 557            -- the height of one: that of the window without its title, all of this and the edge below
local LIVE = 5              -- seconds after a gain until the open page shows it
local WHEN = "%b %d, %H:%M"

local root, tabs, whoButton, periodButton, forgetButton
local views = {}
local current               -- number of the open view
local who = "me"            -- "me" | "all" | the key of another character
local WHO = {}              -- the choices for that

local PERIODS = {
  { "session", "this session" }, { "today", "today" }, { "week", "last 7 days" }, { "month", "last 30 days" },
  { "all", "all time" },
}
local DAYS = { today = 1, week = 7, month = 30 }

-- The order of the parts of a bar, from the bottom. The colors were checked to stay apart for the color blind.
local KINDS = {
  { "dungeon", 0.20, 0.55, 0.93 }, { "portal", 0.91, 0.40, 0.14 }, { "world", 0.00, 0.66, 0.53 },
  { "raid", 0.82, 0.56, 0.02 }, { "pvp", 0.89, 0.30, 0.55 }, { "town", 0.04, 0.67, 0.14 },
}
local PARALLEL = { board = true, healer = true }     -- several at once, so an hour of them means nothing

local function view() return BE.db.stats.view end

-- A view is a page whose first line stands beside the filters for all of them: "Who", and "Time" where it has a use.
-- used: how many of these there are.
local function newView(used)
  local page = UI.Page(root, TOP)
  page.y, page.used = UI.LINE, used
  return page
end

-- ------------------------------------------------------------- numbers --

local function percent(value) return format("%+.0f%%", value * 100) end

local FORMATS = { number = S.Short, time = S.Time, gold = S.Money, percent = percent }

-- { label, counter, format, tip } or { head = title }. bad: less of it is better.
local STATS = {
  { head = "Time" },
  { "Time played", "t", "time", tip = "Without the time you were away." },
  { "In combat", "co", "time", share = true },
  { "Away", "afk", "time", tip = "While the game marks you as away. It counts nowhere else.", share = true },
  { head = "Experience" },
  { "Experience", "xp", "number" },
  { "Levels", "l", "number" },
  { head = "Collected in the run" },
  { "Soul Ashes", "a", "number", tip = "What your run has brought, before the contract bonus." },
  { "Average multiplier", "m", "percent", average = true,
    tip = "Your Soul Ash multiplier as the run frame shows it, averaged over the time played." },
  { "Soul Shards", "s", "number" },
  { "Orbs of Lost Memories", "o", "number" },
  { "Soul Ashes paid in the run", "as", "number", bad = true, tip = "For resurrections and for anchoring your soul." },
  { "Soul Shards paid in the run", "ss", "number", bad = true, tip = "For resurrections." },
  { head = "On your account" },
  { "Soul Ashes banked", "bank", "number",
    tip = "What has reached your account, by an offering at a Spirit Healer or at the end of a run, with the contract "
      .. "bonus. That bonus is counted since version 1.26.0." },
  { "Soul Ashes from the bonus", "ax", "number", tip = "The part of them that the contract bonus has added." },
  { "Soul Ashes spent", "at", "number", tip = "In the skill tree, counted since version 1.26.0." },
  { "Soul Shards banked", "shardbank", "number",
    tip = "The same for Soul Shards, counted since version 1.21.1, the bonus since version 1.26.0." },
  { "Soul Shards from the bonus", "sx", "number", tip = "The part of them that the contract bonus has added." },
  { "Soul Shards spent", "st", "number", tip = "In the skill tree, counted since version 1.26.0." },
  { head = "Gold" },
  { "Earned", "in", "gold", tip = "Looted, rewarded and sold. Mail, trades and the shared banks do not count." },
  { "Looted and rewarded", "g", "gold" },
  { "Sold to merchants", "gv", "gold" },
  { "Sold at the auction house", "au", "gold", tip = "Counted when you take the gold out of the mail." },
  { "Spent", "out", "gold", bad = true },
  { "Spent at merchants", "om", "gold", bad = true, tip = "Repairs included." },
  { "Spent at the auction house", "oa", "gold", bad = true, tip = "Deposits included." },
  { "Spent on anything else", "oo", "gold", bad = true, tip = "Trainers, affixes, travel and more." },
  { "Left over", "net", "gold" },
  { head = "Fights" },
  { "Kills", "k", "number", tip = "By you and your group." },
  { "Killing blows", "kb", "number", tip = "By you and your pets." },
  { "Bosses", "b", "number", tip = "Of dungeons and raids, while you were inside." },
  { "Deaths", "d", "number", bad = true },
  { head = "Done" },
  { "Dungeons cleared", "dn", "number" },
  { "Demonic Portals won", "p", "number" },
  { "Raids cleared", "rd", "number" },
  { "Battlegrounds", "bg", "number" },
  { "Hero's Call Board contracts", "c", "number" },
  { "Spirit Healer contracts", "h", "number" },
  { "Quests", "q", "number" },
  { "Achievements", "ac", "number" },
  { "Reputation", "re", "number" },
  { "Skill points", "sk", "number" },
  { "Items crafted", "cr", "number" },
  { head = "Loot" },
  { "Items", "i", "number" },
  { "Uncommon", "i2", "number" },
  { "Rare", "i3", "number" },
  { "Epic", "i4", "number" },
  { "Legendary", "i5", "number" },
  { "What merchants pay for it", "v", "gold", tip = "Of everything you looted, whether you have sold it or not." },
}

local function hourly(c, key)
  local span = S.Span(c)
  return span > 0 and S.Value(c, key) * 3600 / span or 0
end

local function multiplierOf(c) return (c.mt or 0) > 0 and c.m / c.mt or nil end

-- Everything these counters hold, into a tooltip: the amount, and how much that is in an hour.
local function addAll(tip, c, parallel)
  for _, stat in ipairs(STATS) do
    local value = stat[2] and S.Value(c, stat[2]) or 0
    if stat.average then
      local average = multiplierOf(c)
      if average then tip:AddDoubleLine(stat[1], percent(average), 0.7, 0.7, 0.7, 1, 1, 1) end
    elseif value ~= 0 then
      local text = FORMATS[stat[3]](value)
      if stat[3] ~= "time" and not parallel and S.Span(c) >= 60 then
        text = text .. "  |cff909090" .. FORMATS[stat[3]](hourly(c, stat[2])) .. "/h|r"
      end
      tip:AddDoubleLine(stat[1], text, 0.7, 0.7, 0.7, 1, 1, 1)
    end
  end
end

-- ----------------------------------------------------------- selection --

local function nameOf(char)
  local mine = S.Mine()
  return UI.ClassName(char.name or "?", char.class)
    .. (char.realm ~= mine.realm and " (" .. (char.realm or "?") .. ")" or "")
end

local function readWho()
  local others = {}
  for key, char in pairs(S.Chars()) do
    if char ~= S.Mine() then others[#others + 1] = { key, nameOf(char), char.name or "?" } end
  end
  sort(others, function(a, b) return a[3] < b[3] end)
  for i = #WHO, 1, -1 do WHO[i] = nil end
  WHO[1], WHO[2] = { "me", nameOf(S.Mine()) }, { "all", "all characters" }
  for i, other in ipairs(others) do WHO[i + 2] = other end
  if who ~= "me" and who ~= "all" and not S.Chars()[who] then who = "me" end
end

local function chars()
  if who ~= "all" then return { who ~= "me" and S.Chars()[who] or S.Mine() } end
  local list = {}
  for _, char in pairs(S.Chars()) do list[#list + 1] = char end
  return list
end

-- The characters a period is about: "this session" of all of them is the one that is played right now.
local function sources(period)
  if who == "all" and period == "session" then return { S.Mine() } end
  return chars()
end

local function startOf(char, period)
  if period == "all" then return 0 end
  return DAYS[period] and S.Midnight(DAYS[period] - 1) or char.session.at
end

local function mergeBucket(into, from)
  S.Merge(into.c, from.c)
  for _, part in ipairs({ "kind", "tier", "trade" }) do
    for key, c in pairs(into[part] and from[part] or {}) do
      into[part][key] = into[part][key] or {}
      S.Merge(into[part][key], c)
    end
  end
end

local function gather(period, list)
  local sum = { c = {}, kind = {}, tier = {}, trade = {} }
  for _, char in ipairs(list or sources(period)) do
    if period == "session" then
      mergeBucket(sum, char.session)
    elseif period == "all" then
      mergeBucket(sum, char.total)
    else
      local first = S.DayOf(startOf(char, period))
      for day, b in pairs(char.days) do
        if day >= first then mergeBucket(sum, b) end
      end
    end
  end
  return sum
end

-- fn(entry, char) for each entry of the period; from: which list of the character
local function eachEntry(period, from, fn)
  for _, char in ipairs(sources(period)) do
    local first = startOf(char, period)
    for _, entry in ipairs(char[from]) do
      if entry.at >= first then fn(entry, char) end
    end
  end
end

-- ------------------------------------------------------------- columns --

local METRICS = {
  { "a", "Soul Ashes", "number" }, { "bank", "Soul Ashes banked", "number" }, { "at", "Soul Ashes spent", "number" },
  { "xp", "experience", "number" }, { "in", "gold earned", "gold" },
  { "s", "Soul Shards", "number" }, { "t", "time played", "time" }, { "k", "kills", "number" },
  { "b", "bosses", "number" }, { "dn", "dungeons", "number" },
  { "p", "portals", "number" }, { "c", "board contracts", "number" },
  { "q", "quests", "number" }, { "d", "deaths", "number" }, { "l", "levels", "number" }, { "i", "loot", "number" },
  { "v", "value of the loot", "gold" }, { "out", "gold spent", "gold" },
}
local SPANS = {
  { "day", "last 24 hours" }, { "hours", "last 48 hours" }, { "week", "last 7 days" }, { "days", "last 30 days" },
  { "quarter", "last 90 days" }, { "sessions", "last sessions" },
}
local HOURS = { day = 24, hours = 48 }
local LAST_DAYS = { week = 7, days = 30, quarter = 90 }
local SESSIONS = 40
local ENOUGH = 300          -- seconds played that say something about an hour

local function metricOf(key)
  for _, one in ipairs(METRICS) do
    if one[1] == key then return one end
  end
  return METRICS[1]
end

-- What a time was made of, oldest first: { label, title, c, kind, tier, char = only of a session }
local function columnsOf(span, list)
  local columns = {}
  list = list or chars()
  local function column(label, title)
    local new = { label = label, title = title, c = {}, kind = {}, tier = {} }
    columns[#columns + 1] = new
    return new
  end
  if span == "sessions" then
    local all = {}
    for _, char in ipairs(list) do
      for _, session in ipairs(char.sessions) do all[#all + 1] = { session, char } end
      all[#all + 1] = { char.session, char }
    end
    sort(all, function(a, b) return a[1].at < b[1].at end)
    for i = max(1, #all - SESSIONS + 1), #all do
      local session, char = all[i][1], all[i][2]
      local new = column(date("%b %d", session.at), date(WHEN, session.at) .. ", " .. nameOf(char))
      new.char = char
      mergeBucket(new, session)
    end
  elseif HOURS[span] then
    local now = floor(time() / 3600)
    for hour = now - HOURS[span] + 1, now do
      local at = hour * 3600
      local new = column(date("%H:%M", at), date("%A, %b %d, %H:%M", at))
      for _, char in ipairs(list) do
        if char.hours[hour] then mergeBucket(new, char.hours[hour]) end
      end
    end
  else
    for ago = (LAST_DAYS[span] or 30) - 1, 0, -1 do
      local at = S.Midnight(ago)
      local new, day = column(date("%b %d", at), date("%A, %b %d", at)), S.DayOf(at)
      for _, char in ipairs(list) do
        if char.days[day] then mergeBucket(new, char.days[day]) end
      end
    end
  end
  return columns
end

-- In total, or in an hour: that is nil if there was too little time to say.
local function amountOf(c, key, hour)
  if not hour or key == "t" then return max(0, S.Value(c, key)) end
  return S.Span(c) >= ENOUGH and max(0, hourly(c, key)) or nil
end

-- ------------------------------------------------------------ overview --

-- The numbers at the top, each with how it went: over the last hours, or the days of the period.
local TILES = { "t", "a", "xp", "in", "k" }
local TILE = 66             -- its height
local COURSE = { session = "day", today = "day", week = "week", month = "days", all = "quarter" }

local function createTile(page, key)
  local metric = metricOf(key)
  local show = FORMATS[metric[3]]
  local tile = page:Put(UI.Button(page, "", 0, function()
    view().metric, view().span = key, COURSE[view().period]
    G.Open("Graph")
  end))
  tile:SetHeight(TILE)
  local name = UI.Text(tile, "GameFontDisableSmall")
  name:SetPoint("TOPLEFT", 8, -7)
  name:SetText((gsub(metric[2], "^%l", string.upper)))
  local rate = UI.Text(tile, "GameFontDisableSmall", "RIGHT")
  rate:SetPoint("TOPRIGHT", -8, -7)
  local value = UI.Text(tile, "GameFontHighlightLarge")
  value:SetPoint("TOPLEFT", 8, -20)
  local spark = BE.Charts.Spark(tile, page.cell - 16, 22)
  spark:SetPoint("BOTTOMLEFT", 8, 4)
  UI.Tip(tile, (gsub(metric[2], "^%l", string.upper)), "The line shows how it went lately.", "Click: show it as a graph")
  function tile:Fill(now, columns)
    value:SetText(show(S.Value(now, key)))
    rate:SetText(key ~= "t" and S.Span(now) >= 60 and show(hourly(now, key)) .. "/h" or "")
    local values = {}
    for i, column in ipairs(columns) do values[i] = max(0, S.Value(column.c, key)) end
    spark:Set(values, UI.ACCENT)
  end
  return tile
end

local function buildOverview()
  local page = newView(4)
  local anew = page:Put(UI.Button(page, "New session", 0, function()
    S.NewSession()
    view().period = "session"
    G.Refresh()
  end))
  UI.Tip(anew, "New session",
    "Starts to count \"this session\" from zero, for example to measure one way of playing. Nothing is lost, "
      .. "the session so far moves to the others.", "Click: begin a new one")
  local tiles = {}
  for i, key in ipairs(TILES) do tiles[i] = createTile(page, key) end
  local below = -TILE - 8
  local list = UI.Table(page, {
    { "", x = 8, width = 260 }, { "In this time", right = 380, width = 110 }, { "In an hour", right = 510, width = 120 },
    { "Usually in an hour", right = 660, width = 140 }, { "Difference", right = 770, width = 100 },
  }, below)
  list:SetPoint("TOPLEFT", 0, below - 18)
  list:SetPoint("BOTTOMRIGHT", 0, 0)

  function page:Refresh(keep)
    local now, usual = gather(view().period).c, gather("all", sources(view().period)).c
    local rows, course = {}, columnsOf(COURSE[view().period], sources(view().period))
    for _, tile in ipairs(tiles) do tile:Fill(now, course) end
    for _, stat in ipairs(STATS) do
      if stat.head then
        rows[#rows + 1] = { head = true, cells = { stat.head } }
      else
        local key, show = stat[2], FORMATS[stat[3]]
        local value, cells = S.Value(now, key), { "   " .. stat[1] }
        if stat.average then
          local average, before = multiplierOf(now), multiplierOf(usual)
          cells[2], cells[4] = average and percent(average) or "-", before and percent(before) or "-"
        elseif stat.share then
          local all = (now.t or 0) + (key == "afk" and (now.afk or 0) or 0)
          local before = (usual.t or 0) + (key == "afk" and (usual.afk or 0) or 0)
          cells[2] = show(value)
          cells[3] = all > 0 and format("%.0f%%", value * 100 / all) or "-"
          cells[4] = before > 0 and format("%.0f%%", S.Value(usual, key) * 100 / before) or "-"
        else
          cells[2] = value ~= 0 and show(value) or "-"
          if key ~= "t" then
            local rate, before = hourly(now, key), hourly(usual, key)
            cells[3], cells[4] = rate ~= 0 and show(rate) or "-", before ~= 0 and show(before) or "-"
            if before > 0 and rate > 0 and view().period ~= "all" then
              local change = rate / before - 1
              local good = (change > 0) == not stat.bad
              cells[5] = abs(change) < 0.005 and "=" or (good and "|cff40ff40" or "|cffff6060") .. percent(change) .. "|r"
            end
          end
        end
        rows[#rows + 1] = { cells = cells, tip = stat.tip and function(tip)
          tip:SetText(stat[1], 1, 0.82, 0)
          tip:AddLine(stat.tip, 1, 1, 1, true)
        end }
      end
    end
    list:SetData(rows, keep)
  end
  return page
end

-- ------------------------------------------------------------- compare --

local BY = {
  { "kind", "what you do" }, { "place", "dungeon and contract" }, { "tier", "Torment" }, { "day", "day" },
  { "session", "session" }, { "char", "character" },
}
local PORTALS_BY = {
  { "zone", "zone" }, { "zoneTier", "zone and Torment" }, { "spot", "single portal" }, { "portalTier", "Torment" },
}
local MODES = { { "hour", "in an hour" }, { "each", "each time" }, { "total", "in total" } }

local GROUPS = {}

function GROUPS.kind(period)
  local rows = {}
  for kind, c in pairs(gather(period).kind) do
    rows[#rows + 1] = { name = S.KINDS[kind] or kind, c = c, n = c.n, parallel = PARALLEL[kind] }
  end
  return rows
end

-- Dungeons, portals and contracts, together if name(entry) is the same; without a name an entry is left out.
-- from: which sums of the character are for all time ("places" | "spots"); everything else comes from the log.
local function placesBy(from, name)
  return function(period)
    local found, rows = {}, {}
    local function put(entry, times, won, fastest)
      local label = name(entry)
      if not label then return end
      local key = entry.kind .. label
      local row = found[key]
      if not row then
        row = { name = label, c = {}, n = 0, won = 0, parallel = PARALLEL[entry.kind], kind = entry.kind }
        found[key] = row
        rows[#rows + 1] = row
      end
      row.n, row.won = row.n + times, row.won + won
      if fastest and (not row.best or fastest < row.best) then row.best = fastest end
      S.Merge(row.c, entry.c)
    end
    if period == "all" then
      for _, char in ipairs(chars()) do
        for _, place in pairs(char[from] or {}) do put(place, place.n, place.won, place.best) end
      end
    else
      eachEntry(period, "log", function(entry)
        local times = entry.n or 1
        put(entry, times, entry.won and times or 0, entry.done)
      end)
    end
    return rows
  end
end

local function short(entry, full) return (gsub(S.TitleOf(entry, full), "^Portal: ", "")) end

GROUPS.place = placesBy("places", function(entry) return S.TitleOf(entry) end)
GROUPS.zone = placesBy("places", function(entry) return entry.whole and entry.zone end)
GROUPS.zoneTier = placesBy("places", function(entry) return entry.whole and short(entry) end)
GROUPS.spot = placesBy("spots", function(entry) return entry.spot and short(entry, true) end)
GROUPS.portalTier = placesBy("places", function(entry) return entry.whole and S.TierName(entry.tier or 0) end)

function GROUPS.tier(period)
  local rows = {}
  for tier, c in pairs(gather(period).tier) do
    rows[#rows + 1] = { name = S.TierName(tier), c = c, at = tier }
  end
  return rows
end

function GROUPS.day(period)
  local found, rows = {}, {}
  for _, char in ipairs(sources(period)) do
    local first = S.DayOf(startOf(char, period))
    for day, b in pairs(char.days) do
      if period == "all" or day >= first then
        if not found[day] then
          local at = time({ year = floor(day / 10000), month = floor(day / 100) % 100, day = day % 100, hour = 12 })
          found[day] = { name = date("%A, %b %d", at), c = {}, at = day }
          rows[#rows + 1] = found[day]
        end
        S.Merge(found[day].c, b.c)
      end
    end
  end
  return rows
end

function GROUPS.session(period)
  local rows = {}
  local function put(session, char)
    rows[#rows + 1] = { name = date(WHEN, session.at) .. (who == "all" and "  " .. nameOf(char) or ""), c = session.c,
      at = session.at }
  end
  eachEntry(period, "sessions", put)
  for _, char in ipairs(sources(period)) do
    if char.session.at >= startOf(char, period) then put(char.session, char) end
  end
  return rows
end

function GROUPS.char(period)
  local rows = {}
  for _, char in pairs(S.Chars()) do
    if period ~= "session" or char == S.Mine() then
      rows[#rows + 1] = { name = format("%s, level %d", nameOf(char), char.level or 1), c = gather(period, { char }).c }
    end
  end
  return rows
end

-- choices: what can be compared, byKey and modeKey: where the view keeps that and how the values are meant,
-- first: the column it is sorted by at first.
local function buildTable(choices, byKey, modeKey, first, emptyText)
  local page = newView(2)
  local sortBy, down = first, true
  local keys = { "name", "n", "time", "xp", "a", "s", "in", "v", "k", "multiplier" }

  -- What a row says in the column `key`: a number, or nil where it makes no sense.
  local function amount(row, key)
    if key == "name" then return nil end
    if key == "n" then return row.n end
    if key == "multiplier" then return multiplierOf(row.c) end
    local span, mode = S.Span(row.c), view()[modeKey]
    if key == "time" then
      if row.n and row.n > 0 and mode ~= "total" then return span > 0 and span / row.n or nil end
      return span > 0 and span or nil
    end
    local value = S.Value(row.c, key)
    if mode == "total" then return value end
    if mode == "each" then return row.n and row.n > 0 and value / row.n or nil end
    return not row.parallel and span >= 60 and value * 3600 / span or nil
  end

  local list
  local function onHead(i)
    local key = keys[i]
    if sortBy == key then down = not down else sortBy, down = key, key ~= "name" end
    page:Refresh()
  end
  list = UI.Table(page, {
    { "Name", x = 8, width = 218 }, { "Times", right = 270, width = 42 }, { "Time", right = 346, width = 72 },
    { "Experience", right = 418, width = 70 }, { "Soul Ashes", right = 490, width = 70 },
    { "Shards", right = 546, width = 54 }, { "Gold", right = 616, width = 68 }, { "Loot", right = 686, width = 68 },
    { "Kills", right = 734, width = 46 }, { "Mult.", right = 780, width = 44 },
  }, 0, onHead)
  list:SetPoint("TOPLEFT", 0, -18)
  list:SetPoint("BOTTOMRIGHT", 0, 0)
  page:Put(UI.Choice(page, "By: ", 0, choices, function() return view()[byKey] end, function(value)
    view()[byKey], sortBy, down = value, first, true
    page:Refresh()
  end, "What is compared. A click on the head of a column sorts by it; the bars show that column."))
  page:Put(UI.Choice(page, "Values: ", 0, MODES, function() return view()[modeKey] end, function(value)
    view()[modeKey] = value
    page:Refresh()
  end, "\"In an hour\" counts the time you played. For a portal that includes the way there, up to 15 minutes. "
    .. "\"Each time\" is the average of one dungeon, portal or contract."))

  local shows = { n = S.Short, time = S.Time, xp = S.Short, a = S.Short, s = S.Short, ["in"] = S.Money, v = S.Money,
    k = S.Short, multiplier = percent }

  function page:Refresh(keep)
    self:Sync()
    local by = view()[byKey]
    local groups, rows, most = {}, {}, 0
    for _, row in ipairs(GROUPS[by](view().period)) do
      if row.parallel or S.Span(row.c) >= 60 then groups[#groups + 1] = row end
    end
    -- without a choice: the newest first, or what took the most time
    local function rank(row)
      if sortBy then return amount(row, sortBy) or -1 end
      return row.at or S.Span(row.c)
    end
    sort(groups, function(a, b)
      if sortBy == "name" then
        if down then return a.name > b.name end
        return a.name < b.name
      end
      local x, y = rank(a), rank(b)
      if x == y then return a.name < b.name end
      if down then return x > y end
      return x < y
    end)
    -- the bars show the column it is sorted by
    local column = sortBy or "time"
    for _, row in ipairs(groups) do most = max(most, amount(row, column) or 0) end
    for i, row in ipairs(groups) do
      local cells = { row.name }
      for c = 2, #keys do
        local value = amount(row, keys[c])
        cells[c] = value and value ~= 0 and shows[keys[c]](value) or "-"
      end
      rows[i] = { cells = cells, share = most > 0 and (amount(row, column) or 0) / most, tip = function(tip)
        tip:SetText(row.name, 1, 0.82, 0)
        if row.n and row.n > 0 then
          tip:AddDoubleLine("Times", row.won and row.kind ~= "pvp" and not row.parallel
            and format("%d, %d of them %s", row.n, row.won, row.kind == "portal" and "won" or "cleared") or row.n,
            0.7, 0.7, 0.7, 1, 1, 1)
        end
        if row.best then tip:AddDoubleLine("Fastest", S.Time(row.best), 0.7, 0.7, 0.7, 1, 1, 1) end
        if (row.c.w or 0) > 0 then tip:AddDoubleLine("On the way there", S.Time(row.c.w), 0.7, 0.7, 0.7, 1, 1, 1) end
        addAll(tip, row.c, row.parallel)
        if row.parallel then
          tip:AddLine("Already part of the place where you turned them in.", 0.7, 0.7, 0.7, true)
        end
      end }
    end
    for i, head in ipairs(list.heads) do
      local active = keys[i] == column
      head.text:SetTextColor(1, active and 1 or 0.82, active and 1 or 0)
    end
    list:SetData(rows, keep, emptyText or "Nothing counted in this time.")
  end
  return page
end

local function buildCompare() return buildTable(BY, "by", "mode") end

local function buildPortals()
  return buildTable(PORTALS_BY, "portalBy", "portalMode", "a", "No Demonic Portal in this time.")
end

-- ------------------------------------------------------------- history --

local LOGS = {
  { "all", "everything" }, { "dungeon", "dungeons" }, { "portal", "portals" }, { "raid", "raids" },
  { "pvp", "battlegrounds" }, { "board", "board contracts" }, { "healer", "Spirit Healer" }, { "drop", "epic loot" },
}

local function resultOf(entry)
  if entry.kind == "portal" then return entry.won and "|cff40ff40won|r" or "|cffff6060lost|r" end
  if entry.done then return "|cff40ff40cleared|r" end
  if entry.kind == "dungeon" or entry.kind == "raid" then
    return entry.all and entry.all > 0 and format("|cff909090%d of %d bosses|r", entry.dead or 0, entry.all)
      or "|cff909090not cleared|r"
  end
  return ""
end

local function buildHistory()
  local page = newView(2)
  local list = UI.Table(page, {
    { "When", x = 8, width = 96 }, { "What", x = 108, width = 206 }, { "", x = 318, width = 84 },
    { "Time", right = 464, width = 58 }, { "Experience", right = 538, width = 72 },
    { "Soul Ashes", right = 614, width = 74 }, { "Shards", right = 668, width = 52 },
    { "Gold", right = 740, width = 70 }, { "Mult.", right = 780, width = 38 },
  }, 0)
  list:SetPoint("TOPLEFT", 0, -18)
  list:SetPoint("BOTTOMRIGHT", 0, 0)
  page:Put(UI.Choice(page, "Show: ", 0, LOGS, function() return view().log end, function(value)
    view().log = value
    page:Refresh()
  end, "What is listed. The last 500 entries of every character are kept."))
  page:Put(UI.Check(page, "Say it in the chat", S.IsChatty, S.SetChatty,
    "A line in the chat after each dungeon, raid and portal: how long it took and what it brought."))

  function page:Refresh(keep)
    if keep then return end          -- a long list, and nobody reads the top of it change
    self:Sync()
    local wanted, found, rows = view().log, {}, {}
    eachEntry(view().period, wanted == "drop" and "drops" or "log", function(entry, char)
      if wanted == "all" or entry.kind == wanted then found[#found + 1] = { entry, char } end
    end)
    sort(found, function(a, b) return a[1].at > b[1].at end)
    for i, pair in ipairs(found) do
      local entry, char = pair[1], pair[2]
      local c = entry.c or {}
      local function amount(key, show)
        local value = S.Value(c, key)
        return value > 0 and show(value) or "-"
      end
      local average, parallel = multiplierOf(c), PARALLEL[entry.kind]
      rows[i] = {
        cells = entry.kind == "drop" and { date(WHEN, entry.at), entry.name, entry.zone or "" } or {
          date(WHEN, entry.at), S.TitleOf(entry) .. ((entry.n or 1) > 1 and " x" .. entry.n or ""), resultOf(entry),
          (c.t or 0) > 0 and S.Time(entry.done or c.t) or "-", amount("xp", S.Short), amount("a", S.Short),
          amount("s", S.Short), amount("in", S.Money), average and percent(average) or "-",
        },
        tip = function(tip)
          local item = entry.kind == "drop" and match(entry.name, "item:[%-%d:]+")
          if item then tip:SetHyperlink(item) else tip:SetText(S.TitleOf(entry, true), 1, 0.82, 0) end
          tip:AddLine(nameOf(char) .. (entry.zone and ", " .. entry.zone or ""), 1, 1, 1)
          if entry.done then tip:AddDoubleLine("Cleared after", S.Time(entry.done), 0.7, 0.7, 0.7, 1, 1, 1) end
          if (c.w or 0) > 0 then tip:AddDoubleLine("On the way there", S.Time(c.w), 0.7, 0.7, 0.7, 1, 1, 1) end
          addAll(tip, c, parallel)
          if parallel and c.t then
            tip:AddLine("Time: played from accepting to turning it in.", 0.7, 0.7, 0.7, true)
          end
        end,
      }
    end
    list:SetData(rows, false, "No entries in this time.")
  end
  return page
end

-- --------------------------------------------------------------- graph --

local RATES = { { "total", "in total" }, { "hour", "in an hour" }, { "sum", "added up" } }
local LINES = { { "one", "one line" }, { "kinds", "by activity" }, { "chars", "by character" }, { "bars", "bars" } }
local GRAY = { 0.62, 0.62, 0.66 }
local AVERAGE = 7           -- days the gray line is the average of
local MANY = #KINDS         -- characters with a line of their own; there are no more colors that stay apart

local function everybody()
  local list = {}
  for _, char in pairs(S.Chars()) do list[#list + 1] = char end
  sort(list, function(a, b) return (a.name or "") < (b.name or "") end)
  return list
end

-- The series of the graph. Each says with values[i] what column i of it was.
local function seriesOf(columns, span, list, key, show)
  local mode, rate, series = view().lines, view().rate, {}
  if mode == "bars" and rate == "hour" then mode = "one" end      -- an hour has no parts that could be added up
  local function add(name, color, pick)
    local values, sum, some = {}, 0, false
    for i, column in ipairs(columns) do
      local c = pick(column, i)
      local value = c and amountOf(c, key, rate == "hour")
      if value and value > 0 then some = true end
      sum = sum + (value or 0)
      if rate == "sum" then value = sum end
      values[i] = value
    end
    if some then
      series[#series + 1] = { name = name, color = color, values = values, sum = sum,
        note = rate ~= "hour" and show(sum) or nil }
    end
  end

  if mode == "chars" then
    for _, char in ipairs(list) do
      local own = span ~= "sessions" and columnsOf(span, { char })
      add(char.name or "?", nil, function(column, i)
        if own then return own[i].c end
        return column.char == char and column.c or nil
      end)
    end
    -- those with the most, in the order of their names, so that a color stays with its character
    sort(series, function(a, b) return a.sum > b.sum end)
    for i = #series, MANY + 1, -1 do series[i] = nil end
    sort(series, function(a, b) return a.name < b.name end)
    for i, one in ipairs(series) do one.color = { KINDS[i][2], KINDS[i][3], KINDS[i][4] } end
  elseif mode == "one" then
    add(metricOf(key)[2], UI.ACCENT, function(column) return column.c end)
    if series[1] and rate ~= "sum" and LAST_DAYS[span] and #columns > 2 * AVERAGE then
      local values, own = {}, series[1].values
      for i = AVERAGE, #columns do
        local sum, count = 0, 0
        for back = i - AVERAGE + 1, i do
          if own[back] then sum, count = sum + own[back], count + 1 end
        end
        values[i] = count > 0 and sum / count or nil
      end
      series[2] = { name = "average of " .. AVERAGE .. " days", color = GRAY, values = values, thin = true }
    end
  else
    for _, kind in ipairs(KINDS) do
      add(S.KINDS[kind[1]], { kind[2], kind[3], kind[4] }, function(column) return column.kind[kind[1]] or {} end)
    end
  end
  return series, mode == "bars"
end

local function buildGraph()
  local page = newView(1)
  local function choice(prefix, choices, key, tip)
    page:Put(UI.Choice(page, prefix, 0, choices, function() return view()[key] end, function(value)
      view()[key] = value
      page:Refresh()
    end, tip))
  end
  choice("Show: ", METRICS, "metric", "What the graph is about.")
  choice("Time: ", SPANS, "span", "A point is an hour, a day or a session.")
  choice("Values: ", RATES, "rate",
    "\"In an hour\" is for one hour played, so a long day does not look better than a short one. \"Added up\" shows how "
      .. "it has grown over the whole time.")
  choice("Style: ", LINES, "lines",
    "One line for everything, a line for each thing you do, or one for each of your characters. Bars are colored by "
      .. "what you did. A click on a name below the graph leaves it out.")
  local summary = page:Status()
  local chart = BE.Charts.New(page, INNER, VIEW + page.y)
  chart:SetPoint("TOPLEFT", 0, page.y)

  function page:Refresh()
    self:Sync()
    local span, rate = view().span, view().rate
    local metric = metricOf(view().metric)
    local key, name, show = metric[1], metric[2], FORMATS[metric[3]]
    local list = view().lines == "chars" and everybody() or chars()
    local columns = columnsOf(span, list)
    local series, bars = seriesOf(columns, span, list, key, show)
    local labels, all, counted, best, bestAt = {}, {}, 0, 0, nil
    for i, column in ipairs(columns) do
      labels[i] = column.label
      S.Merge(all, column.c)
      if (column.c.t or 0) > 0 then counted = counted + 1 end
      local value = amountOf(column.c, key, rate == "hour") or 0
      if value > best then best, bestAt = value, column.title end
    end
    chart:Set({ count = #columns, labels = labels, series = series, bars = bars, show = show,
      isTime = metric[3] == "time", tip = function(tip, i)
        local column = columns[i]
        tip:SetText(column.title, 1, 0.82, 0)
        for _, one in ipairs(series) do
          local value, color = one.values[i], one.color
          if value and (value > 0 or #series == 1) then
            tip:AddDoubleLine(one.name, show(value), color[1], color[2], color[3], 1, 1, 1)
          end
        end
        tip:AddLine(" ")
        addAll(tip, column.c)
      end })
    local total = S.Value(all, key)
    if not bestAt then return summary:SetText("") end
    local text = format("|cff909090All together:|r %s", show(total))
    if key ~= "t" then text = format("%s   |cff909090In an hour:|r %s", text, show(hourly(all, key))) end
    if counted > 1 then
      text = format("%s   |cff909090%s:|r %s", text, span == "sessions" and "A session"
        or HOURS[span] and "An hour with play" or "A day with play", show(total / counted))
    end
    summary:SetText(format("%s   |cff909090Best:|r %s, %s", text, show(best), bestAt))
  end
  return page
end

-- --------------------------------------------------------------- share --
-- One bar for each number, as long as all of it: which part of it came from what you did.

local SHARES = { "t", "xp", "a", "s", "in", "v", "k", "d" }
local SHARE_LEFT, SHARE_WIDTH = 170, 520

local function buildShare()
  local page = newView(2)
  local about = page:Status()
  about:SetText("Which part of everything came from what. Compare with the first bar: what brings a bigger part than it "
    .. "takes of your time pays off.")
  local x = 0
  for _, kind in ipairs(KINDS) do
    local box = page:CreateTexture(nil, "ARTWORK")
    box:SetTexture(kind[2], kind[3], kind[4], 1)
    box:SetSize(10, 10)
    box:SetPoint("TOPLEFT", x, page.y - 3)
    local text = UI.Text(page, "GameFontHighlightSmall")
    text:SetPoint("LEFT", box, "RIGHT", 5, 0)
    text:SetText(S.KINDS[kind[1]])
    x = x + text:GetStringWidth() + 34
  end
  page.y = page.y - 22

  local list = page:Fill(UI.List(page, 48, function(row)
    row.name = UI.Text(row, "GameFontHighlight")
    row.name:SetPoint("LEFT", 10, 0)
    row.sum = UI.Text(row, "GameFontHighlight", "RIGHT")
    row.sum:SetPoint("RIGHT", -10, 0)
    row.parts, row.labels = {}, {}
    for i, kind in ipairs(KINDS) do
      row.parts[i] = row:CreateTexture(nil, "ARTWORK")
      row.parts[i]:SetTexture(kind[2], kind[3], kind[4], 1)
      row.parts[i]:SetHeight(24)
      row.labels[i] = UI.Text(row, "GameFontHighlightSmall", "CENTER")
      row.labels[i]:SetPoint("CENTER", row.parts[i])
    end
    row:SetScript("OnEnter", function(self)
      if not self.item then return end
      GameTooltip:SetOwner(self, "ANCHOR_CURSOR")
      self.item.tip(GameTooltip)
      GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
  end, function(row, item)
    row.name:SetText(item.name)
    row.sum:SetText(item.sum)
    local at = SHARE_LEFT
    for i, part in ipairs(item.parts) do
      local width = part * SHARE_WIDTH
      UI.Show(row.parts[i], width >= 1)
      UI.Show(row.labels[i], width >= 34)
      if width >= 1 then
        row.parts[i]:SetWidth(max(1, width - 1))         -- a gap between two parts
        row.parts[i]:SetPoint("LEFT", at, 0)
        row.labels[i]:SetText(format("%.0f%%", part * 100))
      end
      at = at + width
    end
  end))

  function page:Refresh(keep)
    self:Sync()
    local all, rows = gather(view().period), {}
    for _, key in ipairs(SHARES) do
      local metric, sum, values = metricOf(key), 0, {}
      local show = FORMATS[metric[3]]
      for i, kind in ipairs(KINDS) do
        values[i] = max(0, S.Value(all.kind[kind[1]] or {}, key))
        sum = sum + values[i]
      end
      if sum > 0 then
        local parts = {}
        for i, value in ipairs(values) do parts[i] = value / sum end
        rows[#rows + 1] = { name = (gsub(metric[2], "^%l", string.upper)), sum = show(sum), parts = parts,
          tip = function(tip)
            tip:SetText((gsub(metric[2], "^%l", string.upper)), 1, 0.82, 0)
            for i, kind in ipairs(KINDS) do
              if values[i] > 0 then
                local text = format("%s  |cff909090%.0f%%|r", show(values[i]), parts[i] * 100)
                local c = all.kind[kind[1]]
                if key ~= "t" and S.Span(c) >= ENOUGH then
                  text = format("%s  |cff909090%s/h|r", text, show(hourly(c, key)))
                end
                tip:AddDoubleLine(S.KINDS[kind[1]], text, kind[2], kind[3], kind[4], 1, 1, 1)
              end
            end
          end }
      end
    end
    list:SetData(rows, keep, "Nothing counted in this time.")
  end
  return page
end

-- ---------------------------------------------------------------- week --

local WEEKDAYS = { "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday" }
local DAY_WIDTH, CELL_WIDTH, CELL_HEIGHT = 80, 30, 46

local function buildWeek()
  local page = newView(1)
  local all, metric, best = {}, METRICS[1], 0
  local function amount(row, column)
    local c = all[(row - 1) * 24 + column - 1]
    return c and amountOf(c, metric[1], view().weekRate == "hour"), c
  end
  page:Put(UI.Choice(page, "Show: ", 0, METRICS, function() return view().weekMetric end, function(value)
    view().weekMetric = value
    page:Refresh()
  end, "What the colors stand for."))
  page:Put(UI.Choice(page, "Values: ", 0, { RATES[1], RATES[2] }, function() return view().weekRate end, function(value)
    view().weekRate = value
    page:Refresh()
  end, "\"In an hour\" shows when your time is worth the most, no matter how often you played then."))
  local summary = page:Status()
  local map = BE.Charts.Cells(page, 7, 24, CELL_WIDTH, CELL_HEIGHT, function(tip, row, column)
    local value, c = amount(row, column)
    tip:SetText(format("%s, %d:00 to %d:00", WEEKDAYS[row], column - 1, column), 1, 0.82, 0)
    if not c or (c.t or 0) == 0 then return tip:AddLine("Not played yet.", 0.7, 0.7, 0.7) end
    tip:AddDoubleLine(metric[2] .. (view().weekRate == "hour" and metric[1] ~= "t" and " in an hour" or ""),
      value and FORMATS[metric[3]](value) or "-", 1, 1, 1, 1, 1, 1)
    tip:AddLine(" ")
    addAll(tip, c)
  end)
  map:SetPoint("TOPLEFT", DAY_WIDTH, page.y - 18)
  for row, name in ipairs(WEEKDAYS) do
    local text = UI.Text(page, "GameFontHighlightSmall")
    text:SetPoint("LEFT", map, "TOPLEFT", -DAY_WIDTH, -(row - 0.5) * CELL_HEIGHT + 1)
    text:SetText(name)
  end
  for column = 0, 23, 3 do
    local text = UI.Text(page, "GameFontDisableSmall")
    text:SetPoint("BOTTOMLEFT", map, "TOPLEFT", column * CELL_WIDTH, 4)
    text:SetText(column .. ":00")
  end
  local note = UI.Text(page, "GameFontDisableSmall")
  note:SetPoint("TOPLEFT", map, "BOTTOMLEFT", 0, -8)
  note:SetText("The stronger the color, the more. Every hour you play goes into its place in the week.")

  function page:Refresh()
    self:Sync()
    all, metric, best = {}, metricOf(view().weekMetric), 0
    for _, char in ipairs(chars()) do
      for hour, c in pairs(char.week or {}) do
        all[hour] = all[hour] or {}
        S.Merge(all[hour], c)
      end
    end
    local bestRow, bestColumn
    for row = 1, 7 do
      for column = 1, 24 do
        local value = amount(row, column) or 0
        if value > best then best, bestRow, bestColumn = value, row, column end
      end
    end
    for row = 1, 7 do
      for column = 1, 24 do
        map:Set(row, column, best > 0 and (amount(row, column) or 0) / best or nil)
      end
    end
    summary:SetText(bestRow and format("|cff909090Most:|r %s, %s from %d:00 to %d:00", FORMATS[metric[3]](best),
      WEEKDAYS[bestRow], bestColumn - 1, bestColumn) or "Nothing counted yet.")
  end
  return page
end

-- ------------------------------------------------------------ leveling --

local LAST = 79             -- the last level that ends
local LIST = 290
local LEVELS = { { "until", "until a level" }, { "each", "for each level" } }
local QUICK = { KINDS[3][2], KINDS[3][3], KINDS[3][4] }         -- the fastest, green

-- Seconds the run took for a level. nil: not reached, or not seen from its start.
local function levelTime(run, level, isNow)
  if run.part == level then return nil end
  if isNow and level == run.top and level <= LAST then return (run.c.t or 0) - (run.mark or 0) end
  return run.lv[level]
end

-- [level] = seconds played until the run was there
local function reachedAt(run)
  local list, sum = { [run.from] = 0 }, 0
  for level = run.from, LAST do
    if not run.lv[level] then break end
    sum = sum + run.lv[level]
    list[level + 1] = sum
  end
  return list
end

local function buildLeveling()
  local page = newView(1)
  page:Put(UI.Choice(page, "Time: ", 0, LEVELS, function() return view().levels end, function(value)
    view().levels = value
    page:Refresh(true)
  end, "How long you had played when you reached a level, or how long each level took by itself."))
  page:Break()
  local selected
  local list = UI.Table(page, { { "Run", x = 8, width = 180 }, { "Time played", right = 268, width = 80 } }, 0)
  list:SetPoint("TOPLEFT", 0, -18)
  list:SetPoint("BOTTOMLEFT", 0, 0)
  list:SetWidth(LIST)
  local title = UI.Text(page, "GameFontNormal")
  title:SetPoint("TOPLEFT", LIST + 10, -2)
  local facts = UI.Text(page, "GameFontHighlightSmall")
  facts:SetPoint("TOPLEFT", LIST + 10, -20)
  facts:SetWidth(INNER - LIST - 10)
  facts:SetHeight(28)
  facts:SetJustifyV("TOP")
  local chart = BE.Charts.New(page, INNER - LIST - 10, VIEW - 107)
  chart:SetPoint("TOPLEFT", LIST + 10, -52)
  local columns, step = {}, (INNER - LIST - 80) / 8
  local note = UI.Text(page, "GameFontDisableSmall")
  note:SetPoint("TOPLEFT", LIST + 10, 47 - VIEW)
  note:SetText("Levels\nThis run\nAverage")
  note:SetSpacing(3)
  for i = 1, 8 do
    columns[i] = UI.Text(page, "GameFontHighlightSmall", "RIGHT")
    columns[i]:SetPoint("TOPRIGHT", page, "TOPLEFT", LIST + 80 + i * step, 47 - VIEW)
    columns[i]:SetSpacing(3)
  end

  function page:Refresh(keep)
    self:Sync()
    local runs, rows = {}, {}
    for _, char in ipairs(chars()) do
      for _, run in ipairs(char.runs) do runs[#runs + 1] = { run, char } end
      runs[#runs + 1] = { char.run, char, true }
    end
    sort(runs, function(a, b) return a[1].at > b[1].at end)
    local shown
    for _, one in ipairs(runs) do
      if one[1] == selected then shown = one end
    end
    shown = shown or runs[1]
    for i, one in ipairs(runs) do
      local run, char, isNow = one[1], one[2], one[3]
      rows[i] = {
        cells = { format("%s%s, %d to %d%s", one == shown and "|cffffd100>|r " or "", UI.ClassName(char.name, run.class),
          run.from, run.top, isNow and " (now)" or ""), S.Time(run.done or run.c.t or 0) },
        click = function()
          selected = run
          page:Refresh(true)
        end,
        tip = function(tip)
          tip:SetText(format("Level %d to %d", run.from, run.top), 1, 0.82, 0)
          tip:AddLine(date(WHEN, run.at) .. (run.e and " to " .. date(WHEN, run.e) or ""), 1, 1, 1)
          addAll(tip, run.c)
          UI.Hint("Click: show this run")
        end,
      }
    end
    list:SetData(rows, keep, "No runs yet.")

    -- every level: this run, the average of the others that have seen all of it, and the fastest of all
    local sums, counts, fastest = {}, {}, {}
    for _, one in ipairs(runs) do
      for level = 1, LAST do
        local seconds = levelTime(one[1], level)
        if seconds and one ~= shown then
          sums[level], counts[level] = (sums[level] or 0) + seconds, (counts[level] or 0) + 1
        end
        if seconds and (not fastest[level] or seconds < fastest[level]) then fastest[level] = seconds end
      end
    end
    local run, char, isNow = shown[1], shown[2], shown[3]
    local each, count = view().levels == "each", 0
    local own, average, quickest, reached = {}, {}, {}, reachedAt(run)
    for level = 1, LAST do
      if each then
        own[level], average[level] = levelTime(run, level, isNow), counts[level] and sums[level] / counts[level]
        quickest[level] = fastest[level]
      end
    end
    if not each then
      -- only runs that began where this one did can be compared; the average only of those that went at least as far
      own = reached
      local far = {}
      for _, one in ipairs(runs) do
        if one ~= shown and one[1].from == run.from and one[1].top >= run.top and not one[1].part then
          count = count + 1
          far[count] = reachedAt(one[1])
        end
      end
      for level = run.from, LAST + 1 do
        local sum, all = 0, count > 0
        for _, other in ipairs(far) do
          if other[level] then
            sum = sum + other[level]
            if not quickest[level] or other[level] < quickest[level] then quickest[level] = other[level] end
          else
            all = false
          end
        end
        if all then average[level] = sum / count end
      end
    end
    local labels = {}
    for level = 10, 80, 10 do labels[level] = level end
    local series = { { name = "This run", color = UI.ACCENT, values = own } }
    if next(average) then
      series[#series + 1] = { name = "Average of the others", color = GRAY, values = average, thin = true }
    end
    if next(quickest) and (each and #runs or count) > 1 then       -- of a single other run it is the same line
      series[#series + 1] = { name = "Fastest", color = QUICK, values = quickest, thin = true }
    end
    chart:Set({ count = each and LAST or LAST + 1, labels = labels, all = true, series = series, show = S.Time,
      isTime = true, empty = "The time of each level shows up here once you gain one.", tip = function(tip, level)
        tip:SetText("Level " .. level, 1, 0.82, 0)
        for _, one in ipairs(series) do
          local value = one.values[level]
          tip:AddDoubleLine(one.name, value and S.Time(value) or "-", one.color[1], one.color[2], one.color[3], 1, 1, 1)
        end
        if run.part == level then tip:AddLine("Not seen from its start.", 0.7, 0.7, 0.7) end
        local other = each and reached[level + 1] or not each and levelTime(run, level, isNow)
        if other then
          tip:AddDoubleLine(each and format("Level %d reached after", level + 1) or "This level took", S.Time(other),
            0.7, 0.7, 0.7, 1, 1, 1)
        end
      end })

    for i = 1, 8 do
      local first, last = max(1, (i - 1) * 10), i * 10 - 1
      local mine, others, complete = 0, 0, true
      for level = first, last do
        mine = mine + (levelTime(run, level, isNow) or 0)
        if counts[level] then others = others + sums[level] / counts[level] else complete = false end
      end
      columns[i]:SetText(format("|cff909090%d - %d|r\n%s\n|cff909090%s|r", first, last, mine > 0 and S.Time(mine) or "-",
        complete and S.Time(others) or "-"))
    end
    local c = run.c
    title:SetText(format("%s, level %d to %d%s", UI.ClassName(char.name, run.class), run.from, run.top,
      run.done and " in " .. S.Time(run.done) or ""))
    facts:SetText(format("%s played in all since %s. %s experience in an hour, %s kills, %d deaths, %d dungeons, "
      .. "%d portals, %s Soul Ashes.",
      S.Time(c.t or 0), date(WHEN, run.at), S.Short(hourly(c, "xp")), S.Short(c.k or 0), c.d or 0, c.dn or 0, c.p or 0,
      S.Short(c.a or 0)))
  end
  return page
end

-- ------------------------------------------------------------- records --

local RECORDS = {
  { head = "In one hour", key = "hour" }, { head = "In one day", key = "day" },
  { head = "In one dungeon, raid or portal", key = "one" },
}
local RECORDED = { { "a", "Soul Ashes", "number" }, { "s", "Soul Shards", "number" }, { "xp", "Experience", "number" },
  { "in", "Gold earned", "gold" }, { "k", "Kills", "number" } }

local function buildRecords()
  local page = UI.Page(root, TOP)
  local list = UI.Table(page, {
    { "", x = 8, width = 264 }, { "Record", right = 376, width = 100 }, { "When", x = 398, width = 104 },
    { "Who", x = 508, width = 110 }, { "Where", x = 624, width = 158 },
  }, 0)
  list:SetPoint("TOPLEFT", 0, -18)
  list:SetPoint("BOTTOMRIGHT", 0, 0)

  function page:Refresh(keep)
    local rows, all = {}, chars()
    local function head(text) rows[#rows + 1] = { head = true, cells = { text } } end
    local function put(label, value, at, char, where)
      rows[#rows + 1] = { cells = { "   " .. label, value or "-", at and date(WHEN, at) or "",
        char and nameOf(char) or "", where or "" } }
    end
    local function record(label, key, show)
      local best, owner
      for _, char in ipairs(all) do
        local one = char.best[key]
        if one and (not best or one.v > best.v) then best, owner = one, char end
      end
      if best then put(label, show(best.v), best.at, owner, best.what) else put(label) end
    end
    for _, group in ipairs(RECORDS) do
      head(group.head)
      for _, one in ipairs(RECORDED) do record(one[2], group.key .. "." .. one[1], FORMATS[one[3]]) end
    end

    head("More")
    record("Highest Soul Ash multiplier", "multiplier", percent)
    record("Longest session", "session", S.Time)
    local quickest, owner
    for _, char in ipairs(all) do
      local function look(run)
        if run.done and run.from == 1 and not run.part and (not quickest or run.done < quickest.done) then
          quickest, owner = run, char
        end
      end
      for _, run in ipairs(char.runs) do look(run) end
      look(char.run)
    end
    if quickest then
      put("Level 1 to 80", S.Time(quickest.done), quickest.at, owner)
    else
      put("Level 1 to 80")
    end

    local clears, found = {}, {}
    for _, char in ipairs(all) do
      for key, place in pairs(char.places) do
        if place.best then
          local old = found[key]
          if not old then
            old = { place = place, char = char }
            found[key] = old
            clears[#clears + 1] = old
          elseif place.best < old.place.best then
            old.place, old.char = place, char
          end
        end
      end
    end
    if #clears > 0 then head("Fastest clears") end
    sort(clears, function(a, b)
      if a.place.name ~= b.place.name then return a.place.name < b.place.name end
      return (a.place.tier or 0) < (b.place.tier or 0)
    end)
    for _, one in ipairs(clears) do
      put(S.TitleOf(one.place), S.Time(one.place.best), one.place.bestAt, one.char)
    end
    list:SetData(rows, keep)
  end
  return page
end

-- ------------------------------------------------------------ auctions --

local SHOWN = { { "traded", "what you traded" }, { "prices", "every price" } }
local COURSES = { session = 30, today = 30, week = 7, month = 30, all = 90 }       -- days in the graph
local ROWS = 238                    -- the height of the list
local MOST = 500                    -- items in it
local PAID = { KINDS[2][2], KINDS[2][3], KINDS[2][4] }
local GOT = { KINDS[3][2], KINDS[3][3], KINDS[3][4] }

-- What one piece has cost, and what one has brought.
local function paidFor(c) return (c.bn or 0) > 0 and c.bg / c.bn or nil end
local function gotFor(c) return (c.sn or 0) > 0 and (c.sg - (c.su or 0)) / c.sn or nil end

-- What the pieces that were sold had cost. ever: the same counters for all time, for they may have been bought long
-- before. Who has sold more than was bought has found or made the rest.
local function costOf(c, ever)
  local each = ever and paidFor(ever)
  if not each or not c.sn then return 0 end
  return c.sn * min(1, ever.bn / max(1, ever.sn or 0)) * each
end

-- nil if nothing was sold or posted: what was only bought is no loss.
local function profitOf(c, ever)
  if not c.sa and not c.d then return nil end
  return (c.sg or 0) - (c.d or 0) - costOf(c, ever)
end

local function buildAuctions()
  local T = BE.Trade
  local page = newView(2)
  local terms, sortBy, down = {}, nil, true
  local rows, selected, facts = {}, nil, ""
  page:Put(UI.Choice(page, "Show: ", 0, SHOWN, function() return view().auctions end, function(value)
    view().auctions, sortBy, down = value, nil, true
    page:Refresh()
  end, "The items you bought and sold, or every item with a price. Prices come in whenever you search or scan at the "
    .. "auction house."))
  page:Put(UI.EditBox(page, 0, "Search an item", function(text)
    terms = BE.ParseSearch(text)
    BE.Once("stats.auctions", 0.2, function() page:Refresh() end)
  end), 2)
  local summary = page:Status()

  local keys = { "name", "bn", "paid", "sn", "got", "profit", "price", "ago", "change" }
  local list = UI.Table(page, {
    { "Item", x = 8, width = 206 }, { "Bought", right = 268, width = 50 },
    { "Paid each", right = 348, width = 76, tip = "What one piece has cost you on average." },
    { "Sold", right = 400, width = 48 },
    { "Got each", right = 480, width = 76, tip = "What one piece has brought you, after the cut of the auction house. "
      .. "The deposit you got back is in it." },
    { "Profit", right = 562, width = 78, tip = "What you got, less the deposits and what the pieces you sold had cost "
      .. "you. Pieces you found or made cost nothing here." },
    { "Price", right = 640, width = 74, tip = "The lowest price of the last day it was seen." },
    { "Seen", right = 706, width = 62 },
    { "Change", right = 780, width = 68, tip = "Against a week before." },
  }, page.y, function(i)
    local key = keys[i]
    if sortBy == key then down = not down else sortBy, down = key, key ~= "name" and key ~= "ago" end
    page:Refresh()
  end)
  list:SetPoint("TOPLEFT", 0, page.y - 18)
  list:SetSize(INNER, ROWS)
  local below = page.y - 18 - ROWS - 8
  local title = UI.Text(page, "GameFontHighlightSmall")
  title:SetPoint("TOPLEFT", 0, below)
  title:SetWidth(INNER)
  title:SetHeight(12)
  local chart = BE.Charts.New(page, INNER, VIEW + below - 18)
  chart:SetPoint("TOPLEFT", 0, below - 18)

  -- { key, name, id, c = its counters, ever = those of all time, and what is in the columns }
  local function collect()
    local trades, ever = gather(view().period).trade, gather("all").trade
    rows = {}
    local function put(row, name)
      row.c, row.ever = trades[name] or {}, ever[name]
      row.bn, row.paid, row.sn, row.got = row.c.bn, paidFor(row.c), row.c.sn, gotFor(row.c)
      row.profit = profitOf(row.c, row.ever)
      rows[#rows + 1] = row
    end
    if view().auctions == "prices" then
      local names = {}
      for name in pairs(trades) do names[name:lower()] = name end
      for _, row in ipairs(T.List(terms)) do put(row, names[row.key] or row.name) end
      facts = format("%s with a price. More come in whenever you search or scan at the auction house.",
        BE.Count(#rows, "item"))
      return
    end
    local paid, got, bought, sold, deposits, profit = 0, 0, 0, 0, 0, 0
    for name, c in pairs(trades) do
      if BE.HasAll(name:lower(), terms) then
        put(T.Latest(name:lower()) or { key = name:lower(), name = name }, name)
        paid, got, deposits = paid + (c.bg or 0), got + (c.sg or 0), deposits + (c.d or 0)
        bought, sold, profit = bought + (c.ba or 0), sold + (c.sa or 0), profit + (rows[#rows].profit or 0)
      end
    end
    facts = #rows == 0 and "" or format("Bought in %d auctions for %s. Sold %d for %s. Deposits %s. Profit %s.", bought,
      S.Money(paid), sold, S.Money(got), S.Money(deposits), S.Money(profit))
  end

  local function order()
    -- without a choice: what moved the most gold, or by name
    local all = view().auctions == "prices"
    local function rank(row)
      if sortBy then return row[sortBy] end
      return (row.c.bg or 0) + (row.c.sg or 0) + (row.c.d or 0)
    end
    sort(rows, function(a, b)
      if sortBy == "name" or all and not sortBy then
        if a.name == b.name then return a.key < b.key end
        if sortBy and down then return a.name > b.name end
        return a.name < b.name
      end
      local x, y = rank(a), rank(b)
      if x == y then return a.key < b.key end
      if not x or not y then return x ~= nil end           -- those without a number come last
      if down then return x > y end
      return x < y
    end)
  end

  local function addTrade(tip, row)
    local c = row.c
    local function line(label, text) tip:AddDoubleLine(label, text, 0.7, 0.7, 0.7, 1, 1, 1) end
    local function auctions(count) return BE.Count(count, "auction") end
    if c.ba then line("Bought", format("%s, %d for %s", auctions(c.ba), c.bn or 0, S.Money(c.bg or 0))) end
    if c.pa then line("Posted", format("%s, %d in all", auctions(c.pa), c.pn or 0)) end
    if c.sa then
      line("Sold", format("%s, %s for %s", auctions(c.sa), c.sn or "?", S.Money(c.sg or 0)))
      if c.su then tip:AddLine("How many pieces some of them had is not known.", 0.7, 0.7, 0.7, true) end
    end
    if c.d then line("Deposits", S.Money(c.d)) end
    local cost = costOf(c, row.ever)
    if cost > 0 then line("What the sold ones had cost", S.Money(cost)) end
    T.AddLines(tip, row.key)
  end

  local function draw(row)
    if not row then
      title:SetText("")
      return chart:Set({ count = 1, labels = {}, series = {},
        empty = "Buy, sell or search something at the auction house, then its prices show up here." })
    end
    local days = COURSES[view().period]
    local prices, old = T.Course(row.key, days)
    local paid, got, labels, traded = {}, {}, {}, {}
    for i = 1, days do
      local at, c = T.TimeOf(days, i), {}
      for _, char in ipairs(chars()) do
        local day = char.days[S.DayOf(at)]
        if day and day.trade and day.trade[row.name] then S.Merge(c, day.trade[row.name]) end
      end
      labels[i], traded[i], paid[i], got[i] = date("%b %d", at), c, paidFor(c), gotFor(c)
    end
    local series = {}
    local function add(name, color, values)
      if next(values) then series[#series + 1] = { name = name, color = color, values = values } end
    end
    add("Lowest price", UI.ACCENT, prices)
    add("You paid", PAID, paid)
    add("You got", GOT, got)
    local low, high, average, count = T.Range(row.key, days)
    title:SetText(format("|cffffd100%s|r%s", row.name, count > 0 and format("   %s to %s in %d days, on average %s",
      S.Money(low), S.Money(high), days, S.Money(average)) or ""))
    local function addDay(tip, i)
      local c = traded[i]
      local function line(label, text) tip:AddDoubleLine(label, text, 0.7, 0.7, 0.7, 1, 1, 1) end
      tip:SetText(date("%A, %b %d", T.TimeOf(days, i)), 1, 0.82, 0)
      if prices[i] then line("Lowest price", S.Money(prices[i])) end
      if prices[i] and old[i] > 0 then
        tip:AddLine(format("Not looked up on this day: it is from %s before.", BE.Count(old[i], "day")), 0.7, 0.7, 0.7, true)
      end
      if paid[i] then line("You paid", format("%s each for %d", S.Money(paid[i]), c.bn)) end
      if got[i] then line("You got", format("%s each for %d", S.Money(got[i]), c.sn)) end
    end
    chart:Set({ count = days, labels = labels, series = series, show = S.Money, tip = addDay,
      empty = "No price in this time. Search the item at the auction house, or scan its prices." })
  end

  local function seen(row)
    if not row.ago then return "-" end
    return row.ago == 0 and "today" or BE.Count(row.ago, "day")
  end

  local function paint(keep)
    local lines, shown = {}, nil
    for _, row in ipairs(rows) do
      if row.key == selected then shown = row end
    end
    shown = shown or rows[1]
    for i = 1, min(#rows, MOST) do
      local row = rows[i]
      local profit = row.profit
      lines[i] = {
        cells = { (row == shown and "|cffffd100>|r " or "") .. row.name, row.bn and S.Short(row.bn) or "-",
          row.paid and S.Money(row.paid) or "-", row.sn and S.Short(row.sn) or "-", row.got and S.Money(row.got) or "-",
          profit and (profit < 0 and "|cffff6060" or "|cff40ff40") .. S.Money(profit) .. "|r" or "-",
          row.price and S.Money(row.price) or "-", seen(row), row.change and percent(row.change) or "-" },
        click = function()
          PlaySound("igMainMenuOptionCheckBoxOn")
          selected = row.key
          paint(true)
        end,
        tip = function(tip)
          if row.id then tip:SetHyperlink("item:" .. row.id) else tip:SetText(row.name, 1, 0.82, 0) end
          addTrade(tip, row)
          UI.Hint("Click: how its price went")
        end,
      }
    end
    summary:SetText(facts .. (#rows > MOST and format(" The first %d are listed, search for the others.", MOST) or ""))
    for i, head in ipairs(list.heads) do
      local active = keys[i] == sortBy
      head.text:SetTextColor(1, active and 1 or 0.82, active and 1 or 0)
    end
    list:SetData(lines, keep, #terms > 0 and "Nothing found." or view().auctions == "prices" and "No price yet."
      or "Nothing bought or sold at the auction house in this time.")
    draw(shown)
  end

  function page:Refresh(keep)
    self:Sync()
    if keep and view().auctions == "prices" then return end       -- a long list, and a gain does not change it
    collect()
    order()
    paint(keep)
  end
  return page
end

-- --------------------------------------------------------------- raids --
-- What every character has looted this week: a line for each of them, a column for each raid. It comes from Raids.lua.

local RAID_ROW = 24                 -- the height of a line
local RAID_NAME, RAID_SUM = 150, 62 -- the room in it for the character, and at its end for the sum
local NARROW = 36                   -- a column with less room only says how many bosses are looted, not of how many
local LOOTED = "|TInterface\\RaidFrame\\ReadyCheck-Ready:14:14|t"

local function buildRaids()
  local R, C = BE.Raids, BE.Chars
  local page = newView(0)
  local facts = page:Status(2)
  local top = page.y
  local items = {}                  -- { char, of = { [raid] = an entry of R.Of() }, known, looted, total }
  local raids, width = {}, 0        -- the columns, and how wide each is
  local heads = {}

  local function showTip(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    self.fill(GameTooltip, self)
    GameTooltip:Show()
  end
  local function hideTip() GameTooltip:Hide() end
  local function hover(frame, fill)
    frame.fill = fill
    frame:SetScript("OnEnter", showTip)
    frame:SetScript("OnLeave", hideTip)
  end
  local function hint(tip) UI.Hint("Click: show it on the page \"Characters\"", tip) end

  local function stateOf(one)
    if one.left == 0 then return LOOTED end
    if one.left == one.total then return "|cff909090-|r" end
    local looted = one.total - one.left
    return "|cffffd100" .. (width < NARROW and looted or looted .. "/" .. one.total) .. "|r"
  end

  local function missing(char)
    return char == C.Mine() and "The server has not said it yet." or "Log in once with this character to see its raids."
  end

  local function fixedHead(text, justify)
    local head = UI.Text(page, "GameFontNormalSmall", justify)
    head:SetHeight(16)
    head:SetText(text)
    return head
  end
  fixedHead("Character"):SetPoint("TOPLEFT", 11, top)
  fixedHead("Bosses", "RIGHT"):SetPoint("TOPRIGHT", page, "TOPLEFT", INNER - 22, top)

  local function headOf(i)
    local head = heads[i]
    if head then return head end
    head = CreateFrame("Frame", nil, page)
    head:SetHeight(16)
    head:EnableMouse(true)
    head.text = UI.Text(head, "GameFontNormalSmall", "CENTER")
    head.text:SetAllPoints()
    hover(head, function(tip)
      local raid = raids[i]
      tip:SetText(raid.name, 1, 0.82, 0)
      if raid.ilvl then tip:AddLine("Item level " .. raid.ilvl .. " on Normal", 1, 1, 1) end
      for _, item in ipairs(items) do
        if item.of[raid] then
          tip:AddDoubleLine(nameOf(item.char), R.State(item.of[raid]), 1, 1, 1, 1, 1, 1)
        end
      end
    end)
    heads[i] = head
    return head
  end

  local function createCell(row)
    local cell = CreateFrame("Button", nil, row)
    cell:SetHeight(RAID_ROW)
    cell:SetHighlightTexture("Interface\\Buttons\\WHITE8X8")
    cell:GetHighlightTexture():SetVertexColor(1, 1, 1, 0.12)
    cell.text = UI.Text(cell, "GameFontHighlightSmall", "CENTER")
    cell.text:SetPoint("CENTER")
    cell:SetScript("OnClick", function(self) BE.CharactersPage.ShowRaids(self.char) end)
    hover(cell, function(tip, self)
      R.FillRaid(tip, self.char, self.raid, self.raid.name .. ", " .. nameOf(self.char))
      hint(tip)
    end)
    return cell
  end

  page.y = top - 18
  local list = page:Fill(UI.List(page, RAID_ROW, function(row)
    row.name = UI.Text(row, "GameFontHighlightSmall")
    row.name:SetPoint("LEFT", 8, 0)
    row.name:SetSize(RAID_NAME - 12, 12)
    row.note = UI.Text(row, "GameFontDisableSmall")
    row.note:SetPoint("LEFT", RAID_NAME + 8, 0)
    row.sum = UI.Text(row, "GameFontHighlightSmall", "RIGHT")
    row.sum:SetPoint("RIGHT", -8, 0)
    row.cells = {}
    row:SetScript("OnClick", function(self) BE.CharactersPage.ShowRaids(self.item.char) end)
    hover(row, function(tip, self)
      local char = self.item.char
      tip:SetText(nameOf(char), 1, 0.82, 0)
      if self.item.known then R.Fill(tip, char) else tip:AddLine(missing(char), 0.7, 0.7, 0.7, true) end
      hint(tip)
    end)
  end, function(row, item)
    row.name:SetText(UI.ClassIcon(item.char.class, 12) .. " " .. nameOf(item.char))
    row.note:SetText(item.known and "" or missing(item.char))
    row.sum:SetText(item.known and item.looted .. "/" .. item.total or "")
    for i = 1, max(#raids, #row.cells) do
      local cell, raid = row.cells[i], raids[i]
      if not cell then
        cell = createCell(row)
        row.cells[i] = cell
      end
      local one = raid and item.of[raid]
      UI.Show(cell, one)
      if one then
        cell.char, cell.raid = item.char, raid
        cell:SetWidth(width)
        cell:SetPoint("LEFT", RAID_NAME + (i - 1) * width, 0)
        cell.text:SetText(stateOf(one))
      end
    end
  end))

  -- Returns how many characters are too low for raids.
  local function collect()
    local open, low, mine = {}, 0, C.Mine()
    items, raids = {}, {}
    for _, char in pairs(C.All()) do
      local found = R.Of(char)
      if found or (char.level or 0) >= R.LEVEL then
        local item = { char = char, of = {}, known = found ~= nil, looted = 0, total = 0 }
        for _, one in ipairs(found or {}) do
          item.of[one.raid], open[one.raid] = one, true
          item.looted, item.total = item.looted + one.total - one.left, item.total + one.total
        end
        items[#items + 1] = item
      else
        low = low + 1
      end
    end
    for _, raid in ipairs(R.All()) do
      if open[raid] then raids[#raids + 1] = raid end
    end
    -- the one that is played first, the others by name
    sort(items, function(a, b)
      if (a.char == mine) ~= (b.char == mine) then return a.char == mine end
      local x, y = a.char.name or "", b.char.name or ""
      if x == y then return (a.char.realm or "") < (b.char.realm or "") end
      return x < y
    end)
    return low
  end

  local function factsText(low)
    if #items == 0 then return "" end
    local looted, total, active = 0, 0, 0
    for _, item in ipairs(items) do
      looted, total = looted + item.looted, total + item.total
      if item.looted > 0 then active = active + 1 end
    end
    local reset = C.Reset()
    local left = reset - time()
    return format("|cff909090This week:|r %d of %d bosses looted, by %d of %s.   |cff909090All of them are back:|r "
      .. "%s, in %s\n|cff909090A check mark: every boss is looted. A number: how many of them are. A dash: none yet.%s|r",
      looted, total, active, BE.Count(#items, "character"), date("%A, %H:%M", reset),
      left >= 86400 and format("%d d %d h", floor(left / 86400), floor(left % 86400 / 3600)) or S.Time(left),
      low > 0 and format(" %d below level %d %s left out.", low, R.LEVEL, low == 1 and "is" or "are") or "")
  end

  function page:Refresh(keep)
    local low = collect()
    facts:SetText(factsText(low))
    width = floor((INNER - 17 - RAID_NAME - RAID_SUM) / max(1, #raids))
    for i = 1, max(#raids, #heads) do
      local head = headOf(i)
      UI.Show(head, raids[i])
      if raids[i] then
        head.text:SetText(R.Short(raids[i]))
        head:SetWidth(width)
        head:SetPoint("TOPLEFT", 3 + RAID_NAME + (i - 1) * width, top)
      end
    end
    list:SetData(items, keep, format("No character of level %d yet.", R.LEVEL))
  end

  C.OnChange(function()
    if page:IsVisible() then page:Refresh(true) end
  end)
  return page
end

-- ---------------------------------------------------------------- page --

-- period: it is about a time that can be chosen; everybody: it always shows all characters.
local VIEWS = {
  { "Overview", buildOverview, period = true }, { "Graph", buildGraph }, { "Share", buildShare, period = true },
  { "Week", buildWeek }, { "Compare", buildCompare, period = true }, { "Portals", buildPortals, period = true },
  { "History", buildHistory, period = true }, { "Leveling", buildLeveling }, { "Records", buildRecords },
  { "Auctions", buildAuctions, period = true }, { "Raids", buildRaids, everybody = true },
}

StaticPopupDialogs["BETTEREBON_STATS_FORGET"] = {
  text = "Delete all statistics of %s? They cannot be brought back.",
  button1 = YES, button2 = NO,
  OnAccept = function(_, key)
    S.Forget(key)
    readWho()
    G.Refresh()
  end,
  timeout = 0, whileDead = 1, hideOnEscape = 1,
}

function G.Refresh(keep)
  if not root or not root:IsShown() or not S.Mine() then return end
  S.Update()
  whoButton:Sync()
  periodButton:Sync()
  UI.Show(forgetButton, who ~= "me" and who ~= "all" and not VIEWS[current].everybody)
  views[current]:Refresh(keep)
end

local function live() G.Refresh(true) end

local function onGain() BE.Once("stats.live", LIVE, live) end

local function open(number)
  if current then views[current]:Hide() end
  if not views[number] then views[number] = VIEWS[number][2]() end
  current, view().tab = number, number
  tabs:Select(number)
  UI.Show(whoButton, not VIEWS[number].everybody)
  UI.Show(periodButton, VIEWS[number].period)
  views[number]:Show()
  G.Refresh()
end

function G.Open(name)
  for i, info in ipairs(VIEWS) do
    if info[1] == name then return open(i) end
  end
end

-- The views are pages of their own, so what is around them lies over the whole area.
function G.BuildPage(parent, top)
  root = CreateFrame("Frame", nil, parent)
  root:SetAllPoints()
  root.foot, root.inner = parent.foot, parent.inner
  root:Hide()
  local labels, first, second = {}, top, top + TABS
  for i, info in ipairs(VIEWS) do labels[i] = info[1] end
  tabs = UI.Tabs(root, first, INNER, labels, open)
  forgetButton = UI.Button(root, "Delete statistics", 120, function()
    local char = S.Chars()[who]
    if not char then return end
    local dialog = StaticPopup_Show("BETTEREBON_STATS_FORGET", char.name or "?")
    if dialog then dialog.data = who end
  end)
  forgetButton:SetPoint("TOPRIGHT", -UI.PAD, -14)         -- beside the name of the page
  UI.Tip(forgetButton, "Delete statistics",
    "Everything that was counted for the chosen character, for example after you have deleted the character itself.",
    "Click: delete them, it asks before")
  -- the first two columns of the grid of the views
  local cell = floor((INNER - 4 * UI.GAP) / 5)
  whoButton = UI.Choice(root, "Who: ", cell, WHO, function() return who end, function(value)
    who = value
    G.Refresh()
  end, "This character, all of them together, or another one. Each is in here once you have played it with this version "
    .. "of BetterEbon.")
  whoButton:SetPoint("TOPLEFT", UI.PAD, -second)
  periodButton = UI.Choice(root, "Time: ", cell, PERIODS, function() return view().period end, function(value)
    view().period = value
    G.Refresh()
  end, "A session goes on over a /reload and a short break.")
  periodButton:SetPoint("TOPLEFT", UI.PAD + cell + UI.GAP, -second)

  function root:OnOpen()
    if S.Mine() then readWho() end
    S.Changed = onGain
  end
  function root:OnClose()
    S.Changed = nil
    BE.Cancel("stats.live")
  end
  function root:Refresh()
    if S.Mine() then open(VIEWS[view().tab] and view().tab or 1) end
  end
  return root
end
