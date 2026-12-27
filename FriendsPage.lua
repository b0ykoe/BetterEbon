-- BetterEbon - Friends: the page with the list, its menu and its questions. The list itself and
-- everything that is sent is in Friends.lua.

local _, BE = ...
local UI, F = BE.UI, BE.Friends
local G = {}
BE.FriendsPage = G

local ipairs, pairs = ipairs, pairs
local lower, format, concat, sort = string.lower, string.format, table.concat, table.sort
local time = time

local CLASS_ICONS = "Interface\\Glues\\CharacterCreate\\UI-CharacterCreate-Classes"
local NO_CLASS = "Interface\\Icons\\INV_Misc_QuestionMark"
local MAX_SHOWN = 20          -- characters in a tooltip

local page, menu
local showMine = false        -- our own characters are listed

-- ---------------------------------------------------------------- text --

local function ago(at)
  local seconds = time() - at
  if seconds < 60 then return "just now" end
  if seconds < 3600 then return format("%d min ago", seconds / 60) end
  if seconds < 86400 then return format("%d h ago", seconds / 3600) end
  local days = math.floor(seconds / 86400)
  return days == 1 and "yesterday" or days .. " days ago"
end

local function colored(name, class)
  local color = class and RAID_CLASS_COLORS[class]
  if not color then return name end
  return format("|cff%02x%02x%02x%s|r", color.r * 255, color.g * 255, color.b * 255, name)
end

-- "level 40 Mage", or as much of it as is known
local function what(char)
  local class = char.class and LOCALIZED_CLASS_NAMES_MALE[char.class]
  if char.level and class then return format("level %d %s", char.level, class) end
  return class or char.level and "level " .. char.level or nil
end

local function whisper(person)
  local state = F.Online(person)
  if state then ChatFrame_SendTell(state.name) end
end

local function invite(person)
  local state = F.Online(person)
  if state then InviteUnit(state.name) end
end

-- ----------------------------------------------------------- questions --

StaticPopupDialogs["BETTEREBON_FRIEND_REMOVE"] = {
  text = "Remove %s from your friends?%s",
  button1 = YES, button2 = NO,
  OnAccept = function(_, person) F.Remove(person) end,
  timeout = 0, whileDead = 1, hideOnEscape = 1,
}

StaticPopupDialogs["BETTEREBON_FRIEND_UNLINK"] = {
  text = "End the link with %s?\n\nYou both stay in each other's list, but no longer hear about other characters. It stays that way until you click \"Link\" or accept a request.",
  button1 = YES, button2 = NO,
  OnAccept = function(_, person) F.Unlink(person) end,
  timeout = 0, whileDead = 1, hideOnEscape = 1,
}

-- A question with a line to type in. save(person, text)
local function typeDialog(name, text, letters, save)
  StaticPopupDialogs[name] = {
    text = text,
    button1 = ACCEPT, button2 = CANCEL,
    hasEditBox = 1, hasWideEditBox = 1, maxLetters = letters,
    OnAccept = function(self, person) save(person, self.wideEditBox:GetText()) end,
    EditBoxOnEnterPressed = function(self, person)
      save(person, self:GetText())
      self:GetParent():Hide()
    end,
    EditBoxOnEscapePressed = function(self) self:GetParent():Hide() end,
    timeout = 0, whileDead = 1, hideOnEscape = 1,
  }
end

typeDialog("BETTEREBON_FRIEND_NOTE", "Your note about %s:", 60, F.SetNote)
typeDialog("BETTEREBON_FRIEND_CHARS", "The characters of %s, with a comma between them:", 240, F.SetChars)

local function askText(name, person, text)
  local dialog = StaticPopup_Show(name, F.NameOf(person), nil, person)
  if not dialog then return end
  dialog.wideEditBox:SetText(text)
  dialog.wideEditBox:SetFocus()
  dialog.wideEditBox:HighlightText()
end

-- ------------------------------------------------------------ requests --

local REQUEST = "BETTEREBON_FRIEND_REQUEST"

-- The window for a request, once for each and one at a time. Escape is no answer: the request stays on the page.
local function askNext()
  if F.IsHidden() or StaticPopup_Visible(REQUEST) then return end
  for name, ask in pairs(F.Asks()) do
    if not ask.shown then
      local text = what(ask)
      local who = colored(name, ask.class) .. (text and ", " .. text .. "," or "")
      ask.shown = StaticPopup_Show(REQUEST, who, nil, name) and true       -- no window is free: later
      return
    end
  end
end
F.onAsk = askNext

StaticPopupDialogs[REQUEST] = {
  text = "%s has added you as a friend.\n\nAccept: you are in each other's list and see each other on every character, except hidden ones.",
  button1 = ACCEPT, button2 = DECLINE,
  OnAccept = function(_, name) F.Accept(name) end,
  OnCancel = function(_, name, reason)
    if reason == "clicked" then F.Decline(name) end
  end,
  OnHide = function() BE.After("friends.request", 0.5, askNext) end,
  sound = "igPlayerInvite",
  timeout = 0, whileDead = 1, hideOnEscape = 1, noCancelOnEscape = 1,
}

-- ---------------------------------------------------------------- menu --

local function openMenu(person)
  if not menu then
    menu = UI.Menu("BetterEbonFriendMenu", "", 180)
    menu.buttons = {}
  end
  menu:Hide()
  local count = 0
  local function add(label, run)
    count = count + 1
    local button = menu.buttons[count]
    if not button then
      button = menu:Put(UI.Button(menu, "", 0, function(self)
        menu:Hide()
        self.run()
      end))
      menu.buttons[count] = button
    end
    button.run = run
    button:SetLabel(label)
    button:Show()
  end

  if F.Online(person) then
    add("Whisper", function() whisper(person) end)
    add("Invite", function() invite(person) end)
  else
    add("Look again", function() F.Look(person) end)
  end
  if person.state == "linked" then
    add("End the link ...", function() StaticPopup_Show("BETTEREBON_FRIEND_UNLINK", F.NameOf(person), nil, person) end)
  elseif person.state == "asked" then
    add("Take the request back", function() F.Unlink(person) end)
  else
    add("Link friends lists", function() F.Ask(person) end)
    if not person.apart then add("Do not link", function() F.Unlink(person) end) end
  end
  add("Note ...", function() askText("BETTEREBON_FRIEND_NOTE", person, person.note or "") end)
  if person.state ~= "linked" then         -- a linked friend says it
    add("Characters ...", function() askText("BETTEREBON_FRIEND_CHARS", person, concat(F.CharsOf(person), ", ")) end)
  end
  add("Remove ...", function()
    StaticPopup_Show("BETTEREBON_FRIEND_REMOVE", F.NameOf(person), person.key and "\n\nThis also ends your link." or "", person)
  end)
  for i = count + 1, #menu.buttons do menu.buttons[i]:Hide() end

  menu.title:SetText(F.NameOf(person))
  menu:SetHeight(33 + count * 25)
  local x, y = GetCursorPosition()
  local scale = UIParent:GetEffectiveScale()
  menu:ClearAllPoints()
  menu:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x / scale - 12, y / scale + 6)
  menu:Show()
end

-- ---------------------------------------------------------------- rows --

local function matches(person, terms)
  if #terms == 0 then return true end
  local text = { person.name, person.note or "" }
  for name in pairs(person.chars) do text[#text + 1] = name end
  return BE.HasAll(lower(concat(text, " ")), terms)
end

local function lastSeen(person)
  local name = F.CharsOf(person)[1]
  return name, name and person.chars[name].seen or 0
end

local function byName(a, b) return a.name < b.name end

-- Our own name, and below it our characters. Returns the rows and how many characters are hidden.
local function collectMine()
  local own, hidden = {}, 0
  for name, char in pairs(F.Mine()) do
    own[#own + 1] = { kind = "own", name = name, char = char }
    if char.hidden then hidden = hidden + 1 end
  end
  sort(own, byName)
  return own, hidden
end

-- The kind of a row says what it shows and what its buttons do, see KINDS below.
local function collect(terms)
  local rows, on, off, asks = {}, {}, {}, {}
  if #terms == 0 then
    local own, hidden = collectMine()
    rows[1] = { header = "You" }
    rows[2] = { kind = "me", count = #own, hidden = hidden }
    if showMine then
      for _, item in ipairs(own) do rows[#rows + 1] = item end
    end
  end
  for name, ask in pairs(F.Asks()) do asks[#asks + 1] = { kind = "ask", ask = ask, name = name } end
  sort(asks, byName)
  for _, person in ipairs(F.People()) do
    if matches(person, terms) then
      local list = F.Online(person) and on or off
      local _, seen = lastSeen(person)
      list[#list + 1] = { kind = "friend", person = person, name = F.NameOf(person), seen = seen }
    end
  end
  sort(on, byName)
  sort(off, function(a, b)
    if a.seen ~= b.seen then return a.seen > b.seen end
    return a.name < b.name
  end)
  local function put(header, list)
    if #list == 0 then return end
    rows[#rows + 1] = { header = format("%s (%d)", header, #list) }
    for _, item in ipairs(list) do rows[#rows + 1] = item end
  end
  put("Requests", asks)
  put("Online", on)
  put("Offline", off)
  return rows, #on
end

-- The line below the name.
local function describe(person)
  local state = F.Online(person)
  if state then
    local parts = {}
    if state.name ~= F.NameOf(person) then parts[1] = "as " .. state.name end
    parts[#parts + 1] = what(person.chars[state.name] or {})
    parts[#parts + 1] = state.zone
    if person.heard then parts[#parts + 1] = "has not accepted your link yet" end
    return #parts > 0 and concat(parts, ", ") or "online"
  end
  if F.IsBarred(person) then return "can not be reached from this character, most likely of the other faction" end
  local name, seen = lastSeen(person)
  if seen == 0 then return "not seen yet" end
  return format("last seen %s%s", ago(seen), name ~= F.NameOf(person) and " as " .. name or "")
end

local function toggleMine()
  showMine = not showMine
  page:Refresh()
end

local KINDS = {
  friend = {
    left = "Whisper", onLeft = function(item) whisper(item.person) end,
    right = "Invite", onRight = function(item) invite(item.person) end,
  },
  ask = {
    left = "Accept", onLeft = function(item) F.Accept(item.name) end,
    right = "Decline", onRight = function(item) F.Decline(item.name) end,
  },
  me = {
    right = "Characters", onRight = toggleMine,
  },
  own = {
    onRight = function(item) F.SetHidden(item.name, not item.char.hidden) end,
  },
}

local function showTip(self)
  local item = self.item
  if not item or item.header then return end
  GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
  if item.kind == "me" then
    GameTooltip:SetText("What linked friends see of you", 1, 0.82, 0)
    GameTooltip:AddLine("Your characters with level, class and zone. Every character is in that list by itself once you have logged in with it. Nobody else is told any of it.", 1, 1, 1, true)
    UI.Hint("Click: show or hide your characters")
    return GameTooltip:Show()
  elseif item.kind == "own" then
    GameTooltip:SetText(item.name, 1, 0.82, 0)
    GameTooltip:AddLine(item.char.hidden and "Hidden: linked friends are not told about this character, not that it is online and not that it is yours."
      or "Shared: linked friends see this character and when it is online.", 1, 1, 1, true)
    if item.name ~= UnitName("player") then
      UI.Hint("Shift right click: take it off this list, if you have deleted it")
    end
    return GameTooltip:Show()
  elseif item.ask then
    GameTooltip:SetText(item.name, 1, 0.82, 0)
    GameTooltip:AddLine("Accept: you see each other on every character, with level, class and zone, and are told when the other one comes online. Either of you can end it at any time.", 1, 1, 1, true)
    GameTooltip:AddLine("Decline: they learn nothing about you, and this character can not ask again.", 1, 1, 1, true)
    return GameTooltip:Show()
  end
  local person, state = item.person, F.Online(item.person)
  GameTooltip:SetText(F.NameOf(person), 1, 0.82, 0)
  if person.note then GameTooltip:AddLine(person.note, 1, 1, 1, true) end
  local names = F.CharsOf(person)
  for i, name in ipairs(names) do
    if i > MAX_SHOWN then
      GameTooltip:AddLine(format("and %d more", #names - MAX_SHOWN), 0.7, 0.7, 0.7)
      break
    end
    local char = person.chars[name]
    local text = what(char)
    GameTooltip:AddDoubleLine(colored(name, char.class) .. (text and "  " .. text or ""),
      state and state.name == name and "|cff40ff40online|r" or char.seen and ago(char.seen) or "", 0.7, 0.7, 0.7, 0.7, 0.7, 0.7)
  end
  GameTooltip:AddLine(" ")
  if person.state == "linked" then
    GameTooltip:AddLine("Linked: you see each other on every character.", 0.25, 1, 0.25, true)
  elseif person.state == "asked" then
    GameTooltip:AddLine(person.heard and "Your request for a link has arrived. Your friend has to answer it: /be friends, then \"Accept\"."
      or "You have asked for a link, but no answer has come back. Your friend needs BetterEbon and has to add this "
        .. "character of yours, or click \"Accept\". \"Look again\" at the top asks once more.", 1, 0.82, 0, true)
  else
    GameTooltip:AddLine("Not linked: only the characters you know are looked for. Right click to add others.", 0.7, 0.7, 0.7, true)
    GameTooltip:AddLine(person.apart and "You do not want a link, so it does not come by itself. Right click to link after all."
      or "You are linked automatically as soon as your friend has BetterEbon and this character of yours in the list.",
      0.7, 0.7, 0.7, true)
  end
  UI.Hint(state and "Click: whisper" or "Click: look again")
  if state then UI.Hint("Shift click: invite") end
  UI.Hint("Right click: more")
  GameTooltip:Show()
end

local function createRow(row)
  row.icon = row:CreateTexture(nil, "ARTWORK")
  row.icon:SetSize(28, 28)
  row.icon:SetPoint("LEFT", 4, 0)
  row.right = UI.Button(row, "", 70, function() KINDS[row.item.kind].onRight(row.item) end)
  row.right:SetPoint("RIGHT", -4, 0)
  row.left = UI.Button(row, "", 70, function() KINDS[row.item.kind].onLeft(row.item) end)
  row.left:SetPoint("RIGHT", row.right, "LEFT", -UI.GAP, 0)
  row.link = UI.Button(row, "Link", 60, function() F.Ask(row.item.person) end)
  row.link:SetPoint("RIGHT", row.left, "LEFT", -UI.GAP, 0)
  UI.Tip(row.link, "Link friends lists", "Asks your friend, who needs BetterEbon and has to accept, unless you are in that list already. Then you see each other on every character, with level, class and zone, and are told when the other one comes online.")
  row.state = UI.Text(row, "GameFontHighlightSmall", "RIGHT")
  row.state:SetPoint("RIGHT", row.left, "LEFT", -10, 0)
  row.off = UI.Text(row, "GameFontDisableSmall", "RIGHT")
  row.off:SetPoint("RIGHT", -8, 0)
  row.name = UI.Text(row, "GameFontHighlight")
  row.name:SetHeight(14)
  row.note = UI.Text(row, "GameFontDisableSmall")
  row.note:SetHeight(12)
  row.name:SetPoint("TOPRIGHT", -226, -3)
  row.note:SetPoint("TOPRIGHT", -226, -19)

  row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  row:SetScript("OnClick", function(self, mouse)
    local item = self.item
    if not item or item.header then return end
    GameTooltip:Hide()
    if item.kind == "me" then return toggleMine() end
    if item.kind == "own" and mouse == "RightButton" and IsShiftKeyDown() then F.Forget(item.name) end
    local person = item.person
    if not person then return end
    if mouse == "RightButton" then
      openMenu(person)
    elseif not F.Online(person) then
      F.Look(person)
    elseif IsShiftKeyDown() then
      invite(person)
    else
      whisper(person)
    end
  end)
  row:SetScript("OnEnter", showTip)
  row:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

local function updateRow(row, item)
  local person = item.person
  local state = person and F.Online(person)
  UI.Show(row.icon, not item.header)
  local kind = KINDS[item.kind]
  local buttons = kind and (item.kind ~= "friend" or state)
  UI.Show(row.left, buttons and kind.onLeft)
  UI.Show(row.right, buttons)
  if buttons then
    row.left:SetLabel(kind.left)
    row.right:SetLabel(kind.right or item.char.hidden and "Share" or "Hide")
  end
  UI.Show(row.link, state and not person.state)
  local x = item.header and 6 or 38
  row.name:SetPoint("TOPLEFT", x, item.header and -10 or -3)
  row.note:SetPoint("TOPLEFT", x, -19)
  row.state:SetText("")
  row.off:SetText("")
  if item.header then
    row.name:SetText("|cffffd100" .. item.header .. "|r")
    row.note:SetText("")
    return
  end

  local char
  if item.kind == "me" then
    char = F.Mine()[UnitName("player")] or {}
    row.name:SetText(colored(UnitName("player"), char.class))
    row.note:SetText(format("%d of your characters shared with linked friends%s", item.count - item.hidden,
      item.hidden > 0 and format(", %d hidden", item.hidden) or ""))
  elseif item.kind == "own" then
    char = item.char
    row.name:SetText(colored(item.name, char.class))
    row.note:SetText((what(char) or "") .. (item.name == UnitName("player") and ", this one" or ""))
    row.state:SetText(char.hidden and "|cffff6060hidden|r" or "|cff40ff40shared|r")
  elseif item.kind == "ask" then
    char = item.ask
    row.name:SetText(colored(item.name, char.class))
    row.note:SetText((what(char) and what(char) .. ", " or "") .. "has added you as a friend")
  else
    char = person.chars[state and state.name or lastSeen(person)] or {}
    row.name:SetText(colored(F.NameOf(person), char.class) .. (person.note and "  |cff909090" .. person.note .. "|r" or ""))
    row.note:SetText(describe(person))
    local link = person.state == "linked" and "|cff40ff40linked|r" or person.heard and "|cffffd100waiting|r"
      or person.state == "asked" and "|cff909090no answer|r" or ""
    if state then
      row.state:SetText(link)
    else
      row.off:SetText((link ~= "" and link .. "   " or "") .. (F.IsLooking(person) and "looking ..." or "offline"))
    end
  end
  local coords = char.class and CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[char.class]
  row.icon:SetTexture(coords and CLASS_ICONS or NO_CLASS)
  if coords then
    row.icon:SetTexCoord(coords[1], coords[2], coords[3], coords[4])
  else
    row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  end
end

-- ---------------------------------------------------------------- page --

function G.BuildPage(parent, top)
  page = UI.Page(parent, top)
  local terms = {}
  local box = UI.EditBox(page, 0, "Search, or a name to add", function(text)
    terms = BE.ParseSearch(text)
    BE.After("friends.search", 0.1, function()
      if page:IsVisible() then page:Refresh(true) end
    end)
  end)
  page:Put(box)
  local add = page:Put(UI.Button(page, "Add", 0, function()
    local text = BE.Trim(box:GetText())
    if text == "" and UnitIsPlayer("target") then text = UnitName("target") end
    if F.Add(text) then
      box:SetText("")
      box:ClearFocus()
    end
  end))
  UI.Tip(add, "Add", "Adds the character whose name you typed, or your target. If your friend has BetterEbon, a window "
    .. "asks there whether to add you as well. Once accepted, you see each other on every character, with level, class "
    .. "and zone. If you are in that list already, nobody is asked.")
  local import = page:Put(UI.Button(page, "Add from friends list", 0, F.Import))
  UI.Tip(import, "Add from friends list", "Adds everybody on the game's own friends list of this character. That list stays as it is. Those who have BetterEbon and you in their list are linked with you.")
  local look = page:Put(UI.Button(page, "Look again", 0, function() F.Check() end))
  UI.Tip(look, "Look again", "Finds out who is online right now. That also happens when you open this page.")
  page:Put(UI.Check(page, "Tell me who is online", F.Notify, F.SetNotify,
    "A line in the chat when a linked friend comes online, and one after your login with everybody who is."))
  local status = page:Status()
  local list = page:Fill(UI.List(page, 34, createRow, updateRow))

  -- reset: back to the top of the list
  function page:Refresh(reset)
    self:Sync()
    local rows, on = collect(terms)
    local all, looking = #F.People(), F.IsLooking()
    list:SetData(rows, not reset, "No friend matches. \"Add\" puts the name into your list.")
    look:SetActive(not looking and all > 0)
    look:SetLabel(looking and "Looking ..." or "Look again")
    status:SetText(all == 0 and "No friends yet. Type a name above, or add everybody from this character's friends list."
      or format("%d %s%s. All your characters on this realm share this list.", all, all == 1 and "friend" or "friends",
      #terms == 0 and format(", %d online", on) or ""))
  end

  function page:OnOpen() F.CheckIfOld() end
  function page:OnClose()
    BE.Cancel("friends.search")
    BE.Cancel("friends.paint")
    if menu then menu:Hide() end
  end
  return page
end

F.onChange = function()
  local window = StaticPopup_Visible(REQUEST)
  if window and not F.Asks()[_G[window].data] then       -- answered on the page, taken back, or linked meanwhile
    StaticPopup_Hide(REQUEST)
  end
  if not page or not page:IsVisible() then return end
  BE.Once("friends.paint", 0.1, function()
    if page:IsVisible() then page:Refresh() end
  end)
end
