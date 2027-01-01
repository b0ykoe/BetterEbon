-- BetterEbon - Dungeon limit: how many dungeons the account has had this hour, and when the next one is free.
--
-- From level 80 on the server lets an account into ten dungeons in any hour. Each one takes a slot, which comes
-- back an hour later. The server sends the list as part of its answer to RequestRaidInfo(); its own view of it is
-- hidden in the Raid Info window. We ask after every loading screen and when the instance tracker has news (a boss
-- died), and count the time down ourselves.
--
-- The bar also has the game's own "Reset all instances" on a button. A click asks "OK?" on the button itself, a second
-- one there does it. The same answer of the server names dungeons that would start fresh, but only this character's
-- own on Normal: the button shows them and never depends on them. What was reset, the game says in the chat.
--
-- In a group the first click also says who is still in a dungeon, and what was reset can go into the chat of the group.
-- Both are options. Nobody is asked and nothing is looked up before the mouse or a click is on the button.
--
-- ContractRun.lua asks Wait() before a search, by click or by its auto mode, InfoBar.lua shows Count(), and Messages.lua writes
-- how many are left. GroupInside.lua takes the zones of the group and of the dungeons from here.

local _, BE = ...
local UI = BE.UI
local L = {}
BE.Limit = L

local _G, ipairs, tonumber, GetTime, strsplit = _G, ipairs, tonumber, GetTime, strsplit
local gmatch, gsub, find, format, sub = string.gmatch, string.gsub, string.find, string.format, string.sub
local match = string.match
local floor, ceil, min = math.floor, math.ceil, math.min
local tremove, sort, concat = table.remove, table.sort, table.concat

local ASK_DELAY = 1         -- seconds: events come in bursts
local OK_TIME = 4           -- seconds the button waits for the second click
local OK_AFTER = 0.3        -- seconds until that one counts, so that a double click is not an answer
local RESET_WAIT = 3        -- seconds for the game to say what it has reset
local GROUP_PAUSE = 30      -- seconds until a group can have something new to reset without us having been inside
local TELL_DELAY = 0.5      -- seconds: the game names one dungeon after the other, the group gets one message
local TELL_LENGTH = 240     -- characters of it: the chat takes 255
local NAMES = 4             -- how many of the group a warning names

local bar
local limited = false       -- whether the limit holds for this character: not below level 80, nor before an answer
local cap = 10
local slots = {}            -- the dungeons of the hour, the one that comes back first on top: { name, ends, cleared }
local full = false          -- no slot was left at the last look
local saved = {}            -- dungeons this character has begun or cleared, as text: { name, how far }; not all of them
local okSince               -- when the button began to ask "OK?"
local crowded = false       -- somebody was still in a dungeon then
local fresh = {}            -- what the game has reset since the last click
local done                  -- why another reset would find nothing: nil, or the text for the tooltip
local size = 0              -- of our group

local function settings() return BE.db.limit end

-- --------------------------------------------------------------- slots --

local function used()
  local now = GetTime()
  while slots[1] and slots[1].ends <= now do tremove(slots, 1) end
  return #slots
end

local function minutes(ends) return ceil((ends - GetTime()) / 60) end

-- Seconds until the server lets the account into another dungeon, and the same as text; nil if it does already.
function L.Wait()
  local count = used()
  if not limited or count < cap then return nil end
  local left = slots[count - cap + 1].ends - GetTime()
  local seconds = ceil(left)
  return left, format("%d:%02d", floor(seconds / 60), seconds % 60)
end

-- How many dungeons of the hour are used up, and of how many; nil while there is no limit for this character.
function L.Count()
  if limited then return used(), cap end
end

-- Seconds until the next dungeon is an hour ago; nil if there was none.
function L.Next()
  if limited and used() > 0 then return slots[1].ends - GetTime() end
end

-- ----------------------------------------------------------------- bar --

local function showSlots()
  GameTooltip:SetText(format("Dungeons this hour: %d of %d", used(), cap), 1, 0.82, 0)
  for _, slot in ipairs(slots) do
    GameTooltip:AddDoubleLine(slot.name .. (slot.cleared and "" or " (in progress)"),
      format("back in %d min", minutes(slot.ends)), 1, 1, 1, 0.7, 0.7, 0.7)
  end
  GameTooltip:AddLine("Your whole account shares them. Raids do not count. An Elixir of Renewal gives them all back.",
    0.7, 0.7, 0.7, true)
end

L.ShowSlots = showSlots

-- Why there is nothing to reset since the last time, or the game would not do it by the rules of its own menu; nil if
-- it would.
local function whyNot()
  if IsInInstance() then return "Leave the dungeon first." end
  if (GetNumPartyMembers() > 0 or GetNumRaidMembers() > 0) and not IsPartyLeader() then
    return "Only the leader of your group can do that."
  end
  if HasLFGRestrictions and HasLFGRestrictions() then return "Not in a group of the Dungeon Finder." end
  return done
end

-- --------------------------------------------------------------- group --
-- The game does not reset a dungeon somebody is in, and says so only afterwards.

-- The zones in the dungeons (AreaTable.dbc). "Not on the world map" would not do: neither are some places in front of a
-- dungeon, like Blackrock Mountain or the Caverns of Time.
local ZONES = {}
for name in gmatch("Ahn'kahet: The Old Kingdom|Auchenai Crypts|Azjol-Nerub|Blackfathom Deeps|Blackrock Depths|"
    .. "Blackrock Spire|Dire Maul|Drak'Tharon Keep|Gnomeregan|Gundrak|Halls of Lightning|Halls of Reflection|"
    .. "Halls of Stone|Hellfire Citadel|Hellfire Ramparts|Magisters' Terrace|Mana-Tombs|Maraudon|"
    .. "Old Hillsbrad Foothills|Pit of Saron|Ragefire Chasm|Razorfen Downs|Razorfen Kraul|Scarlet Monastery|"
    .. "Scholomance|Sethekk Halls|Shadow Labyrinth|Shadowfang Keep|Stratholme|Sunken Temple|The Arcatraz|"
    .. "The Black Morass|The Blood Furnace|The Botanica|The Culling of Stratholme|The Deadmines|The Forge of Souls|"
    .. "The Mechanar|The Nexus|The Oculus|The Shattered Halls|The Slave Pens|The Steamvault|The Stockade|"
    .. "The Temple of Atal'Hakkar|The Underbog|The Violet Hold|Trial of the Champion|Uldaman|Utgarde Keep|"
    .. "Utgarde Pinnacle|Wailing Caverns|Wailing Caverns Lite|Zul'Farrak", "[^|]+") do
  ZONES[name] = true
end

function L.IsDungeon(zone) return ZONES[zone] == true end

local zoneTip

-- The zone of somebody in our party who is not near us. The client tells it nowhere but in the tooltip, in a line below
-- the level.
local function zoneInTip(unit)
  zoneTip = zoneTip or CreateFrame("GameTooltip", "BetterEbonZoneTip", nil, "GameTooltipTemplate")
  zoneTip:SetOwner(UIParent, "ANCHOR_NONE")
  zoneTip:SetUnit(unit)
  local zone
  for i = 3, zoneTip:NumLines() do
    local text = _G["BetterEbonZoneTipTextLeft" .. i]:GetText() or ""
    if text ~= "" and text ~= PVP_ENABLED and not find(text, LEVEL, 1, true) and (not zone or ZONES[text]) then
      zone = text
    end
  end
  zoneTip:Hide()
  return zone
end

-- The same for "party1" and "raid1"; nil if nobody can tell.
function L.ZoneOf(unit)
  local index = match(unit, "^raid(%d+)$")
  if not index then return zoneInTip(unit) end
  local _, _, _, _, _, _, zone = GetRaidRosterInfo(tonumber(index))
  return zone ~= "" and zone or nil
end

-- The others of the group: those in a dungeon as { name, zone }, and the names of those nobody can tell it about. To be
-- called outside: whoever is near us is outside, too.
local function lookAround()
  local inside, lost = {}, {}
  local here, raid = GetRealZoneText(), GetNumRaidMembers()
  for i = 1, raid > 0 and raid or GetNumPartyMembers() do
    local unit = (raid > 0 and "raid" or "party") .. i
    local name = UnitName(unit)
    if name and not UnitIsUnit(unit, "player") then
      if not UnitIsConnected(unit) then
        lost[#lost + 1] = name .. " (offline)"
      elseif not UnitIsVisible(unit) then
        local zone = L.ZoneOf(unit)
        if not zone then
          lost[#lost + 1] = name
        elseif ZONES[zone] and zone ~= here then         -- Azjol-Nerub is also the name of the pit in front of it
          inside[#inside + 1] = { name, zone }
        end
      end
    end
  end
  return inside, lost
end

-- With the first click: names those who are still in a dungeon. Returns whether there is anybody.
function L.Warn()
  if not settings().check or size == 0 then return false end
  local inside, names = lookAround(), {}
  if #inside == 0 then return false end
  for i = 1, min(#inside, NAMES) do names[i] = format("%s (%s)", inside[i][1], inside[i][2]) end
  if #inside > NAMES then names[NAMES + 1] = format("%d more", #inside - NAMES) end
  UIErrorsFrame:AddMessage("Still in a dungeon: " .. concat(names, ", "), 1, 0.1, 0.1)
  return true
end

-- The same for the tooltip of a button that resets, and whether the group will hear of it.
function L.ShowGroup(tip)
  if size == 0 or whyNot() then return end
  if settings().check then
    local inside, lost = lookAround()
    if #inside > 0 then
      tip:AddLine("Still in a dungeon:", 1, 0.38, 0.38)
      for _, member in ipairs(inside) do
        tip:AddDoubleLine(member[1], member[2], 1, 1, 1, 0.7, 0.7, 0.7)
      end
    elseif #lost == 0 then
      tip:AddLine("Nobody of your group is in a dungeon.", 0.25, 1, 0.25)
    end
    if #lost > 0 then tip:AddLine("Nobody can tell where they are: " .. concat(lost, ", "), 1, 0.82, 0, true) end
  end
  if settings().tell then tip:AddLine("Your group gets a message about what was reset.", 0.7, 0.7, 0.7, true) end
end

local function tellGroup()
  local channel = GetNumRaidMembers() > 0 and "RAID" or GetNumPartyMembers() > 0 and "PARTY"
  if not channel or #fresh == 0 then return end
  local text = format("Reset: %s. You can go in again.", concat(fresh, ", "))
  if #text > TELL_LENGTH then text = format("%d dungeons were reset. You can go in again.", #fresh) end
  SendChatMessage(text, channel)
end

-- --------------------------------------------------------------- reset --

local function paintReset()
  local reason = whyNot()
  if reason then okSince = nil end
  if not bar then return end               -- it was one of the quick buttons
  bar.reset:SetLabel(okSince and (crowded and "|cffff6060OK?|r" or "|cffffd100OK?|r") or "Reset")
  bar.reset:SetSelected(okSince)
  bar.reset:SetActive(not reason)
  bar.reset.tipHint = not reason and (not okSince and "Two clicks: reset them"
    or crowded and "Click: reset them all the same" or "Click: yes, reset them now") or nil
  if GameTooltip:IsShown() and GameTooltip:IsOwned(bar.reset) then         -- the mouse is on it: say the new text
    bar.reset:GetScript("OnEnter")(bar.reset)
  end
end

local function stopAsking()
  okSince = nil
  paintReset()
end

-- There may be something to reset again.
local function undone()
  done = nil
  BE.Cancel("limit.done")
  if bar and bar:IsShown() then paintReset() end
end

-- "%s has been reset." -> "^(.+) has been reset%.$"
local function toPattern(text)
  text = gsub(text, "[%(%)%.%%%+%-%*%?%[%]%^%$]", "%%%0")
  return "^" .. gsub(text, "%%%%s", "(.+)") .. "$"
end

local SUCCESS = toPattern(INSTANCE_RESET_SUCCESS)
local FAILED = { toPattern(INSTANCE_RESET_FAILED), toPattern(INSTANCE_RESET_FAILED_OFFLINE),
  toPattern(INSTANCE_RESET_FAILED_ZONING) }

local answered              -- the game has said something about the last reset

local function onAnswer(text)
  local name = match(text, SUCCESS)
  if name then
    answered = true
    fresh[#fresh + 1] = name
    if settings().tell then BE.After("limit.tell", TELL_DELAY, tellGroup) end
  end
  for _, pattern in ipairs(FAILED) do
    if find(text, pattern) then           -- somebody is still inside, for example: it can be tried again
      answered = true
      return undone()
    end
  end
end

-- The game is silent if there was nothing, so we say it.
local function reset()
  answered, okSince, fresh = false, nil, {}
  done = "Already reset. This is ready again once you have been in a dungeon."
  if size > 0 then BE.After("limit.done", GROUP_PAUSE, undone) end
  paintReset()
  BE.On("CHAT_MSG_SYSTEM", onAnswer)
  BE.After("limit.reset", RESET_WAIT, function()
    BE.Off("CHAT_MSG_SYSTEM", onAnswer)
    if not answered then BE.Print("The game has not reported any dungeon that was reset.") end
  end)
  ResetInstances()
  L.AskSoon()
end

-- For QuickButtons.lua, which asks "OK?" by itself and calls Warn() then.
L.WhyNot = whyNot

function L.Reset()
  if not whyNot() then reset() end
end

local function showSaved()
  local reason = whyNot()
  if reason then GameTooltip:AddLine(reason, 1, 0.38, 0.38, true) end
  for _, dungeon in ipairs(saved) do
    GameTooltip:AddDoubleLine(dungeon[1], dungeon[2], 1, 1, 1, 0.7, 0.7, 0.7)
  end
  if #saved == 0 and not reason then
    GameTooltip:AddLine("The server names no dungeon of yours right now, but it does not name all of them.",
      0.7, 0.7, 0.7, true)
  end
  L.ShowGroup(GameTooltip)
  GameTooltip:AddLine("This does not give back a dungeon of the hour.", 0.7, 0.7, 0.7, true)
end

local function build()
  bar = UI.Bar(22, settings(), showSlots, function() L.Toggle() end, "Turns the bar off. /be dungeons brings it back.")
  bar.text = UI.Text(bar, "GameFontHighlightSmall")
  bar.text:SetPoint("LEFT", 8, 0)

  bar.reset = UI.Button(bar, "", 46, function()
    if whyNot() then return stopAsking() end
    if not okSince then
      okSince = GetTime()
      crowded = L.Warn()
      BE.After("limit.ok", OK_TIME, stopAsking)
      paintReset()
    elseif GetTime() - okSince >= OK_AFTER then
      BE.Cancel("limit.ok")
      reset()
    end
  end)
  bar.reset:SetHeight(18)
  bar.reset:SetPoint("RIGHT", -44, 0)
  bar.reset.tipMore = showSaved
  UI.Tip(bar.reset, "Reset dungeons",
    "All bosses are back the next time you walk in, also in a dungeon you have not finished. The same as \"Reset all "
      .. "instances\" in the menu of your portrait.")
  bar.note = UI.Text(bar, "GameFontHighlightSmall", "RIGHT")
  bar.note:SetPoint("RIGHT", bar.reset, "LEFT", -8, 0)
end

-- The countdown runs only while the bar is on screen: once a second when no slot is left, else once a minute.
local function refresh()
  BE.Cancel("limit.tick")
  local count = used()
  local wait, clock = L.Wait()
  if full ~= (wait ~= nil) then
    full = wait ~= nil
    if not full and limited and settings().bar then BE.Print("You can start a new dungeon again.") end
    BE.Contract.Refresh()
  end

  local shown = settings().bar and limited and count > 0
  if shown then
    if not bar then build() end
    local pause = 1
    if wait then
      bar.text:SetText(format("|cffff6060%d of %d dungeons this hour|r", count, cap))
      bar.note:SetText(format("next in |cffffd100%s|r", clock))
    else
      local left = minutes(slots[1].ends)
      pause = slots[1].ends - GetTime() - (left - 1) * 60 + 0.1
      bar.text:SetText(format("%d of %d dungeons this hour", count, cap))
      bar.note:SetText(format("|cff909090+1 in %d min|r", left))
    end
    paintReset()
    BE.After("limit.tick", pause, refresh)
  end
  if bar then UI.Show(bar, shown) end
end

-- ------------------------------------------------------------- server --

local function ask() RequestRaidInfo() end

local function askSoon() BE.Once("limit.ask", ASK_DELAY, ask) end
L.AskSoon = askSoon

-- "<cap>|<seconds before a new dungeon>|<name>~<seconds until its slot is back>~<cleared 0/1>;...|<saved>|<limited 0/1>"
-- saved: "<name>~<bosses dead>~<bosses>~<cleared 0/1>;..."
local function read(body)
  local most, _, list, begun, held = strsplit("|", body)
  if not tonumber(most) then return end
  cap = tonumber(most)
  limited = held ~= "0" and cap > 0
  slots = {}
  for entry in gmatch(list or "", "[^;]+") do
    local name, seconds, cleared = strsplit("~", entry)
    slots[#slots + 1] = {
      name = name ~= "" and name or "A dungeon",
      ends = GetTime() + (tonumber(seconds) or 0),
      cleared = cleared == "1",
    }
  end
  sort(slots, function(a, b) return a.ends < b.ends end)
  saved = {}
  for entry in gmatch(begun or "", "[^;]+") do
    local name, dead, bosses, cleared = strsplit("~", entry)
    saved[#saved + 1] = { name ~= "" and name or "A dungeon", cleared == "1" and "cleared"
      or (tonumber(bosses) or 0) > 0 and format("%s of %s bosses", dead, bosses) or "begun" }
  end
  refresh()
end

-- Only the leader of a group can reset, and a group has dungeons of its own.
local function onGroup()
  local now = GetNumPartyMembers() + GetNumRaidMembers()
  if now ~= size then
    size = now
    return undone()
  end
  if bar and bar:IsShown() then paintReset() end
end

local function onWorld()
  if IsInInstance() then undone() end
  onGroup()
  askSoon()
end

-- "OK|...": an Elixir of Renewal was drunk
local function onRenewal(body)
  if sub(body, 1, 3) == "OK|" then askSoon() end
end

-- ----------------------------------------------------------- settings --

function L.IsEnabled() return settings().bar end

function L.SetEnabled(on)
  settings().bar = on and true or false
  refresh()
  if on then askSoon() end
end

-- The first click names those who are still in a dungeon.
function L.Checks() return settings().check end
function L.SetChecks(on) settings().check = on and true or false end

-- What was reset goes into the chat of the group.
function L.Tells() return settings().tell end
function L.SetTells(on) settings().tell = on and true or false end

-- /be dungeons
function L.Toggle()
  L.SetEnabled(not settings().bar)
  BE.PrintState("The dungeon limit", settings().bar, "/be dungeons",
    not limited and "It comes up at level 80, there is no limit before."
      or used() == 0 and "It comes up with your first dungeon of the hour." or nil)
end

BE.OnReady(function()
  if not BE.OnServer("SEND_DUNGEON_INFO", read) then return end
  BE.OnServer("SEND_INSTANCE_TRACKER", askSoon)
  BE.OnServer("SEND_RAID_RENEWAL", onRenewal)
  BE.On("PLAYER_ENTERING_WORLD", onWorld)
  BE.On("PLAYER_LEVEL_UP", askSoon)
  BE.On("PARTY_MEMBERS_CHANGED", onGroup)
  BE.On("PARTY_LEADER_CHANGED", onGroup)
  onWorld()
end)
