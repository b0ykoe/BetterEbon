-- BetterEbon - Raids: where each character can still loot a boss this week.
--
-- Ebonhold has no raid IDs: a character can join any group at any time, and loots each boss once a week, until Tuesday,
-- 3:00 UTC. The server says which bosses are looted at the login, after each boss, and as part of its answer to
-- RequestRaidInfo(), which DungeonLimit.lua asks after every loading screen. It is remembered for each character. The
-- raids and their bosses are those of the server's own Raid Info window.
--
-- Which raids are open depends on the release of the realm. The server only says that to its Raid Finder, so we ask for
-- it once after the login.
--
-- InfoBar.lua shows the raids of this character, CharactersPage.lua those of each one, the view "Raids" of
-- StatsPage.lua all characters side by side, and RaidWays.lua the way to each raid.

local _, BE = ...
local C = BE.Chars
local R = {}
BE.Raids = R

local ipairs, tonumber, time = ipairs, tonumber, time
local gmatch, match, gsub, format = string.gmatch, string.match, string.gsub, string.format
local sort = table.sort

local ASK = 12              -- seconds after the login until we ask for the release
R.LEVEL = 80                -- the Raid Finder takes nobody below it

-- What players call the raids, by map, for the head of a narrow column.
local SHORT = {
  [533] = "Naxx", [616] = "EoE", [615] = "OS", [532] = "Kara", [565] = "Gruul", [544] = "Mag", [409] = "MC",
  [603] = "Uld", [548] = "SSC", [550] = "TK", [469] = "BWL", [649] = "ToC", [249] = "Ony", [568] = "ZA", [309] = "ZG",
  [631] = "ICC", [534] = "Hyjal", [564] = "BT", [509] = "AQ20", [531] = "AQ40", [724] = "RS", [580] = "SWP",
  [624] = "VoA",
}

local raids                 -- all of them, those with the best gear first

local function all()
  if raids then return raids end
  local place = {}
  raids = {}
  for i, raid in ipairs(ProjectEbonhold.RaidLockoutData or {}) do raids[i], place[raid] = raid, i end
  sort(raids, function(a, b)
    if (a.ilvl or 0) ~= (b.ilvl or 0) then return (a.ilvl or 0) > (b.ilvl or 0) end
    return place[a] < place[b]
  end)
  return raids
end

R.All = all

-- Those that are open on this realm; all of them until the server has said which.
function R.Open()
  local release, open = C.Settings().release[C.Mine().realm], {}
  if not release then return all() end
  for _, raid in ipairs(all()) do
    if raid.release and raid.release <= release then open[#open + 1] = raid end
  end
  return open
end

-- Its short name; of a raid the server has added since, the first letters of its words.
function R.Short(raid) return SHORT[raid.map] or (gsub(gsub(raid.name, "(%a)[%a']*", "%1"), "%s", "")) end

function R.IsLooted(char, boss)
  local ends = char.raids and char.raids[boss.id]
  return ends ~= nil and ends > time()
end

-- The raids of a character: { { raid, left, total }, ... }, left and total are bosses. One that is not open on the realm
-- is only there if a boss of it is looted, as in the window of the server. Nil if we do not know yet, or if the character
-- is too low for raids.
function R.Of(char)
  local release = C.Settings().release[char.realm]
  if not char.raids or not release then return nil end
  local found, any = {}, false
  for _, raid in ipairs(all()) do
    local total = #raid.bosses
    local left = total
    for _, boss in ipairs(raid.bosses) do
      if R.IsLooted(char, boss) then left = left - 1 end
    end
    any = any or left < total
    if left < total or raid.release and raid.release <= release then
      found[#found + 1] = { raid = raid, left = left, total = total }
    end
  end
  if #found == 0 or not any and (char.level or 0) < R.LEVEL then return nil end
  return found
end

-- In how many raids a boss is left, and of how many; the same for the bosses. Nil as above.
function R.Count(char)
  local list = R.Of(char)
  if not list then return nil end
  local free, left, total = 0, 0, 0
  for _, one in ipairs(list) do
    if one.left > 0 then free = free + 1 end
    left, total = left + one.left, total + one.total
  end
  return free, #list, left, total
end

-- "free", "9 of 15 left" or "done", for an entry of R.Of().
function R.State(one)
  if one.left == 0 then return "|cff909090done|r" end
  if one.left == one.total then return "|cff40ff40free|r" end
  return format("|cffffd100%d of %d left|r", one.left, one.total)
end

-- The bosses of a raid as lines of a tooltip, and whether the character has looted them.
function R.FillBosses(tip, char, raid)
  if raid.ilvl then tip:AddLine("Item level " .. raid.ilvl .. " on Normal", 1, 1, 1) end
  for _, boss in ipairs(raid.bosses) do
    tip:AddDoubleLine(boss.name, R.IsLooted(char, boss) and "|cff909090looted|r" or "|cff40ff40free|r", 1, 1, 1, 1, 1, 1)
  end
  tip:AddLine("They are all back on Tuesday, 3:00 UTC.", 0.7, 0.7, 0.7)
end

-- The same as a tooltip of its own. title: instead of the name of the raid.
function R.FillRaid(tip, char, raid, title)
  tip:SetText(title or raid.name, 1, 0.82, 0)
  R.FillBosses(tip, char, raid)
end

-- The raids of a character as lines of a tooltip.
function R.Fill(tip, char)
  for _, one in ipairs(R.Of(char) or {}) do tip:AddDoubleLine(one.raid.name, R.State(one), 1, 1, 1, 1, 1, 1) end
  local _, _, left, total = R.Count(char)
  if left then tip:AddDoubleLine("Bosses", format("%d of %d left", left, total), 1, 0.82, 0, 1, 0.82, 0) end
  tip:AddLine("Raids have no ID here: you can join any group, and loot each boss once a week. All of them are back on "
    .. "Tuesday, 3:00 UTC. An Elixir of Renewal brings back one raid at once.", 0.7, 0.7, 0.7, true)
end

-- ------------------------------------------------------------- server --

-- "<boss>:<seconds until it can be looted again>;..."
local function onLoot(body)
  local looted, now = {}, time()
  for boss, seconds in gmatch(body, "(%d+):(%d+)") do looted[tonumber(boss)] = now + tonumber(seconds) end
  C.Mine().raids = looted
  C.Changed()
end

-- "<release>|..."
local function onFinder(body)
  local release = tonumber(match(body, "^(%d+)|"))
  if not release then return end
  C.Settings().release[C.Mine().realm] = release
  C.Changed()
end

local function ask()
  local mine, request = C.Mine(), ProjectEbonhold.CS and ProjectEbonhold.CS.REQUEST_RAID_FINDER_DATA
  if not mine.raids then                    -- no word of any boss by now: none is looted
    mine.raids = {}
    C.Changed()
  end
  if request and ProjectEbonhold.sendToServer then ProjectEbonhold.sendToServer(request, "") end
end

BE.OnReady(function()
  if not BE.OnServer("SEND_RAID_LOOT_LOCKOUTS", onLoot) then return end
  BE.OnServer("SEND_RAID_FINDER_DATA", onFinder)
  BE.After("raids.ask", ASK, ask)
end)
