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
-- ContractRun.lua asks Wait() before its auto mode searches again, InfoBar.lua shows Count().

local _, BE = ...
local UI = BE.UI
local L = {}
BE.Limit = L

local ipairs, tonumber, GetTime, strsplit = ipairs, tonumber, GetTime, strsplit
local gmatch, gsub, find, format, sub = string.gmatch, string.gsub, string.find, string.format, string.sub
local floor, ceil = math.floor, math.ceil
local tremove, sort = table.remove, table.sort

local ASK_DELAY = 1         -- seconds: events come in bursts
local OK_TIME = 4           -- seconds the button waits for the second click
local OK_AFTER = 0.3        -- seconds until that one counts, so that a double click is not an answer
local RESET_WAIT = 3        -- seconds for the game to say what it has reset
local GROUP_PAUSE = 30      -- seconds until a group can have something new to reset without us having been inside

local bar
local limited = false       -- whether the limit holds for this character: not below level 80, nor before an answer
local cap = 10
local slots = {}            -- the dungeons of the hour, the one that comes back first on top: { name, ends, cleared }
local full = false          -- no slot was left at the last look
local saved = {}            -- dungeons this character has begun or cleared, as text: { name, how far }; not all of them
local okSince               -- when the button began to ask "OK?"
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

local function paintReset()
  local reason = whyNot()
  if reason then okSince = nil end
  if not bar then return end               -- it was one of the quick buttons
  bar.reset:SetLabel(okSince and "|cffffd100OK?|r" or "Reset")
  bar.reset:SetSelected(okSince)
  bar.reset:SetActive(not reason)
  bar.reset.tipHint = not reason and (okSince and "Click: yes, reset them now" or "Two clicks: reset them") or nil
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

-- "%s has been reset." -> "^.+ has been reset%.$"
local function toPattern(text)
  text = gsub(text, "[%(%)%.%%%+%-%*%?%[%]%^%$]", "%%%0")
  return "^" .. gsub(text, "%%%%s", ".+") .. "$"
end

local SUCCESS = toPattern(INSTANCE_RESET_SUCCESS)
local FAILED = { toPattern(INSTANCE_RESET_FAILED), toPattern(INSTANCE_RESET_FAILED_OFFLINE),
  toPattern(INSTANCE_RESET_FAILED_ZONING) }

local answered              -- the game has said something about the last reset

local function onAnswer(text)
  if find(text, SUCCESS) then answered = true end
  for _, pattern in ipairs(FAILED) do
    if find(text, pattern) then           -- somebody is still inside, for example: it can be tried again
      answered = true
      return undone()
    end
  end
end

-- The game is silent if there was nothing, so we say it.
local function reset()
  answered, okSince = false, nil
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

-- For QuickButtons.lua, which asks "OK?" by itself.
L.WhyNot = whyNot

function L.Reset()
  if not whyNot() then reset() end
end

local function showSaved()
  local reason = whyNot()
  if reason then GameTooltip:AddLine(reason, 0.89, 0.23, 0.23, true) end
  for _, dungeon in ipairs(saved) do
    GameTooltip:AddDoubleLine(dungeon[1], dungeon[2], 1, 1, 1, 0.7, 0.7, 0.7)
  end
  if #saved == 0 and not reason then
    GameTooltip:AddLine("The server names no dungeon of yours right now, but it does not name all of them.",
      0.7, 0.7, 0.7, true)
  end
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
