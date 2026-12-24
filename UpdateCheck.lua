-- BetterEbon - tells when a newer version is out.
--
-- An addon cannot read the web, so the news travels between players who have BetterEbon: each one
-- says its version once to the guild after the login and once to a group it joins. Whoever has a
-- newer one answers, everybody else stays silent. Nothing but the version number is sent.
--
-- A version with a suffix ("1.8.0-dev") is a build that is not released: it says and shows nothing.

local _, BE = ...
local UI = BE.UI
local N = {}
BE.Update = N

local tonumber = tonumber
local match, format = string.match, string.format
local time, GetTime, random = time, GetTime, math.random

local PREFIX = "BetterEbon"
local PAGE = "https://github.com/b0ykoe/BetterEbon/releases/latest"
local CHANNELS = { GUILD = true, PARTY = true, RAID = true }
local LOGIN_DELAY = 12         -- seconds; the guild is not known right at the login
local GROUP_DELAY = 4
local ANSWER_GAP = 60          -- between two messages of ours on the same channel
local KEPT = 14 * 86400        -- a newer version nobody mentioned for that long is forgotten

local cfg                      -- { enabled, version, at }: the newest version heard of, and when
local mine                     -- our version as a number, nil for an unreleased build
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

local function tell()
  local version = N.Newer()
  if not version or version == told then return end
  told = version
  BE.Print(format("Version |cffffd100%s|r is out, you have %s. |cffffd100/be update|r shows the download link.",
    version, BE.version))
  UI.PaintVersions()
end

-- ------------------------------------------------------------ messages --

local function groupChannel()
  local _, kind = IsInInstance()
  if kind == "pvp" or kind == "arena" then return nil end     -- strangers, and a channel of its own
  return GetNumRaidMembers() > 0 and "RAID" or GetNumPartyMembers() > 0 and "PARTY" or nil
end

local function say(channel)
  if not mine or not cfg.enabled or not channel then return end
  if channel == "GUILD" then
    if not IsInGuild() then return end
  elseif channel ~= groupChannel() then
    return
  end
  lastSaid[channel] = GetTime()
  SendAddonMessage(PREFIX, BE.version, channel)
end

local function onMessage(prefix, version, channel)
  if prefix ~= PREFIX or not mine or not cfg.enabled or not CHANNELS[channel] then return end
  local theirs = parse(version)
  if not theirs then return end
  local answer = "update.answer." .. channel
  if theirs < mine then
    -- a random moment, so that one of the newer versions answers and the others see it
    local wait = 1 + random() * 5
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

local function onGroup()
  local now = groupChannel()
  if now == group then return end
  group = now
  if now then BE.After("update.group", GROUP_DELAY, function() say(groupChannel()) end) end
end

-- ---------------------------------------------------------------- link --

local window

-- The client cannot open a browser: a box to copy the address from.
function N.ShowLink()
  if not window then
    window = UI.Window("BetterEbonUpdateWindow", "BetterEbon update", 400, 116)
    window.text = UI.Text(window, "GameFontHighlight")
    window.text:SetPoint("TOPLEFT", 14, -40)
    local box
    box = UI.EditBox(window, 372, "", function(text)
      if text ~= PAGE then
        box:SetText(PAGE)
        box:HighlightText()
      end
    end)
    box:SetPoint("TOPLEFT", 14, -62)
    box:SetScript("OnEscapePressed", function() window:Hide() end)
    box:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
    window.box = box
    UI.Version(window)
  end
  local version = N.Newer()
  window.text:SetText((version and format("Version %s is out. ", version) or "") .. "Ctrl+C copies the download link:")
  window:Show()
  window.box:SetText(PAGE)
  window.box:SetFocus()
  window.box:HighlightText()
end

BE.OnReady(function()
  cfg, mine = BE.db.update, parse(BE.version)
  if not mine then return end
  BE.On("CHAT_MSG_ADDON", onMessage)
  BE.After("update.login", LOGIN_DELAY, function()
    tell()
    group = groupChannel()
    say("GUILD")
    say(group)
    BE.On("PARTY_MEMBERS_CHANGED", onGroup)
    BE.On("RAID_ROSTER_UPDATE", onGroup)
  end)
end)
