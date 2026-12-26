-- BetterEbon - the window with every page (/be), the small menu at the minimap button and the
-- slash commands. The Hero Board pages come from BoardDock.lua, Mass Abandon from MassAbandon.lua,
-- Quest Summary from QuestSummary.lua, Affixes from Affixes.lua, Affix Plan from AffixPlan.lua,
-- Copy Affixes from AffixCopy.lua, Echo Build from EchoBuild.lua.

local _, BE = ...
local UI = BE.UI

local ipairs = ipairs
local lower = string.lower

local WIDTH, HEIGHT = 800, 520
local window, pages, tabs, currentPage
local minimapButton, menu

-- ------------------------------------------------------------- options --

local function buildOptionsPage()
  local page = UI.Page(window, 64)
  local function treeCheck(key, label, y, tip)
    page:Add(UI.Check(page, label,
      function() return BE.db.tree[key] end,
      function(value) BE.db.tree[key] = value; BE.Tree.Changed() end, tip), 0, y)
  end
  page:Heading("Skill tree", 0)
  treeCheck("enabled", "Replace the skill tree's search box", -22, "Off: the game's own search is used again.")
  treeCheck("descriptions", "Search descriptions", -46, "Off: only the names are searched.")
  treeCheck("list", "Show the result list", -70, "Off: hits are only marked in the tree.")
  treeCheck("prebuild", "Prepare the tree after the login", -94,
    "Builds the tree in the background, so it is not empty when you open it for the first time. Used at the next login.")
  treeCheck("kept", "Mark what stays when you Prestige", -118,
    "A turquoise ring around every node that stays. The class constellations always stay and get no ring.")

  page:Heading("Minimap", -154)
  page:Add(UI.Check(page, "Show the minimap button",
    function() return not BE.db.minimap.hide end,
    function(value) BE.db.minimap.hide = not value; UI.Show(minimapButton, value) end,
    "Its left click opens the small menu. /be works without the button."), 0, -176)

  page:Heading("Updates", -212)
  page:Add(UI.Check(page, "Tell me about new versions",
    function() return BE.db.update.enabled end,
    function(value) BE.Update.SetEnabled(value) end,
    "Compares versions with other players who use BetterEbon, through a hidden chat channel, your guild and your group. Only the version number is sent. Off: the channel is left. /be update opens the download."), 0, -234)

  page:Heading("Spirit Healer's contract", -270)
  page:Add(UI.Check(page, "Show the contract bar", BE.Contract.IsEnabled, BE.Contract.SetEnabled,
    "Helps to find the dungeon of your contract: a small bar with one button that searches, enters and leaves a wrong dungeon again, or does it by itself with Auto. Drag it where you like. /be contract turns it on or off."), 0, -292)

  local help = UI.Text(page, "GameFontHighlight")
  help:SetPoint("TOPLEFT", 4, -332)
  help:SetPoint("TOPRIGHT", -4, -332)
  help:SetText("Searching the skill tree:\n\n"
    .. "|cffffd100fire damage|r  finds nodes with both words in name or description\n"
    .. "|cffffd100\"critical strike\"|r  finds exactly this phrase\n\n"
    .. "Click a result to fly to its node, or press Enter to step through the results.")
  page.Refresh = page.Sync
  return page
end

-- -------------------------------------------------------------- window --

local SETTINGS, CUSTOM, ABANDON, SUMMARY, AFFIXES, PLAN, COPY, ECHOES, OPTIONS = 1, 2, 3, 4, 5, 6, 7, 8, 9
local PAGES = {
  { "Hero Board", function() return BE.Dock.BuildSettings(window, 64) end },
  { "Custom List", function() return BE.Dock.BuildCustom(window, 64) end },
  { "Mass Abandon", function() return BE.Abandon.BuildPage(window, 64) end },
  { "Quest Summary", function() return BE.Summary.BuildPage(window, 64) end },
  { "Affixes", function() return BE.Affixes.BuildPage(window, 64) end },
  { "Affix Plan", function() return BE.Plan.BuildPage(window, 64) end },
  { "Copy Affixes", function() return BE.Copy.BuildPage(window, 64) end },
  { "Echo Build", function() return BE.Echoes.BuildPage(window, 64) end },
  { "Options", buildOptionsPage },
}

local function closePage()
  local page = currentPage and pages[currentPage]
  currentPage = nil
  if page then
    page:Hide()
    if page.OnClose then page:OnClose() end
  end
end

local function openPage(number)
  if currentPage == number then return end
  closePage()
  if not pages[number] then pages[number] = PAGES[number][2]() end
  currentPage = number
  window.last = number
  for i = 1, #tabs do tabs[i]:SetSelected(i == number) end
  local page = pages[number]
  page:Show()
  if page.OnOpen then page:OnOpen() end
  page:Refresh()
end

local function buildWindow()
  window = UI.Window("BetterEbonWindow", "BetterEbon", WIDTH, HEIGHT)
  UI.Version(window)
  pages, tabs = {}, {}
  for i, info in ipairs(PAGES) do
    tabs[i] = UI.Button(window, info[1], 82, function() openPage(i) end)
    tabs[i]:SetPoint("TOPLEFT", 12 + (i - 1) * 87, -34)
  end
  window:SetScript("OnShow", function(self) openPage(self.last or SETTINGS) end)
  window:SetScript("OnHide", closePage)
end

-- Without a number: open on the last page, or close.
local function toggleWindow(number)
  if not window then buildWindow() end
  if window:IsShown() and (not number or number == currentPage) then return window:Hide() end
  if number then window.last = number end
  if window:IsShown() then openPage(number) else window:Show() end
end

-- ---------------------------------------------------------------- menu --

local function openTree()
  if type(SetCollectionsJournalShown) == "function" then SetCollectionsJournalShown(true, 2) end
end

local function buildMenu()
  menu = CreateFrame("Frame", "BetterEbonMenu", UIParent)
  menu:SetFrameStrata("DIALOG")
  menu:SetToplevel(true)
  menu:SetClampedToScreen(true)
  menu:EnableMouse(true)
  UI.Skin(menu)

  local y = -8
  local title = UI.Text(menu, "GameFontNormal")
  title:SetPoint("TOPLEFT", 10, y)
  title:SetText("BetterEbon")
  y = y - 20

  local function put(button)
    button:SetPoint("TOPLEFT", 8, y)
    y = y - 25
    return button
  end
  local function entry(label, tip, open)
    UI.Tip(put(UI.Button(menu, label, 204, function()
      menu:Hide()
      open()
    end)), label, tip)
  end

  menu.auto = put(UI.Button(menu, "", 204, function() BE.Board.SetEnabled(not BE.Board.IsEnabled()) end))
  UI.Tip(menu.auto, "AutoHeroBoard", "Turns the automatic accepting and turning in on or off.")
  menu.mode = put(UI.Cycle(menu, "Mode: ", 204,
    { { "auto", "instance / area" }, { "custom", "custom list" } },
    function() return BE.db.board.mode end,
    function(value) BE.db.board.mode = value; BE.Board.Changed() end,
    "What is accepted automatically: contracts of the place you are in, or the ones you checked."))
  y = y - 6
  entry("Hero Board", "Opens the Hero's Call Board. Check contracts or whole areas right in its list.",
    function() BE.Dock.Open() end)
  entry("Custom List", "Opens the board with the searchable list of all contracts.",
    function() BE.Dock.Open("custom") end)
  y = y - 6
  entry("Mass Abandon", "Check quests or whole areas and abandon them together.",
    function() toggleWindow(ABANDON) end)
  entry("Quest Summary", "Every material your quests need, with a click to search the auction house.",
    function() toggleWindow(SUMMARY) end)
  entry("Affixes", "The affixes you have not learned yet, with a click to search the auction house.",
    function() toggleWindow(AFFIXES) end)
  entry("Affix Plan", "The affixes on your gear, and which piece should carry which so that as many as possible fit.",
    function() toggleWindow(PLAN) end)
  entry("Copy Affixes", "Puts your learned affixes on spare gear in your bags, to trade it. Says how many items that requires.",
    function() toggleWindow(COPY) end)
  entry("Echo Build", "Paste an echo build and see which of its echoes are still locked, and where their tomes drop.",
    function() toggleWindow(ECHOES) end)
  entry("Skill Tree", "Opens the Soul Ash skill tree. Its search box also finds descriptions.", openTree)
  y = y - 6
  entry("All Settings", "Opens the big window with every page, like /be.",
    function() toggleWindow(SETTINGS) end)

  menu.status = UI.Text(menu, "GameFontDisableSmall")
  menu.status:SetPoint("TOPLEFT", 10, y - 2)
  menu.status:SetSize(200, 24)
  menu.status:SetJustifyV("TOP")
  menu:SetSize(220, -y + 48)
  UI.Version(menu)

  function menu:Update()
    local on = BE.Board.IsEnabled()
    self.auto:SetLabel("AutoHeroBoard: " .. (on and "|cff40ff40ON|r" or "|cffff6060OFF|r"))
    self.auto:SetSelected(on)
    self.mode:Sync()
    self.status:SetText(BE.Board.Status())
  end

  -- closes by itself once the mouse has been on it and is gone for a moment
  menu:SetScript("OnShow", function(self) self.away = nil; self:Update() end)
  menu:SetScript("OnUpdate", function(self, elapsed)
    if self:IsMouseOver(6, -6, -6, 6) then
      self.away = 0
    elseif self.away then
      self.away = self.away + elapsed
      if self.away > 1 then self:Hide() end
    end
  end)
  UISpecialFrames[#UISpecialFrames + 1] = "BetterEbonMenu"
  menu:Hide()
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
  BE.Print("AutoHeroBoard is " .. (BE.Board.IsEnabled() and "|cff40ff40on|r." or "|cffff6060off|r."))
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
  button.icon:SetTexture("Interface\\Icons\\INV_Misc_Note_01")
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
    if mouse == "RightButton" then toggleBoard() else toggleMenu() end
  end)
  button:SetScript("OnEnter", function(self)
    if menu and menu:IsShown() then return end
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:SetText("BetterEbon", 1, 0.82, 0)
    GameTooltip:AddLine("AutoHeroBoard: " .. BE.Board.Status(), 1, 1, 1, true)
    GameTooltip:AddLine("Left click: menu", 0.6, 0.6, 0.6)
    GameTooltip:AddLine("Right click: AutoHeroBoard on / off", 0.6, 0.6, 0.6)
    GameTooltip:Show()
  end)
  button:SetScript("OnLeave", function() GameTooltip:Hide() end)
  placeMinimapButton()
  paintMinimapButton()
  UI.Show(button, not BE.db.minimap.hide)
end

-- --------------------------------------------------------------- start --

local COMMANDS = {
  toggle = toggleBoard,
  board = function() BE.Dock.Open() end,
  settings = function() toggleWindow(SETTINGS) end,
  list = function() toggleWindow(CUSTOM) end,
  abandon = function() toggleWindow(ABANDON) end,
  summary = function() toggleWindow(SUMMARY) end,
  mats = function() toggleWindow(SUMMARY) end,
  affixes = function() toggleWindow(AFFIXES) end,
  plan = function() toggleWindow(PLAN) end,
  copy = function() toggleWindow(COPY) end,
  echoes = function() toggleWindow(ECHOES) end,
  contract = function() BE.Contract.Toggle() end,
  tree = openTree,
  options = function() toggleWindow(OPTIONS) end,
  update = function() BE.Update.ShowLink() end,
}

BE.OnReady(function()
  buildMinimapButton()

  BE.Board.onChange = function()
    BE.Once("panel.board", 0.1, function()
      paintMinimapButton()
      if menu and menu:IsShown() then menu:Update() end
      if currentPage == SETTINGS or currentPage == CUSTOM then pages[currentPage]:Refresh() end
      BE.Dock.Refresh()
      if BE.Summary.UsesBoard() then BE.Summary.Refresh() end
    end)
  end

  SLASH_BETTEREBON1, SLASH_BETTEREBON2 = "/be", "/betterebon"
  SlashCmdList["BETTEREBON"] = function(text)
    local command = COMMANDS[lower(BE.Trim(text))]
    if command then command() else toggleWindow() end
  end
end)
