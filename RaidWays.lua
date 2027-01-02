-- BetterEbon - the raids of the waystones: the tab "Raids" of the page "Waystones" and of the small window at the side.
--
-- It has a row for each raid that is open on the realm. A click travels to the waystone next to it (STONES), it does not need
-- a place in the Toolbelt for that. "Highlight" makes messages that name the raid stand out: they get a color of their own,
-- and the raid lights up in the list for a while, so that it is one click to go there.
--
-- Each raid has the words players write for it, like "ICC" or "Ulda", and the player can change them. A word counts only on its
-- own: "icc" is in "ICC25" and "icc 10", but not in "piccolo". What is in a link does not count.
--
-- In a party or a raid only the leader says where it goes, so only what the leader writes counts there, unless the player turns
-- that off. Often somebody else asks, "mc?", and the leader only says "yes": then that raid counts as if the leader had
-- named it.
--
-- A leader who names several raids, "mc -> gruul -> mag", says in which order they come. They go to the top of the list then,
-- with a number, and the next one stays lit until the character was in it. The order is forgotten once the group is left, or
-- with a /reload.
--
-- It runs with each message of the chats that are checked, and only changes how it looks: nothing is sent or answered, and
-- nobody travels without a click.
--
-- "Announce" writes to the group which raid is next, one message for one click, and "Announce next raid with dangers" what is
-- dangerous there as well (DANGERS, or what the player has written instead). The tab at the side also shows who of the group is
-- in it already: GroupInside.lua.

local _, BE = ...
local UI, R, C, W = BE.UI, BE.Raids, BE.Chars, BE.Ways
local H = {}
BE.RaidWays = H

local ipairs, pairs, next, min, max = ipairs, pairs, next, math.min, math.max
local format, lower, find, sub, gsub, gmatch = string.format, string.lower, string.find, string.sub, string.gsub, string.gmatch
local remove, sort, GetTime = table.remove, table.sort, GetTime

local LETTERS = 90          -- of the words of a raid
local ROW = 26
local MOST = 10             -- rows in the small window, then it scrolls
local LEAST = 2             -- of each of its lists, if the player makes it short
local LIT = 60              -- seconds a raid stays lit after somebody has named it
local ANSWER = 30           -- seconds the leader has to say yes to a question
local SHORT = 4             -- words a yes has at most: a longer message is about something else
local BUTTON = 64           -- the width of the two buttons behind a raid
local ANNOUNCE = "Next raid: {raid}"           -- what "Announce" writes, until the player changes it
local LINE = 250            -- letters of a message, the game takes 255
local WARNING = 150         -- of the dangers of a raid

-- The waystone next to each raid, by map. There is none near the Vault of Archavon.
local STONES = {
  [533] = 10043, [616] = 10039, [615] = 10044, [532] = 10026, [565] = 10033, [544] = 10048, [409] = 10022, [603] = 10040,
  [548] = 10032, [550] = 10029, [469] = 10022, [649] = 340, [249] = 10046, [568] = 10030, [309] = 10024, [631] = 10047,
  [534] = 10031, [564] = 10028, [509] = 10025, [531] = 10025, [724] = 10044, [580] = 10027,
}

-- What players write, by map.
local WORDS = {
  [533] = "naxx, nax, naxxramas", [616] = "eoe, eye of eternity, malygos, maly, mali",
  [615] = "os, sarth, sartharion, obsidian sanctum",
  [532] = "kara, karazhan", [565] = "gruul, gruuls", [544] = "mag, magth, magtheridon", [409] = "mc, molten core",
  [603] = "uld, ulda, ulduar", [548] = "ssc, serpentshrine, vashj", [550] = "tk, tempest keep, kael",
  [469] = "bwl, blackwing lair, nefarian", [649] = "toc, totc, togc, trial of the crusader", [249] = "ony, onyxia",
  [568] = "za, zul'aman, zulaman", [309] = "zg, zul'gurub, zulgurub", [631] = "icc, icecrown citadel, lich king",
  [534] = "hyjal, mount hyjal", [564] = "bt, black temple, illidan", [509] = "aq20, aq 20, ruins of ahn'qiraj",
  [531] = "aq40, aq 40, temple of ahn'qiraj", [724] = "rs, ruby sanctum, halion", [580] = "swp, sunwell",
  [624] = "voa, vault of archavon, archavon",
}

-- What is dangerous there, by map, until the player writes something else. It stands behind "Careful: ". The maintainer wants
-- only this one from the start (2027-01-02), the others are for the player to write.
local DANGERS = {
  [616] = "Malygos can oneshot you, please use Divine Shield or Last Resort",
}

-- How a leader says yes or no, as the first word of a short answer. YES_LIKE is for "yeees" and "jaaa".
local YES, NO = {}, {}
for word in gmatch("y yup ya jo joa jap jup klar sure ok okay k + +1 ++ si oui aye correct exactly genau passt", "%S+") do
  YES[word] = true
end
for word in gmatch("n no nop nope nah nein ne nee - not", "%S+") do NO[word] = true end
local YES_LIKE = { "^y+e+[aeps]*h*$", "^ja+$" }

-- { key in the settings, name of its box, what it is }, and the events of the game for each.
local CHATS = {
  { "channels", "Channels, say and yell", "General, trade, the world channels, and what people around you say." },
  { "party", "Party chat", "The chat of your group." },
  { "raid", "Raid chat", "The chat of your raid, with its warnings." },
  { "guild", "Guild chat", "The chat of your guild." },
}
local EVENTS = {
  CHAT_MSG_CHANNEL = "channels", CHAT_MSG_SAY = "channels", CHAT_MSG_YELL = "channels",
  CHAT_MSG_PARTY = "party", CHAT_MSG_PARTY_LEADER = "party",
  CHAT_MSG_RAID = "raid", CHAT_MSG_RAID_LEADER = "raid", CHAT_MSG_RAID_WARNING = "raid",
  CHAT_MSG_GUILD = "guild",
}

local function cfg() return BE.db.raidChat end

local function usual(raid) return WORDS[raid.map] or lower(R.Short(raid) .. ", " .. raid.name) end
local function wordsOf(raid) return cfg().words[raid.map] or usual(raid) end

local lists = {}            -- the one of the page and the one of the window
local named = {}            -- [map] = when somebody has named that raid
local asked                 -- the last question of somebody else that names a raid: { maps, either, at = when }
local route                 -- the order the leader has named: { maps, at = the place of the next one, inside = true while the
                            -- character is in that one, since = when it was named }
local called                -- the map of the raid the player has announced, until the character is in it
local refresh

local function paintLists()
  for _, list in ipairs(lists) do
    if list:IsVisible() then list:Refresh() end
  end
end

-- ------------------------------------------------------------ messages --

local words                 -- { { word, map }, ... } of all raids, nil after a change
local lastText, lastMaps    -- every chat window asks for the same message again

local function forget() words, lastText = nil, nil end

local function listWords()
  words = {}
  for _, raid in ipairs(R.All()) do
    for word in gmatch(lower(wordsOf(raid)), "[^,]+") do
      word = BE.Trim(word)
      if #word > 1 then words[#words + 1] = { word, raid.map } end
    end
  end
end

local function isLetter(text, place) return find(sub(text, place, place), "^[%a\128-\255]") ~= nil end

-- Where a text has a word, or nil.
local function placeOf(text, word)
  local from, to = find(text, word, 1, true)
  while from do
    if (from == 1 or not isLetter(text, from - 1)) and not isLetter(text, to + 1) then return from end
    from, to = find(text, word, from + 1, true)
  end
end

-- Without links and colors, in small letters.
local function plain(text)
  text = gsub(gsub(text, "|H.-|h.-|h", " "), "|c%x%x%x%x%x%x%x%x", "")
  return lower((gsub(text, "|r", "")))
end

-- The maps of the raids a message names, in the order it names them. Nobody changes that table.
local function mapsIn(text)
  if text == lastText then return lastMaps end
  if not words then listWords() end
  local maps, places, short = {}, {}, plain(text)
  for _, one in ipairs(words) do
    local place, map = placeOf(short, one[1]), one[2]
    if place then
      if not places[map] then maps[#maps + 1] = map end
      places[map] = min(places[map] or place, place)
    end
  end
  sort(maps, function(a, b) return places[a] < places[b] end)
  lastText, lastMaps = text, maps
  return maps
end

-- "mc or gruul": that is no order. Only an "or" between two raids counts, not one about something else, as in "Maly (use this or
-- that) -> Nax".
local function isEither(text)
  text = gsub(gsub(plain(text), "%b()", " "), "\226\134\146", ">")          -- an arrow in one sign
  for part in gmatch(text .. ">", "([^>]*)>") do
    if (placeOf(part, "or") or placeOf(part, "oder")) and #mapsIn(part) > 1 then return true end
  end
  return false
end

-- "Nax = Naxxramas, Dragonblight. OS = ...": that says where the raids are, and not in which order.
local function isExplained(text) return find(gsub(text, "=+>", ">"), "=", 1, true) ~= nil end

-- Whether a message begins with a yes or a no: true, false or nil. Only a short one can be an answer.
local function answerOf(text)
  local _, count = gsub(text, "%S+", "")
  local first = count <= SHORT and plain(text):match("^%s*([^%s,%.!%?]+)")
  if not first then return nil end
  for _, pattern in ipairs(YES_LIKE) do
    if find(first, pattern) then return true end
  end
  if YES[first] then return true end
  if NO[first] then return false end
end

-- The question a message of the leader says yes to, or nil.
local function answered(text)
  return asked and GetTime() - asked.at < ANSWER and answerOf(text) and asked or nil
end

local function colorCode()
  local color = BE.Color("raidchat")
  return format("|cff%02x%02x%02x", color[1] * 255, color[2] * 255, color[3] * 255)
end

local function isGroup(event) return EVENTS[event] == "party" or EVENTS[event] == "raid" end

-- A raid warning can be from an assistant as well, and does not say so.
local function isLeader(event, author)
  return find(event, "LEADER", 1, true) ~= nil or UnitIsPartyLeader(author) and true or false
end

-- Whether this is in a party or a raid and not from its leader, while only the leader counts.
local function notLeader(event, author) return cfg().leader and isGroup(event) and not isLeader(event, author) end

-- Lights up those of the raids that are picked. Returns whether there is one.
local function lightUp(maps)
  local any = false
  for _, map in ipairs(maps) do
    if cfg().on[map] then named[map], any = GetTime(), true end
  end
  return any
end

-- A link in the message keeps its own color.
local function filter(_, event, text, author, ...)
  if not text or not next(cfg().on) or not cfg()[EVENTS[event]] or author == UnitName("player") then return false end
  if notLeader(event, author) then return false end
  local any = lightUp(mapsIn(text))
  local question = isGroup(event) and isLeader(event, author) and answered(text)
  if question then any = lightUp(question.maps) or any end
  if not any then return false end
  BE.Once("raidways.lit", 0.1, paintLists)
  BE.After("raidways.dark", LIT + 0.2, paintLists)
  local code = colorCode()
  return false, code .. gsub(text, "|r", "|r" .. code) .. "|r", author, ...
end

-- --------------------------------------------------------------- order --

local function repaint() BE.Once("raidways.route", 0.1, function() refresh() end) end

local function endRoute()
  route = nil
  repaint()
end

local function placeIn(maps, map)
  for i, one in ipairs(maps) do
    if one == map then return i end
  end
end

-- The open raid of the realm with that map, or nil.
local function openRaid(map)
  for _, raid in ipairs(R.Open()) do
    if raid.map == map then return raid end
  end
end

-- Whether maps are all in the order we have, one after the other: then the leader only speaks of it again.
local function isPartOf(maps)
  local last = 0
  for _, map in ipairs(maps) do
    local place = placeIn(route.maps, map)
    if not place or place < last then return false end
    last = place
  end
  return true
end

-- The map of the raid the character is in, or nil.
local function here()
  local inside, kind = IsInInstance()
  if not inside or kind ~= "raid" then return nil end
  local name = lower((GetInstanceInfo()) or "")
  if name == "" then return nil end
  for _, raid in ipairs(R.All()) do
    if find(name, lower(raid.name), 1, true) then return raid.map end
  end
end

local function raidOf(map)
  for _, raid in ipairs(R.All()) do
    if raid.map == map then return raid end
  end
end

-- For GroupInside.lua: the raid the character is in, and the one the group goes to next; nil without one.
function H.Here() return raidOf(here()) end
function H.Next() return raidOf(called or route and route.maps[route.at]) end

-- After a loading screen: into a raid of the order, or out of it again. A ghost outside is going to go back in.
local function moved()
  if called and called == here() then
    called = nil
    repaint()
  end
  if not route or UnitIsGhost("player") then return end
  local place = placeIn(route.maps, here())
  if place then
    route.at, route.inside = place, true
  elseif route.inside then
    route.at, route.inside = route.at + 1, nil
    local raid = openRaid(route.maps[route.at])
    if not raid then return endRoute() end              -- that was the last one
    BE.Print(format("Next raid, as your leader has said: %s.", raid.name))
  end
  repaint()
end

-- The leader names the raids of maps. either: one of them, and it is not said which.
local function follow(maps, either)
  if either or not cfg().route then return end
  local open = {}
  for _, map in ipairs(maps) do
    if openRaid(map) and not placeIn(open, map) then open[#open + 1] = map end
  end
  if #open < 2 or route and isPartOf(open) then return end
  local at = 1                 -- what was done of the order before, if the new one begins with it
  while route and at < #open and (placeIn(route.maps, open[at]) or route.at) < route.at do at = at + 1 end
  route = { maps = open, at = at, since = GetTime() }
  moved()
  repaint()
end

-- Every message of the party or the raid, once. Also what the player writes: as the leader, or to ask.
local function hear(event, text, author)
  if not text or not cfg()[EVENTS[event]] then return end
  local maps = mapsIn(text)
  if not isLeader(event, author) then
    if find(text, "?", 1, true) then
      asked = #maps > 0 and { maps = maps, either = isEither(text), at = GetTime() } or nil
    end
    return
  end
  local question, either = answered(text), isEither(text)
  if question then
    local all = {}
    for _, map in ipairs(question.maps) do all[#all + 1] = map end
    for _, map in ipairs(maps) do all[#all + 1] = map end
    maps, either = all, either or question.either
  elseif answerOf(text) == false then
    asked = nil
  end
  if not isExplained(text) then follow(maps, either) end
end

-- Takes a raid off the order: it is left out, or done already.
local function leaveOut(map)
  local place = route and placeIn(route.maps, map)
  if not place then return end
  remove(route.maps, place)
  if place == route.at then route.inside = nil end
  if place < route.at then route.at = route.at - 1 end
  if route.at > #route.maps then return endRoute() end
  repaint()
end

-- All open raids, those of the order first.
local function inOrder()
  local raids = {}
  for _, map in ipairs(route and route.maps or {}) do raids[#raids + 1] = openRaid(map) end
  for _, raid in ipairs(R.Open()) do
    if not (route and placeIn(route.maps, raid.map)) then raids[#raids + 1] = raid end
  end
  return raids
end

-- Whether a raid is lit. One of the order if it is the next, or if it was named again since then.
local function isLit(map, place)
  local at = cfg().on[map] and named[map]
  if place and place == route.at then return true end
  return at and GetTime() - at < LIT and not (place and at - route.since < 1) or false
end

-- ------------------------------------------------------------ announce --

local function announceText(raid)
  return (gsub(cfg().announce or ANNOUNCE, "{%s*[Rr]aid%s*}", function() return raid.name end))
end

local function dangersOf(raid) return cfg().dangers[raid.map] or DANGERS[raid.map] or "" end

-- "Next raid: The Eye of Eternity. Careful: Malygos can oneshot you"; without "Careful" if nothing is written for the raid.
local function dangerText(raid)
  local text, dangers, letters = announceText(raid), dangersOf(raid), LINE
  if dangers ~= "" then text = text .. (find(text, "%p%s*$") and " " or ". ") .. "Careful: " .. dangers end
  while #text > LINE do                      -- a letter can take more than one place
    text, letters = BE.Cut(text, letters), letters - 1
  end
  return text
end

-- The raid that comes next: that of the order, or without one the raid that was announced; nil if nobody knows.
local function upcoming()
  return raidOf(route and route.maps[route.inside and route.at + 1 or route.at] or not route and called or nil)
end

-- In an order of raids the announced one is the next as well. dangers: what is dangerous there is said, too.
local function announce(raid, dangers)
  if not BE.Inside.Say(dangers and dangerText(raid) or announceText(raid)) then return end
  called = raid.map
  local place = route and placeIn(route.maps, raid.map)
  if place then route.at, route.inside = place, raid.map == here() or nil end
  refresh()
end

-- ---------------------------------------------------------------- list --

local function stateOf(raid)
  for _, one in ipairs(R.Of(C.Mine()) or {}) do
    if one.raid == raid then return R.State(one) end
  end
end

-- In the tooltip of a raid: what of it is left this week.
local function addBosses(button)
  local raid = button:GetParent().item
  if raid then R.FillBosses(GameTooltip, C.Mine(), raid) end
end

-- name: the width of the button of a raid. state: with a column for what is left of it this week.
local function newList(parent, name, state, onPick)
  local list
  list = UI.List(parent, ROW, function(row)
    row.go = UI.Button(row, "", name, function(_, mouse)
      if mouse == "RightButton" then return leaveOut(row.item.map) end
      W.TravelTo(STONES[row.item.map])
    end)
    row.go:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    row.go:SetPoint("LEFT", 2, 0)
    row.go.text:ClearAllPoints()               -- like a list, not like a button
    row.go.text:SetPoint("LEFT", 8, 0)
    row.go.text:SetPoint("RIGHT", -6, 0)
    row.go.text:SetHeight(12)
    row.go.text:SetJustifyH("LEFT")
    row.go.tipMore = addBosses
    row.lit = row.go:CreateTexture(nil, "ARTWORK")
    row.lit:SetPoint("TOPLEFT", 1, -1)
    row.lit:SetPoint("BOTTOMRIGHT", -1, 1)
    local before = row.go
    if state then
      row.state = UI.Text(row, "GameFontHighlightSmall")
      row.state:SetPoint("LEFT", before, "RIGHT", 10, 0)
      row.state:SetSize(state - 10, 12)
      before = row.state
    end
    row.call = UI.Button(row, "Announce", BUTTON, function(_, mouse) announce(row.item, mouse == "RightButton") end)
    row.call:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    row.call:SetPoint("LEFT", before, "RIGHT", UI.GAP, 0)
    row.pick = UI.Button(row, "Highlight", BUTTON, function()
      local on, map = cfg().on, row.item.map
      on[map] = not on[map] or nil
      forget()
      onPick()
    end)
    row.pick:SetPoint("LEFT", row.call, "RIGHT", UI.GAP, 0)
    local box
    box = UI.EditBox(row, 100, "", function(text)
      local raid = box.raid
      if not raid then return end
      text = BE.Trim(text)
      cfg().words[raid.map] = text ~= "" and text ~= usual(raid) and text or nil
      forget()
      if box:HasFocus() then BE.Once("raidways.words", 0.3, paintLists) end       -- the same words in the other list
    end)
    box:SetPoint("LEFT", row.pick, "RIGHT", UI.GAP, 0)
    box:SetPoint("RIGHT", -2, 0)
    box:SetMaxLetters(LETTERS)
    box:SetScript("OnEscapePressed", box.ClearFocus)              -- it must not empty the words
    box:SetScript("OnEditFocusLost", function(self)               -- left empty: the usual ones are back
      if self.raid then self:SetText(wordsOf(self.raid)) end
    end)
    UI.Tip(box, "Words for this raid", "What people write when they mean it, with a comma between them. A word counts on its own or "
      .. "with a number: \"icc\" is also in \"ICC25\". Empty it to get the usual ones back.")
    row.box = box
  end, function(row, raid)
    local id, on = STONES[raid.map], cfg().on[raid.map]
    local stone = id and W.StoneOf(id)
    local open = stone and stone.unlocked and true or false
    local place = route and placeIn(route.maps, raid.map)
    local lit = isLit(raid.map, place)
    row.go:SetLabel(not place and raid.name or format("%s%d. %s%s", place < route.at and "|cff909090" or "", place, raid.name,
      place < route.at and "|r" or ""))
    row.go:SetActive(open)
    local tip = open and "Its waystone: " .. stone.name .. ". Not in combat and not in flight."
      or stone and "You have not discovered its waystone yet: " .. stone.name .. "." or "There is no waystone near it."
    if place then
      tip = format("%d of %d in the order your leader has named: %s.\n\n%s", place, #route.maps, place < route.at and "done"
        or place > route.at and "still to come" or route.inside and "you are in it" or "the next one", tip)
    end
    UI.Tip(row.go, raid.name, tip)
    row.go.tipHint = open and (place and "Click: travel there\nRight click: take it off the order"
      or "Click: travel there") or nil
    local color = BE.Color("raidchat")
    row.lit:SetTexture(color[1], color[2], color[3], 0.35)
    UI.Show(row.lit, lit)
    if row.state then row.state:SetText(stateOf(raid) or "|cff909090-|r") end
    local chat = BE.Inside.Chat()
    row.call:SetActive(chat ~= nil)
    row.call:SetSelected(chat ~= nil and called == raid.map)
    local careful = dangersOf(raid) ~= ""
    UI.Tip(row.call, "Announce", chat and format("Writes %s: \"%s\"\n\n%s\n\nBoth texts can be changed on the page \"Waystones\", on "
      .. "the tab \"Raids\".", chat, announceText(raid), careful and format("With its dangers: \"%s\"", dangerText(raid))
      or "No dangers are written for it yet.") or "Writes to your group which raid is next. You are in no group.",
      careful and "Click: post it\nRight click: post it with its dangers" or "Click: post it")
    row.pick:SetSelected(on)
    UI.Tip(row.pick, on and "Highlighted" or "Highlight", "Messages that name this raid get a color of their own, and the raid "
      .. "lights up in this list for a minute.", on and "Click: turn it off" or "Click: turn it on")
    if row.box.raid ~= raid then
      row.box:ClearFocus()
      row.box.raid = raid
    end
    if not row.box:HasFocus() then row.box:SetText(wordsOf(raid)) end
  end)
  lists[#lists + 1] = list
  function list:Fill()
    self:SetData(inOrder(), self.route == route, "The server has not sent its raids.")      -- a new order: back to the top
    self.route = route
  end
  return list
end

-- The button that picks all raids, or none if there are any.
local function allButton(parent, width, onPick)
  local button = UI.Button(parent, "", width, function()
    local any = next(cfg().on) ~= nil
    wipe(cfg().on)
    if not any then
      for _, raid in ipairs(R.Open()) do cfg().on[raid.map] = true end
    end
    forget()
    onPick()
  end)
  function button:Paint()
    local any = next(cfg().on) ~= nil
    self:SetLabel(any and "Highlight none" or "Highlight all")
    UI.Tip(self, any and "Highlight none" or "Highlight all", "For all raids at once.",
      any and "Click: turn all of them off" or "Click: turn all of them on")
  end
  return button
end

-- The button for the raid that comes next, with what is dangerous there.
local NEXT = "Announce next raid with dangers"

local function nextButton(parent, width)
  local button = UI.Button(parent, NEXT, width, function(self)
    if self.raid then announce(self.raid, true) end
  end)
  function button:Paint()
    local raid, chat = upcoming(), BE.Inside.Chat()
    local ready = raid ~= nil and chat ~= nil
    self.raid = raid
    self:SetLabel(raid and format(ready and "%s: |cffffd100%s|r" or "%s: %s", NEXT, raid.name) or NEXT)
    self:SetActive(ready)
    UI.Tip(self, NEXT, not chat and "Writes to your group which raid is next, and what is dangerous there. You are in no group."
      or not raid and "Nobody knows yet which raid is next. As the leader write the order into the chat of your group, like "
        .. "\"naxx -> kara -> mc\" or the message \"Route\", or announce a raid below."
      or format("Writes %s: \"%s\"\n\nThe dangers of each raid can be changed on the page \"Waystones\", on the tab \"Raids\".%s",
        chat, dangerText(raid), dangersOf(raid) == "" and " There are none for this one yet." or ""), "Click: post it")
  end
  return button
end

-- ------------------------------------------------- page and side window --

local page, side             -- side: the tab of the small window

function refresh()
  if page and page:IsVisible() then page:Refresh() end
  if side and side:IsVisible() then side:Refresh() end
end

function H.BuildPage(parent, top)
  page = UI.Page(parent, top, 4)
  for _, chat in ipairs(CHATS) do
    page:Put(UI.Check(page, chat[2], function() return cfg()[chat[1]] end, function(on) cfg()[chat[1]] = on end,
      chat[3] .. " Unchecked: nothing in it is highlighted."))
  end
  local status = page:Status()
  local all = page:Put(allButton(page, 0, refresh))
  local words = page:Put(UI.Button(page, "Default words", 0, function()
    wipe(cfg().words)
    forget()
    refresh()
  end))
  UI.Tip(words, "Default words", "Takes back what you have changed in the words of all raids.", "Click: take it back")
  page:Put(W.SideButton(page, "raids"))
  page:Put(UI.Check(page, "Party, raid: leader only", function() return cfg().leader end, function(on) cfg().leader = on end,
    "In the chat of your party or raid a raid is only highlighted if the leader names it, or says yes when somebody asks "
    .. "\"mc?\". Unchecked: whoever names it. The other chats are not affected."))
  page:Put(UI.Check(page, "Party, raid: keep the order the leader names, like \"mc -> gruul -> mag\"", function()
    return cfg().route
  end, function(on)
    cfg().route = on
    if not on then endRoute() end
  end, "These raids go to the top of the list with a number, and the next one stays lit until you were in it. A right click "
    .. "takes one off. It is forgotten once you leave the group."), 4)
  local text = page:Put(UI.EditBox(page, 0, "", function(value)
    value = BE.Trim(value)
    cfg().announce = value ~= "" and value ~= ANNOUNCE and value or nil
  end, "\"Announce\" writes:"), 3)
  text:SetMaxLetters(150)
  text:SetScript("OnEditFocusLost", function(self)                -- left empty: the usual one is back
    self:SetText(cfg().announce or ANNOUNCE)
    refresh()
  end)
  UI.Tip(text, "What \"Announce\" writes", "{raid} becomes the name of the raid. Empty it to get the usual text back.")
  page:Put(UI.Check(page, "As a raid warning", function() return cfg().warn end, function(on)
    cfg().warn = on
    refresh()
  end, "For \"Announce\" and \"Announce missing\", if you lead the raid or assist in it. Otherwise, and in a party, it goes into the "
    .. "normal chat of the group."))
  -- What is dangerous in a raid: a button to choose which one, and its text.
  local picks, about, dangers = { { 0, "no raid yet" } }, 0, nil
  page:Put(UI.Choice(page, "Dangers of: ", 0, picks, function() return about end, function(map)
    about = map
    page:Refresh()
  end, "Of which raid you see and change the dangers beside it."))
  dangers = page:Put(UI.EditBox(page, 0, "What is dangerous there", function(value)
    local raid = dangers.raid
    if not raid then return end
    value = BE.Trim(value)
    cfg().dangers[raid.map] = value ~= "" and value ~= DANGERS[raid.map] and value or nil
  end), 3)
  dangers:SetMaxLetters(WARNING)
  dangers:SetScript("OnEscapePressed", dangers.ClearFocus)        -- it must not empty the text
  dangers:SetScript("OnEditFocusLost", function(self)             -- left empty: the usual one is back
    if self.raid then self:SetText(dangersOf(self.raid)) end
    refresh()
  end)
  UI.Tip(dangers, "The dangers of this raid", "\"" .. NEXT .. "\" in the side window puts this behind the raid, after \"Careful:\". "
    .. "A right click on \"Announce\" does the same for any raid. Empty it to get the usual text back, if there is one.")
  page:Break()

  local heads, name, state = page.y, 200, 110
  local function head(text, x)
    local label = UI.Text(page, "GameFontNormalSmall")
    label:SetPoint("TOPLEFT", x, heads)
    label:SetText(text)
  end
  head("Raid", 13)
  head("This week", name + 15)
  head("Your group", name + state + 11)
  head("In the chat", name + state + BUTTON + UI.GAP + 11)
  head("Words it goes by, with a comma between them", name + state + 2 * (BUTTON + UI.GAP) + 19)
  page.y = heads - 18
  local list = page:Fill(newList(page, name, state, refresh))

  function page:Refresh()
    wipe(picks)
    for _, raid in ipairs(R.Open()) do picks[#picks + 1] = { raid.map, raid.name } end
    if not picks[1] then picks[1] = { 0, "no raid yet" } end
    if not openRaid(about) then about = picks[1][1] end
    self:Sync()
    all:Paint()
    local raid = openRaid(about)
    if dangers.raid ~= raid then
      dangers:ClearFocus()
      dangers.raid = raid
    end
    if not dangers:HasFocus() then dangers:SetText(raid and dangersOf(raid) or "") end
    if not text:HasFocus() then text:SetText(cfg().announce or ANNOUNCE) end
    status:SetText("A message that names a picked raid looks " .. colorCode() .. "like this|r. The color is under \"Options\", on "
      .. "the tab \"Colors\".")
    list:Fill()
  end
  return page
end

local function buildSide(window, top, bottom)
  side = CreateFrame("Frame", nil, window)
  side:SetAllPoints()
  side:Hide()
  local ahead = nextButton(side, window.inner)
  ahead:SetPoint("TOPLEFT", UI.PAD, -top)
  local list = newList(side, 150, nil, refresh)
  list:SetPoint("TOPLEFT", UI.PAD, -top - UI.LINE)
  local group = BE.Inside.Build(side)
  group:SetPoint("BOTTOMLEFT", UI.PAD, bottom)
  group:SetPoint("BOTTOMRIGHT", -UI.PAD, bottom)
  local width = (window.inner - UI.GAP) / 2
  local all = allButton(side, width, refresh)
  all:SetPoint("BOTTOMLEFT", UI.PAD, UI.FOOT)
  local chats = UI.Button(side, "Choose the chats", width, function() BE.OpenPage("raids") end)
  chats:SetPoint("LEFT", all, "RIGHT", UI.GAP, 0)
  UI.Tip(chats, "Choose the chats", "Channels, party, raid or guild: in which of them a raid is highlighted.",
    "Click: open that page")
  local function rowsNow() return max(1, min(MOST, #R.Open())) * ROW + 4 end

  -- Shares the room between the raids and the group. In a longer window everybody of the group comes first, then the raids get the
  -- rest; in a shorter one the raids scroll first.
  local function share()
    local people, more = BE.Inside.Size(), 0
    if people > 0 then
      local room, height = BE.Side.Room("raids") - UI.LINE - UI.GAP, BE.Inside.Height
      more = max(height(LEAST), min(height(people), max(height(), room - rowsNow()), room - LEAST * ROW - 4))
      group:SetHeight(more)
      more = more + UI.GAP
    end
    list:SetPoint("BOTTOMRIGHT", -UI.PAD, bottom + more)
  end

  function side:Refresh()
    all:Paint()
    ahead:Paint()
    local grouped = BE.Inside.Size() > 0
    BE.Side.Fit("raids", UI.LINE + rowsNow() + (grouped and UI.GAP + BE.Inside.Height() or 0),
      UI.LINE + LEAST * ROW + 4 + (grouped and UI.GAP + BE.Inside.Height(LEAST) or 0))
    share()
    list:Fill()
    UI.Show(group, grouped)
  end
  side:SetScript("OnShow", side.Refresh)
  side:SetScript("OnSizeChanged", share)             -- the player drags it
  return side
end

BE.Side.Add({ key = "raids", name = "Raids", title = "Raids", icon = "Interface\\Icons\\Achievement_Boss_Illidan",
  page = { "raids", "Raids" }, build = buildSide })

-- --------------------------------------------------------------- start --

BE.OnReady(function()
  C.OnChange(refresh)
  BE.OnColor(function()
    forget()
    refresh()
  end)
  BE.OnServer("SEND_CHECKPOINTS_DATA", function() BE.Once("raidways.stones", 0.1, refresh) end)      -- one more is discovered
  for event in pairs(EVENTS) do
    ChatFrame_AddMessageEventFilter(event, filter)
    if isGroup(event) then BE.On(event, function(text, author) hear(event, text, author) end) end
  end
  for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "PLAYER_UNGHOST" }) do
    BE.On(event, function()
      if route or called then BE.Once("raidways.moved", 1, moved) end
    end)
  end
  local function onGroup()
    BE.Once("raidways.members", 0.3, refresh)
    if route or called then
      BE.Once("raidways.group", 3, function()
        if BE.Inside.Size() > 0 then return end
        called = nil
        endRoute()
      end)
    end
  end
  BE.On("PARTY_MEMBERS_CHANGED", onGroup)
  BE.On("RAID_ROSTER_UPDATE", onGroup)
end)
