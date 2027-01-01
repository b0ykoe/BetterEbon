-- BetterEbon - quest log access and mass abandon.
--
-- The client only lists quests under open headers. Opening and closing headers fires a burst of
-- QUEST_LOG_UPDATE that every quest addon answers, so it only happens on a user action:
-- Q.Open() opens them once, Q.Close() restores what was collapsed.

local _, BE = ...
local Q = {}
BE.Quests = Q

local GetQuestLogTitle, GetNumQuestLogEntries = GetQuestLogTitle, GetNumQuestLogEntries

local STEP = 0.15         -- seconds between two abandons: the server drops clients that flood it
local VERIFY = 1.0        -- time for the server to take the quests out of the log

-- -------------------------------------------------------------- headers --

local openCount, collapsed = 0, {}

function Q.Open()
  openCount = openCount + 1
  if openCount > 1 then return end
  collapsed = {}
  for i = 1, GetNumQuestLogEntries() do
    local title, _, _, _, isHeader, isCollapsed = GetQuestLogTitle(i)
    if isHeader and isCollapsed then collapsed[title or ""] = true end
  end
  if next(collapsed) then ExpandQuestHeader(0) end
end

function Q.Close()
  if openCount == 0 then return end
  openCount = openCount - 1
  if openCount > 0 or not next(collapsed) then return end
  for i = GetNumQuestLogEntries(), 1, -1 do
    local title, _, _, _, isHeader, isCollapsed = GetQuestLogTitle(i)
    if isHeader and not isCollapsed and collapsed[title or ""] then CollapseQuestHeader(i) end
  end
  collapsed = {}
end

-- Quests that sit under a collapsed header right now.
function Q.HiddenCount()
  local entries, quests = GetNumQuestLogEntries()
  local seen = 0
  for i = 1, entries do
    local _, _, _, _, isHeader = GetQuestLogTitle(i)
    if not isHeader then seen = seen + 1 end
  end
  return (quests or 0) - seen
end

local function indexOf(questId)
  for i = 1, GetNumQuestLogEntries() do
    local title, _, _, _, isHeader, _, isComplete, _, id = GetQuestLogTitle(i)
    if not isHeader and id == questId then return i, title, isComplete end
  end
end

-- Flat list: header rows { header, title, quests } followed by their quests. brief = no objectives.
function Q.Read(brief)
  local out, header = {}, nil
  for i = 1, GetNumQuestLogEntries() do
    local title, level, _, _, isHeader, _, isComplete, isDaily, id = GetQuestLogTitle(i)
    if isHeader then
      header = { header = true, title = title or "", quests = {} }
      out[#out + 1] = header
    elseif id then
      local quest = {
        id = id, title = title or "", level = level, daily = isDaily and true or false,
        complete = isComplete == 1, failed = isComplete == -1, header = false,
      }
      for j = 1, brief and 0 or GetNumQuestLeaderBoards(i) do
        local text, kind, finished = GetQuestLogLeaderBoard(j, i)
        if text and text ~= "" then
          quest.lines = quest.lines or {}
          quest.lines[#quest.lines + 1] = { text, finished, kind }
        end
      end
      if header then header.quests[#header.quests + 1] = quest end
      out[#out + 1] = quest
    end
  end
  return out
end

-- -------------------------------------------------------------- abandon --

local run

local function selectedQuest()
  local index = GetQuestLogSelection()
  if index and index > 0 then
    local _, _, _, _, isHeader, _, _, _, id = GetQuestLogTitle(index)
    if not isHeader then return id end
  end
end

local function finish()
  local done = run
  run = nil
  local gone, left = 0, {}
  for i = 1, #done.sent do
    if indexOf(done.sent[i].id) then left[#left + 1] = done.sent[i].title else gone = gone + 1 end
  end
  local index = done.selected and indexOf(done.selected)
  if index then SelectQuestLogEntry(index) end
  Q.Close()
  if gone > 0 then
    PlaySound("igQuestLogAbandonQuest")
    BE.Print(BE.Count(gone, "quest") .. " abandoned.")
  end
  if #left > 0 then BE.Print("Could not abandon: " .. table.concat(left, ", ")) end
  if gone > 0 then BE.Board.RequestBoard() end
  if Q.onChange then Q.onChange() end
end

local function step()
  local quest = table.remove(run.queue, 1)
  if not quest then return BE.After("quests.abandon", VERIFY, finish) end
  local index, title, isComplete = indexOf(quest.id)
  if index and not (quest.unfinishedOnly and isComplete == 1) then
    SelectQuestLogEntry(index)
    SetAbandonQuest()
    -- the client says which quest it is about to drop: never drop another one
    if GetAbandonQuestName() == title then
      BE.Board.NoteAbandon(quest.id, quest.fromLeave)
      AbandonQuest()
      run.sent[#run.sent + 1] = quest
    end
  end
  BE.After("quests.abandon", STEP, step)
end

function Q.IsAbandoning() return run ~= nil end

-- list: { { id, title }, ... }. options: unfinishedOnly (a quest completed meanwhile stays),
-- fromLeave (may be accepted again later). A second call joins the run in progress.
function Q.Abandon(list, options)
  if #list == 0 then return end
  options = options or {}
  local running = run ~= nil
  if not running then
    run = { queue = {}, sent = {}, selected = selectedQuest() }
    Q.Open()
  end
  for i = 1, #list do
    run.queue[#run.queue + 1] = {
      id = list[i].id, title = list[i].title,
      unfinishedOnly = options.unfinishedOnly, fromLeave = options.fromLeave,
    }
  end
  if running then BE.After("quests.abandon", STEP, step) else step() end
end

-- --------------------------------------------------------------- dialog --
-- A checklist with two buttons; used when an instance or area with open contracts is left.

local dialog

local function dialogCount()
  local n = 0
  for i = 1, #dialog.items do
    if dialog.items[i].checked then n = n + 1 end
  end
  dialog.accept:SetLabel(("Abandon checked (%d)"):format(n))
  dialog.accept:SetActive(n > 0)
end

local function buildDialog()
  local UI = BE.UI
  dialog = UI.Window("BetterEbonLeaveDialog", "Unfinished contracts", 400, 304)
  dialog:SetPoint("CENTER", 0, -125)       -- below the invitation of the Dungeon Finder
  dialog.text = UI.Text(dialog, "GameFontHighlight")
  dialog.text:SetPoint("TOPLEFT", UI.PAD, -UI.TOP - 4)
  dialog.text:SetPoint("TOPRIGHT", -UI.PAD, -UI.TOP - 4)

  dialog.list = UI.List(dialog, 24, function(row)
    row.check = UI.AbandonMark(row, 20)
    row.check:SetPoint("LEFT", 2, 0)
    row.check:EnableMouse(false)
    row.text = UI.Text(row, "GameFontHighlightSmall")
    row.text:SetPoint("LEFT", 26, 0)
    row.text:SetPoint("RIGHT", -4, 0)
    row:SetScript("OnClick", function(self)
      self.item.checked = not self.item.checked
      self.check:SetChecked(self.item.checked)
      dialogCount()
    end)
    row:SetScript("OnEnter", function(self)
      if not self.item then return end
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:SetText(self.item.title, 1, 0.82, 0)
      GameTooltip:AddLine("Only the checked ones are abandoned.", 1, 1, 1, true)
      UI.Hint("Click: check or uncheck it")
      GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
  end, function(row, item)
    row.check:SetChecked(item.checked)
    row.text:SetText(item.title)
  end)
  dialog.list:SetPoint("TOPLEFT", UI.PAD, -84)
  dialog.list:SetPoint("BOTTOMRIGHT", -UI.PAD, UI.FOOT + UI.LINE)

  dialog.accept = UI.Button(dialog, "", 185, function()
    local picked = {}
    for i = 1, #dialog.items do
      if dialog.items[i].checked then picked[#picked + 1] = dialog.items[i] end
    end
    dialog:Hide()
    Q.Abandon(picked, { unfinishedOnly = true, fromLeave = true })
  end)
  dialog.accept:SetPoint("BOTTOMLEFT", UI.PAD, UI.FOOT)
  UI.Tip(dialog.accept, "Abandon checked", "Abandons the checked contracts, all at once. What you have done for them is lost, the "
    .. "others stay.", "Click: abandon them")
  dialog.keep = UI.Button(dialog, "Keep all", 185, function() dialog:Hide() end)
  dialog.keep:SetPoint("BOTTOMRIGHT", -UI.PAD, UI.FOOT)
  UI.Tip(dialog.keep, "Keep all", "Nothing is abandoned, all of them stay in your quest log.", "Click: close this window")
end

function Q.AskLeave(place, list)
  if not dialog then buildDialog() end
  for i = 1, #list do list[i].checked = true end
  -- instance and area left in one go (hearthstone, portal): one question for both
  if dialog:IsShown() and dialog.place ~= place then
    for i = 1, #dialog.items do list[#list + 1] = dialog.items[i] end
    place = dialog.place .. " / " .. place
  end
  dialog.items, dialog.place = list, place
  dialog.text:SetText(("|cffffd100%s|r: %s.\nAbandon the checked ones?")
    :format(place, BE.Count(#list, "unfinished contract")))
  dialogCount()
  dialog:Show()
  dialog.list:SetData(list)
end

function Q.IsAsking() return dialog ~= nil and dialog:IsShown() and true or false end

function Q.HideLeave()
  if dialog then dialog:Hide() end
end

-- Back in the place the open question is about: nothing to ask any more.
function Q.CancelLeave(place)
  if dialog and dialog:IsShown() and dialog.place == place then dialog:Hide() end
end
