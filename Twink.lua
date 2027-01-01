-- BetterEbon - Twink helper: what is left to do for this character, a tab of the small window at the side (SideWindow.lua).
--
-- Each line is one part of a character that has a build or a template: its talents, its echoes, the echoes to banish, its
-- affixes and its action bars. The line says how far it is, its button does the next step, and the box beside it lets it go
-- on by itself where there is such a mode. The parts add themselves here with K.Add() and do the work with what their own
-- pages use, so nothing happens here that does not happen there: what costs something asks before.
--
-- Nothing is looked at while it is hidden, and in combat only what a new level brings.

local _, BE = ...
local UI = BE.UI
local K = {}
BE.Twink = K

local ipairs, pairs = ipairs, pairs

local ROW = 38               -- the height of a line
local BUTTON = 82
local HEAD = 16              -- the heads of the columns
local PAUSE = 0.4            -- seconds: events come in bursts
local ORDER = { "talents", "echoes", "bans", "affixes", "bars" }

-- { key, name, icon, page = the one it belongs to, about = what the line is for,
--   look() -> { text = how far it is, in up to 28 letters; more = the same with all there is to say; label, run() = its
--     button, hint = what a click does. Without them it waits for something, or is done: nothing is left; now = it can be
--     done right now; done = nothing is left; right = true: the right click of the part is there, too },
--   right = { run, hint }: what a right click on its button does,
--   auto = { get, set, tip, mild } = the box beside it; mild = it is not what the rules of the server could mean,
--   events = what may change it, calm = only looked at out of combat }
local parts = {}
local pane                   -- the frame of the tab
local rows = {}
local stale = {}             -- [key] = true: has to be looked at again

function K.Add(part) parts[part.key] = part end

local function isOpen() return pane ~= nil and pane:IsVisible() end

-- ---------------------------------------------------------------- rows --

local function showTip(row)
  local part, item = row.part, row.item
  GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
  GameTooltip:SetText(part.name, 1, 0.82, 0)
  GameTooltip:AddLine(part.about, 1, 1, 1, true)
  if item then GameTooltip:AddLine(item.more or item.text, 0.7, 0.7, 0.7, true) end
  UI.Hint("Click: open its page")
  GameTooltip:Show()
end

local function newRow(key, y)
  local part = parts[key]
  local row = CreateFrame("Button", nil, pane)
  row.part = part
  row:SetPoint("TOPLEFT", UI.PAD, y)
  row:SetSize(pane.inner, ROW - 4)
  row:SetHighlightTexture("Interface\\Buttons\\WHITE8X8")
  row:GetHighlightTexture():SetVertexColor(1, 1, 1, 0.05)
  local icon = row:CreateTexture(nil, "ARTWORK")
  icon:SetSize(24, 24)
  icon:SetPoint("LEFT", 2, 0)
  icon:SetTexture(part.icon)
  icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  row.button = UI.Button(row, "", BUTTON, function(_, mouse)
    local item = part.look()                -- as it is now, not as it was painted
    local run = item.run
    if mouse == "RightButton" and item.right then run = part.right.run end
    if run then run() else BE.Print(item.more or item.text) end
    K.Refresh(key)
  end)
  if part.right then row.button:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
  row.button:SetPoint("RIGHT", 0, 0)
  if part.auto then
    row.check = UI.CheckMark(row)
    row.check:SetPoint("RIGHT", row.button, "LEFT", -UI.GAP, 0)
    row.check:SetScript("OnClick", function(self)
      PlaySound("igMainMenuOptionCheckBoxOn")
      part.auto.set(self:GetChecked() and true or false)
      K.Refresh()
    end)
    row.check:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:SetText(part.name .. " by itself", 1, 0.82, 0)
      GameTooltip:AddLine(part.auto.tip .. (part.auto.mild and "" or BE.Always.RISK), 1, 1, 1, true)
      UI.Hint("Click: turn it on or off")
      GameTooltip:Show()
    end)
    row.check:SetScript("OnLeave", function() GameTooltip:Hide() end)
  end
  row.name = UI.Text(row, "GameFontHighlight")
  row.name:SetPoint("TOPLEFT", 32, -3)
  row.name:SetText(part.name)
  row.text = UI.Text(row, "GameFontHighlightSmall")
  row.text:SetPoint("TOPLEFT", 32, -19)
  row.text:SetPoint("RIGHT", -BUTTON - 2 * UI.GAP - 22, 0)
  row.text:SetHeight(12)
  row:SetScript("OnEnter", showTip)
  row:SetScript("OnLeave", function() GameTooltip:Hide() end)
  row:SetScript("OnClick", function()
    PlaySound("igMainMenuOptionCheckBoxOn")
    BE.OpenPage(part.page)
  end)
  return row
end

local function paint()
  if not isOpen() then return end
  local fighting = UnitAffectingCombat("player")
  for key, row in pairs(rows) do
    local part = row.part
    if stale[key] and not (part.calm and fighting) then
      stale[key] = nil
      local ok, item = BE.Safe(part.look)
      item = ok and item or { text = "Not known right now" }
      row.item = item
      row.text:SetText((item.done and "|cff40ff40" or item.now and "|cffffd100" or "|cffb0b0b6") .. item.text .. "|r")
      row.button:SetLabel(item.label or item.done and "Done" or "Waiting")
      row.button:SetActive(item.run ~= nil)
      row.button:SetSelected(item.run and item.now)
      row.button.tipHint = nil
      UI.Tip(row.button, item.label or part.name, item.more or item.text, item.run and "Click: " .. item.hint
        .. (item.right and "\nRight click: " .. part.right.hint or ""))
    end
    if not row.item then
      row.text:SetText("|cffb0b0b6After the fight|r")
      row.button:SetLabel("Waiting")
      row.button:SetActive(false)
    end
    if row.check then row.check:SetChecked(part.auto.get() and true or false) end
  end
end

-- key: the part that may have changed, all of them without one. The parts call it, too.
function K.Refresh(key)
  if not isOpen() then return end
  if key then stale[key] = true else
    for _, each in ipairs(ORDER) do stale[each] = true end
  end
  BE.Once("twink.paint", PAUSE, paint)
end

-- ----------------------------------------------------------------- tab --

-- [event] = what runs for it while the tab is open.
local handlers = {}

local function listen(on)
  for event, fn in pairs(handlers) do
    if on then BE.On(event, fn) else BE.Off(event, fn) end
  end
end

local function build(window, top)
  pane = CreateFrame("Frame", nil, window)
  pane:SetAllPoints()
  pane:Hide()
  pane.inner = window.inner
  local left = UI.Text(pane, "GameFontDisableSmall")
  left:SetPoint("TOPLEFT", UI.PAD + 2, -top)
  left:SetText("What is left to do")
  local right = UI.Text(pane, "GameFontDisableSmall", "CENTER")
  right:SetPoint("TOP", pane, "TOPRIGHT", -UI.PAD - BUTTON - UI.GAP - 11, -top)
  right:SetText("auto")
  for number, key in ipairs(ORDER) do
    rows[key] = newRow(key, -top - HEAD - (number - 1) * ROW)
    for _, event in ipairs(parts[key].events or {}) do
      local before = handlers[event]
      handlers[event] = function(unit)
        if before then before(unit) end
        if event ~= "UNIT_INVENTORY_CHANGED" or unit == "player" then K.Refresh(key) end
      end
    end
  end
  handlers.PLAYER_REGEN_ENABLED = function() BE.Once("twink.paint", PAUSE, paint) end       -- what had to wait

  local setup = UI.Button(pane, "Set up this character", pane.inner, function() BE.Setup.Open("twink") end)
  setup:SetPoint("BOTTOMLEFT", UI.PAD, UI.FOOT)
  UI.Tip(setup, "Set up this character", "Takes over echoes, banish list, talents, affix wishes, waystones and bars "
    .. "from another character of yours, a template, or a code somebody has sent you. You see first what each part does.",
    "Click: open it")
  pane:SetScript("OnShow", function()
    listen(true)
    K.Refresh()
  end)
  pane:SetScript("OnHide", function() listen(false) end)
  BE.Side.Fit("twink", HEAD + #ORDER * ROW)
  return pane
end

BE.Side.Add({ key = "twink", name = "Twink", title = "Twink helper", icon = "Interface\\Icons\\XP_Icon", build = build,
  page = { "twink", "Twink Helper" } })
