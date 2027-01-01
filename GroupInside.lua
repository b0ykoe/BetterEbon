-- BetterEbon - who of the group is in the raid or dungeon already, so that its leader knows when to start.
--
-- The tab "Raids" of the small window at the side (RaidWays.lua) shows it below the raids as long as the player is in a group: how
-- many are in, and a line for each member, those who are missing first. The name of whoever is in lights up, the others are pale.
-- Once the last one comes in, the screen says so. Each line has a box for "Paid" and one for a note as well: they are those of the
-- list of players in Messages.lua, which gets whoever has one.
--
-- The party and raid frames glow for whoever is in, too, with or without that window (BE.db.raidChat.frames). They are the game's own
-- party frames and the raid frames of the server's UI; we only put a light of our own on them. It goes out in a fight, where the
-- frames are for healing, and a while after everybody is in.
--
-- It goes by the zone the game tells about each member; whoever is near the player is where the player is. Which raid or dungeon it
-- is about: the one the player is in, else the raid that was announced or is the next one of the leader's order, else the one where
-- most of the group are. In front of Onyxia the zone has the name of the raid already, so whoever stands there counts as well.
--
-- We know of no event for the zone of somebody else, so it looks every two seconds, but only in a group, and only while this view is
-- on the screen or the frames wait for somebody (watch). It writes nothing to the group without a click, and one click writes one
-- message.

local _, BE = ...
local UI = BE.UI
local I = {}
BE.Inside = I

local _G, ipairs, pairs, next, select, GetTime = _G, ipairs, pairs, next, select, GetTime
local format, gsub, min, sort = string.format, string.gsub, math.min, table.sort

local LOOK = 2              -- seconds between two looks
local PAUSE = 2             -- seconds after a message in which another click does nothing: a double click is one message
local LENGTH = 220          -- letters of a message before it only counts the rest: the chat takes 255
local ROW = 26
local MOST = 8              -- rows, then it scrolls
local TELL = 116            -- the width of the button
local NAME, WHERE = 84, 96  -- and of two columns
local FROM = 56             -- where the first of them begins
local PALE = 0.55           -- how much is left of a name that is not in
local EDGE = 6              -- how far the light reaches into a raid frame
local LINGER = 10           -- seconds the frames stay lit once everybody is in
local SAMPLE = 5            -- seconds all of them glow after the option was turned on

-- The zones of a raid, by map, where they are not just its name (AreaTable.dbc).
local ZONES = {
  [531] = { "Ahn'Qiraj" }, [534] = { "Hyjal Summit" }, [580] = { "Sunwell Plateau" },
  [631] = { "Icecrown Citadel", "The Frost Queen's Lair", "Putricide's Laboratory of Alchemical Horrors and Fun",
    "The Crimson Hall", "The Frozen Throne", "The Sanctum of Blood" },
}

local places                -- [zone] = the raid it belongs to, by name
local freeAt = 0            -- when the next message may go out
local view                  -- once it is built
local seen = {}             -- by the last look: where, all = whether everybody was in, since = since when
local fighting = false
local sample                -- until when the frames only show what it looks like
local lights = {}           -- [party or raid frame] = our light on it

-- The raid or dungeon a zone belongs to, or nil if it is outside.
local function placeOf(zone)
  if not zone then return nil end
  if not places then
    places = {}
    for _, raid in ipairs(BE.Raids.All()) do
      for _, name in ipairs(ZONES[raid.map] or { raid.name }) do places[name] = raid.name end
    end
  end
  return places[zone] or BE.Limit.IsDungeon(zone) and zone or nil
end

-- How many are in the group with the player; 0 without one.
function I.Size()
  local raid, party = GetNumRaidMembers(), GetNumPartyMembers()
  return raid > 0 and raid or party > 0 and party + 1 or 0
end

local function memberOf(unit)
  local me, online = UnitIsUnit(unit, "player") and true or false, UnitIsConnected(unit) and true or false
  local near = me or online and UnitIsVisible(unit) and true or false
  return { name = UnitName(unit) or UNKNOWN, class = select(2, UnitClass(unit)), me = me, online = online, near = near,
    zone = online and not near and BE.Limit.ZoneOf(unit) or nil }
end

-- What it is about: the name of the raid or dungeon, or nil; and whether the player is in it.
local function target(members)
  local inside, kind = IsInInstance()
  if inside and (kind == "raid" or kind == "party") then
    local raid, zone = BE.RaidWays.Here(), GetRealZoneText()
    local name = raid and raid.name or placeOf(zone) or zone
    return name ~= "" and name or nil, true
  end
  local raid = BE.RaidWays.Next()
  if raid then return raid.name, false end
  local count, best = {}, nil
  for _, member in ipairs(members) do
    local place = placeOf(member.zone)
    if place then
      count[place] = (count[place] or 0) + 1
      if not best or count[place] > count[best] then best = place end
    end
  end
  return best, false
end

-- { members, where, count = how many are in }
local function look()
  local members, raid = {}, GetNumRaidMembers()
  if raid == 0 then members[1] = memberOf("player") end
  for i = 1, raid > 0 and raid or GetNumPartyMembers() do
    members[#members + 1] = memberOf((raid > 0 and "raid" or "party") .. i)
  end
  local where, mine = target(members)
  local count = 0
  for _, member in ipairs(members) do
    if member.near then
      member.inside = where ~= nil and mine
    else
      member.inside = where ~= nil and member.zone ~= nil and (placeOf(member.zone) or member.zone) == where
    end
    if member.inside then count = count + 1 end
  end
  return { members = members, where = where, count = count }
end

-- Those who are missing first. order: [name] = its place before, to leave them as they are; who is new comes last.
local function arrange(members, order)
  sort(members, function(a, b)
    if order then
      local first, second = order[a.name] or #members + 1, order[b.name] or #members + 1
      if first ~= second then return first < second end
    elseif a.inside ~= b.inside then
      return b.inside
    end
    return a.name < b.name
  end)
end

-- ------------------------------------------------------------ messages --

-- Where a message to the group goes, in words; nil without a group.
function I.Chat()
  local chat = BE.Messages.GroupChat(BE.db.raidChat.warn)
  return chat and (chat == "RAID_WARNING" and "as a raid warning" or chat == "RAID" and "into the raid chat"
    or "into the party chat")
end

-- For a click. Returns whether the message went out.
function I.Say(text)
  local chat = BE.Messages.GroupChat(BE.db.raidChat.warn)
  if not chat or GetTime() < freeAt then return false end
  freeAt = GetTime() + PAUSE
  SendChatMessage((gsub(text, "|", "")), chat)
  return true
end

-- "Still missing in Molten Core: Anna, Bob"; nil if nobody else is missing.
local function missingText(state)
  if not state.where then return nil end
  local text, between, more = format("Still missing in %s: ", state.where), "", 0
  for _, member in ipairs(state.members) do
    if not member.inside and not member.me then
      if more == 0 and #text + #member.name < LENGTH then
        text, between = text .. between .. member.name, ", "
      else
        more = more + 1
      end
    end
  end
  if between == "" then return nil end
  return more > 0 and format("%s and %d more", text, more) or text
end

-- -------------------------------------------------------------- frames --

-- Calls fn(frame, unit) for the party and raid frames that are there. Those of a raid come and go with its groups.
local function eachFrame(fn)
  local function try(name, unit)
    local frame = _G[name]
    unit = unit or frame and frame.unit
    if frame and unit then fn(frame, unit) end
    return frame
  end
  for i = 1, 4 do try("PartyMemberFrame" .. i, "party" .. i) end
  for i = 1, 5 do
    try("CompactPartyFrameMember" .. i)
    for group = 1, 8 do try("CompactRaidGroup" .. group .. "Member" .. i) end
  end
  local i = 1
  while try("CompactRaidFrame" .. i) do i = i + 1 end
end

-- The edges of a raid frame: two corners, and how the light runs out towards the middle (left or lower end first).
local EDGES = {
  { "TOPLEFT", "TOPRIGHT", "VERTICAL", 0, 1 }, { "BOTTOMLEFT", "BOTTOMRIGHT", "VERTICAL", 1, 0 },
  { "TOPLEFT", "BOTTOMLEFT", "HORIZONTAL", 1, 0 }, { "TOPRIGHT", "BOTTOMRIGHT", "HORIZONTAL", 0, 1 },
}

-- A party frame has a glow for a fight already, in its own shape: ours is a copy of it below it. A raid frame gets one along its
-- edges, below its marks for threat and target.
local function newLight(frame)
  local light, flash, parts = CreateFrame("Frame", nil, frame), _G[frame:GetName() .. "Flash"], {}
  light:SetAllPoints()
  if flash then
    parts[1] = light:CreateTexture(nil, "ARTWORK")
    parts[1]:SetAllPoints(flash)
  else
    for i, edge in ipairs(EDGES) do
      local part = light:CreateTexture(nil, "BACKGROUND")
      part:SetTexture("Interface\\Buttons\\WHITE8X8")
      part:SetPoint(edge[1])
      part:SetPoint(edge[2])
      if edge[3] == "VERTICAL" then part:SetHeight(EDGE) else part:SetWidth(EDGE) end
      parts[i] = part
    end
  end
  function light:Paint(r, g, b)
    self:SetFrameLevel(frame.overlay and frame.overlay:GetFrameLevel() or frame:GetFrameLevel() + 5)
    if flash then                            -- it changes with the style of the frames, and in a vehicle
      parts[1]:SetTexture(flash:GetTexture())
      parts[1]:SetTexCoord(flash:GetTexCoord())
      parts[1]:SetVertexColor(r, g, b)
      return
    end
    for i, edge in ipairs(EDGES) do parts[i]:SetGradientAlpha(edge[3], r, g, b, edge[4], r, g, b, edge[5]) end
  end
  return light
end

-- names: [name] = true for whoever is in; nil puts all of them out.
local function shine(names)
  if not names and not next(lights) then return end
  local on, color = {}, BE.Color("inside")
  if names then
    eachFrame(function(frame, unit)
      if not names[UnitName(unit) or ""] then return end
      on[frame] = true
      lights[frame] = lights[frame] or newLight(frame)
    end)
  end
  for frame, light in pairs(lights) do
    if on[frame] then light:Paint(color[1], color[2], color[3]) end
    UI.Show(light, on[frame])
  end
end

-- One look after the other, as long as the view is on the screen or the frames wait for somebody.
local function watch()
  local group = I.Size() > 0
  local shown, marks = view and view:IsVisible(), group and not fighting and BE.db.raidChat.frames
  if not group then wipe(seen) end
  if not marks then shine(nil) end
  if not shown and not marks then return end
  local state, now = look(), GetTime()
  local where = state.where
  local all = where ~= nil and state.count == #state.members
  local same = seen.where == where
  if all and same and not seen.all then UIErrorsFrame:AddMessage("Everybody is in: " .. where, 0.25, 1, 0.25) end
  seen.since = all and (same and seen.since or now) or nil
  seen.where, seen.all = where, all
  if sample and now >= sample then sample = nil end
  local done = all and not sample and now - seen.since >= LINGER
  if marks then
    local names = {}
    for _, member in ipairs(state.members) do
      if member.inside or sample then names[member.name] = true end
    end
    shine(not done and names or nil)
  end
  if shown then view:Refresh(state) end
  if shown or not done then BE.After("inside.look", LOOK, watch) end
end

local function start() BE.Once("inside.look", 0.5, watch) end

-- The option for the frames. Whoever turns it on sees at once what it looks like, without going into a raid for it.
function I.Lights() return BE.db.raidChat.frames end
function I.SetLights(on)
  BE.db.raidChat.frames, sample = on, on and GetTime() + SAMPLE or nil
  BE.After("inside.look", 0, watch)
end

-- ---------------------------------------------------------------- view --

local function whereIs(member)
  if member.inside then return "|cff40ff40inside|r" end
  if not member.online then return "|cffff6060offline|r" end
  if member.me then return "|cffffd100outside|r" end
  if member.near then return "|cffffd100near you|r" end
  return member.zone or "|cff909090nobody can tell|r"
end

local function showMember(row)
  local member = row.item
  if not member then return end
  local player = BE.Messages.PlayerOf(member.name)
  GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
  GameTooltip:SetText(member.name, 1, 0.82, 0)
  GameTooltip:AddLine(whereIs(member), 1, 1, 1)
  if player and player.paid then GameTooltip:AddLine("Marked as paid: " .. UI.Ago(player.paid) .. ".", 1, 1, 1) end
  if player and player.note then GameTooltip:AddLine(player.note, 1, 1, 1, true) end
  if row.box.who then UI.Hint("Click: whisper") end
  GameTooltip:Show()
end

-- ", 6 of 9 paid", once somebody in the group has.
local function paidText(members)
  local paid = 0
  for _, member in ipairs(members) do
    local player = not member.me and BE.Messages.PlayerOf(member.name)
    if player and player.paid then paid = paid + 1 end
  end
  return paid > 0 and format(", |cffffd100%d of %d|r paid", paid, #members - 1) or ""
end

-- How high the view is with so many rows at most. Without a number it is what it takes if there is no wish for more.
function I.Height(rows) return UI.LINE + min(rows or MOST, I.Size()) * ROW + 4 end

-- It is there once: what puts it on the screen also sets its place, and shows it only in a group.
function I.Build(parent)
  view = CreateFrame("Frame", nil, parent)
  view:Hide()
  local state
  local tell = UI.Button(view, "Announce missing", TELL, function()
    local text = missingText(look())
    if text then I.Say(text) end
  end)
  tell:SetPoint("TOPRIGHT")
  tell.tipMore = function()
    local text = state and missingText(state)
    if text then GameTooltip:AddLine("\"" .. text .. "\"", 0.7, 0.7, 0.7, true) end
  end
  local head = UI.Text(view, "GameFontHighlightSmall")
  head:SetPoint("TOPLEFT", 2, -5)
  head:SetPoint("RIGHT", tell, "LEFT", -UI.GAP, 0)
  head:SetHeight(12)

  local list = UI.List(view, ROW, function(row)
    row.paid = UI.Check(row, "Paid", function()
      local player = row.item and BE.Messages.PlayerOf(row.item.name)
      return player and player.paid
    end, function(on)
      BE.Messages.SetPaid(row.item.name, row.item.class, on)
      view:Refresh()
    end, "Whether this player has paid you. It is the same mark as on the page \"Messages & Notes\", and stays until you take it "
      .. "off or clear that list. It is above their head as well. " .. BE.PaidMark.TEXT)
    row.paid:SetPoint("LEFT", 4, 0)
    row.lit = row:CreateTexture(nil, "ARTWORK")
    row.lit:SetPoint("TOPLEFT", FROM - 5, -2)
    row.lit:SetPoint("BOTTOMRIGHT", row, "BOTTOMLEFT", FROM + NAME + UI.GAP + WHERE + 1, 2)
    row.name = UI.Text(row, "GameFontHighlightSmall")
    row.name:SetPoint("LEFT", FROM, 0)
    row.name:SetSize(NAME, 12)
    row.where = UI.Text(row, "GameFontHighlightSmall")
    row.where:SetPoint("LEFT", row.name, "RIGHT", UI.GAP, 0)
    row.where:SetSize(WHERE, 12)
    local box
    box = UI.EditBox(row, 100, "Note", function(text)
      if box.who then BE.Messages.SetNote(box.who, box.class, text) end
    end)
    box:SetPoint("LEFT", row.where, "RIGHT", UI.GAP, 0)
    box:SetPoint("RIGHT", -2, 0)
    box:SetMaxLetters(BE.Messages.LETTERS)
    box:SetScript("OnEscapePressed", box.ClearFocus)              -- it must not empty the note
    UI.Tip(box, "Your note", "Whatever you want to remember about this player. It is the same note as on the page \"Messages & "
      .. "Notes\", and nobody else sees it.")
    row.box = box
    row:SetScript("OnEnter", showMember)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    row:SetScript("OnClick", function(self)
      if self.box.who then ChatFrame_SendTell(self.box.who) end
    end)
  end, function(row, member)
    local color = BE.Color("inside")
    row.lit:SetTexture(color[1], color[2], color[3], 0.35)
    UI.Show(row.lit, member.inside)
    row.name:SetAlpha(member.inside and 1 or PALE)
    row.name:SetText(UI.ClassName(member.name, member.class))
    row.where:SetText(whereIs(member))
    local other = not member.me and member.name ~= UNKNOWN
    UI.Show(row.paid, other)
    UI.Show(row.box, other)
    row.paid:Sync()
    local who = other and member.name or nil
    if row.box.who ~= who then
      row.box:ClearFocus()
      row.box.who, row.box.class = who, member.class
    end
    local player = who and BE.Messages.PlayerOf(who)
    if not row.box:HasFocus() then row.box:SetText(player and player.note or "") end
  end)
  list:SetPoint("TOPLEFT", 0, -UI.LINE)
  list:SetPoint("BOTTOMRIGHT")

  -- Nobody may change places under the mouse, or while a note is written: the click would be for somebody else.
  local order = {}
  local function isBusy()
    if not next(order) then return false end            -- it just came up
    if list:IsMouseOver() then return true end
    for _, row in ipairs(list.rows) do
      if row.box:HasFocus() then return true end
    end
    return false
  end

  -- new: what a look has found, if there was one just now.
  function view:Refresh(new)
    state = new or look()
    arrange(state.members, isBusy() and order or nil)
    wipe(order)
    for i, member in ipairs(state.members) do order[member.name] = i end
    local where, total = state.where, #state.members
    local all = where ~= nil and state.count == total
    head:SetText((not where and "Nobody is in an instance yet" or all and "|cff40ff40Everybody is in: " .. where .. "|r"
      or format("|cffffd100%d of %d|r in %s", state.count, total, where)) .. paidText(state.members))
    local text, chat = missingText(state), I.Chat()
    tell:SetActive(text ~= nil and chat ~= nil)
    UI.Tip(tell, "Announce missing", text and chat and "Writes " .. chat .. " who is still missing." or "Writes to your group who is "
      .. "still missing, once somebody is in a raid or dungeon, or you have announced one.", "Click: post it")
    list:SetData(state.members, true, "")
  end

  view:SetScript("OnShow", function() watch() end)
  view:SetScript("OnHide", function() wipe(order) end)       -- the next look sees whether it still has to go on
  return view
end

-- --------------------------------------------------------------- start --

BE.OnReady(function()
  fighting = InCombatLockdown() and true or false
  for _, event in ipairs({ "PARTY_MEMBERS_CHANGED", "RAID_ROSTER_UPDATE", "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA" }) do
    BE.On(event, start)
  end
  BE.On("PLAYER_REGEN_DISABLED", function()
    fighting = true
    shine(nil)
  end)
  BE.On("PLAYER_REGEN_ENABLED", function()
    fighting = false
    start()
  end)
  BE.OnColor(start)
  start()
end)
