-- BetterEbon - Setup: the window that comes up by itself when BetterEbon runs on an account for the first time, and asks
-- what shall be shown. STEPS lists its pages. They turn the same things on and off as the page "Options" (BE.Options in
-- Panel.lua) and change nothing before a click. Core.lua sees that the account is new. /be setup opens it again.

local _, BE = ...
local UI, F = BE.UI, BE.Friends
local P = {}
BE.Setup = P

local ipairs = ipairs
local format, min = string.format, math.min

local WIDTH, HEIGHT = 824, 440
local HEAD = 86             -- above a page: its name, what it is for, and how far we are
local DELAY = 4             -- seconds after the login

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
local pages, current = {}, nil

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
    { "Bars on the screen", o.contract, o.limit, o.portals, o.info,
      { "Info bar at the lower edge", "Off: at the upper edge.", BE.Info.IsBottom, BE.Info.SetBottom,
        "Everything else on the screen makes room for the info bar, at either edge." } },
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
  UI.Tip(import, "Add from friends list", "Adds everybody on the game's own friends list of this character. That list "
    .. "stays as it is. Those who have BetterEbon and you in their list are linked with you.")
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
  page:Heading("Go on with")
  local function opener(key)
    return function()
      window:Hide()
      BE.OpenPage(key)
    end
  end
  page:Put(UI.Button(page, "What the info bar shows", 0, opener("info")))
  page:Put(UI.Button(page, "All options", 0, opener("options")))
  return page
end

-- { name, what it is for, what builds it }
local STEPS = {
  { "Welcome to BetterEbon", "A few questions, and it looks the way you want it. Nothing here is final.", buildWelcome },
  { "On your screen", "What is there while you play. Point at a card to read more about it.", buildScreen },
  { "Quests and lists", "What comes up beside the windows of the game, and what happens by itself.", buildLists },
  { "Friends", "One list for all your characters.", buildFriends },
  { "All set", "That is all. /be setup opens these pages again.", buildReady },
}

-- -------------------------------------------------------------- window --

local function leave()
  local page = current and pages[current]
  current = nil
  if not page then return end
  if page.OnClose then page:OnClose() end
  page:Hide()
end

local function go(number)
  leave()
  current, state().step = number, number
  local info = STEPS[number]
  if not pages[number] then pages[number] = info[3]() end
  window.heading:SetText(info[1])
  window.about:SetText(info[2])
  window.count:SetText(format("Step %d of %d", number, #STEPS))
  for i, part in ipairs(window.parts) do
    if i <= number then
      part:SetTexture(UI.ACCENT[1], UI.ACCENT[2], UI.ACCENT[3], 1)
    else
      part:SetTexture(1, 1, 1, 0.12)
    end
  end
  window.back:SetLabel(number == 1 and "Skip" or "Back")
  window.next:SetLabel(number == #STEPS and "Done" or "Next")
  local page = pages[number]
  page:Show()
  if page.Refresh then page:Refresh() else page:Sync() end
end

-- Hidden by its cross, by Escape or by a button: it is answered. With the whole screen, by Alt+Z: it is not.
local function onHide(self)
  local early = current and current < #STEPS
  leave()
  if self:IsShown() then return end
  state().open, state().step = false, early and state().step or 1
  if early then BE.Print("|cffffd100/be setup|r opens the setup again.") end
end

local function build()
  window = UI.Window("BetterEbonSetup", "BetterEbon setup", WIDTH, HEIGHT, "/be setup opens it again.")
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
  local width = (window.inner - (#STEPS - 1) * UI.GAP) / #STEPS
  for i = 1, #STEPS do
    local part = window:CreateTexture(nil, "ARTWORK")
    part:SetPoint("TOPLEFT", UI.PAD + (i - 1) * (width + UI.GAP), -74)
    part:SetSize(width, 3)
    window.parts[i] = part
  end

  window.next = UI.Button(window, "", 110, function()
    if current < #STEPS then go(current + 1) else window:Hide() end
  end)
  window.next:SetPoint("BOTTOMRIGHT", -UI.PAD, UI.FOOT)
  window.next:SetSelected(true)
  window.back = UI.Button(window, "", 110, function()
    if current > 1 then go(current - 1) else window:Hide() end
  end)
  window.back:SetPoint("RIGHT", window.next, "LEFT", -UI.GAP, 0)

  window:SetScript("OnShow", function() go(min(state().step, #STEPS)) end)
  window:SetScript("OnHide", onHide)
end

function P.Open()
  if BetterEbonWindow then BetterEbonWindow:Hide() end
  if not window then build() end
  window:Show()
end

-- --------------------------------------------------------------- start --

-- Not in the middle of a fight.
local function start()
  if InCombatLockdown() then return BE.On("PLAYER_REGEN_ENABLED", start) end
  BE.Off("PLAYER_REGEN_ENABLED", start)
  P.Open()
end

BE.OnReady(function()
  if state().open then BE.After("setup.open", DELAY, start) end
end)
