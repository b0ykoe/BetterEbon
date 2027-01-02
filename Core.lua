-- BetterEbon - core: saved settings, events, timers and the frame-budget worker.
--
-- Performance rules every module follows:
--   * nothing polls. Work starts from a game event or a click; bursts of the same event are
--     merged into one run (BE.Once).
--   * the timer and worker frames are hidden (no OnUpdate at all) while there is nothing to do.
--   * anything that touches more than a handful of objects goes through BE.Work, which stops
--     after a few milliseconds and carries on in the next frame.

local ADDON, BE = ...
_G.BetterEbon = BE

local pairs, type, next, xpcall, tremove = pairs, type, next, xpcall, table.remove
local GetTime, debugprofilestop = GetTime, debugprofilestop

-- Written here and not read from the .toc: the client keeps the .toc it saw at its start, so
-- after a /reload it would name a version that is not the one running.
BE.version = "1.39.0"

-- ------------------------------------------------------------- settings --

local DEFAULTS = {
  setup = { open = false, step = 1,            -- the window of Setup.lua: still to be answered, and where it is
    twinks = true,           -- it also comes up for each new character
    new = {} },              -- [character - realm] = true: a new one that has not answered yet
  side = {                   -- SideWindow.lua
    x = 20, top = 240,       -- its upper left corner from the middle of the left edge: below the player's portrait
    scale = 0.9,             -- the same as UI.ASIDE
    names = true,            -- on its tabs; false = only icons
    long = {},               -- [tab] = how high the player has made it
    chars = {} },            -- [character - realm] = { shown = nil as long as nothing is decided, tab = the last one }
  minimap = { hide = false, angle = 200 },
  board = {
    enabled = false,         -- master switch: nothing is accepted before the player turns it on
    mode = "auto",           -- "auto" = current instance / area, "custom" = only checked contracts
    instance = true,
    instanceRepeat = true,
    instanceDelay = 5,       -- seconds in an instance before its contracts are accepted
    contractOnly = true,     -- with a Spirit Healer's contract for a dungeon: leave those of other dungeons alone
    instanceLeave = "ask",   -- "ask" | "abandon" | "keep"
    leaveDelay = 10,         -- seconds after leaving an instance before that happens, sooner with a new search
    area = true,
    areaRepeat = true,
    areaLeave = "keep",
    areaGrounded = true,     -- do not collect every zone flown over
    areaRange = 400,         -- yards from the player to the contract's camp; 0 = the whole zone
    alsoCustom = false,      -- auto mode: take the checked contracts too
    customRepeat = true,
    complete = true,
    completeAll = true,
    chat = true,
    custom = {},             -- [questId] = title
  },
  contract = { bar = true, x = 0, y = -80 },   -- the bar of ContractRun.lua: shown, and its place from the top
  limit = { bar = true, x = 0, y = -54,        -- the same for DungeonLimit.lua
    check = true,            -- before a reset: name those of the group who are still in a dungeon
    tell = false },          -- after it: tell the group what was reset
  portals = { bar = false, x = 0, y = -136,    -- and for Portals.lua
    map = true },            -- its marks on the world map
  bank = {                   -- what was in the server's own banks when they were last open, see Bank.lua
    own = {},                -- [character - realm][item id] = how many are in the Extended Bank
    warband = {},            -- [realm][item id] = how many are in the Warband Bank
    affixes = {},            -- [key of one of these two][item id][random enchantment] = how many of them carry it
  },
  craft = {                  -- the list of CraftList.lua beside the profession window
    list = true,
    wish = {},               -- [character - realm] = the recipes on the wishlist
  },
  tree = { enabled = true, descriptions = true, list = true, prebuild = true,
    mine = true, ready = false, started = false, learned = false, kept = true,    -- the rings around nodes, see
    shard = false, essence = false, artisan = false,                              -- RINGS in SkillTree.lua
    found = true, foundKept = true, flash = true, dim = true, pulse = true,       -- what a search does to the tree
    ranks = true,            -- the tooltip of a node says what more ranks bring
    rank = 25,               -- the rank asked for in NodeRanks.lua
    below = "ranks",         -- what stands below the node there: "ranks" | "raids", see RaidPay.lua
    torment = 30,            -- the Torment of these raids
    order = "match",         -- of the results: "match" | "ready" | "cheap" | "dear" | "name"
    marks = {} },            -- [node id] = true: marked by the player
  marks = { fits = true, gone = true },        -- the marks of EchoMarks.lua
  match = { x = 0, y = -2,   -- the bar of EchoMatch.lua: its place from the top, above the cards of an echo choice,
    orbs = 5, rerolls = 5,   -- and what its auto mode may spend each time it is started
    stray = false,           -- whether that mode takes the best card of a choice where nothing fits,
    souvenir = false,        -- takes a souvenir or gives it up, by what the build needs,
    spec = false },          -- and chooses the specialization of the run
  loot = { x = 0, y = -180,  -- the bar of LootCards.lua
    mode = {} },             -- [character - realm] = the server's "Card Loot Setting" to go back to, while it runs
  colors = {},               -- [key of BE.COLORS] = { r, g, b }: only what the player has chosen
  summary = {
    source = "log",          -- "log" | "custom" (+ checked contracts) | "all" (+ every craft contract)
    auction = true,          -- list beside the auction house
    tab = "quests",          -- the page of it: "quests" | "affixes" | "echoes" | "buy" | "sell"
    mats = true,             -- list the materials
    finished = true,         -- list what the quests want handed in
    limit = true,            -- count a contract as often as it can still be turned in
    wishes = true,           -- also what the wishlist of CraftList.lua needs
    others = true,           -- also what the other characters have
    chains = true,           -- what a material is made of, if crafting it is the cheapest way
    tooltips = true,         -- the price in the tooltip of every item, see PriceTip.lua
    make = {},               -- [item id] = true: always craft it, false: always buy it; none = the cheapest way
    vendor = true,           -- the list of Vendor.lua beside a merchant
    bank = true,             -- the list of BankPull.lua beside the bank
                             -- scanTook = seconds the last scan of the whole auction house took
  },
  vendor = {},               -- [item id] = copper for one, of the materials seen at merchants
  clean = {                  -- CleanUp.lua
    button = true,           -- its button below the merchant's window
    quality = -1,            -- only items of this quality in its lists; -1 = all
    marks = {} },            -- [character - realm][item, enchantment, gems and affix, as in its link] = 1 sell, 2 destroy,
                             -- 3 break down, -1 keep
  breakdown = { x = 0, y = -232,               -- the bar of BreakDown.lua, and the key for its button: "" = none,
    key = "" },              -- "MOUSEWHEEL" = both directions of it
  affixes = {
    rank = 5,                -- an affix is done once this rank or a higher one is learned
    category = 0,            -- 0 = every one, else 1 to 5 as in the Affix Book
    class = true,            -- leave out what only other classes can use
  },
  plan = {},                 -- [character - realm][affix family] = 1 on the wishlist, -1 left out
  planRank = {},             -- [character - realm][affix family] = the rank a pasted list wants of a wish; none = the highest
  planPlace = {},            -- [character - realm][affix family] = the slot the player wants a wish on; none = the plan decides
  planText = {},             -- [character - realm] = the pasted list of affixes
  planRole = {},             -- [character - realm] = "damage" | "tank" | "heal"; none = from the talents
  copy = {
    rank = 1,                -- only affixes learned in this rank or a higher one
    category = 0,            -- 0 = every one, else 1 to 5 as in the Affix Book
    epic = false,            -- epic gear may be used for copies too
  },
  copyOut = {},              -- [character - realm][affix family or "item:" .. id] = true: left out of the copies
  talents = {},              -- [character - realm][specialization, 1 to 5] = { code = the ranks of a pasted link, first = the
                             -- tree that comes first }, see TalentBuild.lua
  bars = {                   -- see ActionBars.lua
    follow = true,           -- whether new spells go to their button, and off the others, by themselves
    list = {},               -- the templates: { name, class, number = of this version, none = 1, from, at, slots = { [slot] =
                             -- what lies there }, pasted, shown = which bars are shown, older = { the versions before it,
                             -- the newest first, with the same from number on } }; merged = those of before versions are
    pins = {},               -- [character - realm][name of a template] = the version it keeps; none = always the newest
    next = {},               -- [character - realm] = the name of one that was imported, but is not on its bars yet
    mine = {} },             -- [character - realm - specialization] = its template and which version, what waits for its spell,
                             -- what "Undo" brings back, and what
                             -- was on them last
  share = {                  -- what "Export" of ShareBuild.lua takes
    echoes = true, bans = true, talents = true, affixes = true, ways = true, bars = true,
    list = {},               -- the templates: { name, class, code, at, bars = the name of its template in bars.list }
    taken = {} },            -- [character - realm] = { name, at }: the one it has loaded last
  raidChat = {               -- the chats RaidWays.lua looks at
    channels = true, party = true, raid = true, guild = true,
    leader = true,           -- in party and raid only what the leader writes
    route = true,            -- whether the list keeps the order the leader names
    warn = true,             -- "Announce" is a raid warning, where the player may write one; announce = its text, if changed
    dangers = {},            -- [map of a raid] = what is dangerous there, as the player has written it
    frames = true,           -- the party and raid frames glow for whoever is in already (GroupInside.lua)
    on = {},                 -- [map of a raid] = true: its messages are highlighted
    words = {} },            -- [map of a raid] = what the player has written instead of the usual words
  messages = {               -- Messages.lua; texts = its messages, once they are there: { name, to, text, ask, vars, at }
    channel = "world",       -- where the ads go, in small letters
    heads = true,            -- "Paid" above the head of whoever has (PaidMark.lua); routed = the route has its new order
    players = {} },          -- { name, class, paid = when that was marked, note }
  runTimer = { x = 0, y = -206,                -- the bar of RunTimer.lua
    list = {} },             -- the timers that run: { name, ends = when }
  ways = {                   -- see Waystones.lua
    notes = {},              -- [waystone] = the note of the player
    places = {} },           -- [character - realm][place in the Toolbelt, 0 to 9] = the waystone there
  always = {},               -- [character - realm] = { talents = true }: what AlwaysOn.lua does by itself
  echoBuild = {},            -- ["class:" .. class, or character - realm] = the pasted build code or link
  echoChanges = {},          -- [the same][that code][spellId] = stacks the player wants instead, 0 = none
  echoMust = {},             -- [the same][that code][spellId] = true: mandatory for the player, in any quality
  echoOwn = {},              -- [character - realm] = true: it has a build of its own, false: the one of its class
  draws = {                  -- EchoDraws.lua
    span = "now",            -- "now" = this run | "all" = all runs | "class" = of all characters of the class
    show = "all",            -- "all" | "out" = not in the build | "build" | "banished"
    given = {},              -- [class] = the numbers that were imported for it
    chars = {} },            -- [character - realm] = its class, how often it was offered each echo, and its "Auto banish"
  friends = {
    notify = true,           -- say in the chat who is online; name = what the player wants to be called, if set
    findable = true,         -- others can add the player by that name
    side = true,             -- the list beside the friends window of the game
    realms = {},             -- [realm] = the friends and our own characters there, see Friends.lua
  },
  characters = {             -- see Characters.lua
    list = {},               -- [character - realm] = what that character has
    warband = {},            -- [realm] = the bags and the gold of the Warband Bank
    pools = {},              -- [realm] = what the account can spend in the skill tree
    release = {},            -- [realm] = which raids are open, see Raids.lua
    seeded = false,          -- the characters the statistics know were taken over
    sort = "level", down = true,
  },
  info = {                   -- the strip of InfoBar.lua: shown, at the lower edge of the screen, and its values
    bar = false,
    bottom = false,
    order = {},              -- the keys of all values, once the player has moved one
    values = { fps = true, ms = true, memory = true, clock = false,
      ashes = true, freeAshes = true, rate = false, shards = true, freeShards = false, artisan = true,
      essence = false, orbs = true, marks = false, watched = false, bonus = true, offerings = true, rerolls = false, musts = true,
      quests = true, dungeons = true, raids = true, portals = false, session = true,
      friends = false, gameFriends = false,
      gold = false, bags = false, durability = false, level = false, xp = false },
    buttons = {              -- the icons of QuickButtons.lua
      waystones = true, bank = true, guild = false, mail = true, auction = true, vendor = true, repair = true,
      sell = false, anvil = true, forge = false,
      window = true, side = true, characters = false, stats = false, board = true, tree = true, echoes = false,
      finder = false, always = true, bars = true, reset = true, portal = false, auto = false, reload = false },
  },
  update = { enabled = true, version = "", at = 0, shown = "" },   -- newest version heard of, when,
                                                                  -- and the last one the window came up for
  stats = {                  -- see Stats.lua
    chat = true,             -- say in the chat what a dungeon or portal has brought
    need = {},               -- [level] = the experience it takes
    chars = {},              -- [character - realm] = everything counted
    view = { tab = 1, period = "session", by = "kind", mode = "hour", portalBy = "zone", portalMode = "each",
      span = "days", metric = "a", rate = "total", lines = "one", levels = "until", weekMetric = "t",
      weekRate = "total", log = "all", auctions = "traded" },
  },
  raidPay = {},              -- [map of a raid][Torment, at most 10] = the Soul Shards its clear pays, where the server
                             -- has said something else than RaidPay.lua expects; raidPayFull = whether what it says
                             -- has the multiplier of the character in it
  prices = {},               -- [realm][lower case item name or "affix:" .. enchantId]
                             --   = { copper each, time seen, all seen, amount = how many are for sale, steps = for how
                             --   much, both if known }, see QuestSummary.lua
  market = {},               -- [realm] = the course of the prices and the auctions we posted, see AuctionLog.lua
  sell = {                   -- AuctionSell.lua
    below = 1,               -- how much below the cheapest offer: percent, or -1 for one copper, -2 for what cut says
    cut = "",                -- what the player has typed for that, for example "10%" or "50s"
    least = {},              -- [lower case item name] = the lowest price the player wants for one
    time = 2,                -- how long: 1 = 12 hours, 2 = 24, 3 = 48
                             -- number = at most so many stacks, size = pieces in one; none = as many as there are
    stack = {} },            -- [lower case item name] = the size of its stacks, where the player has posted another one
}

local function fill(target, defaults)
  for key, value in pairs(defaults) do
    if type(value) == "table" then
      if type(target[key]) ~= "table" then target[key] = {} end
      fill(target[key], value)
    elseif type(target[key]) ~= type(value) then
      target[key] = value
    end
  end
  return target
end

-- --------------------------------------------------------------- helpers --

local function onError(err) return geterrorhandler()(err) end

-- A fault in one of our callbacks is shown like any Lua error, but never stops the caller:
-- the Call Board service runs its listeners unprotected, one after the other.
function BE.Safe(fn, ...)
  local count, args = select("#", ...), { ... }
  return xpcall(function() return fn(unpack(args, 1, count)) end, onError)
end

function BE.Print(text)
  DEFAULT_CHAT_FRAME:AddMessage("|cffb048f8BetterEbon|r: " .. text)
end

-- -------------------------------------------------------------- colors --
-- Everything the player can give a color of their own, and what it has without one.

BE.COLORS = {
  accent = { 0.69, 0.28, 0.97 },                                     -- our windows
  mine = { 1, 0.38, 0.75 }, ready = { 0.25, 1, 0.25 },               -- the rings in the skill tree
  started = { 1, 0.82, 0 }, learned = { 0.75, 0.75, 0.78 }, kept = { 0.25, 0.85, 1 },
  shard = { 0.44, 0.78, 1 }, essence = { 0.79, 0.55, 1 }, artisan = { 0.37, 0.88, 0.78 },
  found = { 1, 0.80, 0.15 }, foundKept = { 0.25, 0.80, 1 }, flash = { 0.75, 0.35, 1 },     -- its search
  fits = { 0.25, 1, 0.25 }, gone = { 1, 0.25, 0.25 },                -- the Echoes window
  portal = { 0.30, 1, 0.30 },                                        -- the picked portal on the world map
  short = { 1, 0.55, 0.10 },                                         -- too few of it in the auction house
  raidchat = { 0.30, 0.95, 1 },                                      -- a message that names a picked raid
  inside = { 0.25, 1, 0.25 },                                        -- who of the group is in the raid already
  paid = { 1, 0.82, 0 },                                             -- who has paid, above the head
}

local colorWatchers = {}

function BE.Color(key) return BE.db.colors[key] or BE.COLORS[key] end

-- fn runs after a color was changed, once for a burst of changes.
function BE.OnColor(fn) colorWatchers[#colorWatchers + 1] = fn end

local function tellWatchers()
  for i = 1, #colorWatchers do BE.Safe(colorWatchers[i]) end
end

-- color: { r, g, b }, or nil for the one it has by itself.
function BE.SetColor(key, color)
  BE.db.colors[key] = color
  BE.Once("colors", 0.1, tellWatchers)
end

-- The answer to a click or command that turns something on or off. note: when it comes up, if it is not there yet.
function BE.PrintState(what, on, command, note)
  if not on then return BE.Print(what .. " is |cffff6060off|r. " .. command .. " turns it on again.") end
  BE.Print(what .. " is |cff40ff40on|r." .. (note and " " .. note or ""))
end

function BE.Trim(text)
  return (tostring(text or ""):gsub("^%s+", ""):gsub("%s+$", ""))
end

-- The first letters of a text: letters, not bytes, so that none is cut in half.
function BE.Cut(text, letters)
  local count = 0
  for at in text:gmatch("()[%z\1-\127\194-\244]") do
    count = count + 1
    if count > letters then return text:sub(1, at - 1) end
  end
  return text
end

-- "1 button", "3 buttons". many: the plural, if it is not just an s more.
function BE.Count(n, one, many) return n == 1 and "1 " .. one or n .. " " .. (many or one .. "s") end

-- "4:12"
function BE.Clock(seconds)
  seconds = math.ceil(seconds)
  return format("%d:%02d", math.floor(seconds / 60), seconds % 60)
end

-- 950, 16.1k, 218k, 1.2M
function BE.Short(n)
  local unit, size = "", 1
  if n >= 1000000 then unit, size = "M", 1000000 elseif n >= 1000 then unit, size = "k", 1000 end
  n = n / size
  if unit == "" or n >= 100 then return string.format("%d%s", n, unit) end
  return (string.format("%.1f", n):gsub("%.0$", "")) .. unit
end

-- The client only knows the names of items it has seen. Asks the server once for each other one;
-- the name arrives a moment later. Returns the name, or nil and whether it was asked for just now.
local itemTip
local askedItems = {}

function BE.ItemName(id)
  local name = GetItemInfo(id)
  if name or askedItems[id] then return name end
  askedItems[id] = true
  itemTip = itemTip or CreateFrame("GameTooltip", "BetterEbonItemTip", nil, "GameTooltipTemplate")
  itemTip:SetOwner(UIParent, "ANCHOR_NONE")
  itemTip:SetHyperlink("item:" .. id)
  itemTip:Hide()
  return nil, true
end

local BOUND = {}              -- lines of a tooltip that say an item cannot be traded
for _, name in ipairs({ "ITEM_SOULBOUND", "ITEM_ACCOUNTBOUND", "ITEM_BIND_TO_ACCOUNT", "ITEM_BIND_QUEST", "ITEM_CONJURED" }) do
  if _G[name] then BOUND[_G[name]] = true end
end

local bagTip
local seenBound = {}          -- place in the bags -> { link, bound }

-- Only the tooltip knows whether an item in the bags is bound. One that cannot be read counts as bound.
-- link: what was seen before will do, as long as it is still this item, until BE.ForgetBound().
function BE.IsBound(bag, slot, link)
  local key = bag * 100 + slot
  local seen = seenBound[key]
  if link and seen and seen.link == link then return seen.bound end
  bagTip = bagTip or CreateFrame("GameTooltip", "BetterEbonBagTip", nil, "GameTooltipTemplate")
  bagTip:SetOwner(UIParent, "ANCHOR_NONE")
  if bag == -1 then           -- the bank itself: its slots count as gear
    bagTip:SetInventoryItem("player", BankButtonIDToInvSlotID(slot))
  else
    bagTip:SetBagItem(bag, slot)
  end
  local lines = bagTip:NumLines()
  local bound = lines < 2
  for i = 2, math.min(lines, 8) do
    if BOUND[_G["BetterEbonBagTipTextLeft" .. i]:GetText() or ""] then bound = true end
  end
  bagTip:Hide()
  seenBound[key] = link and { link = link, bound = bound } or nil
  return bound
end

function BE.ForgetBound() seenBound = {} end

-- Search text -> list of terms that must all occur; "text in quotes" is one term.
function BE.ParseSearch(text)
  local terms = {}
  text = BE.Trim(text):lower():gsub('"([^"]+)"', function(phrase)
    terms[#terms + 1] = phrase
    return " "
  end)
  text = text:gsub('"', " ")
  for word in text:gmatch("%S+") do terms[#terms + 1] = word end
  return terms
end

function BE.HasAll(text, terms)
  for i = 1, #terms do
    if not text:find(terms[i], 1, true) then return false end
  end
  return true
end

-- ---------------------------------------------------------------- events --

local handlers = {}
local eventFrame = CreateFrame("Frame")

eventFrame:SetScript("OnEvent", function(_, event, ...)
  local list = handlers[event]
  if not list then return end
  for i = #list, 1, -1 do
    local fn = list[i]
    if fn then BE.Safe(fn, ...) end
  end
end)

function BE.On(event, fn)
  local list = handlers[event]
  if not list then
    list = {}
    handlers[event] = list
    eventFrame:RegisterEvent(event)
  end
  for i = 1, #list do
    if list[i] == fn then return end
  end
  list[#list + 1] = fn
end

function BE.Off(event, fn)
  local list = handlers[event]
  if not list then return end
  for i = #list, 1, -1 do
    if list[i] == fn then tremove(list, i) end
  end
  if #list == 0 then
    handlers[event] = nil
    eventFrame:UnregisterEvent(event)
  end
end

-- ------------------------------------------------------- server messages --
-- What the server sends to its own UI addon. That one keeps a single receiver for each kind of message, so we read
-- along instead of taking its place. A long message comes in pieces.

local PREFIX = "AAM0x9"
local receivers = {}   -- kind -> functions
local pieces = {}      -- kind -> { id, got, [index] = text } of a message that is still coming in

local function onServerMessage(prefix, text)
  if prefix ~= PREFIX or not text then return end
  local kind, at = text:match("^(%d+)\t()")
  kind = tonumber(kind)
  local list = kind and receivers[kind]
  if not list then return end

  local body = text:sub(at)
  local id, index, total, piece = body:match("^@(%x+)\t(%x+)/(%x+)\t(.*)$")
  if id then
    index, total = tonumber(index, 16), tonumber(total, 16)
    local parts = pieces[kind]
    if not parts or parts.id ~= id then
      parts = { id = id, got = 0 }
      pieces[kind] = parts
    end
    if not parts[index] then
      parts[index] = piece
      parts.got = parts.got + 1
    end
    if parts.got < total then return end
    pieces[kind] = nil
    body = table.concat(parts, "", 1, total)
  end
  for i = 1, #list do BE.Safe(list[i], body) end
end

-- fn(body) runs with every message of a kind, named as in ProjectEbonhold.SS. Returns false if there is no such kind.
function BE.OnServer(name, fn)
  local kind = type(ProjectEbonhold.SS) == "table" and ProjectEbonhold.SS[name]
  if not kind then return false end
  receivers[kind] = receivers[kind] or {}
  local list = receivers[kind]
  list[#list + 1] = fn
  BE.On("CHAT_MSG_ADDON", onServerMessage)
  return true
end

-- ---------------------------------------------------------------- timers --

local timers = {}      -- key -> { at, fn }
local nextAt = 0
local due = {}
local clock = CreateFrame("Frame")
clock:Hide()

local function rearm()
  nextAt = nil
  for _, timer in pairs(timers) do
    if not nextAt or timer.at < nextAt then nextAt = timer.at end
  end
  if nextAt then clock:Show() else clock:Hide() end
end

clock:SetScript("OnUpdate", function()
  local now = GetTime()
  if nextAt and now < nextAt then return end

  local n = 0
  for key, timer in pairs(timers) do
    if timer.at <= now then
      n = n + 1
      due[n] = timer
      timers[key] = nil
    end
  end
  for i = 1, n do
    local timer = due[i]
    due[i] = nil
    BE.Safe(timer.fn)
  end
  rearm()
end)

-- Run fn in `delay` seconds; the same key again replaces the earlier call.
function BE.After(key, delay, fn)
  timers[key] = { at = GetTime() + delay, fn = fn }
  rearm()
end

-- Same, but the earlier of the two calls wins: merges bursts of events without pushing the
-- run further and further away.
function BE.Once(key, delay, fn)
  local timer = timers[key]
  if not timer or timer.at > GetTime() + delay then BE.After(key, delay, fn) end
end

function BE.Cancel(key)
  if timers[key] then
    timers[key] = nil
    rearm()
  end
end

-- ---------------------------------------------------------------- worker --

local BUDGET_MS = 2.5     -- per frame, for all jobs together
local MAX_STEPS = 60      -- per job and frame, should the profiling clock not be running
local jobs = {}
local worker = CreateFrame("Frame")
worker:Hide()

worker:SetScript("OnUpdate", function(self)
  local start = debugprofilestop()
  for i = #jobs, 1, -1 do
    local job = jobs[i]      -- nil when another job was stopped by the one before
    if job then
      local steps, ok, finished = 0, true, false
      repeat
        ok, finished = xpcall(job.step, onError)
        steps = steps + 1
      until not ok or finished or steps >= MAX_STEPS or debugprofilestop() - start >= BUDGET_MS
      if not ok or finished then
        for at = #jobs, 1, -1 do
          if jobs[at] == job then tremove(jobs, at) end
        end
      end
    end
  end
  if #jobs == 0 then self:Hide() end
end)

-- step() does one small unit of work and returns true once everything is done.
function BE.Work(key, step)
  BE.StopWork(key)
  jobs[#jobs + 1] = { key = key, step = step }
  worker:Show()
end

function BE.StopWork(key)
  for i = #jobs, 1, -1 do
    if jobs[i].key == key then tremove(jobs, i) end
  end
end

-- --------------------------------------------------------------- startup --

local starters = {}

-- fn runs once the saved settings are loaded and every other addon is in place. From then on there is also BE.me, the name
-- under which the settings of this character are kept: "Name - Realm".
function BE.OnReady(fn) starters[#starters + 1] = fn end

local function onLoaded(name)
  if name ~= ADDON then return end
  BE.Off("ADDON_LOADED", onLoaded)
  local new = type(BetterEbonDB) ~= "table"
  BetterEbonDB = fill(new and {} or BetterEbonDB, DEFAULTS)
  BE.db = BetterEbonDB
  if new then BE.db.setup.open = true end      -- the first time on this account
end

local function onLogin()
  BE.Off("PLAYER_LOGIN", onLogin)
  if type(ProjectEbonhold) ~= "table" then
    BE.Print("Project Ebonhold was not found - this addon only works on Ebonhold.")
    return
  end
  BE.me = (UnitName("player") or "?") .. " - " .. (GetRealmName() or "?")
  -- one that was never played with BetterEbon before, see Setup.lua
  if not (BE.db.characters.list[BE.me] or BE.db.stats.chars[BE.me]) then BE.db.setup.new[BE.me] = true end
  for i = 1, #starters do BE.Safe(starters[i]) end
end

BE.On("ADDON_LOADED", onLoaded)
BE.On("PLAYER_LOGIN", onLogin)
