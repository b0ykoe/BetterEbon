-- BetterEbon - small flat widget set. Every widget is created on first use of its window.
--
-- What every window, list and bar of ours has in common comes from here, so that they all look and work alike:
--   UI.Window, UI.Head   the title strip with the cross; UI.Version in the lower left corner
--   UI.Nav, UI.Tabs      the topics of a window at its side, and a row of tabs for what belongs to one topic
--   UI.Page              one page. page:Put() fills it line by line in equal columns, so that everything lines up;
--                        nothing on a page is placed by hand
--   UI.Swatch            a color to choose, see BE.COLORS in Core.lua
--   UI.Option, UI.Cards  an option with its explanation, and a column of them; UI.Gear in every title strip and bar leads to all of them
--   UI.Bar, UI.Menu      a bar on the screen, a menu
--   UI.Aside             a small window that stays at the side of the screen while the player plays
--   UI.Dock, UI.Side     our icon beside the cross of a window of the game or the server, and a list beside such a window
--   UI.Button            in our own windows; UI.GameButton in those of the game and the server
--   UI.Choice            one of several: a button that opens the list of them
--   UI.EditBox           one line to type into; UI.PasteBox to paste a text into it, UI.TextBox for many lines
--   UI.List, UI.Table    rows of any number, and the same with columns that can be sorted by; UI.ItemRow for a row with an
--                        icon and two lines, UI.RowStar for one that can be marked
--   UI.Tip, UI.Hint      tooltips: what it is in white, what a click does in green ("Click: ...", "Right click: ...")

local _, BE = ...
local UI = {}
BE.UI = UI

local _G, ipairs, pairs, type = _G, ipairs, pairs, type
local floor, ceil, max, min, abs = math.floor, math.ceil, math.max, math.min, math.abs
local format, time = string.format, time

local WHITE = "Interface\\Buttons\\WHITE8X8"
local BACKDROP = { bgFile = WHITE, edgeFile = WHITE, edgeSize = 1, insets = { left = 1, right = 1, top = 1, bottom = 1 } }

UI.ACCENT = { unpack(BE.COLORS.accent) }     -- always this table: what is painted again takes a new color from it
local ACCENT = UI.ACCENT

UI.PAD = 12         -- from the side of a window to what is in it
UI.GAP = 6          -- between two buttons
UI.LINE = 28        -- from one line of buttons to the next
UI.TOP = 36         -- from the upper edge of a window to the first line below its title
UI.FOOT = 26        -- the strip at the bottom with the version
UI.ASIDE = 0.9      -- the scale of a window at the side, until the player changes it
local PAD, GAP, FOOT = UI.PAD, UI.GAP, UI.FOOT
local BAR_WIDTH = 330
UI.ICON = "Interface\\Icons\\INV_Misc_Note_01"       -- on the minimap and in every window we add something to
UI.STAR = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_1"
local GEAR = "Interface\\Icons\\INV_Misc_Gear_01"
local COLUMN = 150        -- the least width of a column of a page
local TAB_ROOM = 28       -- around the label of a tab, at most
local SMALLEST, LARGEST = 0.6, 1.4       -- how far the player can scale a window at the side
local WAY = 6             -- how far the mouse has to go before an edge of it follows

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

local CLASS_ICONS = "Interface\\Glues\\CharacterCreate\\UI-CharacterCreate-Classes"

-- A name in the color of its class.
function UI.ClassName(name, class)
  local color = class and RAID_CLASS_COLORS[class]
  if not color then return name end
  return format("|cff%02x%02x%02x%s|r", color.r * 255, color.g * 255, color.b * 255, name)
end

-- The icon of a class as part of a text.
function UI.ClassIcon(class, size)
  local coords = class and CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[class]
  if not coords then return "" end
  return format("|T%s:%d:%d:0:0:256:256:%d:%d:%d:%d|t", CLASS_ICONS, size, size, coords[1] * 256 + 4, coords[2] * 256 - 4,
    coords[3] * 256 + 4, coords[4] * 256 - 4)
end

function UI.Ago(at)
  local seconds = time() - at
  if seconds < 60 then return "just now" end
  if seconds < 3600 then return format("%d min ago", seconds / 60) end
  if seconds < 86400 then return format("%d h ago", seconds / 3600) end
  local days = floor(seconds / 86400)
  return days == 1 and "yesterday" or days .. " days ago"
end

-- The line of a tooltip that says what a click does.
function UI.Hint(text, tip) (tip or GameTooltip):AddLine(text, 0.1, 1, 0.1) end

local function showTip(self)
  if not (self.tip or self.tipHint) then return end
  GameTooltip:SetOwner(self, self.tipAnchor or "ANCHOR_RIGHT")
  GameTooltip:SetText(self.tipTitle or "", 1, 0.82, 0)
  if self.tip then GameTooltip:AddLine(self.tip, 1, 1, 1, true) end
  if self.tipMore then self:tipMore() end        -- lines that change
  -- a gray button does not do what a click does otherwise, but its hint can say why
  if self.tipHint and not (self.gray and self.tipHint:find("^Click")) then UI.Hint(self.tipHint) end
  GameTooltip:Show()
end

local function hideTip() GameTooltip:Hide() end

-- hint: what a click does; without one the widget keeps the one it has.
function UI.Tip(widget, title, text, hint)
  widget.tipTitle, widget.tip = title, text
  if hint then widget.tipHint = hint end
end

-- --------------------------------------------------------------- button --

-- secure: the name of a button of the game's secure kind, for what only a click of the player may do, like a spell. What it
-- does is in its attributes, and its click belongs to the game: there is no onClick.
function UI.Button(parent, label, width, onClick, secure)
  local button = CreateFrame("Button", secure, parent, secure and "SecureActionButtonTemplate" or nil)
  button:SetSize(width or 110, 22)
  UI.Skin(button, 0.15, 0.15, 0.19, 1, 0.32)
  local text = UI.Text(button, "GameFontHighlightSmall", "CENTER")
  text:SetPoint("CENTER")
  button.text = text
  text:SetText(label or "")

  local selected, enabled, hover = false, true, false        -- hover: it stays lit when its label changes under the mouse
  local function paint()
    if not enabled then
      button:SetBackdropColor(0.10, 0.10, 0.12, 1)
      button:SetBackdropBorderColor(0.24, 0.24, 0.27, 1)
      text:SetTextColor(0.45, 0.45, 0.45)
    else
      if hover then
        button:SetBackdropBorderColor(ACCENT[1], ACCENT[2], ACCENT[3], 1)
      else
        button:SetBackdropBorderColor(0.32, 0.32, 0.35, 1)
      end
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
    self.gray = not enabled
    if enabled then self:Enable() else self:Disable() end
    paint()
  end
  button:SetScript("OnEnter", function(self)
    hover = true
    paint()
    showTip(self)
  end)
  button:SetScript("OnLeave", function()
    hover = false
    paint()
    hideTip()
  end)
  button:SetScript("OnHide", function()           -- it can go away under the mouse
    hover = false
    paint()
  end)
  if not secure then
    button:SetScript("OnClick", function(self, mouse)
      PlaySound("igMainMenuOptionCheckBoxOn")
      if onClick then onClick(self, mouse) end
    end)
  end
  -- a gray button can still say why it is gray
  if button.SetMotionScriptsWhileDisabled then button:SetMotionScriptsWhileDisabled(true) end
  return button
end

local gameButtons = 0

-- A button inside a window of the game or the server, which looks like the ones that are there already. red: in a
-- window whose buttons have the red look of DragonUI, the server's own UI.
function UI.GameButton(parent, label, width, onClick, red)
  gameButtons = gameButtons + 1
  local skin = red and type(DragonUI) == "table" and DragonUI.SkinRedButton
  local button = CreateFrame("Button", "BetterEbonGameButton" .. gameButtons, parent,
    skin and "UIPanelButtonTemplate" or "UIPanelButtonTemplate2")
  button:SetSize(width, 22)
  button:SetNormalFontObject("GameFontNormalSmall")
  button:SetHighlightFontObject("GameFontHighlightSmall")
  button:SetDisabledFontObject("GameFontDisableSmall")
  button:SetText(label)
  function button:SetLabel(value) self:SetText(value) end
  function button:SetSelected(value) if value then self:LockHighlight() else self:UnlockHighlight() end end
  function button:SetActive(value)
    self.gray = not value
    if value then self:Enable() else self:Disable() end
  end
  button:SetScript("OnEnter", showTip)
  button:SetScript("OnLeave", hideTip)
  button:SetScript("OnClick", function(self, mouse)
    PlaySound("igMainMenuOptionCheckBoxOn")
    onClick(self, mouse)
  end)
  if button.SetMotionScriptsWhileDisabled then button:SetMotionScriptsWhileDisabled(true) end       -- as above
  if skin then skin(button) end       -- hooks the scripts above
  return button
end

-- The cross of a window, a list or a bar. tip: what closing it means, where that is more than to close a window.
function UI.Close(parent, size, onClick, tip)
  local close = CreateFrame("Button", nil, parent)
  close:SetSize(size, size)
  local cross = UI.Text(close, size > 20 and "GameFontNormalLarge" or "GameFontNormal", "CENTER")
  cross:SetPoint("CENTER")
  cross:SetText("\195\151")            -- a multiplication sign
  cross:SetTextColor(0.65, 0.65, 0.68)
  UI.Tip(close, "Close", tip, tip and "Click: close it")
  close:SetScript("OnEnter", function(self)
    cross:SetTextColor(1, 0.35, 0.35)
    showTip(self)
  end)
  close:SetScript("OnLeave", function()
    cross:SetTextColor(0.65, 0.65, 0.68)
    hideTip()
  end)
  close:SetScript("OnClick", function(self)
    PlaySound("igMainMenuOptionCheckBoxOn")
    hideTip()
    onClick(self)
  end)
  return close
end

-- The way to the options, in every title strip and bar, or to another page of ours with gear:LeadTo(its key, its name).
function UI.Gear(parent, size)
  local gear = CreateFrame("Button", nil, parent)
  gear:SetSize(size, size)
  local art = gear:CreateTexture(nil, "ARTWORK")
  art:SetTexture(GEAR)
  art:SetTexCoord(0.1, 0.9, 0.1, 0.9)
  art:SetAllPoints()
  local function paint(hover)
    art:SetDesaturated(not hover)
    art:SetAlpha(hover and 1 or 0.7)
  end
  paint(false)
  local page = "options"
  UI.Tip(gear, "Options", "Everything BetterEbon can show or do, to turn on and off.", "Click: open the options")
  function gear:LeadTo(key, name)
    page = key
    UI.Tip(self, name, "The page of BetterEbon that belongs to this window.", "Click: open that page")
  end
  gear:SetScript("OnEnter", function(self) paint(true); showTip(self) end)
  gear:SetScript("OnLeave", function() paint(false); hideTip() end)
  gear:SetScript("OnClick", function()
    PlaySound("igMainMenuOptionCheckBoxOn")
    hideTip()
    BE.OpenPage(page)
  end)
  return gear
end

-- ------------------------------------------------------------- checkbox --

local function center(texture, size)
  texture:ClearAllPoints()
  texture:SetPoint("CENTER")
  texture:SetSize(size, size)
end

local function setMark(check, texture, size)
  check:SetCheckedTexture(texture)
  if check.box then center(check:GetCheckedTexture(), check.box + size) end
end

-- game: in a window of the game or the server, where it looks like the boxes of the game.
-- Ours is a square in the middle of the button, 3 smaller on every side.
function UI.CheckMark(parent, size, game)
  size = size or 22
  local check = CreateFrame("CheckButton", nil, parent)
  check:SetSize(size, size)
  if game then
    check:SetNormalTexture("Interface\\Buttons\\UI-CheckBox-Up")
    check:SetPushedTexture("Interface\\Buttons\\UI-CheckBox-Down")
    check:SetHighlightTexture("Interface\\Buttons\\UI-CheckBox-Highlight", "ADD")
  else
    check.box = size - 6
    local function square(layer, edge, r, g, b)
      local part = check:CreateTexture(nil, layer)
      part:SetTexture(r, g, b, 1)
      center(part, edge)
    end
    square("BACKGROUND", check.box, 0.40, 0.40, 0.45)
    square("BORDER", check.box - 2, 0.05, 0.05, 0.07)
    check:SetHighlightTexture(WHITE)
    center(check:GetHighlightTexture(), check.box)
    check:GetHighlightTexture():SetVertexColor(ACCENT[1], ACCENT[2], ACCENT[3], 0.35)
  end
  setMark(check, "Interface\\Buttons\\UI-CheckBox-Check", 8)
  return check
end

-- A box that picks a quest to abandon: a red cross, not to be taken for a tracking or list check.
function UI.AbandonMark(parent, size, game)
  local check = UI.CheckMark(parent, size, game)
  setMark(check, "Interface\\RaidFrame\\ReadyCheck-NotReady", 0)
  return check
end

-- A box that stands for several others: a pale check while only some of them are checked.
function UI.SetGroupMark(check, any, all)
  check:SetChecked(any and true or false)
  check:GetCheckedTexture():SetAlpha(all and 1 or 0.4)
end

-- get() -> boolean, set(boolean). The box always shows what get() says after a click. Its square begins where a button in
-- the line above it begins.
function UI.Check(parent, label, get, set, tip)
  local check = UI.CheckMark(parent)
  check:SetWidth(check.box)
  check.fixed = true                -- its width is not that of its column
  local text = UI.Text(check, "GameFontHighlightSmall")
  text:SetPoint("LEFT", check, "RIGHT", 6, 0)
  text:SetText(label)
  check:SetHitRectInsets(0, -(text:GetStringWidth() + 6), 0, 0)
  UI.Tip(check, label, tip, "Click: turn it on or off")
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

UI.OPTION = 38       -- the height of an option

-- An option as a card: its box, its name, and what it does. A click anywhere on it turns it on or off. more: what else
-- there is to know, in the tooltip. color: the key of a color that can be chosen for it; without get and set there is
-- only that, and it stands where the box would be.
function UI.Option(parent, label, text, get, set, more, color)
  local card = CreateFrame("Button", nil, parent)
  card:SetHeight(UI.OPTION)
  local swatch = color and UI.Swatch(card, color, label)
  if swatch then swatch:SetPoint(get and "RIGHT" or "LEFT", get and -9 or 8, 0) end
  local check = get and UI.CheckMark(card)
  if check then
    check:SetPoint("LEFT", 7, 0)
    check:EnableMouse(false)
  end
  local name = UI.Text(card, "GameFontHighlight")
  name:SetPoint("TOPLEFT", 36, -5)
  name:SetText(label)
  local note = UI.Text(card, "GameFontHighlightSmall")
  note:SetPoint("TOPLEFT", 36, -21)
  note:SetPoint("RIGHT", get and swatch and -36 or -6, 0)
  note:SetHeight(12)
  note:SetTextColor(0.62, 0.62, 0.66)
  note:SetText(text)
  local function paint(hover)
    local on = not get or get() and true or false
    if check then check:SetChecked(on) end
    if swatch then swatch:Sync() end
    name:SetTextColor(on and 1 or 0.62, on and 1 or 0.62, on and 1 or 0.66)
    UI.Skin(card, hover and 0.19 or 0.11, hover and 0.19 or 0.11, hover and 0.24 or 0.14, 1, 0.20)
    if hover then card:SetBackdropBorderColor(ACCENT[1], ACCENT[2], ACCENT[3], 1) end
  end
  function card:Sync() paint(false) end
  UI.Tip(card, label, more or text, get and "Click: turn it on or off" or "Click: choose a color")
  card:SetScript("OnClick", function()
    if not get then return swatch:Click() end
    PlaySound("igMainMenuOptionCheckBoxOn")
    set(not get())
    paint(true)
  end)
  card:SetScript("OnEnter", function(self) paint(true); showTip(self) end)
  card:SetScript("OnLeave", function() paint(false); hideTip() end)
  return card
end

-- ---------------------------------------------------- one of several --

local PICK_ROW, PICK_ROWS = 20, 16
local picker, palette

-- What a list lies on. It covers the screen, so that a click beside the list closes it.
local function createCover()
  local cover = CreateFrame("Button", nil, UIParent)
  cover:Hide()
  cover:RegisterForClicks("AnyUp")
  cover:SetScript("OnClick", function(self) self:Hide() end)
  cover:SetScript("OnHide", function(self) self:Hide() end)      -- hidden with its window: do not come back with it
  return cover
end

-- Opens the cover with its list below the button, or above it where there is no room.
local function dropDown(cover, list, button, width, height)
  cover:SetParent(button)
  cover:ClearAllPoints()
  cover:SetAllPoints(UIParent)
  cover:SetFrameStrata("TOOLTIP")            -- above our menus, too
  local side = (button:GetLeft() or 0) + width > UIParent:GetWidth() and "RIGHT" or "LEFT"
  list:SetSize(width, height)
  list:ClearAllPoints()
  if (button:GetBottom() or 0) > height then
    list:SetPoint("TOP" .. side, button, "BOTTOM" .. side, 0, -1)
  else
    list:SetPoint("BOTTOM" .. side, button, "TOP" .. side, 0, 1)
  end
  cover:Show()
end

-- One list for all of them.
local function buildPicker()
  picker = createCover()
  picker.measure = UI.Text(picker, "GameFontHighlightSmall")
  picker.measure:Hide()
  picker.list = UI.List(picker, PICK_ROW, function(row)
    row.mark = row:CreateTexture(nil, "ARTWORK")
    row.mark:SetTexture(ACCENT[1], ACCENT[2], ACCENT[3], 1)
    row.mark:SetPoint("TOPLEFT", 0, -3)
    row.mark:SetPoint("BOTTOMLEFT", 0, 3)
    row.mark:SetWidth(3)
    row.text = UI.Text(row, "GameFontHighlightSmall")
    row.text:SetPoint("LEFT", 9, 0)
    row:SetScript("OnClick", function(self)
      PlaySound("igMainMenuOptionCheckBoxOn")
      local value, pick = self.item[1], picker.pick
      picker:Hide()
      pick(value)
    end)
  end, function(row, item)
    local chosen = item == picker.chosen
    UI.Show(row.mark, chosen)
    row.text:SetText(chosen and "|cffffd100" .. item[2] .. "|r" or item[2])
  end)
  UI.Skin(picker.list, 0.09, 0.09, 0.12, 1, 0.40)
end

local function openPicker(button, choices, chosen, pick)
  if not picker then buildPicker() end
  picker.chosen, picker.pick = chosen, pick
  local width = button:GetWidth()
  for i = 1, #choices do
    picker.measure:SetText(choices[i][2])
    width = max(width, picker.measure:GetStringWidth() + 34)
  end
  dropDown(picker, picker.list, button, width, min(#choices, PICK_ROWS) * PICK_ROW + 4)
  picker.list:SetData(choices)
end

-- A button that opens a list of choices, { { value, label, short = label on the button, if another one }, ... }, and shows
-- the one that is set.
function UI.Choice(parent, prefix, width, choices, get, set, tip)
  local button
  local function current()
    local value = get()
    for i = 1, #choices do
      if choices[i][1] == value then return choices[i] end
    end
    return choices[1]
  end
  button = UI.Button(parent, "", width, function(self)
    hideTip()
    openPicker(self, choices, current(), function(value)
      set(value)
      self:Sync()
    end)
  end)
  button.text:ClearAllPoints()
  button.text:SetPoint("LEFT", 8, 0)
  button.text:SetPoint("RIGHT", -18, 0)
  button.text:SetHeight(12)
  button.text:SetJustifyH("LEFT")
  local arrow = button:CreateTexture(nil, "ARTWORK")
  arrow:SetTexture("Interface\\ChatFrame\\ChatFrameExpandArrow")
  arrow:SetTexCoord(0, 1, 1, 1, 0, 0, 1, 0)   -- it points to the right: turned downwards
  arrow:SetSize(14, 14)
  arrow:SetPoint("RIGHT", -4, -1)             -- letters stand a little below the middle as well
  function button:Sync() self:SetLabel(prefix .. "|cffffd100" .. (current().short or current()[2]) .. "|r") end
  UI.Tip(button, BE.Trim(prefix:gsub(":%s*$", "")), tip, "Click: choose")
  return button
end

-- --------------------------------------------------------------- color --

local COLORS = {
  "ff4040", "ff8c1a", "ffd100", "a0e040", "40ff40", "40e0d0", "40a0ff", "b048f8",
  "ff9090", "ffc080", "fff090", "d0f0a0", "a0f0a0", "a0f0e8", "a0d0ff", "d8a8ff",
  "b02020", "8a5a30", "b09000", "208020", "2060b0", "ff60c0", "ffffff", "909090",
}
local IN_ROW, SQUARE = 8, 26

-- The game's own window for any color there is. It says every step of the mouse, so the tree changes along with it.
local function anyColor(key)
  local chosen, start, frame = BE.db.colors[key], BE.Color(key), ColorPickerFrame
  frame:Hide()
  frame.hasOpacity, frame.opacityFunc = false, nil
  frame.func = function() BE.SetColor(key, { frame:GetColorRGB() }) end
  frame.cancelFunc = function() BE.SetColor(key, chosen) end
  frame:SetColorRGB(start[1], start[2], start[3])
  frame:SetFrameStrata("FULLSCREEN_DIALOG")          -- above our window
  frame:Show()
end

local function buildPalette()
  palette = createCover()
  local panel = CreateFrame("Frame", nil, palette)
  palette.panel = panel
  panel:EnableMouse(true)
  UI.Skin(panel, 0.09, 0.09, 0.12, 1, 0.40)
  local function pick(color)
    palette:Hide()
    BE.SetColor(palette.key, color)
  end
  for i, code in ipairs(COLORS) do
    local color = {}
    for part = 1, 3 do color[part] = tonumber(code:sub(part * 2 - 1, part * 2), 16) / 255 end
    local square = UI.Button(panel, "", SQUARE - 4, function() pick({ color[1], color[2], color[3] }) end)
    square:SetPoint("TOPLEFT", 8 + (i - 1) % IN_ROW * SQUARE, -8 - floor((i - 1) / IN_ROW) * SQUARE)
    local fill = square:CreateTexture(nil, "ARTWORK")
    fill:SetPoint("TOPLEFT", 2, -2)
    fill:SetPoint("BOTTOMRIGHT", -2, 2)
    fill:SetTexture(color[1], color[2], color[3], 1)
    UI.Tip(square, "This color", nil, "Click: take it")
  end
  local half = (IN_ROW * SQUARE - 4 - GAP) / 2
  local any = UI.Button(panel, "Any color ...", half, function()
    palette:Hide()
    anyColor(palette.key)
  end)
  any:SetPoint("BOTTOMLEFT", 8, 8)
  UI.Tip(any, "Any color", "The color wheel of the game.", "Click: open it")
  local usual = UI.Button(panel, "Default", half, function() pick(nil) end)
  usual:SetPoint("BOTTOMRIGHT", -8, 8)
  UI.Tip(usual, "Default", "The color it has without a choice of yours.", "Click: take it")
end

-- A color to choose, as a small square. key: see BE.COLORS in Core.lua; name: what has this color.
function UI.Swatch(parent, key, name)
  local swatch = UI.Button(parent, "", 20, function(self)
    hideTip()
    if not palette then buildPalette() end
    palette.key = key
    dropDown(palette, palette.panel, self, IN_ROW * SQUARE + 12, ceil(#COLORS / IN_ROW) * SQUARE + 42)
  end)
  swatch:SetHeight(20)
  local fill = swatch:CreateTexture(nil, "ARTWORK")
  fill:SetPoint("TOPLEFT", 2, -2)
  fill:SetPoint("BOTTOMRIGHT", -2, 2)
  function swatch:Sync()
    local color = BE.Color(key)
    fill:SetTexture(color[1], color[2], color[3], 1)
  end
  UI.Tip(swatch, name, "The color it has.", "Click: choose another one")
  BE.OnColor(function() swatch:Sync() end)
  return swatch
end

local function takeAccent()
  for i, part in ipairs(BE.Color("accent")) do ACCENT[i] = part end
end

BE.OnReady(takeAccent)
BE.OnColor(takeAccent)

-- -------------------------------------------------------------- edit box --

-- label: what stands before the text, for a box that holds a setting; box:SetLabel() changes it. Escape leaves such a one as
-- it is, and empties one without a label, a search. UI.Tip() gives it a tooltip.
function UI.EditBox(parent, width, placeholder, onChanged, label)
  local box = CreateFrame("EditBox", nil, parent)
  box:SetSize(width, 22)
  UI.Skin(box, 0.03, 0.03, 0.04, 1, 0.30)
  box:SetFontObject("GameFontHighlightSmall")
  box:SetAutoFocus(false)
  box:SetMaxLetters(60)
  local hint = UI.Text(box, "GameFontDisableSmall")
  hint:SetText(placeholder or "")
  box.hint = hint
  local name
  if label then
    name = UI.Text(box, "GameFontHighlightSmall")
    name:SetPoint("LEFT", 8, 0)
  end
  function box:SetLabel(value)
    local from = 8
    if name then
      name:SetText(value)
      from = 12 + name:GetStringWidth()
    end
    self:SetTextInsets(from, 8, 0, 0)
    hint:SetPoint("LEFT", from, 0)
  end
  box:SetLabel(label)
  box:SetScript("OnEscapePressed", function(self)
    if not label then self:SetText("") end
    self:ClearFocus()
  end)
  box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
  box:SetScript("OnEnter", showTip)
  box:SetScript("OnLeave", hideTip)
  box:SetScript("OnTextChanged", function(self)
    local text = self:GetText()
    UI.Show(hint, text == "")
    if not self:HasFocus() then self:SetCursorPosition(0) end       -- else a text we have set can stay out of sight
    if text ~= self.last then
      self.last = text
      onChanged(text)
    end
  end)
  box.last = ""
  return box
end

-- A line to paste a text into. key: a name for its timer. onText(text) runs a moment later, because the game may put a long
-- text in piece by piece.
function UI.PasteBox(parent, placeholder, key, onText)
  local box
  box = UI.EditBox(parent, 0, placeholder, function()
    BE.After(key, 0.2, function() onText(BE.Trim(box:GetText())) end)
  end)
  box:SetMaxLetters(0)
  return box
end

-- A box for a text of many lines, to paste one into. It scrolls with the wheel and with the cursor. Escape only leaves
-- it, the text stays.
function UI.TextBox(parent, width, height, placeholder, onChanged)
  local frame = CreateFrame("Frame", nil, parent)
  frame:SetSize(width, height)
  UI.Skin(frame, 0.03, 0.03, 0.04, 1, 0.30)
  frame:EnableMouse(true)
  frame:EnableMouseWheel(true)
  local scroll = CreateFrame("ScrollFrame", nil, frame)
  scroll:SetPoint("TOPLEFT", 8, -6)
  scroll:SetPoint("BOTTOMRIGHT", -8, 6)
  local box = CreateFrame("EditBox", nil, scroll)
  box:SetMultiLine(true)
  box:SetAutoFocus(false)
  box:SetMaxLetters(0)
  box:SetFontObject("GameFontHighlightSmall")
  box:SetHeight(height - 12)          -- it grows with the text
  scroll:SetScrollChild(box)
  local function fit() box:SetWidth(max(1, frame:GetWidth() - 16)) end
  fit()
  local hint = UI.Text(frame, "GameFontDisableSmall")
  hint:SetPoint("TOPLEFT", 8, -6)
  hint:SetPoint("TOPRIGHT", -8, -6)
  hint:SetText(placeholder or "")

  local last = ""
  function frame:GetText() return box:GetText() end
  function frame:SetText(text)
    last = text                       -- only what the player does counts as a change
    box:SetText(text)
    scroll:SetVerticalScroll(0)
    UI.Show(hint, text == "")
  end
  function frame:Focus() box:SetFocus() end
  frame:SetScript("OnSizeChanged", fit)
  frame:SetScript("OnShow", fit)
  frame:SetScript("OnMouseDown", function() box:SetFocus() end)
  frame:SetScript("OnHide", function() box:ClearFocus() end)
  frame:SetScript("OnMouseWheel", function(_, delta)
    scroll:SetVerticalScroll(max(0, min(scroll:GetVerticalScrollRange(), scroll:GetVerticalScroll() - delta * 36)))
  end)
  box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  box:SetScript("OnCursorChanged", function(_, _, y, _, line)      -- y: from the top of the text, downwards negative
    local above, room = scroll:GetVerticalScroll(), scroll:GetHeight()
    if -y < above then
      scroll:SetVerticalScroll(-y)
    elseif -y + line > above + room then
      scroll:SetVerticalScroll(-y + line - room)
    end
  end)
  box:SetScript("OnTextChanged", function(self)
    local text = self:GetText()
    UI.Show(hint, text == "")
    if text ~= last then
      last = text
      onChanged(text)
    end
  end)
  return frame
end

-- ------------------------------------------------------- virtual row list --
-- Only the visible rows exist as frames, however long the data is.
-- create(row) builds the row's regions, update(row, item) fills it. template: for rows that are secure buttons;
-- such a list stays as it is in combat.

function UI.List(parent, rowHeight, create, update, template)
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

  -- Says why there is nothing in the list. It has a width instead of two edges: between those it would stay on one line.
  local empty = UI.Text(list, "GameFontDisable", "CENTER")
  empty:SetPoint("CENTER")
  empty:SetSpacing(2)
  list.empty = empty

  local function visibleRows()
    return max(0, floor(((list:GetHeight() or 0) - 4) / rowHeight + 0.05))      -- the game may say 25.999 for 26
  end

  -- Writes the tooltip of the row under the mouse once more, after its item has changed. showTip(row) is what does it.
  function list:RefreshTip(showTip)
    for _, row in ipairs(self.rows) do
      if row.item and row:IsShown() and GameTooltip:IsOwned(row) then showTip(row) end
    end
  end

  function list:Refresh()
    if template and InCombatLockdown() then return end
    local count, data = visibleRows(), self.data
    local top = max(0, #data - count)
    if self.offset > top then self.offset = top end
    for i = 1, max(count, #self.rows) do
      local item = i <= count and data[self.offset + i] or nil
      local row = self.rows[i]
      if item ~= nil then
        if not row then
          row = CreateFrame("Button", nil, self, template)
          row:SetHeight(rowHeight)
          row:SetPoint("TOPLEFT", 3, -2 - (i - 1) * rowHeight)
          row:SetPoint("TOPRIGHT", -14, -2 - (i - 1) * rowHeight)
          row:SetHighlightTexture(WHITE)
          row:GetHighlightTexture():SetVertexColor(1, 1, 1, 0.07)
          if i % 2 == 0 then                  -- every second one a little lighter
            local shade = row:CreateTexture(nil, "BACKGROUND")
            shade:SetAllPoints()
            shade:SetTexture(1, 1, 1, 0.025)
          end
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
    empty:SetWidth(max(1, (self:GetWidth() or 0) - 40))
    empty:SetText(#data == 0 and self.emptyText or "")
    self:Refresh()
  end

  -- Brings an item into the middle of the list.
  function list:ScrollTo(number)
    local count = visibleRows()
    bar:SetValue(max(0, min(max(0, #self.data - count), number - ceil(count / 2))))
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

-- --------------------------------------------------------------- table --
-- A list with columns. Each is { label, x = left edge, width } for text or { label, right = right edge } for numbers, and
-- may have a tip for its head. onHead(number): a click on one.
-- An item is { cells = texts, head = true for a title, share = length of the bar behind it (0 to 1),
-- tip = function(tooltip), click = function }.

function UI.Table(parent, columns, y, onHead)
  local heads = {}
  for i, column in ipairs(columns) do
    local head = CreateFrame("Button", nil, parent)
    head:SetHeight(16)
    head.text = UI.Text(head, "GameFontNormalSmall", column.right and "RIGHT" or "LEFT")
    head.text:SetAllPoints()
    head:SetWidth(column.width or 80)
    if column.right then
      head:SetPoint("TOPRIGHT", parent, "TOPLEFT", column.right + 3, y)
    else
      head:SetPoint("TOPLEFT", column.x + 3, y)
    end
    head.text:SetText(column[1])
    if onHead then
      head:SetScript("OnClick", function()
        PlaySound("igMainMenuOptionCheckBoxOn")
        onHead(i)
      end)
      UI.Tip(head, column[1], column.tip, "Click: sort by it")
      head:SetScript("OnEnter", showTip)
      head:SetScript("OnLeave", hideTip)
    else
      head:EnableMouse(false)
    end
    heads[i] = head
  end

  local list = UI.List(parent, 18, function(row)
    row.cells = {}
    row.bar = row:CreateTexture(nil, "BORDER")
    row.bar:SetTexture(UI.ACCENT[1], UI.ACCENT[2], UI.ACCENT[3], 0.28)
    row.bar:SetPoint("TOPLEFT", 0, -1)
    row.bar:SetPoint("BOTTOMLEFT", 0, 1)
    for i, column in ipairs(columns) do
      local cell = UI.Text(row, "GameFontHighlightSmall", column.right and "RIGHT" or "LEFT")
      if column.right then
        cell:SetPoint("RIGHT", row, "LEFT", column.right, 0)
      else
        cell:SetPoint("LEFT", column.x, 0)
        cell:SetWidth(column.width)
        cell:SetHeight(12)
      end
      row.cells[i] = cell
    end
    row:SetScript("OnEnter", function(self)
      if not self.item or not self.item.tip then return end
      GameTooltip:SetOwner(self, "ANCHOR_CURSOR")
      self.item.tip(GameTooltip)
      GameTooltip:Show()
    end)
    row:SetScript("OnLeave", hideTip)
    row:SetScript("OnClick", function(self)
      if self.item and self.item.click then self.item.click() end
    end)
  end, function(row, item)
    for i = 1, #columns do
      local text = item.cells[i] or ""
      row.cells[i]:SetText(item.head and "|cffffd100" .. text .. "|r" or text)
    end
    local long = (item.share or 0) * row:GetWidth()
    UI.Show(row.bar, long >= 1)
    if long >= 1 then row.bar:SetWidth(long) end
  end)
  list.heads = heads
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

-- The head of the tooltip of such a row: the item, or its name as long as the game does not know it.
function UI.ItemTip(row, item)
  GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
  if item.id then
    GameTooltip:SetHyperlink("item:" .. item.id)
  else
    GameTooltip:SetText(item.name or "...", 1, 0.82, 0)
  end
  GameTooltip:AddLine(" ")
end

-- The lines in it about what the item is for.
function UI.UseLines(item)
  GameTooltip:AddLine("Needed for:", 1, 0.82, 0)
  for _, use in ipairs(item.uses) do GameTooltip:AddLine(use, 1, 1, 1) end
end

-- A star at the right end of such a row, to mark what it is for; its two values stand left of it. toggle(item) is a click on
-- it. row:SetStar(on) with true, false, or nil for a row without one.
function UI.RowStar(row, toggle, title, text, hintOn, hintOff)
  local star = CreateFrame("Button", nil, row)
  star:SetSize(22, 22)
  star:SetPoint("RIGHT", -5, 0)
  local picture = star:CreateTexture(nil, "ARTWORK")
  picture:SetTexture(UI.STAR)
  picture:SetSize(16, 16)
  picture:SetPoint("CENTER")
  row.count:ClearAllPoints()
  row.count:SetPoint("TOPRIGHT", -32, -3)
  row.price:ClearAllPoints()
  row.price:SetPoint("TOPRIGHT", -32, -19)
  local marked = false
  local function paint(hover)
    picture:SetDesaturated(not marked)
    picture:SetAlpha(marked and 1 or hover and 0.8 or 0.25)
  end
  star:SetScript("OnClick", function(self)
    if not row.item then return end
    PlaySound("igMainMenuOptionCheckBoxOn")
    toggle(row.item)
    self:GetScript("OnEnter")(self)
  end)
  star:SetScript("OnEnter", function(self)
    paint(true)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(title, 1, 0.82, 0)
    GameTooltip:AddLine(text, 1, 1, 1, true)
    UI.Hint(marked and hintOn or hintOff)
    GameTooltip:Show()
  end)
  star:SetScript("OnLeave", function()
    paint(false)
    GameTooltip:Hide()
  end)
  function row:SetStar(on)
    marked = on and true or false
    UI.Show(star, on ~= nil)
    paint(star:IsMouseOver())
  end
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
    button.text:SetText((button.short and "v" or "BetterEbon v") .. BE.version
      .. (newer and "  |cffffd100(get v" .. newer .. ")|r" or ""))
    button:SetWidth(button.text:GetStringWidth())
  end
end

-- The running version, in the lower left corner of every window of ours. A click leads to the download.
function UI.Version(parent)
  local button = CreateFrame("Button", nil, parent)
  button:SetPoint("BOTTOMLEFT", PAD, 6)
  button:SetHeight(14)
  button.text = UI.Text(button, "GameFontDisableSmall")
  button.text:SetPoint("LEFT")
  UI.Tip(button, "BetterEbon v" .. BE.version, nil, "Click: download page")
  button:SetScript("OnEnter", showTip)
  button:SetScript("OnLeave", hideTip)
  button:SetScript("OnClick", function() BE.Update.ShowLink() end)
  versions[#versions + 1] = button
  UI.PaintVersions()
  return button
end

-- One page of a window. It is filled from the top: Put() sets a widget beside the one before it, or into the next line
-- when that one is full, in as many equal columns as fit into parent.inner, the width of the page. Sync() brings all
-- of its widgets up to date. The strip below the page is left to the version; parent.foot where that is elsewhere.
function UI.Page(parent, top, columns)
  local page = CreateFrame("Frame", nil, parent)
  page:SetPoint("TOPLEFT", PAD, -top)
  page:SetPoint("BOTTOMRIGHT", -PAD, parent.foot or FOOT)
  page:Hide()
  local inner = parent.inner
  columns = columns or floor((inner + GAP) / (COLUMN + GAP))
  page.widgets = {}
  page.inner, page.columns = inner, columns
  page.cell = floor((inner - GAP * (columns - 1)) / columns)
  page.y, page.used = 0, 0                  -- the line that is being filled, and how many of its columns are taken
  function page:Sync()
    for i = 1, #self.widgets do self.widgets[i]:Sync() end
  end
  -- Ends the line. more: room below it.
  function page:Break(more)
    if self.used > 0 then self.y, self.used = self.y - UI.LINE, 0 end
    self.y = self.y - (more or 0)
  end
  -- span: how many columns it is wide.
  function page:Put(widget, span)
    span = min(span or 1, columns)
    if self.used + span > columns then self:Break() end
    local x = self.used * (self.cell + GAP)
    self.used = self.used + span
    if not widget.fixed then
      widget:SetWidth(self.used == columns and inner - x or span * (self.cell + GAP) - GAP)
    end
    widget:SetPoint("TOPLEFT", x, self.y)
    if widget.Sync then self.widgets[#self.widgets + 1] = widget end
    return widget
  end
  function page:Heading(text)
    self:Break()
    if self.y < 0 then self.y = self.y - 8 end
    local title = UI.Text(self, "GameFontNormal")
    title:SetPoint("TOPLEFT", 0, self.y)
    title:SetText(text)
    local line = self:CreateTexture(nil, "ARTWORK")
    line:SetTexture(1, 1, 1, 0.12)
    line:SetHeight(1)
    line:SetPoint("TOPLEFT", 0, self.y - 16)
    line:SetPoint("TOPRIGHT", 0, self.y - 16)
    self.y = self.y - 22
  end
  -- A text over the whole width, one line or more.
  function page:Status(lines, font)
    self:Break()
    local height = (lines or 1) * 12 + 2
    local text = UI.Text(self, font or "GameFontHighlightSmall")
    text:SetPoint("TOPLEFT", 0, self.y)
    text:SetPoint("TOPRIGHT", 0, self.y)
    text:SetHeight(height)
    text:SetJustifyV("TOP")
    text:SetSpacing(2)                      -- a line of letters is 10 high
    self.y = self.y - height - 4
    return text
  end
  -- Goes on at y, below the columns of UI.Cards.
  function page:Below(y) self.y, self.used = y, 0 end
  -- The rest of the page. bottom: what is left free below it.
  function page:Fill(widget, bottom)
    self:Break()
    widget:SetPoint("TOPLEFT", 0, self.y)
    widget:SetPoint("BOTTOMRIGHT", 0, bottom or 0)
    return widget
  end
  return page
end

-- Fills one column of a page with options: { { title, option, option, ... }, ... }, each option with what UI.Option takes.
-- y: where it begins, the top of the page without it. Returns where it ends.
function UI.Cards(page, column, groups, y)
  local x = (column - 1) * (page.cell + GAP)
  y = y or 0
  for _, group in ipairs(groups) do
    local title = UI.Text(page, "GameFontNormal")
    title:SetPoint("TOPLEFT", x, y)
    title:SetText(group[1])
    y = y - 20
    for i = 2, #group do
      local name, text, get, set, more, color = unpack(group[i], 1, 6)
      local card = UI.Option(page, name, text, get, set and function(on)
        set(on)
        page:Sync()                 -- one can turn on another
      end, more, color)
      card:SetWidth(page.cell)
      card:SetPoint("TOPLEFT", x, y)
      page.widgets[#page.widgets + 1] = card
      y = y - UI.OPTION - 4
    end
    y = y - 8
  end
  return y
end

-- The topics at the side of a window: { key, name, group, icon }, a group only with its first topic. open(key) is what a
-- click does, nav:Select(key) marks the open one.
function UI.Nav(window, width, top, entries, open)
  local nav, y, rows = CreateFrame("Frame", nil, window), 0, {}
  nav:SetPoint("TOPLEFT", 1, -top)
  nav:SetPoint("BOTTOMLEFT", 1, 1)
  nav:SetWidth(width)
  local ground = nav:CreateTexture(nil, "BACKGROUND")
  ground:SetAllPoints()
  ground:SetTexture(0, 0, 0, 0.35)
  local edge = nav:CreateTexture(nil, "BORDER")
  edge:SetTexture(1, 1, 1, 0.10)
  edge:SetPoint("TOPRIGHT")
  edge:SetPoint("BOTTOMRIGHT")
  edge:SetWidth(1)
  for _, entry in ipairs(entries) do
    if entry[3] then
      local group = UI.Text(nav, "GameFontDisableSmall")
      group:SetPoint("TOPLEFT", PAD, y - 14)
      group:SetText(entry[3])
      y = y - 32
    end
    local row = CreateFrame("Button", nil, nav)
    row:SetPoint("TOPLEFT", 0, y)
    row:SetSize(width - 1, 26)
    row:SetHighlightTexture(WHITE)
    row:GetHighlightTexture():SetVertexColor(1, 1, 1, 0.07)
    row.ground = row:CreateTexture(nil, "BACKGROUND")
    row.ground:SetAllPoints()
    row.ground:SetTexture(ACCENT[1], ACCENT[2], ACCENT[3], 0.25)
    row.mark = row:CreateTexture(nil, "ARTWORK")
    row.mark:SetTexture(ACCENT[1], ACCENT[2], ACCENT[3], 1)
    row.mark:SetPoint("TOPLEFT")
    row.mark:SetPoint("BOTTOMLEFT")
    row.mark:SetWidth(3)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(16, 16)
    row.icon:SetPoint("LEFT", PAD, 0)
    row.icon:SetTexture(entry[4])
    row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    row.text = UI.Text(row, "GameFontHighlight")
    row.text:SetPoint("LEFT", PAD + 24, 0)
    row.text:SetText(entry[2])
    row:SetScript("OnClick", function()
      PlaySound("igMainMenuOptionCheckBoxOn")
      open(entry[1])
    end)
    rows[entry[1]] = row
    y = y - 26
  end
  function nav:Select(key)
    for name, row in pairs(rows) do
      UI.Show(row.ground, name == key)
      UI.Show(row.mark, name == key)
    end
  end
  return nav
end

-- A row of tabs on a thin line, the open one underlined. Each is as wide as its label asks for; where there is room to spare
-- they stay together at the left. open(number) is what a click does, row:Select(number) marks the open one.
function UI.Tabs(parent, top, width, labels, open, icons)
  local row, selected, pictures = {}, nil, false
  local function paint(tab, hover)
    local on = tab == row[selected]
    local light = (on or hover) and 1 or 0.62
    tab.text:SetTextColor(light, light, light)
    if tab.icon then tab.icon:SetVertexColor(light, light, light) end
    UI.Show(tab.mark, on)
  end
  for i, label in ipairs(labels) do
    local tab = CreateFrame("Button", nil, parent)
    row[i] = tab
    tab.text = UI.Text(tab, "GameFontHighlight", "CENTER")
    tab.text:SetPoint("CENTER")
    tab.text:SetText(label)
    if icons then
      tab.icon = tab:CreateTexture(nil, "ARTWORK")
      tab.icon:SetSize(17, 17)
      tab.icon:SetPoint("TOP")
      tab.icon:SetTexture(icons[i])
      tab.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    end
    UI.Tip(tab, label, nil, "Click: open this tab")
    tab.mark = tab:CreateTexture(nil, "ARTWORK")
    tab.mark:SetTexture(ACCENT[1], ACCENT[2], ACCENT[3], 1)
    tab.mark:SetPoint("BOTTOMLEFT")
    tab.mark:SetPoint("BOTTOMRIGHT")
    tab.mark:SetHeight(2)
    tab:SetScript("OnEnter", function(self)
      paint(self, true)
      if pictures then showTip(self) end
    end)
    tab:SetScript("OnLeave", function(self)
      paint(self)
      hideTip()
    end)
    tab:SetScript("OnClick", function()
      PlaySound("igMainMenuOptionCheckBoxOn")
      open(i)
    end)
  end
  -- the room each label can have around it
  local function room()
    local free = width
    for _, tab in ipairs(row) do free = free - ceil(tab.text:GetStringWidth()) end
    return floor(free / #row)
  end
  local around = room()
  if around < 12 then
    for _, tab in ipairs(row) do tab.text:SetFontObject(GameFontHighlightSmall) end
    around = room()
  end
  around = min(around, TAB_ROOM)
  -- on: only the icons, their names are in the tooltips
  function row:SetPictures(on)
    pictures = on and true or false
    local x = PAD
    for _, tab in ipairs(self) do
      local own = pictures and 34 or ceil(tab.text:GetStringWidth()) + around
      tab:SetSize(own, 22)
      tab:SetPoint("TOPLEFT", x, -top)
      x = x + own
      UI.Show(tab.text, not pictures)
      if tab.icon then UI.Show(tab.icon, pictures) end
      paint(tab)
    end
  end
  row:SetPictures(false)
  local line = parent:CreateTexture(nil, "BORDER")
  line:SetTexture(1, 1, 1, 0.12)
  line:SetSize(width, 1)
  line:SetPoint("TOPLEFT", PAD, -top - 22)
  function row:Select(number)
    selected = number
    for _, tab in ipairs(self) do paint(tab) end
  end
  return row
end

-- --------------------------------------------------------------- windows --

-- The title strip with the cross, for a window or a list beside one. The text is frame.title.
function UI.Head(frame, title, onClose, tip)
  local head = CreateFrame("Frame", nil, frame)
  head:SetPoint("TOPLEFT", 1, -1)
  head:SetPoint("TOPRIGHT", -1, -1)
  head:SetHeight(28)
  local bg = head:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints()
  bg:SetTexture(0.12, 0.10, 0.16, 1)
  local line = head:CreateTexture(nil, "BORDER")
  line:SetTexture(ACCENT[1], ACCENT[2], ACCENT[3], 0.7)
  line:SetPoint("BOTTOMLEFT")
  line:SetPoint("BOTTOMRIGHT")
  line:SetHeight(1)
  frame.title = UI.Text(head, "GameFontNormal")
  frame.title:SetPoint("LEFT", PAD - 1, 0)
  frame.title:SetPoint("RIGHT", -52, 0)
  frame.title:SetHeight(14)
  frame.title:SetText(title)
  UI.Close(head, 28, onClose, tip):SetPoint("RIGHT")
  frame.gear = UI.Gear(head, 16)
  frame.gear:SetPoint("RIGHT", -30, 0)
  return head
end

-- name: Escape closes it. closeTip: see UI.Close. onClose: what the cross does, if it is not only to hide the window.
function UI.Window(name, title, width, height, closeTip, onClose)
  local window = CreateFrame("Frame", name, UIParent)
  window.ours = "window"                 -- for Dev.lua, like that of a bar
  window:SetSize(width, height)
  window.inner = width - 2 * PAD
  window:SetPoint("CENTER")
  window:SetFrameStrata("DIALOG")
  window:SetToplevel(true)
  window:SetClampedToScreen(true)
  window:EnableMouse(true)
  window:SetMovable(true)
  UI.Skin(window)

  local head = UI.Head(window, title, onClose or function() window:Hide() end, closeTip)
  head:EnableMouse(true)
  head:RegisterForDrag("LeftButton")
  head:SetScript("OnDragStart", function() window:StartMoving() end)
  head:SetScript("OnDragStop", function() window:StopMovingOrSizing() end)
  window.head = head
  window.version = UI.Version(window)

  if name then UISpecialFrames[#UISpecialFrames + 1] = name end
  window:Hide()
  return window
end

-- A small window that stays on the screen, below all others. saved: the settings that keep its place, x and top, from the
-- middle of the left edge to its upper left corner, and its scale. The player drags its lower right corner to the side to change that,
-- and the corner or the lower edge down to make it longer. Whoever makes the window gives it window:Stretch(height) for that: the
-- height that is wanted, or nil for as long as it needs to be.
function UI.Aside(title, width, height, saved, onClose, closeTip)
  local window = UI.Window(nil, title, width, height, closeTip, onClose)
  window:SetFrameStrata("LOW")
  window:SetToplevel(false)
  local function place()
    window:SetScale(saved.scale)
    window:ClearAllPoints()
    window:SetPoint("TOPLEFT", UIParent, "LEFT", saved.x / saved.scale, saved.top / saved.scale)
  end
  window.head:SetScript("OnDragStop", function()
    window:StopMovingOrSizing()
    local _, middle = UIParent:GetCenter()
    saved.x = window:GetLeft() * saved.scale - UIParent:GetLeft()
    saved.top = window:GetTop() * saved.scale - middle
    place()
  end)

  local function cursor()
    local scale, x, y = UIParent:GetEffectiveScale(), GetCursorPosition()
    return x / scale, y / scale
  end
  -- What is held follows the mouse, to the side and down. Each way only counts once the mouse has gone there: whoever pulls down
  -- wants the window longer, not larger.
  local function newHandle(sideways)
    local handle, from = CreateFrame("Button", nil, window), {}
    local function follow()
      local x, y = cursor()
      from.wide = from.wide or sideways and abs(x - from.x) > WAY
      from.long = from.long or abs(y - from.y) > WAY
      if from.wide then
        saved.scale = max(SMALLEST, min(LARGEST, (from.width + x - from.x) / width))
        place()
      end
      if from.long then window:Stretch((from.height + from.y - y) / saved.scale) end
    end
    local function stop(self) self:SetScript("OnUpdate", nil) end
    handle:SetScript("OnMouseDown", function(self, mouse)
      hideTip()
      if mouse == "LeftButton" then
        from.x, from.y = cursor()
        from.width, from.height = width * saved.scale, window:GetHeight() * saved.scale
        from.wide, from.long = nil, nil
        return self:SetScript("OnUpdate", follow)          -- only while it is held
      end
      if sideways then
        saved.scale = UI.ASIDE
        place()
      end
      window:Stretch()
    end)
    handle:SetScript("OnMouseUp", stop)
    handle:SetScript("OnHide", stop)
    handle:SetScript("OnEnter", showTip)
    handle:SetScript("OnLeave", hideTip)
    return handle
  end
  local grip, edge = newHandle(true), newHandle(false)
  grip:SetSize(16, 16)
  grip:SetPoint("BOTTOMRIGHT", -2, 2)
  grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
  grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
  UI.Tip(grip, "Size", nil, "Drag down: longer\nDrag to the side: all of it larger or smaller\nRight click: its first size")
  edge:SetHeight(6)
  edge:SetPoint("BOTTOMLEFT", 1, 1)
  edge:SetPoint("BOTTOMRIGHT", -20, 1)
  edge:SetHighlightTexture(WHITE)
  edge:GetHighlightTexture():SetVertexColor(ACCENT[1], ACCENT[2], ACCENT[3], 0.5)
  UI.Tip(edge, "Length", nil, "Drag: longer or shorter\nRight click: as long as it needs to be")
  place()
  return window
end

local SIDE_WIDTH, SIDE_ROW, SIDE_ROWS = 280, 34, 9

-- A list beside a window of the game, for what there is to do there. create and update as in UI.List.
function UI.Side(title, create, update, onClose, closeTip)
  local side = UI.Window(nil, title, SIDE_WIDTH, 100, closeTip, onClose)
  side.list = UI.List(side, SIDE_ROW, create, update)
  side.list:SetPoint("TOPLEFT", PAD, -UI.TOP)
  side.list:SetPoint("BOTTOMRIGHT", -PAD, FOOT)
  -- Shows the rows beside that window, unless another addon has moved the window out of sight.
  function side:Open(frame, rows, emptyText)
    self:SetHeight(UI.TOP + FOOT + 4 + SIDE_ROW * max(1, min(#rows, SIDE_ROWS)))
    if not self:IsShown() or self.beside ~= frame then
      self.beside = frame
      self:ClearAllPoints()
      local right = frame and frame:IsVisible() and frame:GetAlpha() > 0 and frame:GetRight()
      if right and right > 0 and right < UIParent:GetWidth() then
        self:SetPoint("TOPLEFT", frame, "TOPRIGHT", 4, -12)
      else
        self:SetPoint("CENTER", UIParent, "CENTER", 380, 0)
      end
      self:Show()
    end
    self.list:SetData(rows, true, emptyText)
  end
  return side
end

local docks = 0

-- Our icon beside the cross of a window of the game or the server: it shows and hides what we have for that window.
-- parent: what it comes and goes with, if that is only a part of the window.
function UI.Dock(frame, title, text, hint, onClick, parent)
  local name = frame:GetName()
  local cross = frame.CloseButton or frame.closeButton or name and _G[name .. "CloseButton"]
  local dock = CreateFrame("Button", nil, parent or frame)
  dock:SetSize(20, 20)
  -- Some windows have a button of their own beside the cross, that of the skill tree only once its tab was open: we
  -- stand left of it. So this looks again every time the window comes up.
  local function place()
    local arrow = frame.viewBtn or parent and parent.maximizeButton
    local beside = arrow or cross
    dock:ClearAllPoints()
    if beside then
      dock:SetPoint("RIGHT", beside, "LEFT", arrow and 3 or -1, 0)       -- the arrow has an empty rim
    else
      dock:SetPoint("RIGHT", frame, "TOPRIGHT", -30, -11)                -- left of a cross in the usual place
    end
    dock:SetFrameLevel((beside or frame):GetFrameLevel() + (beside and 1 or 6))
  end
  docks = docks + 1
  local key = "dock." .. docks
  place()
  dock:SetScript("OnShow", function() BE.After(key, 0, place) end)
  UI.Skin(dock, 0, 0, 0, 1, 0.45)
  local art = dock:CreateTexture(nil, "ARTWORK")
  art:SetTexture(UI.ICON)
  art:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  art:SetPoint("TOPLEFT", 1, -1)
  art:SetPoint("BOTTOMRIGHT", -1, 1)
  dock:SetHighlightTexture(WHITE)
  dock:GetHighlightTexture():SetVertexColor(1, 1, 1, 0.25)
  -- on: what it stands for is turned on
  function dock:SetSelected(on)
    art:SetDesaturated(not on)
    if on then
      self:SetBackdropBorderColor(ACCENT[1], ACCENT[2], ACCENT[3], 1)
    else
      self:SetBackdropBorderColor(0.45, 0.45, 0.48, 1)
    end
  end
  UI.Tip(dock, title, text, hint)
  dock:SetScript("OnEnter", showTip)
  dock:SetScript("OnLeave", hideTip)
  dock:SetScript("OnClick", function()
    PlaySound("igMainMenuOptionCheckBoxOn")
    onClick()
  end)
  return dock
end

-- A bar that lies on the screen by itself and can be dragged. saved: the settings that keep its place, x and y from the
-- middle of the upper edge. fill(bar) writes its tooltip, or returns false for none. onClose, closeTip: its cross.
-- onMoved: called after it was dragged. What is in it starts 8 from the left and ends 44 from the right.
function UI.Bar(height, saved, fill, onClose, closeTip, onMoved)
  local bar = CreateFrame("Frame", nil, UIParent)
  bar.ours = "bar"
  bar:Hide()
  bar:SetSize(BAR_WIDTH, height)
  bar:SetFrameStrata("MEDIUM")
  bar:SetClampedToScreen(true)
  bar:SetMovable(true)
  bar:EnableMouse(true)
  bar:RegisterForDrag("LeftButton")
  UI.Skin(bar, 0.07, 0.07, 0.09, 0.80)

  local function place()
    bar:ClearAllPoints()
    bar:SetPoint("TOP", UIParent, "TOP", saved.x, saved.y)
  end
  bar:SetScript("OnDragStart", function(self)
    hideTip()
    self:StartMoving()
  end)
  bar:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    saved.x = self:GetCenter() - UIParent:GetCenter()
    saved.y = self:GetTop() - UIParent:GetTop()
    place()
    if onMoved then onMoved() end
  end)
  function bar:ShowTip()
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    if fill(self) == false then return GameTooltip:Hide() end
    UI.Hint("Drag: move the bar")
    GameTooltip:Show()
  end
  bar:SetScript("OnEnter", bar.ShowTip)
  bar:SetScript("OnLeave", hideTip)
  UI.Close(bar, 20, onClose, closeTip):SetPoint("TOPRIGHT")
  bar.gear = UI.Gear(bar, 14)
  bar.gear:SetPoint("TOPRIGHT", -22, -4)
  place()
  return bar
end

-- A menu: buttons below each other, menu:Put() adds one. It closes by itself once the mouse has been on it and is gone
-- for a moment; nothing runs while it is hidden.
function UI.Menu(name, title, width)
  local menu = CreateFrame("Frame", name, UIParent)
  menu:Hide()
  menu:SetFrameStrata("FULLSCREEN_DIALOG")
  menu:SetToplevel(true)
  menu:SetClampedToScreen(true)
  menu:EnableMouse(true)
  menu:SetWidth(width)
  UI.Skin(menu)
  menu.title = UI.Text(menu, "GameFontNormal")
  menu.title:SetPoint("TOPLEFT", 8, -8)
  menu.title:SetText(title)
  menu.bottom = -28
  function menu:Put(button)
    button:SetWidth(width - 16)
    button.text:SetWidth(width - 26)         -- a longer text ends in dots
    button.text:SetHeight(12)
    button:SetPoint("TOPLEFT", 8, self.bottom)
    self.bottom = self.bottom - 25
    return button
  end
  -- Buttons for these entries in the place of those before: { { label, run, tip and hint if it needs them }, ... }.
  local filled = {}
  function menu:Fill(entries)
    for i, entry in ipairs(entries) do
      local button = filled[i]
      if not button then
        button = self:Put(UI.Button(self, "", 0, function(one)
          menu:Hide()
          one.run()
        end))
        filled[i] = button
      end
      button.run = entry[2]
      button:SetLabel(entry[1])
      button.tipHint = nil
      UI.Tip(button, entry[1], entry[3], entry[4])
      button:Show()
    end
    for i = #entries + 1, #filled do filled[i]:Hide() end
    self:SetHeight(33 + #entries * 25)
  end
  menu:SetScript("OnShow", function(self) self.away = nil end)
  menu:SetScript("OnUpdate", function(self, elapsed)
    if self:IsMouseOver(6, -6, -6, 6) then
      self.away = 0
    elseif self.away then
      self.away = self.away + elapsed
      if self.away > 1 then self:Hide() end
    end
  end)
  UISpecialFrames[#UISpecialFrames + 1] = name
  return menu
end
