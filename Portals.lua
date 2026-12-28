-- BetterEbon - Demonic Portals: which ones are open on this continent, a bar with an arrow to the nearest one, and
-- marks on the world map.
--
-- A zone has many spots for portals, and only a few of them hold one at a time. All spots are in the server's own UI
-- (ProjectEbonhold.PortalData), and the server tells which of them are open: all of the continent after a loading
-- screen, then every change. Its own map only marks portals the character has come across; ours marks all of them.
--
-- "Travel" uses the server's waystones, like a click on one of them on the world map. It goes to the one with the
-- shortest way left to an open portal. Every trip needs a click, nothing travels by itself.
--
-- The arrow turns with the player, and no event tells about that. So the bar looks where the player stands by itself,
-- but only while it is on screen.

local _, BE = ...
local UI = BE.UI
local P = {}
BE.Portals = P

local ipairs, pairs, tonumber, type, GetTime = ipairs, pairs, tonumber, type, GetTime
local match, gmatch, format = string.match, string.gmatch, string.format
local floor, ceil, min, sqrt = math.floor, math.ceil, math.min, math.sqrt
local sin, cos, atan2 = math.sin, math.cos, math.atan2
local sort = table.sort
local GetPlayerFacing = GetPlayerFacing

local TURN = 0.04           -- seconds between two looks at where the player stands
local SEARCH = 0.5          -- seconds between two searches for the nearest portal
local HERE = 12             -- yards: close enough to see it
local BESIDE = 60           -- yards: so far around a portal its fight can be
local DRAINED = 902052      -- the debuff "Drained by the Rift": no other portal until it is gone
local LISTED = 6            -- portals in the tooltip of the bar
local PIN, SMALL_PIN = 26, 16     -- a mark on the map of a zone, of a continent
local ICON = "Interface\\Icons\\Spell_Shadow_SummonFelGuard"
local RING = "Interface\\AddOns\\ProjectEbonhold\\assets\\class_ring"     -- both as on the server's own marks

-- The zones with portals, by the id of their map (GetCurrentMapAreaID).
local ZONES = {
  [5] = "Durotar", [10] = "Mulgore", [12] = "The Barrens", [16] = "Alterac Mountains", [17] = "Arathi Highlands",
  [18] = "Badlands", [20] = "Blasted Lands", [21] = "Tirisfal Glades", [22] = "Silverpine Forest",
  [23] = "Western Plaguelands", [24] = "Eastern Plaguelands", [25] = "Hillsbrad Foothills", [27] = "The Hinterlands",
  [28] = "Dun Morogh", [29] = "Searing Gorge", [30] = "Burning Steppes", [31] = "Elwynn Forest", [35] = "Duskwood",
  [36] = "Loch Modan", [37] = "Redridge Mountains", [38] = "Stranglethorn Vale", [39] = "Swamp of Sorrows",
  [40] = "Westfall", [41] = "Wetlands", [42] = "Teldrassil", [43] = "Darkshore", [44] = "Ashenvale",
  [62] = "Thousand Needles", [82] = "Stonetalon Mountains", [102] = "Desolace", [122] = "Feralas",
  [142] = "Dustwallow Marsh", [162] = "Tanaris", [182] = "Azshara", [183] = "Felwood", [202] = "Un'Goro Crater",
  [262] = "Silithus", [282] = "Winterspring", [463] = "Eversong Woods", [464] = "Ghostlands",
  [465] = "Azuremyst Isle", [466] = "Hellfire Peninsula", [468] = "Zangarmarsh", [474] = "Shadowmoon Valley",
  [476] = "Blade's Edge Mountains", [477] = "Bloodmyst Isle", [478] = "Nagrand", [479] = "Terokkar Forest",
  [480] = "Netherstorm", [487] = "Borean Tundra", [489] = "Dragonblight", [491] = "Grizzly Hills",
  [492] = "Howling Fjord", [493] = "Icecrown", [494] = "Sholazar Basin", [496] = "The Storm Peaks",
  [497] = "Zul'Drak", [500] = "Isle of Quel'Danas", [502] = "Wintergrasp",
}
-- Zones without portals, but with a waystone; the names are those of ProjectEbonhold.WorldMapBounds.
local STONE_ZONES = { [33] = "DeadwindPass", [242] = "Moonglade", [511] = "CrystalsongForest" }
local CONTINENTS = { Kalimdor = true, Azeroth = true, Expansion01 = true, Northrend = true }

local open = {}             -- [spot id] = true: a portal waits there
local openMap               -- the continent that is for, as the server counts them; nil = we know nothing
local spots = {}            -- the same as a list: { id, x, y, zone, stone, walk }. x runs north, y runs west, in yards;
                            --   stone = the nearest waystone the player can use, walk = the yards from there
local best                  -- the one with the shortest walk
local chosen                -- the id of the one the player has picked on the map
local target, distance      -- where the arrow points, and how far that is
local drainedUntil          -- GetTime() when the debuff ends
local bar
local searchAt = 0
local shownYards            -- what the bar says right now

local function settings() return BE.db.portals end

local function position()
  if type(EbonholdGetPlayerPosition) ~= "function" then return nil end
  local x, y = EbonholdGetPlayerPosition()
  if type(x) ~= "number" or type(y) ~= "number" then return nil end
  return x, y
end

local function yardsTo(spot, x, y) return sqrt((spot.x - x) ^ 2 + (spot.y - y) ^ 2) end

local function clock(seconds)
  seconds = ceil(seconds)
  return format("%d:%02d", floor(seconds / 60), seconds % 60)
end

-- --------------------------------------------------------------- spots --

-- The edges of a zone's map in the world: left, right, top, bottom.
local function edges(area)
  local zone = ProjectEbonhold.PortalData[area]
  if zone then return zone.left, zone.right, zone.top, zone.bottom end
  local all, name = ProjectEbonhold.WorldMapBounds, STONE_ZONES[area]
  local bounds = all and name and all[name]
  if bounds then return bounds[1], bounds[2], bounds[3], bounds[4] end
end

-- The waystones of this continent the player can travel to: { id, name, x, y }.
local function readStones()
  local stones, service = {}, ProjectEbonhold.CheckpointService
  for _, stone in ipairs(service and service.GetCheckpoints and service.GetCheckpoints() or {}) do
    if stone.unlocked and stone.serverMapId == openMap then
      local left, right, top, bottom = edges(stone.mapId)
      if left then
        stones[#stones + 1] = { id = stone.id, name = stone.name, x = top + (bottom - top) * stone.y,
          y = left + (right - left) * stone.x }
      end
    end
  end
  return stones
end

local refresh, paintMap

local function collect()
  local stones = readStones()
  spots, best = {}, nil
  for area, zone in pairs(ProjectEbonhold.PortalData) do
    if zone.map == openMap then
      for _, place in ipairs(zone.portals) do
        if open[place.id] then
          local spot = { id = place.id, x = place.x, y = place.y, zone = area }
          for _, stone in ipairs(stones) do
            local walk = yardsTo(spot, stone.x, stone.y)
            if not spot.walk or walk < spot.walk then spot.stone, spot.walk = stone, walk end
          end
          if spot.walk and (not best or spot.walk < best.walk) then best = spot end
          spots[#spots + 1] = spot
        end
      end
    end
  end
  if chosen and not open[chosen] then
    chosen = nil
    if settings().bar and #spots > 0 then
      BE.Print("The portal you picked is closed now. The arrow points to the nearest open one.")
    end
  end
  refresh()
  paintMap()
end

local function collectSoon() BE.Once("portals.collect", 0.1, collect) end

-- ----------------------------------------------------------------- bar --

-- Turns a square picture counter-clockwise; this client has no function for it.
local function turn(texture, angle)
  local c, s = 0.5 * cos(angle), 0.5 * sin(angle)
  texture:SetTexCoord(0.5 - c + s, 0.5 - s - c, 0.5 - c - s, 0.5 - s + c, 0.5 + c + s, 0.5 + s - c,
    0.5 + c - s, 0.5 + s + c)
end

-- Where "Travel" leads: to the picked portal, else to the one next to a waystone. nil if the player is closer already.
local function trip()
  if not target then return nil end
  local spot = target.id == chosen and target or best
  return spot and spot.stone and spot.walk < distance and spot or nil
end

-- The button only ever goes where its tooltip says, so both change together.
local function paintButton()
  local spot, go = trip(), bar.go
  go.stone = spot and spot.stone.id
  local tip = spot and format("To the waystone %s. From there it is %d yards to %s.", spot.stone.name, spot.walk,
      spot.id == chosen and "the portal you picked" or "an open portal")
    or "No waystone you have discovered is closer to an open portal than you are."
  if tip == go.tip then return end
  UI.Tip(go, "Travel", tip)
  go:SetActive(spot ~= nil)
  if GameTooltip:IsShown() and GameTooltip:IsOwned(go) then go:GetScript("OnEnter")(go) end
end

local function paintText()
  if not target then return end
  local yards = floor(distance + 0.5)
  if shownYards ~= yards then
    shownYards = yards
    bar.text:SetText(format("%s  |cffffd100%s|r", ZONES[target.zone] or "Demonic Portal",
      yards <= HERE and "right here" or yards .. " yards"))
  end
  local left = drainedUntil and drainedUntil - GetTime() or 0
  if left > 0 then
    bar.note:SetText(format("|cffff6060Drained by the Rift: %s|r", clock(left)))
  else
    bar.note:SetText(format("%s%d open on this continent", chosen and "Your pick, " or "", #spots))
  end
end

local function search(x, y)
  local nearest, least
  for _, spot in ipairs(spots) do
    local yards = yardsTo(spot, x, y)
    if spot.id == chosen then
      nearest, least = spot, yards
      break
    end
    if not least or yards < least then nearest, least = spot, yards end
  end
  if nearest ~= target then shownYards = nil end
  target, distance = nearest, least
end

local function onUpdate(self, elapsed)
  self.wait = self.wait - elapsed
  if self.wait > 0 then return end
  self.wait = TURN
  local x, y = position()
  UI.Show(self.arrow, x)
  if not x then
    target, shownYards = nil, nil
    self.text:SetText("Your position is not known here.")
    return paintButton()
  end

  local now = GetTime()
  local again = now >= searchAt
  if again then
    searchAt = now + SEARCH
    search(x, y)
  end
  if not target then return end
  distance = yardsTo(target, x, y)
  turn(self.arrow, atan2(target.y - y, target.x - x) - (GetPlayerFacing() or 0))
  if again then
    paintText()
    paintButton()
  end
end

local function travel(go)
  if not go.stone or UnitCastingInfo("player") then return end
  if UnitAffectingCombat("player") then return UIErrorsFrame:AddMessage(ERR_NOT_IN_COMBAT, 1, 0.1, 0.1) end
  ProjectEbonhold.CheckpointService.UseCheckpoint(go.stone)
end

local function showNearest()
  local x, y = position()
  GameTooltip:SetText("Demonic Portals", 1, 0.82, 0)
  if x then
    local near = {}
    for i, spot in ipairs(spots) do near[i] = { zone = spot.zone, yards = yardsTo(spot, x, y) } end
    sort(near, function(a, b) return a.yards < b.yards end)
    for i = 1, min(#near, LISTED) do
      GameTooltip:AddDoubleLine(ZONES[near[i].zone] or "?", format("%d yards", near[i].yards), 1, 1, 1, 0.7, 0.7, 0.7)
    end
    if #near > LISTED then GameTooltip:AddLine(format("and %d more", #near - LISTED), 0.7, 0.7, 0.7) end
  end
  GameTooltip:AddLine("Click one on the world map to go to that one instead.", 0.7, 0.7, 0.7, true)
  if chosen then UI.Hint("Right click: back to the nearest one") end
end

local function choose(id)
  chosen = id
  refresh()
  paintMap()
end

local function build()
  bar = UI.Bar(40, settings(), showNearest, function() P.Toggle() end, "Turns the bar off. /be portals brings it back.")
  bar:SetScript("OnMouseUp", function(self, mouse)
    if mouse ~= "RightButton" or not chosen then return end
    choose(nil)
    self:ShowTip()
  end)

  bar.arrow = bar:CreateTexture(nil, "ARTWORK")
  bar.arrow:SetTexture("Interface\\Minimap\\ROTATING-MINIMAPGUIDEARROW")
  bar.arrow:SetSize(34, 34)
  bar.arrow:SetPoint("LEFT", 6, 0)
  bar.text = UI.Text(bar, "GameFontHighlightSmall")
  bar.text:SetPoint("TOPLEFT", 46, -7)
  bar.text:SetPoint("TOPRIGHT", -114, -7)
  bar.text:SetHeight(12)
  bar.note = UI.Text(bar, "GameFontDisableSmall")
  bar.note:SetPoint("TOPLEFT", 46, -22)
  bar.note:SetPoint("TOPRIGHT", -114, -22)
  bar.note:SetHeight(12)
  bar.go = UI.Button(bar, "Travel", 64, travel)
  bar.go:SetPoint("RIGHT", -44, 0)

  bar.wait = 0
  bar:SetScript("OnUpdate", onUpdate)
end

-- -------------------------------------------------------------- debuff --

local function readDrain()
  drainedUntil = nil
  for i = 1, 40 do
    local name, _, _, _, _, _, ends, _, _, _, id = UnitDebuff("player", i)
    if not name then return end
    if id == DRAINED then
      drainedUntil = ends
      return
    end
  end
end

local function onAura(unit)
  if unit == "player" then BE.Once("portals.drain", 0.2, readDrain) end
end

function refresh()
  local shown = settings().bar and #spots > 0 and not IsInInstance()
  if shown then
    if not bar then build() end
    bar.wait, searchAt, shownYards = 0, 0, nil
    BE.On("UNIT_AURA", onAura)
    readDrain()
  else
    BE.Off("UNIT_AURA", onAura)
  end
  if bar then UI.Show(bar, shown) end
end

-- ----------------------------------------------------------- world map --

local pins = {}
local tip                   -- our own: the map keeps hiding WorldMapTooltip while it shows the areas of quests

local function hidePins(from)
  for i = from, #pins do pins[i]:Hide() end
end

local function isPointedAt(pin) return tip:IsShown() and tip:IsOwned(pin) end

local function showPin(pin)
  local spot, x, y = pin.spot, position()
  tip:SetOwner(pin, "ANCHOR_RIGHT")
  tip:SetText("Demonic Portal", 1, 0.82, 0)
  tip:AddLine(format("%s%s", ZONES[spot.zone] or "", x and format(", %d yards away", yardsTo(spot, x, y)) or ""), 1, 1, 1)
  if spot.stone then
    tip:AddLine(format("%d yards from the waystone %s", spot.walk, spot.stone.name), 0.7, 0.7, 0.7, true)
  end
  local brought = BE.Stats.PortalText(ZONES[spot.zone])
  if brought then tip:AddLine(brought, 0.7, 0.7, 0.7, true) end
  UI.Hint(spot.id == chosen and "Click: back to the nearest one" or "Click: the arrow points there", tip)
  tip:Show()
end

local function onPin(pin)
  PlaySound("igMainMenuOptionCheckBoxOn")
  if not settings().bar then
    settings().bar = true
    BE.PrintState("The portal bar", true)
  end
  choose(pin.spot.id ~= chosen and pin.spot.id or nil)
end

local function createPin()
  if not tip then
    tip = CreateFrame("GameTooltip", "BetterEbonPortalTip", nil, "GameTooltipTemplate")
    tip:SetFrameStrata("TOOLTIP")
    tip:SetClampedToScreen(true)
  end
  local pin = CreateFrame("Button", nil, WorldMapButton or WorldMapDetailFrame)
  pin:SetFrameStrata("FULLSCREEN_DIALOG")
  pin.icon = pin:CreateTexture(nil, "ARTWORK")
  pin.icon:SetPoint("CENTER")
  SetPortraitToTexture(pin.icon, ICON)
  pin.ring = pin:CreateTexture(nil, "OVERLAY")
  pin.ring:SetAllPoints()
  pin.ring:SetTexture(RING)
  pin:SetScript("OnClick", onPin)
  pin:SetScript("OnEnter", showPin)
  pin:SetScript("OnLeave", function() tip:Hide() end)
  pin:SetScript("OnHide", function(self)
    if isPointedAt(self) then tip:Hide() end
  end)
  return pin
end

-- On the map of a zone its own portals, on that of a continent all of them. The server's own marks lie below ours.
function paintMap()
  local frame, filters = WorldMapDetailFrame, ProjectEbonhold.MapFilters
  if not frame or not frame:IsVisible() then return end
  if not settings().map or (filters and not filters.IsShown("demonicPortals")) then return hidePins(1) end

  local area, name = GetCurrentMapAreaID(), GetMapInfo()
  local zone, size = ProjectEbonhold.PortalData[area], PIN
  local left, right, top, bottom, map
  if zone then
    left, right, top, bottom, map = zone.left, zone.right, zone.top, zone.bottom, zone.map
  elseif name and CONTINENTS[name] and ProjectEbonhold.WorldMapBounds then
    left, right, top, bottom, map = unpack(ProjectEbonhold.WorldMapBounds[name] or {})
    size = SMALL_PIN
  end
  if not left or map ~= openMap then return hidePins(1) end

  local count, width, height = 0, frame:GetWidth(), frame:GetHeight()
  for _, spot in ipairs(spots) do
    local x, y = (left - spot.y) / (left - right), (top - spot.x) / (top - bottom)
    if (not zone or spot.zone == area) and x >= 0 and x <= 1 and y >= 0 and y <= 1 then
      count = count + 1
      local pin = pins[count]
      if not pin then
        pin = createPin()
        pins[count] = pin
      end
      pin.spot = spot
      pin:SetSize(size, size)
      pin.icon:SetSize(size * 0.86, size * 0.86)
      local color = spot.id == chosen and BE.Color("portal")
      if color then pin.ring:SetVertexColor(color[1], color[2], color[3]) else pin.ring:SetVertexColor(1, 1, 1) end
      pin:SetFrameLevel(frame:GetFrameLevel() + 16)
      pin:ClearAllPoints()
      pin:SetPoint("CENTER", frame, "TOPLEFT", x * width, -y * height)
      pin:Show()
      if isPointedAt(pin) then showPin(pin) end
    end
  end
  hidePins(count + 1)
end

local function onMapShow()
  BE.On("WORLD_MAP_UPDATE", paintMap)
  paintMap()
end

local function onMapHide()
  BE.Off("WORLD_MAP_UPDATE", paintMap)
  hidePins(1)
end

-- -------------------------------------------------------------- server --

-- "<map>|open|<id>,<id>,...": every open portal of the continent the player is on.
local function onList(body)
  local map, ids = match(body, "^(%d+)|open|(.*)$")
  map = tonumber(map)
  if map ~= openMap then chosen = nil end
  openMap, open = map, {}
  for id in gmatch(ids or "", "%d+") do open[tonumber(id)] = true end
  collectSoon()
end

-- "<map>|<id>:<seconds closed, 0 = open>,...": what has changed.
local function onState(body)
  local map, list = match(body, "^(%d+)|(.*)$")
  if not openMap or tonumber(map) ~= openMap then return end
  for id, seconds in gmatch(list, "(%d+):(%d+)") do
    open[tonumber(id)] = tonumber(seconds) == 0 or nil
  end
  collectSoon()
end

-- "<map>|<id>": the player came near one, or has fought at it.
local function onOne(body, isOpen)
  local map, id = match(body, "^(%d+)|(%d+)$")
  if not openMap or tonumber(map) ~= openMap then return end
  id = tonumber(id)
  if not isOpen and chosen == id then chosen = nil end
  open[id] = isOpen
  collectSoon()
end

-- ----------------------------------------------------- for the statistics --

P.Position = position

-- Where a portal is: { id, x, y, zone, map = its place on the map of the zone in percent }. Without an id it is the one
-- the player stands at.
function P.Find(id)
  local x, y, best, near = nil, nil, nil, BESIDE
  if not id then
    x, y = position()
    if not x then return nil end
  end
  for area, zone in pairs(ProjectEbonhold.PortalData or {}) do
    if id or zone.map == openMap then
      for _, place in ipairs(zone.portals) do
        local far = id and (place.id == id and 0 or BESIDE) or yardsTo(place, x, y)
        if far < near then
          near = far
          best = { id = place.id, x = place.x, y = place.y, zone = ZONES[area],
            map = format("%.0f, %.0f", (zone.left - place.y) * 100 / (zone.left - zone.right),
              (zone.top - place.x) * 100 / (zone.top - zone.bottom)) }
        end
      end
    end
  end
  return best
end

-- For the info bar: how many are open on this continent, the names of their zones, and [name] = how many there. Nil where
-- the server does not say anything about portals, and inside a dungeon: there it does not say how many are open outside.
function P.Open()
  if not openMap or IsInInstance() then return nil end
  local names, zones = {}, {}
  for _, spot in ipairs(spots) do
    local name = ZONES[spot.zone] or "?"
    if not zones[name] then names[#names + 1] = name end
    zones[name] = (zones[name] or 0) + 1
  end
  sort(names)
  return #spots, names, zones
end

-- For QuickButtons.lua: the portal a trip leads to, the picked one or the one next to a waystone, with stone and walk; or
-- nil and why there is none.
function P.Trip()
  local x, y = position()
  if not openMap or #spots == 0 or not x or IsInInstance() then return nil, "No open portal is known here." end
  local goal, near = best, nil
  for _, spot in ipairs(spots) do
    if spot.id == chosen then goal = spot end
    near = min(near or yardsTo(spot, x, y), yardsTo(spot, x, y))
  end
  if not goal or not goal.stone then return nil, "You have not discovered a waystone near an open portal." end
  if goal.id == chosen then near = yardsTo(goal, x, y) end
  if goal.walk >= near then return nil, "You are closer to it than any waystone." end
  return goal
end

function P.Travel()
  local spot = P.Trip()
  if spot then travel({ stone = spot.stone.id }) end
end

-- ------------------------------------------------------------ settings --

function P.IsEnabled() return settings().bar end

function P.SetEnabled(on)
  settings().bar = on and true or false
  if not on then chosen = nil end
  refresh()
  paintMap()
end

-- /be portals
function P.Toggle()
  P.SetEnabled(not settings().bar)
  BE.PrintState("The portal bar", settings().bar, "/be portals",
    not (bar and bar:IsShown()) and "It comes up outdoors, while a Demonic Portal is open on your continent." or nil)
end

function P.OnMap() return settings().map end

function P.SetOnMap(on)
  settings().map = on and true or false
  paintMap()
end

BE.OnColor(function() paintMap() end)

BE.OnReady(function()
  if type(ProjectEbonhold.PortalData) ~= "table" or not BE.OnServer("SEND_TORMENT_PORTALS", onList) then return end
  BE.OnServer("SEND_TORMENT_PORTAL_STATE", onState)
  BE.OnServer("SEND_TORMENT_PORTAL_SEEN", function(body) onOne(body, true) end)
  BE.OnServer("SEND_TORMENT_PORTAL_USED", function(body) onOne(body, nil) end)
  BE.OnServer("SEND_CHECKPOINTS_DATA", collectSoon)
  BE.On("PLAYER_ENTERING_WORLD", refresh)
  if WorldMapDetailFrame then
    WorldMapDetailFrame:HookScript("OnShow", function() BE.Safe(onMapShow) end)
    WorldMapDetailFrame:HookScript("OnHide", function() BE.Safe(onMapHide) end)
  end
  if ProjectEbonhold.MapFilters then ProjectEbonhold.MapFilters.OnChanged(function() BE.Safe(paintMap) end) end
end)
