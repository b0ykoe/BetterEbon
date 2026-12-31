-- BetterEbon - Friends: one friends list for all characters of the account.
--
-- The game keeps a friends list for each character, on the server. This one is ours: it is saved with the
-- settings, so every character of the realm sees it. A friend is a person with any number of characters.
--
-- Who is online is asked with addon messages, whispers no chat window shows. The server answers one to
-- somebody who is offline with "No player named ...", which is caught here and kept out of the chat. A
-- second one to ourselves follows each of them: the server works them off in order, so if that comes back
-- without the error before it, the friend is online, with BetterEbon or without.
--
-- Two friends who both have BetterEbon can link their lists. That happens by itself once each has the other
-- one in the list: whoever looks for a friend also asks that BetterEbon whether it knows us, which nobody
-- notices if it does not. Otherwise one asks, and the other one has to accept; adding somebody by hand asks,
-- too. They then share a key nobody else knows, and whoever writes with it is that friend, on whichever character.
-- Only linked friends are told anything: our characters with class and level, the zone we are in, and the name we gave
-- ourselves, if there is one. Whoever we ask for a link gets that name, too. It is always typed by the player, never the
-- one of the account. A nickname is what we call a friend: it stays here.
--
-- Somebody can also be added by the name they gave themself. The hidden channel of UpdateCheck.lua is asked for it, not
-- in plain words but as a number made from it, and whoever is called that answers with a whisper. Names are not unique
-- and anybody can take any, so the player chooses from those who have answered.
--
-- Whoever removes a linked friend is gone from that list as well: at once, or as soon as that friend writes to us with
-- the key we have given up. A request is no friend yet (F.IsPending), unless nobody is there who could answer it: a
-- friend without BetterEbon.
-- A character of ours is in that list once we have been online with it, unless it is hidden.
--
-- Nothing polls: friends are looked for after the login, when the page opens and on a click. A linked friend
-- who logs in says so. The page is in FriendsPage.lua.

local _, BE = ...
local F = {}
BE.Friends = F

local ipairs, pairs, next, tonumber, type = ipairs, pairs, next, tonumber, type
local lower, upper, sub, find, match = string.lower, string.upper, string.sub, string.find, string.match
local gmatch, gsub, format = string.gmatch, string.gsub, string.format
local byte = string.byte
local concat, sort, tinsert, tremove = table.concat, table.sort, table.insert, table.remove
local time, GetTime, random = time, GetTime, math.random

local PREFIX = "BetterEbonF"
local KEY_LENGTH = 16
local LOGIN_DELAY = 10         -- seconds
local RELOAD = 45              -- back on the same character within that time: a /reload, no login
local PROBE_GAP = 0.2          -- between two characters asked for
local PROBE_WAIT = 4           -- for the server's answer
local ANSWER_WAIT = 5          -- for that of a BetterEbon, once we know that somebody is online
local CHECK_GAP = 20           -- the page does not look for everybody again before that
local CHECK_OLD = 300          -- nor does a loading screen
local LIST_BYTES = 160         -- of our characters in one message, which can have 254 in all
local NICK_BYTES = 32          -- of the name somebody gives themself
local FIND_WAIT = 2.5          -- for the answers of those who are called that
local FIND_GAP = 2             -- between two such answers of ours
local MAX_FOUND = 8
local MAX_CHARS = 60           -- of one friend
local MAX_ASKS = 20            -- open requests
local ASK_AGAIN = 600          -- seconds: who takes a request back and asks again is not announced a second time before
local DAY = 86400
local ASK_KEPT, ENDED_KEPT, MINE_KEPT = 30 * DAY, 90 * DAY, 180 * DAY

local cfg                      -- { notify, realms, left, name, findable }; name: what our friends shall call us, on
                               --   every realm; findable: others can add us by it
local realm                    -- this realm's: { people, mine, rev, asks, ended, refused, named }
                               --   people: { name, nick, alias, note, chars = { [name] = { class, level, seen } },
                               --             key, state, rev }
                               --     name: the character it began with; nick: what the friend wants to be called;
                               --     alias: what we call the friend
                               --     state: nil, "asked" (by us, no answer yet) or "linked"
                               --     heard: our request has arrived there, and waits for an answer
                               --     without: the friend was online, but no BetterEbon has answered our request
                               --     kept: was in the list before we have asked, and stays if the answer is no
                               --     offer: the key we have proposed to a friend we are not linked with
                               --     apart: we do not want the link, so it does not come by itself
                               --   mine: our characters, [name] = { class, level, seen, hidden }; rev: grows with each change
                               --   asks: [name] = { key, class, level, nick, at, shown }, requests of others
                               --     shown: the player has seen the window for it
                               --   ended: [key] = when, or { at = when, chars = { [lower case name] = true } } if we
                               --     have removed the friend, and have not added one of these characters again since
                               --   refused: [lower case name] = true
                               --   named: the lists of our friends were asked for again since they have names in them
local me                       -- our name
local byName, byKey = {}, {}   -- lower case name / key -> person
local online = {}              -- person -> { name, zone, at, linked }, as far as we know
local listed = {}              -- lower case name -> online or not, from this character's own friends list
local barred = {}              -- lower case name -> true: of the other faction, the server lets nothing through
local muted = {}               -- lower case name -> { count, till, at }: "No player named" lines we have caused
local lists = {}               -- person -> { rev, count, parts }: a list that is coming in
local queue = {}               -- { person, names, i, at, login, done }
local flight                   -- the character asked for right now: { person, name, serial, task }
local serial = 0
local finding                  -- a player looked for by name: { text, name, code, looking, found }
                               --   name: the text, if it can be a character; found: [character] = { nick, class, level }
local lastFound = -FIND_GAP
local checking                 -- a look for everybody is on its way: { login }
local lastCheck = -CHECK_GAP
local factionAt

local TOKENS = {}              -- "Death Knight" -> "DEATHKNIGHT"

local watchers = {}

-- fn runs after every change of the list or of who is online, so it has to merge bursts.
function F.OnChange(fn) watchers[#watchers + 1] = fn end

local function changed()
  for i = 1, #watchers do watchers[i]() end
end

-- -------------------------------------------------------------- people --

local function reindex()
  byName, byKey = {}, {}
  for _, person in ipairs(realm.people) do
    if person.key or person.offer then byKey[person.key or person.offer] = person end
    for name in pairs(person.chars) do byName[lower(name)] = person end
  end
end

local function isMine(name)
  for own in pairs(realm.mine) do
    if lower(own) == lower(name) then return true end
  end
  return lower(name) == lower(me)
end

-- "bob " -> "Bob", nil for anything that cannot be a character's name
local function cleanName(text)
  local name = BE.Trim(text)
  if #name < 2 or #name > 24 or find(name, "[%s%d%c%p]") then return nil end
  return upper(sub(name, 1, 1)) .. lower(sub(name, 2))
end

-- What others say their level is; nil for anything that cannot be one.
local function levelOf(text)
  local level = tonumber(text)
  return level and level > 0 and level < 256 and level or nil
end

-- What a player calls themself or a friend: any text, but nothing that could break a message or a line of ours.
local function cleanNick(text)
  text = BE.Trim((gsub(text or "", "[%c|;]", "")))
  if #text > NICK_BYTES then           -- not in the middle of a letter, which can have several bytes
    text = BE.Trim((gsub(sub(text, 1, NICK_BYTES), "[\192-\255][\128-\191]*$", "")))
  end
  return text ~= "" and text or nil
end

function F.NameOf(person) return person.alias or person.nick or person.name end

local function dropPerson(person)
  for i = #realm.people, 1, -1 do
    if realm.people[i] == person then tremove(realm.people, i) end
  end
  online[person], lists[person] = nil, nil
end

-- Makes a character one of this person's. It may have been in the list as somebody else before.
local function claim(person, name)
  local other = byName[lower(name)]
  if other == person then return end
  local info = {}
  if other then
    for char, old in pairs(other.chars) do
      if lower(char) == lower(name) then
        info = old
        other.chars[char] = nil
      end
    end
    if online[other] and lower(online[other].name) == lower(name) then online[other] = nil end
    -- nobody can be reached there any more: the same friend, who has linked with us a second time
    if not next(other.chars) then
      if other.key then realm.ended[other.key] = time() end
      person.note, person.nick = person.note or other.note, person.nick or other.nick
      person.alias = person.alias or other.alias
      dropPerson(other)
    end
  end
  person.chars[name] = info
  reindex()
end

local function newPerson(name, note)
  -- back after we had removed this friend: who has not heard of that yet shall not remove us because of it
  for key, one in pairs(realm.ended) do
    if type(one) == "table" and one.chars and one.chars[lower(name)] then realm.ended[key] = one.at end
  end
  local person = { name = name, note = note, chars = { [name] = {} } }
  realm.people[#realm.people + 1] = person
  byName[lower(name)] = person
  return person
end

local function fillChar(person, name, class, level)
  local char = person.chars[name]
  if not char then return end
  if class and RAID_CLASS_COLORS[class] then char.class = class end
  char.level = levelOf(level) or char.level
end

local function setOnline(person, name, zone, linked)
  local was = online[person]
  local same = was and was.name == name and was or nil
  online[person] = { name = name, zone = zone or same and same.zone, at = GetTime(), linked = linked or same and same.linked }
  barred[lower(name)] = nil
  if person.chars[name] then person.chars[name].seen = time() end
  changed()
end

local function setOffline(name)
  if UnitIsConnected(name) then return end       -- only known of our group: the game sees that character online
  local person = byName[lower(name)]
  if person and online[person] and lower(online[person].name) == lower(name) then
    online[person] = nil
    changed()
  end
end

-- ------------------------------------------------------------- sending --

local function mine()
  local own = realm.mine[me]
  if not own then
    own = {}
    realm.mine[me] = own
    realm.rev = realm.rev + 1
  end
  local _, class = UnitClass("player")
  own.class, own.level, own.seen = class, UnitLevel("player"), time()
  return own
end

function F.IsHidden() return realm.mine[me] and realm.mine[me].hidden or false end

local function say(name, text)
  if name ~= me then
    local mute = muted[lower(name)]
    if not mute or mute.till < GetTime() then
      mute = { count = 0 }
      muted[lower(name)] = mute
    end
    mute.count, mute.till = mute.count + 1, GetTime() + PROBE_WAIT + 1
  end
  SendAddonMessage(PREFIX, text, "WHISPER", name)
end

-- "N": this key is no longer good. "D": and we have removed the friend. BetterEbon before 1.19 only knows the first
-- one; the key of the other one comes second, so that it does not take that for a yes.
local function sayEnded(name, key)
  if F.IsHidden() then return end
  if type(realm.ended[key]) == "table" then say(name, "D;1;" .. key) end
  say(name, "N;" .. key)
end

-- "H": here I am, and you? "A": the answer to it. login: we have just come online.
local function sayStatus(name, kind, key, login)
  if F.IsHidden() then return end
  local own = mine()
  local zone = gsub(GetRealZoneText() or "", "[;|]", " ")
  say(name, format("%s;%s;%s;%d;%d;%d;%s", kind, key, own.class, own.level, realm.rev, login and 1 or 0, zone))
end

local KEY_CHARS = "abcdefghijkmnpqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789"

local function newKey()
  local key = {}
  for i = 1, KEY_LENGTH do
    local at = random(#KEY_CHARS)
    key[i] = sub(KEY_CHARS, at, at)
  end
  return concat(key)
end

-- "M": you are in my list, am I in yours? If so, this is the key.
local function sayOffer(name, key)
  if not F.IsHidden() then say(name, "M;" .. key) end
end

-- "Q": may we link our lists? At its end is the name we gave ourselves, which only BetterEbon 1.18 leaves out.
local function sayRequest(name, key)
  if F.IsHidden() then return end
  local own = mine()
  say(name, format("Q;%s;%s;%d;%s", key, own.class, own.level, cfg.name or ""))
end

-- "C": our name and our characters, in as many messages as they need. last: this character has just been
-- hidden, and the list without it is the last thing it says.
local function sayList(name, key, last)
  if F.IsHidden() and not last then return end
  mine()
  local parts, text = {}, ""
  for char, own in pairs(realm.mine) do
    if not own.hidden then
      local entry = format("%s,%s,%d", char, own.class, own.level)
      if text ~= "" and #text + #entry + 1 > LIST_BYTES then
        parts[#parts + 1] = text
        text = ""
      end
      text = text == "" and entry or text .. "," .. entry
    end
  end
  parts[#parts + 1] = text
  for i = 1, #parts do say(name, format("C;%s;%d;%d;%d;%s;%s", key, realm.rev, i, #parts, cfg.name or "", parts[i])) end
end

-- ------------------------------------------------------ who is online? --

local probeNext

local function finish(result)
  local done = flight
  flight = nil
  BE.Cancel("friends.wait")
  local person, name = done.person, done.name
  if byName[lower(name)] == person then
    if result == "on" then
      done.task.done = true
      setOnline(person, name)
      if person.state == "asked" and not person.heard and not F.IsHidden() then
        BE.After("friends.answer." .. name, ANSWER_WAIT, function()
          if person.state ~= "asked" or person.heard then return end
          person.without, person.kept = true, true         -- a friend from now on
          changed()
        end)
      end
    elseif result ~= "unknown" then
      barred[lower(name)] = result == "faction" or nil
      setOffline(name)
    end
  end
  BE.After("friends.probe", PROBE_GAP, probeNext)
end

-- Our name or our characters have changed. Linked friends we know to be online get the news now, the
-- others with the next message.
local function mineChanged(last)
  realm.rev = realm.rev + 1
  for person, state in pairs(online) do
    if person.state == "linked" and state.linked then sayList(state.name, person.key, last) end
  end
  changed()
end

local function playerLink(name) return "|cffffd100|Hplayer:" .. name .. "|h[" .. name .. "]|h|r" end

-- "Bob", or "Bob as [Alt]"; the name in brackets can be clicked for a whisper
local function onlineAs(person)
  local name = online[person].name
  return name == F.NameOf(person) and playerLink(name) or F.NameOf(person) .. " as " .. playerLink(name)
end

local function checked()
  local login = checking and checking.login
  checking = nil
  changed()
  if not login or not cfg.notify then return end
  local names = {}
  for _, person in ipairs(realm.people) do
    if online[person] and not F.IsPending(person) then names[#names + 1] = onlineAs(person) end
  end
  if #names > 0 then BE.Print("Friends online: " .. concat(names, ", ")) end
end

-- Whether we have nothing to say to this friend, and only want to know who is online.
local function isQuiet(person) return F.IsHidden() or not person.key and person.apart end

-- Asks for one character at a time, of each friend until one of them is found.
function probeNext()
  if flight then return end
  local task = queue[1]
  if not task then return checked() end
  local person, state = task.person, online[task.person]
  task.i = task.i + 1
  local name = task.names[task.i]
  if task.done or not name or state and state.at >= task.at and (state.linked or isQuiet(person)) then
    tremove(queue, 1)
    changed()
    return probeNext()
  end
  local low = lower(name)
  if byName[low] ~= person then return probeNext() end       -- removed or moved meanwhile
  if listed[low] == false then                               -- the game's own list knows it already
    setOffline(name)
    return probeNext()
  end
  serial = serial + 1
  flight = { person = person, name = name, serial = serial, task = task }
  if isQuiet(person) then
    say(name, "P")
  elseif person.state == "asked" then
    sayRequest(name, person.key)
  elseif person.key then
    sayStatus(name, "H", person.key, task.login)
  else
    person.offer = person.offer or newKey()
    byKey[person.offer] = person
    sayOffer(name, person.offer)
  end
  say(me, "E;" .. serial)
  BE.After("friends.wait", PROBE_WAIT, function() finish("unknown") end)
end

-- The character seen last comes first.
local function charsOf(person)
  local names, now = {}, online[person] and online[person].name
  for name in pairs(person.chars) do names[#names + 1] = name end
  sort(names, function(a, b)
    if (a == now) ~= (b == now) then return a == now end
    local x, y = person.chars[a].seen or 0, person.chars[b].seen or 0
    if x ~= y then return x > y end
    return a < b
  end)
  return names
end

local function taskFor(person, login)
  return { person = person, names = charsOf(person), i = 0, at = GetTime(), login = login }
end

-- Looks for one friend, before everybody else.
function F.Look(person)
  tinsert(queue, 1, taskFor(person))
  if not flight then BE.Once("friends.probe", 0.05, probeNext) end
  changed()
end

function F.Check(login)
  lastCheck = GetTime()
  if #realm.people == 0 then return end
  login = login or checking and checking.login or false     -- the page was opened in the middle of it
  ShowFriends()              -- asks the server for the game's own list, whose friends need no question
  queue = {}
  for pass = 1, 2 do         -- first those who can answer
    for _, person in ipairs(realm.people) do
      if (person.key ~= nil) == (pass == 1) then queue[#queue + 1] = taskFor(person, login) end
    end
  end
  checking = { login = login }
  if not flight then BE.After("friends.probe", 0.5, probeNext) end
  changed()
end

function F.CheckIfOld()
  if GetTime() - lastCheck > CHECK_GAP then F.Check() end
end

function F.IsLooking(person)
  if not person then return checking ~= nil end
  for i = 1, #queue do
    if queue[i].person == person and not queue[i].done then return true end
  end
  return false
end

-- --------------------------------------------------------------- links --

local function endLink(person)
  if not person.key then return end
  person.key, person.state, person.rev, person.heard = nil, nil, nil, nil
  person.without, person.kept = nil, nil
  lists[person] = nil
  if online[person] then online[person].linked = nil end
  reindex()
  changed()
end

local function setLinked(person, key)
  local before = person.state
  person.key, person.state, person.heard, person.offer, person.apart = key, "linked", nil, nil, nil
  person.without, person.kept = nil, nil
  for name in pairs(person.chars) do realm.asks[name] = nil end
  reindex()
  if before == "linked" then return end
  BE.Print(format(before == "asked" and "%s accepted: you are linked and see each other on every character."
    or "You and %s have each other in the list: you are linked and see each other on every character.", F.NameOf(person)))
end

-- Whether a link with this friend may come about without a click.
local function isWanted(person, sender)
  return person and not person.apart and not realm.refused[lower(sender)] and not F.IsHidden()
end

-- Both want the link. Each may have sent the other one a key: both take the lower one. The "H" that confirms it
-- is answered, so each side hears about the other one's characters.
-- sayOwn: how to send ours
local function meet(person, sender, key, sayOwn)
  local own = person.key or person.offer
  if person.state == "linked" then       -- but not over there, where the list was begun anew
    realm.ended[own] = time()
    person.rev, own = nil, nil
  end
  if not own or key < own then
    setLinked(person, key)
    sayStatus(sender, "H", key)
  else
    setLinked(person, own)
    sayOwn(sender, own)
  end
  setOnline(person, sender, nil, true)
end

-- Somebody has us in their list. The player is not told, unless it is mutual.
local function onOffer(person, sender, key)
  if person and person.state == "linked" then
    claim(person, sender)
    setOnline(person, sender, nil, true)
    return sayStatus(sender, "H", key)
  end
  local known = byName[lower(sender)]
  if isWanted(known, sender) then meet(known, sender, key, sayOffer) end
end

local announced = {}          -- [character] = when the player was told about a request of it

-- A request that was taken back.
local function dropAsk(key)
  for name, ask in pairs(realm.asks) do
    if ask.key == key then realm.asks[name] = nil end
  end
  changed()
end

-- Our request was turned down.
local function onDeclined(person)
  BE.Print(format("%s has declined your friend request.", F.NameOf(person)))
  local kept = person.kept
  endLink(person)
  if kept then
    person.apart = true
  else
    dropPerson(person)
    reindex()
  end
  changed()
end

-- "D": the friend has removed us, or has taken a request back. So we are off each other's list.
local function onRemoved(key)
  local person = byKey[key]
  if not person or person.key ~= key then return dropAsk(key) end
  if person.state == "asked" then return onDeclined(person) end
  BE.Print(format("%s has removed you as a friend, so you are off each other's list.", F.NameOf(person)))
  dropPerson(person)
  reindex()
  changed()
end

-- "R": our request has arrived, and the player there has to answer it. The key does not come first, because
-- BetterEbon before 1.17 takes every message that begins with the key of its request for a yes.
local function onArrived(text)
  local person = byKey[match(text, "^1;(%w+)$") or ""]
  if person and person.state == "asked" and not person.heard then
    person.heard, person.without = true, nil
    changed()
  end
end

-- Somebody would like to link with us.
local function onRequest(person, sender, key, body)
  local class, level, nick = match(body, "^(%u+);(%d+);(.*)$")
  if not class then return end
  nick = cleanNick(nick)
  local known = byName[lower(sender)]
  if person then                                   -- accepted already
    person.nick = nick or person.nick
    if person.state ~= "linked" then setLinked(person, key) end
    claim(person, sender)
    fillChar(person, sender, class, level)
    setOnline(person, sender, nil, true)
    return sayStatus(sender, "H", key)
  elseif realm.ended[key] then
    return sayEnded(sender, key)
  elseif isWanted(known, sender) then              -- is in our list: no question
    fillChar(known, sender, class, level)
    known.nick = nick or known.nick
    return meet(known, sender, key, sayRequest)
  elseif realm.refused[lower(sender)] then         -- the answer is still no
    if not F.IsHidden() then say(sender, "N;" .. key) end
    return
  end
  local asks, count = realm.asks, 0
  for _ in pairs(asks) do count = count + 1 end
  local before = asks[sender]
  if not before and count >= MAX_ASKS then return end
  -- neither a new key nor asking again and again is new: nobody can fill the chat with it
  local told = announced[lower(sender)]
  local new = not before and not (told and GetTime() - told < ASK_AGAIN)
  asks[sender] = { key = key, class = RAID_CLASS_COLORS[class] and class or nil, level = levelOf(level),
    nick = nick, at = time(), shown = not new and (not before or before.shown) or nil }
  if not F.IsHidden() then say(sender, "R;1;" .. key) end
  if new then
    announced[lower(sender)] = GetTime()
    BE.Print(playerLink(sender) .. (nick and " (" .. nick .. ")" or "")
      .. " has added you as a friend. |cffffd100/be friends|r to answer.")
  end
  changed()
  F.onAsk()
end

local function onStatus(person, sender, kind, body)
  local class, level, rev, login, zone = match(body, "^(%u+);(%d+);(%d+);([01]);(.*)$")
  if not class then return end
  fillChar(person, sender, class, level)
  zone = sub(gsub(zone, "[%c|]", ""), 1, 40)
  setOnline(person, sender, zone ~= "" and zone or nil, true)
  if kind == "H" then
    sayStatus(sender, "A", person.key)
    -- the game itself tells about those on this character's own friends list
    if login == "1" and cfg.notify and listed[lower(sender)] == nil then
      BE.Print(onlineAs(person) .. " has come online.")
    end
  end
  if tonumber(rev) ~= person.rev and not F.IsHidden() then say(sender, "L;" .. person.key) end
end

local function onList(person, body)
  local rev, i, count, nick, text = match(body, "^(%d+);(%d+);(%d+);([^;]*);(.*)$")
  rev, i, count = tonumber(rev), tonumber(i), tonumber(count)
  if not rev or i < 1 or i > count or count > 20 then return end
  local list = lists[person]
  if not list or list.rev ~= rev or list.count ~= count then
    list = { rev = rev, count = count, parts = {} }
    lists[person] = list
  end
  list.parts[i] = text
  for n = 1, count do
    if not list.parts[n] then return end
  end
  lists[person] = nil

  local chars, found = {}, 0
  for text, class, level in gmatch(concat(list.parts, ","), "([^,]+),(%u+),(%d+)") do
    local name = cleanName(text)
    local owner = name and byName[lower(name)]
    -- a character that is in the list as somebody else moves only once it writes to us itself
    if name and found < MAX_CHARS and (not owner or owner == person) and not isMine(name) then
      found = found + 1
      realm.asks[name] = nil                     -- the same friend has asked from there as well
      chars[name] = { class = RAID_CLASS_COLORS[class] and class or nil, level = levelOf(level),
        seen = person.chars[name] and person.chars[name].seen }
    end
  end
  person.rev, person.nick = rev, cleanNick(nick)
  -- the list always has the character it comes from, unless that one has just been hidden
  if online[person] and not chars[online[person].name] then online[person] = nil end
  if found > 0 then
    person.chars = chars
    if not chars[person.name] then person.name = charsOf(person)[1] end        -- deleted or hidden by now
    reindex()
  end
  changed()
end

-- ------------------------------------------------------ found by name --

local function codeOf(name)
  local code = 5381
  name = lower(name)
  for i = 1, #name do code = (code * 33 + byte(name, i)) % 2147483648 end
  return format("%08x", code)
end

-- Somebody looks for a player: is it us? "F": yes, and this is the character.
local function onSearch(sender, code)
  if sender == me or not cfg.name or not cfg.findable or F.IsHidden() or codeOf(cfg.name) ~= code then return end
  if realm.refused[lower(sender)] or GetTime() - lastFound < FIND_GAP then return end
  lastFound = GetTime()
  local own = mine()
  say(sender, format("F;%s;%s;%d;%s", code, own.class, own.level, cfg.name))
end

local function onFound(sender, body)
  if not finding or not finding.looking then return end
  local code, class, level, nick = match(body, "^(%x+);(%u+);(%d+);(.*)$")
  nick = cleanNick(nick)
  if code ~= finding.code or not nick or lower(nick) ~= lower(finding.text) then return end
  local count = 0
  for _ in pairs(finding.found) do count = count + 1 end
  if count >= MAX_FOUND then return end
  finding.found[sender] = { nick = nick, class = RAID_CLASS_COLORS[class] and class or nil, level = levelOf(level) }
end

-- ----------------------------------------------------------- receiving --

local function onMessage(prefix, text, channel, sender)
  if prefix ~= PREFIX or channel ~= "WHISPER" or not sender or not text then return end
  local kind, rest = match(text, "^(%u);?(.*)$")
  if kind == "E" then
    if sender == me and flight and tonumber(rest) == flight.serial then finish("on") end
    return
  end
  if not kind or sender == me then return end
  if kind == "R" then return onArrived(rest) end
  if kind == "F" then return onFound(sender, rest) end
  if kind == "D" then return onRemoved(match(rest, "^1;(%w+)$") or "") end
  local key, body = match(rest, "^(%w+);?(.*)$")
  if not key or #key ~= KEY_LENGTH then return end           -- "P" has none and wants no answer
  local person = byKey[key]
  -- only the character we have proposed a key to can take it
  if person and not person.key and byName[lower(sender)] ~= person then return end
  if kind == "Q" then return onRequest(person, sender, key, body) end
  if kind == "M" then return onOffer(person, sender, key) end
  if not person then
    if kind == "N" then return dropAsk(key) end
    if kind == "H" and realm.ended[key] then sayEnded(sender, key) end
    return
  elseif kind == "N" then
    if person.state == "asked" then return onDeclined(person) end
    return endLink(person)
  end
  if person.state ~= "linked" then setLinked(person, key) end
  claim(person, sender)
  if kind == "H" or kind == "A" then
    onStatus(person, sender, kind, body)
  elseif kind == "L" then
    sayList(sender, key)
  elseif kind == "C" then
    onList(person, body)
  end
end

-- "%s has gone offline." -> "^(.+) has gone offline%.$"
local function toPattern(text)
  if type(text) ~= "string" then return "^\n\n$" end
  text = gsub(text, "[%(%)%.%%%+%-%*%?%[%]%^%$]", "%%%0")
  return "^" .. gsub(text, "%%%%s", "(.+)") .. "$"
end

local NOT_FOUND = toPattern(ERR_CHAT_PLAYER_NOT_FOUND_S)
local CAME_ON, WENT_OFF = toPattern(ERR_FRIEND_ONLINE_SS), toPattern(ERR_FRIEND_OFFLINE_S)

local function onSystem(text)
  local name = match(text, NOT_FOUND)
  if name then
    local mute = muted[lower(name)]
    if mute and mute.count > 0 then mute.count, mute.at = mute.count - 1, GetTime() end
    if flight and lower(flight.name) == lower(name) then return finish("off") end
    return setOffline(name)
  elseif text == ERR_CHAT_WRONG_FACTION then
    if not flight then return end
    factionAt = GetTime()
    return finish("faction")
  end
  name = match(text, WENT_OFF)
  if name then return setOffline(name) end
  name = match(text, CAME_ON)
  local person = name and byName[lower(name)]
  if not person then return end
  setOnline(person, name)
  if person.state == "asked" and not person.heard then      -- now our request can arrive
    listed[lower(name)] = true
    F.Look(person)
  end
end

-- Hides the errors our own messages cause, and only those: a whisper of the player still gets its answer.
local function filter(_, _, text)
  local now, name = GetTime(), match(text or "", NOT_FOUND)
  if name then
    local mute = muted[lower(name)]
    return mute ~= nil and (mute.at == now or mute.count > 0 and mute.till >= now)
  end
  return text == ERR_CHAT_WRONG_FACTION and (flight ~= nil or factionAt == now)
end

-- The game's own friends list of this character.
local function readList()
  listed = {}
  for i = 1, (GetNumFriends()) do
    local name, level, class, area, connected = GetFriendInfo(i)
    if name and name ~= UNKNOWN then
      listed[lower(name)] = connected and true or false
      local person = byName[lower(name)]
      if person and connected then
        fillChar(person, name, TOKENS[class or ""], level)
        setOnline(person, name, area ~= "" and area or nil)
      elseif person then
        setOffline(name)
      end
    end
  end
end

-- Who is in our group is online, whether our questions have found that character or not.
local function readGroup()
  local raid = GetNumRaidMembers()
  for i = 1, raid > 0 and raid or GetNumPartyMembers() do
    local unit = (raid > 0 and "raid" or "party") .. i
    local name, server = UnitName(unit)
    local person = name and (server or "") == "" and byName[lower(name)]
    if person and not UnitIsConnected(unit) then
      setOffline(name)
    elseif person and not (online[person] and online[person].name == name) then
      local _, class = UnitClass(unit)
      fillChar(person, name, class, UnitLevel(unit))
      setOnline(person, name)
      if lastCheck > 0 and not isQuiet(person) then F.Look(person) end       -- before: the first check asks everybody
    end
  end
end

local function readGroupSoon() BE.Once("friends.group", 0.3, readGroup) end

-- ------------------------------------------------------- for the page --

function F.People() return realm.people end
function F.Asks() return realm.asks end
function F.Online(person) return online[person] end
function F.IsBarred(person)
  for name in pairs(person.chars) do
    if not barred[lower(name)] then return false end
  end
  return next(person.chars) ~= nil
end
F.CharsOf = charsOf

-- Whether the friend has not said yes to us yet, and could.
function F.IsPending(person) return person.state == "asked" and not person.without end

function F.Notify() return cfg.notify end
function F.SetNotify(value) cfg.notify = value end

function F.Mine() return realm.mine end

-- The name linked friends see instead of the character they have added; nil = none.
function F.MyName() return cfg.name end

function F.SetMyName(text)
  local name = cleanNick(text)
  if name == cfg.name then return end
  cfg.name = name
  for _, one in pairs(cfg.realms) do       -- the friends there ask for it once we meet
    if one ~= realm then one.rev = (one.rev or 1) + 1 end
  end
  mineChanged()
end

function F.Findable() return cfg.findable end
function F.SetFindable(value) cfg.findable = value end

-- What we call a friend. Nobody else is told.
function F.SetAlias(person, text)
  person.alias = cleanNick(text)
  changed()
end

function F.SetHidden(name, value)
  local own = realm.mine[name]
  if not own then return end
  own.hidden = value or nil
  mineChanged(name == me and value)
  if name == me and not value then F.Check() end
end

-- For characters that were deleted. One that logs in again is back.
function F.Forget(name)
  if name == me or not realm.mine[name] then return end
  realm.mine[name] = nil
  mineChanged()
end

-- one: what the player there has answered, if it was found by name
local function addChar(name, one)
  local person = newPerson(name)
  if one then
    person.nick = one.nick
    fillChar(person, name, one.class, one.level)
  end
  realm.refused[lower(name)] = nil
  if F.IsHidden() then F.Look(person) else F.Ask(person) end
end

-- Everybody who is called that has answered by now. If nobody has, the name can still be that of a character.
local function endFind()
  local text, name, count = finding.text, finding.name, 0
  local known = name and byName[lower(name)]                -- has come into the list meanwhile
  for char in pairs(finding.found) do
    if byName[lower(char)] then
      known = byName[lower(char)]
      finding.found[char] = nil
    else
      count = count + 1
    end
  end
  finding.looking = false
  if count == 0 then
    finding = nil
    if known then
      BE.Print(format("%s is in your list already, as %s.", text, F.NameOf(known)))
    elseif name then
      addChar(name)
    else
      BE.Print(format("Nobody called \"%s\" has answered. Your friend has to be online, with this version of BetterEbon "
        .. "and that text as \"My name\". The name of a character works, too.", text))
    end
  end
  changed()
end

local function lookUp(text, name)
  local code = codeOf(text)
  if not BE.Update.Search(code) then return false end
  finding = { text = text, name = name, code = code, looking = true, found = {} }
  BE.After("friends.find", FIND_WAIT, endFind)
  changed()
  return true
end

-- The search for a player by name, for the page; nil without one.
function F.Found() return finding end

-- Adds one of those who were found, or the character that is called so itself. Without a name: none of them.
function F.Choose(name)
  local one = finding and finding.found[name or ""]
  finding = nil
  if name and not byName[lower(name)] then addChar(name, one) end
  changed()
end

-- Adds somebody by hand, and asks the player there. text: a character, or what a player calls themself. exact: only the
-- former. Returns whether there is something to it.
function F.Add(text, exact)
  local name, wish = cleanName(text), cleanNick(text)
  if not wish then
    BE.Print("Type the name of a character or what a friend has as \"My name\", or target somebody.")
    return false
  elseif name and isMine(name) or cfg.name and lower(wish) == lower(cfg.name) then
    BE.Print("That is you.")
    return false
  elseif name and byName[lower(name)] then
    BE.Print(format("%s is in your list already, as %s.", name, F.NameOf(byName[lower(name)])))
    return true
  elseif finding and finding.looking then
    return false
  elseif not exact and lookUp(wish, name) then
    return true
  elseif name then
    addChar(name)
    return true
  end
  BE.Print("That cannot be the name of a character. To find a friend by \"My name\", \"New versions\" has to be on "
    .. "under Options: it uses the same hidden channel, which is joined some seconds after the login.")
  return false
end

function F.Import()
  local count = 0
  for i = 1, (GetNumFriends()) do
    local name, level, class, _, _, _, note = GetFriendInfo(i)
    if name and name ~= UNKNOWN and not byName[lower(name)] and not isMine(name) then
      local person = newPerson(name, note and note ~= "" and note or nil)
      realm.refused[lower(name)] = nil
      fillChar(person, name, TOKENS[class or ""], level)
      count = count + 1
    end
  end
  readList()
  BE.Print(count == 0 and "Everybody on this character's friends list is in here already."
    or format("Added %d from this character's friends list.", count))
  if count > 0 then F.Check() else changed() end
end

function F.SetNote(person, text)
  text = gsub(BE.Trim(text), "|", "")
  person.note = text ~= "" and text or nil
  changed()
end

-- The characters of a friend who is not linked, typed by hand.
function F.SetChars(person, text)
  local names = {}
  for word in gmatch(text, "[^,;%s]+") do
    local name = cleanName(word)
    local owner = name and byName[lower(name)]
    if not name or isMine(name) then
      BE.Print(word .. " is not the name of a friend's character.")
    elseif owner and owner ~= person and owner.key then
      BE.Print(format("%s belongs to %s.", name, F.NameOf(owner)))
    else
      names[#names + 1] = name
    end
  end
  if #names == 0 then return end
  local old = person.chars
  for _, name in ipairs(names) do claim(person, name) end
  person.chars = {}
  for _, name in ipairs(names) do person.chars[name] = old[name] or {} end
  if not person.chars[person.name] then person.name = names[1] end
  if online[person] and not person.chars[online[person].name] then online[person] = nil end
  reindex()
  F.Look(person)
end

-- kept: the friend is in the list already, and stays there if the answer is no
function F.Ask(person, kept)
  if person.key then return end
  if F.IsHidden() then return BE.Print("This character is hidden from your friends, so it cannot ask anybody.") end
  for name in pairs(person.chars) do
    if realm.asks[name] then return F.Accept(name) end      -- both want it
  end
  person.key, person.state, person.heard, person.offer, person.apart = person.offer or newKey(), "asked", nil, nil, nil
  person.kept, person.without = kept, nil
  for name in pairs(person.chars) do realm.refused[lower(name)] = nil end
  reindex()
  F.Look(person)
end

-- Takes the request back but keeps the friend, and keeps a link from coming by itself.
function F.Unlink(person)
  local key, state = person.key, online[person]
  person.apart, person.offer = true, nil
  if not key then
    reindex()
    return changed()
  end
  realm.ended[key] = time()
  if state and not F.IsHidden() then say(state.name, "N;" .. key) end
  endLink(person)
end

-- Takes a request back. Who was a friend before it stays one.
function F.TakeBack(person)
  if person.kept then F.Unlink(person) else F.Remove(person) end
end

-- Off the list, on both sides. Whoever is offline hears about it with the next "H".
function F.Remove(person)
  local key, state = person.key or person.offer, online[person]
  if key then
    local chars = {}
    for name in pairs(person.chars) do chars[lower(name)] = true end
    realm.ended[key] = { at = time(), chars = chars }
    local name = state and state.name or charsOf(person)[1]
    if person.key and name and not barred[lower(name)] then sayEnded(name, key) end
  end
  dropPerson(person)
  reindex()
  changed()
end

function F.Accept(name)
  local ask = realm.asks[name]
  if not ask then return end
  if F.IsHidden() then return BE.Print("This character is hidden from your friends. Show it first, or answer on another one.") end
  local person = byName[lower(name)] or newPerson(name)
  if person.key then realm.ended[person.key] = time() end
  dropAsk(ask.key)                     -- also from other characters of the same friend
  realm.refused[lower(name)] = nil
  person.key, person.state, person.rev, person.heard = ask.key, "linked", nil, nil
  person.offer, person.apart, person.nick = nil, nil, ask.nick or person.nick
  person.without, person.kept = nil, nil
  reindex()
  fillChar(person, name, ask.class, ask.level)
  F.Look(person)
end

function F.Decline(name)
  local ask = realm.asks[name]
  if not ask then return end
  dropAsk(ask.key)
  realm.ended[ask.key], realm.refused[lower(name)] = time(), true
  if not F.IsHidden() then say(name, "N;" .. ask.key) end
  changed()
end

-- --------------------------------------------------------------- start --

local function forget(list, kept)
  for key, value in pairs(list) do
    if time() - (type(value) == "table" and (value.at or value.seen) or value) > kept then list[key] = nil end
  end
end

BE.OnReady(function()
  cfg, me = BE.db.friends, UnitName("player")
  local name = GetRealmName() or "?"
  if type(cfg.realms[name]) ~= "table" then
    cfg.realms[name] = { people = {}, mine = {}, rev = 1, asks = {}, ended = {}, refused = {} }
  end
  realm = cfg.realms[name]
  mine()
  if not realm.named then                          -- BetterEbon 1.18 has read the lists without the names in them
    realm.named = true
    for _, person in ipairs(realm.people) do
      person.rev = nil
      if person.state == "asked" then person.kept = true end         -- it did not remember who was a friend before
    end
  end
  forget(realm.asks, ASK_KEPT)
  forget(realm.ended, ENDED_KEPT)
  local before, after = 0, 0
  for _ in pairs(realm.mine) do before = before + 1 end
  forget(realm.mine, MINE_KEPT)                    -- deleted by now, most likely
  for _ in pairs(realm.mine) do after = after + 1 end
  if after < before then realm.rev = realm.rev + 1 end
  reindex()
  for _, names in ipairs({ LOCALIZED_CLASS_NAMES_MALE, LOCALIZED_CLASS_NAMES_FEMALE }) do
    for token, localized in pairs(names) do TOKENS[localized] = token end
  end

  ChatFrame_AddMessageEventFilter("CHAT_MSG_SYSTEM", filter)
  BE.On("CHAT_MSG_ADDON", onMessage)
  BE.Update.onSearch = onSearch
  BE.On("CHAT_MSG_SYSTEM", onSystem)
  BE.On("FRIENDLIST_UPDATE", function() BE.Once("friends.list", 0.2, readList) end)
  BE.On("PARTY_MEMBERS_CHANGED", readGroupSoon)
  BE.On("RAID_ROSTER_UPDATE", readGroupSoon)
  BE.On("PARTY_MEMBER_ENABLE", readGroupSoon)
  BE.On("PARTY_MEMBER_DISABLE", readGroupSoon)
  readGroupSoon()
  -- Nobody tells us about a friend who logs off and is not on this character's own list, and an answer can get lost.
  BE.On("PLAYER_ENTERING_WORLD", function()
    BE.Once("friends.world", 5, function()
      if lastCheck > 0 and GetTime() - lastCheck > CHECK_OLD then F.Check() end
    end)
  end)
  BE.On("PLAYER_LOGOUT", function()
    mine()
    cfg.left = { name = me, at = time() }
  end)

  local left = cfg.left
  local reloaded = type(left) == "table" and left.name == me and time() - left.at < RELOAD
  BE.After("friends.login", LOGIN_DELAY, function()
    F.Check(not reloaded)
    F.onAsk()
  end)
end)
