-- BetterEbon - tells when a newer version is out.
--
-- An addon cannot read the web, so the news travels between players who have BetterEbon. Each one
-- says its version once after the login: in a chat channel all of them join, which no chat window
-- shows, and to the guild and group. Whoever has a newer version answers, everybody else stays
-- silent. Nothing but the version number is sent. Friends.lua uses the same channel to look for a player by the name
-- they gave themself.
--
-- A version with a suffix ("1.9.0-dev") is a build that is not released: it listens, but never says
-- its version.

local _, BE = ...
local UI = BE.UI
local N = {}
BE.Update = N

local tonumber, type = tonumber, type
local lower, match, format = string.lower, string.match, string.format
local time, GetTime, random = time, GetTime, math.random

local PREFIX = "BetterEbon"
local NET = "betterebon"       -- the chat channel
N.NET = NET                    -- for Messages.lua, which lists the channels of the player
local PAGE = "https://github.com/b0ykoe/BetterEbon/releases/latest"
local ADDON_CHANNELS = { GUILD = true, PARTY = true, RAID = true }
local LOGIN_DELAY = 12         -- seconds; the game's own channels come first and keep their numbers
local GROUP_DELAY = 4
local JOIN_WAIT, JOIN_TRIES = 3, 3
local ANSWER_GAP = 60          -- between two messages of ours on the same channel
local KEPT = 3 * 86400         -- a newer version nobody mentioned for that long is forgotten
local TOO_NEW = 2000000        -- two major versions ahead: somebody is joking

local cfg                      -- { enabled, version, at, shown }: the newest version heard of
local mine                     -- our version as a number
local released                 -- nil for an unreleased build
local lastSaid = {}            -- channel -> time
local group                    -- channel of the group we are in
local told                     -- the version already announced in chat

-- "1.7.0" -> 1007000, nil for anything that is not a release
local function parse(version)
  local major, minor, patch = match(version or "", "^(%d%d?%d?)%.(%d%d?%d?)%.(%d%d?%d?)$")
  return major and tonumber(major) * 1000000 + tonumber(minor) * 1000 + tonumber(patch) or nil
end

-- The newer version that is out, or nil.
function N.Newer()
  if not mine or not cfg.enabled or time() - cfg.at > KEPT then return nil end
  return (parse(cfg.version) or 0) > mine and cfg.version or nil
end

-- The window comes up once for each new version, and not in the middle of a fight.
local function showOnce()
  BE.Off("PLAYER_REGEN_ENABLED", showOnce)
  local version = N.Newer()
  if not version or cfg.shown == version then return end
  if UnitAffectingCombat("player") then return BE.On("PLAYER_REGEN_ENABLED", showOnce) end
  cfg.shown = version
  N.ShowLink()
end

local function tell()
  local version = N.Newer()
  if not version or version == told then return end
  told = version
  BE.Print(format("Version |cffffd100%s|r is out, you have %s. |cffffd100/be update|r opens the download.",
    version, BE.version))
  UI.PaintVersions()
  showOnce()
end

-- ------------------------------------------------------------ messages --

local function groupChannel()
  local _, kind = IsInInstance()
  if kind == "pvp" or kind == "arena" then return nil end     -- strangers, and a channel of its own
  return GetNumRaidMembers() > 0 and "RAID" or GetNumPartyMembers() > 0 and "PARTY" or nil
end

local function netId()
  local id = GetChannelName(NET)
  return type(id) == "number" and id > 0 and id or nil
end

local function say(channel)
  if not released or not cfg.enabled or not channel then return end
  if channel == NET then
    local id = netId()
    -- a chat message would end the player's AFK; somebody else answers
    if not id or UnitIsAFK("player") then return end
    SendChatMessage(PREFIX .. " " .. BE.version, "CHANNEL", nil, id)
  elseif channel == "GUILD" then
    if not IsInGuild() then return end
    SendAddonMessage(PREFIX, BE.version, channel)
  else
    if channel ~= groupChannel() then return end
    SendAddonMessage(PREFIX, BE.version, channel)
  end
  lastSaid[channel] = GetTime()
end

local function heard(version, channel)
  local theirs = cfg.enabled and parse(version)
  if not theirs or theirs - mine >= TOO_NEW then return end
  local answer = "update.answer." .. channel
  if theirs < mine then
    if not released then return end
    -- a random moment, so that one of the newer versions answers and the others see it
    local wait = 1 + random() * (channel == NET and 9 or 5)
    local free = (lastSaid[channel] or -ANSWER_GAP) + ANSWER_GAP - GetTime()
    BE.Once(answer, free > wait and free or wait, function() say(channel) end)
    return
  end
  BE.Cancel(answer)
  if theirs > mine and theirs >= (parse(N.Newer()) or 0) then
    cfg.version, cfg.at = version, time()
    tell()
  end
end

local function onAddonMessage(prefix, version, channel)
  if prefix == PREFIX and ADDON_CHANNELS[channel] then heard(version, channel) end
end

local function onGroup()
  local now = groupChannel()
  if now == group then return end
  group = now
  if now then BE.After("update.group", GROUP_DELAY, function() say(groupChannel()) end) end
end

-- ------------------------------------------------------ hidden channel --

-- title = "5. betterebon", name = "betterebon"
local function isNet(title, name)
  if type(name) == "string" and name ~= "" then return lower(name) == NET end
  return type(title) == "string" and match(lower(title), "^%d+%.%s*(.-)%s*$") == NET
end

-- Joined without a chat window, so none shows it. The filter is for windows and chat addons that
-- show every channel.
local function mute(_, _, _, _, _, title, _, _, _, _, name) return isNet(title, name) end

-- A frame of its own: this event comes with every line of every channel.
local listener = CreateFrame("Frame")
listener:SetScript("OnEvent", function(_, _, text, sender, _, title, _, _, _, _, name)
  if not isNet(title, name) then return end
  heard(match(text or "", "^" .. PREFIX .. " (%S+)$"), NET)
  local code = match(text or "", "^" .. PREFIX .. "%? (%x+)$")
  if code and sender then N.onSearch(sender, code) end
end)

-- Set by Friends.lua: somebody looks for a player.
function N.onSearch() end

-- Asks everybody in the channel. Returns false if we are not in it.
function N.Search(code)
  local id = cfg.enabled and netId()
  if not id then return false end
  SendChatMessage(PREFIX .. "? " .. code, "CHANNEL", nil, id)
  return true
end

-- Joined for this session only, so nothing is left behind without the addon.
local function join(try)
  if not cfg.enabled then return end
  if netId() then return say(NET) end
  if try > JOIN_TRIES then return end            -- all ten channels taken: guild and group remain
  JoinTemporaryChannel(NET)
  BE.After("update.join", JOIN_WAIT, function() join(try + 1) end)
end

local function start()
  if not cfg.enabled then return end
  tell()
  group = groupChannel()
  say("GUILD")
  say(group)
  BE.On("PARTY_MEMBERS_CHANGED", onGroup)
  BE.On("RAID_ROSTER_UPDATE", onGroup)
  listener:RegisterEvent("CHAT_MSG_CHANNEL")
  join(1)
end

function N.SetEnabled(enabled)
  cfg.enabled = enabled
  if enabled then
    start()
  else
    BE.Cancel("update.join")
    listener:UnregisterEvent("CHAT_MSG_CHANNEL")
    if netId() then LeaveChannelByName(NET) end
  end
  UI.PaintVersions()
end

-- -------------------------------------------------------------- window --

local window

local function buildWindow()
  window = UI.Window("BetterEbonUpdateWindow", "BetterEbon update", 400, 150)
  window.text = UI.Text(window, "GameFontHighlight")
  window.text:SetPoint("TOPLEFT", UI.PAD, -UI.TOP - 4)
  window.open = UI.Button(window, "Open the download page", 376, function()
    BE.Safe(EbonholdOpenURL, PAGE)
    window:Hide()
  end)
  window.open:SetPoint("TOPLEFT", UI.PAD, -64)
  UI.Tip(window.open, "Open the download page", "The newest release on GitHub, in your browser.", "Click: open it")
  local box
  box = UI.EditBox(window, 376, "", function(text)
    if text ~= PAGE then
      box:SetText(PAGE)
      box:HighlightText()
    end
  end)
  box:SetPoint("TOPLEFT", UI.PAD, -92)
  box:SetScript("OnEscapePressed", function() window:Hide() end)
  box:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
  window.box = box
end

-- The download page: a button where the client can open a browser, and the address to copy.
function N.ShowLink()
  if not window then buildWindow() end
  local version = N.Newer()
  local canOpen = type(EbonholdOpenURL) == "function"
  window.text:SetText(version and format("Version |cffffd100%s|r is out, you have %s.", version, BE.version)
    or format("You have version %s.", BE.version))
  window.open:SetActive(canOpen)
  window.open:SetLabel(canOpen and "Open the download page" or "Copy the address below with Ctrl+C")
  window:Show()
  -- the box gets the keyboard only when clicked: the window may come up while the player is moving
  window.box:SetText(PAGE)
end

BE.OnReady(function()
  cfg, released = BE.db.update, parse(BE.version)
  -- an unreleased build is older than the release of the same number
  mine = released or (parse(match(BE.version, "^([%d%.]+)%-")) or 0) - 0.5
  for _, event in ipairs({ "CHAT_MSG_CHANNEL", "CHAT_MSG_CHANNEL_NOTICE", "CHAT_MSG_CHANNEL_NOTICE_USER" }) do
    ChatFrame_AddMessageEventFilter(event, mute)
  end
  BE.On("CHAT_MSG_ADDON", onAddonMessage)
  BE.After("update.login", LOGIN_DELAY, start)
end)
