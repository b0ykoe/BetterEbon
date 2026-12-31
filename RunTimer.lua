-- BetterEbon - Run timer: a countdown for the player alone, on a small bar.
--
-- Messages.lua starts one with a message that has a variable of the type "timer": after "Starting in 5 minutes" the player sees
-- when these are over. Each message has one timer, posting it again begins it anew. At the end there is a sound, a line across
-- the screen and one in the chat; nobody else gets anything of it.
--
-- The time runs on over a /reload. The bar is only there while a timer runs, and only then it is written anew, once a second.

local _, BE = ...
local UI = BE.UI
local T = {}
BE.RunTimer = T

local ipairs, max, time, format, concat = ipairs, math.max, time, string.format, table.concat

local LINE, AROUND = 14, 8   -- the height of a line on the bar, and what is left free above and below all of them

local bar

local function saved() return BE.db.runTimer end

local function showHelp()
  GameTooltip:SetText("Your timers", 1, 0.82, 0)
  GameTooltip:AddLine("They run for the messages you have posted on the page \"Messages & Notes\". Only you see them.", 1, 1, 1, true)
end

local function paint()
  local list = saved().list
  if #list > 0 and not bar then
    bar = UI.Bar(22, saved(), showHelp, function() T.Stop() end, "Stops your timers.")
    bar.text = UI.Text(bar, "GameFontHighlightSmall")
    bar.text:SetPoint("LEFT", 8, 0)
    bar.text:SetSpacing(2)
  end
  if not bar then return end
  local lines = {}
  for i, timer in ipairs(list) do
    lines[i] = format("|cffffd100%s|r  %s", timer.name, BE.Clock(max(0, timer.ends - time())))
  end
  bar.text:SetText(concat(lines, "\n"))
  bar:SetHeight(max(1, #list) * LINE + AROUND)
  UI.Show(bar, #list > 0)
end

local function ring(name)
  local text = name .. ": the time is up"
  if RaidNotice_AddMessage and RaidWarningFrame then
    RaidNotice_AddMessage(RaidWarningFrame, text, ChatTypeInfo["RAID_WARNING"])
  end
  PlaySound("RaidWarning")
  BE.Print(text .. ".")
end

local function tick()
  local list = saved().list
  for i = #list, 1, -1 do
    if list[i].ends <= time() then ring(tremove(list, i).name) end
  end
  paint()
  if #list > 0 then BE.After("runtimer.tick", 1, tick) end
end

-- name: what stands on the bar.
function T.Start(name, seconds)
  local list = saved().list
  for i = #list, 1, -1 do
    if list[i].name == name then tremove(list, i) end
  end
  if seconds > 0 then list[#list + 1] = { name = name, ends = time() + seconds } end
  tick()
end

function T.Stop()
  wipe(saved().list)
  BE.Cancel("runtimer.tick")
  paint()
end

BE.OnReady(function()
  local list = saved().list
  for i = #list, 1, -1 do                    -- what has ended while the player was away
    if list[i].ends <= time() then tremove(list, i) end
  end
  if #list > 0 then tick() end
end)
