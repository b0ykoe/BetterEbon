-- BetterEbon - Messages and notes: what a player who takes others along on runs writes again and again, with one click each, and
-- a list of these players with a note for each and whether they have paid.
--
-- A message goes to a chat channel, to the raid or party, or out as a raid warning. It is a text of the player, and whatever
-- stands in curly brackets in it is a variable: {gold}, {minutes}, or any other word. Its value is kept beside the text and
-- stands in the chat as it was typed; only the types "minutes" and "timer" (KINDS) make "5 minutes" of a 5. A "timer" also starts
-- a countdown for the player once the message is posted (RunTimer.lua), and "runs" knows by itself how many dungeons are left this
-- hour (DungeonLimit.lua), as long as the player has entered no number. A small window asks for the values before, if the player
-- wants that for a message, if one is still missing, or with a right click.
--
-- What is too long for one line of the chat becomes more lines, but only in the group: a channel gets one.
--
-- Nothing is posted without a click, and each click posts one message once. After one in a channel the buttons for it rest for
-- a moment.
--
-- The list of players is made by hand, too: the whole group with one click, a target, or a name. Each has a button that
-- says whether they have paid, and a note. The list is the same for all characters and stays until it is cleared.
--
-- Both are pages of the topic "Messages & Notes", and together a tab of the small window at the side (SideWindow.lua).

local _, BE = ...
local UI = BE.UI
local M = {}
BE.Messages = M

local ipairs, pairs, type, tonumber = ipairs, pairs, type, tonumber
local floor, ceil, max, min, time = math.floor, math.ceil, math.max, math.min, time
local format, lower, upper, match, gsub = string.format, string.lower, string.upper, string.match, string.gsub
local find, sub, byte, concat = string.find, string.sub, string.byte, table.concat

local CHANNELS = 10         -- so many the game has at most
local LONGEST = 250         -- letters of one line, the game takes 255
local MOST_LINES = 8        -- of a message to the group
local PAUSE = 0.4           -- seconds between two of these lines: the server does not like many at once
local AGAIN = 10            -- seconds the buttons for the channel rest after a message there
local ROW, HEAD = 26, 16    -- in the small window: a line, and what stands above a part of it
local IN_LINE = 3           -- buttons beside each other there
local MOST = 8              -- players there, then the list scrolls
local RUNS = 10             -- dungeons in an hour, as long as the server has not said it
local LETTERS = 60          -- of a note
local MOST_VARS = 6         -- variables of a message
local LONG_NAME = 20        -- letters of the name of one
local VAR = "{([^{}\n]+)}"

local function minutes(n) return BE.Count(n, "minute") end

-- How many dungeons are left this hour; nil if there is none.
local function runsLeft()
  local used, most = BE.Limit.Count()
  local left = used and most - used or RUNS
  return left > 0 and left or nil
end

-- The types of a variable: { key, name in the list, short = name on the button, hint = what an empty box says (or a function for
-- it), number = its box takes only numbers and the mouse wheel changes it, write(value) = what the message says, without it the
-- value as it is, own() = the value as long as none is entered, none = why there is none }
local KINDS = {
  { "text", "text: as you type it, like 500g", short = "text", hint = "any text" },
  { "number", "number: as you type it, and the mouse wheel changes it", short = "number", hint = "a number", number = true },
  { "runs", "runs left: what is left of this hour, by itself", short = "runs left", number = true, own = runsLeft,
    hint = function() return (runsLeft() or "none") .. " left this hour" end, none = "You have no dungeon left this hour." },
  { "minutes", "minutes: a 5 becomes \"5 minutes\"", short = "minutes", hint = "how many minutes", number = true,
    write = minutes },
  { "timer", "timer: the same, and it runs on your screen", short = "timer", hint = "how many minutes", number = true,
    write = minutes },
}
local KIND = {}
for _, kind in ipairs(KINDS) do KIND[kind[1]] = kind end

-- The type some names have by themselves, until the player chooses another one. All others are a text.
local USUAL = { runs = "runs", minutes = "timer", timer = "timer" }

-- Where a message goes to: { key, name }.
local PLACES = { { "channel", "the channel" }, { "group", "raid or party" }, { "warning", "raid warning" } }

-- How the message "Route" ended before 1.39.0, and how it ends now.
local OLD_END, NEW_END = "Gruul -> Obsidian Sanctum -> Mag", "Gruul -> Mag -> Obsidian Sanctum"

-- The messages everybody begins with. { name, to, text, ask = its window comes up before it is posted, vars = [name of a variable
-- in small letters] = { value, kind = its type if the player has chosen one } }
local DEFAULTS = {
  { name = "Violet Hold", to = "channel", text = "WTS Violet Hold T30: {runs} runs - {gold}", vars = {} },
  { name = "World Tour", to = "channel", text = "WTS World Tour T30 - {gold}", vars = {} },
  { name = "Free Violet Hold", to = "channel", text = "Violet Hold T30 for free: {runs} runs", vars = {} },
  { name = "Free World Tour", to = "channel", text = "World Tour T30 for free", vars = {} },
  { name = "Route", to = "group", vars = {}, text = "Route: Maly (can skip - careful, it can oneshot you, please use Divine "
    .. "Shield or Last Resort) -> Nax (waiting for contract) -> Kara (waiting for contract) -> MC (waiting for contract) -> "
    .. NEW_END },
  { name = "Entrances", to = "group", vars = {}, text = "Maly = Eye of Eternity, Coldarra in Borean Tundra. Nax = Naxxramas, "
    .. "Dragonblight. OS = Obsidian Sanctum, below Wyrmrest Temple in Dragonblight.\nKara = Karazhan, Deadwind Pass. MC = Molten Core: "
    .. "Blackrock Spire, jump into the lava and take the pathway up.\nGruul = Gruul's Lair, Blade's Edge Mountains. Mag = "
    .. "Magtheridon's Lair, Hellfire Citadel." },
  { name = "Starting", to = "group", text = "Starting in {minutes}", ask = true, vars = { minutes = { value = 5 } } },
  { name = "Waiting", to = "group", text = "Waiting for {members} more", ask = true,
    vars = { members = { value = 1, kind = "number" } } },
  { name = "Lifeburn", to = "group", vars = {}, text = "Please make sure to have Lifeburn. Remove \"Warded Aegis\" and other "
    .. "shields, since they will break Lifeburn." },
}

local page, notesPage, side       -- side: the tab of the small window
local fill                        -- the window that asks for the values of a message
local chosen                      -- the message that is being changed on the page
local queue                       -- the lines still to be sent to the group: { line, ..., warning = as a raid warning }
local freeAt = 0                  -- when the next message may go to the channel
local members, here = {}, {}      -- the group without the player: { name, class }, and [name] = class

local function cfg() return BE.db.messages end

local function paint()
  if page and page:IsVisible() then page:Refresh() end
  if notesPage and notesPage:IsVisible() then notesPage:Refresh() end
  if side and side:IsVisible() then side:Refresh() end
  if fill and fill:IsShown() then fill:Refresh() end
  BE.PaidMark.Refresh()
end

-- ------------------------------------------------------------ channels --

-- { id, name } of the channels the player is in, without the hidden one of UpdateCheck.lua. Those of a zone lose its name,
-- because it changes on the way.
local function channelsNow()
  local list = {}
  for i = 1, CHANNELS do
    local id, name = GetChannelName(i)
    if type(id) == "number" and id > 0 and type(name) == "string" then
      name = match(name, "^(.-) %- ") or name
      if lower(name) ~= BE.Update.NET then list[#list + 1] = { id, name } end
    end
  end
  return list
end

-- The number of the channel that is set and its name; no number if the player is not in it.
local function channelNow()
  for _, channel in ipairs(channelsNow()) do
    if lower(channel[2]) == cfg().channel then return channel[1], channel[2] end
  end
  return nil, cfg().channel
end

local function groupChat(warning)
  if GetNumRaidMembers() > 0 then
    return warning and (IsRaidLeader() or IsRaidOfficer()) and "RAID_WARNING" or "RAID"
  end
  return GetNumPartyMembers() > 0 and "PARTY" or nil
end

M.GroupChat = groupChat      -- for GroupInside.lua

-- ------------------------------------------------------------ messages --

local function nameOf(message) return message.name ~= "" and message.name or "No name" end

-- The variables of a message in their order: { key = the name in small letters, name = as it is written }, and [key] = true.
local function varsOf(message)
  local list, known = {}, {}
  for name in message.text:gmatch(VAR) do
    name = BE.Trim(name)
    local key = lower(name)
    if key ~= "" and #key <= LONG_NAME and not known[key] and #list < MOST_VARS then
      known[key] = true
      list[#list + 1] = { key = key, name = name }
    end
  end
  return list, known
end

local function kindOf(message, key)
  local var = message.vars[key]
  return KIND[var and var.kind or USUAL[key] or "text"]
end

-- What the player has entered, or nil.
local function enteredOf(message, key)
  local var = message.vars[key]
  return var and var.value
end

local function valueOf(message, key)
  local own = kindOf(message, key).own
  return enteredOf(message, key) or own and own()
end

local function setValue(message, key, text)
  local var, value, kind = message.vars[key], text, kindOf(message, key)
  if kind.number then value = tonumber(match(text, "%d+") or "") end
  if value == "" or kind.own and value == kind.own() then value = nil end       -- it goes on by itself
  if var then var.value = value elseif value then message.vars[key] = { value = value } end
end

local function setKind(message, key, kind)
  local value = enteredOf(message, key)
  message.vars[key] = { kind = kind }
  if not KIND[kind].own then setValue(message, key, tostring(value or "")) end
end

-- The first variable of a message whose number the mouse wheel changes, or nil.
local function countedOf(message)
  for _, var in ipairs(varsOf(message)) do
    if kindOf(message, var.key).number then return var.key end
  end
end

-- The first part of a text that is too long for one line, up to a space if there is one: how many letters it has.
local function cutAt(text)
  local at = match(sub(text, 1, LONGEST), "^.*()%s")
  if at then return at end
  at = LONGEST
  while at > 1 and (byte(text, at + 1) or 0) >= 128 and byte(text, at + 1) < 192 do at = at - 1 end     -- not within a letter
  return at
end

-- What a message writes into the chat, line by line, and why a variable has no value, if one has none.
local function linesOf(message)
  local missing
  local _, known = varsOf(message)
  local text = gsub(message.text, VAR, function(name)
    name = BE.Trim(name)
    local key = lower(name)
    if not known[key] then return nil end               -- too long for a name, or one too many: it stays as it is
    local value, kind = valueOf(message, key), kindOf(message, key)
    if value then return kind.write and kind.write(value) or tostring(value) end
    missing = missing or kind.none or format("There is no value for \"%s\" yet.", name)
    return "?"
  end)
  text = gsub(text, "|", "")                             -- the game takes no codes that are not its own
  if message.to == "channel" then text = gsub(text, "\n", " ") end
  local lines = {}
  for line in text:gmatch("[^\n]+") do
    line = BE.Trim(line)
    while #line > LONGEST do
      local at = cutAt(line)
      lines[#lines + 1] = BE.Trim(sub(line, 1, at))
      line = BE.Trim(sub(line, at + 1))
    end
    if line ~= "" then lines[#lines + 1] = line end
  end
  return lines, missing
end

-- Its lines, why it cannot be posted now, and where the player can change that: "page", "fill" = in the window that asks for the
-- values, or nil.
local function look(message)
  local lines, missing = linesOf(message)
  local toChannel = message.to == "channel"
  if #lines == 0 then return lines, "It has no text yet.", "page" end
  if missing then return lines, missing, "fill" end
  if toChannel and #lines > 1 then return lines, "It is too long: a channel gets one line for each click.", "page" end
  if #lines > MOST_LINES then return lines, format("It is too long: %d lines at most.", MOST_LINES), "page" end
  if toChannel then
    local id, name = channelNow()
    if not id then
      return lines, format("You are not in the channel \"%s\". Type /join %s, or choose another one on the page \"Messages & Notes\".",
        name, name)
    end
    if GetTime() < freeAt then return lines, "You have just posted something there. It goes on in a moment." end
  else
    if not groupChat() then return lines, "You are in no group." end
    if queue then return lines, "The last message is still on its way." end
  end
  return lines
end

local function sendNext()
  local line = queue and tremove(queue, 1)
  local chat = line and groupChat(queue.warning)
  if not chat then
    queue = nil
    return paint()
  end
  SendChatMessage(line, chat)
  BE.After("messages.next", PAUSE, sendNext)
end

local function post(message)
  local lines, why = look(message)
  if why then return end
  message.at = time()
  if message.to == "channel" then
    SendChatMessage(lines[1], "CHANNEL", nil, (channelNow()))
    freeAt = GetTime() + AGAIN
    BE.After("messages.again", AGAIN, paint)
  else
    queue = lines
    queue.warning = message.to == "warning"
    sendNext()
  end
  for _, var in ipairs(varsOf(message)) do
    if kindOf(message, var.key)[1] == "timer" then
      BE.RunTimer.Start(nameOf(message), valueOf(message, var.key) * 60)
    end
  end
  paint()
end

-- Those for the channel, or those for the group.
local function messagesOf(toChannel)
  local list = {}
  for _, message in ipairs(cfg().texts) do
    if (message.to == "channel") == toChannel then list[#list + 1] = message end
  end
  return list
end

local function copyOf(one)
  local copy = {}
  for key, value in pairs(one) do copy[key] = type(value) == "table" and copyOf(value) or value end
  return copy
end

-- Adds the messages everybody begins with, as far as there is none of that name. Returns how many; try: only counts them.
local function addDefaults(try)
  local names, count = {}, 0
  for _, message in ipairs(cfg().texts) do names[message.name] = true end
  for _, one in ipairs(DEFAULTS) do
    if not names[one.name] then
      count = count + 1
      if not try then cfg().texts[#cfg().texts + 1] = copyOf(one) end
    end
  end
  return count
end

local function whereOf(message)
  if message.to == "channel" then
    local _, name = channelNow()
    return name
  end
  return message.to == "warning" and "raid warning" or "raid or party"
end

-- What a message says in the chat, and why it cannot be posted now.
local function previewOf(message)
  local lines, why = look(message)
  return format("|cffffd100In the chat (%s):|r%s\n%s", whereOf(message), why and " |cffff9040" .. why .. "|r" or "",
    concat(lines, "\n"))
end

-- ------------------------------------------------- values of a message --

-- The box for the value of a variable, and the choice of its type beside it. row:Set(message, var) says whose they are, without
-- a var they are hidden.
local function newVar(parent)
  local row = {}
  local message, key, kind
  row.box = UI.EditBox(parent, 100, "", function(text)
    if not key then return end
    setValue(message, key, text)
    BE.Once("messages.texts", 0.2, paint)
  end, "")
  UI.Tip(row.box, "Value", "What stands in the message instead of the name in curly brackets.")
  row.kind = UI.Choice(parent, "Type: ", 100, KINDS, function() return key and kindOf(message, key)[1] end, function(value)
    setKind(message, key, value)
    paint()
  end, "A text or a number stands in the chat as you type it, \"minutes\" and \"timer\" make \"5 minutes\" of a 5. A \"timer\" "
    .. "also starts a countdown on your screen once you post the message, and tells you when the time is up. \"runs left\" is by "
    .. "itself what you have left of your dungeons this hour. A number you enter goes first, until you empty the box.")
  function row:Set(newMessage, var)
    UI.Show(self.box, var)
    UI.Show(self.kind, var)
    if not var then return end
    local now = kindOf(newMessage, var.key)
    if message ~= newMessage or key ~= var.key or kind ~= now then
      self.box:ClearFocus()
      key = nil                    -- what is in the box still belongs to the one before
      self.box:SetNumeric(now.number or false)
      self.box:SetMaxLetters(now.number and 7 or 60)
      message, key, kind = newMessage, var.key, now
    end
    self.box:SetLabel("|cffffd100{" .. var.name .. "}|r")
    self.kind:Sync()
    self.box.hint:SetText(type(now.hint) == "function" and now.hint() or now.hint)
    if not self.box:HasFocus() then self.box:SetText(tostring(enteredOf(message, key) or "")) end
  end
  -- Takes over what is in the box right now: the game reports a new text a moment later.
  function row:Take()
    if key and self.box:IsShown() then setValue(message, key, self.box:GetText()) end
  end
  return row
end

local FILL, SAID = 380, 98          -- the width of the window, and the height of what the message will say

local function sendFill()
  local message = fill.message
  for _, row in ipairs(fill.rows) do row:Take() end
  local _, why = look(message)
  if why then return paint() end
  fill:Hide()
  post(message)
end

local function goTo(row)
  row.box:SetFocus()
  row.box:HighlightText()
end

local function buildFill()
  fill = UI.Window("BetterEbonFillOut", "", FILL, 200)
  fill.gear:LeadTo("messages", "Messages & Notes")
  fill.rows, fill.count = {}, 0
  for i = 1, MOST_VARS do
    local row = newVar(fill)
    fill.rows[i] = row
    row.box:SetWidth(210)
    row.box:SetPoint("TOPLEFT", UI.PAD, -UI.TOP - (i - 1) * UI.LINE)
    row.kind:SetWidth(fill.inner - 210 - UI.GAP)
    row.kind:SetPoint("LEFT", row.box, "RIGHT", UI.GAP, 0)
    row.box:SetScript("OnEnterPressed", sendFill)
    row.box:SetScript("OnEscapePressed", function() fill:Hide() end)
    row.box:SetScript("OnTabPressed", function() goTo(fill.rows[i % max(1, fill.count) + 1]) end)
  end
  fill.said = UI.Text(fill, "GameFontHighlightSmall")
  fill.said:SetSize(fill.inner, SAID)
  fill.said:SetJustifyV("TOP")
  local half = (fill.inner - UI.GAP) / 2
  fill.post = UI.Button(fill, "Post", half, sendFill)
  fill.post:SetPoint("BOTTOMLEFT", UI.PAD, UI.FOOT)
  UI.Tip(fill.post, "Post", "Once. The values are kept for the next time.", "Click, or Enter: post it")
  local cancel = UI.Button(fill, "Cancel", half, function() fill:Hide() end)
  cancel:SetPoint("LEFT", fill.post, "RIGHT", UI.GAP, 0)
  UI.Tip(cancel, "Cancel", "Nothing is posted. What you have typed is kept for the next time.", "Click: close this window")
  function fill:Refresh()
    local vars = varsOf(self.message)
    local _, why = look(self.message)
    self.count = #vars
    self.title:SetText(nameOf(self.message))
    for i, row in ipairs(self.rows) do row:Set(self.message, vars[i]) end
    self.said:SetPoint("TOPLEFT", UI.PAD, -UI.TOP - #vars * UI.LINE - 4)
    self.said:SetText(previewOf(self.message))
    self.post:SetActive(not why)
    self:SetHeight(UI.TOP + #vars * UI.LINE + 4 + SAID + UI.GAP + UI.LINE + UI.FOOT)
  end
end

-- Beside the button that was clicked.
local function openFill(message, button)
  if not fill then buildFill() end
  fill.message = message
  fill:ClearAllPoints()
  fill:SetPoint("TOPLEFT", button, "TOPRIGHT", UI.GAP, 0)
  fill:Show()
  fill:Raise()
  fill:Refresh()
  goTo(fill.rows[1])
end

-- ----------------------------------------------------- button to post it --

local function choose(message)
  chosen = message
  paint()
end

-- wheel: whether it changes the number. In a list the wheel is for the list.
local function newPost(parent, width, wheel)
  local button = UI.Button(parent, "", width, function(self, mouse)
    local message = self.message
    if self.fix == "page" then
      chosen = message
      BE.OpenPage("messages")
      paint()
    elseif self.asks or mouse == "RightButton" and #varsOf(message) > 0 then
      openFill(message, self)
    elseif mouse ~= "RightButton" then
      post(message)
    end
  end)
  button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  button.text:ClearAllPoints()
  button.text:SetPoint("LEFT", 4, 0)
  button.text:SetPoint("RIGHT", -4, 0)
  button.text:SetHeight(12)
  function button:tipMore()
    if self.message.at then GameTooltip:AddLine("Last posted: " .. UI.Ago(self.message.at) .. ".", 0.7, 0.7, 0.7) end
    if self.why then GameTooltip:AddLine(self.why, 1, 0.38, 0.38, true) end
  end
  if wheel then
    button.wheel = true
    button:EnableMouseWheel(true)
    button:SetScript("OnMouseWheel", function(self, delta)
      local key = countedOf(self.message)
      if not key then return end
      setValue(self.message, key, tostring(max(1, (valueOf(self.message, key) or 0) + delta)))
      paint()
      if GameTooltip:IsOwned(self) then self:GetScript("OnEnter")(self) end
    end)
  end
  return button
end

local function paintPost(button, message, label)
  local lines, why, fix = look(message)
  local vars = #varsOf(message) > 0
  button.message, button.why, button.fix = message, why, fix
  button.asks = fix == "fill" or message.ask and vars            -- a click opens the window for the values
  button:SetLabel(label)
  button:SetActive(not why or fix)
  UI.Tip(button, nameOf(message), concat(lines, "\n"))
  local hint = fix == "page" and "Click: open its page" or (fix or not why) and (button.asks and "Click: fill it out, then post it"
    or format("Click: post it once (%s)", whereOf(message)) .. (vars and "\nRight click: fill it out first" or "")) or nil
  if button.wheel and countedOf(message) then
    hint = (hint and hint .. "\n" or "") .. "Mouse wheel: change the number"
  end
  button.tipHint = hint
end

-- -------------------------------------------------------------- players --

local function readGroup()
  wipe(members)
  wipe(here)
  local raid = GetNumRaidMembers()
  for i = 1, raid > 0 and raid or GetNumPartyMembers() do
    local unit = (raid > 0 and "raid" or "party") .. i
    local name = UnitName(unit)
    if name and name ~= UNKNOWNOBJECT and not UnitIsUnit(unit, "player") then
      local _, class = UnitClass(unit)
      members[#members + 1] = { name, class }
      here[name] = class or true
    end
  end
end

local function has(name)
  for i, player in ipairs(cfg().players) do
    if player.name == name then return i end
  end
end

local function add(name, class)
  if not has(name) then cfg().players[#cfg().players + 1] = { name = name, class = class } end
end

-- For GroupInside.lua, by the name of somebody in the group: what is kept about them, or nil. The list gets them once there is
-- something to keep.
M.LETTERS = LETTERS

function M.PlayerOf(name)
  local place = has(name)
  return place and cfg().players[place] or nil
end

function M.SetPaid(name, class, on)
  if on then add(name, class) end
  local player = M.PlayerOf(name)
  if player then player.paid = on and time() or nil end
  paint()
end

function M.SetNote(name, class, text)
  text = BE.Trim(text)
  if text ~= "" then add(name, class) end
  local player = M.PlayerOf(name)
  if not player or (player.note or "") == text then return end
  player.note = text ~= "" and text or nil
  BE.Once("messages.notes", 0.3, paint)
end

local function addGroup()
  readGroup()
  for _, member in ipairs(members) do add(member[1], member[2]) end
  paint()
end

local function addTarget()
  if not UnitIsPlayer("target") or UnitIsUnit("target", "player") then
    return UIErrorsFrame:AddMessage("Target another player first.", 1, 0.1, 0.1)
  end
  local _, class = UnitClass("target")
  add(UnitName("target"), class)
  paint()
end

-- One name or more, with a space or a comma between them.
local function addNames(text)
  for name in text:gmatch("[^%s,;|]+") do add(upper(sub(name, 1, 1)) .. lower(sub(name, 2))) end
  paint()
end

-- "3 of 10 have paid", and how many of them are not in the group.
local function countPlayers()
  local players, paid, away = cfg().players, 0, 0
  for _, player in ipairs(players) do
    if player.paid then paid = paid + 1 end
    if not here[player.name] then away = away + 1 end
  end
  return format("%d of %d have paid", paid, #players), away
end

StaticPopupDialogs["BETTEREBON_MESSAGES_CLEAR"] = {
  text = "Take everybody off your list of players?\n\nWho has paid and your notes are gone then.",
  button1 = YES, button2 = NO,
  OnAccept = function()
    wipe(cfg().players)
    paint()
  end,
  timeout = 0, whileDead = 1, hideOnEscape = 1,
}

StaticPopupDialogs["BETTEREBON_MESSAGES_DELETE"] = {
  text = "Delete the message \"%s\"?",
  button1 = YES, button2 = NO,
  OnAccept = function(_, message)
    for i, one in ipairs(cfg().texts) do
      if one == message then
        tremove(cfg().texts, i)
        break
      end
    end
    if fill and fill.message == message then fill:Hide() end
    paint()
  end,
  timeout = 0, whileDead = 1, hideOnEscape = 1,
}

local function showPlayer(row)
  local player = row.item
  if not player then return end
  GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
  GameTooltip:SetText(player.name, 1, 0.82, 0)
  GameTooltip:AddLine(here[player.name] and "In your group." or "Not in your group.", 1, 1, 1)
  GameTooltip:AddLine(player.paid and "Marked as paid: " .. UI.Ago(player.paid) .. "." or "Has not paid yet.", 1, 1, 1)
  if player.note then GameTooltip:AddLine(player.note, 1, 1, 1, true) end
  UI.Hint("Click: whisper")
  GameTooltip:Show()
end

-- name: the room for the names.
local function newPlayers(parent, name)
  local list = UI.List(parent, ROW, function(row)
    row.paid = UI.Button(row, "", 64, function()
      row.item.paid = not row.item.paid and time() or nil
      paint()
    end)
    row.paid:SetPoint("LEFT", 2, 0)
    row.name = UI.Text(row, "GameFontHighlightSmall")
    row.name:SetPoint("LEFT", row.paid, "RIGHT", 8, 0)
    row.name:SetSize(name, 12)
    local cross = UI.Close(row, 18, function()
      local place = has(row.item.name)
      if place then tremove(cfg().players, place) end
      paint()
    end)
    cross:SetPoint("RIGHT", -2, 0)
    UI.Tip(cross, "Off the list", "Takes this player off the list, with the note.", "Click: take them off")
    local box
    box = UI.EditBox(row, 100, "Note, e.g. only Naxx", function(text)
      if not box.player then return end
      text = BE.Trim(text)
      box.player.note = text ~= "" and text or nil
      if box:HasFocus() then BE.Once("messages.notes", 0.3, paint) end           -- the same note in the other list
    end)
    box:SetPoint("LEFT", row.name, "RIGHT", UI.GAP, 0)
    box:SetPoint("RIGHT", cross, "LEFT", -UI.GAP, 0)
    box:SetMaxLetters(LETTERS)
    box:SetScript("OnEscapePressed", box.ClearFocus)                          -- it must not empty the note
    UI.Tip(box, "Your note", "Whatever you want to remember about this player, for example that they only come to one raid of the tour.")
    row.box = box
    row:SetScript("OnEnter", showPlayer)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    row:SetScript("OnClick", function(self) ChatFrame_SendTell(self.item.name) end)
  end, function(row, player)
    row.paid:SetLabel(player.paid and "|cff40ff40Paid|r" or "|cffff6060Not paid|r")
    UI.Tip(row.paid, player.paid and "Paid" or "Not paid", nil, player.paid and "Click: not paid" or "Click: paid")
    local class = here[player.name]
    if type(class) == "string" then player.class = class end                   -- of a name that was typed in
    row.name:SetText(class and UI.ClassName(player.name, player.class) or "|cff909090" .. player.name .. "|r")
    if row.box.player ~= player then
      row.box:ClearFocus()
      row.box.player = player
    end
    if not row.box:HasFocus() then row.box:SetText(player.note or "") end
  end)
  function list:Fill()
    self:SetData(cfg().players, true, "Nobody is on the list. \"Add group\" puts everybody on it who is in your group.")
  end
  return list
end

-- The three buttons for the list, in both places.
local function newPlayerButtons(parent, width)
  local group = UI.Button(parent, "Add group", width, addGroup)
  function group:Paint()
    self:SetActive(#members > 0)
    UI.Tip(self, "Add group", #members > 0 and "Everybody in your raid or party who is not on the list yet." or "You are in no "
      .. "group.")
    self.tipHint = #members > 0 and "Click: add them" or nil
  end
  local target = UI.Button(parent, "Add target", width, addTarget)
  UI.Tip(target, "Add target", "The player you have targeted.", "Click: add them")
  local clear = UI.Button(parent, "Clear list", width, function() StaticPopup_Show("BETTEREBON_MESSAGES_CLEAR") end)
  UI.Tip(clear, "Clear list", "For the next run: takes everybody off the list.", "Click: clear it, it asks before")
  function clear:Paint() self:SetActive(#cfg().players > 0) end
  return group, target, clear
end

-- --------------------------------------------------------------- pages --

local ROWS, LINE = 8, 22           -- of the list of messages
local BOX = 78                     -- the height of the text

function M.BuildPage(parent, top)
  page = UI.Page(parent, top, 4)
  local channels = {}
  page:Put(UI.Choice(page, "Channel: ", 0, channels, function() return cfg().channel end, function(value)
    cfg().channel = value
    paint()
  end, "Where your ads go. It lists the channels you are in. /channels opens the server's window to join the world channels."))
  local new = page:Put(UI.Button(page, "New message", 0, function()
    local texts = cfg().texts
    texts[#texts + 1] = { name = "New message", to = "group", text = "", vars = {} }
    choose(texts[#texts])
    page.text:Focus()
  end))
  UI.Tip(new, "New message", "An empty one. Write it below the list.", "Click: add it")
  local defaults = page:Put(UI.Button(page, "Default messages", 0, function()
    addDefaults()
    paint()
  end))
  page:Put(BE.Ways.SideButton(page, "messages"))

  local list = page:Put(UI.List(page, LINE, function(row)
    row.mark = row:CreateTexture(nil, "BORDER")
    row.mark:SetAllPoints()
    row.mark:SetTexture(UI.ACCENT[1], UI.ACCENT[2], UI.ACCENT[3], 0.25)
    row.post = newPost(row, 60)
    row.post:SetHeight(LINE - 2)
    row.post:SetPoint("LEFT", 2, 0)
    row.name = UI.Text(row, "GameFontHighlightSmall")
    row.name:SetPoint("LEFT", row.post, "RIGHT", 10, 0)
    row.name:SetSize(130, 12)
    row.where = UI.Text(row, "GameFontDisableSmall")
    row.where:SetPoint("LEFT", row.name, "RIGHT", 6, 0)
    row.where:SetSize(80, 12)
    row.line = UI.Text(row, "GameFontHighlightSmall")
    row.line:SetPoint("LEFT", row.where, "RIGHT", 6, 0)
    row.line:SetPoint("RIGHT", -6, 0)
    row.line:SetHeight(12)
    row:SetScript("OnClick", function(self) choose(self.item) end)
    row:SetScript("OnEnter", function(self)
      if not self.item then return end
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:SetText(nameOf(self.item), 1, 0.82, 0)
      UI.Hint("Click: change it below")
      GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
  end, function(row, message)
    paintPost(row.post, message, message.ask and #varsOf(message) > 0 and "Post ..." or "Post")
    row.name:SetText(nameOf(message))
    row.where:SetText(whereOf(message))
    row.line:SetText(concat((linesOf(message)), "  "))
    UI.Show(row.mark, message == chosen)
  end), 4)
  local height = ROWS * LINE + 4
  list:SetHeight(height)
  page:Break(height - UI.LINE)

  page:Heading("The message")
  local parts, vars = {}, {}       -- all that belongs to the one that is chosen, and the lines for its variables
  local function part(widget, span)
    parts[#parts + 1] = widget
    return page:Put(widget, span)
  end
  local function changed() BE.Once("messages.texts", 0.2, paint) end
  local name = part(UI.EditBox(page, 0, "", function(text)
    if not chosen then return end
    chosen.name = BE.Trim(text)
    changed()
  end, "Name:"))
  name:SetMaxLetters(20)
  UI.Tip(name, "Name", "What stands on its button in the side window.")
  local to = part(UI.Choice(page, "Goes to: ", 0, PLACES, function() return chosen and chosen.to end, function(value)
    if chosen then chosen.to = value end
    paint()
  end, "The channel you have set above, your raid or party, or a raid warning. Without the right for one, a warning goes to the "
    .. "raid chat."))
  part(UI.Check(page, "Fill out before posting", function() return chosen and chosen.ask end, function(on)
    if chosen then chosen.ask = on or nil end
    paint()
  end, "A small window asks for the values of its variables each time you post it. A right click on its button opens that window "
    .. "in any case, and so does a click as long as a value is missing."))
  local delete = part(UI.Button(page, "Delete message", 0, function()
    if chosen then StaticPopup_Show("BETTEREBON_MESSAGES_DELETE", nameOf(chosen), nil, chosen) end
  end))
  UI.Tip(delete, "Delete message", "\"Default messages\" brings back those that were there from the start.", "Click: delete it, it asks "
    .. "before")
  page.text = part(UI.TextBox(page, 0, BOX, "What to post, for example: Starting in {minutes}", function(text)
    if not chosen then return end
    chosen.text = text
    changed()
  end), 4)
  page:Break(BOX - UI.LINE + UI.GAP)
  page:Status(2):SetText("|cff909090Anything in curly brackets is a variable, like {gold}, {minutes} or {next raid}: write it into "
    .. "the text, and it has a box here. What you enter there stands in the chat. The type \"timer\" also tells you when the time is "
    .. "up. In raid and party a new line above is a new line in the chat.|r")
  local top = page.y
  for i = 1, MOST_VARS do                       -- two in each line
    vars[i] = newVar(page)
    page:Put(vars[i].box)
    page:Put(vars[i].kind)
  end
  local preview = page:Status(8)

  function page:Refresh()
    readGroup()
    local id, now = channelNow()
    wipe(channels)
    if not id then channels[1] = { cfg().channel, now .. " (not joined)" } end
    for _, channel in ipairs(channelsNow()) do channels[#channels + 1] = { lower(channel[2]), channel[2] } end
    local missing = addDefaults(true)
    defaults:SetActive(missing > 0)
    UI.Tip(defaults, "Default messages", missing > 0 and format("Brings back %s you have deleted or given another name. The "
      .. "others stay as they are.", BE.Count(missing, "message")) or "They are all there.")
    defaults.tipHint = missing > 0 and "Click: bring them back" or nil

    local data, there = messagesOf(true), false
    for _, message in ipairs(messagesOf(false)) do data[#data + 1] = message end
    for _, message in ipairs(data) do there = there or message == chosen end
    if not there then chosen = data[1] end
    list:SetData(data, true, "There is no message. \"New message\" adds one.")

    for _, widget in ipairs(parts) do UI.Show(widget, chosen) end
    local used = chosen and varsOf(chosen) or {}
    for i, row in ipairs(vars) do row:Set(chosen, used[i]) end
    self:Sync()
    if not chosen then return preview:SetText("") end
    local y = top - ceil(#used / 2) * UI.LINE - 2          -- right below the variables there are
    preview:SetPoint("TOPLEFT", 0, y)
    preview:SetPoint("TOPRIGHT", 0, y)
    if self.shown ~= chosen then
      name:ClearFocus()
      self.shown = chosen
    end
    if not name:HasFocus() then name:SetText(chosen.name) end
    if self.text:GetText() ~= chosen.text then self.text:SetText(chosen.text) end
    preview:SetText(previewOf(chosen))
  end
  return page
end

function M.BuildNotes(parent, top)
  notesPage = UI.Page(parent, top, 4)
  local field = notesPage:Put(UI.EditBox(notesPage, 0, "Add a name, then Enter", function() end))
  field:SetMaxLetters(100)
  field:SetScript("OnEnterPressed", function(self)
    addNames(self:GetText())
    self:SetText("")
  end)
  UI.Tip(field, "Add a name", "Somebody who is not in your group yet. More than one with a space or a comma between them.")
  local group, target, clear = newPlayerButtons(notesPage, 0)
  notesPage:Put(group)
  notesPage:Put(target)
  notesPage:Put(clear)
  local status = notesPage:Status()
  local list = notesPage:Fill(newPlayers(notesPage, 170))
  function notesPage:Refresh()
    readGroup()
    self:Sync()
    group:Paint()
    clear:Paint()
    local text, away = countPlayers()
    status:SetText(text .. "." .. (away > 0 and format(" Gray: not in your group, %d of them.", away) or "")
      .. " The list is the same for all of your characters.")
    list:Fill()
  end
  return notesPage
end

-- --------------------------------------------------------- side window --

local function buildSide(window, top, bottom)
  side = CreateFrame("Frame", nil, window)
  side:SetAllPoints()
  side:Hide()
  local width = floor((window.inner - (IN_LINE - 1) * UI.GAP) / IN_LINE)
  local heads, buttons = {}, {}
  for i = 1, 3 do
    heads[i] = UI.Text(side, "GameFontNormalSmall")
    heads[i]:SetSize(window.inner, 12)
  end
  local group, target, clear = newPlayerButtons(side, width)
  group:SetPoint("BOTTOMLEFT", UI.PAD, UI.FOOT)
  target:SetPoint("LEFT", group, "RIGHT", UI.GAP, 0)
  clear:SetPoint("LEFT", target, "RIGHT", UI.GAP, 0)
  local list = newPlayers(side, 90)
  list:SetPoint("BOTTOMRIGHT", -UI.PAD, bottom)

  function side:Refresh()
    readGroup()
    local y, used = top, 0
    for i = 1, 2 do
      local messages = messagesOf(i == 1)
      UI.Show(heads[i], #messages > 0)
      if #messages > 0 then
        heads[i]:SetPoint("TOPLEFT", UI.PAD, -y)
        heads[i]:SetText(i == 1 and "Post in the channel " .. whereOf(messages[1]) or "Post in raid or party")
        y = y + HEAD
        for n, message in ipairs(messages) do
          used = used + 1
          local button = buttons[used] or newPost(side, width, true)
          buttons[used] = button
          button:SetPoint("TOPLEFT", UI.PAD + (n - 1) % IN_LINE * (width + UI.GAP), -y - floor((n - 1) / IN_LINE) * ROW)
          local key = countedOf(message)
          local number = key and valueOf(message, key)
          paintPost(button, message, nameOf(message) .. (number and " |cffffd100" .. number .. "|r" or ""))
          button:Show()
        end
        y = y + ceil(#messages / IN_LINE) * ROW + 2
      end
    end
    for i = used + 1, #buttons do buttons[i]:Hide() end
    heads[3]:SetPoint("TOPLEFT", UI.PAD, -y)
    heads[3]:SetText("Players: " .. countPlayers())
    y = y + HEAD
    list:SetPoint("TOPLEFT", UI.PAD, -y)
    BE.Side.Fit("messages", y - top + max(2, min(MOST, #cfg().players)) * ROW + 4, y - top + 2 * ROW + 4)
    group:Paint()
    clear:Paint()
    list:Fill()
  end
  side:SetScript("OnShow", side.Refresh)
  return side
end

BE.Side.Add({ key = "messages", name = "Messages", title = "Messages and notes", icon = "Interface\\Icons\\INV_Misc_Note_01",
  page = { "messages", "Messages & Notes" }, build = buildSide })

-- --------------------------------------------------------------- start --

-- The first builds of 1.27.0 called all of this "sales", had types that wrote the unit themselves ("10 runs", "500g", "1 more
-- member"), and did not know how many runs are left. What was saved then is taken over once.
local UNIT = { runs = " runs", members = " more" }

local function modernize(message)
  message.vars = message.vars or {}
  for key, var in pairs(message.vars) do
    local old = var.kind or type(var.value) == "number" and key
    if old == "gold" then
      var.kind, var.value = "text", var.value and var.value .. "g"
    elseif UNIT[old] then
      message.text = gsub(message.text, VAR, function(name)
        if lower(BE.Trim(name)) == key then return "{" .. name .. "}" .. UNIT[old] end
      end)
      var.kind = "number"
    end
    if old == "runs" or key == "runs" and old == "number" then var.kind, var.value = "runs", nil end
  end
end

BE.OnReady(function()
  local old = BE.db.sales
  if old then
    BE.db.messages = { channel = old.channel, players = old.buyers, texts = old.texts or {}, heads = true }
    BE.db.sales = nil
    for _, message in ipairs(cfg().texts) do modernize(message) end
    addDefaults()
  elseif type(cfg().texts) ~= "table" then
    cfg().texts = {}
    addDefaults()
  end
  if not cfg().routed then                     -- once, and only that end: what the player has written before it stays
    cfg().routed = true
    for _, message in ipairs(cfg().texts) do
      local text = BE.Trim(message.text)
      if sub(text, -#OLD_END) == OLD_END then message.text = sub(text, 1, -#OLD_END - 1) .. NEW_END end
    end
  end
  -- The runs that are left change with an answer of the server, and when a dungeon is an hour ago.
  local function count()
    paint()
    local rest = BE.Limit.Next()
    if rest then BE.After("messages.slot", rest + 0.5, count) end
  end
  BE.OnServer("SEND_DUNGEON_INFO", function() BE.Once("messages.count", 0.3, count) end)
  local function soon() BE.Once("messages.group", 0.3, paint) end
  BE.On("PARTY_MEMBERS_CHANGED", soon)
  BE.On("RAID_ROSTER_UPDATE", soon)
  BE.On("CHANNEL_UI_UPDATE", soon)             -- joined or left a channel
end)
