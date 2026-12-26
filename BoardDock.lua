-- BetterEbon - AutoHeroBoard inside the game's Hero's Call Board window.
--
--   * a checkbox on every contract and on every group header (area, today, weekly): the Custom List
--   * a small bar: automation on / off, Settings, Custom List, Mass Abandon,
--     Quest Summary, status
--   * the pages open over the contract details (full view) or next to the window (compact view)
-- The same pages are tabs of the /be window (Panel.lua), as copies of their own.
--
-- The board window redraws itself through CallboardUI.Refresh; everything here follows that call,
-- so nothing runs while the board is closed.

local _, BE = ...
local UI = BE.UI
local D = {}
BE.Dock = D

local ipairs, pairs = ipairs, pairs
local lower, format = string.lower, string.format

local FULL, COMPACT = "EbonholdCallboardFrame", "EbonholdCallboardCompactFrame"
local PANE_WIDTH, PANE_HEIGHT = 546, 449        -- the full view's detail panel, down to our bar
local EXHAUSTED = 3

local host, hostCompact        -- the board window the bar sits in
local bar, pane, currentPage
local pages = {}
local contents = {}            -- list frame -> { count, rows, headers }
local checks = {}              -- row or header -> its checkbox

local function cfg() return BE.db.board end

-- ------------------------------------------------------ settings page --

local LEAVE = { { "ask", "ask me" }, { "abandon", "abandon automatically" }, { "keep", "keep them" } }
local RANGES = { { 0, "the whole zone" } }
for _, yards in ipairs({ 200, 400, 700, 1000, 1500 }) do
  RANGES[#RANGES + 1] = { yards, format("within %d yards", yards) }
end
local DELAYS = { { 0, "at once" } }
for _, seconds in ipairs({ 3, 5, 10, 15, 20, 30, 60 }) do
  DELAYS[#DELAYS + 1] = { seconds, format("after %d seconds", seconds) }
end

function D.BuildSettings(parent, top)
  local page = UI.Page(parent, top)
  local RIGHT = 268

  local function check(key, label, x, y, tip)
    page:Add(UI.Check(page, label,
      function() return cfg()[key] end,
      function(value) cfg()[key] = value; BE.Board.Changed() end, tip), x, y)
  end
  local function leave(key, y, tip)
    page:Add(UI.Cycle(page, "When I leave: ", 250, LEAVE,
      function() return cfg()[key] end,
      function(value) cfg()[key] = value end, tip), RIGHT, y)
  end
  local function delay(key, prefix, width, x, y, title, tip)
    local button = page:Add(UI.Cycle(page, prefix, width, DELAYS,
      function() return cfg()[key] end,
      function(value) cfg()[key] = value; BE.Board.Changed() end), x, y)
    UI.Tip(button, title, tip .. "\nLeft click: next, right click: previous.")
  end

  page:Add(UI.Check(page, "Enable AutoHeroBoard", BE.Board.IsEnabled, BE.Board.SetEnabled,
    "Accepts and turns in contracts by the rules below. The server allows that next to a board, or anywhere once you own the Toolbelt's Call Board."), 0, 0)
  page:Add(UI.Cycle(page, "Mode: ", 250,
    { { "auto", "current instance / area" }, { "custom", "custom (checked only)" } },
    function() return cfg().mode end,
    function(value) cfg().mode = value; BE.Board.Changed() end,
    "Current instance / area: accepts what belongs to the place you are in.\nCustom: accepts only the contracts you checked."), RIGHT, 0)

  local status = UI.Text(page, "GameFontHighlightSmall")
  status:SetPoint("TOPLEFT", 4, -30)
  status:SetPoint("TOPRIGHT", -4, -30)
  local blocked = UI.Button(page, "", 250, BE.Board.Unblock)
  blocked:SetPoint("TOPRIGHT", 0, -46)
  UI.Tip(blocked, "Abandoned contracts",
    "Contracts you abandoned by hand are not accepted again until the daily reset or a new run. Click to allow them now.")

  page:Heading("Current instance", -74)
  check("instance", "Accept automatically", 0, -96, "Dungeon and raid contracts for the instance you are in.")
  delay("instanceDelay", "", 104, 156, -97, "Wait before accepting",
    "How long you have to be in the instance before its contracts are accepted. Leave sooner, and nothing was accepted. Every loading screen starts the wait again.")
  check("instanceRepeat", "Repeat when done", 0, -120, "Off: only contracts you have not finished yet since the last reset.")
  check("contractOnly", "Contract only", 156, -120,
    "While you hold a Spirit Healer's contract for a dungeon, the contracts of other dungeons are left alone. A small bar lets you accept them anyway. In the right dungeon they are accepted without the wait. Without such a contract this changes nothing.")
  leave("instanceLeave", -97,
    "What happens to unfinished contracts of an instance you walk out of. Dying and running back does not count as leaving.")
  delay("leaveDelay", "That happens: ", 250, RIGHT, -121, "Wait after leaving",
    "How long after you left an instance you are asked about its contracts. A new search in the Dungeon Finder asks at once. In the next instance you are not asked, but with the next search.")

  page:Heading("Current area", -152)
  check("area", "Accept automatically", 0, -174, "Open world contracts for the zone you are in.")
  check("areaRepeat", "Repick when done", 0, -198, "Off: only contracts you have not finished yet since the last reset.")
  leave("areaLeave", -175, "What happens to unfinished contracts of a zone you leave. Flight paths count once you have landed.")
  check("areaGrounded", "Wait while I am flying", RIGHT, -198, "Does not collect the contracts of every zone you only fly over.")
  page:Add(UI.Cycle(page, "Which ones: ", 250, RANGES,
    function() return cfg().areaRange end,
    function(value) cfg().areaRange = value; BE.Board.Changed() end,
    "Only contracts whose camp is this close to you, the nearest first. More are accepted as you move through the zone, which takes the Toolbelt's Call Board: without it you have to stand at a board.\nLeft click: next, right click: previous."), 0, -224)

  page:Heading("Custom list", -256)
  check("customRepeat", "Instant auto re-accept", 0, -278,
    "A checked contract is taken again right after it was turned in, as long as the board offers it.")
  check("alsoCustom", "Use it in the other mode too", RIGHT, -278,
    "Also accepts your checked contracts while the mode is set to current instance / area.")

  page:Heading("Turning in and chat", -310)
  check("complete", "Auto complete", 0, -332,
    "Turns contracts in as soon as they are finished. Contracts that cost gold are never touched.")
  check("completeAll", "Also those I took myself", RIGHT, -332,
    "Off: only contracts that match the rules above are turned in.")

  check("chat", "Announce in chat", 0, -356, "Says which contract was accepted.")

  function page:Refresh()
    self:Sync()
    status:SetText("Status: |cffffffff" .. BE.Board.Status() .. "|r")
    local n = BE.Board.BlockedCount()
    UI.Show(blocked, n > 0)
    blocked:SetLabel(format("Allow %d abandoned contract%s again", n, n == 1 and "" or "s"))
  end
  return page
end

-- -------------------------------------------------------- custom list --

local CADENCE = { [0] = "daily", [1] = "weekly", [2] = "once" }

local function createListRow(row)
  row.check = UI.CheckMark(row, 22)
  row.check:SetPoint("LEFT", 4, 0)
  row.check:EnableMouse(false)
  row.info = UI.Text(row, "GameFontHighlightSmall", "RIGHT")
  row.info:SetPoint("TOPRIGHT", -4, -4)
  row.title = UI.Text(row, "GameFontNormal")
  row.title:SetPoint("TOPLEFT", 32, -3)
  row.title:SetPoint("TOPRIGHT", row.info, "TOPLEFT", -6, 1)
  row.title:SetHeight(14)
  row.goal = UI.Text(row, "GameFontHighlightSmall")
  row.reward = UI.Text(row, "GameFontHighlightSmall", "RIGHT")
  row.reward:SetPoint("TOPRIGHT", -4, -18)
  row.goal:SetPoint("TOPLEFT", 32, -18)
  row.goal:SetPoint("TOPRIGHT", row.reward, "TOPLEFT", -8, 0)
  row.goal:SetHeight(12)
  row:SetScript("OnClick", function(self)
    PlaySound("igMainMenuOptionCheckBoxOn")
    BE.Board.SetCustom(self.item, not cfg().custom[self.item.questId])
    BE.Board.Changed()
    self:GetParent():GetParent():Refresh()      -- row, list, page
  end)
  row:SetScript("OnEnter", function(self)
    local quest = self.item
    if not quest or not quest.objectives then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(quest.title or "", 1, 0.82, 0)
    GameTooltip:AddLine(quest.objectives, 1, 1, 1, true)
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("Rewards", 1, 0.82, 0)
    for _, reward in ipairs(BE.Board.REWARDS) do
      local amount = BE.Board.RewardAmount(quest, reward.field)
      if amount > 0 then
        local line
        if reward.field == "copper" then
          line = GetCoinTextureString(amount)
        elseif reward.field == "item" then
          local name, link = GetItemInfo(quest.item)
          line = format("|T%s:14:14|t %s%s", GetItemIcon(quest.item) or "", link or name or "?", amount > 1 and " x" .. amount or "")
        else
          line = format("|T%s:14:14|t %d %s", reward.icon, amount, reward.name)
        end
        GameTooltip:AddLine(line, 1, 1, 1)
      end
    end
    GameTooltip:Show()
  end)
  row:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

local function updateListRow(row, quest)
  row.check:SetChecked(cfg().custom[quest.questId] ~= nil)
  row.title:SetText(quest.title or "?")
  if not quest.state then
    row.info:SetText("|cff909090not offered now|r")
    row.goal:SetText("")
    row.reward:SetText("")
    return
  end
  local info = format("%d/%d %s", quest.done or 0, quest.max or 0, CADENCE[quest.cadence] or "")
  if (quest.cost or 0) > 0 then
    info = "|cffff6060costs gold, never automatic|r  " .. info
  elseif BE.Board.IsBlocked(quest.questId) then
    info = "|cffffa040abandoned by you|r  " .. info
  elseif quest.state == 1 then
    info = "|cff40ff40accepted|r  " .. info
  elseif quest.state == 2 then
    info = "|cffffd100finished|r  " .. info
  elseif quest.state == EXHAUSTED then
    info = "|cff909090used up|r  " .. info
  end
  row.info:SetText(info)
  row.reward:SetText(BE.Board.RewardText(quest))
  row.goal:SetText(quest.objectives or "")
end

function D.BuildCustom(parent, top)
  local page = UI.Page(parent, top)
  local timer = "custom." .. parent:GetName()
  local terms, category, reward, checkedOnly = {}, 0, "all", false
  local shown = {}

  local searchBox = UI.EditBox(page, 380, "Search name, area or reward, e.g. artisan soul", function(value)
    terms = BE.ParseSearch(value)
    BE.After(timer, 0.15, function() page:Refresh() end)
  end)
  searchBox:SetPoint("TOPLEFT", 0, 0)

  local choices = { { 0, "all" } }
  for _, info in ipairs(BE.Board.Categories()) do choices[#choices + 1] = { info.id, info.name or "?" } end
  page:Add(UI.Cycle(page, "Type: ", 257, choices,
    function() return category end,
    function(value) category = value; page:Refresh() end,
    "Left click: next type, right click: previous type."), 0, -28)

  local rewards = { { "all", "all" } }
  for _, info in ipairs(BE.Board.REWARDS) do rewards[#rewards + 1] = { info.field, info.name } end
  page:Add(UI.Cycle(page, "Reward: ", 257, rewards,
    function() return reward end,
    function(value) reward = value; page:Refresh() end,
    "Only contracts that give this reward, the highest amount first.\nLeft click: next, right click: previous."), 265, -28)
  page:Add(UI.Check(page, "Checked only",
    function() return checkedOnly end,
    function(value) checkedOnly = value; page:Refresh() end,
    "Also lists checked contracts the board does not offer you right now."), 392, 0)

  local list = UI.List(page, 34, createListRow, updateListRow)
  list:SetPoint("TOPLEFT", 0, -56)
  list:SetPoint("BOTTOMRIGHT", 0, 30)
  local count = UI.Text(page, "GameFontHighlightSmall")
  count:SetPoint("BOTTOMLEFT", 2, 6)

  local function setShown(checked)
    for i = 1, #shown do
      if not checked or (shown[i].cost or 0) == 0 then BE.Board.SetCustom(shown[i], checked) end
    end
    BE.Board.Changed()
    page:Refresh()
  end
  local none = UI.Button(page, "Uncheck all shown", 125, function() setShown(false) end)
  none:SetPoint("BOTTOMRIGHT", 0, 0)
  local all = UI.Button(page, "Check all shown", 125, function() setShown(true) end)
  all:SetPoint("RIGHT", none, "LEFT", -6, 0)

  function page:OnOpen() BE.Board.Refresh(60) end

  function page:Refresh()
    self:Sync()
    local custom, quests = cfg().custom, BE.Board.Quests()
    shown = {}
    local offered = {}
    for _, quest in ipairs(quests or {}) do
      offered[quest.questId] = true
      if (category == 0 or quest.category == category)
          and (not checkedOnly or custom[quest.questId])
          and (reward == "all" or BE.Board.RewardAmount(quest, reward) > 0)
          and (#terms == 0 or BE.HasAll(BE.Board.SearchText(quest), terms)) then
        shown[#shown + 1] = quest
      end
    end
    if reward ~= "all" then
      table.sort(shown, function(a, b)
        local x, y = BE.Board.RewardAmount(a, reward), BE.Board.RewardAmount(b, reward)
        if x ~= y then return x > y end
        if a.title ~= b.title then return a.title < b.title end
        return a.questId < b.questId
      end)
    end
    local total = 0
    for id, title in pairs(custom) do
      total = total + 1
      if checkedOnly and category == 0 and reward == "all" and not offered[id]
          and BE.HasAll(lower(title), terms) then
        shown[#shown + 1] = { questId = id, title = title }
      end
    end
    count:SetText(format("%d shown, %d checked", #shown, total))
    list:SetData(shown, true, quests and "No contract matches." or "Waiting for the Call Board ...")
    -- item names arrive a moment after they were asked for
    if BE.Board.LoadItemNames() then
      BE.After(timer .. ".items", 2, function() if self:IsVisible() then self:Refresh() end end)
    end
  end
  return page
end

-- ---------------------------------------------------------------- pane --

local PAGES = {
  settings = { "AutoHeroBoard settings", D.BuildSettings },
  custom = { "Custom List - accepted automatically while the mode is Custom", D.BuildCustom },
  abandon = { "Mass Abandon", BE.Abandon.BuildPage },
  summary = { "Quest Summary", BE.Summary.BuildPage },
}

local function updateBar()
  if not bar then return end
  local on, checked = BE.Board.IsEnabled(), 0
  for _ in pairs(cfg().custom) do checked = checked + 1 end
  bar.auto:SetText("Auto: " .. (on and "|cff40ff40ON|r" or "|cffff6060OFF|r"))
  bar.custom:SetText(format("Custom List (%d)", checked))
  bar.status:SetText(BE.Board.Status())
  local open = pane and pane:IsShown() and currentPage
  for name in pairs(PAGES) do
    if open == name then bar[name]:LockHighlight() else bar[name]:UnlockHighlight() end
  end
end

local function buildPane()
  pane = CreateFrame("Frame", "BetterEbonBoardPane", UIParent)
  pane:SetSize(PANE_WIDTH, PANE_HEIGHT)
  pane:EnableMouse(true)
  pane:SetToplevel(true)
  pane:SetClampedToScreen(true)
  UI.Skin(pane, 0.07, 0.07, 0.09, 0.98)
  pane.title = UI.Text(pane, "GameFontNormal")
  pane.title:SetPoint("TOPLEFT", 14, -12)
  UI.Version(pane)
  local close = CreateFrame("Button", nil, pane, "UIPanelCloseButton")
  close:SetPoint("TOPRIGHT", 2, 2)
  close:SetScript("OnClick", function() pane:Hide() end)
  pane:Hide()
  -- closed together with the board: it opens on the contract details again
  pane:SetScript("OnHide", function(self)
    self:Hide()
    updateBar()
  end)
end

local function placePane()
  pane:SetParent(host)
  -- A strata of its own, not a high level: the board is at level 100 already, and past the client's
  -- limit (about 128) all levels are one, so the pane would cover its own content.
  pane:SetFrameStrata("DIALOG")
  pane:SetFrameLevel(10)
  pane:ClearAllPoints()
  if not hostCompact then
    pane:SetPoint("TOPLEFT", host, "TOPLEFT", 347, -74)
  elseif (host:GetRight() or 0) + PANE_WIDTH > UIParent:GetWidth() then
    pane:SetPoint("TOPRIGHT", host, "TOPLEFT", 4, 0)
  else
    pane:SetPoint("TOPLEFT", host, "TOPRIGHT", -4, 0)
  end
end

local function showPage(name)
  if not pane then buildPane() end
  placePane()
  if not pages[name] then pages[name] = PAGES[name][2](pane, 38) end
  for key, page in pairs(pages) do UI.Show(page, key == name) end
  currentPage = name
  pane.title:SetText(PAGES[name][1])
  pane:Show()
  if pages[name].OnOpen then pages[name]:OnOpen() end
  pages[name]:Refresh()
  updateBar()
end

local function togglePage(name)
  if pane and pane:IsShown() and currentPage == name then pane:Hide() else showPage(name) end
end

-- ----------------------------------------------------------------- bar --

local function barButton(width, onClick, title, tip)
  local button = CreateFrame("Button", nil, bar, "UIPanelButtonTemplate")
  button:SetSize(width, 22)
  button:SetScript("OnClick", function()
    PlaySound("igMainMenuOptionCheckBoxOn")
    onClick()
  end)
  button:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText(title, 1, 0.82, 0)
    GameTooltip:AddLine(tip, 1, 1, 1, true)
    GameTooltip:AddLine("Status: " .. BE.Board.Status(), 0.6, 0.6, 0.6, true)
    GameTooltip:Show()
  end)
  button:SetScript("OnLeave", function() GameTooltip:Hide() end)
  return button
end

local function buildBar()
  bar = CreateFrame("Frame", "BetterEbonBoardBar", UIParent)
  bar.auto = barButton(84, function() BE.Board.SetEnabled(not BE.Board.IsEnabled()) end,
    "AutoHeroBoard", "Accepts and turns in contracts by your settings.")
  bar.auto:SetPoint("TOPLEFT", 6, -5)
  bar.settings = barButton(76, function() togglePage("settings") end,
    "Settings", "Current instance, current area, custom list, turning in.")
  bar.settings:SetPoint("LEFT", bar.auto, "RIGHT", 4, 0)
  bar.settings:SetText("Settings")
  bar.custom = barButton(126, function() togglePage("custom") end,
    "Custom List", "All contracts, searchable by name, area and reward. The checkboxes in the board's own list do the same.")
  bar.custom:SetPoint("LEFT", bar.settings, "RIGHT", 4, 0)
  bar.status = UI.Text(bar, "GameFontHighlightSmall")
  bar.abandon = barButton(100, function() togglePage("abandon") end,
    "Mass Abandon", "Check quests or whole areas and abandon them together. The quest log has the same checkboxes.")
  bar.abandon:SetPoint("LEFT", bar.custom, "RIGHT", 4, 0)
  bar.abandon:SetText("Mass Abandon")
  bar.summary = barButton(104, function() togglePage("summary") end,
    "Quest Summary", "Every material your quests need, with a click to search the auction house.")
  bar.summary:SetText("Quest Summary")
  bar.status:SetPoint("LEFT", bar.summary, "RIGHT", 8, 0)
  bar.status:SetSize(100, 22)
end

local function dockTo(frame, compact)
  if host == frame then return end
  if not bar then buildBar() end
  if pane then pane:Hide() end
  host, hostCompact = frame, compact
  bar:SetParent(frame)
  bar:SetFrameLevel(frame:GetFrameLevel() + 5)
  bar:ClearAllPoints()
  bar.summary:ClearAllPoints()
  if compact then
    -- narrower than the buttons in one line: the last one goes below
    bar:SetSize(410, 56)
    bar.summary:SetPoint("TOPLEFT", bar.auto, "BOTTOMLEFT", 0, -2)
    -- its lower edge is taken by "Claim All": hang below the window
    bar:SetPoint("TOP", frame, "BOTTOM", 0, 8)
    UI.Skin(bar)
  else
    bar:SetSize(514, 32)
    bar.summary:SetPoint("LEFT", bar.abandon, "RIGHT", 4, 0)
    bar:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 341, 9)
    bar:SetBackdrop(nil)
  end
  UI.Show(bar.status, not compact)
  bar:Show()
end

-- ---------------------------------------------- checkboxes in the list --

local updateChecks

local function clickCheck(self)
  PlaySound("igMainMenuOptionCheckBoxOn")
  local owner, custom = self:GetParent(), cfg().custom
  if self.isGroup then
    local group, all = BE.Board.Group(owner.key), true
    for _, quest in ipairs(group) do
      if quest.state ~= EXHAUSTED and not custom[quest.questId] then all = false end
    end
    for _, quest in ipairs(group) do BE.Board.SetCustom(quest, not all) end
  elseif owner.quest then
    BE.Board.SetCustom(owner.quest, not custom[owner.quest.questId])
  end
  BE.Board.Changed()
  updateChecks()
end

local function enterCheck(self)
  GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
  GameTooltip:SetText("Custom List", 1, 0.82, 0)
  GameTooltip:AddLine(self.isGroup and "Check or uncheck every contract of this group."
    or "Checked contracts are accepted and turned in automatically.", 1, 1, 1, true)
  if cfg().mode ~= "custom" and not cfg().alsoCustom then
    GameTooltip:AddLine("Set the mode to Custom in the settings to use the list.", 1, 0.5, 0.25, true)
  elseif not BE.Board.IsEnabled() then
    GameTooltip:AddLine("AutoHeroBoard is off.", 1, 0.5, 0.25, true)
  end
  GameTooltip:Show()
end

local function addCheck(owner, size, isGroup)
  local check = UI.CheckMark(owner, size)
  check:SetFrameLevel(owner:GetFrameLevel() + 3)
  check.isGroup = isGroup
  check:SetScript("OnClick", clickCheck)
  check:SetScript("OnEnter", enterCheck)
  check:SetScript("OnLeave", function() GameTooltip:Hide() end)
  checks[owner] = check
  return check
end

-- The window creates its rows as it needs them and keeps them: only new ones are looked at.
local function findRows(content, compact)
  local list = contents[content]
  if not list then
    list = { count = 0, rows = {}, headers = {} }
    contents[content] = list
  end
  local count = content:GetNumChildren()
  if count == list.count then return list end
  list.count = count
  for _, child in ipairs({ content:GetChildren() }) do
    if checks[child] then
      -- known
    elseif child.quest and child.title then
      list.rows[#list.rows + 1] = child
      local check = addCheck(child, compact and 18 or 24)
      if compact then
        check:SetPoint("CENTER", child.icon, "TOPLEFT", 0, -1)
      else
        check:SetPoint("RIGHT", child, "RIGHT", -8, 0)
        -- room for the box: long titles end before it
        child.title:SetPoint("RIGHT", child, "RIGHT", -34, 0)
        if child.sub then child.sub:SetPoint("RIGHT", child, "RIGHT", -34, 0) end
      end
    elseif child.key and child.toggle then
      list.headers[#list.headers + 1] = child
      addCheck(child, 20, true):SetPoint("RIGHT", child, "RIGHT", -10, 0)
    end
  end
  return list
end

updateChecks = function()
  local content = host and host:IsShown() and host.content
  if not content then return end
  local list, custom = findRows(content, hostCompact), cfg().custom
  for _, row in ipairs(list.rows) do
    if row:IsShown() then
      local quest = row.quest
      checks[row]:SetChecked(custom[quest.questId] ~= nil)
      -- a contract that costs gold is never taken automatically
      UI.Show(checks[row], (quest.cost or 0) == 0)
    end
  end
  for _, header in ipairs(list.headers) do
    if header:IsShown() then
      local any, all, count = false, true, 0
      for _, quest in ipairs(BE.Board.Group(header.key)) do
        if quest.state ~= EXHAUSTED then
          count = count + 1
          if custom[quest.questId] then any = true else all = false end
        end
      end
      UI.SetGroupMark(checks[header], any, all)
      UI.Show(checks[header], count > 0)
    end
  end
end

-- -------------------------------------------------------------- public --

-- The automation or a setting changed.
function D.Refresh()
  if not host or not host:IsShown() then return end
  updateBar()
  updateChecks()
  if pane and pane:IsShown() then pages[currentPage]:Refresh() end
end

local function onBoardDrawn()
  local full, compact = _G[FULL], _G[COMPACT]
  if full and full:IsShown() then
    dockTo(full, false)
  elseif compact and compact:IsShown() then
    dockTo(compact, true)
  else
    return
  end
  updateBar()
  updateChecks()
end

-- Opens the board window (away from a board it is read-only) on one of our pages.
function D.Open(name)
  local ui = ProjectEbonhold.CallboardUI
  if not ui or not ui.Show then return BE.Print("The Hero's Call Board window was not found.") end
  if not host or not host:IsShown() then ui.Show() end
  if host and host:IsShown() and name then showPage(name) end
end

BE.OnReady(function()
  local ui = ProjectEbonhold.CallboardUI
  if ui and ui.Refresh and ProjectEbonhold.Callboard then
    hooksecurefunc(ui, "Refresh", function() BE.Safe(onBoardDrawn) end)
  end
end)
