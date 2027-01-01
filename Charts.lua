-- BetterEbon - charts for the statistics: lines or stacked bars over an axis, a small line without one, and a map of
-- colored cells. All of it is textures that are set once when the data changes; nothing runs in between.
--
-- A chart has one axis that begins at zero, a legend as soon as there are two series, and the numbers in a tooltip. A
-- click on a name in the legend takes its series out of the chart, so that the others get the room.

local _, BE = ...
local UI = BE.UI
local C = {}
BE.Charts = C

local ipairs = ipairs
local floor, ceil, min, max, log10 = math.floor, math.ceil, math.min, math.max, math.log10
local DrawRouteLine = DrawRouteLine         -- the game's own, for the lines between flight masters

local OWN = "Interface\\AddOns\\BetterEbon\\Textures\\"
local LEFT, RIGHT, BOTTOM, ABOVE = 64, 10, 22, 12       -- room around the plot: the numbers, the labels
local LEGEND = 22                                       -- below the labels
local THICK = 24                                        -- the widest a bar gets
local FILL = 3                                          -- the width of a strip below a line
local DOTTED = 31                                       -- up to so many points each of them gets a dot
local TIMES = { 1, 5, 10, 30, 60, 120, 300, 600, 900, 1800, 3600, 7200, 10800, 14400, 21600, 43200, 86400, 172800,
  432000 }

-- Things that are used again with every redraw: Next() gives one, Done() hides those that are left.
local function pool(create)
  local list, used = {}, 0
  return {
    Next = function()
      used = used + 1
      if not list[used] then list[used] = create() end
      list[used]:Show()
      return list[used]
    end,
    Done = function()
      for i = used + 1, #list do list[i]:Hide() end
      used = 0
    end,
  }
end

-- A picture of ours that came with an update may be missing until the game was started again.
local function picture(texture, own, instead)
  texture:SetTexture(OWN .. own)
  if texture:GetTexture() then return true end
  texture:SetTexture(instead)
  return false
end

local function linePool(frame)
  return pool(function()
    local line = frame:CreateTexture(nil, "ARTWORK")
    line.width = picture(line, "Line", "Interface\\TaxiFrame\\UI-Taxi-Line") and 8 or 20
    return line
  end)
end

local function dotPool(frame)
  return pool(function()
    local dot = frame:CreateTexture(nil, "OVERLAY")
    picture(dot, "Dot", "Interface\\Buttons\\WHITE8X8")
    return dot
  end)
end

local function stripPool(frame)
  return pool(function()
    local strip = frame:CreateTexture(nil, "BACKGROUND")
    strip:SetTexture("Interface\\Buttons\\WHITE8X8")
    return strip
  end)
end

local function setDot(dot, frame, x, y, size, color)
  dot:SetVertexColor(color[1], color[2], color[3], 1)
  dot:SetSize(size, size)
  dot:ClearAllPoints()
  dot:SetPoint("CENTER", frame, "BOTTOMLEFT", x, y)
end

-- A line through all values. Where one is missing the line has a gap; a value between two gaps becomes a dot.
local function drawLine(frame, lines, dots, values, count, color, width, dotSize, xOf, yOf)
  for i = 1, count do
    local value, after = values[i], values[i + 1]
    if value then
      if after and i < count then
        local line = lines.Next()
        line:SetVertexColor(color[1], color[2], color[3], 1)
        DrawRouteLine(line, frame, xOf(i), yOf(value), xOf(i + 1), yOf(after), line.width * width)
      end
      local alone = not (after and i < count) and not values[i - 1]
      if dots and (dotSize or alone) then setDot(dots.Next(), frame, xOf(i), yOf(value), dotSize or 6, color) end
    end
  end
end

-- What lies below the line, in thin strips that fade out downwards.
local function drawFill(frame, strips, values, count, color, xOf, yOf, bottom)
  for i = 1, count - 1 do
    local value, after = values[i], values[i + 1]
    if value and after then
      local from, to = xOf(i), xOf(i + 1)
      local x = ceil(from / FILL) * FILL
      while x < to do
        local height = yOf(value + (after - value) * (x - from) / (to - from)) - bottom
        if height >= 1 then
          local strip = strips.Next()
          strip:SetGradientAlpha("VERTICAL", color[1], color[2], color[3], 0.03, color[1], color[2], color[3], 0.30)
          strip:SetSize(FILL, height)
          strip:ClearAllPoints()
          strip:SetPoint("BOTTOMLEFT", x, bottom)
        end
        x = x + FILL
      end
    end
  end
end

-- The distance between two lines of the axis: a round number, at least `raw`.
local function niceStep(raw, isTime)
  if isTime then
    for _, step in ipairs(TIMES) do
      if step >= raw then return step end
    end
    return ceil(raw / 86400) * 86400
  end
  local size = 10 ^ floor(log10(raw))
  for _, factor in ipairs({ 1, 2, 5, 10 }) do
    if factor * size >= raw then return max(1, factor * size) end
  end
end

-- --------------------------------------------------------------- chart --
-- chart:Set(data) with
--   count, labels    how many points there are, and what stands below them; only as many labels as fit, all of them with
--                    data.all
--   series           { { name, color = { r, g, b }, values = { [point] = number or nil }, note, thin }, ... }
--                    note: a number for the legend; thin: a line that only helps to compare
--   show(number)     the text of a number; isTime: these are seconds
--   bars             bars, the series on top of each other, instead of lines
--   tip(tooltip, i)  what the tooltip says about a point
--   empty            the text while there is nothing to show

function C.New(parent, width, height)
  local chart = CreateFrame("Frame", nil, parent)
  chart:SetSize(width, height)
  UI.Skin(chart, 0.04, 0.04, 0.05, 0.9, 0.20)
  local plotWidth, base = width - LEFT - RIGHT, BOTTOM + LEGEND
  local plotHeight = height - base - ABOVE
  local plot = CreateFrame("Frame", nil, chart)
  plot:SetAllPoints()
  local strips, lines, dots = stripPool(plot), linePool(plot), dotPool(plot)
  local parts = pool(function() return plot:CreateTexture(nil, "ARTWORK") end)
  local labels = pool(function() return UI.Text(chart, "GameFontDisableSmall", "CENTER") end)
  local grid, scale = {}, {}
  for i = 1, 6 do
    grid[i] = chart:CreateTexture(nil, "BORDER")
    grid[i]:SetTexture(1, 1, 1, i == 1 and 0.25 or 0.08)
    grid[i]:SetSize(plotWidth, 1)
    scale[i] = UI.Text(chart, "GameFontDisableSmall", "RIGHT")
  end
  local empty = UI.Text(chart, "GameFontDisable", "CENTER")
  empty:SetPoint("CENTER", 0, 10)

  local hidden, shown = {}, {}         -- names that were taken out, and the series that are drawn
  local data, unit, slotWidth = nil, 0, 0
  local function xOf(i) return LEFT + (i - 0.5) * slotWidth end
  local function yOf(value) return base + value * unit end

  -- the point under the mouse
  local over = CreateFrame("Frame", nil, chart)
  over:SetAllPoints()
  over:SetFrameLevel(plot:GetFrameLevel() + 2)
  over:Hide()
  local cross = over:CreateTexture(nil, "ARTWORK")
  cross:SetTexture(1, 1, 1, 0.35)
  local marks = dotPool(over)
  local function point(i)
    cross:ClearAllPoints()
    cross:SetPoint("BOTTOM", over, "BOTTOMLEFT", xOf(i), base)
    cross:SetSize(data.bars and slotWidth or 1, plotHeight)
    cross:SetAlpha(data.bars and 0.2 or 1)
    if not data.bars then
      for _, one in ipairs(shown) do
        if one.values[i] and not one.thin then
          setDot(marks.Next(), over, xOf(i), yOf(one.values[i]), 12, { 0.04, 0.04, 0.05 })
          setDot(marks.Next(), over, xOf(i), yOf(one.values[i]), 9, one.color)
        end
      end
    end
    marks.Done()
    over:Show()
  end
  local slots = pool(function()
    local slot = CreateFrame("Frame", nil, chart)
    slot:SetFrameLevel(plot:GetFrameLevel() + 3)
    slot:EnableMouse(true)
    slot:SetScript("OnEnter", function(self)
      point(self.index)
      if not data.tip then return end
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      data.tip(GameTooltip, self.index)
      GameTooltip:Show()
    end)
    slot:SetScript("OnLeave", function()
      over:Hide()
      GameTooltip:Hide()
    end)
    return slot
  end)

  local names = pool(function()
    local name = CreateFrame("Button", nil, chart)
    name:SetHeight(16)
    name:SetFrameLevel(plot:GetFrameLevel() + 3)
    name.box = name:CreateTexture(nil, "ARTWORK")
    name.box:SetSize(10, 10)
    name.box:SetPoint("LEFT")
    name.text = UI.Text(name, "GameFontHighlightSmall")
    name.text:SetPoint("LEFT", 15, 0)
    name:SetScript("OnClick", function(self)
      PlaySound("igMainMenuOptionCheckBoxOn")
      hidden[self.series] = not hidden[self.series] or nil
      chart:Draw()
    end)
    name:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_TOP")
      GameTooltip:SetText(self.series, 1, 0.82, 0)
      UI.Hint(hidden[self.series] and "Click: show it again" or "Click: leave it out")
      GameTooltip:Show()
    end)
    name:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return name
  end)

  -- The names in one row, with their notes or without. Returns where it ends.
  local function putNames(series, notes)
    local x = LEFT
    for _, one in ipairs(series) do
      local name = names.Next()
      name.series = one.name
      name.box:SetTexture(one.color[1], one.color[2], one.color[3], 1)
      name.text:SetText(one.name .. (notes and one.note and "  |cff909090" .. one.note .. "|r" or ""))
      name:SetWidth(name.text:GetStringWidth() + 15)
      name:SetAlpha(hidden[one.name] and 0.35 or 1)
      name:ClearAllPoints()
      name:SetPoint("BOTTOMLEFT", x, 5)
      x = x + name:GetWidth() + 18
    end
    names.Done()
    return x
  end

  local function drawLegend()
    local series = #data.series > 1 and data.series or {}
    if putNames(series, true) - 18 > chart:GetWidth() - RIGHT then putNames(series) end      -- there is no room for the notes
  end

  -- Only what is drawn counts for the height of the axis.
  local function highest()
    local top = 0
    for i = 1, data.count do
      local sum = 0
      for _, one in ipairs(shown) do
        local value = one.values[i] or 0
        sum = data.bars and sum + value or max(sum, value)
      end
      top = max(top, sum)
    end
    return top
  end

  local function drawAxis(top)
    local step = top > 0 and niceStep(top / 4, data.isTime) or 1
    local steps = top > 0 and ceil(top / step - 0.001) or 0
    unit = steps > 0 and plotHeight / (steps * step) or 0
    for i = 1, #grid do
      local used = i - 1 <= steps
      UI.Show(grid[i], used)
      UI.Show(scale[i], used and steps > 0)
      if used then
        local y = yOf((i - 1) * step)
        grid[i]:SetPoint("BOTTOMLEFT", LEFT, y)
        scale[i]:SetPoint("RIGHT", chart, "BOTTOMLEFT", LEFT - 6, y)
        scale[i]:SetText(i == 1 and "0" or data.show((i - 1) * step))
      end
    end
  end

  local function drawBars()
    local thick = min(THICK, max(2, floor(slotWidth) - (slotWidth >= 5 and 2 or 1)))
    for i = 1, data.count do
      local y = base + 1
      for _, one in ipairs(shown) do
        local size = (one.values[i] or 0) * unit
        if size >= 0.5 then
          local part = parts.Next()
          part:SetTexture(one.color[1], one.color[2], one.color[3], 1)
          part:SetSize(thick, max(1, size - (size > 3 and 1 or 0)))       -- a gap between two parts
          part:ClearAllPoints()
          part:SetPoint("BOTTOM", plot, "BOTTOMLEFT", xOf(i), y)
          y = y + size
        end
      end
    end
  end

  local function drawLines()
    local full = 0
    for _, one in ipairs(shown) do
      if not one.thin then full = full + 1 end
    end
    for pass = 1, 2 do                    -- those that only help to compare come first, below the others
      for _, one in ipairs(shown) do
        if (pass == 1) == (one.thin or false) then
          if full == 1 and not one.thin then
            drawFill(plot, strips, one.values, data.count, one.color, xOf, yOf, base)
          end
          drawLine(plot, lines, dots, one.values, data.count, one.color, one.thin and 0.6 or 1,
            not one.thin and data.count <= DOTTED and 6 or nil, xOf, yOf)
        end
      end
    end
  end

  function chart:Draw()
    over:Hide()
    shown = {}
    for _, one in ipairs(data.series) do
      if not hidden[one.name] or #data.series == 1 then shown[#shown + 1] = one end
    end
    local top = highest()
    empty:SetText(#shown == 0 and #data.series > 0 and "All of it is left out. Click a name below to show it again."
      or top <= 0 and (data.empty or "Nothing counted yet.") or "")
    slotWidth = plotWidth / max(1, data.count)
    drawAxis(top)
    drawLegend()
    if top > 0 then
      if data.bars then drawBars() else drawLines() end
      for i = 1, data.count do
        local slot = slots.Next()
        slot.index = i
        slot:SetSize(slotWidth, plotHeight)
        slot:ClearAllPoints()
        slot:SetPoint("BOTTOMLEFT", LEFT + (i - 1) * slotWidth, base)
      end
    end
    local every = max(1, ceil(46 / slotWidth))
    for i = 1, data.count do
      if data.labels[i] and (data.all or (data.count - i) % every == 0) then
        local label = labels.Next()
        label:ClearAllPoints()
        label:SetText(data.labels[i])
        -- the last one may not run over the edge
        label:SetPoint("TOP", chart, "BOTTOMLEFT", min(xOf(i), width - 4 - label:GetStringWidth() / 2), base - 5)
      end
    end
    for _, one in ipairs({ strips, lines, dots, parts, slots, labels }) do one.Done() end
  end

  function chart:Set(new)
    data = new
    self:Draw()
  end
  return chart
end

-- ----------------------------------------------------------- small line --
-- spark:Set(values, color): only how it went, without numbers.

function C.Spark(parent, width, height)
  local spark = CreateFrame("Frame", nil, parent)
  spark:SetSize(width, height)
  local strips, lines = stripPool(spark), linePool(spark)
  function spark:Set(values, color)
    local top, count = 0, #values
    for _, value in ipairs(values) do top = max(top, value) end
    if top > 0 and count > 1 then
      local function xOf(i) return 1 + (i - 1) * (width - 2) / (count - 1) end
      local function yOf(value) return 1 + value * (height - 3) / top end
      drawFill(self, strips, values, count, color, xOf, yOf, 0)
      drawLine(self, lines, nil, values, count, color, 0.75, nil, xOf, yOf)
    end
    strips.Done()
    lines.Done()
  end
  return spark
end

-- --------------------------------------------------------------- cells --
-- A map of cells, the stronger the color the more. cells:Set(row, column, share), share from 0 to 1 or nil for nothing.
-- onEnter(tooltip, row, column) fills the tooltip of a cell.

local NOTHING = { 0.09, 0.09, 0.11 }
local FAINT = 0.12                       -- the color of the least that is more than nothing

function C.Cells(parent, rows, columns, width, height, onEnter)
  local map, cells = CreateFrame("Frame", nil, parent), {}
  map:SetSize(columns * width, rows * height)
  for row = 1, rows do
    cells[row] = {}
    for column = 1, columns do
      local cell = CreateFrame("Frame", nil, map)
      cell:SetSize(width - 2, height - 2)
      cell:SetPoint("TOPLEFT", (column - 1) * width, -(row - 1) * height)
      cell:EnableMouse(true)
      cell.color = cell:CreateTexture(nil, "ARTWORK")
      cell.color:SetAllPoints()
      cell.edge = cell:CreateTexture(nil, "BACKGROUND")
      cell.edge:SetPoint("TOPLEFT", -1, 1)
      cell.edge:SetPoint("BOTTOMRIGHT", 1, -1)
      cell.edge:SetTexture(1, 1, 1, 0.8)
      cell.edge:Hide()
      cell:SetScript("OnEnter", function(self)
        self.edge:Show()
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        onEnter(GameTooltip, row, column)
        GameTooltip:Show()
      end)
      cell:SetScript("OnLeave", function(self)
        self.edge:Hide()
        GameTooltip:Hide()
      end)
      cells[row][column] = cell
    end
  end
  function map:Set(row, column, share)
    local part, color = share and share > 0 and FAINT + (1 - FAINT) * min(1, share) or 0, {}
    for i = 1, 3 do color[i] = NOTHING[i] + (UI.ACCENT[i] - NOTHING[i]) * part end
    cells[row][column].color:SetTexture(color[1], color[2], color[3], 1)
  end
  return map
end
