-- BetterEbon - mass abandon: one selection of quests, the same in every place that shows it.
--
--   * the quest log (L), on Ebonhold the list beside the world map: a box on every quest and
--     area, the buttons below the list
--   * a page (A.BuildPage) in the /be window and in the Hero's Call Board
--
-- The quest log redraws itself; the boxes follow that redraw, so nothing runs while it is closed.

local _, BE = ...
local UI, Q = BE.UI, BE.Quests
local A = {}
BE.Abandon = A

local ipairs, pairs = ipairs, pairs
local lower, format = string.lower, string.format

local MAX_NAMES = 12        -- quests named in the confirmation

-- ----------------------------------------------------------- selection --

local selected = {}         -- quest id -> true
local views = {}            -- one refresh function per place

local function changed()
  for i = 1, #views do views[i]() end
end
Q.onChange = changed        -- an abandon run has ended

-- The log as Q.Read() gives it. A quest that is gone loses its check, or it would still be checked
-- when it is accepted again.
local function read(brief)
  local quests = Q.Read(brief)
  if Q.HiddenCount() == 0 then
    local present = {}
    for _, quest in ipairs(quests) do
      if not quest.header then present[quest.id] = true end
    end
    for id in pairs(selected) do
      if not present[id] then selected[id] = nil end
    end
  end
  return quests
end

-- any, all: is some / every one of these quests checked
local function stateOf(quests)
  local any, all = false, #quests > 0
  for _, quest in ipairs(quests) do
    if selected[quest.id] then any = true else all = false end
  end
  return any, all
end

local function toggleQuest(id)
  selected[id] = not selected[id] or nil
  changed()
end

local function toggleArea(quests)
  local _, all = stateOf(quests)
  for _, quest in ipairs(quests) do selected[quest.id] = not all or nil end
  changed()
end

-- The quick picks in every place: the name of the button, a short one for the quest log, where there is little room, which
-- quests it takes, and its tooltip.
local PICKS = {
  { "Check all", "All", function() return true end, "Every quest of your log.", "Click: check them" },
  { "Check unfinished", "Unfinished", function(quest) return not quest.complete end, "The quests you have not finished yet, and no others.",
    "Click: check them" },
  { "Check contracts", "Contracts", function(quest) return BE.Board.IsBoardQuest(quest.id) end, "Those of the Hero's Call Board, and no "
    .. "others.", "Click: check them" },
  { "Uncheck all", "None", function() return false end, "No quest stays checked.", "Click: uncheck them" },
}

local function selectWhere(quests, test)
  selected = {}
  for _, quest in ipairs(quests) do
    if not quest.header and test(quest) then selected[quest.id] = true end
  end
  changed()
end

local function countIn(quests)
  local n = 0
  for _, quest in ipairs(quests) do
    if not quest.header and selected[quest.id] then n = n + 1 end
  end
  return n
end

StaticPopupDialogs["BETTEREBON_ABANDON"] = {
  text = "Abandon %s?\n\n%s\n\nTheir progress and quest items are lost.",
  button1 = YES, button2 = NO,
  OnAccept = function(_, chosen)
    for _, quest in ipairs(chosen) do selected[quest.id] = nil end
    Q.Abandon(chosen)
    changed()
  end,
  timeout = 0, whileDead = 1, hideOnEscape = 1, showAlert = 1,
}

-- The popup works on exactly the quests it names, whatever is clicked meanwhile.
local function ask()
  local chosen, names = {}, {}
  for _, quest in ipairs(read(true)) do
    if not quest.header and selected[quest.id] then
      chosen[#chosen + 1] = quest
      if #chosen <= MAX_NAMES then names[#names + 1] = quest.title end
    end
  end
  if #chosen == 0 then return end
  if #chosen > MAX_NAMES then names[#names + 1] = format("... and %d more", #chosen - MAX_NAMES) end
  StaticPopup_Show("BETTEREBON_ABANDON", BE.Count(#chosen, "checked quest"), table.concat(names, "\n"), chosen)
end

local ASK_TIP = "Abandons the checked quests, all at once. Their progress and quest items are lost."
local ASK_HINT = "Click: abandon them, it names them and asks before"

local function askLabel(n)
  return Q.IsAbandoning() and "Abandoning ..." or format("Abandon checked (%d)", n)
end

-- ---------------------------------------------------------------- page --

function A.BuildPage(parent, top)
  local page = UI.Page(parent, top)
  local timer = "abandon." .. parent:GetName()
  local quests = {}

  local list = UI.List(page, 22, function(row)
    row.check = UI.AbandonMark(row, 20)
    row.check:EnableMouse(false)
    row.info = UI.Text(row, "GameFontHighlightSmall", "RIGHT")
    row.info:SetPoint("RIGHT", -4, 0)
    row.title = UI.Text(row, "GameFontHighlight")
    row.title:SetPoint("LEFT", row.check, "RIGHT", 4, 0)
    row.title:SetPoint("RIGHT", row.info, "LEFT", -6, 0)
    row.title:SetHeight(14)
    row:SetScript("OnClick", function(self)
      PlaySound("igMainMenuOptionCheckBoxOn")
      if self.item.header then toggleArea(self.item.quests) else toggleQuest(self.item.id) end
    end)
    row:SetScript("OnEnter", function(self)
      local quest = self.item
      if not quest then return end
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:SetText(quest.title, 1, 0.82, 0)
      for _, line in ipairs(quest.lines or {}) do
        if line[2] then GameTooltip:AddLine(line[1], 0.4, 1, 0.4) else GameTooltip:AddLine(line[1], 1, 1, 1) end
      end
      UI.Hint(quest.header and "Click: check or uncheck all of them" or "Click: check or uncheck it")
      GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
  end, function(row, item)
    row.check:ClearAllPoints()
    row.check:SetPoint("LEFT", item.header and 2 or 24, 0)
    if item.header then
      UI.SetGroupMark(row.check, stateOf(item.quests))
      row.title:SetText("|cffffd100" .. item.title .. "|r")
      row.info:SetText("|cff909090" .. #item.quests .. "|r")
      return
    end
    UI.SetGroupMark(row.check, selected[item.id], true)
    row.title:SetText(format("|cff909090[%d]|r %s", item.level or 0, item.title))
    row.info:SetText(item.complete and "|cff40ff40finished|r" or item.failed and "|cffff6060failed|r"
      or item.daily and "|cff60a0ffdaily|r" or "")
  end)
  for _, info in ipairs(PICKS) do
    UI.Tip(page:Put(UI.Button(page, info[1], 0, function() selectWhere(quests, info[3]) end)), info[1], info[4], info[5])
  end
  local abandon = page:Put(UI.Button(page, "", 0, ask))
  UI.Tip(abandon, "Abandon checked", ASK_TIP, ASK_HINT)
  page:Fill(list)

  function page:Refresh()
    quests = read()
    list:SetData(quests, true, "Your quest log is empty.")
    local n = countIn(quests)
    abandon:SetLabel(askLabel(n))
    abandon:SetActive(n > 0 and not Q.IsAbandoning())
  end

  local function refreshShown()
    if page:IsVisible() then page:Refresh() end
  end
  views[#views + 1] = refreshShown

  -- collapsed areas are open while the page is on screen, whichever window it sits in
  local function onLog() BE.Once(timer, 0.3, refreshShown) end
  local open = false
  page:SetScript("OnShow", function()
    if open then return end
    open = true
    Q.Open()
    BE.On("QUEST_LOG_UPDATE", onLog)
  end)
  page:SetScript("OnHide", function()
    if not open then return end
    open = false
    BE.Off("QUEST_LOG_UPDATE", onLog)
    BE.Cancel(timer)
    Q.Close()
  end)
  return page
end

-- ----------------------------------------------------------- quest log --
-- DragonUI's list beside the map. Its rows carry _questID, its area headers _name.

local COLUMN = 20           -- room for our boxes, right of the list's own tracking boxes
local BUTTONS = 48          -- room for our two button lines below the list

local docked = false

local function dockToMap(WM)
  local scroll, search = _G.DragonUIWorldMapQuestList, _G.DragonUIWorldMapQuestSearch
  local list, content = WM.listFrame, scroll and scroll:GetScrollChild()
  if docked or not (list and content and WM.SetListInset and WM.RefreshQuestLog) then return end
  docked = true

  local checks, known = {}, 0       -- row or header -> its box

  -- With a search typed in, areas and quick picks only mean the quests it finds.
  local function found(quests)
    local text = search and lower(search:GetText() or "") or ""
    if text == "" then return quests end
    local out = {}
    for _, quest in ipairs(quests) do
      if lower(quest.title):find(text, 1, true) then out[#out + 1] = quest end
    end
    return out
  end

  local function areaQuests(name)
    for _, entry in ipairs(read(true)) do
      if entry.header and entry.title == name then return found(entry.quests) end
    end
    return {}
  end

  local function clickCheck(self)
    PlaySound("igMainMenuOptionCheckBoxOn")
    local owner = self:GetParent()
    if not self.isArea then
      if owner._questID then toggleQuest(owner._questID) end
      return
    end
    -- the client does not tell the quests of an area it has collapsed itself
    if owner._clientCollapsed and GetQuestLogTitle(owner._index) == owner._name then
      ExpandQuestHeader(owner._index)
    end
    toggleArea(areaQuests(owner._name))
  end

  local function enterCheck(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText("Mass Abandon", 1, 0.82, 0)
    GameTooltip:AddLine("Nothing happens before you click \"Abandon checked\" below the list.", 1, 1, 1, true)
    UI.Hint(self.isArea and "Click: check or uncheck every quest of this area" or "Click: check or uncheck this quest")
    GameTooltip:Show()
  end

  local function addCheck(owner, isArea)
    local check = UI.AbandonMark(owner, 18, true)
    check.isArea = isArea
    check:SetScript("OnClick", clickCheck)
    check:SetScript("OnEnter", enterCheck)
    check:SetScript("OnLeave", function() GameTooltip:Hide() end)
    checks[owner] = check
    return check
  end

  -- The list creates its rows as it needs them and keeps them: only new ones are looked at.
  local function findRows()
    local count = content:GetNumChildren()
    if count == known then return end
    known = count
    for _, frame in ipairs({ content:GetChildren() }) do
      if checks[frame] then
        -- known
      elseif frame.track and frame.title then
        addCheck(frame):SetPoint("LEFT", frame.track, "RIGHT", 4, 0)
      elseif frame.toggle and frame.text then
        addCheck(frame, true):SetPoint("LEFT", frame, "RIGHT", 2, 0)
      end
    end
  end

  -- a child of the scroll frame: hidden with the list while the details of one quest are open
  local bar = CreateFrame("Frame", "BetterEbonQuestLogBar", scroll)
  bar:SetPoint("TOPLEFT", list, "BOTTOMLEFT", 0, -4)
  bar:SetPoint("TOPRIGHT", list, "BOTTOMRIGHT", 0, -4)
  bar:SetHeight(46)
  local width = 73
  for i, info in ipairs(PICKS) do
    local button = UI.GameButton(bar, info[2], width, function() selectWhere(found(read(true)), info[3]) end, true)
    button:SetPoint("TOPLEFT", (i - 1) * (width + 3), 0)
    UI.Tip(button, info[1], info[4], info[5])
  end
  local abandon = UI.GameButton(bar, "", 4 * width + 9, ask, true)
  abandon:SetPoint("TOPLEFT", 0, -24)
  UI.Tip(abandon, "Abandon checked", ASK_TIP, ASK_HINT)

  local function update()
    if not scroll:IsVisible() then return end
    findRows()
    local quests, areas = read(true), {}
    for _, entry in ipairs(quests) do
      if entry.header then areas[entry.title] = found(entry.quests) end
    end
    for owner, check in pairs(checks) do
      if not owner:IsShown() then
        -- unused row
      elseif check.isArea then
        UI.SetGroupMark(check, stateOf(areas[owner._name] or {}))
      else
        UI.SetGroupMark(check, selected[owner._questID or 0], true)
      end
    end
    local n = countIn(quests)
    abandon:SetLabel(askLabel(n))
    abandon:SetActive(n > 0 and not Q.IsAbandoning())
  end
  views[#views + 1] = update

  -- the last thing a redraw does is to set the height of the list's content
  hooksecurefunc(content, "SetHeight", function() BE.Safe(update) end)

  -- The rows take their width from the content: a narrower one leaves our column free.
  local function narrow()
    local full = scroll:GetWidth() or 0
    if full > COLUMN then content:SetWidth(full - COLUMN) end
  end
  scroll:HookScript("OnSizeChanged", narrow)

  -- 0 = the list is shown; the details page asks for its own room
  local setInset = WM.SetListInset
  hooksecurefunc(WM, "SetListInset", function(bottom)
    if (bottom or 0) == 0 then setInset(BUTTONS) end
  end)
  local detail = _G.DragonUIWorldMapQuestDetail
  if not (detail and detail:IsShown()) then setInset(BUTTONS) end
  narrow()
  WM.RefreshQuestLog()
end

BE.OnReady(function()
  local WM = type(DragonUI) == "table" and DragonUI.WorldMap
  if not WM then return end
  if WM.listFrame then
    dockToMap(WM)
  elseif WM.BuildQuestLog then
    -- built later: after us in the login, or after a fight
    hooksecurefunc(WM, "BuildQuestLog", function() BE.Safe(dockToMap, WM) end)
  end
end)
