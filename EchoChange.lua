-- BetterEbon - Change build: single echoes more or less than in the build that was pasted.
--
-- The list that the page of EchoBuild.lua shows in place of its own while "Change build" is on. A click asks for one
-- more stack of an echo, a right click for one less, as in the wishlists of the server's own Echo Journal. Every
-- quality has a row of its own, because the build names one, too.
--
-- The changes themselves are kept and counted in by EchoBuild.lua.

local _, BE = ...
local UI, E = BE.UI, BE.Echoes
local C = {}
BE.EchoChange = C

local ipairs, pairs, format, lower = ipairs, pairs, string.format, string.lower
local concat, sort = table.concat, table.sort

local MANY = 5              -- stacks for one click with Shift

local items = {}            -- spellId -> its row
local catalog               -- the rows of all echoes this class can have, by name; put together on first use

local function database() return ProjectEbonhold.PerkDatabase or {} end

-- { id, name, icon, quality, note, text }; text is what the search looks through.
local function itemOf(id)
  local item = items[id]
  if not item then
    item = E.NewItem(id)
    local entry, about = database()[id], { E.QUALITIES[item.quality] }
    for _, family in ipairs(entry and entry.families or {}) do about[#about + 1] = family end
    item.note = concat(about, ", ")
    item.text = lower(item.name .. " " .. item.note)
    items[id] = item
  end
  return item
end

local function byName(a, b)
  if a.name ~= b.name then return a.name < b.name end
  if a.quality ~= b.quality then return a.quality > b.quality end
  return a.id < b.id
end

local function readCatalog()
  if catalog then return end
  catalog = {}
  for id in pairs(database()) do
    if GetSpellInfo(id) and E.IsForClass(id) then catalog[#catalog + 1] = itemOf(id) end
  end
  sort(catalog, byName)
end

-- What is changed, the rest of the build, and every other echo.
local function collect(terms)
  readCatalog()
  local changed, inside, others = {}, {}, {}
  local function add(part, item)
    if #terms == 0 or BE.HasAll(item.text, terms) then part[#part + 1] = item end
  end
  local listed = {}
  for _, id in ipairs(E.ListWanted()) do
    local now, before = E.StacksWanted(id)
    add(now ~= before and changed or inside, itemOf(id))
    listed[id] = true
  end
  for _, item in ipairs(catalog) do
    if not listed[item.id] then add(others, item) end
  end
  sort(changed, byName)
  sort(inside, byName)

  local rows = {}
  local function section(title, note, part)
    if #part == 0 then return end
    rows[#rows + 1] = { header = title, note = note }
    for _, item in ipairs(part) do rows[#rows + 1] = item end
  end
  section("Changed by you", "other than in the build you pasted", changed)
  section("In the build", "as you pasted it", inside)
  section("Not in the build", "all other echoes of your class", others)
  return rows
end

-- ---------------------------------------------------------------- list --

local function amount(stacks) return stacks > 0 and stacks .. "x" or "none" end

local function showTip(self)
  local item = self.item
  if not item or item.header then return end
  local now, before = E.StacksWanted(item.id)
  local effect, obstacle = E.EffectOf(item.id), E.ObstacleOf(item.id)
  GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
  GameTooltip:SetText(E.NameOf(item.id), 1, 1, 1)
  if effect then GameTooltip:AddLine(effect, 1, 0.82, 0, true) end
  GameTooltip:AddLine(" ")
  GameTooltip:AddDoubleLine("In the build", amount(now), 1, 0.82, 0, 1, 1, 1)
  if now ~= before then GameTooltip:AddDoubleLine("As you pasted it", amount(before), 1, 0.82, 0, 1, 1, 1) end
  GameTooltip:AddDoubleLine("In this run", E.ListQualities(E.HeldOf(item.id)), 1, 0.82, 0, 1, 1, 1)
  GameTooltip:AddDoubleLine("At most", E.MostOf(item.id) .. "x", 1, 0.82, 0, 1, 1, 1)
  if obstacle then GameTooltip:AddLine("It cannot be offered now: " .. obstacle .. ".", 1, 0.56, 0.25, true) end
  UI.Hint(format("Click: one more, with Shift %d", MANY))
  UI.Hint(format("Right click: one less, with Shift %d", MANY))
  GameTooltip:Show()
end

local function createRow(row)
  UI.ItemRow(row)
  E.AddStar(row)
  row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  row:SetScript("OnClick", function(self, button)
    local item = self.item
    if not item or item.header then return end
    PlaySound("igMainMenuOptionCheckBoxOn")
    E.ChangeStacks(item.id, (button == "RightButton" and -1 or 1) * (IsShiftKeyDown() and MANY or 1))
    showTip(self)
  end)
  row:SetScript("OnEnter", showTip)
  row:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

local function updateRow(row, item)
  row:SetStar(nil)
  if UI.FillItemRow(row, item) then return end
  local now, before = E.StacksWanted(item.id)
  if now > 0 then row:SetStar(E.IsMust(item.id)) end
  local obstacle = E.ObstacleOf(item.id)
  row.icon:SetTexture(item.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
  row.name:SetText(E.NameOf(item.id))
  if obstacle then row.note:SetText("|cffff9040" .. obstacle .. "|r") end
  row.count:SetText((now > 0 or before > 0) and now .. "x" or "")
  row.price:SetText(now == before and "" or before == 0 and "|cff40ff40added|r" or format("|cffffd100was %dx|r", before))
end

-- The list for a page. list:Search(text) puts its rows together anew, list:Refresh() only brings their numbers up to date.
function C.NewList(page)
  local list = UI.List(page, 34, createRow, updateRow)
  function list:Search(text) self:SetData(collect(BE.ParseSearch(text)), false, "No echo fits.") end
  return list
end

-- The lines above it.
function C.Status()
  local now, before, changed = E.CountWanted()
  local text = format("|cffffd100%s|r: %d echoes, %d as pasted, %d changed\n"
    .. "Click: one more, right click: one less, star: mandatory.\n"
    .. "\"Match run\" forgets what is not in the build.", E.Title(), now, before, changed)
  if now > before then
    text = format("%s\n|cffff9040%d more than pasted: your run may have no room for all.|r", text, now - before)
  end
  return text
end

-- ---------------------------------------------------------------- undo --

StaticPopupDialogs["BETTEREBON_UNDO_BUILD"] = {
  text = "Go back to the build as you pasted it? You have changed %d of its echoes.",
  button1 = YES, button2 = NO,
  OnAccept = function() E.UndoChanges() end,
  timeout = 0, whileDead = 1, hideOnEscape = 1,
}

function C.AskToUndo()
  local _, _, changed = E.CountWanted()
  if changed > 0 then StaticPopup_Show("BETTEREBON_UNDO_BUILD", changed) end
end
