-- BetterEbon - Waystones: the shortcuts of the server's Toolbelt, each with a note of the player.
--
-- The Toolbelt has ten places for waystones. The page "Waystones" lists them, and so does a tab of the small window at the side
-- (SideWindow.lua): a click travels there, the box beside it is for a note, like the boss that is near it. Notes belong to the
-- waystone and are the same for every character. The menu of the icon "Waystones" on the info bar (QuickButtons.lua) shows
-- them, too. The raids are beside them in both places: RaidWays.lua.
--
-- For ShareBuild.lua they are a part of the setup of a character: the code has the places and their notes. Importing it sets
-- the places through the server's own UI, one after the other, and leaves out what the account has not discovered. What each
-- character has in its places is kept, so that a new one can take it over.

local _, BE = ...
local UI = BE.UI
local W = {}
BE.Ways = W

local ipairs, pairs, next, tonumber, type = ipairs, pairs, next, tonumber, type
local format, concat, min = string.format, table.concat, math.min

local PLACES = 10            -- of the Toolbelt, counted from 0
local LETTERS = 40           -- of a note
local PAUSE = 0.5            -- seconds between two places that are set: the server does not like many messages at once
local ROW, NAME = 26, 180    -- in the small window

local page
local lists = {}             -- the ten rows, once for each place they are shown in: { frame, long = with the zone, top = only in the
                             -- small window: where they begin, and there is only one empty place, [slot] = row }
local queue                  -- the places still to be set: { { slot, id }, ... }

local function saved() return BE.db.ways end
local function belt() return ProjectEbonhold.ToolbeltService end

-- [place, 0 to 9] = the number of its waystone; nil until the server has said it.
local function placesNow()
  local state = belt() and belt().GetState and belt().GetState()
  return state and state.received and state.waystones or nil
end

function W.StoneOf(id)
  local service = ProjectEbonhold.CheckpointService
  for _, stone in ipairs(service and service.GetCheckpoints and service.GetCheckpoints() or {}) do
    if stone.id == id then return stone end
  end
end

-- "Stormwind, Elwynn"
function W.NameOf(id)
  local stone = W.StoneOf(id)
  return stone and stone.name or "Waystone " .. id
end

-- "Stormwind"
local function shortName(id) return W.NameOf(id):match("^[^,]+") end

function W.NoteOf(id) return saved().notes[id] end

-- { slot, id, name, note } of every place that is taken, in their order.
function W.List()
  local list, places = {}, placesNow() or {}
  for slot = 0, PLACES - 1 do
    local id = places[slot]
    if id then list[#list + 1] = { slot = slot, id = id, name = W.NameOf(id), note = W.NoteOf(id) } end
  end
  return list
end

local function mayTravel()
  if not UnitAffectingCombat("player") then return not UnitCastingInfo("player") end
  UIErrorsFrame:AddMessage(ERR_NOT_IN_COMBAT, 1, 0.1, 0.1)
end

function W.Travel(slot)
  if belt() and mayTravel() then belt().UseWaystone(slot) end
end

-- To a waystone that needs no place in the Toolbelt, like a click on it on the world map.
function W.TravelTo(id)
  local service = ProjectEbonhold.CheckpointService
  if id and service and service.UseCheckpoint and mayTravel() then service.UseCheckpoint(id) end
end

function W.OpenBelt()
  if SlashCmdList.EBONHOLDTOOLBELT then SlashCmdList.EBONHOLDTOOLBELT("") end
end

-- ---------------------------------------------------------------- rows --

local function paint()
  local places = placesNow()
  local taken = 0
  for slot = 0, PLACES - 1 do
    if places and places[slot] then taken = taken + 1 end
  end
  if page then
    page.status:SetText(places and format("%d of %d places are taken. A note stays with its waystone, on all of your characters.",
      taken, PLACES) or "Waiting for the server to send your Toolbelt ...")
  end
  for _, list in ipairs(lists) do
    local lines, empty = 0, false
    for slot = 0, list.frame:IsVisible() and PLACES - 1 or -1 do
      local row = list[slot]
      local id, before = places and places[slot], row.id
      row.id = id
      UI.Show(row.note, id)
      if list.top then
        local shown = id or not empty
        empty = empty or not id
        UI.Show(row.go, shown)
        if shown then
          row.go:SetPoint("TOPLEFT", UI.PAD, -list.top - lines * ROW)
          lines = lines + 1
        end
      end
      if id then
        row.go:SetLabel(list.long and W.NameOf(id) or shortName(id))
        UI.Tip(row.go, W.NameOf(id), "Not in combat and not in flight.", "Click: travel there")
        if id ~= before or not row.note:HasFocus() then row.note:SetText(W.NoteOf(id) or "") end
      else
        row.go:SetLabel("|cff909090Empty|r")
        UI.Tip(row.go, "Empty place", places and "You choose its waystone in the Toolbelt." or "The server has not sent your "
          .. "Toolbelt yet.", "Click: open the Toolbelt")
      end
    end
    if lines > 0 then BE.Side.Fit("ways", lines * ROW) end
  end
end

-- The rows for a frame, still without a place there. long: with the zone behind the name.
local function newRows(frame, name, note, long)
  local list = { frame = frame, long = long }
  for slot = 0, PLACES - 1 do
    local row = {}
    list[slot] = row
    row.go = UI.Button(frame, "", name, function()
      if row.id then W.Travel(slot) else W.OpenBelt() end
    end)
    row.go.number = UI.Text(row.go, "GameFontDisableSmall", "RIGHT")          -- so that all names begin below each other
    row.go.number:SetPoint("LEFT", 6, 0)
    row.go.number:SetWidth(16)
    row.go.number:SetText(slot + 1)
    row.go.text:ClearAllPoints()               -- like a list, not like a button
    row.go.text:SetPoint("LEFT", 30, 0)
    row.go.text:SetPoint("RIGHT", -6, 0)
    row.go.text:SetHeight(12)
    row.go.text:SetJustifyH("LEFT")
    row.note = UI.EditBox(frame, note, "Your note, e.g. a boss", function(text)
      if not row.id then return end
      text = BE.Trim(text)
      saved().notes[row.id] = text ~= "" and text or nil
      BE.Once("ways.notes", 0.3, paint)        -- the same note in the other place
    end)
    row.note:SetMaxLetters(LETTERS)
    row.note:SetScript("OnEscapePressed", row.note.ClearFocus)       -- it must not empty the note
    UI.Tip(row.note, "Your note", "It belongs to this waystone, on all of your characters. The menu of the icon "
      .. "\"Waystones\" on the info bar shows it, and \"Export\" takes it along.")
  end
  lists[#lists + 1] = list
  return list
end

local function changeButton(parent, width)
  local button = UI.Button(parent, "Change the places", width, W.OpenBelt)
  UI.Tip(button, "Change the places", "The Toolbelt of the server: point at \"Waystones\" there. A right click frees a place, a "
    .. "click on an empty one chooses a waystone.", "Click: open or close the Toolbelt")
  return button
end

local function ask()
  if belt() and not placesNow() then belt().Request() end
end

-- ------------------------------------------------- page and side window --

function W.BuildPage(parent, top)
  page = UI.Page(parent, top, 3)
  page:Put(changeButton(page, 0))
  page:Put(W.SideButton(page, "ways"))
  page.status = page:Status()
  local list = newRows(page, 0, 0, true)
  for slot = 0, PLACES - 1 do
    page:Put(list[slot].go)
    page:Put(list[slot].note, 2)
  end
  function page:Refresh()
    ask()
    self:Sync()
    paint()
  end
  return page
end

-- key: the tab of the small window it opens. RaidWays.lua has one, too.
function W.SideButton(parent, key)
  local button = UI.Button(parent, "Show it at the side", 0, function() BE.Side.SetShown(true, key) end)
  UI.Tip(button, "Show it at the side", "The same list in the small window that stays on the screen while you play. /be side "
    .. "shows and hides that one, too.", "Click: open it there")
  return button
end

BE.Side.Add({ key = "ways", name = "Waystones", title = "Waystones", icon = "Interface\\Icons\\Spell_Arcane_PortalDalaran",
  page = { "ways", "Waystones" }, build = function(window, top)
    local tab = CreateFrame("Frame", nil, window)
    tab:SetAllPoints()
    tab:Hide()
    local list = newRows(tab, NAME, window.inner - NAME - UI.GAP)
    list.top = top
    for slot = 0, PLACES - 1 do list[slot].note:SetPoint("LEFT", list[slot].go, "RIGHT", UI.GAP, 0) end
    changeButton(tab, window.inner):SetPoint("BOTTOMLEFT", UI.PAD, UI.FOOT)
    tab:SetScript("OnShow", function()
      ask()
      paint()
    end)
    return tab
  end })

-- ------------------------------------------------------ export and import --

local function count(n) return BE.Count(n, "waystone") end

-- "place=number,note;place=number,note ...". who: another character, nil for the one that is played.
local function write(who)
  local places, pieces, names = who and saved().places[who] or not who and placesNow(), {}, {}
  if not places then return nil, "the server has not sent your Toolbelt yet." end
  for slot = 0, PLACES - 1 do
    local id = places[slot]
    if id then
      pieces[#pieces + 1] = format("%d=%d,%s", slot, id, BE.Share.Escape(W.NoteOf(id) or ""))
      names[#names + 1] = shortName(id)
    end
  end
  if #pieces == 0 then return nil, "no waystone is in your Toolbelt." end
  return concat(pieces, ";"), count(#pieces) .. " with your notes: " .. concat(names, ", ", 1, min(4, #names))
    .. (#names > 4 and " ..." or "")
end

local function read(piece)
  local now = placesNow()
  if not now or not belt().SetWaystone then
    return nil, "The server has not sent your Toolbelt yet. Try again in a moment.", true
  end
  local data, names, seen, unknown, changes = { places = {}, notes = {} }, {}, {}, 0, 0
  for slot, id, note in piece:gmatch("(%d+)=(%d+),([^;]*)") do
    slot, id = tonumber(slot), tonumber(id)
    local stone = slot < PLACES and not seen[slot] and W.StoneOf(id)
    if stone then
      seen[slot] = true
      note = BE.Cut(BE.Share.Plain(BE.Share.Unescape(note)), LETTERS)
      if note ~= "" then data.notes[id] = note end
      if stone.unlocked then
        data.places[#data.places + 1] = { slot, id }
        names[#names + 1] = shortName(id)
        if now[slot] ~= id then changes = changes + 1 end
      else
        unknown = unknown + 1
      end
    end
  end
  if not next(seen) then return nil, "This part cannot be read." end
  if #names == 0 and not next(data.notes) then return nil, "You have not discovered any of these waystones yet." end
  data.text = #names > 0 and count(#names) .. ": " .. concat(names, ", ", 1, min(5, #names)) .. (#names > 5 and " ..." or "")
    or "only notes"
  data.effect = (changes > 0 and format("Changes %s of your Toolbelt and leaves the others alone. ", BE.Count(changes, "place"))
    or #names > 0 and "Your Toolbelt has these places already. " or "")
    .. (next(data.notes) and "Its notes take the place of yours." or "")
  if unknown > 0 then
    data.warning = format("You have not discovered %s of them yet: %s out.", unknown == #names + unknown and "any" or unknown,
      unknown == 1 and "it stays" or "they stay")
  end
  return data
end

local function setNext()
  local place = queue and tremove(queue, 1)
  if not place then
    queue = nil
    return
  end
  belt().SetWaystone(place[1], place[2])
  BE.After("ways.set", PAUSE, setNext)
end

BE.Share.Add({ key = "ways", name = "Waystones", icon = "Interface\\Icons\\Spell_Arcane_PortalDalaran", write = write,
  read = read, tip = "The waystones in the places of your Toolbelt, with your notes.",
  take = function(data)
    for id, note in pairs(data.notes) do saved().notes[id] = note end
    local now = placesNow() or {}
    queue = {}
    for _, place in ipairs(data.places) do
      if now[place[1]] ~= place[2] then queue[#queue + 1] = place end
    end
    setNext()
    paint()
  end })

-- --------------------------------------------------------------- start --

local function onBelt()
  local now = placesNow()
  if not now then return end
  local copy = {}
  for slot, id in pairs(now) do copy[slot] = id end
  saved().places[BE.me] = next(copy) and copy or nil
  paint()
end

BE.OnReady(function()
  local service = belt()
  if type(service) ~= "table" or type(service.OnChange) ~= "function" then return end
  service.OnChange(function() BE.Once("ways.state", 0.1, onBelt) end)
  onBelt()
end)
