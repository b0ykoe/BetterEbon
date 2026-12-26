-- BetterEbon - core: saved settings, events, timers and the frame-budget worker.
--
-- Performance rules every module follows:
--   * nothing polls. Work starts from a game event or a click; bursts of the same event are
--     merged into one run (BE.Once).
--   * the timer and worker frames are hidden (no OnUpdate at all) while there is nothing to do.
--   * anything that touches more than a handful of objects goes through BE.Work, which stops
--     after a few milliseconds and carries on in the next frame.

local ADDON, BE = ...
_G.BetterEbon = BE

local pairs, type, next, xpcall, tremove = pairs, type, next, xpcall, table.remove
local GetTime, debugprofilestop = GetTime, debugprofilestop

-- Written here and not read from the .toc: the client keeps the .toc it saw at its start, so
-- after a /reload it would name a version that is not the one running.
BE.version = "1.14.0"

-- ------------------------------------------------------------- settings --

local DEFAULTS = {
  minimap = { hide = false, angle = 200 },
  board = {
    enabled = false,         -- master switch: nothing is accepted before the player turns it on
    mode = "auto",           -- "auto" = current instance / area, "custom" = only checked contracts
    instance = true,
    instanceRepeat = true,
    instanceDelay = 5,       -- seconds in an instance before its contracts are accepted
    contractOnly = true,     -- with a Spirit Healer's contract for a dungeon: leave those of other dungeons alone
    instanceLeave = "ask",   -- "ask" | "abandon" | "keep"
    leaveDelay = 10,         -- seconds after leaving an instance before that happens, sooner with a new search
    area = true,
    areaRepeat = true,
    areaLeave = "keep",
    areaGrounded = true,     -- do not collect every zone flown over
    areaRange = 400,         -- yards from the player to the contract's camp; 0 = the whole zone
    alsoCustom = false,      -- auto mode: take the checked contracts too
    customRepeat = true,
    complete = true,
    completeAll = true,
    chat = true,
    custom = {},             -- [questId] = title
  },
  contract = { bar = true, x = 0, y = -80 },   -- the bar of ContractRun.lua: shown, and its place from the top
  tree = { enabled = true, descriptions = true, list = true, prebuild = true, kept = true },
  summary = {
    source = "log",          -- "log" | "custom" (+ checked contracts) | "all" (+ every craft contract)
    auction = true,          -- list beside the auction house
    tab = "quests",          -- the page of it: "quests" | "affixes" | "echoes"
    mats = true,             -- list the materials
    finished = true,         -- list what the quests want handed in
    limit = true,            -- count a contract as often as it can still be turned in
  },
  affixes = {
    rank = 5,                -- an affix is done once this rank or a higher one is learned
    category = 0,            -- 0 = every one, else 1 to 5 as in the Affix Book
    class = true,            -- leave out what only other classes can use
  },
  plan = {},                 -- [character - realm][affix family] = 1 on the wishlist, -1 left out
  planRole = {},             -- [character - realm] = "damage" | "tank" | "heal"; none = from the talents
  copy = {
    rank = 1,                -- only affixes learned in this rank or a higher one
    category = 0,            -- 0 = every one, else 1 to 5 as in the Affix Book
    epic = false,            -- epic gear may be used for copies too
  },
  copyOut = {},              -- [character - realm][affix family or "item:" .. id] = true: left out of the copies
  echoBuild = {},            -- [character - realm] = the pasted build code or link
  update = { enabled = true, version = "", at = 0, shown = "" },   -- newest version heard of, when,
                                                                  -- and the last one the window came up for
  prices = {},               -- [realm][lower case item name or "affix:" .. enchantId]
                             --   = { copper each, time seen, all seen }
}

local function fill(target, defaults)
  for key, value in pairs(defaults) do
    if type(value) == "table" then
      if type(target[key]) ~= "table" then target[key] = {} end
      fill(target[key], value)
    elseif type(target[key]) ~= type(value) then
      target[key] = value
    end
  end
  return target
end

-- --------------------------------------------------------------- helpers --

local function onError(err) return geterrorhandler()(err) end

-- A fault in one of our callbacks is shown like any Lua error, but never stops the caller:
-- the Call Board service runs its listeners unprotected, one after the other.
function BE.Safe(fn, a, b, c)
  return xpcall(function() return fn(a, b, c) end, onError)
end

function BE.Print(text)
  DEFAULT_CHAT_FRAME:AddMessage("|cffb048f8BetterEbon|r: " .. text)
end

function BE.Trim(text)
  return (tostring(text or ""):gsub("^%s+", ""):gsub("%s+$", ""))
end

-- 950, 16.1k, 218k, 1.2M
function BE.Short(n)
  local unit, size = "", 1
  if n >= 1000000 then unit, size = "M", 1000000 elseif n >= 1000 then unit, size = "k", 1000 end
  n = n / size
  if unit == "" or n >= 100 then return string.format("%d%s", n, unit) end
  return (string.format("%.1f", n):gsub("%.0$", "")) .. unit
end

-- The client only knows the names of items it has seen. Asks the server once for each other one;
-- the name arrives a moment later. Returns the name, or nil and whether it was asked for just now.
local itemTip
local askedItems = {}

function BE.ItemName(id)
  local name = GetItemInfo(id)
  if name or askedItems[id] then return name end
  askedItems[id] = true
  itemTip = itemTip or CreateFrame("GameTooltip", "BetterEbonItemTip", nil, "GameTooltipTemplate")
  itemTip:SetOwner(UIParent, "ANCHOR_NONE")
  itemTip:SetHyperlink("item:" .. id)
  itemTip:Hide()
  return nil, true
end

-- Search text -> list of terms that must all occur; "text in quotes" is one term.
function BE.ParseSearch(text)
  local terms = {}
  text = BE.Trim(text):lower():gsub('"([^"]+)"', function(phrase)
    terms[#terms + 1] = phrase
    return " "
  end)
  text = text:gsub('"', " ")
  for word in text:gmatch("%S+") do terms[#terms + 1] = word end
  return terms
end

function BE.HasAll(text, terms)
  for i = 1, #terms do
    if not text:find(terms[i], 1, true) then return false end
  end
  return true
end

-- ---------------------------------------------------------------- events --

local handlers = {}
local eventFrame = CreateFrame("Frame")

eventFrame:SetScript("OnEvent", function(_, event, ...)
  local list = handlers[event]
  if not list then return end
  for i = #list, 1, -1 do
    local fn = list[i]
    if fn then BE.Safe(fn, ...) end
  end
end)

function BE.On(event, fn)
  local list = handlers[event]
  if not list then
    list = {}
    handlers[event] = list
    eventFrame:RegisterEvent(event)
  end
  for i = 1, #list do
    if list[i] == fn then return end
  end
  list[#list + 1] = fn
end

function BE.Off(event, fn)
  local list = handlers[event]
  if not list then return end
  for i = #list, 1, -1 do
    if list[i] == fn then tremove(list, i) end
  end
  if #list == 0 then
    handlers[event] = nil
    eventFrame:UnregisterEvent(event)
  end
end

-- ---------------------------------------------------------------- timers --

local timers = {}      -- key -> { at, fn }
local nextAt = 0
local due = {}
local clock = CreateFrame("Frame")
clock:Hide()

local function rearm()
  nextAt = nil
  for _, timer in pairs(timers) do
    if not nextAt or timer.at < nextAt then nextAt = timer.at end
  end
  if nextAt then clock:Show() else clock:Hide() end
end

clock:SetScript("OnUpdate", function()
  local now = GetTime()
  if nextAt and now < nextAt then return end

  local n = 0
  for key, timer in pairs(timers) do
    if timer.at <= now then
      n = n + 1
      due[n] = timer
      timers[key] = nil
    end
  end
  for i = 1, n do
    local timer = due[i]
    due[i] = nil
    BE.Safe(timer.fn)
  end
  rearm()
end)

-- Run fn in `delay` seconds; the same key again replaces the earlier call.
function BE.After(key, delay, fn)
  timers[key] = { at = GetTime() + delay, fn = fn }
  rearm()
end

-- Same, but the earlier of the two calls wins: merges bursts of events without pushing the
-- run further and further away.
function BE.Once(key, delay, fn)
  local timer = timers[key]
  if not timer or timer.at > GetTime() + delay then BE.After(key, delay, fn) end
end

function BE.Cancel(key)
  if timers[key] then
    timers[key] = nil
    rearm()
  end
end

-- ---------------------------------------------------------------- worker --

local BUDGET_MS = 2.5     -- per frame, for all jobs together
local MAX_STEPS = 60      -- per job and frame, should the profiling clock not be running
local jobs = {}
local worker = CreateFrame("Frame")
worker:Hide()

worker:SetScript("OnUpdate", function(self)
  local start = debugprofilestop()
  for i = #jobs, 1, -1 do
    local job = jobs[i]      -- nil when another job was stopped by the one before
    if job then
      local steps, ok, finished = 0, true, false
      repeat
        ok, finished = xpcall(job.step, onError)
        steps = steps + 1
      until not ok or finished or steps >= MAX_STEPS or debugprofilestop() - start >= BUDGET_MS
      if not ok or finished then
        for at = #jobs, 1, -1 do
          if jobs[at] == job then tremove(jobs, at) end
        end
      end
    end
  end
  if #jobs == 0 then self:Hide() end
end)

-- step() does one small unit of work and returns true once everything is done.
function BE.Work(key, step)
  BE.StopWork(key)
  jobs[#jobs + 1] = { key = key, step = step }
  worker:Show()
end

function BE.StopWork(key)
  for i = #jobs, 1, -1 do
    if jobs[i].key == key then tremove(jobs, i) end
  end
end

-- --------------------------------------------------------------- startup --

local starters = {}

-- fn runs once the saved settings are loaded and every other addon is in place.
function BE.OnReady(fn) starters[#starters + 1] = fn end

local function onLoaded(name)
  if name ~= ADDON then return end
  BE.Off("ADDON_LOADED", onLoaded)
  BetterEbonDB = fill(type(BetterEbonDB) == "table" and BetterEbonDB or {}, DEFAULTS)
  BE.db = BetterEbonDB
end

local function onLogin()
  BE.Off("PLAYER_LOGIN", onLogin)
  if type(ProjectEbonhold) ~= "table" then
    BE.Print("Project Ebonhold was not found - this addon only works on Ebonhold.")
    return
  end
  for i = 1, #starters do BE.Safe(starters[i]) end
end

BE.On("ADDON_LOADED", onLoaded)
BE.On("PLAYER_LOGIN", onLogin)
