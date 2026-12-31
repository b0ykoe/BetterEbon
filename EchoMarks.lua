-- BetterEbon - Marks in the server's Echoes window: which echoes of the run fit the build of EchoBuild.lua, and
-- which can go. They sit on the icons of its left side, the echoes you have:
--   green check   the build wants it, in whatever quality
--   red cross     the build does not want it
--   star          the build wants it, and the player has marked it as mandatory
--   red "-2"      the build wants it, but two stacks less
-- Both can be turned off and have another color, on the page "Colors".
--
-- Only marks, nothing here spends an Orb. The server's UI puts the icons together anew for every change and then
-- sets the height of the frame they are in: that is the sign to look at them again.

local _, BE = ...
local UI, E = BE.UI, BE.Echoes
local K = {}
BE.Marks = K

local ipairs, format = ipairs, string.format

local grid                  -- the server's frame with the icons; it exists once the window was open
local marks = {}            -- icon -> { fits, must, gone, less, echo }; echo = its entry of E.Compare(), nil without a mark

local function showTip(button)
  local echo = marks[button].echo
  if not echo then return end
  GameTooltip:AddLine(" ")
  if echo.must then GameTooltip:AddLine("Mandatory", 1, 0.82, 0) end
  if echo.extra == 0 then
    GameTooltip:AddLine(format("Fits your build: you have %d of %d", echo.have, echo.want), 0.25, 1, 0.25)
  elseif echo.want == 0 then
    GameTooltip:AddLine("Not in your build: it can go", 1, 0.38, 0.38)
  else
    local text = format("Your build wants %d, you have %d: %d can go", echo.want, echo.have, echo.extra)
    GameTooltip:AddLine(text, 1, 0.38, 0.38)
  end
  local quality = E.QualityNote(echo)
  if quality then GameTooltip:AddLine(quality, 1, 1, 1, true) end
  local upgrade = E.UpgradeNote(echo)
  if upgrade then GameTooltip:AddLine(upgrade, 1, 1, 1, true) end
  if echo.extra > 0 and echo.loose > 0 then
    GameTooltip:AddLine("An Orb of Lost Memories turns it into a new choice: with \"Match run\" under /be echoes, or with "
      .. "the Orb at the top of this window.", 0.7, 0.7, 0.7, true)
  end
  if echo.extra > echo.loose then
    GameTooltip:AddLine("A permanent one can only go once you free its slot.", 0.7, 0.7, 0.7, true)
  end
  GameTooltip:Show()
end

local function newMark(button)
  local top = button.overlayFrame           -- above the rings of the icons beside it
  local function icon(texture)
    local region = top:CreateTexture(nil, "OVERLAY", nil, 7)
    region:SetTexture(texture)
    region:SetSize(18, 18)
    region:SetPoint("CENTER", button, "TOP", -17, -42)      -- the lower left corner, the only one that is free
    return region
  end
  local mark = { fits = icon("Interface\\RaidFrame\\ReadyCheck-Ready"),
    gone = icon("Interface\\RaidFrame\\ReadyCheck-NotReady"), must = icon(UI.STAR) }
  mark.less = top:CreateFontString(nil, "OVERLAY")
  mark.less:SetFont("Fonts\\FRIZQT__.TTF", 14, "OUTLINE")
  mark.less:SetPoint("CENTER", button, "TOP", -17, -42)
  marks[button] = mark
  button:HookScript("OnEnter", showTip)
  return mark
end

-- A mark in a color of the player. The pictures of the game are green and red by themselves.
local function tint(picture, key)
  local color = BE.db.colors[key]
  picture:SetDesaturated(color and true or false)
  if color then picture:SetVertexColor(color[1], color[2], color[3]) else picture:SetVertexColor(1, 1, 1) end
end

local function paint()
  local shown = BE.db.marks
  local gone = BE.Color("gone")
  local state = (shown.fits or shown.gone) and E.FitsClass() and E.KnowsRun() and E.Compare()
  for _, button in ipairs({ grid:GetChildren() }) do
    -- counts: only the echoes you have carry them, not the gray ones of a wishlist
    local echo = state and button.counts and button.spellId and state.byKey[E.KeyOf(button.spellId)] or nil
    local mark = marks[button] or echo and button.overlayFrame and newMark(button)
    if mark then
      mark.echo = echo
      tint(mark.fits, "fits")
      tint(mark.gone, "gone")
      mark.less:SetTextColor(gone[1], gone[2], gone[3])
      local fits = echo and echo.extra == 0 and shown.fits
      UI.Show(mark.fits, fits and not echo.must)
      UI.Show(mark.must, fits and echo.must)
      UI.Show(mark.gone, echo and echo.want == 0 and shown.gone)
      UI.Show(mark.less, echo and echo.want > 0 and echo.extra > 0 and shown.gone)
      mark.less:SetText(echo and "-" .. echo.extra or "")
    end
  end
end

-- For every change of the build or the run. A closed window is drawn anew when it opens.
function K.Refresh()
  if grid and grid:IsVisible() then paint() end
end

local function attach()
  if grid then return end
  local scroll = ProjectEbonholdEchoJournalMyRunScroll
  grid = scroll and scroll:GetScrollChild()
  if not grid then return end
  hooksecurefunc(grid, "SetHeight", function() BE.Safe(paint) end)
  paint()
end

BE.OnColor(K.Refresh)

BE.OnReady(function()
  local journal = ProjectEbonhold.EchoJournal
  if type(journal) ~= "table" or type(journal.Show) ~= "function" then return end
  hooksecurefunc(journal, "Show", function() BE.Safe(attach) end)
  attach()
end)
