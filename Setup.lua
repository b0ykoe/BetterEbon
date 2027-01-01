-- BetterEbon - Setup: one window for two things. ROUTES lists the pages of both.
--   account   comes up by itself when BetterEbon runs on an account for the first time, and asks what shall be shown
--   twink     comes up once for each character that was never played with BetterEbon, unless the player has turned that off:
--             takes over the setup of another character, a template or a pasted code (ShareBuild.lua), and asks what shall go on by
--             itself while it levels. As long as something is chosen on its first page that was not imported, the button that goes
--             on imports it, and is called like that
-- The pages turn the same things on and off as the page "Options" (BE.Options in Panel.lua) and change nothing before a click.
-- Core.lua sees whether the account or the character is new. /be setup and /be new open them again.

local _, BE = ...
local UI, F = BE.UI, BE.Friends
local P = {}
BE.Setup = P

local ipairs = ipairs
local format, min, max = string.format, math.min, math.max

local WIDTH, HEIGHT = 824, 440
local HEAD = 86             -- above a page: its name, what it is for, and how far we are
local DELAY = 4             -- seconds after the login
local OPENS = "Click: open it, this window closes"

-- What the first page sets at once, by the names in BE.Options.
local SWITCHES = { "contract", "limit", "portals", "info", "craft", "vendor", "auction", "bank", "social" }
local PRESETS = {
  { "The essentials", "The bars for contracts and dungeons, and the lists beside bank, merchant, profession window, "
    .. "auction house and friends window.",
    { contract = true, limit = true, craft = true, vendor = true, auction = true, bank = true, social = true } },
  { "Everything", "Also the info bar at the edge of the screen, and an arrow to the nearest open Demonic Portal.",
    { contract = true, limit = true, portals = true, info = true, craft = true, vendor = true, auction = true,
      bank = true, social = true } },
  { "As little as possible", "No bars and no lists. You open what you need yourself, with /be or the button at the "
    .. "minimap.", {} },
}

local window
local steps                 -- the route that is open, see ROUTES
local pages, current = {}, nil         -- pages: [step] = its page
local ready = false         -- whether the button that goes on imports what is chosen on this page

local function state() return BE.db.setup end

-- ------------------------------------------------------------- presets --

local function isOn(key) return BE.Options[key][3]() and true or false end

local function matches(preset)
  for _, key in ipairs(SWITCHES) do
    if isOn(key) ~= (preset[key] or false) then return false end
  end
  return true
end

local function apply(preset)
  for _, key in ipairs(SWITCHES) do
    local on = preset[key] or false
    if isOn(key) ~= on then BE.Options[key][4](on) end
  end
end

-- --------------------------------------------------------------- pages --

local function buildWelcome()
  local page = UI.Page(window, HEAD, 2)
  page:Status(4):SetText("BetterEbon helps with the contracts of the Hero's Call Board, dungeons, Demonic Portals, "
    .. "crafting, affixes, the skill tree and all your characters.\nPick what comes closest to what you want. The next "
    .. "steps show what it turns on, and every part of it can be changed there and later.")
  page:Heading("How much do you want to see?")
  for _, preset in ipairs(PRESETS) do
    page:Put(UI.Option(page, preset[1], preset[2], function() return matches(preset[3]) end, function()
      apply(preset[3])
      page:Sync()
    end), 2)
    page:Break(UI.OPTION + 4 - UI.LINE)
  end
  page:Status(2, "GameFontDisableSmall"):SetText("None of them is checked once you have changed something on the next "
    .. "pages. A click on one sets these bars and lists again, and leaves everything else alone.")
  return page
end

local function buildScreen()
  local page, o = UI.Page(window, HEAD, 2), BE.Options
  UI.Cards(page, 1, {
    { "On the screen", o.contract, o.limit, o.portals, o.info,
      { "Info bar at the lower edge", "Off: at the upper edge.", BE.Info.IsBottom, BE.Info.SetBottom,
        "Everything else on the screen makes room for the info bar, at either edge." }, o.side },
  })
  UI.Cards(page, 2, { { "Map, chat and tooltips", o.minimap, o.map, o.chat, o.prices, o.updates } })
  return page
end

local function buildLists()
  local page, o = UI.Page(window, HEAD, 2), BE.Options
  UI.Cards(page, 1, { { "Lists beside other windows", o.craft, o.vendor, o.auction, o.bank, o.social } })
  UI.Cards(page, 2, {
    { "Hero's Call Board",
      { "AutoHeroBoard", "Accepts and turns in the contracts of the place you are in.", BE.Board.IsEnabled,
        BE.Board.SetEnabled, "Works next to a Hero's Call Board, or anywhere once you own the Toolbelt's Call Board. "
          .. "Contracts that cost gold are never touched. Its rules are on the page \"AutoHeroBoard\". /be toggle turns "
          .. "it on or off." } },
    { "Skill tree", o.search, o.ranks },
  })
  return page
end

local function buildFriends()
  local page = UI.Page(window, HEAD, 2)
  page:Heading("What shall your friends call you?")
  local box = UI.EditBox(page, 0, "Your name, or leave it empty", function() end)
  local function save() F.SetMyName(box:GetText()) end
  box:SetMaxLetters(24)
  box:SetScript("OnEscapePressed", box.ClearFocus)       -- it must not empty the name
  box:SetScript("OnEditFocusLost", save)
  page:Put(box)
  page:Put(UI.Check(page, "Others can find and add me by it", F.Findable, F.SetFindable,
    "Whoever types it under \"Add\" while you are online sees the character you play, and can ask to be your friend."))
  page:Status(2):SetText("Linked friends see it on every character of yours, and so does whoever you add. Empty: they "
    .. "see the character they have added. The name of your account is never used.")

  page:Heading("Who is a friend?")
  page:Status(3):SetText("BetterEbon keeps one friends list for all your characters. Friends who use it as well and have "
    .. "you in their list are linked with you: you see each other on every character, with level, class and zone. "
    .. "Nobody else is told about your other characters.")
  local import = page:Put(UI.Button(page, "Add from this character's friends list", 0, F.Import))
  UI.Tip(import, "Add from this character's friends list", "Adds everybody on the game's own friends list of this character. That list "
    .. "stays as it is. Those who have BetterEbon and you in their list are linked with you.", "Click: add all of them")
  page:Put(UI.Check(page, "Tell me who is online", F.Notify, F.SetNotify,
    "A line in the chat when a linked friend comes online, and one after your login with everybody who is."))

  function page:Refresh()
    self:Sync()
    box:SetText(F.MyName() or "")
    box:SetCursorPosition(0)
  end
  function page:OnClose()
    box:ClearFocus()
    save()
  end
  return page
end

local function buildReady()
  local page = UI.Page(window, HEAD, 2)
  page:Heading("Where to find it")
  page:Status(4):SetText("/be or the button at the minimap opens BetterEbon, a right click on that button a small "
    .. "menu. Our icon beside the cross of a window of the game shows or hides what BetterEbon adds there.\n"
    .. "The gear at the top of our windows and bars leads to all options. Point at anything to read what it does.")
  page:Heading("Your other characters")
  page:Status(2):SetText("Log in once with each of them and open its bank. Then the page \"Characters\" shows what it "
    .. "has, and the lists for your quests know which materials lie on another character.")
  page:Heading("Builds")
  page:Status(2):SetText("BetterEbon can follow a build for talents, echoes, affixes and action bars, on this character and on "
    .. "every new one. \"Set up this character\" takes one over from a code; each has a page of its own as well.")
  page:Heading("Go on with")
  local function opener(key)
    return function()
      window:Hide()
      BE.OpenPage(key)
    end
  end
  UI.Tip(page:Put(UI.Button(page, "Set up this character", 0, function() P.Open("twink") end)), "Set up this character", "Takes "
    .. "over builds, affix wishes, waystones and bars from another character of yours, a template or a code.", "Click: go on with it")
  UI.Tip(page:Put(UI.Button(page, "All options", 0, opener("options"))), "All options", "Everything BetterEbon can show or do, to "
    .. "turn on and off.", OPENS)
  return page
end

-- ---------------------------------------------------- a new character --

local function paintNext()
  local last = current == #steps
  local label = ready and "Import and go on" or last and "Done" or "Next"
  window.next:SetLabel(label)
  if ready then
    UI.Tip(window.next, label, "Takes over every part that is checked in the list, each does what its row says. It asks before it "
      .. "changes your bars.\n\nTo go on without it, choose \"a pasted code\" at \"From\" and leave the box empty.",
      "Click: import what is checked, and one step on")
  else
    UI.Tip(window.next, label, "What you have chosen is saved already.", last and "Click: close this window" or "Click: one step on")
  end
end

local function buildBuilds()
  return BE.Share.BuildImport(window, HEAD, function(now)
    ready = now and true or false
    paintNext()
  end)
end

local function buildLeveling()
  local page, o = UI.Page(window, HEAD, 2), BE.Options
  local left = UI.Cards(page, 1, { { "At the side of the screen", o.side }, { "By itself", o.always, o.follow } })
  local right = UI.Cards(page, 2, { { "Echo choices", o.bans, o.stray }, { "Bars", o.contract } })
  page.y = min(left, right)
  page:Status(3):SetText(BE.Always.RULES .. " Without it, the Twink helper has a button for each next step.")
  return page
end

local function buildReadyTwink()
  local page = UI.Page(window, HEAD, 3)
  page:Heading("Where to find it")
  page:Status(4):SetText("The Twink helper in the small window at the side says what is left to do: talents, echoes, banishes, "
    .. "affixes and bars. Its other tabs have your waystones, the raids and your setups. /be side shows and hides it.\n"
    .. "\"Load action bars\" fills new spells and ranks into your bars. What waits for a spell comes by itself.")
  page:Heading("Without a build yet?")
  page:Status(2):SetText("Paste a link of the talent calculator, or a code of the Echo Journal. An echo build is there for all "
    .. "of your characters of the class.")
  for _, part in ipairs({ { "Talents", "talents", "For a link of the talent calculator. Your free points follow it." },
      { "Echo Build", "echoes", "For a code of the Echo Journal. It compares your run with that build." },
      { "Action Bars", "bars", "Templates of your bars, to save them and to put them on." },
      { "Affix Plan", "plan", "Which learned affix belongs on which piece you wear, with your wishlist." },
      { "Export / Import", "share", "One code or template for the whole setup of a character." },
      { "All options", "options", "Everything BetterEbon can show or do, to turn on and off." } }) do
    UI.Tip(page:Put(UI.Button(page, part[1], 0, function()
      window:Hide()
      BE.OpenPage(part[2])
    end)), part[1], part[3], OPENS)
  end
  page:Heading("The next new character")
  page:Put(UI.Check(page, "Ask again when I log in with a new character", BE.Options.asks[3], BE.Options.asks[4],
    BE.Options.asks[5]), 3)
  return page
end

-- { name, what it is for, what builds it }
local ROUTES = {
  account = {
    { "Welcome to BetterEbon", "A few questions, and it looks the way you want it. Nothing here is final.", buildWelcome },
    { "On your screen", "What is there while you play. Point at a card to read more about it.", buildScreen },
    { "Quests and lists", "What comes up beside the windows of the game, and what happens by itself.", buildLists },
    { "Friends", "One list for all your characters.", buildFriends },
    { "All set", "That is all. /be setup opens these pages again.", buildReady },
  },
  twink = {
    { "A new character", "Takes over the builds you have already, so that it can start at once. Leave out what you do not want.",
      buildBuilds },
    { "While it levels", "What helps on the way, for this character only. Point at a card to read more about it.", buildLeveling },
    { "All set", "That is all. /be new opens these pages again.", buildReadyTwink },
  },
}

-- -------------------------------------------------------------- window --

local function leave()
  local page = current and pages[steps[current]]
  current = nil
  if not page then return end
  if page.OnClose then page:OnClose() end
  page:Hide()
end

local function go(number)
  leave()
  current, steps.last = number, number
  if steps == ROUTES.account then state().step = number end
  local info = steps[number]
  if not pages[info] then pages[info] = info[3]() end
  window.heading:SetText(info[1])
  window.about:SetText(info[2])
  window.count:SetText(format("Step %d of %d", number, #steps))
  local width = (window.inner - (#steps - 1) * UI.GAP) / #steps
  for i, part in ipairs(window.parts) do
    UI.Show(part, i <= #steps)
    part:SetPoint("TOPLEFT", UI.PAD + (i - 1) * (width + UI.GAP), -74)
    part:SetSize(width, 3)
    if i <= number then
      part:SetTexture(UI.ACCENT[1], UI.ACCENT[2], UI.ACCENT[3], 1)
    else
      part:SetTexture(1, 1, 1, 0.12)
    end
  end
  local first = number == 1
  window.back:SetLabel(first and "Skip" or "Back")
  UI.Tip(window.back, first and "Skip" or "Back", first and "You can answer these questions later, the lower edge of this window says "
    .. "how to open it again." or "The step before. What you have chosen stays.", first and "Click: close this window"
    or "Click: one step back")
  ready = false                        -- the page says it, if it has something to import
  paintNext()
  local page = pages[info]
  page:Show()
  if page.Refresh then page:Refresh() else page:Sync() end
end

-- Hidden by its cross, by Escape or by a button: it is answered. With the whole screen, by Alt+Z: it is not.
local function onHide(self)
  local early, twink = current and current < #steps, steps == ROUTES.twink
  leave()
  if self:IsShown() then return end
  steps.last = nil
  state().new[BE.me] = nil             -- who has seen the one for the account knows the way to the other
  if not twink then state().open, state().step = false, early and state().step or 1 end
  if early then BE.Print(format("|cffffd100/be %s|r opens the setup again.", twink and "new" or "setup")) end
end

local function build()
  window = UI.Window("BetterEbonSetup", "BetterEbon setup", WIDTH, HEIGHT, "/be setup opens the first questions again, /be new "
    .. "those for a new character.")
  window.gear:Hide()
  window.foot = UI.FOOT + UI.LINE + 4
  window.heading = UI.Text(window, "GameFontNormalLarge")
  window.heading:SetPoint("TOPLEFT", UI.PAD, -38)
  window.about = UI.Text(window, "GameFontHighlightSmall")
  window.about:SetPoint("TOPLEFT", UI.PAD, -57)
  window.about:SetTextColor(0.68, 0.68, 0.72)
  window.count = UI.Text(window, "GameFontDisableSmall", "RIGHT")
  window.count:SetPoint("TOPRIGHT", -UI.PAD, -57)

  window.parts = {}
  for i = 1, max(#ROUTES.account, #ROUTES.twink) do window.parts[i] = window:CreateTexture(nil, "ARTWORK") end

  window.next = UI.Button(window, "", 110, function()
    if ready then pages[steps[current]]:Import() end
    if current < #steps then go(current + 1) else window:Hide() end
  end)
  window.next:SetPoint("BOTTOMRIGHT", -UI.PAD, UI.FOOT)
  window.next:SetSelected(true)
  window.back = UI.Button(window, "", 110, function()
    if current > 1 then go(current - 1) else window:Hide() end
  end)
  window.back:SetPoint("RIGHT", window.next, "LEFT", -UI.GAP, 0)

  -- also after Alt+Z, which hides the whole screen: it goes on where it was
  window:SetScript("OnShow", function() go(min(steps.last or steps == ROUTES.account and state().step or 1, #steps)) end)
  window:SetScript("OnHide", onHide)
end

-- route: "account" | "twink"
function P.Open(route)
  if BetterEbonWindow then BetterEbonWindow:Hide() end
  if not window then build() end
  leave()
  -- its last page leads to the other route
  if window:IsShown() and steps == ROUTES.account then state().open, state().step = false, 1 end
  steps = ROUTES[route or "account"]
  steps.last = nil
  if window:IsShown() then go(1) else window:Show() end
  window:Raise()
end

-- --------------------------------------------------------------- start --

-- Not in the middle of a fight.
local function start()
  if InCombatLockdown() then return BE.On("PLAYER_REGEN_ENABLED", start) end
  BE.Off("PLAYER_REGEN_ENABLED", start)
  P.Open(state().open and "account" or "twink")
end

BE.OnReady(function()
  if state().open or state().twinks and state().new[BE.me] then BE.After("setup.open", DELAY, start) end
end)
