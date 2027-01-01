-- BetterEbon - Side window: one small window at the side of the screen, with a tab for each thing a player wants at hand while
-- playing: what is left to do for a character that levels (Twink.lua), the waystones (Waystones.lua), the raids (RaidWays.lua),
-- setups to load again (ShareBuild.lua), and messages with notes about players (Messages.lua). They add themselves with D.Add() and
-- fill their own tab.
--
-- The tabs have names, or only icons: the button "Aa" beside them changes that. The window is as long as its open tab needs, or as
-- the player has made it for that tab by dragging its lower edge or corner. The corner makes all of it smaller or larger, too, when
-- it is dragged to the side. Exporting is not here but on the page "Export / Import", in the window of /be.
--
-- It comes up for every character that still levels and stays until the player closes it there. /be side, the menu of the
-- minimap button and an icon of the info bar show and hide it for any character. A tab is only built once it is opened, and
-- does nothing while it is hidden.

local _, BE = ...
local UI = BE.UI
local D = {}
BE.Side = D

local ipairs, pairs, floor, max, min = ipairs, pairs, math.floor, math.max, math.min

local MAX_LEVEL = 80         -- below it a character has the window without asking for it
local WIDTH, BODY = 420, 206 -- BODY: the height of a tab above its line of buttons, as long as it has not said its own
local TABS = UI.LINE + 6     -- the room for the row of tabs
local REST = UI.TOP + TABS + UI.GAP + UI.LINE + UI.FOOT      -- of the window, above and below a tab
local ORDER = { "twink", "ways", "raids", "setups", "messages" }

-- { key, name = on the tab, title = of the window while it is open, icon, page = where the gear leads to, and its name,
--   build(window, top, bottom) -> its frame: hidden, as large as the window, begins at top and ends above the line of buttons
--     at bottom. It paints itself with OnShow, says with D.Fit() how much room it needs, and D.Room() says how much it has }
local parts = {}
local window, tabs, names
local frames, heights, leasts, current = {}, {}, {}, nil

function D.Add(part) parts[part.key] = part end

local function saved() return BE.db.side end

-- What is remembered for the character that is played: { shown, tab }.
local function own()
  local chars = saved().chars
  chars[BE.me] = chars[BE.me] or {}
  return chars[BE.me]
end

-- How high a tab is between the row of tabs and its line of buttons: what it needs, or what the player wants.
function D.Room(key)
  local need, long = heights[key] or BODY, saved().long[key]
  if not long then return need end
  return max(leasts[key] or need, min(long, floor(UIParent:GetHeight() / saved().scale - REST)))
end

local function fit() window:SetHeight(REST + D.Room(current)) end

-- height: what the tab needs there. least: how far it can be made shorter, if it has a list that scrolls.
function D.Fit(key, height, least)
  least = min(least or height, height)
  if heights[key] == height and leasts[key] == least then return end
  heights[key], leasts[key] = height, least
  if key == current then fit() end
end

local function open(key)
  if not parts[key] then key = ORDER[1] end      -- a tab of an older version was remembered
  local part = parts[key]
  current, own().tab = key, key
  for i, each in ipairs(ORDER) do
    if each == key then tabs:Select(i) end
  end
  if not frames[key] then frames[key] = part.build(window, UI.TOP + TABS, UI.FOOT + UI.LINE + UI.GAP) end
  for other, frame in pairs(frames) do
    if other ~= key then frame:Hide() end
  end
  frames[key]:Show()
  fit()
  window.title:SetText(part.title)
  window.gear:LeadTo(part.page[1], part.page[2])
end

local function build()
  window = UI.Aside("", WIDTH, REST + BODY, saved(), function() D.SetShown(false) end,
    "Closes it for this character. The menu of the minimap button or /be side brings it back.")
  function window:Stretch(height)
    local long = saved().long
    long[current] = height and floor(height - REST + 0.5) or nil
    if height then long[current] = D.Room(current) end        -- no shorter and no longer than it can be
    fit()
  end
  local labels, icons = {}, {}
  for i, key in ipairs(ORDER) do labels[i], icons[i] = parts[key].name, parts[key].icon end
  tabs = UI.Tabs(window, UI.TOP, window.inner, labels, function(number) open(ORDER[number]) end, icons)
  names = UI.Button(window, "Aa", 26, function() D.SetNames(not D.HasNames()) end)
  names:SetHeight(18)
  names:SetPoint("TOPRIGHT", -UI.PAD, -UI.TOP - 2)         -- in the middle of the row of tabs, which is 4 higher
  UI.Tip(names, "Names on the tabs", "Off: icons only. Point at one to see its name.", "Click: turn them on or off")
  D.SetNames(D.HasNames())
end

function D.HasNames() return saved().names end

function D.SetNames(on)
  saved().names = on and true or false
  if not tabs then return end
  tabs:SetPictures(not saved().names)
  names:SetSelected(saved().names)
end

function D.IsShown() return own().shown == true end

function D.Window() return window end         -- for the pictures of Dev.lua; nil before it was open

-- key: the tab to open, without one it is the last one.
function D.SetShown(on, key)
  own().shown = on and true or false
  if on and not window then build() end
  if window then UI.Show(window, on) end
  if on then open(key or own().tab or "ways") end
  BE.Quick.Paint()
end

-- The same key once more hides it.
function D.Toggle(key)
  D.SetShown(not D.IsShown() or key ~= nil and key ~= current, key)
  if not D.IsShown() then BE.PrintState("The side window", false, "/be " .. (key or "side")) end
end

BE.OnReady(function()
  local mine = own()
  if mine.shown == nil and UnitLevel("player") < MAX_LEVEL then mine.shown, mine.tab = true, "twink" end
  if mine.shown then
    BE.After("side.open", 2, function()
      if D.IsShown() and not window then D.SetShown(true) end
    end)
  end
end)
