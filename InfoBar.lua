-- BetterEbon - Info bar: a thin strip along the upper or lower edge of the screen with values of the computer, the
-- character and the run. ITEMS lists them; the page "Info Bar" (Panel.lua) has a card for each one.
--
-- Frames and latency come without an event, so the strip looks at them once a second, and at the rest every few
-- seconds. It does so only while it is on screen, and only for the values that are shown. How much memory each addon
-- takes is slow to find out: that needs a click.
--
-- Everything else makes room for it, at the upper edge and at the lower one, see push(). The icons at its left end are
-- those of QuickButtons.lua.

local _, BE = ...
local UI, C, S = BE.UI, BE.Chars, BE.Stats
local I = {}
BE.Info = I

local ipairs, pairs, time, date = ipairs, pairs, time, date
local floor, ceil, max, min = math.floor, math.ceil, math.max, math.min
local format, sort, concat = string.format, table.sort, table.concat
local GetFramerate, GetNetStats, collectgarbage = GetFramerate, GetNetStats, collectgarbage

local HEIGHT = 20
local ROOM, NEAR = 20, 8    -- between the texts of two values, and at least if the screen is too narrow for them
local SLACK = 24            -- a value keeps its place until its text is that much shorter
local SLOW = 5              -- seconds between two looks at what does not change all the time
local ADDONS = 12           -- in the tooltip of the memory
local MAX_LEVEL = 80
local MARK, MARK_STEP = 705050, 1000000             -- Mark of Torment: the item, and from one kind to the next
local MARKS = { "Torment I to III", "Torment IV to VII", "Torment VIII and IX", "Torment X" }
local RED, YELLOW, WHITE = "|cffff6060", "|cffffd100", "|cffffffff"

local strip
local screen                -- a frame as large as the screen, for the strip to hang from
local above, below = 0, 0   -- how much room everything else leaves at the two edges
local editing = false       -- the server's Edit Mode is open
local buttons = {}          -- [key of an item]
local sequence              -- ITEMS in the order the player has put them in
local since, ticks = 0, 0
local addons                -- { { name, kilobytes }, ... } since the last click on the memory

local function settings() return BE.db.info end

-- -------------------------------------------------------------- values --

-- The text in red from `bad` on, in yellow from `poor` on; bad below poor: less is worse.
local function rated(value, poor, bad, text)
  local worse = bad < poor and value <= bad or bad > poor and value >= bad
  local weak = bad < poor and value <= poor or bad > poor and value >= poor
  return (worse and RED or weak and YELLOW or WHITE) .. text .. "|r"
end

local function line(tip, label, value) tip:AddDoubleLine(label, value, 0.7, 0.7, 0.7, 1, 1, 1) end

local function remark(tip, text) tip:AddLine(text, 0.7, 0.7, 0.7, true) end

local function megabytes(kilobytes)
  return kilobytes >= 1024 and format("%.1f MB", kilobytes / 1024) or format("%.0f KB", kilobytes)
end

local function readAddons()
  UpdateAddOnMemoryUsage()
  addons = {}
  for i = 1, GetNumAddOns() do
    local size = GetAddOnMemoryUsage(i)
    if size > 0 then addons[#addons + 1] = { (GetAddOnInfo(i)), size } end
  end
  sort(addons, function(a, b) return a[2] > b[2] end)
end

-- The lowest and the average durability of the gear in percent, and the number of broken pieces; nil without any.
local function durability()
  local low, now, full, broken = 1, 0, 0, 0
  for _, slot in ipairs(C.SLOTS) do
    local left, most = GetInventoryItemDurability(slot.id)
    if left and most and most > 0 then
      low, now, full = min(low, left / most), now + left, full + most
      if left == 0 then broken = broken + 1 end
    end
  end
  if full == 0 then return nil end
  return low * 100, now / full * 100, broken
end

-- The counters of the session, up to this moment, and the seconds played in it.
local function session()
  S.Update()
  local c = S.Mine().session.c
  return c, c.t or 0
end

local function anHour(value, seconds) return seconds >= 60 and value * 3600 / seconds or nil end

-- "12.3k, 45k an hour"
local function gain(tip, label, value, seconds, show)
  local rate = anHour(value, seconds)
  line(tip, label, show(value) .. (rate and "  |cff909090" .. show(rate) .. " an hour|r" or ""))
end

-- Of Soul Ashes and Soul Shards there are two amounts: that of the run, which only death or an offering brings to the
-- account, and the free one, which the skill tree can spend.
-- pool: how much of a currency can be spent; nil until the server has said it.
local function pool(name) return C.Pools() and C.Pools()[name] end

local function spendable(name) return pool(name) and S.Short(pool(name)) end

local function fillPool(tip, name)
  if not pool(name) then return end
  line(tip, "Free, to spend in the skill tree", ProjectEbonhold.FormatThousands(pool(name)))
end

-- What the run brings to the account. The contract bonus counts for an offering, not for death.
local function fillRun(tip, amount)
  local bonus, left = C.Mine().bonus or 0, C.Offerings(C.Mine())
  line(tip, "If you accept death", S.Short(amount))
  line(tip, format("With an offering, %.0f%% contract bonus", bonus),
    left == 0 and RED .. "none left this week|r" or S.Short(floor(amount * (1 + bonus / 100) + 0.5)))
end

local function openTree() BE.Quick.ToggleJournal(2) end
local TREE = "Click: open the skill tree"

-- The Marks of Torment of the character, with those in its bank: { all, those of the first kind, ... }. Each kind of
-- Torment has an item of its own.
local function marks()
  local held = { 0 }
  for kind = 1, #MARKS do
    held[kind + 1] = GetItemCount(MARK + kind * MARK_STEP, true) or 0
    held[1] = held[1] + held[kind + 1]
  end
  return held
end

-- What is left in this run of something the server counts as a total and maybe what is used of it; nil before it has.
local function leftOf(total, used)
  local run = ProjectEbonhold.PlayerRunService
  local data = run and run.GetCurrentData and run.GetCurrentData() or {}
  return data[total] and max(0, data[total] - (used and data[used] or 0))
end

-- The currencies with "Show on Backpack" in the character window: { name, count, picture }.
local function watched()
  local list = {}
  for i = 1, MAX_WATCHED_TOKENS or 3 do
    local name, count, kind, picture = GetBackpackCurrencyInfo(i)
    if name then
      if kind == 1 then
        picture = "Interface\\PVPFrame\\PVP-ArenaPoints-Icon"
      elseif kind == 2 then
        picture = "Interface\\PVPFrame\\PVP-Currency-" .. (UnitFactionGroup("player") or "Alliance")
      end
      list[#list + 1] = { name, count, picture }
    end
  end
  return list
end

-- How many quests are in the log, the titles of the complete ones, and how many are out of sight under a closed heading.
local function quests()
  local entries, count = GetNumQuestLogEntries()
  local seen, done = 0, {}
  for i = 1, entries do
    local title, _, _, _, isHeader, _, isComplete = GetQuestLogTitle(i)
    if not isHeader then
      seen = seen + 1
      if isComplete == 1 then done[#done + 1] = title end
    end
  end
  return count, done, count - seen
end

local function friendsOnline()
  local on, all = {}, 0
  for _, person in ipairs(BE.Friends.People()) do
    if not BE.Friends.IsPending(person) then
      all = all + 1
      if BE.Friends.Online(person) then on[#on + 1] = person end
    end
  end
  return on, all
end

-- Those of them who are linked with us, or those who are not, below a title.
local function addFriends(tip, on, linked, title)
  for _, person in ipairs(on) do
    if (person.state == "linked") == linked then
      if title then tip:AddLine(title, 1, 0.82, 0) end
      title = nil
      local where = BE.Friends.Online(person)
      line(tip, BE.Friends.NameOf(person), where.name .. (where.zone and ", " .. where.zone or ""))
    end
  end
end

local function openCharacters() BE.TogglePage("characters") end
local function openStats() BE.TogglePage("stats") end

-- key: in the settings; label: what stands before the value; about: for its card; quick: looked at every second;
-- text() -> the value, or nil to leave it out for now; fill(tooltip); click and what it does.
local ITEMS = {
  { key = "fps", group = "Computer", name = "Frames per second", label = "FPS", quick = true,
    about = "How smoothly the game runs.",
    text = function()
      local fps = GetFramerate()
      return rated(fps, 40, 20, format("%.0f", fps))
    end },
  { key = "ms", group = "Computer", name = "Latency", label = "MS", quick = true,
    about = "How long the way to the server takes.",
    text = function()
      local _, _, latency = GetNetStats()
      return rated(latency, 150, 300, format("%d", latency))
    end,
    fill = function(tip)
      local down, up = GetNetStats()
      line(tip, "Coming in", format("%.1f KB/s", down))
      line(tip, "Going out", format("%.1f KB/s", up))
      remark(tip, "The game measures the latency anew about every 30 seconds.")
    end },
  { key = "memory", group = "Computer", name = "Memory", label = "RAM",
    about = "What the addons and the interface take.",
    text = function() return megabytes(collectgarbage("count")) end,
    fill = function(tip)
      remark(tip, "Of the interface and all addons, not of the whole game. It goes up and drops again by itself.")
      if not addons then return end
      tip:AddLine(" ")
      for i = 1, min(ADDONS, #addons) do line(tip, addons[i][1], megabytes(addons[i][2])) end
    end,
    click = function(button)
      readAddons()
      I.ShowTip(button)
    end, hint = "Click: which addons take the most" },
  { key = "clock", group = "Computer", name = "Clock", label = "",
    about = "The time here, and that of the server.",
    text = function() return date("%H:%M") end,
    fill = function(tip)
      line(tip, "Today", date("%A, %b %d"))
      line(tip, "Server", format("%02d:%02d", GetGameTime()))
    end },

  { key = "ashes", group = "Current run", name = "Soul Ashes of the run", label = "Run Ashes",
    about = "What death or an offering brings you.",
    text = function() return C.Mine().ashes and S.Short(C.Mine().ashes) end,
    fill = function(tip)
      local mine, c, seconds = C.Mine(), session()
      fillRun(tip, mine.ashes or 0)
      if mine.multiplier then line(tip, "Multiplier", format("%+.0f%%", mine.multiplier * 100)) end
      gain(tip, "This session", c.a or 0, seconds, S.Short)
    end,
    click = openStats, hint = "Click: open the statistics" },
  { key = "shards", group = "Current run", name = "Soul Shards of the run", label = "Run Shards",
    about = "What death or an offering brings you.",
    text = function() return C.Mine().shards and S.Short(C.Mine().shards) end,
    fill = function(tip)
      local c, seconds = session()
      fillRun(tip, C.Mine().shards or 0)
      gain(tip, "This session", c.s or 0, seconds, S.Short)
    end,
    click = openStats, hint = "Click: open the statistics" },
  { key = "bonus", group = "Current run", name = "Contract bonus", label = "Bonus",
    about = "What contracts add to the next offering.",
    text = function() return C.Mine().bonus and format("%.0f%%", C.Mine().bonus) end,
    fill = function(tip)
      remark(tip, "From the contracts of the Spirit Healer. It counts when you make an offering.")
    end },
  { key = "offerings", group = "Current run", name = "Offerings", label = "Offerings",
    about = "How many you have left this week.",
    text = function()
      local left, most = C.Offerings(C.Mine())
      return left and format("%d/%d", left, most)
    end,
    fill = function(tip)
      for _, char in pairs(C.All()) do
        local left, most = C.Offerings(char)
        if left then line(tip, UI.ClassName(char.name, char.class), format("%d of %d left", left, most)) end
      end
      remark(tip, "They are all back on Tuesday, 3:00 UTC.")
    end,
    click = openCharacters, hint = "Click: open the page \"Characters\"" },
  { key = "rate", group = "Current run", name = "Soul Ashes an hour", label = "Ashes/h",
    about = "What this session brings on average.",
    text = function()
      local c, seconds = session()
      local rate = anHour(c.a or 0, seconds)
      return rate and S.Short(rate)
    end,
    fill = function(tip)
      local c, seconds = session()
      line(tip, "Time played", S.Time(seconds))
      gain(tip, "Soul Ashes", c.a or 0, seconds, S.Short)
      gain(tip, "Soul Shards", c.s or 0, seconds, S.Short)
    end,
    click = openStats, hint = "Click: open the statistics" },

  { key = "freeAshes", group = "Skill tree", name = "Free Soul Ashes", label = "Free Ashes",
    about = "Banked, to spend in the skill tree.",
    text = function() return spendable("ash") end,
    fill = function(tip)
      fillPool(tip, "ash")
      remark(tip, "All your characters share them. An offering or the end of a run adds those of the run.")
    end,
    click = openTree, hint = TREE },
  { key = "freeShards", group = "Skill tree", name = "Free Soul Shards", label = "Free Shards",
    about = "Banked, to spend in the skill tree.",
    text = function() return spendable("shard") end,
    fill = function(tip)
      fillPool(tip, "shard")
      remark(tip, "All your characters share them. An offering or the end of a run adds those of the run.")
    end,
    click = openTree, hint = TREE },
  { key = "artisan", group = "Skill tree", name = "Artisan Souls", label = "Artisan",
    about = "Those you can spend in the skill tree.",
    text = function() return spendable("artisan") end,
    fill = function(tip)
      fillPool(tip, "artisan")
      remark(tip, "From the crafting contracts of the Hero's Call Board. They pay for the professions in the skill tree.")
    end,
    click = openTree, hint = TREE },
  { key = "essence", group = "Skill tree", name = "Soul Essence", label = "Essence",
    about = "That you can spend in the skill tree.",
    text = function() return spendable("essence") end,
    fill = function(tip)
      fillPool(tip, "essence")
      remark(tip, "A Prestige turns your Soul Shards into it.")
    end,
    click = openTree, hint = TREE },

  { key = "orbs", group = "Echoes", name = "Orbs of Lost Memories", label = "Orbs",
    about = "How many you have, to change your echoes.",
    text = function()
      local service = ProjectEbonhold.OrbService
      if not service or not service.GetCharges then return nil end
      if service.IsStateKnown and not service.IsStateKnown() then return nil end       -- it would say 0
      return S.Short(service.GetCharges())
    end,
    fill = function(tip)
      local c, seconds = session()
      gain(tip, "This session", c.o or 0, seconds, S.Short)
      remark(tip, "One forgets a stack of an echo and brings a new choice for it.")
    end,
    click = function() BE.Quick.ToggleJournal(1) end, hint = "Click: open your echoes" },
  { key = "musts", group = "Echoes", name = "Mandatory echoes", label = "Mandatory",
    about = "How many of those in your build you have.",
    more = "The echoes you have marked with a star on the page \"Echo Build\". It is only on the bar if there are any.",
    text = function()
      local musts = BE.Echoes.Musts()
      if not musts then return nil end
      return format("|cff%s%d/%d|r", musts.hits == musts.total and "40ff40" or "ffffff", musts.hits, musts.total)
    end,
    fill = function(tip)
      local musts = BE.Echoes.Musts()
      for _, echo in ipairs(musts and musts.list or {}) do
        line(tip, BE.Echoes.NameOf(echo.id), echo.missing == 0 and "|cff40ff40hit|r"
          or format("%s%d of %d|r", echo.have > 0 and "|cffffd100" or RED, echo.have, echo.want))
      end
      remark(tip, "Mark them with the star on the page \"Echo Build\".")
    end,
    click = function() BE.TogglePage("echoes") end, hint = "Click: open your echo build" },
  { key = "rerolls", group = "Echoes", name = "Rerolls", label = "Rerolls",
    about = "For echo choices, with banishes and freezes.",
    text = function() return leftOf("totalRerolls", "usedRerolls") end,
    fill = function(tip)
      line(tip, "Rerolls left", leftOf("totalRerolls", "usedRerolls") or 0)
      line(tip, "Banishes left", leftOf("remainingBanishes") or 0)
      line(tip, "Freezes left", leftOf("totalFreezes", "usedFreezes") or 0)
      remark(tip, "Of this run.")
    end },

  { key = "quests", group = "Account and world", name = "Quests", label = "Quests",
    about = "How many you have, and how many are done.",
    text = function()
      local count, done = quests()
      return format("%d/%d%s", count, MAX_QUESTLOG_QUESTS or 25,
        #done > 0 and "  |cff40ff40" .. #done .. " done|r" or "")
    end,
    fill = function(tip)
      local _, done, hidden = quests()
      for _, title in ipairs(done) do tip:AddDoubleLine(title, "done", 1, 1, 1, 0.25, 1, 0.25) end
      if #done == 0 then remark(tip, "None of them is done yet.") end
      if hidden > 0 then remark(tip, hidden .. " more under closed headings of the quest log.") end
    end,
    click = function() BE.TogglePage("summary") end, hint = "Click: what your quests still need" },
  { key = "dungeons", group = "Account and world", name = "Dungeons this hour", label = "Dungeons",
    about = "Of your account, from level 80 on.",
    text = function()
      local used, most = BE.Limit.Count()
      return used and rated(used, most - 2, most, used .. "/" .. most)
    end,
    fill = function() BE.Limit.ShowSlots() end,
    click = function() BE.Limit.Toggle() end, hint = "Click: turn the bar with \"Reset\" on or off" },
  { key = "raids", group = "Account and world", name = "Free raids", label = "Free Raids",
    about = "Where you can still loot a boss this week.",
    text = function()
      local free, all = BE.Raids.Count(C.Mine())
      return free and format("%d/%d", free, all)
    end,
    fill = function(tip) BE.Raids.Fill(tip, C.Mine()) end,
    click = function() BE.CharactersPage.ShowRaids() end, hint = "Click: see it for all your characters" },
  { key = "portals", group = "Account and world", name = "Demonic Portals", label = "Portals",
    about = "How many are open on your continent.",
    text = function() return (BE.Portals.Open()) end,
    fill = function(tip)
      local count, names, zones = BE.Portals.Open()
      if count == 0 then return remark(tip, "None right now.") end
      for _, name in ipairs(names or {}) do line(tip, name, zones[name]) end
    end,
    click = function() BE.Portals.Toggle() end, hint = "Click: turn the bar with the arrow on or off" },
  { key = "session", group = "Account and world", name = "Session", label = "Session",
    about = "How long it is, and what it has brought.",
    text = function()
      local minutes = floor((time() - S.Mine().session.at) / 60)
      return format("%d:%02d h", floor(minutes / 60), minutes % 60)
    end,
    fill = function(tip)
      local c, seconds = session()
      line(tip, "Time played", S.Time(seconds))
      gain(tip, "Soul Ashes", c.a or 0, seconds, S.Short)
      gain(tip, "Soul Shards", c.s or 0, seconds, S.Short)
      gain(tip, "Gold earned", S.Value(c, "in"), seconds, S.Money)
      if (c.xp or 0) > 0 then gain(tip, "Experience", c.xp, seconds, S.Short) end
      gain(tip, "Kills", c.k or 0, seconds, S.Short)
      gain(tip, "Dungeons", c.dn or 0, seconds, S.Short)
      gain(tip, "Demonic Portals", c.p or 0, seconds, S.Short)
    end,
    click = openStats, hint = "Click: open the statistics" },
  { key = "watched", group = "Account and world", name = "Shown on the backpack", label = "",
    about = "Emblems and others you have picked.",
    text = function()
      local parts = {}
      for i, one in ipairs(watched()) do parts[i] = format("|T%s:12:12:0:0|t %s", one[3], S.Short(one[2])) end
      return #parts > 0 and concat(parts, "  ") or nil
    end,
    fill = function(tip)
      for _, one in ipairs(watched()) do line(tip, one[1], one[2]) end
      remark(tip, "Pick them on the tab \"Currency\" of the character window with \"Show on Backpack\".")
    end,
    click = function() ToggleCharacter("TokenFrame") end, hint = "Click: open the tab \"Currency\"" },

  { key = "friends", group = "Friends", name = "BetterEbon friends", label = "BE Friends",
    about = "Online, of the list for all your characters.",
    text = function()
      local on, all = friendsOnline()
      return all > 0 and #on .. "/" .. all or nil
    end,
    fill = function(tip)
      local on = friendsOnline()
      addFriends(tip, on, true, "Linked with you")
      addFriends(tip, on, false, "Not linked")
      if #on == 0 then remark(tip, "Nobody is online.") end
    end,
    click = function() BE.TogglePage("friends") end, hint = "Click: open the list of BetterEbon" },
  { key = "gameFriends", group = "Friends", name = "Friends of the game", label = "Friends",
    about = "Online, of this character's own list.",
    text = function()
      local all, on = GetNumFriends()
      return all > 0 and (on or 0) .. "/" .. all or nil
    end,
    fill = function(tip)
      local all, on = GetNumFriends()
      for i = 1, all do
        local name, level, _, area, connected = GetFriendInfo(i)
        if name and connected then line(tip, name, format("level %d, %s", level or 0, area or "")) end
      end
      if (on or 0) == 0 then remark(tip, "Nobody is online.") end
    end,
    click = function() ToggleFriendsFrame(1) end, hint = "Click: open the friends list of the game" },

  { key = "gold", group = "Character", name = "Gold", label = "Gold",
    about = "What you carry, and all your characters.",
    text = function() return C.Gold(GetMoney()) end,
    fill = function(tip)
      local rich, all = {}, 0
      for _, char in pairs(C.All()) do
        if (char.gold or 0) > 0 then
          rich[#rich + 1] = char
          all = all + char.gold
        end
      end
      sort(rich, function(a, b) return a.gold > b.gold end)
      for _, char in ipairs(rich) do line(tip, UI.ClassName(char.name, char.class), C.Gold(char.gold)) end
      local warband = C.Warband()
      if warband and (warband.gold or 0) > 0 then
        line(tip, "Warband Bank", C.Gold(warband.gold))
        all = all + warband.gold
      end
      tip:AddDoubleLine("Together", C.Gold(all), 1, 0.82, 0, 1, 0.82, 0)
    end,
    click = openCharacters, hint = "Click: open the page \"Characters\"" },
  { key = "marks", group = "Character", name = "Marks of Torment", label = "Marks",
    about = "They upgrade gear at the Affix-Anvil.",
    text = function() return marks()[1] end,
    fill = function(tip)
      local held = marks()
      for kind, name in ipairs(MARKS) do line(tip, name, held[kind + 1]) end
      remark(tip, "In your bags and your bank. The bank counts once you have opened it.")
    end },
  { key = "bags", group = "Character", name = "Free bag slots", label = "Bags",
    about = "How much room is left, also in the banks.",
    text = function()
      local bags = C.Mine().bags
      return bags and rated(bags.free, 10, 3, bags.free) .. "/" .. bags.size
    end,
    fill = function(tip)
      local mine = C.Mine()
      for _, info in ipairs({ { mine.bags, "Bags" }, { mine.bank, "Bank" }, { mine.extended, "Extended Bank" },
        { C.Warband(), "Warband Bank" } }) do
        local place = info[1]
        line(tip, info[2], place and format("%d of %d free", place.free, place.size) or "not seen yet")
      end
    end,
    click = openCharacters, hint = "Click: open the page \"Characters\"" },
  { key = "durability", group = "Character", name = "Durability", label = "Durability",
    about = "Of the piece that is worn down the most.",
    text = function()
      local low = durability()
      return low and rated(low, 40, 15, format("%.0f%%", low))
    end,
    fill = function(tip)
      local low, average, broken = durability()
      if not low then return end
      line(tip, "Lowest piece", format("%.0f%%", low))
      line(tip, "Average", format("%.0f%%", average))
      if broken > 0 then line(tip, "Broken", RED .. broken .. "|r") end
    end },
  { key = "level", group = "Character", name = "Item level", label = "Item level",
    about = "The average of your worn gear.",
    text = function() return C.Mine().itemLevel end,
    click = openCharacters, hint = "Click: open the page \"Characters\"" },
  { key = "xp", group = "Character", name = "Experience", label = "XP",
    about = "How far this level is done, up to 80.",
    text = function()
      local most = UnitXPMax("player")
      if UnitLevel("player") >= MAX_LEVEL or most == 0 then return nil end
      return format("%.0f%%", UnitXP("player") / most * 100)
    end,
    fill = function(tip)
      local c, seconds = session()
      local have, most = UnitXP("player"), UnitXPMax("player")
      line(tip, "This level", S.Short(have) .. " of " .. S.Short(most))
      if GetXPExhaustion() then line(tip, "Rested", S.Short(GetXPExhaustion())) end
      gain(tip, "This session", c.xp or 0, seconds, S.Short)
      local rate = anHour(c.xp or 0, seconds)
      if rate and rate > 0 then line(tip, "Next level in about", S.Time((most - have) / rate * 3600)) end
    end,
    click = openStats, hint = "Click: open the statistics" },
}
I.ITEMS = ITEMS

-- The same in the order of the player. What is not in it yet, from a newer version, comes after the rest.
local function inOrder()
  if sequence then return sequence end
  local at = {}
  sequence = {}
  for i, key in ipairs(settings().order) do at[key] = i end
  for i, item in ipairs(ITEMS) do
    sequence[i] = item
    at[item.key] = at[item.key] or #settings().order + i
  end
  sort(sequence, function(a, b) return at[a.key] < at[b.key] end)
  return sequence
end

-- --------------------------------------------------------------- strip --

function I.ShowTip(button)
  local item = button.item
  GameTooltip:SetOwner(button, settings().bottom and "ANCHOR_TOP" or "ANCHOR_BOTTOM")
  GameTooltip:SetText(item.name, 1, 0.82, 0)
  if item.fill then item.fill(GameTooltip) end
  if item.hint then UI.Hint(item.hint) end
  UI.Hint("Drag: move it along the bar")
  UI.Hint("Right click: choose what is shown")
  GameTooltip:Show()
end

local function onClick(self, mouse)
  if mouse == "RightButton" then return BE.TogglePage("info") end
  if self.item.click then self.item.click(self) end
end

local arrange
local marker                -- while a value is dragged: colors it, and the place where it would land

-- A value that is dragged goes before the first one whose middle is on the right of the mouse, or to the end.
-- Returns that one, and the one it would come after; nil where there is none.
local function landing(dragged)
  local x, last = GetCursorPosition() / dragged:GetEffectiveScale(), nil
  for _, item in ipairs(inOrder()) do
    local other = buttons[item.key]
    if other and other ~= dragged and other:IsShown() then
      if other:GetCenter() > x then return other, last end
      last = other
    end
  end
  return nil, last
end

local function follow()
  local dragged = marker.dragged
  if not dragged:IsShown() then return marker:Hide() end       -- it has no value any more
  local before, after = landing(dragged)
  local moves = after ~= dragged.previous
  UI.Show(marker.line, moves)
  UI.Show(marker.glow, moves)
  if moves then
    marker.line:ClearAllPoints()
    marker.line:SetPoint("CENTER", before or after, before and "LEFT" or "RIGHT")
  end
end

local function onDrag(self)
  GameTooltip:Hide()
  if not marker then
    marker = CreateFrame("Frame", nil, strip.middle)
    marker:Hide()
    marker:SetAllPoints(strip.middle)
    marker:SetFrameLevel(strip.middle:GetFrameLevel() + 5)     -- above the values
    marker.held = marker:CreateTexture(nil, "BACKGROUND")
    marker.glow = marker:CreateTexture(nil, "BORDER")
    marker.line = marker:CreateTexture(nil, "ARTWORK")
    marker.line:SetSize(3, HEIGHT)
    marker.glow:SetSize(15, HEIGHT)
    marker.glow:SetPoint("CENTER", marker.line)
    marker:SetScript("OnUpdate", follow)
    marker:SetScript("OnHide", marker.Hide)                    -- with the strip: do not come back with it
  end
  local r, g, b = UI.ACCENT[1], UI.ACCENT[2], UI.ACCENT[3]
  marker.held:SetTexture(r, g, b, 0.40)
  marker.glow:SetTexture(r, g, b, 0.35)
  marker.line:SetTexture(r, g, b, 1)
  marker.held:ClearAllPoints()
  marker.held:SetAllPoints(self)
  marker.dragged = self
  follow()
  marker:Show()
end

local function onDrop(self)
  if not marker or not marker:IsShown() or marker.dragged ~= self then return end
  marker:Hide()
  local before, after = landing(self)
  if after == self.previous then return end                    -- still in its place
  local order = {}
  for _, item in ipairs(inOrder()) do
    local other = buttons[item.key]
    if other ~= self then
      if other and other == before then order[#order + 1] = self.item.key end
      order[#order + 1] = item.key
    end
  end
  if not before then order[#order + 1] = self.item.key end
  settings().order, sequence = order, nil
  arrange()
end

local function createButton(item)
  local button = CreateFrame("Button", nil, strip.middle)
  button:SetHeight(HEIGHT)
  button.item, button.wide = item, 0
  button.text = UI.Text(button, "GameFontHighlightSmall", "CENTER")
  button.text:SetPoint("CENTER")
  button.edge = button:CreateTexture(nil, "ARTWORK")        -- between two groups
  button.edge:SetTexture(1, 1, 1, 0.22)
  button.edge:SetPoint("LEFT")
  button.edge:SetSize(1, HEIGHT - 8)
  button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  button:SetScript("OnClick", onClick)
  button:SetScript("OnEnter", I.ShowTip)
  button:SetScript("OnLeave", function() GameTooltip:Hide() end)
  button:RegisterForDrag("LeftButton")
  button:SetScript("OnDragStart", onDrag)
  button:SetScript("OnDragStop", onDrop)
  return button
end

-- Beside each other, all of them in the middle of the screen, or further right if the quick buttons need the room. If
-- there are too many for the screen they move closer together.
function arrange()
  local shown, x = {}, 0
  for _, item in ipairs(inOrder()) do
    local button = buttons[item.key]
    if button and button:IsShown() then
      shown[#shown + 1] = button
      x = x + button.wide
    end
  end
  local over = (x + BE.Quick.Width() - UIParent:GetWidth()) / max(1, #shown)
  local less = min(ROOM - NEAR, max(0, over))
  x = 0
  for i, button in ipairs(shown) do
    button.previous = shown[i - 1]
    UI.Show(button.edge, i > 1 and button.previous.item.group ~= button.item.group)
    button:SetPoint("LEFT", x, 0)
    button:SetWidth(button.wide - less)
    x = x + button.wide - less
  end
  strip.middle:SetWidth(max(1, x))
  strip.middle:SetPoint("CENTER", max(0, BE.Quick.Width() + x / 2 - UIParent:GetWidth() / 2), 0)
end

function I.Arrange()
  if strip then arrange() end
end

-- all: also what does not change every second.
local function paint(all)
  local moved = false
  for _, item in ipairs(ITEMS) do
    if all or item.quick then
      local button = buttons[item.key]
      local text = settings().values[item.key] and item.text() or nil
      if text and not button then
        button = createButton(item)
        buttons[item.key] = button
        moved = true
      end
      if button then
        if (text ~= nil) ~= (button:IsShown() and true or false) then
          UI.Show(button, text)
          moved = true
        end
        if text then
          button.text:SetText(item.label ~= "" and "|cff909090" .. item.label .. "|r " .. text or text)
          local needs = ceil(button.text:GetStringWidth()) + ROOM
          if needs > button.wide or needs < button.wide - SLACK then button.wide, moved = needs, true end
        end
      end
    end
  end
  if moved then arrange() end
end

local function onUpdate(_, elapsed)
  since = since + elapsed
  if since < 1 then return end
  since, ticks = 0, ticks + 1
  BE.Safe(paint, ticks % SLOW == 0)
end

local function place()
  local bottom = settings().bottom
  local edge = bottom and "BOTTOM" or "TOP"
  -- the art of some action bars hangs down over the edge, and the world may end above it
  strip:SetFrameStrata(bottom and "HIGH" or "BACKGROUND")
  UI.Skin(strip, 0.07, 0.07, 0.09, bottom and 1 or 0.80)
  strip:ClearAllPoints()
  strip:SetPoint(edge .. "LEFT", screen, edge .. "LEFT")
  strip:SetPoint(edge .. "RIGHT", screen, edge .. "RIGHT")
end

-- All of the interface hangs from UIParent. So its upper edge goes down by the height of the strip, or its lower edge
-- goes up, and everything makes room, wherever the player or the server's Edit Mode has put it. In combat the game does
-- not allow this; then it happens right after.
-- The game measures positions from the lower edge of the screen, not from that of UIParent. Who reads one and sets it
-- against UIParent has to take UIParent:GetBottom() off it.
local function push()
  local bar, bottom = settings().bar, settings().bottom
  local top, low = bar and not bottom and HEIGHT or 0, bar and bottom and not editing and HEIGHT or 0
  if top == above and low == below or InCombatLockdown() then return end
  above, below = top, low
  UIParent:SetPoint("TOPLEFT", 0, -above)
  UIParent:SetPoint("BOTTOMRIGHT", 0, below)
end

local function build()
  screen = CreateFrame("Frame")
  screen:SetPoint("TOPLEFT")
  screen:SetPoint("BOTTOMRIGHT")
  strip = CreateFrame("Frame", "BetterEbonInfoBar", UIParent)
  strip:Hide()
  strip:SetHeight(HEIGHT)
  strip:EnableMouse(true)
  strip:SetScript("OnMouseUp", function(_, mouse)
    if mouse == "RightButton" then BE.TogglePage("info") end
  end)
  strip.middle = CreateFrame("Frame", nil, strip)
  strip.middle:SetSize(1, HEIGHT)
  strip:SetScript("OnUpdate", onUpdate)
  place()
end

local function refresh()
  if settings().bar and not strip then build() end
  if not strip then return end
  push()
  UI.Show(strip, settings().bar and not (editing and settings().bottom))
  if settings().bar then
    paint(true)
    BE.Quick.Attach(strip)
  end
end

-- The server's Edit Mode saves positions as they are measured on the screen. So a strip at the lower edge gives its room
-- back before the Edit Mode opens, and takes it again once it is closed.
local function watchEditMode()
  local mode = ProjectEbonhold.EditMode
  if type(mode) ~= "table" or type(mode.Enter) ~= "function" or type(mode.Exit) ~= "function" then return end
  local enter = mode.Enter
  local function check()
    local panel = EbonholdEditModePanel
    if not editing or panel and panel:IsShown() then return end
    editing = false
    refresh()
  end
  local function open()
    enter()
    check()                 -- in case it did not open
  end
  function mode.Enter()
    if InCombatLockdown() then return enter() end
    local wait = below > 0
    editing = true
    refresh()
    if wait then BE.After("info.edit", 0.05, open) else open() end       -- everything has to be in its place first
  end
  hooksecurefunc(mode, "Exit", check)
end

-- ----------------------------------------------------------- settings --

function I.IsEnabled() return settings().bar end

function I.SetEnabled(on)
  settings().bar = on and true or false
  refresh()
end

function I.IsBottom() return settings().bottom end

function I.SetBottom(on)
  settings().bottom = on and true or false
  if strip then
    place()
    refresh()
  end
end

function I.IsShown(key) return settings().values[key] end

function I.SetShown(key, on)
  settings().values[key] = on and true or false
  refresh()
end

-- /be bar
function I.Toggle()
  I.SetEnabled(not settings().bar)
  BE.PrintState("The info bar", settings().bar, "/be bar", "Right click it to choose what it shows.")
end

BE.OnReady(function()
  local function paintNow()
    if strip and strip:IsVisible() then paint(true) end
  end
  C.OnChange(paintNow)
  BE.Friends.OnChange(function()
    if settings().values.friends then BE.Once("info.friends", 0.1, paintNow) end
  end)
  BE.On("PLAYER_REGEN_ENABLED", push)
  watchEditMode()
  refresh()
end)
