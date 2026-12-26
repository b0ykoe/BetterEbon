-- BetterEbon - AutoHeroBoard: accepts and turns in Hero's Call Board contracts.
--
-- Built on ProjectEbonhold.Callboard, the service the game's own board window uses. The server
-- decides everything; this file only chooses which request to send next, one at a time:
--   event -> Evaluate() -> one Claim or Accept -> server result -> fresh board -> Evaluate() ...
--
-- A board packet is large (the client parses every posted contract), so it is requested only
-- when needed. A finished contract is read from the quest log and claimed directly.
--
-- "Within n yards" compares the player's position with the contract's camp, which is part of the
-- board. Walking fires no event, so while a contract of the zone is out of reach the next look is
-- timed for when the player can have got there at the earliest.
--
-- Whoever looks for a certain instance walks into many and right out again. So the contracts of an instance
-- can wait some seconds before they are accepted; every loading screen starts that wait over. The question
-- about those left behind comes with the next search in the Dungeon Finder, or some seconds after the last
-- loading screen, but never in the middle of the next instance: there it is put off until the next chance.
--
-- A Spirit Healer's contract for a dungeon (ContractRun.lua) says which one the player is looking for. While
-- there is one, the contracts of other dungeons are only counted, until the player asks for them.

local _, BE = ...
local H = {}
BE.Board = H

local pairs, ipairs, next, type = pairs, ipairs, next, type
local lower, match, find, format = string.lower, string.match, string.find, string.format
local GetTime, max, min, ceil, sqrt = GetTime, math.max, math.min, math.ceil, math.sqrt

local AVAILABLE, ACCEPTED, COMPLETE = 0, 1, 2
local DUNGEON, RAID, OPEN_WORLD = 1, 2, 3

local SEND_GAP = 0.25          -- seconds between two requests
local ANSWER_TIMEOUT = 5       -- a request without an answer is given up
local BOARD_TIMEOUT = 3        -- the board that follows a result
local REQUEST_GAP = 5          -- between two board requests
local STALE_AFTER = 180        -- a board older than this is renewed when the place changes
local NEAR_YARDS = 12
local LOG_DELAY = 0.4
local TOP_SPEED = 40           -- yards per second, a little above the fastest flying mount
local MIN_LOOK, MAX_LOOK = 1.5, 20   -- seconds between two looks at the distance

local CB, cfg                  -- the service and our settings, set in Start
local active = false           -- event handlers installed

local place = {}               -- instance, category, names; area, lastArea, areaName
local spawnAt = 0              -- when the last loading screen ended
local leaving = {}             -- places left, not dealt with yet: name -> { setting, test }
local asking = {}              -- the same for those the open question is about
local departing                -- { name, at, going }: the finder's invitation calls out of this instance
local skipped = 0              -- contracts left alone here: the Spirit Healer's contract is for another dungeon
local anyway                   -- the instance whose contracts the player wants all the same
local pending                  -- { op, questId, title }
local waitBoardUntil = 0
local lastSend, lastRequest = 0, -100
local near, remoteRefused = nil, false
local fullAt                   -- quest count when the server said the log is full
local held, heldCount = {}, 0  -- contracts in the log: questId -> times done when taken
local hidden = false           -- some of them sit under a collapsed header
local inLogDone = {}           -- finished according to the quest log
local claimRefused = {}
local blocked = {}             -- questId -> "you" (abandoned by hand) or the server's reason
local ownAbandon = {}
local unanswered = {}
local lastLevel
local status = "Off"

-- --------------------------------------------------------------- status --

local function setStatus(text)
  if text == status then return end
  status = text
  if H.onChange then H.onChange() end
end

function H.Status() return status end
function H.Place() return place.instance, place.areaName end

function H.BlockedCount()
  local n = 0
  for _, reason in pairs(blocked) do
    if reason == "you" then n = n + 1 end
  end
  return n
end

local function say(text)
  if cfg.chat then BE.Print(text) end
end

-- ------------------------------------------------------- place matching --
-- Every hunt ends on "... in <place>.", with the client's own name of the zone or instance.

local ENGLISH = GetLocale() == "enUS" or GetLocale() == "enGB"
local questPlace = {}          -- questId -> normalized place, "" when the text names none

local function normalize(name)
  name = lower(name or "")
  return match(name, "^the (.+)$") or name
end

local function placeOf(quest)
  local known = questPlace[quest.questId]
  if not known then
    known = normalize(match(quest.objectives or "", "^.* in (.-)%.?%s*$"))
    questPlace[quest.questId] = known
  end
  return known
end

local function isIn(quest, name)
  if not name or name == "" then return false end
  if ENGLISH then return placeOf(quest) == name end
  return find(lower((quest.title or "") .. " " .. (quest.objectives or "")), name, 1, true) ~= nil
end

local function inInstance(quest, where)
  if quest.category ~= where.category then return false end
  for i = 1, #where.names do
    if isIn(quest, where.names[i]) then return true end
  end
  return false
end

local function inArea(quest, area)
  return quest.category == OPEN_WORLD and isIn(quest, area)
end

-- ---------------------------------------------------------------- rules --

-- Which setting wants this contract: "custom", "instance", "area" or nil.
local function ruleFor(quest)
  if (cfg.mode == "custom" or cfg.alsoCustom) and cfg.custom[quest.questId] then return "custom" end
  if cfg.mode == "custom" then return nil end
  if cfg.instance and place.instance and not (departing and departing.name == place.instance)
      and inInstance(quest, place) then
    return "instance"
  end
  if cfg.area and place.area and inArea(quest, place.area) then return "area" end
  return nil
end

local REPEATS = { custom = "customRepeat", instance = "instanceRepeat", area = "areaRepeat" }

local function costsGold(quest) return (quest.cost or 0) > 0 end

local function paysNothing(quest)
  return quest.paysNothing or ((quest.outleveledAbove or 0) > 0 and quest.payPct == 0)
end

local function acceptRule(quest)
  if quest.state ~= AVAILABLE or blocked[quest.questId] or costsGold(quest) then return nil end
  local rule = ruleFor(quest)
  if not rule or (rule ~= "custom" and paysNothing(quest)) then return nil end
  if (quest.done or 0) > 0 and not cfg[REPEATS[rule]] then return nil end
  return rule
end

-- --------------------------------------------------------------- access --

local function playerPosition()
  if type(EbonholdGetPlayerPosition) ~= "function" then return nil end
  local x, y = EbonholdGetPlayerPosition()
  return x, y
end

local function ownsRemoteBoard()
  local belt = ProjectEbonhold.ToolbeltService
  local state = belt and belt.GetState and belt.GetState()
  return state and state.owned and state.owned.callboard == true
end

-- The server takes accept / claim next to a board, or anywhere with the Toolbelt's board.
local function hasAccess()
  if ownsRemoteBoard() and not remoteRefused then return true end
  if not near then return false end
  if near.x then
    local x, y = playerPosition()
    if x and (x - near.x) ^ 2 + (y - near.y) ^ 2 > NEAR_YARDS ^ 2 then
      near = nil
      return false
    end
  end
  return true
end

H.HasAccess = function() return CB ~= nil and hasAccess() and true or false end

-- ------------------------------------------------------------- requests --

local function sendRequest()
  lastRequest = GetTime()
  CB.Request()
end

-- Ask for a fresh board; calls close together become one request.
function H.RequestBoard()
  if not CB then return end
  local wait = lastRequest + REQUEST_GAP - GetTime()
  if wait <= 0 then
    BE.Cancel("board.request")
    sendRequest()
  else
    BE.Once("board.request", wait, sendRequest)
  end
end

local evaluate

local function evaluateSoon(delay) BE.Once("board.evaluate", delay or 0.05, evaluate) end

-- Leave these contracts alone until the quest log, the place or the day changes.
local function refuse(request, reason)
  if request.op == "accept" then
    blocked[request.questId] = reason
  elseif request.questId then
    claimRefused[request.questId] = true
  else
    for id in pairs(inLogDone) do claimRefused[id] = true end
    for _, quest in ipairs(CB.board and CB.board.quests or {}) do
      if quest.state == COMPLETE then claimRefused[quest.questId] = true end
    end
  end
end

local function onTimeout()
  local lost = pending
  pending = nil
  if lost then
    local key = lost.op .. (lost.questId or 0)
    unanswered[key] = (unanswered[key] or 0) + 1
    if unanswered[key] >= 2 then
      unanswered[key] = nil
      refuse(lost, "no answer")
    end
  end
  H.RequestBoard()
  evaluateSoon(BOARD_TIMEOUT)
end

local function send(op, quest)
  pending = { op = op, questId = quest and quest.questId, title = quest and quest.title }
  lastSend = GetTime()
  BE.After("board.answer", ANSWER_TIMEOUT, onTimeout)
  if op == "accept" then
    CB.Accept(quest.questId)
  else
    CB.Claim(quest and quest.questId or 0)
  end
end

-- ------------------------------------------------------------- evaluate --

local function questCount()
  local _, quests = GetNumQuestLogEntries()
  return quests or 0
end

local function isFinished(quest)
  return quest.state == COMPLETE or (quest.state == ACCEPTED and inLogDone[quest.questId] == true)
end

-- The next contract to turn in; second value: how many are ready.
local function nextClaim(quests)
  local first, count = nil, 0
  for i = 1, #quests do
    local quest = quests[i]
    if isFinished(quest) and not costsGold(quest) and not claimRefused[quest.questId]
        and (cfg.completeAll or ruleFor(quest)) then
      count = count + 1
      first = first or quest
    end
  end
  return first, count
end

-- Yards from x, y to the contract's camp; nil when the server sent no position. World coordinates
-- repeat on every continent, so this is only asked for contracts of the player's own zone.
local function distanceTo(quest, x, y)
  if type(x) ~= "number" or type(y) ~= "number" or (quest.poiArea or 0) <= 0 then return nil end
  return sqrt((x - quest.poiX) ^ 2 + (y - quest.poiY) ^ 2)
end

-- The least often done contract first, so a zone is worked through before anything repeats; among
-- those the nearest. Also returns whether one waits for the landing, the yards to the nearest one that
-- is out of reach, whether one waits because the player has only just arrived in the instance, and how many
-- are left alone because the player looks for another dungeon. A contract without a position counts as near.
local function nextAccept(quests)
  local best, bestDone, bestDistance, waiting, outside, early
  local others = 0
  local where = cfg.contractOnly and place.category == DUNGEON and BE.Contract.Where(place.names) or nil
  if anyway and anyway == place.instance then where = "here" end
  local arriving = where ~= "here" and GetTime() < spawnAt + cfg.instanceDelay
  local flying = cfg.areaGrounded and (IsFlying() or UnitOnTaxi("player"))
  local x, y = playerPosition()
  for i = 1, #quests do
    local quest = quests[i]
    local rule = acceptRule(quest)
    local distance = rule == "area" and distanceTo(quest, x, y) or 0
    if rule == "instance" and where == "elsewhere" then
      others = others + 1
    elseif rule == "instance" and arriving then
      early = true
    elseif cfg.areaRange > 0 and distance > cfg.areaRange then
      outside = min(outside or distance, distance)
    elseif rule == "area" and flying then
      waiting = true
    elseif rule then
      local done = quest.done or 0
      if not best or done < bestDone or (done == bestDone and distance < bestDistance) then
        best, bestDone, bestDistance = quest, done, distance
      end
    end
  end
  return best, waiting, outside, early, others
end

local function setSkipped(count)
  if count == skipped then return end
  skipped = count
  BE.Contract.Refresh()
end

local function idleStatus(outside)
  local text
  if cfg.mode == "custom" then
    text = next(cfg.custom) and "Watching your checked contracts" or "No contract is checked in the custom list"
  elseif place.instance and skipped > 0 then
    text = format("Not the dungeon of your contract, %d left alone", skipped)
  elseif place.instance and cfg.instance then
    text = "Watching " .. place.instance
  elseif place.area and cfg.area then
    text = "Watching " .. place.areaName
    if outside then text = format("%s, next contract %d yards away", text, ceil(outside / 50) * 50) end
  else
    text = "Nothing to do here"
  end
  return heldCount > 0 and format("%s (%d in progress)", text, heldCount) or text
end

evaluate = function()
  if not active then return end
  if pending then return end
  if UnitIsDeadOrGhost("player") then return setStatus("Paused while dead") end

  local now = GetTime()
  if now < waitBoardUntil then return evaluateSoon(waitBoardUntil - now) end

  local board = CB.board
  if not board then
    if CB.enabled == false then return setStatus("The Call Board is closed by the server") end
    -- reading works everywhere, only accepting and turning in need a board nearby
    setStatus("Reading the Call Board ...")
    H.RequestBoard()
    return evaluateSoon(10)     -- a request sent during the loading screen can get lost
  end

  local claim, ready
  if cfg.complete then claim, ready = nextClaim(board.quests) end

  if not hasAccess() then
    setSkipped(0)
    if claim then return setStatus(format("%d ready to turn in - visit a Hero's Call Board", ready)) end
    return setStatus("Waiting for a Hero's Call Board (or the Toolbelt's board)")
  end

  if now < lastSend + SEND_GAP then return evaluateSoon(lastSend + SEND_GAP - now) end

  if claim then
    setStatus(ready > 1 and format("Turning in %d contracts", ready) or "Turning in " .. claim.title)
    -- 0 = every finished contract in one request, so one board comes back instead of several
    return send("claim", not (cfg.completeAll and ready > 1) and claim or nil)
  end

  if fullAt then
    setSkipped(0)
    return setStatus("Your quest log is full")
  end

  local quest, waiting, outside, early, others = nextAccept(board.quests)
  setSkipped(others)
  if quest then
    setStatus("Accepting " .. quest.title)
    return send("accept", quest)
  end
  if early then
    setStatus(format("Accepting %d seconds after you entered %s", cfg.instanceDelay, place.instance))
    return BE.Once("board.evaluate", max(0.05, spawnAt + cfg.instanceDelay - now), evaluate)
  end
  if waiting then
    setStatus("Flying - contracts are picked up once you land")
    return BE.Once("board.evaluate", 2, evaluate)
  end
  setStatus(idleStatus(outside))
  if outside then
    BE.Once("board.evaluate", max(MIN_LOOK, min(MAX_LOOK, (outside - cfg.areaRange) / TOP_SPEED)), evaluate)
  end
end

-- ------------------------------------------------------------ quest log --

-- Which held contracts are finished. At most one short pass per LOG_DELAY.
local function scanLog()
  if not active then return end
  if fullAt and questCount() < fullAt then
    fullAt = nil
    evaluateSoon()
  end
  if heldCount == 0 then hidden = false return end

  local seen, news = 0, false
  for i = 1, GetNumQuestLogEntries() do
    local _, _, _, _, isHeader, _, isComplete, _, id = GetQuestLogTitle(i)
    if not isHeader and held[id] then
      seen = seen + 1
      if isComplete == 1 then
        if not inLogDone[id] then
          inLogDone[id] = true
          claimRefused[id] = nil
          news = true
        end
      else
        inLogDone[id] = nil
      end
    end
  end
  hidden = seen < heldCount
  if news then evaluateSoon() end
end

local function onLogUpdate() BE.Once("board.log", LOG_DELAY, scanLog) end

-- "Defias Thug slain: 6/6": the only sign of progress for a quest under a collapsed header.
local function onInfoMessage(text)
  if not hidden or type(text) ~= "string" then return end
  local have, need = match(text, "(%d+)%s*/%s*(%d+)")
  if have and have == need then BE.Once("board.hidden", 1, H.RequestBoard) end
end

-- ----------------------------------------------------- service listeners --

local function scheduleReset()
  local daily, weekly = CB.GetResetTimers()
  local wait = daily
  if weekly > 0 and (wait <= 0 or weekly < wait) then wait = weekly end
  if wait <= 0 then return BE.Cancel("board.reset") end
  BE.After("board.reset", wait + 2, function()
    blocked, claimRefused, unanswered = {}, {}, {}
    if hasAccess() then H.RequestBoard() end
  end)
end

local function onBoard(board)
  waitBoardUntil = 0
  if board then
    local level = UnitLevel("player")
    -- a new run starts over at level 1 with an empty log: nothing was abandoned by hand
    local newRun = lastLevel and level < lastLevel
    lastLevel = level
    if newRun then blocked, inLogDone = {}, {} end

    local now, count = {}, 0
    for _, quest in ipairs(board.quests) do
      local id = quest.questId
      if quest.state == ACCEPTED or quest.state == COMPLETE then
        now[id] = quest.done or 0
        count = count + 1
      else
        inLogDone[id] = nil
        if held[id] and quest.state == AVAILABLE and held[id] == (quest.done or 0)
            and not ownAbandon[id] and not newRun then
          blocked[id] = "you"
        end
        ownAbandon[id] = nil
      end
    end
    held, heldCount = now, count
    scheduleReset()
    onLogUpdate()
  end
  evaluateSoon()
  if H.onChange then H.onChange(true) end
end

local function onResult(result)
  if not pending or result.op ~= pending.op then return end
  if pending.op == "accept" and result.questId ~= pending.questId then return end
  local mine = pending
  pending = nil
  BE.Cancel("board.answer")

  if result.ok then
    unanswered[mine.op .. (mine.questId or 0)] = nil
    if mine.op == "accept" then
      say("Accepted |cffffd100" .. (mine.title or "?") .. "|r")
    end
    waitBoardUntil = GetTime() + BOARD_TIMEOUT
    return evaluateSoon(BOARD_TIMEOUT)
  end

  local reason = result.reason or ""
  if reason == "far" then
    if near then near = nil else remoteRefused = true end
  elseif reason == "full" then
    fullAt = questCount()
  elseif reason ~= "dead" then
    refuse(mine, reason ~= "" and reason or "refused")
    -- the quest log and the server disagree about a turn-in: look at the server's side again
    if mine.op == "claim" then H.RequestBoard() end
  end
  evaluateSoon(SEND_GAP)
end

-- ---------------------------------------------------------------- place --

local function openContracts(test)
  local list = {}
  for _, quest in ipairs(CB.board and CB.board.quests or {}) do
    -- one that is still wanted (checked by hand, or belongs to the new place) is not asked about
    if quest.state == ACCEPTED and not inLogDone[quest.questId] and test(quest) and not ruleFor(quest) then
      list[#list + 1] = { id = quest.questId, title = quest.title }
    end
  end
  return list
end

local function left(name, choice, test)
  if choice == "keep" or cfg.mode == "custom" then return end
  local list = openContracts(test)
  if #list == 0 then return end
  if choice == "abandon" then
    BE.Quests.Abandon(list, { unfinishedOnly = true, fromLeave = true })
  else
    BE.Quests.AskLeave(name, list)
  end
end

local function isSearching()
  local mode = GetLFGMode()
  return mode == "queued" or mode == "proposal" or mode == "rolecheck"
end

local function contractsOf(where)
  return { "instanceLeave", function(quest) return inInstance(quest, where) end }
end

local function settle(name, entry)
  if not BE.Quests.IsAsking() then asking = {} end
  asking[name] = entry
  left(name, cfg[entry[1]], entry[2])
end

-- Deals with the contracts of the places left before. In the next instance only what needs no question.
local function settleLeft()
  BE.Cancel("board.leave")
  local list, inside = leaving, place.instance and not departing
  leaving = {}
  for name, entry in pairs(list) do
    if inside and cfg[entry[1]] == "ask" then leaving[name] = entry else settle(name, entry) end
  end
end

-- The invitation was declined or ran out, and the player is still in the instance.
local function onStay()
  if not departing or GetLFGMode() == "proposal" then return end
  BE.Quests.CancelLeave(departing.name)
  departing = nil
  evaluateSoon()
end

-- The Dungeon Finder searches, invites or stops: the time to ask about the contracts left behind. An
-- invitation inside an instance is about to end the visit, so its contracts belong to the question.
local function onFinder()
  local mode = GetLFGMode()
  if departing then
    if mode ~= "proposal" then BE.After("board.queue", departing.going and 15 or 3, onStay) end
  elseif mode == "proposal" and place.instance and cfg.instance and cfg.instanceLeave == "ask"
      and cfg.mode ~= "custom" then
    departing = { name = place.instance, at = GetTime() }
    leaving[place.instance] = contractsOf(place)
  end
  if next(leaving) and isSearching() and (departing or not place.instance) then settleLeft() end
end

local function onInvitationTaken()
  if departing then departing.going = true end
  onFinder()
end

local function updatePlace()
  if not active then return end
  -- on a flight path the zone changes all the time; PLAYER_CONTROL_GAINED comes at the landing.
  -- A ghost outside its instance did not leave it: PLAYER_ALIVE / PLAYER_UNGHOST call again.
  if UnitOnTaxi("player") or UnitIsDeadOrGhost("player") then return evaluateSoon() end

  local inside, kind = IsInInstance()
  local zone = GetRealZoneText()
  local instance, category
  if inside and (kind == "party" or kind == "raid") then
    instance = GetInstanceInfo()
    if not instance or instance == "" then return BE.After("board.place", 1, updatePlace) end
    category = kind == "raid" and RAID or DUNGEON
  end

  -- inside an instance the area outside is kept: walking back out is not a change of area
  local old = place
  local newArea = not inside and zone and zone ~= "" and normalize(zone) or nil
  place = {
    instance = instance, category = category,
    names = instance and { normalize(instance), normalize(zone) } or nil,
    lastArea = newArea or old.lastArea,
    areaName = newArea and zone or old.areaName,
    area = newArea,
  }
  local leftInstance = old.instance and old.instance ~= instance
  local leftArea = old.lastArea and old.lastArea ~= place.lastArea

  if instance then
    BE.Quests.CancelLeave(instance)
    leaving[instance] = nil
  end
  if newArea then
    BE.Quests.CancelLeave(zone)
    leaving[zone] = nil
  end
  -- at an invitation the question was asked before the player left
  if leftInstance and cfg.instance and not (departing and departing.name == old.instance) then
    leaving[old.instance] = contractsOf(old)
  end
  if departing and spawnAt > departing.at then departing = nil end
  if leftArea and cfg.area then
    local entry = { "areaLeave", function(quest) return inArea(quest, old.lastArea) end }
    -- left together with an instance (hearthstone, portal): one question for both
    if next(leaving) then leaving[old.areaName] = entry else settle(old.areaName, entry) end
  end
  if next(leaving) then
    local wait = not instance and isSearching() and 0 or spawnAt + cfg.leaveDelay - GetTime()
    if wait > 0 then BE.After("board.leave", wait, settleLeft) else settleLeft() end
  end

  if instance ~= old.instance then
    anyway = nil
    setSkipped(0)
  end
  if instance ~= old.instance or place.lastArea ~= old.lastArea then
    -- refusals like "you cannot take that now" may no longer hold; hand-abandoned ones stay out
    claimRefused = {}
    for id, reason in pairs(blocked) do
      if reason ~= "you" then blocked[id] = nil end
    end
    local board = CB.board
    if board and hasAccess() and GetTime() - (board.receivedAt or 0) > STALE_AFTER then H.RequestBoard() end
  end
  evaluateSoon()
end

local function onPlaceEvent() BE.After("board.place", 1, updatePlace) end

-- Every loading screen. updatePlace starts the wait for the places left again.
local function onSpawn()
  spawnAt = GetTime()
  BE.Cancel("board.leave")
  BE.Cancel("board.queue")
  local inside, kind = IsInInstance()
  if inside and (kind == "party" or kind == "raid") and BE.Quests.IsAsking() then
    -- nobody answered on the way in: ask again at the next chance
    for name, entry in pairs(asking) do leaving[name] = entry end
    BE.Quests.HideLeave()
  end
  onPlaceEvent()
end

-- --------------------------------------------------------- other events --

local BOARD_NAMES = { ["Hero's Call Board"] = true, ["Objectives Board"] = true }

local function onGossip()
  local name = GossipFrameNpcNameText and GossipFrameNpcNameText:GetText()
  if not name or not BOARD_NAMES[name] then return end
  local x, y = playerPosition()
  near = { x = x, y = y }
  -- the game's board window requests a fresh board itself when it opens
  waitBoardUntil = GetTime() + BOARD_TIMEOUT
  evaluateSoon(BOARD_TIMEOUT)
end

local function onLevelUp()
  -- other contracts are posted for the new level
  if hasAccess() then BE.After("board.level", 2, H.RequestBoard) end
end

-- Should the server hand a contract over as a quest dialog, take exactly the one asked for.
local function onQuestDetail()
  if pending and pending.op == "accept" and GetTitleText() == pending.title then AcceptQuest() end
end

local EVENTS = {
  QUEST_LOG_UPDATE = onLogUpdate,
  UI_INFO_MESSAGE = onInfoMessage,
  PLAYER_ENTERING_WORLD = onSpawn,
  ZONE_CHANGED_NEW_AREA = onPlaceEvent,
  PLAYER_CONTROL_GAINED = onPlaceEvent,
  PLAYER_ALIVE = onPlaceEvent,
  PLAYER_UNGHOST = onPlaceEvent,
  LFG_UPDATE = onFinder,
  LFG_PROPOSAL_SHOW = onFinder,
  LFG_PROPOSAL_FAILED = onFinder,
  LFG_PROPOSAL_SUCCEEDED = onInvitationTaken,
  PLAYER_LEVEL_UP = onLevelUp,
  GOSSIP_SHOW = onGossip,
  QUEST_DETAIL = onQuestDetail,
}

-- --------------------------------------------------------------- control --

local function warnAboutTwin()
  local other = rawget(_G, "AutoCallboardRuntime")
  if active and type(other) == "table" and type(other.IsStarted) == "function" and other.IsStarted() then
    BE.Print("|cffff6060EbonAPI AutoCallboard is running as well.|r Stop one of the two, they would both accept contracts.")
  end
end

local TIMERS = { "board.evaluate", "board.answer", "board.request", "board.log", "board.hidden", "board.reset",
  "board.place", "board.leave", "board.queue", "board.level", "board.twin" }

local function start()
  if active then return end
  active = true
  pending, waitBoardUntil, remoteRefused, fullAt = nil, 0, false, nil
  blocked, claimRefused, unanswered = {}, {}, {}
  for event, fn in pairs(EVENTS) do BE.On(event, fn) end
  if CB.board then onBoard(CB.board) end
  BE.After("board.place", 0.1, updatePlace)
  BE.After("board.twin", 8, warnAboutTwin)
  setStatus("Starting ...")
end

local function stop()
  if not active then return end
  active = false
  pending = nil
  for event, fn in pairs(EVENTS) do BE.Off(event, fn) end
  for i = 1, #TIMERS do BE.Cancel(TIMERS[i]) end
  place, leaving, asking, departing, anyway = {}, {}, {}, nil, nil
  setSkipped(0)
  setStatus("Off")
end

function H.IsEnabled() return cfg ~= nil and cfg.enabled end

function H.SetEnabled(on)
  if not CB then return end
  cfg.enabled = on and true or false
  if on then start() else stop() end
  if H.onChange then H.onChange() end
end

-- A setting changed: look at everything again.
function H.Changed()
  if active then evaluateSoon() end
  if H.onChange then H.onChange() end
end

-- Contracts of this dungeon that are left alone because the Spirit Healer's contract is for another one.
function H.Skipped() return skipped end

-- The player wants them all the same, for this visit.
function H.TakeAnyway()
  if not active or not place.instance then return end
  anyway = place.instance
  setSkipped(0)
  evaluateSoon()
end

-- Take contracts again that were left out because they were abandoned by hand.
function H.Unblock()
  blocked = {}
  H.Changed()
end

-- An abandon started by this addon. fromLeave: the contract may come back on the next visit.
function H.NoteAbandon(questId, fromLeave)
  if held[questId] == nil then return end
  if fromLeave then ownAbandon[questId] = true else blocked[questId] = "you" end
end

function H.SetCustom(quest, checked)
  cfg.custom[quest.questId] = checked and (quest.title or "?") or nil
  if checked then blocked[quest.questId] = nil end
end

function H.IsBoardQuest(questId)
  return CB ~= nil and CB.GetQuest(questId) ~= nil
end

-- The contract as the board has it, nil for any other quest.
function H.Quest(questId) return CB and CB.GetQuest(questId) end

function H.Quests()
  return CB and CB.board and CB.board.quests or nil
end

-- ------------------------------------------------------------- rewards --
-- field = the contract's own field; words = what a search finds it by.

H.REWARDS = {
  { field = "artisan", name = "Artisan Soul", words = "artisan souls",
    icon = "Interface\\Icons\\ability_argus_soulbombdebufflarge" },
  { field = "ashes", name = "Soul Ashes", words = "soul ashes soul ash",
    icon = "Interface\\Icons\\inv_soulash" },
  { field = "shards", name = "Soul Shards", words = "soul shards",
    icon = "Interface\\Icons\\inv_10_jewelcrafting3_soulcage_frost" },
  { field = "orbs", name = "Orb of Lost Memories", words = "orbs of lost memories orb of lost memories",
    icon = "Interface\\Icons\\inv_112_arcane_orb" },
  { field = "xp", name = "Experience", words = "experience xp", icon = "Interface\\Icons\\XP_Icon" },
  { field = "item", name = "Item", words = "item" },
  { field = "copper", name = "Gold", words = "gold money", icon = "Interface\\MoneyFrame\\UI-GoldIcon" },
}

-- How much of a reward a contract gives; 0 = not part of it.
function H.RewardAmount(quest, field)
  local amount = quest[field] or 0
  if field == "item" and amount > 0 then return max(1, quest.itemCount or 1) end
  return amount
end

local rewardText = setmetatable({}, { __mode = "k" })   -- contract -> text; gone with its board
local searchText = setmetatable({}, { __mode = "k" })

-- Short line for the list: icon and amount of every reward.
function H.RewardText(quest)
  local text = rewardText[quest]
  if text then return text end
  local parts = {}
  for _, reward in ipairs(H.REWARDS) do
    local amount = H.RewardAmount(quest, reward.field)
    if amount > 0 then
      local icon, count = reward.icon, BE.Short(amount)
      if reward.field == "item" then
        icon = GetItemIcon(quest.item) or "Interface\\Icons\\INV_Misc_QuestionMark"
        count = amount > 1 and count or ""
      elseif reward.field == "copper" then
        if amount < 100 then
          icon = "Interface\\MoneyFrame\\UI-CopperIcon"
        elseif amount < 10000 then
          icon, count = "Interface\\MoneyFrame\\UI-SilverIcon", BE.Short(amount / 100)
        else
          count = BE.Short(amount / 10000)
        end
      end
      parts[#parts + 1] = format("|T%s:12:12|t%s", icon, count)
    end
  end
  text = table.concat(parts, "  ")
  rewardText[quest] = text
  return text
end

-- Everything a search looks at. Built once per contract, again only while its item is unknown.
function H.SearchText(quest)
  local text = searchText[quest]
  if text then return text end
  local parts = { quest.title or "", quest.objectives or "", quest.description or "",
    quest.cadence == 1 and "weekly" or quest.cadence == 0 and "daily" or "once" }
  for _, reward in ipairs(H.REWARDS) do
    if H.RewardAmount(quest, reward.field) > 0 then parts[#parts + 1] = reward.words end
  end
  local itemName = (quest.item or 0) > 0 and GetItemInfo(quest.item)
  parts[#parts + 1] = itemName or nil
  text = lower(table.concat(parts, "\n"))
  if itemName or (quest.item or 0) == 0 then searchText[quest] = text end
  return text
end

-- Loads the names of the reward items. Returns true when one had to be asked for.
function H.LoadItemNames()
  local asked = false
  for _, quest in ipairs(CB and CB.board and CB.board.quests or {}) do
    if (quest.item or 0) > 0 then
      local _, now = BE.ItemName(quest.item)
      if now then asked = true end
    end
  end
  return asked
end

-- The contracts under one header of the game's board window. Its key is "category:cadence", for
-- the daily open world contracts "category:cadence:zone". Kept until the next board arrives.
local groups, groupsBoard = {}, nil

function H.Group(key)
  local board = CB and CB.board
  if not board or type(key) ~= "string" then return {} end
  if groupsBoard ~= board then groups, groupsBoard = {}, board end
  if groups[key] then return groups[key] end

  local category, cadence, zone = match(key, "^(%d+):(%d+):?(.*)$")
  category, cadence, zone = tonumber(category), tonumber(cadence), normalize(zone)
  local byZone = category == OPEN_WORLD and cadence == 0
  local list, areas = {}, {}
  if byZone then
    -- the header is named after the map; a text may name a spot inside of it
    for _, quest in ipairs(board.quests) do
      if quest.category == category and (quest.poiArea or 0) > 0 and placeOf(quest) == zone then
        areas[quest.poiArea] = true
      end
    end
  end
  for _, quest in ipairs(board.quests) do
    if quest.category == category and quest.cadence == cadence and not costsGold(quest)
        and (not byZone or placeOf(quest) == zone or areas[quest.poiArea or 0]) then
      list[#list + 1] = quest
    end
  end
  groups[key] = list
  return list
end

function H.Categories() return CB and CB.CATEGORIES or {} end

function H.IsBlocked(questId) return blocked[questId] == "you" end

-- For the contract list: a board that is missing or older than maxAge seconds is renewed.
function H.Refresh(maxAge)
  local board = CB and CB.board
  if CB and (not board or GetTime() - (board.receivedAt or 0) > maxAge) then H.RequestBoard() end
end

BE.OnReady(function()
  cfg = BE.db.board
  CB = ProjectEbonhold.Callboard
  if type(CB) ~= "table" or type(CB.OnChanged) ~= "function" then
    CB = nil
    status = "Hero's Call Board not found in Project Ebonhold"
    return
  end

  if ProjectEbonhold.L then BOARD_NAMES[ProjectEbonhold.L["Hero's Call Board"] or "Hero's Call Board"] = true end

  CB.OnChanged(function(event, payload)
    if event == "board" then
      if active then BE.Safe(onBoard, payload) elseif H.onChange then BE.Safe(H.onChange, true) end
    elseif event == "result" and active then
      BE.Safe(onResult, payload)
    end
  end)

  local belt = ProjectEbonhold.ToolbeltService
  if belt and belt.OnChange then
    belt.OnChange(function()
      remoteRefused = false
      if active and not CB.board then evaluateSoon(0.5) end
    end)
  end

  if cfg.enabled then start() end
end)
