-- BetterEbon - the window with every page (/be), the minimap button with its small menu, the slash commands, and our
-- icon in the windows of the game and the server that one of the pages belongs to.
-- PAGES lists the pages and what builds them. Each is reached by its name at the left side and by a slash command.

local _, BE = ...
local UI = BE.UI

local ipairs, pairs = ipairs, pairs
local lower = string.lower

local WIDTH, HEIGHT = 976, 644     -- as high as the page "Options" needs
local NAV = 150                   -- the pages at the left side
local HEAD = 52                   -- of a page: its name and what it is for
local window, area, nav           -- area: what is right of the pages
local pages, currentPage = {}, nil
local minimapButton, menu

-- ------------------------------------------------------------- options --
-- { name, what it does in one short line, get, set, the rest for the tooltip }

local function tree(key)
  return function() return BE.db.tree[key] end, function(value)
    BE.db.tree[key] = value
    BE.Tree.Changed()
  end
end

local cards = UI.Cards

-- A text below the cards of a column.
local function remark(page, y, text, column)
  local help = UI.Text(page, "GameFontHighlightSmall")
  help:SetPoint("TOPLEFT", ((column or 1) - 1) * (page.cell + UI.GAP), y - 4)
  help:SetWidth(page.cell)
  help:SetTextColor(0.62, 0.62, 0.66)
  help:SetSpacing(3)
  help:SetText(text)
end

-- What can be turned on and off, as cards for the page "Options" and for Setup.lua.
local function listOptions()
  local searchGet, searchSet = tree("enabled")
  local textGet, textSet = tree("descriptions")
  local listGet, listSet = tree("list")
  local earlyGet, earlySet = tree("prebuild")
  local ranksGet, ranksSet = tree("ranks")
  return {
    contract = { "Contract bar", "Finds the dungeon of your Spirit Healer's contract.", BE.Contract.IsEnabled, BE.Contract.SetEnabled,
      "One button that searches, enters and leaves a wrong dungeon again, or does it by itself with Auto. /be contract turns it on or off." },
    limit = { "Dungeon limit", "How many dungeons you had this hour, and when the next is free.", BE.Limit.IsEnabled,
      BE.Limit.SetEnabled, "From level 80 on, your account can do ten dungeons in an hour. /be dungeons turns the bar on or off." },
    check = { "Reset: is everybody out?", "The first click on \"Reset\" names who is still in a dungeon.", BE.Limit.Checks,
      BE.Limit.SetChecks, "For the leader of a group. A second click resets all the same, but the game leaves out a "
        .. "dungeon somebody is in. Also for \"Reset dungeons\" on the info bar." },
    tell = { "Reset: tell the group", "Writes into the group chat which dungeons were reset.", BE.Limit.Tells,
      BE.Limit.SetTells, "One message in your name after each reset, once the game has confirmed it, for example "
        .. "\"Reset: Scarlet Monastery. You can go in again.\" Also for \"Reset dungeons\" on the info bar." },
    portals = { "Portal bar", "An arrow to the nearest open Demonic Portal, and the trip there.", BE.Portals.IsEnabled,
      BE.Portals.SetEnabled, "Also says how far it is. \"Travel\" takes you to a waystone next to one. /be portals turns the bar on or off." },
    info = { "Info bar", "FPS, latency, Soul Ashes, quests and more at the edge of the screen.", BE.Info.IsEnabled, BE.Info.SetEnabled,
      "The page \"Info Bar\" has a card for each value. A right click on the bar opens it. /be bar turns the bar on or off." },
    minimap = { "Minimap button", "A click opens BetterEbon, a right click a small menu.",
      function() return not BE.db.minimap.hide end,
      function(value) BE.db.minimap.hide = not value; UI.Show(minimapButton, value) end, "/be works without the button." },
    map = { "Portals on the world map", "Marks every Demonic Portal that is open on your continent.", BE.Portals.OnMap,
      BE.Portals.SetOnMap, "Click a mark, and the arrow of the portal bar points there. The map's own filter \"Show Demonic Portals\" hides them, too." },
    chat = { "Dungeon and portal summary", "Says in the chat how long it took and what it brought.", BE.Stats.IsChatty,
      BE.Stats.SetChatty, "One line after each dungeon, raid and portal. The page \"Statistics\" has all of it." },
    prices = { "Prices in tooltips", "What an item costs at the auction house, when you point at it.", BE.PriceTip.IsEnabled,
      BE.PriceTip.SetEnabled, "In your bags, in the chat and everywhere else, with how old the price is. It is the lowest "
        .. "buyout of your last search or scan, so an item you have never searched has none." },
    friends = { "Friends online", "Says in the chat when a linked friend comes online.", BE.Friends.Notify, BE.Friends.SetNotify,
      "And once after your login who is online." },
    updates = { "New versions", "Says in the chat when there is a newer BetterEbon.",
      function() return BE.db.update.enabled end, function(value) BE.Update.SetEnabled(value) end,
      "Compares versions with other players who use BetterEbon, through a hidden chat channel, your guild and your group. Only the version number is sent. Adding a friend by \"My name\" uses the channel, too. Off: the channel is left. /be update opens the download." },
    craft = { "Craft list", "Profession window: what your quests still want crafted.", BE.Craft.IsEnabled, BE.Craft.SetEnabled,
      "With a wishlist of your own, a search for any recipe with its materials, and the button \"Craft for quests\" in the window. A click crafts. /be craft turns it on or off." },
    vendor = { "Shopping list", "Merchant: what is sold there and your quests still need.", BE.Vendor.IsEnabled, BE.Vendor.SetEnabled,
      "Every row says how many you miss and what they cost, a click buys them. Counts your wishlist, too. /be vendor turns it on or off." },
    auction = { "Auction list", "Auction house: what you need, buying, selling and prices.", BE.Summary.IsEnabled,
      BE.Summary.SetEnabled, "What your quests need, affixes and tomes beside the auction house. \"Buy\" shops up to an "
        .. "amount or a gold limit, \"Sell\" fills in stacks and prices, \"Scan prices\" looks many items up. Every purchase "
        .. "and every item you post takes a click." },
    bank = { "Bank list", "Bank: what your quests need from it, taken out with a click.", BE.Pull.IsEnabled, BE.Pull.SetEnabled,
      "Comes up when there is something in the bank that your quests or your wishlist need. \"Pull from bank\" takes everything. /be bank turns it on or off." },
    social = { "Friends list", "Friends window: those of all your characters beside it.", BE.FriendsPage.IsBeside,
      BE.FriendsPage.SetBeside, "Who is online, on which character and where, and requests to answer. A click whispers, "
        .. "a right click has more. /be friends opens the whole list." },
    search = { "Better search", "Our search in the place of the game's own.", searchGet, searchSet,
      "|cffffd100fire damage|r finds nodes with both words, |cffffd100\"critical strike\"|r exactly this phrase. Click a result to fly to its node, or press Enter to step through the results." },
    texts = { "Search descriptions", "Finds words in the text of a node, not only in its name.", textGet, textSet },
    results = { "Result list", "Lists what was found. Off: it is only marked in the tree.", listGet, listSet },
    ranks = { "Higher ranks", "The tooltip of a node says what more ranks bring and cost.", ranksGet, ranksSet,
      "The page \"Node Ranks\" (/be ranks) shows it for any rank you type in. That rank is in the tooltips, too." },
    early = { "Prepare it after the login", "So the tree is not empty when you open it for the first time.", earlyGet, earlySet,
      "Builds the tree in the background. Used at the next login." },
  }
end
BE.Options = listOptions()

local function buildOptionsPage()
  local page, o = UI.Page(area, HEAD, 2), BE.Options
  cards(page, 1, {
    { "Bars on the screen", o.contract, o.limit, o.check, o.tell, o.portals, o.info },
    { "Map, chat and tooltips", o.minimap, o.map, o.chat, o.prices, o.friends, o.updates },
  })
  local bottom = cards(page, 2, {
    { "Lists beside other windows", o.craft, o.vendor, o.auction, o.bank, o.social },
    { "Skill tree", o.search, o.texts, o.results, o.ranks, o.early },
  })
  local setup = UI.Button(page, "Open the setup", 130, function() BE.Setup.Open() end)
  setup:SetPoint("TOPLEFT", page.cell + UI.GAP, bottom - 4)
  UI.Tip(setup, "Setup", "The questions BetterEbon asks when it runs on an account for the first time. /be setup opens "
    .. "them, too.")
  page.Refresh = page.Sync
  return page
end

-- The cards for what InfoBar.lua or QuickButtons.lua lists under the name of a group.
local function groupOf(part, list, name)
  local group = { name }
  for _, item in ipairs(list) do
    if item.group == name then
      group[#group + 1] = { item.name, item.about, function() return part.IsShown(item.key) end,
        function(value) part.SetShown(item.key, value) end, item.more }
    end
  end
  return group
end

local function buildQuickPage()
  local page = UI.Page(area, HEAD, 3)
  local function group(name) return groupOf(BE.Quick, BE.Quick.ACTIONS, name) end
  cards(page, 1, { group("Toolbelt") })
  cards(page, 2, { group("Windows") })
  local bottom = cards(page, 3, {
    { "Info bar",
      { "Show the info bar", "The buttons are at its left end.", BE.Info.IsEnabled, BE.Info.SetEnabled,
        "The buttons are a part of the info bar. What else it shows is on the page \"Info Bar\"." } },
    group("Actions"),
  })
  remark(page, bottom, "What sells or resets something asks first: the first click makes its icon yellow, a second one "
    .. "there does it.\n\nThe parts of the Toolbelt are only on the bar if your character owns them.", 3)
  page.Refresh = page.Sync
  return page
end

local function buildInfoPage()
  local page = UI.Page(area, HEAD, 3)
  local function group(name) return groupOf(BE.Info, BE.Info.ITEMS, name) end
  cards(page, 1, {
    { "Info bar",
      { "Show the info bar", "A thin strip at the edge of the screen.", BE.Info.IsEnabled, BE.Info.SetEnabled,
        "Everything else makes room for it, in combat right after it. /be bar turns it on or off, too. Point at a value to read more about it." },
      { "At the lower edge", "Off: at the upper edge.", BE.Info.IsBottom, BE.Info.SetBottom,
        "Everything else makes room for it there, too. While the server's Edit Mode is open the bar is gone from the lower edge, so that the Edit Mode saves the right positions." },
    },
    group("Skill tree"),
    group("Computer"),
  })
  cards(page, 2, { group("Current run"), group("Account and world") })
  cards(page, 3, { group("Echoes"), group("Friends"), group("Character") })
  page.Refresh = page.Sync
  return page
end

-- { name, what it does in one short line, get, set, the rest for the tooltip, key of the color }
local function buildColorsPage()
  local page = UI.Page(area, HEAD, 2)

  local function treeCard(key, name, text, more)
    local get, set = tree(key)
    return { name, text, get, set, more, key }
  end
  local function plainCard(key, name, text, more)
    local get, set = tree(key)
    return { name, text, get, set, more }
  end
  local function markCard(key, name, text)
    return { name, text, function() return BE.db.marks[key] end, function(value)
      BE.db.marks[key] = value
      BE.Marks.Refresh()
    end, nil, key }
  end

  local bottom = cards(page, 1, {
    { "Rings in the skill tree",
      treeCard("mine", "Marked by you", "Right click a node in the results of the search to mark it."),
      treeCard("ready", "Can learn now", "Everything before it is learned, and you can pay for it."),
      treeCard("started", "Not finished", "You have learned some of its ranks, but not all."),
      treeCard("learned", "Learned", "Nodes with every rank learned."),
      treeCard("kept", "Stays when you Prestige", "Every node you keep when you Prestige.",
        "The class constellations always stay and get no ring."),
      treeCard("essence", "Costs Soul Essence", "Nodes you pay for with Soul Essence."),
      treeCard("artisan", "Costs Artisan Soul", "Nodes you pay for with Artisan Soul."),
      treeCard("shard", "Costs Soul Shards", "Nodes you pay for with Soul Shards."),
    },
  })
  cards(page, 2, {
    { "Search in the skill tree",
      treeCard("found", "Found nodes", "A glow around every node the search has found."),
      treeCard("foundKept", "Found, and stays", "Another color for those you keep when you Prestige."),
      treeCard("flash", "The one you picked", "Blinks for a moment when you click a result in the list."),
      plainCard("dim", "Darken the rest", "Everything the search has not found steps back."),
      plainCard("pulse", "Let the glow pulse", "Off: the found nodes glow without moving."),
    },
    { "Echoes window",
      markCard("fits", "Fits your build", "The check on echoes your echo build wants."),
      markCard("gone", "Can go", "The cross on echoes your build does not want."),
    },
    { "BetterEbon",
      { "Our windows", "Buttons, lines and graphs. Complete after a /reload.", nil, nil, nil, "accent" },
      { "Picked portal", "The Demonic Portal on the world map the arrow points to.", nil, nil, nil, "portal" },
      { "Too few for sale", "Items the auction house has fewer of than you miss.", nil, nil, nil, "short" },
    },
  })

  remark(page, bottom, "A node has only one ring. If several of these fit, the upper one counts. "
    .. "Click the square of a card to choose its color.")
  local reset = UI.Button(page, "Default colors", 180, function()
    for key in pairs(BE.COLORS) do BE.SetColor(key, nil) end
  end)
  reset:SetPoint("BOTTOMLEFT", 0, 0)
  UI.Tip(reset, "Default colors", "Takes back every color you have chosen. What is turned on or off stays.")
  page.Refresh = page.Sync
  return page
end

-- -------------------------------------------------------------- window --

-- { key, name, group, what it is for, build }; a group only with its first page
local PAGES = {
  { "options", "Options", "BetterEbon",
    "Click a card to turn it on or off, point at it to read more. Marks are on the page \"Colors\", the rules for contracts on \"AutoHeroBoard\".",
    buildOptionsPage },
  { "colors", "Colors", nil,
    "What is marked, and in which color. Click a card to turn it on or off, and its square to choose the color.",
    buildColorsPage },
  { "info", "Info Bar", nil,
    "Click a card to choose what the bar shows. Drag a value along the bar to move it, right click the bar to come here.",
    buildInfoPage },
  { "quick", "Quick Buttons", nil,
    "Icons at the left end of the info bar, one click for each. Click a card to choose what is there.",
    buildQuickPage },
  { "settings", "AutoHeroBoard", "Hero's Call Board",
    "Accepts contracts and turns them in, by the rules you set here.",
    function() return BE.Dock.BuildSettings(area, HEAD) end },
  { "custom", "Custom List", nil,
    "Check the contracts AutoHeroBoard should take while its mode is Custom.",
    function() return BE.Dock.BuildCustom(area, HEAD) end },
  { "summary", "Quest Summary", "Quests",
    "The items and materials your quests still need, and where to get them.",
    function() return BE.Summary.BuildPage(area, HEAD) end },
  { "abandon", "Mass Abandon", nil,
    "Check single quests, or the box of an area for all of its quests, and abandon them together.",
    function() return BE.Abandon.BuildPage(area, HEAD) end },
  { "affixes", "Affixes", "Character",
    "The affixes you have not learned yet. Click one to search the auction house for it.",
    function() return BE.Affixes.BuildPage(area, HEAD) end },
  { "plan", "Affix Plan", nil,
    "Which piece of your gear should carry which affix, and what to learn next.",
    function() return BE.Plan.BuildPage(area, HEAD) end },
  { "copy", "Copy Affixes", nil,
    "Puts affixes you have learned on spare gear in your bags, to trade it.",
    function() return BE.Copy.BuildPage(area, HEAD) end },
  { "echoes", "Echo Build", nil,
    "Paste an echo build, and see what your run and your tomes still miss.",
    function() return BE.Echoes.BuildPage(area, HEAD) end },
  { "draws", "Echo Draws", nil,
    "How often you were offered each echo, to know what is worth a banish.",
    function() return BE.Draws.BuildPage(area, HEAD) end },
  { "ranks", "Node Ranks", nil,
    "What a node of the skill tree brings at any rank, and what it costs to get there.",
    function() return BE.Ranks.BuildPage(area, HEAD) end },
  { "characters", "Characters", "Account",
    "All your characters: gear, gold, offerings, raids, bags and banks, and your own notes.",
    function() return BE.CharactersPage.BuildPage(area, HEAD) end },
  { "stats", "Statistics", nil,
    "What you earn, how long it takes, and what is worth your time.",
    function() return BE.StatsPage.BuildPage(area, HEAD) end },
  { "friends", "Friends", nil,
    "One friends list for all your characters. Click a friend to whisper.",
    function() return BE.FriendsPage.BuildPage(area, HEAD) end },
}
local byKey = {}
for _, info in ipairs(PAGES) do byKey[info[1]] = info end

local function closePage()
  local page = currentPage and pages[currentPage]
  currentPage = nil
  if page then
    page:Hide()
    if page.OnClose then page:OnClose() end
  end
end

local function openPage(key)
  if currentPage == key then return end
  closePage()
  local info = byKey[key]
  if not pages[key] then pages[key] = info[5]() end
  currentPage = key
  window.last = key
  nav:Select(key)
  window.options:SetSelected(key == "options")
  area.name:SetText(info[2])
  area.about:SetText(info[4])
  local page = pages[key]
  page:Show()
  if page.OnOpen then page:OnOpen() end
  page:Refresh()
end

local function buildWindow()
  window = UI.Window("BetterEbonWindow", "BetterEbon", WIDTH, HEIGHT)
  window.version.short = true               -- it stands below the pages
  UI.PaintVersions()
  -- the gear of the title strip, but with its name
  local options = UI.Button(window.gear:GetParent(), "Options", 84, function() openPage("options") end)
  options:SetHeight(20)
  options:SetPoint("RIGHT", -32, 0)
  options.text:SetPoint("CENTER", 9, 0)
  local icon = options:CreateTexture(nil, "ARTWORK")
  icon:SetTexture("Interface\\Icons\\INV_Misc_Gear_01")
  icon:SetTexCoord(0.1, 0.9, 0.1, 0.9)
  icon:SetSize(14, 14)
  icon:SetPoint("LEFT", 8, 0)
  UI.Tip(options, "Options", "Everything BetterEbon can show or do, to turn on and off.", "Click: open the options")
  window.options = options
  window.gear:Hide()
  nav = UI.Nav(window, NAV, 29, PAGES, openPage)
  window.version:SetFrameLevel(nav:GetFrameLevel() + 2)
  area = CreateFrame("Frame", "BetterEbonPageArea", window)
  area:SetPoint("TOPLEFT", NAV + 2, -29)
  area:SetPoint("BOTTOMRIGHT")
  area.foot, area.inner = UI.PAD, WIDTH - NAV - 2 - 2 * UI.PAD
  area.name = UI.Text(area, "GameFontNormalLarge")
  area.name:SetPoint("TOPLEFT", UI.PAD, -10)
  area.about = UI.Text(area, "GameFontHighlightSmall")
  area.about:SetPoint("TOPLEFT", UI.PAD, -30)
  area.about:SetTextColor(0.68, 0.68, 0.72)
  window:SetScript("OnShow", function(self) openPage(self.last or "options") end)
  window:SetScript("OnHide", closePage)
end

-- Without a page: open on the last one, or close.
local function toggleWindow(key)
  if not window then buildWindow() end
  if window:IsShown() and (not key or key == currentPage) then return window:Hide() end
  if key then window.last = key end
  if window:IsShown() then openPage(key) else window:Show() end
end

BE.OpenPage = toggleWindow

-- For /be <key>, and for our icon in a window that has a page of its own here.
local function opener(key) return function() toggleWindow(key) end end

-- ---------------------------------------------------------------- menu --

local function openTree()
  if type(SetCollectionsJournalShown) == "function" then SetCollectionsJournalShown(true, 2) end
end

local function buildMenu()
  menu = UI.Menu("BetterEbonMenu", "BetterEbon", 220)
  local function entry(label, tip, open)
    UI.Tip(menu:Put(UI.Button(menu, label, 0, function()
      menu:Hide()
      open()
    end)), label, tip)
  end

  menu.auto = menu:Put(UI.Button(menu, "", 0, function() BE.Board.SetEnabled(not BE.Board.IsEnabled()) end))
  UI.Tip(menu.auto, "AutoHeroBoard", "Accepts and turns in Hero's Call Board contracts by your settings.",
    "Click: turn it on or off")
  menu.mode = menu:Put(UI.Choice(menu, "Mode: ", 0,
    { { "auto", "instance / area" }, { "custom", "custom list" } },
    function() return BE.db.board.mode end,
    function(value) BE.db.board.mode = value; BE.Board.Changed() end,
    "What is accepted automatically: contracts of the place you are in, or the ones you checked."))
  menu.bottom = menu.bottom - 6
  entry("Open BetterEbon", "The window with all pages.", function()
    if not (window and window:IsShown()) then toggleWindow() end
  end)
  entry("Options", "Everything BetterEbon can show or do, to turn on and off.", opener("options"))
  entry("Open the Call Board", "The Hero's Call Board. Check contracts or whole areas right in its list.",
    function() BE.Dock.Open() end)
  entry("Open the skill tree", "The Soul Ash skill tree. Its search box also finds descriptions.", openTree)

  menu.status = UI.Text(menu, "GameFontDisableSmall")
  menu.status:SetPoint("TOPLEFT", 10, menu.bottom - 2)
  menu.status:SetSize(200, 24)
  menu.status:SetJustifyV("TOP")
  menu:SetHeight(48 - menu.bottom)
  UI.Version(menu)

  function menu:Update()
    local on = BE.Board.IsEnabled()
    self.auto:SetLabel("AutoHeroBoard: " .. (on and "|cff40ff40ON|r" or "|cffff6060OFF|r"))
    self.auto:SetSelected(on)
    self.mode:Sync()
    self.status:SetText(BE.Board.Status())
  end

  menu:HookScript("OnShow", menu.Update)
end

local function toggleMenu()
  if not menu then buildMenu() end
  if menu:IsShown() then return menu:Hide() end
  menu:ClearAllPoints()
  menu:SetPoint("TOPRIGHT", minimapButton, "BOTTOMLEFT", 8, 8)
  menu:Show()
end

-- ------------------------------------------------------ minimap button --

local function placeMinimapButton()
  local angle = math.rad(BE.db.minimap.angle)
  minimapButton:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * 80, math.sin(angle) * 80)
end

local function paintMinimapButton()
  if minimapButton then minimapButton.icon:SetDesaturated(not BE.Board.IsEnabled()) end
end

local function dragMinimapButton()
  local x, y = GetCursorPosition()
  local scale = Minimap:GetEffectiveScale()
  local cx, cy = Minimap:GetCenter()
  BE.db.minimap.angle = math.deg(math.atan2(y / scale - cy, x / scale - cx))
  placeMinimapButton()
end

local function toggleBoard()
  BE.Board.SetEnabled(not BE.Board.IsEnabled())
  BE.PrintState("AutoHeroBoard", BE.Board.IsEnabled(), "/be toggle")
end

local function buildMinimapButton()
  local button = CreateFrame("Button", "BetterEbonMinimapButton", Minimap)
  minimapButton = button
  button:SetSize(31, 31)
  button:SetFrameLevel(Minimap:GetFrameLevel() + 8)
  button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  button:RegisterForDrag("LeftButton")
  button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
  button.icon = button:CreateTexture(nil, "BACKGROUND")
  button.icon:SetTexture(UI.ICON)
  button.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  button.icon:SetSize(19, 19)
  button.icon:SetPoint("TOPLEFT", 7, -6)
  local border = button:CreateTexture(nil, "OVERLAY")
  border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
  border:SetSize(53, 53)
  border:SetPoint("TOPLEFT")
  button:SetScript("OnDragStart", function(self)
    if menu then menu:Hide() end
    self:SetScript("OnUpdate", dragMinimapButton)
  end)
  button:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
  button:SetScript("OnClick", function(_, mouse)
    GameTooltip:Hide()
    if IsShiftKeyDown() then
      toggleBoard()
    elseif mouse == "RightButton" then
      toggleMenu()
    else
      if menu then menu:Hide() end
      toggleWindow()
    end
  end)
  button:SetScript("OnEnter", function(self)
    if menu and menu:IsShown() then return end
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:SetText("BetterEbon", 1, 0.82, 0)
    GameTooltip:AddLine("AutoHeroBoard: " .. BE.Board.Status(), 1, 1, 1, true)
    UI.Hint("Click: open or close the window")
    UI.Hint("Right click: menu")
    UI.Hint("Shift click: turn AutoHeroBoard on or off")
    UI.Hint("Drag: move the button")
    GameTooltip:Show()
  end)
  button:SetScript("OnLeave", function() GameTooltip:Hide() end)
  placeMinimapButton()
  paintMinimapButton()
  UI.Show(button, not BE.db.minimap.hide)
end

-- ------------------------------------------------------ other windows --

-- Our icon in the windows that one of our pages belongs to. Those with a list beside them have theirs from there.
local function dockWindows()
  local function dock(frame, key, title, text, parent)
    if frame then UI.Dock(frame, title, text, "Click: open or close it", opener(key), parent) end
  end
  dock(EbonholdExtractionFrame, "plan", "Affix Plan",
    "Which piece of your gear should carry which affix. \"Engrave now\" engraves the plan here at the anvil.")

  if skillTreeFrame then
    dock(CollectionsJournal, "ranks", "Node Ranks",
      "What a node of the tree brings at any rank, and what it costs to get "
      .. "there. The page \"Colors\" of the same window is for the marks in the tree.", skillTreeFrame)
  end

  -- the server builds this one when it is opened for the first time
  local journal, docked = ProjectEbonhold.EchoJournal, false
  if type(journal) == "table" and type(journal.Show) == "function" then
    hooksecurefunc(journal, "Show", function()
      if docked or not ProjectEbonholdEchoJournal then return end
      docked = true
      BE.Safe(dock, CollectionsJournal or ProjectEbonholdEchoJournal, "echoes", "Echo Build",
        "Compares your run with an echo build, and lists the tomes it still needs.", ProjectEbonholdEchoJournal)
    end)
  end
end

-- --------------------------------------------------------------- start --

local COMMANDS = {
  toggle = toggleBoard,
  board = function() BE.Dock.Open() end,
  settings = opener("settings"),
  list = opener("custom"),
  abandon = opener("abandon"),
  summary = opener("summary"),
  mats = opener("summary"),
  affixes = opener("affixes"),
  plan = opener("plan"),
  copy = opener("copy"),
  echoes = opener("echoes"),
  draws = opener("draws"),
  friends = opener("friends"),
  stats = opener("stats"),
  chars = opener("characters"),
  characters = opener("characters"),
  bar = function() BE.Info.Toggle() end,
  info = opener("info"),
  quick = opener("quick"),
  contract = function() BE.Contract.Toggle() end,
  dungeons = function() BE.Limit.Toggle() end,
  portals = function() BE.Portals.Toggle() end,
  craft = function() BE.Craft.Toggle() end,
  vendor = function() BE.Vendor.Toggle() end,
  bank = function() BE.Pull.Toggle() end,
  tree = openTree,
  options = opener("options"),
  setup = function() BE.Setup.Open() end,
  colors = opener("colors"),
  ranks = opener("ranks"),
  update = function() BE.Update.ShowLink() end,
}

BE.OnReady(function()
  buildMinimapButton()
  dockWindows()

  BE.Board.onChange = function()
    BE.Once("panel.board", 0.1, function()
      paintMinimapButton()
      if menu and menu:IsShown() then menu:Update() end
      if currentPage == "settings" or currentPage == "custom" then pages[currentPage]:Refresh() end
      BE.Dock.Refresh()
      BE.Quick.Paint()
      if BE.Summary.UsesBoard() then BE.Summary.Refresh() end
    end)
  end

  SLASH_BETTEREBON1, SLASH_BETTEREBON2 = "/be", "/betterebon"
  SlashCmdList["BETTEREBON"] = function(text)
    local command = COMMANDS[lower(BE.Trim(text))]
    if command then command() else toggleWindow() end
  end
end)
