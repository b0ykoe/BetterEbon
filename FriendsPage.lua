-- BetterEbon - Friends: the page with the list, its menu and its questions, and a smaller list beside the friends
-- window of the game. The list itself and everything that is sent is in Friends.lua.

local _, BE = ...
local UI, F = BE.UI, BE.Friends
local G = {}
BE.FriendsPage = G

local ipairs, pairs = ipairs, pairs
local lower, format, concat, sort = string.lower, string.format, table.concat, table.sort

local CLASS_ICONS = "Interface\\Glues\\CharacterCreate\\UI-CharacterCreate-Classes"
local NO_CLASS = "Interface\\Icons\\INV_Misc_QuestionMark"
local MAX_SHOWN = 20          -- characters in a tooltip

local page, menu

-- ---------------------------------------------------------------- text --

local ago, colored = UI.Ago, UI.ClassName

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

typeDialog("BETTEREBON_MY_NAME", "What shall your friends see as your name?\n\nLinked friends see it, and whoever you add. "
  .. "Others can add you by it. Empty: they see the character they have added.", 24,
  function(_, text) F.SetMyName(text) end)
typeDialog("BETTEREBON_FRIEND_ALIAS", "What do you want to call %s?\n\nOnly you see it. Empty: the name your friend has "
  .. "chosen, or else the character you have added.", 24, F.SetAlias)
typeDialog("BETTEREBON_FRIEND_NOTE", "Your note about %s:", 60, F.SetNote)
typeDialog("BETTEREBON_FRIEND_CHARS", "The characters of %s, with a comma between them:", 240, F.SetChars)

-- person: nil if it is about ourselves
local function askText(name, person, text)
  local dialog = StaticPopup_Show(name, person and F.NameOf(person), nil, person)
  if not dialog then return end
  dialog.wideEditBox:SetText(text)
  dialog.wideEditBox:SetFocus()
  dialog.wideEditBox:HighlightText()
end

-- ------------------------------------------------------------ requests --

local REQUEST = "BETTEREBON_FRIEND_REQUEST"

-- The window for a request. Escape is no answer: the request stays on the page.
local function askAbout(name)
  local ask = F.Asks()[name]
  if not ask then return end
  local text = what(ask)
  local who = colored(name, ask.class) .. (ask.nick and " (" .. ask.nick .. ")" or "")
    .. (text and ", " .. text .. "," or "")
  ask.shown = StaticPopup_Show(REQUEST, who, nil, name) and true           -- no window is free: later
end

-- It comes up by itself once for each request, one at a time.
local function askNext()
  if F.IsHidden() or StaticPopup_Visible(REQUEST) then return end
  for name, ask in pairs(F.Asks()) do
    if not ask.shown then return askAbout(name) end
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

local LINK_TEXT = "Asks your friend, who needs BetterEbon and has to accept, unless you are in that list already. Then you see each "
  .. "other on every character, with level, class and zone, and are told when the other one comes online."
local LINK_HINT = "Click: ask your friend"

local KINDS                          -- what the buttons of a row do, below

local function openMenu(person)
  menu = menu or UI.Menu("BetterEbonFriendMenu", "", 180)
  menu:Hide()
  local entries = {}
  local function add(label, run, tip, hint) entries[#entries + 1] = { label, run, tip, hint } end

  if F.Online(person) then
    add("Whisper", function() whisper(person) end, KINDS.friend.leftTip, KINDS.friend.leftHint)
    add("Invite", function() invite(person) end, KINDS.friend.rightTip, KINDS.friend.rightHint)
  else
    add("Check if online", function() F.Look(person) end, "Asks for this friend before all the others.", "Click: check now")
  end
  if person.state == "linked" then
    add("End the link ...", function() StaticPopup_Show("BETTEREBON_FRIEND_UNLINK", F.NameOf(person), nil, person) end,
      "You both stay in each other's list, but no longer hear about other characters.", "Click: end it, it asks before")
  elseif person.state == "asked" then
    if F.IsPending(person) then add("Take the request back", function() F.TakeBack(person) end, KINDS.sent.rightTip, KINDS.sent.rightHint) end
  else
    add("Link friends lists", function() F.Ask(person, true) end, LINK_TEXT, LINK_HINT)
    if not person.apart then
      add("Do not link", function() F.Unlink(person) end, "Your friend stays in your list, but without a link: it does not come by "
        .. "itself any more.", "Click: stay without a link")
    end
  end
  add("Nickname ...", function() askText("BETTEREBON_FRIEND_ALIAS", person, person.alias or "") end,
    "What you call this friend. Only you see it.", "Click: write it")
  add("Note ...", function() askText("BETTEREBON_FRIEND_NOTE", person, person.note or "") end,
    "Whatever you want to remember about this friend. Only you see it.", "Click: write it")
  if person.state ~= "linked" then         -- a linked friend says it
    add("Characters ...", function() askText("BETTEREBON_FRIEND_CHARS", person, concat(F.CharsOf(person), ", ")) end,
      "The other characters of this friend, as far as you know them. A linked friend tells them by itself.", "Click: write them")
  end
  if not F.IsPending(person) or person.kept then
    add("Remove ...", function()
      StaticPopup_Show("BETTEREBON_FRIEND_REMOVE", F.NameOf(person), person.state == "linked"
        and "\n\nYou disappear from the list there as well. To be friends again, one of you has to ask the other one."
        or "", person)
    end, person.state == "linked" and "Takes this friend off your list, and you off theirs." or "Takes this friend off your list.",
      "Click: remove this friend, it asks before")
  end
  menu:Fill(entries)
  menu.title:SetText(F.NameOf(person))
  local x, y = GetCursorPosition()
  local scale = UIParent:GetEffectiveScale()
  menu:ClearAllPoints()
  menu:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x / scale - 12, y / scale + 6 - UIParent:GetBottom())
  menu:Show()
end

-- ---------------------------------------------------------------- rows --

local function matches(person, terms)
  if #terms == 0 then return true end
  local text = { person.name, person.note or "", person.nick or "", person.alias or "" }
  for name in pairs(person.chars) do text[#text + 1] = name end
  return BE.HasAll(lower(concat(text, " ")), terms)
end

local function lastSeen(person)
  local name = F.CharsOf(person)[1]
  return name, name and person.chars[name].seen or 0
end

local function byName(a, b) return a.name < b.name end

-- The row for ourselves: how many characters linked friends see, and how many not.
local function collectMine()
  local shared, hidden = 0, 0
  for _, char in pairs(F.Mine()) do
    if char.hidden then hidden = hidden + 1 else shared = shared + 1 end
  end
  return { kind = "me", shared = shared, hidden = hidden }
end

-- The requests we have got and sent, and who is online and who is not, each as rows. The kind of a row says what it shows
-- and what its buttons do, see KINDS below.
local function sorted(terms)
  local on, off, asks, sent = {}, {}, {}, {}
  for name, ask in pairs(F.Asks()) do asks[#asks + 1] = { kind = "ask", ask = ask, name = name } end
  sort(asks, byName)
  for _, person in ipairs(F.People()) do
    if matches(person, terms) then
      local pending = F.IsPending(person)
      local list = pending and sent or F.Online(person) and on or off
      local _, seen = lastSeen(person)
      list[#list + 1] = { kind = pending and "sent" or "friend", person = person, name = F.NameOf(person), seen = seen }
    end
  end
  sort(sent, byName)
  sort(on, byName)
  sort(off, function(a, b)
    if a.seen ~= b.seen then return a.seen > b.seen end
    return a.name < b.name
  end)
  return asks, sent, on, off
end

local function put(rows, header, list)
  if #list == 0 then return end
  rows[#rows + 1] = { header = format("%s (%d)", header, #list) }
  for _, item in ipairs(list) do rows[#rows + 1] = item end
end

local function collect(terms)
  local rows = {}
  local asks, sent, on, off = sorted(terms)
  if #terms == 0 then
    rows[1], rows[2] = { header = "You" }, collectMine()
  end
  local finding, found = F.Found(), {}
  if finding and finding.looking then
    rows[#rows + 1] = { header = format("Looking for \"%s\" ...", finding.text) }
  elseif finding then
    for name, one in pairs(finding.found) do found[#found + 1] = { kind = "found", one = one, name = name } end
    sort(found, byName)
    -- the text can be the name of a character as well
    if finding.name and not finding.found[finding.name] then
      found[#found + 1] = { kind = "found", name = finding.name }
    end
    put(rows, "Found, choose one", found)
  end
  put(rows, "Friend requests", asks)
  put(rows, "Sent requests", sent)
  put(rows, "Online", on)
  put(rows, "Offline", off)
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
    return #parts > 0 and concat(parts, ", ") or "online"
  end
  if F.IsBarred(person) then return "cannot be reached from this character, most likely of the other faction" end
  local name, seen = lastSeen(person)
  if seen == 0 then return "not seen yet" end
  return format("last seen %s%s", ago(seen), name ~= F.NameOf(person) and " as " .. name or "")
end

-- The same for somebody we have asked, but who has not said yes yet.
local function describeSent(person)
  if person.heard then return "has your request and can accept or decline it" end
  if F.IsHidden() then return "not asked from this character, because it is hidden from your friends" end
  if F.IsLooking(person) or F.Online(person) then return "asking ..." end
  if F.IsBarred(person) then return "cannot be reached from this character, most likely of the other faction" end
  return "not reached yet, asked again whenever you open this page"
end

local function openMine() BE.OpenPage("characters") end

local function askMyName() askText("BETTEREBON_MY_NAME", nil, F.MyName() or "") end

KINDS = {
  friend = {
    left = "Whisper", onLeft = function(item) whisper(item.person) end,
    leftTip = "To the character your friend plays right now.", leftHint = "Click: write a message",
    right = "Invite", onRight = function(item) invite(item.person) end,
    rightTip = "Into your group, with the character your friend plays right now.", rightHint = "Click: invite your friend",
  },
  ask = {
    left = "Accept", onLeft = function(item) F.Accept(item.name) end,
    leftTip = "You are in each other's list and see each other on every character, except hidden ones.",
    leftHint = "Click: accept the request",
    right = "Decline", onRight = function(item) F.Decline(item.name) end,
    rightTip = "They are told so and learn nothing else about you. This character cannot ask again.",
    rightHint = "Click: decline the request",
  },
  sent = {
    right = "Take back", onRight = function(item) F.TakeBack(item.person) end,
    rightTip = "Removes the request on both sides. Whoever was in your list before stays there, without a link.",
    rightHint = "Click: take the request back",
  },
  found = {
    left = "Add", onLeft = function(item) F.Choose(item.name) end,
    leftTip = "Asks the player there. Once accepted, you see each other on every character.", leftHint = "Click: add this one",
    right = "Cancel", onRight = function() F.Choose() end,
    rightTip = "Adds nobody and takes away what was found.", rightHint = "Click: cancel",
  },
  me = {
    left = "My name", onLeft = askMyName,
    leftTip = "What your friends see instead of the character they have added.", leftHint = "Click: change it",
    right = "Characters", onRight = openMine,
    rightTip = "The page with all of your characters. There you choose which of them your friends see.",
    rightHint = "Click: open the page",
  },
}

local function showTip(self)
  local item = self.item
  if not item or item.header then return end
  GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
  if item.kind == "me" then
    GameTooltip:SetText("What linked friends see of you", 1, 0.82, 0)
    GameTooltip:AddLine("Your characters with level, class and zone. Every character is shared by itself once you have "
      .. "logged in with it. The page \"Characters\" keeps single ones to yourself.", 1, 1, 1, true)
    GameTooltip:AddLine(F.MyName() and format("They see you as %s, and so does whoever you add.", F.MyName())
      or "\"My name\" is what they see instead of the character they have added.", 1, 1, 1, true)
    GameTooltip:AddLine("Nobody else is told any of it.", 0.7, 0.7, 0.7, true)
    UI.Hint("Click: open the page \"Characters\"")
    return GameTooltip:Show()
  elseif item.kind == "found" then
    GameTooltip:SetText(item.name, 1, 0.82, 0)
    GameTooltip:AddLine(item.one and format("Is online and has \"%s\" as \"My name\". Anybody can take any name, so add "
      .. "this one only if the character is right.", item.one.nick)
      or "The character that is called so itself, whoever plays it.", 1, 1, 1, true)
    GameTooltip:AddLine("\"Add\" asks the player there. Once accepted, you see each other on every character.",
      0.7, 0.7, 0.7, true)
    return GameTooltip:Show()
  elseif item.kind == "sent" then
    GameTooltip:SetText(F.NameOf(item.person), 1, 0.82, 0)
    GameTooltip:AddLine(item.person.heard and "Your request has arrived. Once your friend accepts it, you see each other "
      .. "on every character. If the answer is no, this row disappears."
      or "Your friend has to be online once at the same time as you. Whoever has no BetterEbon becomes a friend without "
        .. "a link then: you see only this character.", 1, 1, 1, true)
    GameTooltip:AddLine(item.person.kept and "\"Take back\" keeps your friend in the list, without a link."
      or "\"Take back\" removes the request on both sides.", 0.7, 0.7, 0.7, true)
    UI.Hint("Click: ask again")
    UI.Hint("Right click: more")
    return GameTooltip:Show()
  elseif item.ask then
    GameTooltip:SetText(item.name, 1, 0.82, 0)
    GameTooltip:AddLine("Accept: you are in each other's list and see each other on every character, with level, class "
      .. "and zone. Either of you can end it at any time, for both.", 1, 1, 1, true)
    GameTooltip:AddLine("Decline: they are told so and learn nothing else about you. This character cannot ask again.",
      1, 1, 1, true)
    UI.Hint("Click: accept or decline")
    return GameTooltip:Show()
  end
  local person, state = item.person, F.Online(item.person)
  GameTooltip:SetText(F.NameOf(person), 1, 0.82, 0)
  if person.alias then
    GameTooltip:AddLine("Your nickname for this friend" .. (person.nick and ", whose own name is " .. person.nick or "")
      .. ".", 0.7, 0.7, 0.7, true)
  elseif person.nick then
    GameTooltip:AddLine("The name your friend has chosen.", 0.7, 0.7, 0.7, true)
  end
  if person.note then GameTooltip:AddLine(person.note, 1, 1, 1, true) end
  local names = F.CharsOf(person)
  for i, name in ipairs(names) do
    if i > MAX_SHOWN then
      GameTooltip:AddLine(format("and %d more", #names - MAX_SHOWN), 0.7, 0.7, 0.7)
      break
    end
    local char = person.chars[name]
    local text = what(char)
    local where = state and state.name == name and "|cff40ff40" .. (state.zone or "online") .. "|r"
    GameTooltip:AddDoubleLine(colored(name, char.class) .. (text and "  " .. text or ""),
      where or char.seen and ago(char.seen) or "", 0.7, 0.7, 0.7, 0.7, 0.7, 0.7)
  end
  GameTooltip:AddLine(" ")
  if person.state == "linked" then
    GameTooltip:AddLine("Linked: you see each other on every character.", 0.25, 1, 0.25, true)
  elseif person.state == "asked" then
    GameTooltip:AddLine("Not linked: BetterEbon has not answered there, so only the characters you know are looked for. "
      .. "Once your friend has it, your request arrives by itself.", 0.7, 0.7, 0.7, true)
  else
    GameTooltip:AddLine("Not linked: only the characters you know are looked for. Right click to add others.", 0.7, 0.7, 0.7, true)
    GameTooltip:AddLine(person.apart and "You do not want a link, so it does not come by itself. Right click to link after all."
      or "You are linked automatically as soon as your friend has BetterEbon and this character of yours in the list.",
      0.7, 0.7, 0.7, true)
  end
  UI.Hint(state and "Click: whisper" or "Click: check if online")
  if state then UI.Hint("Shift click: invite") end
  UI.Hint("Right click: more")
  GameTooltip:Show()
end

local function onClick(row, mouse)
  local item = row.item
  if not item or item.header then return end
  GameTooltip:Hide()
  if item.kind == "me" then return openMine() end
  if item.kind == "ask" then return askAbout(item.name) end
  local person = item.person
  if not person then return end
  if mouse == "RightButton" then
    openMenu(person)
  elseif item.kind == "sent" or not F.Online(person) then
    F.Look(person)
  elseif IsShiftKeyDown() then
    invite(person)
  else
    whisper(person)
  end
end

local function paintClass(icon, class)
  local coords = class and CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[class]
  icon:SetTexture(coords and CLASS_ICONS or NO_CLASS)
  if coords then
    icon:SetTexCoord(coords[1], coords[2], coords[3], coords[4])
  else
    icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  end
end

local function createRow(row)
  row.icon = row:CreateTexture(nil, "ARTWORK")
  row.icon:SetSize(28, 28)
  row.icon:SetPoint("LEFT", 4, 0)
  row.right = UI.Button(row, "", 70, function() KINDS[row.item.kind].onRight(row.item) end)
  row.right:SetPoint("RIGHT", -4, 0)
  row.left = UI.Button(row, "", 70, function() KINDS[row.item.kind].onLeft(row.item) end)
  row.left:SetPoint("RIGHT", row.right, "LEFT", -UI.GAP, 0)
  row.link = UI.Button(row, "Link", 60, function() F.Ask(row.item.person, true) end)
  row.link:SetPoint("RIGHT", row.left, "LEFT", -UI.GAP, 0)
  UI.Tip(row.link, "Link friends lists", LINK_TEXT, LINK_HINT)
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
  row:SetScript("OnClick", onClick)
  row:SetScript("OnEnter", showTip)
  row:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

local function updateRow(row, item)
  local person = item.person
  local state = person and F.Online(person)
  UI.Show(row.icon, not item.header)
  local kind = KINDS[item.kind]
  local buttons = kind and (item.kind ~= "friend" or state)
  UI.Show(row.left, buttons and kind.onLeft and true)
  UI.Show(row.right, buttons)
  if buttons then
    row.left:SetLabel(kind.left or "")
    row.right:SetLabel(kind.right)
    UI.Tip(row.left, kind.left, kind.leftTip, kind.leftHint)
    UI.Tip(row.right, kind.right, kind.rightTip, kind.rightHint)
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
    row.name:SetText(F.MyName() and F.MyName() .. "  " .. colored(UnitName("player"), char.class)
      or colored(UnitName("player"), char.class))
    row.note:SetText(format("%d of your characters shared with linked friends%s", item.shared,
      item.hidden > 0 and format(", %d hidden", item.hidden) or ""))
  elseif item.kind == "found" then
    char = item.one or {}
    row.name:SetText((item.one and item.one.nick .. "  " or "") .. colored(item.name, char.class))
    row.note:SetText(item.one and (what(char) and what(char) .. ", " or "") .. "online"
      or "the character with this name, whoever plays it")
  elseif item.kind == "ask" then
    char = item.ask
    row.name:SetText(colored(item.name, char.class) .. (char.nick and "  |cff909090" .. char.nick .. "|r" or ""))
    row.note:SetText((what(char) and what(char) .. ", " or "") .. "has added you as a friend")
  else
    char = person.chars[state and state.name or lastSeen(person)] or {}
    row.name:SetText(colored(F.NameOf(person), char.class) .. (person.note and "  |cff909090" .. person.note .. "|r" or ""))
    row.note:SetText(item.kind == "sent" and describeSent(person) or describe(person))
    local link = person.state == "linked" and "|cff40ff40linked|r" or ""
    if item.kind == "sent" then
      row.state:SetText("")
    elseif state then
      row.state:SetText(link)
    else
      row.off:SetText((link ~= "" and link .. "   " or "") .. (F.IsLooking(person) and "looking ..." or "offline"))
    end
  end
  paintClass(row.icon, char.class)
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
  page:Put(box, 2)
  local add = page:Put(UI.Button(page, "Add", 0, function()
    local text, target = BE.Trim(box:GetText()), false
    if text == "" and UnitIsPlayer("target") then text, target = UnitName("target"), true end
    if F.Add(text, target) then
      box:SetText("")
      box:ClearFocus()
    end
  end))
  UI.Tip(add, "Add", "Adds the character whose name you typed, or your target. Or type what a friend has as \"My name\": "
    .. "whoever is online and called that comes up to choose from. If your friend has BetterEbon, a window "
    .. "asks there whether to add you as well. Once accepted, you see each other on every character, with level, class "
    .. "and zone. If you are in that list already, nobody is asked.", "Click: add them")
  local import = page:Put(UI.Button(page, "Add from friends list", 0, F.Import))
  UI.Tip(import, "Add from friends list", "Adds everybody on the game's own friends list of this character. That list stays as it is. Those who have BetterEbon and you in their list are linked with you.",
    "Click: add all of them")
  local look = page:Put(UI.Button(page, "Check who is online", 0, function() F.Check() end))
  UI.Tip(look, "Check who is online", "That also happens by itself when you open this page.", "Click: ask for it again")
  page:Put(UI.Check(page, "Tell me who is online", F.Notify, F.SetNotify,
    "A line in the chat when a linked friend comes online, and one after your login with everybody who is."))
  page:Put(UI.Check(page, "Others find me by \"My name\"", F.Findable, F.SetFindable,
    "Whoever types it under \"Add\" while you are online sees the character you play, and can ask to be your friend. Not "
      .. "on a character that is hidden from your friends. It goes through the hidden channel of \"New versions\" under "
      .. "Options, so that has to be on."))
  local status = page:Status()
  local list = page:Fill(UI.List(page, 34, createRow, updateRow))

  -- reset: back to the top of the list
  function page:Refresh(reset)
    self:Sync()
    local rows, on = collect(terms)
    local all, looking = 0, F.IsLooking()
    for _, person in ipairs(F.People()) do
      if not F.IsPending(person) then all = all + 1 end
    end
    list:SetData(rows, not reset, "No friend matches. \"Add\" puts the name into your list.")
    look:SetActive(not looking and #F.People() > 0)
    look:SetLabel(looking and "Checking ..." or "Check who is online")
    status:SetText(all == 0 and "No friends yet. Type a name above, or add everybody from this character's friends list."
      or format("%s%s. All your characters on this realm share this list.", BE.Count(all, "friend"),
      #terms == 0 and format(", %d online", on) or ""))
  end

  function page:OnOpen() F.CheckIfOld() end
  function page:OnClose()
    BE.Cancel("friends.search")
    BE.Cancel("friends.paint")
    local finding = F.Found()
    if finding and not finding.looking then F.Choose() end       -- nobody was chosen
    if menu then menu:Hide() end
  end
  return page
end

-- -------------------------------------------- beside the game's friends --
-- A list beside the friends window of the game, while its tab "Friends" is open: requests to answer, and who is online
-- and who is not. The rest is on the page.

local side, dock
local besides = false         -- that tab is open

local function createSmall(row)
  row.icon = row:CreateTexture(nil, "ARTWORK")
  row.icon:SetSize(26, 26)
  row.icon:SetPoint("LEFT", 4, 0)
  row.name, row.note = UI.Text(row, "GameFontHighlight"), UI.Text(row, "GameFontDisableSmall")
  row.name:SetHeight(14)
  row.note:SetHeight(12)
  row.name:SetPoint("TOPRIGHT", -4, -3)
  row.note:SetPoint("TOPRIGHT", -4, -19)
  row.note:SetPoint("TOPLEFT", 36, -19)
  row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  row:SetScript("OnClick", onClick)
  row:SetScript("OnEnter", showTip)
  row:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

local function updateSmall(row, item)
  UI.Show(row.icon, not item.header)
  row.name:SetPoint("TOPLEFT", item.header and 6 or 36, item.header and -10 or -3)
  if item.header then
    row.name:SetText("|cffffd100" .. item.header .. "|r")
    return row.note:SetText("")
  end
  local person, char = item.person, item.ask
  if person then
    local state = F.Online(person)
    char = person.chars[state and state.name or lastSeen(person)] or {}
    row.name:SetText(colored(F.NameOf(person), char.class))
    row.note:SetText(describe(person))
    row.icon:SetAlpha(state and 1 or 0.4)
  else
    row.name:SetText(colored(item.name, char.class) .. (char.nick and "  |cff909090" .. char.nick .. "|r" or ""))
    row.note:SetText("has added you, click to answer")
    row.icon:SetAlpha(1)
  end
  paintClass(row.icon, char.class)
end

local function paintSide()
  local on = BE.db.friends.side
  if dock then dock:SetSelected(on) end
  if not (on and besides) then
    if side then side:Hide() end
    return
  end
  if not side then
    side = UI.Side("Friends list", createSmall, updateSmall, function() G.SetBeside(false) end,
      "Turns the list off. Our icon beside the cross of the friends window brings it back.")
    local all = UI.Button(side, "Whole list", 80, function() BE.OpenPage("friends") end)
    all:SetHeight(18)
    all:SetPoint("BOTTOMRIGHT", -UI.PAD, 4)
    UI.Tip(all, "Whole list", "The page \"Friends\": add somebody, see the requests you have sent, and set \"My name\".",
      "Click: open the page")
  end
  local rows = {}
  local asks, _, online, offline = sorted({})
  put(rows, "Friend requests", asks)
  put(rows, "Online", online)
  put(rows, "Offline", offline)
  side:Open(FriendsFrame, rows, "Nobody yet. \"Whole list\" is where you add friends.")
  side.list:RefreshTip(showTip)
end

local function paintSideSoon()
  if besides then BE.Once("friends.side", 0.1, paintSide) end
end

function G.IsBeside() return BE.db.friends.side end

function G.SetBeside(value)
  BE.db.friends.side = value and true or false
  paintSide()
end

BE.OnReady(function()
  local tab = FriendsListFrame
  if not FriendsFrame or not tab then return end
  dock = UI.Dock(FriendsFrame, "Friends list", "The friends of all your characters, beside those of this one.", "Click: turn the list on or off", function() G.SetBeside(not (side and side:IsShown())) end, tab)
  dock:SetSelected(BE.db.friends.side)
  tab:HookScript("OnShow", function()
    besides = true
    if BE.db.friends.side then F.CheckIfOld() end
    paintSideSoon()
  end)
  tab:HookScript("OnHide", function()
    besides = false
    BE.Cancel("friends.side")
    if menu then menu:Hide() end
    paintSide()
  end)
end)

F.OnChange(function()
  local window = StaticPopup_Visible(REQUEST)
  if window and not F.Asks()[_G[window].data] then       -- answered on the page, taken back, or linked meanwhile
    StaticPopup_Hide(REQUEST)
  end
  paintSideSoon()
  if not page or not page:IsVisible() then return end
  BE.Once("friends.paint", 0.1, function()
    if page:IsVisible() then page:Refresh() end
  end)
end)
