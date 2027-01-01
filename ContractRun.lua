-- BetterEbon - Contract run: finds the dungeon of the Spirit Healer's contract with few clicks.
--
-- The Spirit Healer hands out contracts like "Kill every boss of Maraudon", but the Dungeon Finder only knows
-- random dungeons. So the player searches, sees which one it is, leaves and searches again. A small bar has the
-- next step on one button: "Search" outside, "Enter" for the invitation, "Leave" in another dungeon.
--
-- "Auto" searches and leaves by itself until the player is in the right dungeon. It has to be started by hand, does
-- not survive a /reload, and stops when something is not as expected. Only the invitation still needs the player:
-- the client takes the answer from a real click alone, which our button hands on to the one in the game's window.
--
-- The bar also sets the difficulty of the search. The server keeps that one and the finder's own window shows it, so
-- we only ask for another one and read along what it answers. Above Normal the server's UI asks before each search,
-- because players had overlooked the difficulty. On the bar it stands beside the button, so the bar says yes to it.
--
-- Whoever joins and leaves quickly gets ahead of the server and the client, so the bar never takes more than one step at a
-- time: after a loading screen it waits until the finder knows its dungeons again, a refused step gives the button back at
-- once with what the game has said about it, and where the client hangs on to an old invitation or search, the button gives
-- that up. Inside a dungeon such leftovers do not count, and one that is still there on the way out can go at once. One that
-- does not go away is ignored from then on.
--
-- AutoHeroBoard asks Where() and leaves the contracts of other dungeons alone. The second button of the bar
-- accepts them all the same, for those who stay.

local _, BE = ...
local UI = BE.UI
local C = {}
BE.Contract = C

local _G, ipairs, pairs, type = _G, ipairs, pairs, type
local tonumber, tostring, strsplit = tonumber, tostring, strsplit
local lower, match, find, format = string.lower, string.match, string.find, string.format
local min, max = math.min, math.max

local TAKEN, DONE = 1, 2    -- state of a contract
local ZONE_KILLS = 1        -- kind of a contract; the others are "every boss of" an instance
local ANSWER = 4            -- seconds a click gets to show an effect
local ENTERING = 8          -- seconds from the accepted invitation to the loading screen, at most
local SETTLE = 2.5          -- seconds after a loading screen until the next step, at most: until the finder is ready
local READY = 0.3           -- seconds from its answer until then
local AGAIN = 1.5           -- seconds after a step that did not work until the next one
local STUCK = 10            -- seconds until the button gives up an accepted invitation that leads nowhere
local STUCK_LONG = 50       -- the same with others, who get some time to answer, and for a search the server is silent about
local AUTO_PAUSE = 2        -- seconds before each step of the auto mode: time to look around and to stop it
local AUTO_TRIES = 3        -- steps in a row without an effect until it gives up
local ASK_PAUSE = 2         -- seconds between two questions to the server about locked dungeons, at least
local GO_WIDTH = 104
local CONFIRM = "EBONHOLD_LFD_TORMENT_CONFIRM"     -- the server's question before a search above Normal
local BUSY = { search = "Searching ...", enter = "Entering ...", again = "Entering ...", leave = "Leaving ...",
  cancel = "Canceling ..." }

-- What the game says when it refuses a step.
local REFUSALS = {}
for _, name in ipairs({ "CANT_USE_BATTLEGROUND", "CANT_USE_DUNGEONS", "DESERTER_PARTY", "DESERTER_PLAYER",
    "GET_INFO_TIMEOUT", "GROUP_FULL", "INVALID_SLOT", "MEMBERS_NOT_PRESENT", "MISMATCHED_SLOTS", "NO_LFG_OBJECT",
    "NO_ROLES_SELECTED", "NO_SLOTS_PARTY", "NO_SLOTS_PLAYER", "NO_SLOTS_SELECTED", "PENDING", "RANDOM_COOLDOWN_PARTY",
    "RANDOM_COOLDOWN_PLAYER", "ROLE_CHECK_FAILED", "ROLE_CHECK_FAILED_NOT_VIABLE", "ROLE_CHECK_FAILED_TIMEOUT",
    "PARTY_PLAYERS_FROM_DIFFERENT_REALMS", "TOO_MANY_MEMBERS" }) do
  if _G["ERR_LFG_" .. name] then REFUSALS[_G["ERR_LFG_" .. name]] = true end
end
for _, name in ipairs({ "ERR_PARTY_LFG_TELEPORT_IN_COMBAT", "ERR_NOT_WHILE_FALLING", "ERR_INVALID_TELEPORT_LOCATION",
    "ERR_NOT_WHILE_FATIGUED", "ERR_PLAYER_DEAD", "ERR_NOT_IN_COMBAT" }) do
  if _G[name] then REFUSALS[_G[name]] = true end
end

-- The dungeons by the map id a contract carries: the client's own name (Map.dbc) and the entries of the Dungeon
-- Finder that lead there (LFGDungeons.dbc), one for each wing. Wailing Caverns and the Stockade have a map of
-- their own in the finder, so two maps share an entry. Raids are not in the finder, a contract for one changes
-- nothing here.
local DUNGEONS = {
  [33] = { "Shadowfang Keep", 8 }, [34] = { "Stormwind Stockade", 12 }, [36] = { "Deadmines", 6 },
  [43] = { "Wailing Caverns", 1 }, [47] = { "Razorfen Kraul", 16 }, [48] = { "Blackfathom Deeps", 10 },
  [70] = { "Uldaman", 22 }, [90] = { "Gnomeregan", 14 }, [109] = { "Sunken Temple", 28 },
  [129] = { "Razorfen Downs", 20 }, [189] = { "Scarlet Monastery", 18, 163, 164, 165 },
  [209] = { "Zul'Farrak", 24 }, [229] = { "Blackrock Spire", 32 }, [230] = { "Blackrock Depths", 30, 276 },
  [269] = { "Opening of the Dark Portal", 171 }, [289] = { "Scholomance", 2 }, [329] = { "Stratholme", 40, 274 },
  [349] = { "Maraudon", 26, 272, 273 }, [389] = { "Ragefire Chasm", 4 }, [429] = { "Dire Maul", 34, 36, 38 },
  [540] = { "Hellfire Citadel: The Shattered Halls", 138 },
  [542] = { "Hellfire Citadel: The Blood Furnace", 137 }, [543] = { "Hellfire Citadel: Ramparts", 136 },
  [545] = { "Coilfang: The Steamvault", 147 }, [546] = { "Coilfang: The Underbog", 146 },
  [547] = { "Coilfang: The Slave Pens", 140 }, [552] = { "Tempest Keep: The Arcatraz", 174 },
  [553] = { "Tempest Keep: The Botanica", 173 }, [554] = { "Tempest Keep: The Mechanar", 172 },
  [555] = { "Auchindoun: Shadow Labyrinth", 151 }, [556] = { "Auchindoun: Sethekk Halls", 150 },
  [557] = { "Auchindoun: Mana-Tombs", 148 }, [558] = { "Auchindoun: Auchenai Crypts", 149 },
  [560] = { "The Escape From Durnholde", 170 }, [574] = { "Utgarde Keep", 202 },
  [575] = { "Utgarde Pinnacle", 203 }, [576] = { "The Nexus", 225 }, [578] = { "The Oculus", 206 },
  [585] = { "Magister's Terrace", 198 }, [595] = { "The Culling of Stratholme" },
  [599] = { "Halls of Stone", 208 }, [600] = { "Drak'Tharon Keep", 214 }, [601] = { "Azjol-Nerub", 204 },
  [602] = { "Halls of Lightning", 207 }, [604] = { "Gundrak", 216 }, [608] = { "Violet Hold", 220 },
  [619] = { "Ahn'kahet: The Old Kingdom", 218 }, [632] = { "The Forge of Souls", 251 },
  [650] = { "Trial of the Champion", 245 }, [658] = { "Pit of Saron", 253 }, [668] = { "Halls of Reflection" },
  [801] = { "Wailing Caverns Lite", 1 }, [804] = { "The Stockade", 12 },
}

-- The random dungeons the server chooses from by level: Classic, Burning Crusade, Lich King. It draws only from
-- the one that fits the level of the player.
local RANDOM = { 258, 259, 261 }

local bar
local enter                 -- lies on the bar's button while there is an invitation
local waiting               -- the step just done, until it shows an effect: "search", "enter", "leave", or "again" = in
                            -- once more, after an invitation that has led nowhere, or "cancel"
local readyAt = 0           -- when the next step may be done
local refused               -- what the game has said against the last step
local blocked               -- until when the finder does not let the player search, if that was the reason
local ignored               -- what the client hangs on to although the last "cancel" has changed nothing: a mode of the
                            -- finder that does not count until it is another one
local open, openSince       -- what the client still has open while the player is outside: "enter" = an accepted
                            -- invitation, "search" = the queue; and since when
local leftover = false      -- whether that was there already on the way out of a dungeon of the finder
local cameOut = false       -- whether the player was in such a dungeon a moment ago
local cancelledAt = 0       -- when we have given one up
local joining = false       -- true while a search is sent, and whether the game has got it
local joined = false
local stranded = false      -- an invitation was accepted, but the player is still outside
local auto = false          -- whether the auto mode runs
local tries = 0             -- its steps in a row without an effect
local asked                 -- whether the last search has left the server's question to the player
local held                  -- the tier the server has for the next search, 1 is Normal; nil until it has said so
local wanted                -- the one just picked, until the server has answered
local tiers = {}            -- those this character may pick, as UI.Choice takes them
local closedFor             -- key of the contract whose bar the player closed outside
local closedHere = false    -- closed inside a dungeon: until the next loading screen
local greeted = false       -- already said that this is the right dungeon
local askedLocks = false    -- whether the server was asked which dungeons are locked, since that may have changed
local askedAt = -ASK_PAUSE  -- when it was asked last
local labels = {}           -- row of the Spirit Healer's window -> our text on it: whether the finder has its dungeon
local entries               -- every entry of the finder in DUNGEONS, put together on first use
local lastList, lastKey     -- of the contracts, as last seen

local function service() return ProjectEbonhold.Contracts or {} end

-- The contract for a dungeon that is taken and still counts at this level.
local function current()
  local contracts = service()
  for _, contract in ipairs(contracts.list or {}) do
    if contract.state == TAKEN and contract.kind ~= ZONE_KILLS and DUNGEONS[contract.mapId]
        and not (contracts.Outgrown and contracts.Outgrown(contract)) then
      return contract
    end
  end
end

local function nameOf(contract)
  return contract.name ~= "" and contract.name or DUNGEONS[contract.mapId][1]
end

local function goalOf(contract)
  return service().Describe and service().Describe(contract) or nameOf(contract)
end

-- ------------------------------------------------------------- place --

local function normalize(name)
  name = lower(name or "")
  return match(name, "^the (.+)$") or name
end

-- names: how the client calls the dungeon the player is in, lower case and without "the". Returns "here",
-- "elsewhere", or nil without a contract for a dungeon.
function C.Where(names)
  local contract = current()
  if not contract then return nil end
  local own = DUNGEONS[contract.mapId]
  local wanted = { [normalize(nameOf(contract))] = true, [normalize(own[1])] = true }
  for _, other in pairs(DUNGEONS) do
    if own[2] and other[2] == own[2] then wanted[normalize(other[1])] = true end
  end
  for i = 1, #names do
    if wanted[names[i]] then return "here" end
  end
  return "elsewhere"
end

local function isSearching()
  local mode = GetLFGMode()
  if mode ~= ignored then ignored = nil end
  return not ignored and (mode == "queued" or mode == "rolecheck" or mode == "proposal")
end

-- "outside", "here", "elsewhere", or nil where the bar has no business.
local function whereAmI()
  local inside, kind = IsInInstance()
  if not inside then return "outside" end
  if kind ~= "party" then return nil end
  local instance = GetInstanceInfo()
  if not instance or instance == "" then
    BE.Once("contract.refresh", 1, C.Refresh)
    return nil
  end
  return C.Where({ normalize(instance), normalize(GetRealZoneText()) })
end

-- ------------------------------------------------------------ chance --
-- Whether the Dungeon Finder can bring the dungeon of a contract at all, from the client's own list of dungeons
-- and what the server says about each of them.

-- The same two questions the finder's own window asks each time it is opened.
local function sendLocks()
  askedAt = GetTime()
  RequestLFDPlayerLockInfo()
  RequestLFDPartyLockInfo()
end

-- The client keeps the last answer and is not told when a lock begins or ends. So whatever may change one, and
-- whoever looks at one, takes askedLocks back.
local function askLocks()
  if askedLocks or not RequestLFDPlayerLockInfo then return end
  askedLocks = true
  BE.Once("contract.locks", max(0, askedAt + ASK_PAUSE - GetTime()), sendLocks)
end

-- The levels at which the finder draws this entry: its own, as far as its random dungeon goes.
local function levelsOf(entry)
  local _, _, from, to, _, _, _, expansion = GetLFGDungeonInfo(entry)
  if not from then return nil end
  for _, random in ipairs(RANDOM) do
    local _, _, first, last, _, _, _, of = GetLFGDungeonInfo(random)
    if first and of == expansion then return max(from, first), min(to, last) end
  end
end

-- Why the server keeps this entry from the player or someone of the party, in the game's words; nil if it does not.
local function lockOf(entry)
  for i = 1, GetLFDLockPlayerCount() do
    local _, reason = GetLFDLockInfo(entry, i)
    if reason and reason ~= 0 then return LFDConstructDeclinedMessage(entry) or "It is locked for you." end
  end
end

-- How many of these entries can be drawn at this level, the first reason against one, and the levels of them all.
local function count(entries, first, level)
  local open, reason, lowest, highest = 0, nil, nil, nil
  for i = first, #entries do
    local from, to = levelsOf(entries[i])
    if from and from <= to then
      lowest, highest = min(lowest or from, from), max(highest or to, to)
      if level >= from and level <= to then
        local lock = lockOf(entries[i])
        if lock then reason = reason or lock else open = open + 1 end
      end
    end
  end
  return open, reason, lowest, highest
end

local function everyEntry()
  if entries then return entries end
  local seen = {}
  entries = {}
  for _, dungeon in pairs(DUNGEONS) do
    for i = 2, #dungeon do
      if not seen[dungeon[i]] then
        seen[dungeon[i]] = true
        entries[#entries + 1] = dungeon[i]
      end
    end
  end
  return entries
end

local function good(text) return "|cff40ff40" .. text .. "|r" end
local function notYet(text) return "|cffff9040" .. text .. "|r" end
local function bad(text) return "|cffff6060" .. text .. "|r" end

-- true or false, a text, and the same in two or three words; nil when the contract is not for a dungeon.
function C.Chance(contract)
  local dungeon = contract.kind ~= ZONE_KILLS and DUNGEONS[contract.mapId]
  if not dungeon then return nil end
  if not dungeon[2] then
    return false, "The Dungeon Finder does not have this dungeon. You have to walk in.", bad("Not in finder")
  end
  local level = UnitLevel("player")
  local open, reason, from, to = count(dungeon, 2, level)
  if open > 0 then
    return true, format("The Dungeon Finder can bring it: %d of the %d dungeons open to you.", open,
      (count(everyEntry(), 1, level))), good("In finder")
  end
  if reason then return false, "The Dungeon Finder does not bring it: " .. reason, bad("Locked") end
  if not from then return nil end
  if level < from then
    return false, from == to and format("Not yet: the Dungeon Finder brings it only at level %d.", from)
      or format("Not yet: the Dungeon Finder brings it from level %d to %d.", from, to), notYet("From level " .. from)
  elseif level > to then
    return false, format("No longer: the Dungeon Finder brings it only up to level %d. You have to walk in.", to),
      bad("Up to level " .. to)
  end
  return false, format("The Dungeon Finder does not bring it at level %d.", level), bad("Not in finder")
end

local function addChance(contract)
  local possible, text = C.Chance(contract)
  if not text then return end
  if possible then
    GameTooltip:AddLine(text, 0.50, 0.84, 0.63, true)
  else
    GameTooltip:AddLine(text, 1, 0.38, 0.38, true)
    askedLocks = false          -- perhaps no longer: the answer brings the window and the bar up to date
    askLocks()
  end
end

-- The rows of the Spirit Healer's window say in short whether the finder has the dungeon, below the bonus on the
-- right. They have a tooltip of their own; the whole text is one more line in it.
local function onCard(card)
  local contract = card.data
  if not contract or contract.state == DONE then return end
  addChance(contract)
  GameTooltip:Show()
end

local function dressCards()
  local list = _G.EbonholdContractsFrame and _G.EbonholdContractsFrame.child
  if not list then return end
  askLocks()
  for _, card in ipairs({ list:GetChildren() }) do
    local contract, label = card.data, labels[card]
    if contract and not label then
      label = UI.Text(card, "GameFontHighlightSmall", "RIGHT")
      label:SetPoint("TOPRIGHT", -10, -27)
      labels[card] = label
      card:HookScript("OnEnter", onCard)
    end
    if label then label:SetText(contract and contract.state ~= DONE and select(3, C.Chance(contract)) or "") end
  end
end

-- --------------------------------------------------------------- bar --

local function settings() return BE.db.contract end

local function stopAuto(reason)
  if not auto then return end
  auto, tries = false, 0
  BE.Cancel("contract.auto")
  if reason then BE.Print("Auto stopped: " .. reason) end
  C.Refresh()
end

-- As the Dungeon Finder calls it.
local function tierName(tier)
  local finder = ProjectEbonhold.DungeonFinder
  return finder and finder.TierName and finder.TierName(tier) or BE.Stats.TierName(tier - 1)
end

-- The window with the server's question whether to search at this difficulty: its name, if it is open.
local function question() return StaticPopup_Visible(CONFIRM) end

-- Says yes to it, but only if it names the difficulty that the bar shows. Returns whether it is still open.
local function answer()
  local window = question()
  if not window then return false end
  if not held then return true end
  local text = _G[window .. "Text"]:GetText() or ""
  local _, last = find(text, tierName(held), 1, true)
  if not last or match(text, "^%w", last + 1) then return true end        -- "Torment X" is not "Torment XI"
  _G[window .. "Button1"]:Click()
  return false
end

local onError

-- The last step is over: it has worked, or it will not any more.
local function settle()
  waiting = nil
  BE.Cancel("contract.wait")
  BE.Off("UI_ERROR_MESSAGE", onError)
  BE.Off("CHAT_MSG_SYSTEM", onError)
end

local function noEffect()
  if waiting == "search" and question() then      -- the player has not answered it yet
    return BE.After("contract.wait", ANSWER, noEffect)
  end
  local step = waiting
  settle()
  readyAt = GetTime() + AGAIN
  if step == "leave" and whereAmI() == "elsewhere" and not refused then
    BE.Print("The server did not take you out. Try it once more, use the eye at the minimap, or walk out.")
  elseif step == "enter" or step == "again" then
    stranded = IsPartyLFG() and not IsInInstance() and true or false
  elseif step == "search" then
    local ends = refused and (GetLFGDeserterExpiration() or GetLFGRandomCooldownExpiration())
    if ends and ends > GetTime() then blocked = ends end
  elseif step == "cancel" then
    ignored = GetLFGMode()
  end
  if auto and step then
    tries = tries + 1
    if step == "search" and asked then
      stopAuto("you did not confirm the search.")
    elseif step == "search" and blocked then
      stopAuto(format("the Dungeon Finder lets you search again in %s.", BE.Clock(blocked - GetTime())))
    elseif tries >= AUTO_TRIES then
      stopAuto(refused and "the game says: " .. refused
        or step == "leave" and "the server does not take you out."
        or step == "search" and "the search does not start." or "you did not get into the dungeon.")
    end
  end
  C.Refresh()
end

-- The game refuses the step: no need to wait any longer.
function onError(text)
  if not waiting or not REFUSALS[text or ""] then return end
  refused = text
  noEffect()
end

local function await(step, seconds)
  waiting, refused, stranded = step, nil, false
  BE.On("UI_ERROR_MESSAGE", onError)
  BE.On("CHAT_MSG_SYSTEM", onError)
  BE.After("contract.wait", seconds, noEffect)
  C.Refresh()
end

-- Whether the finder is not ready for a step yet.
local function isSettling() return GetTime() < readyAt end

local canceling = false     -- true while we leave the queue, not the player

local function act(step)
  if waiting or not step or isSettling() or (step == "search" and wanted) then return end
  await(step, ANSWER)
  if step == "leave" then
    LFGTeleport(true)
  elseif step == "again" then
    LFGTeleport(false)
  elseif step == "cancel" then
    canceling, cancelledAt = true, GetTime()
    LeaveLFG()
    canceling = false
  elseif step == "search" then
    blocked, joining, joined = nil, true, false
    LFDQueueFrame_Join()        -- the way of the finder's own button: difficulty, questions and all
    asked = answer()
    joining = false
    if not joined and not asked and waiting then
      -- The server's UI has not even sent it, and only says why. One reason is a locked difficulty on display in the
      -- finder's window: the answer to this sets it back to the one that counts.
      ProjectEbonhold.sendToServer(ProjectEbonhold.CS.REQUEST_LFG_TORMENT_DATA, "")
      noEffect()
    end
  end
end

-- Keeps open, leftover and cameOut up to date.
local function lookOpen(where)
  local now
  if where == "outside" then
    if waiting == "leave" then cameOut = true end
    local mode, answer = GetLFGMode()
    now = isSearching() and (mode == "proposal" and answer == "accepted" and "enter" or mode == "queued" and "search") or nil
  elseif where and IsPartyLFG() then
    cameOut = true
  end
  if now ~= open then open, openSince, leftover = now, GetTime(), now ~= nil and cameOut end
  if not IsInInstance() then cameOut = false end          -- also without a contract
end

-- Whether that takes so long that nothing comes of it any more. Looks again when it will be.
local function isStuck()
  if not open then return false end
  if leftover then return true end
  local alone = open == "enter" and (select(10, GetLFGProposal()) or 1) <= 1
  local left = openSince + (alone and STUCK or STUCK_LONG) - GetTime()
  if left > 0 then BE.After("contract.stuck", left + 0.1, C.Refresh) end
  return left <= 0
end

local function canSearch() return type(LFD_IsEmpowered) ~= "function" or LFD_IsEmpowered() end

local function autoStep()
  if not auto or waiting then return end
  if UnitAffectingCombat("player") or UnitIsDeadOrGhost("player") then return end
  local where = whereAmI()
  if where == "elsewhere" then
    act("leave")
  elseif where ~= "outside" or not canSearch() then
    return
  elseif isStuck() then
    act("cancel")
  elseif not isSearching() then
    act(stranded and "again" or "search")
  end
end

local function isRunning(contract)
  return service().IsRunning and service().IsRunning(contract) or false
end

-- What the auto mode makes of the situation. The next step comes after a pause.
local function drive(contract, where)
  if not auto or not where then return end
  if where == "here" then
    stopAuto()                  -- greet() has told the player
  elseif UnitIsDeadOrGhost("player") then
    stopAuto("you are dead.")
  elseif where == "outside" and isRunning(contract) then
    stopAuto("the time of your contract is running already.")
  elseif C.Chance(contract) == false then
    stopAuto("the Dungeon Finder cannot bring this dungeon.")
  elseif where == "outside" and not isSearching() and BE.Limit.Wait() then
    stopAuto("you had every dungeon of this hour. The next one is free in " .. select(2, BE.Limit.Wait()) .. ".")
  elseif not waiting and (where ~= "outside" or isStuck() or not isSearching()) and not UnitAffectingCombat("player") then
    BE.Once("contract.auto", max(AUTO_PAUSE, readyAt - GetTime()), autoStep)
  end
end

local function toggleAuto()
  local contract = current()
  if auto then return stopAuto("you turned it off.") end
  if not contract then return end
  auto, tries = true, 0
  BE.Print("Auto: searches and leaves until you are in " .. nameOf(contract) .. ". Only the invitation needs your click.")
  C.Refresh()
end

local function pickTier(tier)
  if tier == held or wanted or waiting or auto or isSearching() then return end
  wanted = tier
  BE.After("contract.tier", ANSWER, function()
    wanted = nil
    BE.Print("The server did not answer. The difficulty is still " .. tierName(held) .. ".")
    stopAuto("the difficulty was not changed.")
    C.Refresh()
  end)
  ProjectEbonhold.sendToServer(ProjectEbonhold.CS.REQUEST_LFG_TORMENT_SET, tostring(tier))
  C.Refresh()
end

-- "<tier>|<highest this character may pick>|<highest of the finder>|...". The question for it, which is empty, comes
-- back to us as well.
local function onTiers(body)
  local now, top, most = strsplit("|", body)
  now, top = tonumber(now), tonumber(top)
  if not (now and top) then return end
  held = now
  top = max(held, min(top, tonumber(most) or top))
  for i = #tiers, top + 1, -1 do tiers[i] = nil end
  for i = #tiers + 1, top do tiers[i] = { i, tierName(i) } end
  C.Refresh()
end

-- "OK,<tier>" or "FAIL,<reason>"; the reason is written into the chat by the finder. Our own request, which is only a
-- number, comes back as well.
local function onTierSet(body)
  local answer, value = match(body, "^(%a+),(.*)$")
  if not answer then return end
  if answer == "OK" then held = tonumber(value) or held end
  if wanted then
    wanted = nil
    BE.Cancel("contract.tier")
    if answer ~= "OK" then stopAuto("the difficulty was not changed.") end
  end
  C.Refresh()
end

-- "Enter" can only be a button of the game's secure kind, and those cannot be shown, hidden or moved in combat.
-- It is not tied to the bar, else that would hold for the bar as well.
local function buildEnter()
  if not LFDDungeonReadyDialogEnterDungeonButton then return end
  enter = CreateFrame("Button", "BetterEbonEnterButton", UIParent, "SecureActionButtonTemplate")
  enter:SetSize(GO_WIDTH, 22)
  enter:SetFrameStrata("HIGH")
  enter:SetAttribute("type", "click")
  enter:SetAttribute("clickbutton", LFDDungeonReadyDialogEnterDungeonButton)
  local function dress(hover)                        -- like a button of ours that is selected
    local r, g, b = UI.ACCENT[1], UI.ACCENT[2], UI.ACCENT[3]
    UI.Skin(enter, r * 0.55, g * 0.55, b * 0.55, 1, 0.32)
    if hover then enter:SetBackdropBorderColor(r, g, b, 1) end
  end
  dress()
  local text = UI.Text(enter, "GameFontHighlightSmall", "CENTER")
  text:SetPoint("CENTER")
  text:SetText("Enter")
  enter:SetScript("OnEnter", function(self)
    dress(true)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText("Enter", 1, 0.82, 0)
    GameTooltip:AddLine("The Dungeon Finder has found a group. The same as \"Enter Dungeon\" in its own window.", 1, 1, 1, true)
    UI.Hint("Click: go in")
    GameTooltip:Show()
  end)
  enter:SetScript("OnLeave", function()
    dress()
    GameTooltip:Hide()
  end)
  enter:SetScript("OnHide", function(self)           -- it goes away under the mouse with the click
    dress()
    if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
  end)
  enter:Hide()
end

local function showEnter(shown)
  if InCombatLockdown() then return end
  if shown and not enter then buildEnter() end
  if not enter then return end
  local x, y = bar and bar.go:GetLeft(), bar and bar.go:GetBottom()
  if not shown or not x or not y then return enter:Hide() end
  enter:ClearAllPoints()
  enter:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", x, y - UIParent:GetBottom())       -- see push() of InfoBar.lua
  enter:Show()
end

local function close()
  local contract = current()
  stopAuto("you closed the bar.")
  if whereAmI() == "outside" then closedFor = contract and contract.key else closedHere = true end
  C.Refresh()
end

local function showGoal()
  local contract = current()
  if not contract then return false end
  GameTooltip:SetText(nameOf(contract), 1, 0.82, 0)
  GameTooltip:AddLine(goalOf(contract), 1, 1, 1, true)
  addChance(contract)
end

local function build()
  -- once it is moved, the "Enter" button follows
  bar = UI.Bar(52, settings(), showGoal, close,
    "Closes the bar for this contract, in a dungeon only for this visit. /be contract brings it back.", C.Refresh)
  bar.text = UI.Text(bar, "GameFontHighlightSmall")
  bar.text:SetPoint("TOPLEFT", 8, -7)
  bar.text:SetPoint("TOPRIGHT", -44, -7)
  bar.text:SetHeight(12)

  bar.go = UI.Button(bar, "", GO_WIDTH, function() act(bar.step) end)
  bar.go:SetPoint("BOTTOMLEFT", 8, 6)
  bar.auto = UI.Button(bar, "", 62, toggleAuto)
  bar.auto:SetPoint("LEFT", bar.go, "RIGHT", UI.GAP, 0)
  bar.take = UI.Button(bar, "", 136, function()
    stopAuto("you stay here.")
    BE.Board.TakeAnyway()
  end)
  bar.take:SetPoint("LEFT", bar.auto, "RIGHT", UI.GAP, 0)
  UI.Tip(bar.take, "Accept them anyway",
    "Accepts the Hero's Call Board contracts of this dungeon, although your Spirit Healer's contract is for another one. Only for this visit.",
    "Click: accept them")
  bar.tier = UI.Choice(bar, "Tier: ", 136, tiers, function() return wanted or held end, pickTier,
    "The difficulty of the next dungeon, the same as in the Dungeon Finder. The bar searches at exactly this one, without the question of the finder. It cannot be changed while you search or while Auto runs.")
  bar.tier:SetPoint("LEFT", bar.auto, "RIGHT", UI.GAP, 0)      -- in the place of the one above, which is only for inside
end

local HINTS = { leave = "Click: leave the dungeon", cancel = "Click: give it up", again = "Click: go in", search = "Click: search" }

local function setStep(step, label, active, tip)
  bar.step = step
  bar.go:SetLabel(label)
  bar.go:SetActive(active)
  bar.go.tipHint = tip and HINTS[step]
  UI.Tip(bar.go, label, tip)
end

local function greet(contract)
  if greeted then return end
  greeted = true
  if isRunning(contract) then return end    -- known already, after a /reload
  local text = "This is it: " .. nameOf(contract)
  if RaidNotice_AddMessage and RaidWarningFrame then
    RaidNotice_AddMessage(RaidWarningFrame, text, ChatTypeInfo["RAID_WARNING"])
  end
  BE.Print(text .. ", the dungeon of your contract.")
end

-- What the game has said against the last step, for a tooltip.
local function said() return refused and "\n\n|cffff6060The last try: " .. refused .. "|r" or "" end

-- Whether the bar has something to offer; fills it if so. Second value: whether an invitation waits for a click.
local function paint(contract, where)
  if not where or where == "here" then return false end
  local outside = where == "outside"
  if outside then
    if closedFor == contract.key or UnitIsDeadOrGhost("player") then return false end
    if isRunning(contract) then return false end          -- its dungeon is found
  elseif closedHere then
    return false
  end

  if not bar then build() end
  local name = "|cffffd100" .. nameOf(contract) .. "|r"
  local goal = goalOf(contract)
  local possible, chance = C.Chance(contract)
  if chance then goal = goal .. ".\n\n" .. (possible and good or bad)(chance) end
  bar.text:SetText((possible == false and "|cffff6060Not in the finder:|r " or outside and "Contract: "
    or "Not your contract: ") .. name)
  local count = outside and 0 or BE.Board.Skipped()
  UI.Show(bar.take, count > 0)
  bar.take:SetLabel(format("Accept %d here", count))
  UI.Show(bar.tier, outside and held ~= nil)
  if held then
    bar.tier:Sync()
    bar.tier:SetActive(canSearch() and not (wanted or waiting or auto or isSearching()))
  end
  bar.auto:SetLabel(auto and "Stop" or "Auto")
  bar.auto:SetSelected(auto)
  bar.auto:SetActive(auto or (possible ~= false and canSearch()))
  UI.Tip(bar.auto, auto and "Stop" or "Auto", "Searches and leaves by itself until you are in the dungeon of your contract. You only "
    .. "click \"Enter\" for each invitation.", auto and "Click: stop it" or "Click: start it")

  local mode, answer = GetLFGMode()
  local rest, free = BE.Limit.Wait()
  if blocked and blocked <= GetTime() then blocked = nil end
  if blocked then
    rest = blocked - GetTime()
    free = BE.Clock(rest)
  end
  if mode == "proposal" and answer == "unaccepted" then
    -- the button for it lies on top, except in combat
    setStep(nil, "Enter", false, "In combat the game does not allow a button for it here. Click \"Enter Dungeon\" in its own "
      .. "window.")
    return true, true
  elseif waiting then
    setStep(nil, BUSY[waiting], false)
  elseif isSettling() then
    setStep(nil, "One moment ...", false, "The Dungeon Finder is not ready again yet.")
    BE.After("contract.ready", readyAt - GetTime(), C.Refresh)
  elseif not outside then
    setStep("leave", "Leave", true, "Teleports you out of this dungeon.\n\nYour contract: " .. goal .. said())
  elseif isStuck() and canSearch() then
    setStep("cancel", "Cancel", true, leftover
        and "The game hangs on to the last dungeon. Gives that up, so that you can search again."
      or open == "enter" and "You have accepted, but the dungeon does not come: somebody has not answered yet, or the game "
        .. "hangs on to an old invitation. Gives it up, so that you can search again."
      or "This takes unusually long. Leaves the queue, so that you can search again.")
  elseif isSearching() then
    setStep(nil, mode == "proposal" and BUSY.enter or BUSY.search, false)
  elseif not canSearch() then
    setStep(nil, "Leader searches", false, "Only the leader of your group can search.")
  elseif stranded then
    setStep("again", "Enter", true, "You have accepted, but you are still outside. Goes in once more. That does not work "
      .. "while you jump, fall or fight." .. said())
  elseif rest then
    -- the limit is our own count, so a click still searches
    setStep(not blocked and "search" or nil, "Free in " .. free, not blocked, blocked and "The Dungeon Finder does not let you "
      .. "search before." .. said() or "You had every dungeon of this hour, and this is when the next one is free. A click "
      .. "searches all the same." .. said())
    BE.After("contract.ready", 1, C.Refresh)
  elseif wanted then
    setStep(nil, "Setting tier ...", false)      -- a search right now would still take the old one
  else
    setStep("search", "Search", true, format("Searches a random dungeon at %s.\n\nYour contract: %s%s",
      held and "the difficulty " .. tierName(held) or "the difficulty set in the Dungeon Finder", goal, said()))
  end
  return true
end

local function refresh()
  local contract = current()
  local key = contract and contract.key
  if key ~= lastKey then
    lastKey = key
    greeted = false
    stopAuto("your contract has changed.")
    BE.Board.Changed()          -- other contracts are wanted now
  end

  local where = contract and whereAmI()
  lookOpen(where)
  if where == "here" then
    if settings().bar then greet(contract) end
  elseif where == "elsewhere" or (where == "outside" and not UnitIsDeadOrGhost("player")) then
    greeted = false
  end
  -- "enter" ends with the loading screen
  if where and ((waiting == "leave" and where ~= "elsewhere") or (waiting == "search" and where ~= "outside"))
      or waiting == "search" and isSearching() then
    settle()
    tries, refused, blocked = 0, nil, nil
  elseif waiting == "cancel" and not isSearching() then
    settle()
    readyAt = GetTime() + AGAIN
  end

  if where and settings().bar then askLocks() end       -- without an answer the first search would fail, too
  local healer = _G.EbonholdContractsFrame
  if healer and healer:IsVisible() then dressCards() end        -- a level more, or the server's answer about locks

  local shown, invited = false, false
  if contract and settings().bar then shown, invited = paint(contract, where) end
  if bar then UI.Show(bar, shown) end
  showEnter(shown and invited)
  drive(contract, where)
end

function C.Refresh() BE.Once("contract.refresh", 0.1, refresh) end

-- ----------------------------------------------------------- settings --

function C.IsEnabled() return settings().bar end

function C.SetEnabled(on)
  settings().bar = on and true or false
  closedFor, closedHere = nil, false
  if not on then stopAuto("the contract bar is off.") end
  C.Refresh()
end

-- /be contract: also brings back a bar that was closed with its cross.
function C.Toggle()
  local off = settings().bar and not closedFor and not closedHere
  C.SetEnabled(not off)
  BE.PrintState("The contract bar", not off, "/be contract",
    not current() and "It comes up once you have a Spirit Healer's contract for a dungeon." or nil)
end

-- ------------------------------------------------------------- events --

local function onSpawn()
  if waiting == "leave" then cameOut = true end
  settle()
  closedHere, tries, askedLocks, refused, stranded = false, 0, false, nil, false
  readyAt = GetTime() + SETTLE
  BE.Cancel("contract.auto")
  BE.After("contract.refresh", 0.5, refresh)
end

-- The server says from time to time how a search is going: it has not forgotten it. If it has no invitation for it yet, an
-- accepted one that the client still shows is an old one, and only hides the search.
local function onQueue(body)
  local proposed = select(5, strsplit("|", body or ""))
  if open == "search" or open and proposed == "0" then openSince, leftover = GetTime(), false end
  if ignored then
    ignored = nil
    C.Refresh()
  end
end

-- The finder knows its dungeons again.
local function onLocks()
  if isSettling() and not refused then readyAt = min(readyAt, GetTime() + READY) end
  C.Refresh()
end

-- The finder has news. If that comes while a search of ours is out, it is about that one and no leftover.
local function onUpdate()
  if waiting == "search" and joined then ignored = nil end
  C.Refresh()
end

-- A level or the party has changed, or the Spirit Healer's window was opened: other dungeons may be open now.
local function onOtherLocks()
  askedLocks = false
  C.Refresh()
end

-- Also when a new run starts at level 1 again. The locks of the party count, too.
local function onLevel(unit)
  if unit == "player" or match(unit or "", "^party%d$") then onOtherLocks() end
end

-- Everyone has accepted: the loading screen comes next, not another search. It can be over already.
local function onInvitationTaken()
  if not IsInInstance() then await("enter", ENTERING) end
end

local function onInvitationFailed()
  if waiting == "enter" then settle() end
  C.Refresh()
  if not auto or GetTime() - cancelledAt < ANSWER then return end          -- else we have given it up ourselves
  BE.After("contract.failed", 1, function()       -- with others the search may just go on
    if not isSearching() then stopAuto("the invitation was declined or ran out.") end
  end)
end

-- Comes right before the client locks the secure buttons.
local function onCombat()
  if enter then enter:Hide() end
end

BE.OnReady(function()
  BE.On("PLAYER_ENTERING_WORLD", onSpawn)
  BE.On("PLAYER_REGEN_DISABLED", onCombat)
  BE.On("PLAYER_REGEN_ENABLED", C.Refresh)
  BE.On("LFG_PROPOSAL_SUCCEEDED", onInvitationTaken)
  BE.On("LFG_PROPOSAL_FAILED", onInvitationFailed)
  hooksecurefunc("LeaveLFG", function()
    if not canceling then stopAuto("you left the queue.") end
  end)
  hooksecurefunc("JoinLFG", function() joined = true end)
  hooksecurefunc(UIErrorsFrame, "AddMessage", function(_, text)
    if joining and type(text) == "string" then refused = text end
  end)
  BE.On("LFG_PROPOSAL_SHOW", function() ignored = nil end)
  BE.On("PLAYER_LEVEL_UP", onOtherLocks)
  BE.On("UNIT_LEVEL", onLevel)
  BE.On("PARTY_MEMBERS_CHANGED", onOtherLocks)
  BE.On("LFG_LOCK_INFO_RECEIVED", onLocks)
  BE.OnServer("SEND_LFG_TORMENT_DATA", onTiers)          -- the finder asks for it after every loading screen
  BE.OnServer("SEND_LFG_TORMENT_RESULT", onTierSet)
  BE.OnServer("SEND_LFG_QUEUE_STATE", onQueue)
  BE.On("LFG_UPDATE", onUpdate)
  for _, event in ipairs({ "LFG_PROPOSAL_SHOW", "LFG_PROPOSAL_UPDATE", "PARTY_LEADER_CHANGED",
      "PLAYER_DEAD", "PLAYER_ALIVE", "PLAYER_UNGHOST" }) do
    BE.On(event, C.Refresh)
  end
  if type(service().Refresh) == "function" then hooksecurefunc(service(), "Refresh", dressCards) end
  if type(service().Open) == "function" then hooksecurefunc(service(), "Open", onOtherLocks) end
  -- The server's UI redraws its run frame after every contract message, and while a contract's time runs. Each
  -- message brings a new list, so that is the sign of news.
  local run = ProjectEbonhold.PlayerRunUI
  if run and type(run.UpdateBracket) == "function" then
    hooksecurefunc(run, "UpdateBracket", function()
      local list = service().list
      if list == lastList then return end
      lastList = list
      C.Refresh()
    end)
  end
  C.Refresh()
end)
