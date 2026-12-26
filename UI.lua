-- BetterEbon - small flat widget set. Every widget is created on first use of its window.

local _, BE = ...
local UI = {}
BE.UI = UI

local floor, max, min = math.floor, math.max, math.min

local WHITE = "Interface\\Buttons\\WHITE8X8"
local BACKDROP = { bgFile = WHITE, edgeFile = WHITE, edgeSize = 1, insets = { left = 1, right = 1, top = 1, bottom = 1 } }

UI.ACCENT = { 0.69, 0.28, 0.97 }
local ACCENT = UI.ACCENT

function UI.Show(widget, shown)
  if shown then widget:Show() else widget:Hide() end
end

function UI.Skin(frame, r, g, b, a, edge)
  frame:SetBackdrop(BACKDROP)
  frame:SetBackdropColor(r or 0.07, g or 0.07, b or 0.09, a or 0.96)
  local e = edge or 0.25
  frame:SetBackdropBorderColor(e, e, e + 0.03, 1)
end

function UI.Text(parent, font, justify)
  local text = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlight")
  text:SetJustifyH(justify or "LEFT")
  return text
end

local function showTip(self)
  if not self.tip then return end
  GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
  GameTooltip:SetText(self.tipTitle or "", 1, 0.82, 0)
  GameTooltip:AddLine(self.tip, 1, 1, 1, true)
  GameTooltip:Show()
end

local function hideTip() GameTooltip:Hide() end

function UI.Tip(widget, title, text)
  widget.tipTitle, widget.tip = title, text
end

-- --------------------------------------------------------------- button --

function UI.Button(parent, label, width, onClick)
  local button = CreateFrame("Button", nil, parent)
  button:SetSize(width or 110, 22)
  UI.Skin(button, 0.15, 0.15, 0.19, 1, 0.32)
  local text = UI.Text(button, "GameFontHighlightSmall", "CENTER")
  text:SetPoint("CENTER")
  button.text = text
  text:SetText(label or "")

  local selected, enabled = false, true
  local function paint(hover)
    if not enabled then
      button:SetBackdropColor(0.10, 0.10, 0.12, 1)
      text:SetTextColor(0.45, 0.45, 0.45)
    else
      if selected then
        button:SetBackdropColor(ACCENT[1] * 0.55, ACCENT[2] * 0.55, ACCENT[3] * 0.55, 1)
      elseif hover then
        button:SetBackdropColor(0.24, 0.24, 0.30, 1)
      else
        button:SetBackdropColor(0.15, 0.15, 0.19, 1)
      end
      text:SetTextColor(1, 1, 1)
    end
  end
  function button:SetLabel(value) text:SetText(value) end
  function button:SetSelected(value) selected = value and true or false; paint() end
  function button:SetActive(value)
    enabled = value and true or false
    if enabled then self:Enable() else self:Disable() end
    paint()
  end
  button:SetScript("OnEnter", function(self) paint(true); showTip(self) end)
  button:SetScript("OnLeave", function() paint(false); hideTip() end)
  button:SetScript("OnClick", function(self, mouse)
    PlaySound("igMainMenuOptionCheckBoxOn")
    if onClick then onClick(self, mouse) end
  end)
  return button
end

-- ------------------------------------------------------------- checkbox --

function UI.CheckMark(parent, size)
  local check = CreateFrame("CheckButton", nil, parent)
  check:SetSize(size or 22, size or 22)
  check:SetNormalTexture("Interface\\Buttons\\UI-CheckBox-Up")
  check:SetPushedTexture("Interface\\Buttons\\UI-CheckBox-Down")
  check:SetHighlightTexture("Interface\\Buttons\\UI-CheckBox-Highlight", "ADD")
  check:SetCheckedTexture("Interface\\Buttons\\UI-CheckBox-Check")
  return check
end

-- A box that picks a quest to abandon: a red cross, not to be taken for a tracking or list check.
function UI.AbandonMark(parent, size)
  local check = UI.CheckMark(parent, size)
  check:SetCheckedTexture("Interface\\RaidFrame\\ReadyCheck-NotReady")
  return check
end

-- A box that stands for several others: a pale check while only some of them are checked.
function UI.SetGroupMark(check, any, all)
  check:SetChecked(any and true or false)
  check:GetCheckedTexture():SetAlpha(all and 1 or 0.4)
end

-- get() -> boolean, set(boolean). The box always shows what get() says after a click.
function UI.Check(parent, label, get, set, tip)
  local check = UI.CheckMark(parent)
  local text = UI.Text(check, "GameFontHighlight")
  text:SetPoint("LEFT", check, "RIGHT", 2, 1)
  text:SetText(label)
  check:SetHitRectInsets(0, -(text:GetStringWidth() + 6), 0, 0)
  UI.Tip(check, label, tip)
  function check:Sync() self:SetChecked(get() and true or false) end
  check:SetScript("OnClick", function(self)
    PlaySound("igMainMenuOptionCheckBoxOn")
    set(self:GetChecked() and true or false)
    self:Sync()
  end)
  check:SetScript("OnEnter", showTip)
  check:SetScript("OnLeave", hideTip)
  return check
end

-- A button that steps through choices: { { value, label }, ... }
function UI.Cycle(parent, prefix, width, choices, get, set, tip)
  local button
  local function indexOf(value)
    for i = 1, #choices do
      if choices[i][1] == value then return i end
    end
    return 1
  end
  button = UI.Button(parent, "", width, function(self, mouse)
    local step = mouse == "RightButton" and -1 or 1
    set(choices[(indexOf(get()) - 1 + step) % #choices + 1][1])
    self:Sync()
  end)
  button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  function button:Sync() self:SetLabel(prefix .. "|cffffd100" .. choices[indexOf(get())][2] .. "|r") end
  UI.Tip(button, BE.Trim(prefix:gsub(":%s*$", "")), tip)
  return button
end

-- -------------------------------------------------------------- edit box --

function UI.EditBox(parent, width, placeholder, onChanged)
  local box = CreateFrame("EditBox", nil, parent)
  box:SetSize(width, 22)
  UI.Skin(box, 0.03, 0.03, 0.04, 1, 0.30)
  box:SetFontObject("GameFontHighlight")
  box:SetTextInsets(6, 6, 0, 0)
  box:SetAutoFocus(false)
  box:SetMaxLetters(60)
  local hint = UI.Text(box, "GameFontDisableSmall")
  hint:SetPoint("LEFT", 7, 0)
  hint:SetText(placeholder or "")
  box.hint = hint
  box:SetScript("OnEscapePressed", function(self) self:SetText(""); self:ClearFocus() end)
  box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
  box:SetScript("OnTextChanged", function(self)
    local text = self:GetText()
    UI.Show(hint, text == "")
    if text ~= self.last then
      self.last = text
      onChanged(text)
    end
  end)
  box.last = ""
  return box
end

-- ------------------------------------------------------- virtual row list --
-- Only the visible rows exist as frames, however long the data is.
-- create(row) builds the row's regions, update(row, item) fills it.

function UI.List(parent, rowHeight, create, update)
  local list = CreateFrame("Frame", nil, parent)
  UI.Skin(list, 0.04, 0.04, 0.05, 0.9, 0.20)
  list.rows, list.data, list.offset = {}, {}, 0
  list:EnableMouse(true)
  list:EnableMouseWheel(true)

  local bar = CreateFrame("Slider", nil, list)
  bar:SetPoint("TOPRIGHT", -2, -2)
  bar:SetPoint("BOTTOMRIGHT", -2, 2)
  bar:SetWidth(10)
  bar:SetOrientation("VERTICAL")
  bar:SetThumbTexture(WHITE)
  local thumb = bar:GetThumbTexture()
  thumb:SetSize(8, 36)
  thumb:SetVertexColor(ACCENT[1], ACCENT[2], ACCENT[3], 0.8)
  bar:SetMinMaxValues(0, 0)
  bar:SetValueStep(1)
  bar:SetValue(0)

  local empty = UI.Text(list, "GameFontDisable", "CENTER")
  empty:SetPoint("LEFT", 20, 0)
  empty:SetPoint("RIGHT", -20, 0)
  list.empty = empty

  local function visibleRows()
    return max(0, floor(((list:GetHeight() or 0) - 4) / rowHeight))
  end

  function list:Refresh()
    local count, data = visibleRows(), self.data
    local top = max(0, #data - count)
    if self.offset > top then self.offset = top end
    for i = 1, max(count, #self.rows) do
      local item = i <= count and data[self.offset + i] or nil
      local row = self.rows[i]
      if item ~= nil then
        if not row then
          row = CreateFrame("Button", nil, self)
          row:SetHeight(rowHeight)
          row:SetPoint("TOPLEFT", 3, -2 - (i - 1) * rowHeight)
          row:SetPoint("TOPRIGHT", -14, -2 - (i - 1) * rowHeight)
          row:SetHighlightTexture(WHITE)
          row:GetHighlightTexture():SetVertexColor(1, 1, 1, 0.07)
          self.rows[i] = row
          create(row)
        end
        row.item = item
        update(row, item)
        row:Show()
      elseif row then
        row.item = nil
        row:Hide()
      end
    end
  end

  -- keep = stay at the same scroll position (a refresh of the same content)
  function list:SetData(data, keep, emptyText)
    self.data = data
    local top = max(0, #data - visibleRows())
    self.offset = keep and min(self.offset, top) or 0
    self.moving = true
    bar:SetMinMaxValues(0, top)
    bar:SetValue(self.offset)
    self.moving = false
    UI.Show(bar, top > 0)
    self.emptyText = emptyText or self.emptyText
    empty:SetText(#data == 0 and self.emptyText or "")
    self:Refresh()
  end

  bar:SetScript("OnValueChanged", function(_, value)
    if list.moving then return end
    local offset = floor(value + 0.5)
    if offset ~= list.offset then
      list.offset = offset
      list:Refresh()
    end
  end)
  list:SetScript("OnMouseWheel", function(_, delta)
    bar:SetValue(max(0, min(max(0, #list.data - visibleRows()), list.offset - delta * 3)))
  end)
  list:SetScript("OnSizeChanged", function(self) self:SetData(self.data, true) end)
  return list
end

-- The regions of a row for something to buy: icon, name and a line below it, two values on the right.
function UI.ItemRow(row)
  row.icon = row:CreateTexture(nil, "ARTWORK")
  row.icon:SetSize(28, 28)
  row.icon:SetPoint("LEFT", 4, 0)
  row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  row.count = UI.Text(row, "GameFontHighlight", "RIGHT")
  row.count:SetPoint("TOPRIGHT", -4, -3)
  row.name = UI.Text(row, "GameFontHighlight")
  row.name:SetPoint("TOPRIGHT", row.count, "TOPLEFT", -6, 0)
  row.name:SetHeight(14)
  row.note = UI.Text(row, "GameFontDisableSmall")
  row.price = UI.Text(row, "GameFontHighlightSmall", "RIGHT")
  row.price:SetPoint("TOPRIGHT", -4, -19)
  row.note:SetPoint("TOPRIGHT", row.price, "TOPLEFT", -6, 0)
  row.note:SetHeight(12)
end

-- Fills what every such row has in common. Returns true for a header, which has nothing else.
function UI.FillItemRow(row, item)
  local x = item.header and 6 or 38
  row.name:SetPoint("TOPLEFT", x, -3)
  row.note:SetPoint("TOPLEFT", x, -19)
  row.note:SetText(item.note)
  UI.Show(row.icon, not item.header)
  if not item.header then return false end
  row.count:SetText("")
  row.price:SetText("")
  row.name:SetText("|cffffd100" .. item.header .. "|r")
  return true
end

-- ----------------------------------------------------------------- pages --

local versions = {}

function UI.PaintVersions()
  local newer = BE.Update.Newer()
  for i = 1, #versions do
    local button = versions[i]
    button.text:SetText("BetterEbon v" .. BE.version .. (newer and "  |cffffd100(get v" .. newer .. ")|r" or ""))
    button:SetWidth(button.text:GetStringWidth())
  end
end

-- The running version, in the lower left corner of every window of ours. A click leads to the download.
function UI.Version(parent)
  local button = CreateFrame("Button", nil, parent)
  button:SetPoint("BOTTOMLEFT", 12, 6)
  button:SetHeight(14)
  button.text = UI.Text(button, "GameFontDisableSmall")
  button.text:SetPoint("LEFT")
  UI.Tip(button, "BetterEbon v" .. BE.version, "Click: download page")
  button:SetScript("OnEnter", showTip)
  button:SetScript("OnLeave", hideTip)
  button:SetScript("OnClick", function() BE.Update.ShowLink() end)
  versions[#versions + 1] = button
  UI.PaintVersions()
end

-- One page of a window: its widgets are brought up to date together by Sync().
-- The strip below it is left to the version.
function UI.Page(parent, top)
  local page = CreateFrame("Frame", nil, parent)
  page:SetPoint("TOPLEFT", 12, -top)
  page:SetPoint("BOTTOMRIGHT", -12, 26)
  page:Hide()
  page.widgets = {}
  function page:Sync()
    for i = 1, #self.widgets do self.widgets[i]:Sync() end
  end
  function page:Add(widget, x, y)
    widget:SetPoint("TOPLEFT", x, y)
    self.widgets[#self.widgets + 1] = widget
    return widget
  end
  function page:Heading(text, y)
    local title = UI.Text(self, "GameFontNormal")
    title:SetPoint("TOPLEFT", 2, y)
    title:SetText(text)
    local line = self:CreateTexture(nil, "ARTWORK")
    line:SetTexture(1, 1, 1, 0.12)
    line:SetHeight(1)
    line:SetPoint("TOPLEFT", 0, y - 16)
    line:SetPoint("TOPRIGHT", 0, y - 16)
  end
  return page
end

-- --------------------------------------------------------------- windows --

function UI.Window(name, title, width, height)
  local window = CreateFrame("Frame", name, UIParent)
  window:SetSize(width, height)
  window:SetPoint("CENTER")
  window:SetFrameStrata("DIALOG")
  window:SetToplevel(true)
  window:SetClampedToScreen(true)
  window:EnableMouse(true)
  window:SetMovable(true)
  UI.Skin(window)

  local head = CreateFrame("Frame", nil, window)
  head:SetPoint("TOPLEFT", 1, -1)
  head:SetPoint("TOPRIGHT", -1, -1)
  head:SetHeight(28)
  head:EnableMouse(true)
  head:RegisterForDrag("LeftButton")
  head:SetScript("OnDragStart", function() window:StartMoving() end)
  head:SetScript("OnDragStop", function() window:StopMovingOrSizing() end)
  local bg = head:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints()
  bg:SetTexture(0.12, 0.10, 0.16, 1)
  local text = UI.Text(head, "GameFontNormal")
  text:SetPoint("LEFT", 10, 0)
  text:SetText(title)
  window.title = text

  local close = CreateFrame("Button", nil, head, "UIPanelCloseButton")
  close:SetPoint("RIGHT", 4, 0)
  close:SetScript("OnClick", function() window:Hide() end)

  if name then UISpecialFrames[#UISpecialFrames + 1] = name end
  window:Hide()
  return window
end
