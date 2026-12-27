-- BetterEbon - Dungeon limit: how many dungeons the account has had this hour, and when the next one is free.
--
-- From level 80 on the server lets an account into ten dungeons in any hour. Each one takes a slot, which comes
-- back an hour later. The server sends the list as part of its answer to RequestRaidInfo(); its own view of it is
-- hidden in the Raid Info window. We ask after every loading screen and when the instance tracker has news (a boss
-- died), and count the time down ourselves.
--
-- ContractRun.lua asks Wait() before its auto mode searches again.

local _, BE = ...
local UI = BE.UI
local L = {}
BE.Limit = L

local ipairs, tonumber, GetTime, strsplit = ipairs, tonumber, GetTime, strsplit
local gmatch, format, sub = string.gmatch, string.format, string.sub
local floor, ceil = math.floor, math.ceil
local tremove, sort = table.remove, table.sort

local ASK_DELAY = 1         -- seconds: events come in bursts

local bar
local limited = false       -- whether the limit holds for this character: not below level 80, nor before an answer
local cap = 10
local slots = {}            -- the dungeons of the hour, the one that comes back first on top: { name, ends, cleared }
local full = false          -- no slot was left at the last look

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

local function build()
  bar = UI.Bar(22, settings(), showSlots, function() L.Toggle() end, "Turns the bar off. /be dungeons brings it back.")
  bar.text = UI.Text(bar, "GameFontHighlightSmall")
  bar.text:SetPoint("LEFT", 8, 0)
  bar.note = UI.Text(bar, "GameFontHighlightSmall", "RIGHT")
  bar.note:SetPoint("RIGHT", -44, 0)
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
      bar.note:SetText(format("|cff909090one back in %d min|r", left))
    end
    BE.After("limit.tick", pause, refresh)
  end
  if bar then UI.Show(bar, shown) end
end

-- ------------------------------------------------------------- server --

local function ask() RequestRaidInfo() end

local function askSoon() BE.Once("limit.ask", ASK_DELAY, ask) end

-- "<cap>|<seconds before a new dungeon>|<name>~<seconds until its slot is back>~<cleared 0/1>;...|<saved>|<limited 0/1>"
local function read(body)
  local most, _, list, _, held = strsplit("|", body)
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
  refresh()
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
  BE.On("PLAYER_ENTERING_WORLD", askSoon)
  BE.On("PLAYER_LEVEL_UP", askSoon)
  askSoon()
end)
