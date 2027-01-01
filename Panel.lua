-- BetterEbon - the window with every page (/be), the minimap button with its small menu, the slash commands, and our
-- icon in the windows of the game and the server that one of the pages belongs to.
-- TOPICS lists what is at the left side, and the pages of each topic with what builds them. More than one page is a row of
-- tabs above them. Every page is reached by a slash command as well.

local _, BE = ...
local UI = BE.UI

local ipairs, pairs, min = ipairs, pairs, math.min
local lower = string.lower

local WIDTH, HEIGHT = 976, 712     -- as high as the cards for the info bar need
local NAV = 150                   -- the topics at the left side
local HEAD = 52                   -- of a page: the name of its topic and what it is for
local TABS = UI.LINE + 6          -- the tabs below that, if its topic has more than one page
local window, area, nav           -- area: what is right of the topics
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
local DIM = "|cff9e9ea8"         -- of what there is to know beside the cards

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
    clean = { "Sell button", "Merchant: sells what you have marked for it, with one click.", BE.Clean.IsEnabled,
      BE.Clean.SetEnabled, "Stands below the merchant's window and says how many stacks that are. You mark them on the page "
        .. "\"Clean Up Bags\" (/be clean)." },
    auction = { "Auction list", "Auction house: what you need, buying, selling and prices.", BE.Summary.IsEnabled,
      BE.Summary.SetEnabled, "What your quests need, affixes and tomes beside the auction house. \"Buy\" shops up to an "
        .. "amount or a gold limit, \"Sell\" fills in stacks and prices, \"Scan prices\" looks many items up. Every purchase "
        .. "and every item you post takes a click. /be auction turns it on or off." },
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
    side = { "Side window", "Twink helper, waystones, raids, setups and messages.", BE.Side.IsShown,
      function(on) BE.Side.SetShown(on) end, "A small window with tabs: what is left to do for this character, the waystones of "
        .. "your Toolbelt with your notes, the way to each raid, setups to load again, and messages with notes about players. It "
        .. "comes up by itself for every character below level 80, until you close it there. /be side shows and hides it." },
    sideNames = { "Names on its tabs", "Off: icons only, with the names in their tooltips.", BE.Side.HasNames, BE.Side.SetNames,
      "The button \"Aa\" beside the tabs of the side window does the same." },
    frames = { "Light up who is in", "The party or raid frame of whoever is inside already glows.", BE.Inside.Lights,
      BE.Inside.SetLights, "For a raid or dungeon your group goes to. The frames glow until everybody is in, but not while you "
        .. "fight, and your screen says when the last one came in. The side window has the same as a list, on its tab \"Raids\". "
        .. "The color is on the tab \"Colors\". In a group, all of them glow for a moment when you turn it on, to show you how." },
    paid = { "\"Paid\" above heads", "On the nameplate of whoever you have marked as paid.", BE.PaidMark.IsOn, BE.PaidMark.SetOn,
      "You mark them in the side window, on its tab \"Raids\" or \"Messages\", or on the page \"Messages & Notes\". Only you see it. "
        .. BE.PaidMark.TEXT },
    asks = { "Ask on a new character", "The setup comes up when you log in with one.", function() return BE.db.setup.twinks end,
      function(on) BE.db.setup.twinks = on end, "Takes over the builds of another character, and asks what shall go on by itself. "
        .. "Once for each character. /be new opens it at any time." },
    always = { "Always on: talents", "Every new point goes into your talent build.", BE.Always.IsOn, BE.Always.SetAll,
      BE.Always.TEXT .. " /be always does the same." .. BE.Always.RISK },
    bans = { "Auto banish", "Bans echoes that come up often and are not in your build.", BE.Draws.BansItself,
      BE.Draws.SetBansItself, BE.Draws.BAN_TEXT .. BE.Always.RISK },
    follow = { "Bars follow their template", "New spells go to their button, and come off any other.", BE.Bars.IsFollowing,
      BE.Bars.SetFollowing, BE.Bars.FOLLOW_TEXT .. " The box beside \"Action bars\" in the Twink helper does the same." },
    stray = { "Auto: best card when nothing fits", "\"Match run\" takes a card your build does not need, too.",
      BE.Match.TakesStray, BE.Match.SetTakesStray, "For leveling: \"Auto\" does not wait for you "
        .. "when your build needs none of the cards, but takes the one of the highest quality. The bar has the same box." },
    souvenir = { "Auto: decide about souvenirs", "Keeps one your build needs, gives up any other.", BE.Match.TakesSouvenirs,
      BE.Match.SetTakesSouvenirs, BE.Match.SOUVENIR_TEXT },
    spec = { "Auto: choose the specialization", "Takes the one your build needs the most echoes of.", BE.Match.TakesSpec,
      BE.Match.SetTakesSpec, BE.Match.SPEC_TEXT },
    early = { "Prepare it after the login", "So the tree is not empty when you open it for the first time.", earlyGet, earlySet,
      "Builds the tree in the background. Used at the next login." },
  }
end
BE.Options = listOptions()

local function buildOptionsPage(top)
  local page, o = UI.Page(area, top, 2), BE.Options
  local bottom = cards(page, 1, {
    { "Bars on the screen", o.contract, o.limit, o.check, o.tell, o.portals, o.info },
  })
  cards(page, 2, {
    { "Map, chat and tooltips", o.minimap, o.map, o.chat, o.prices, o.friends, o.updates },
    { "While you level", o.always },
  })
  page:Below(bottom - 4)
  UI.Tip(page:Put(UI.Button(page, "Open the setup", 0, function() BE.Setup.Open() end)), "Open the setup", "The questions "
    .. "BetterEbon asks when it runs on an account for the first time. /be setup opens them, too.", "Click: open them")
  page.Refresh = page.Sync
  return page
end

local function buildWindowsPage(top)
  local page, o = UI.Page(area, top, 2), BE.Options
  cards(page, 1, {
    { "Lists beside other windows", o.craft, o.vendor, o.clean, o.auction, o.bank, o.social },
    { "At the side of the screen", o.side, o.sideNames },
  })
  cards(page, 2, {
    { "Skill tree", o.search, o.texts, o.results, o.ranks, o.early },
    { "Your group", o.frames, o.paid },
  })
  page.Refresh = page.Sync
  return page
end

local function buildTwinkPage(top)
  local page, o = UI.Page(area, top, 2), BE.Options
  local left = cards(page, 1, {
    { "At the side of the screen", o.side },
    { "A new character", o.asks },
    { "Action bars", o.follow },
  })
  local right = cards(page, 2, {
    { "By itself, for this character", o.always },
    { "Echo choices", o.bans, o.stray, o.souvenir, o.spec },
  })
  page:Below(min(left, right) - 4)
  UI.Tip(page:Put(UI.Button(page, "Set up this character", 0, function() BE.Setup.Open("twink") end)), "Set up this character",
    "Takes over echoes, banish list, talents, affix wishes, waystones and bars from another character of yours, a template or a "
      .. "code. It shows first what each part does. /be new opens it, too.", "Click: open it")
  UI.Tip(page:Put(UI.Button(page, "Load action bars", 0, function() BE.Bars.Load() end)), "Load action bars", BE.Bars.LOAD_TEXT,
    "Click: load them")
  page:Break(6)
  page:Status(2):SetText(DIM .. BE.Always.RULES .. " Without it, the Twink helper has a button for each next step.|r")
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

local function buildQuickPage(top)
  local page = UI.Page(area, top, 3)
  local function group(name) return groupOf(BE.Quick, BE.Quick.ACTIONS, name) end
  cards(page, 1, { group("Toolbelt") })
  cards(page, 2, { group("Windows") })
  local bottom = cards(page, 3, {
    { "Info bar",
      { "Show the info bar", "The buttons are at its left end.", BE.Info.IsEnabled, BE.Info.SetEnabled,
        "The buttons are a part of the info bar. What else it shows is on the tab \"Values\"." } },
    group("Actions"),
  })
  remark(page, bottom, "What sells or resets something asks first: the first click makes its icon yellow, a second one "
    .. "there does it.\n\nThe parts of the Toolbelt are only on the bar if your character owns them.", 3)
  page.Refresh = page.Sync
  return page
end

local function buildInfoPage(top)
  local page = UI.Page(area, top, 3)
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
local function buildColorsPage(top)
  local page = UI.Page(area, top, 2)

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
    { "Your group",
      { "Is in already", "Name in the side window, party and raid frame.", nil, nil, nil, "inside" },
      { "Has paid", "\"Paid\" above the head of whoever you have marked.", BE.PaidMark.IsOn, BE.PaidMark.SetOn,
        BE.PaidMark.TEXT, "paid" },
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
      { "Raids in the chat", "Messages that name a raid you have picked, and that raid in the list of the waystones.", nil, nil, nil, "raidchat" },
    },
  })

  page:Below(bottom - 4)
  local reset = page:Put(UI.Button(page, "Default colors", 0, function()
    for key in pairs(BE.COLORS) do BE.SetColor(key, nil) end
  end))
  UI.Tip(reset, "Default colors", "Takes back every color you have chosen. What is turned on or off stays.",
    "Click: take them back")
  page:Break()
  remark(page, page.y, "A node has only one ring. If several of these fit, the upper one counts. "
    .. "Click the square of a card to choose its color.")
  page.Refresh = page.Sync
  return page
end

-- -------------------------------------------------------------- window --

local function from(part, build)
  return function(top) return BE[part][build or "BuildPage"](area, top) end
end

local ICONS = "Interface\\Icons\\"

-- The topics: a name, an icon, a group only with its first topic, and the pages. A page: { key, what it is for, build(top), the
-- name of its tab where a topic has more than one }.
local TOPICS = {
  { name = "Quest Summary", icon = UI.ICON, group = "Quests",
    { "summary", "The items and materials your quests still need, and where to get them.", from("Summary") } },
  { name = "AutoHeroBoard", icon = ICONS .. "INV_Misc_StoneTablet_05",
    { "settings", "Accepts contracts and turns them in, by the rules you set here.", from("Dock", "BuildSettings"), "Rules" },
    { "custom", "Check the contracts AutoHeroBoard should take while its mode is Custom.", from("Dock", "BuildCustom"),
      "Custom List" } },
  { name = "Mass Abandon", icon = "Interface\\RaidFrame\\ReadyCheck-NotReady",
    { "abandon", "Check single quests, or the box of an area for all of its quests, and abandon them together.",
      from("Abandon") } },

  { name = "Twink Helper", icon = ICONS .. "XP_Icon", group = "Character",
    { "twink", "Everything for a character that levels: its builds, its bars, and what goes on by itself.", buildTwinkPage } },
  { name = "Talents", icon = ICONS .. "Ability_Marksmanship",
    { "talents", "Paste a link of the talent calculator, and learn your talents by it.", from("Talents") } },
  { name = "Echoes", icon = ICONS .. "INV_Misc_Rune_01",
    { "echoes", "Paste an echo build, and see what your run and your tomes still miss.", from("Echoes"), "Echo Build" },
    { "draws", "How often you were offered each echo, to know what is worth a banish.", from("Draws"), "Echo Draws" } },
  { name = "Affixes", icon = ICONS .. "Trade_Engraving",
    { "affixes", "The affixes you have not learned yet. Click one to search the auction house for it.", from("Affixes"),
      "To Learn" },
    { "plan", "Which piece of your gear should carry which affix, and what to learn next.", from("Plan"), "Affix Plan" },
    { "copy", "Puts affixes you have learned on spare gear in your bags, to trade it.", from("Copy"), "Copy Affixes" } },
  { name = "Action Bars", icon = ICONS .. "INV_Misc_Book_09",
    { "bars", "Keep your bars as a template and put it on another character. What you have not learned yet follows by itself.",
      from("Bars") } },
  { name = "Clean Up Bags", icon = ICONS .. "INV_Misc_Bag_10",
    { "clean", "Mark what you do not need. At a merchant one click sells all of it, now and whenever you find it again.",
      from("Clean"), "Sell" },
    { "destroy", "For what no merchant buys, and to make room. Mark it, and one click destroys all of it after a last look at the list.",
      from("Clean", "BuildDestroy"), "Destroy" },
    { "breakdown", "Mark herbs, ore and gear. One button mills, prospects and disenchants them, one click or turn of the mouse wheel each.",
      from("Clean", "BuildBreak"), "Break Down" } },
  { name = "Waystones", icon = ICONS .. "Spell_Arcane_PortalDalaran",
    { "ways", "The places of your Toolbelt. Click one to travel there, and note what it is good for.", from("Ways"), "Toolbelt" },
    { "raids", "One click to each raid, and one to announce it to your group. Pick some, and messages that name them stand out in the chat.", from("RaidWays"),
      "Raids" } },

  { name = "Characters", icon = ICONS .. "INV_Misc_GroupLooking", group = "Account",
    { "characters", "All your characters: gear, gold, offerings, raids, bags and banks, and your own notes.",
      from("CharactersPage") } },
  { name = "Statistics", icon = ICONS .. "INV_Misc_Spyglass_03",
    { "stats", "What you earn, how long it takes, and what is worth your time.", from("StatsPage") } },
  { name = "Friends", icon = ICONS .. "INV_ValentinesCard01",
    { "friends", "One friends list for all your characters. Click a friend to whisper.", from("FriendsPage") } },
  { name = "Node Ranks", icon = ICONS .. "inv_soulash",
    { "ranks", "What a node of the skill tree brings at any rank, what it costs to get there, and how many raids pay for it.",
      from("Ranks") } },
  { name = "Messages & Notes", icon = ICONS .. "INV_Misc_Note_01",
    { "messages", "Messages for the chat, one click each: ads for a channel, and what your raid or party has to know.",
      from("Messages"), "Messages" },
    { "notes", "The players you take along: a note for each, and who has paid. Click a name to whisper.",
      from("Messages", "BuildNotes"), "Player Notes" } },

  { name = "Options", icon = ICONS .. "INV_Misc_Gear_01", group = "BetterEbon",
    { "options", "Click a card to turn it on or off, point at it to read more.", buildOptionsPage, "General" },
    { "windows", "What BetterEbon adds to other windows. Click a card to turn it on or off, point at it to read more.",
      buildWindowsPage, "Windows" },
    { "colors", "What is marked, and in which color. Click a card to turn it on or off, and its square to choose the color.",
      buildColorsPage, "Colors" } },
  { name = "Info Bar", icon = ICONS .. "INV_Misc_PocketWatch_01",
    { "info", "Click a card to choose what the bar shows. Drag a value along the bar to move it, right click the bar to come here.",
      buildInfoPage, "Values" },
    { "quick", "Icons at the left end of the info bar, one click for each. Click a card to choose what is there.",
      buildQuickPage, "Quick Buttons" } },
  { name = "Export / Import", icon = ICONS .. "INV_Scroll_03",
    { "share", "Your setup as one code or as a template: echoes, banish list, talents, affix wishes, waystones and bars.",
      from("Share"), "Export" },
    { "import", "From a code, a template or another character of yours. You see what each part will do before anything changes.",
      from("Share", "BuildImport"), "Import" },
    { "templates", "All setups you have saved, for all of your characters. Click one to see what is in it.",
      from("Share", "BuildManage"), "Templates" } },
}

local byKey, byName = {}, {}       -- the pages, the topics
for _, topic in ipairs(TOPICS) do
  byName[topic.name] = topic
  for number, info in ipairs(topic) do
    byKey[info[1]] = info
    info.topic, info.number = topic, number
  end
end

local function closePage()
  local page = currentPage and pages[currentPage]
  currentPage = nil
  if page then
    page:Hide()
    if page.OnClose then page:OnClose() end
  end
end

local openPage

-- Shows the tabs of this page's topic, if it has any, and hides those of the others.
local function showTabs(info)
  local topic = info.topic
  for _, other in ipairs(TOPICS) do
    if other.strip then UI.Show(other.strip, other == topic) end
  end
  if #topic == 1 then return end
  if not topic.strip then
    local labels = {}
    for i, page in ipairs(topic) do labels[i] = page[4] end
    topic.strip = CreateFrame("Frame", nil, area)
    topic.strip:SetAllPoints()
    topic.tabs = UI.Tabs(topic.strip, HEAD, area.inner, labels, function(number) openPage(topic[number][1]) end)
  end
  topic.tabs:Select(info.number)
end

function openPage(key)
  if currentPage == key then return end
  closePage()
  local info = byKey[key]
  local topic = info.topic
  if not pages[key] then pages[key] = info[3](#topic > 1 and HEAD + TABS or HEAD) end
  currentPage = key
  window.last, topic.last = key, key
  nav:Select(topic.name)
  window.options:SetSelected(topic.name == "Options")
  showTabs(info)
  area.name:SetText(topic.name)
  area.about:SetText(info[2])
  local page = pages[key]
  page:Show()
  if page.OnOpen then page:OnOpen() end
  page:Refresh()
end

-- A topic comes up with the tab it had last.
local function openTopic(name)
  local topic = byName[name]
  openPage(topic.last or topic[1][1])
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
  local names = {}
  for i, topic in ipairs(TOPICS) do names[i] = { topic.name, topic.name, topic.group, topic.icon } end
  nav = UI.Nav(window, NAV, 29, names, openTopic)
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
  window:SetScript("OnShow", function(self) openPage(self.last or "summary") end)
  window:SetScript("OnHide", closePage)
end

-- Without a page: open on the last one, or close.
local function toggleWindow(key)
  if not window then buildWindow() end
  if window:IsShown() and (not key or key == currentPage) then return window:Hide() end
  if key then window.last = key end
  if window:IsShown() then openPage(key) else window:Show() end
end

BE.TogglePage = toggleWindow           -- for icons: a second click closes it again

function BE.OpenPage(key)
  if not window then buildWindow() end
  window.last = key
  if not window:IsShown() then window:Show() elseif key ~= currentPage then openPage(key) end
  window:Raise()
end

-- For /be <key>, and for our icon in a window that has a page of its own here.
local function opener(key) return function() toggleWindow(key) end end

-- ---------------------------------------------------------------- menu --

local function openTree()
  if type(SetCollectionsJournalShown) == "function" then SetCollectionsJournalShown(true, 2) end
end

local function buildMenu()
  menu = UI.Menu("BetterEbonMenu", "BetterEbon", 220)
  local function entry(label, tip, hint, open)
    UI.Tip(menu:Put(UI.Button(menu, label, 0, function()
      menu:Hide()
      open()
    end)), label, tip, hint)
  end

  menu.auto = menu:Put(UI.Button(menu, "", 0, function() BE.Board.SetEnabled(not BE.Board.IsEnabled()) end))
  UI.Tip(menu.auto, "AutoHeroBoard", "Accepts and turns in Hero's Call Board contracts by your settings.",
    "Click: turn it on or off")
  menu.mode = menu:Put(UI.Choice(menu, "Mode: ", 0,
    { { "auto", "instance / area" }, { "custom", "custom list" } },
    function() return BE.db.board.mode end,
    function(value) BE.db.board.mode = value; BE.Board.Changed() end,
    "What is accepted automatically: contracts of the place you are in, or the ones you checked."))
  menu.always = menu:Put(UI.Button(menu, "", 0, function()
    BE.Always.Toggle()
    menu:Update()
  end))
  UI.Tip(menu.always, "Always on", BE.Always.TEXT .. BE.Always.RISK, "Click: turn it on or off")
  function menu.always:tipMore()
    GameTooltip:AddLine(" ")
    BE.Always.Fill(GameTooltip)
  end
  menu.side = menu:Put(UI.Button(menu, "", 0, function()
    BE.Side.SetShown(not BE.Side.IsShown())
    menu:Update()
  end))
  UI.Tip(menu.side, "Side window", "A small window with tabs: what is left to do for this character, your waystones, the raids, "
    .. "setups to load again, and messages with notes about players.", "Click: show or hide it")
  menu.bottom = menu.bottom - 6
  entry("Load action bars", BE.Bars.LOAD_TEXT, "Click: load them", function() BE.Bars.Load() end)
  entry("Open the Call Board", "The Hero's Call Board. Check contracts or whole areas right in its list.",
    "Click: open it", function() BE.Dock.Open() end)
  entry("Open the skill tree", "The Soul Ash skill tree. Its search box also finds descriptions.", "Click: open it", openTree)
  menu.bottom = menu.bottom - 6
  entry("Open BetterEbon", "The window with all pages.", "Click: open it", function()
    if not (window and window:IsShown()) then toggleWindow() end
  end)
  entry("Options", "Everything BetterEbon can show or do, to turn on and off.", "Click: open the options", opener("options"))

  menu.status = UI.Text(menu, "GameFontDisableSmall")
  menu.status:SetPoint("TOPLEFT", 8, menu.bottom - 2)
  menu.status:SetSize(204, 24)
  menu.status:SetJustifyV("TOP")
  menu:SetHeight(48 - menu.bottom)
  UI.Version(menu):SetPoint("BOTTOMLEFT", 8, 6)          -- below the edge of the buttons

  function menu:Update()
    local on = BE.Board.IsEnabled()
    self.auto:SetLabel("AutoHeroBoard: " .. (on and "|cff40ff40ON|r" or "|cffff6060OFF|r"))
    self.auto:SetSelected(on)
    self.mode:Sync()
    local always = BE.Always.IsOn()
    self.always:SetLabel("Always on: " .. (always and "|cff40ff40ON|r" or "|cffff6060OFF|r"))
    self.always:SetSelected(always)
    local shown = BE.Side.IsShown()
    self.side:SetLabel("Side window: " .. (shown and "|cff40ff40ON|r" or "|cffff6060OFF|r"))
    self.side:SetSelected(shown)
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
  dock(EbonholdTalentFrame, "talents", "Talents",
    "Learns your talents by a link of the talent calculator on project-ebonhold.com.")

  if skillTreeFrame then
    dock(CollectionsJournal, "ranks", "Node Ranks",
      "What a node of the tree brings at any rank, and what it costs to get "
      .. "there. The colors of the marks in the tree are under \"Options\".", skillTreeFrame)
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
  clean = opener("clean"),
  sell = opener("clean"),
  destroy = opener("destroy"),
  breakdown = opener("breakdown"),
  mill = opener("breakdown"),
  prospect = opener("breakdown"),
  disenchant = opener("breakdown"),
  talents = opener("talents"),
  bars = opener("bars"),
  share = opener("share"),
  export = opener("share"),
  import = opener("import"),
  templates = opener("templates"),
  always = function() BE.Always.Toggle() end,
  side = function() BE.Side.Toggle() end,
  twink = function() BE.Side.Toggle("twink") end,
  load = function() BE.Bars.Load() end,
  waystones = function() BE.Side.Toggle("ways") end,
  ways = function() BE.Side.Toggle("ways") end,
  messages = function() BE.Side.Toggle("messages") end,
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
  auction = function() BE.Summary.Toggle() end,
  bank = function() BE.Pull.Toggle() end,
  tree = openTree,
  options = opener("options"),
  setup = function() BE.Setup.Open() end,
  new = function() BE.Setup.Open("twink") end,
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
