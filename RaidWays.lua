-- BetterEbon - the raids of the waystones: the tab "Raids" of the page "Waystones" and of the small window at the side.
--
-- It has a row for each raid that is open on the realm. A click travels to the waystone next to it (STONES), it does not need
-- a place in the Toolbelt for that. "Highlight" makes messages that name the raid stand out: they get a color of their own,
-- and the raid lights up in the list for a while, so that it is one click to go there.
--
-- Each raid has the words players write for it, like "ICC" or "Ulda", and the player can change them. A word counts only on its
-- own: "icc" is in "ICC25" and "icc 10", but not in "piccolo". What is in a link does not count.
--
-- In a party or a raid only the leader says where it goes, so only what the leader writes counts there, unless the player turns
-- that off.
--
-- It runs with each message of the chats that are checked, and only changes how it looks: nothing is sent or answered, and
-- nobody travels without a click.

local _, BE = ...
local UI, R, C, W = BE.UI, BE.Raids, BE.Chars, BE.Ways
local H = {}
BE.RaidWays = H

local ipairs, pairs, next, min, max = ipairs, pairs, next, math.min, math.max
local format, lower, find, sub, gsub, gmatch = string.format, string.lower, string.find, string.sub, string.gsub, string.gmatch

local LETTERS = 90          -- of the words of a raid
local ROW = 26
local MOST = 10             -- rows in the small window, then it scrolls
local LIT = 60              -- seconds a raid stays lit after somebody has named it

-- The waystone next to each raid, by map. There is none near the Vault of Archavon.
local STONES = {
  [533] = 10043, [616] = 10039, [615] = 10044, [532] = 10026, [565] = 10033, [544] = 10048, [409] = 10022, [603] = 10040,
  [548] = 10032, [550] = 10029, [469] = 10022, [649] = 340, [249] = 10046, [568] = 10030, [309] = 10024, [631] = 10047,
  [534] = 10031, [564] = 10028, [509] = 10025, [531] = 10025, [724] = 10044, [580] = 10027,
}

-- What players write, by map.
local WORDS = {
  [533] = "naxx, nax, naxxramas", [616] = "eoe, eye of eternity, malygos, maly, mali",
  [615] = "os, sarth, sartharion, obsidian sanctum",
  [532] = "kara, karazhan", [565] = "gruul, gruuls", [544] = "mag, magth, magtheridon", [409] = "mc, molten core",
  [603] = "uld, ulda, ulduar", [548] = "ssc, serpentshrine, vashj", [550] = "tk, tempest keep, kael",
  [469] = "bwl, blackwing lair, nefarian", [649] = "toc, totc, togc, trial of the crusader", [249] = "ony, onyxia",
  [568] = "za, zul'aman, zulaman", [309] = "zg, zul'gurub, zulgurub", [631] = "icc, icecrown citadel, lich king",
  [534] = "hyjal, mount hyjal", [564] = "bt, black temple, illidan", [509] = "aq20, aq 20, ruins of ahn'qiraj",
  [531] = "aq40, aq 40, temple of ahn'qiraj", [724] = "rs, ruby sanctum, halion", [580] = "swp, sunwell",
  [624] = "voa, vault of archavon, archavon",
}

-- { key in the settings, name of its box, what it is }, and the events of the game for each.
local CHATS = {
  { "channels", "Channels, say and yell", "General, trade, the world channels, and what people around you say." },
  { "party", "Party chat", "The chat of your group." },
  { "raid", "Raid chat", "The chat of your raid, with its warnings." },
  { "guild", "Guild chat", "The chat of your guild." },
}
local EVENTS = {
  CHAT_MSG_CHANNEL = "channels", CHAT_MSG_SAY = "channels", CHAT_MSG_YELL = "channels",
  CHAT_MSG_PARTY = "party", CHAT_MSG_PARTY_LEADER = "party",
  CHAT_MSG_RAID = "raid", CHAT_MSG_RAID_LEADER = "raid", CHAT_MSG_RAID_WARNING = "raid",
  CHAT_MSG_GUILD = "guild",
}

local function cfg() return BE.db.raidChat end

local function usual(raid) return WORDS[raid.map] or lower(R.Short(raid) .. ", " .. raid.name) end
local function wordsOf(raid) return cfg().words[raid.map] or usual(raid) end

local lists = {}            -- the one of the page and the one of the window
local named = {}            -- [map] = when somebody has named that raid

local function paintLists()
  for _, list in ipairs(lists) do
    if list:IsVisible() then list:Refresh() end
  end
end

-- ------------------------------------------------------------ messages --

local wanted                -- { { word, map }, ... } of all raids that are picked, nil after a change
local lastText, lastNew     -- every chat window asks for the same message again
local lastMaps

local function forget() wanted, lastText = nil, nil end

local function listWanted()
  wanted = {}
  for _, raid in ipairs(R.All()) do
    if cfg().on[raid.map] then
      for word in gmatch(lower(wordsOf(raid)), "[^,]+") do
        word = BE.Trim(word)
        if #word > 1 then wanted[#wanted + 1] = { word, raid.map } end
      end
    end
  end
end

local function isLetter(text, place) return find(sub(text, place, place), "^[%a\128-\255]") ~= nil end

local function has(text, word)
  local from, to = find(text, word, 1, true)
  while from do
    if (from == 1 or not isLetter(text, from - 1)) and not isLetter(text, to + 1) then return true end
    from, to = find(text, word, from + 1, true)
  end
  return false
end

-- The maps of the raids a message names, or nil.
local function mapsIn(text)
  text = gsub(gsub(text, "|H.-|h.-|h", " "), "|c%x%x%x%x%x%x%x%x", "")
  text = lower((gsub(text, "|r", "")))
  local maps
  for _, one in ipairs(wanted) do
    if has(text, one[1]) then
      maps = maps or {}
      maps[one[2]] = true
    end
  end
  return maps
end

local function colorCode()
  local color = BE.Color("raidchat")
  return format("|cff%02x%02x%02x", color[1] * 255, color[2] * 255, color[3] * 255)
end

-- Whether this is in a party or a raid and not from its leader, while only the leader counts. A raid warning can be from an
-- assistant as well.
local function notLeader(event, author)
  local chat = EVENTS[event]
  return cfg().leader and (chat == "party" or chat == "raid") and not find(event, "LEADER", 1, true)
    and not UnitIsPartyLeader(author)
end

-- A link in the message keeps its own color.
local function filter(_, event, text, author, ...)
  if not wanted then listWanted() end
  if #wanted == 0 or not text or not cfg()[EVENTS[event]] or author == UnitName("player") then return false end
  if notLeader(event, author) then return false end
  if text ~= lastText then
    lastText, lastMaps = text, mapsIn(text)
    if lastMaps then
      local code = colorCode()
      lastNew = code .. gsub(text, "|r", "|r" .. code) .. "|r"
    end
  end
  if not lastMaps then return false end
  for map in pairs(lastMaps) do named[map] = GetTime() end
  BE.Once("raidways.lit", 0.1, paintLists)
  BE.After("raidways.dark", LIT + 0.2, paintLists)
  return false, lastNew, author, ...
end

-- ---------------------------------------------------------------- list --

local function stateOf(raid)
  for _, one in ipairs(R.Of(C.Mine()) or {}) do
    if one.raid == raid then return R.State(one) end
  end
end

-- In the tooltip of a raid: what of it is left this week.
local function addBosses(button)
  local raid = button:GetParent().item
  if raid then R.FillBosses(GameTooltip, C.Mine(), raid) end
end

-- name: the width of the button of a raid. state: with a column for what is left of it this week.
local function newList(parent, name, state, onPick)
  local list
  list = UI.List(parent, ROW, function(row)
    row.go = UI.Button(row, "", name, function() W.TravelTo(STONES[row.item.map]) end)
    row.go:SetPoint("LEFT", 2, 0)
    row.go.text:ClearAllPoints()               -- like a list, not like a button
    row.go.text:SetPoint("LEFT", 8, 0)
    row.go.text:SetPoint("RIGHT", -6, 0)
    row.go.text:SetHeight(12)
    row.go.text:SetJustifyH("LEFT")
    row.go.tipMore = addBosses
    row.lit = row.go:CreateTexture(nil, "ARTWORK")
    row.lit:SetPoint("TOPLEFT", 1, -1)
    row.lit:SetPoint("BOTTOMRIGHT", -1, 1)
    local before = row.go
    if state then
      row.state = UI.Text(row, "GameFontHighlightSmall")
      row.state:SetPoint("LEFT", before, "RIGHT", 10, 0)
      row.state:SetSize(state - 10, 12)
      before = row.state
    end
    row.pick = UI.Button(row, "Highlight", 70, function()
      local on, map = cfg().on, row.item.map
      on[map] = not on[map] or nil
      forget()
      onPick()
    end)
    row.pick:SetPoint("LEFT", before, "RIGHT", UI.GAP, 0)
    local box
    box = UI.EditBox(row, 100, "", function(text)
      local raid = box.raid
      if not raid then return end
      text = BE.Trim(text)
      cfg().words[raid.map] = text ~= "" and text ~= usual(raid) and text or nil
      forget()
      if box:HasFocus() then BE.Once("raidways.words", 0.3, paintLists) end       -- the same words in the other list
    end)
    box:SetPoint("LEFT", row.pick, "RIGHT", UI.GAP, 0)
    box:SetPoint("RIGHT", -2, 0)
    box:SetMaxLetters(LETTERS)
    box:SetScript("OnEscapePressed", box.ClearFocus)              -- it must not empty the words
    box:SetScript("OnEditFocusLost", function(self)               -- left empty: the usual ones are back
      if self.raid then self:SetText(wordsOf(self.raid)) end
    end)
    UI.Tip(box, "Words for this raid", "What people write when they mean it, with a comma between them. A word counts on its own or "
      .. "with a number: \"icc\" is also in \"ICC25\". Empty it to get the usual ones back.")
    row.box = box
  end, function(row, raid)
    local id, on = STONES[raid.map], cfg().on[raid.map]
    local stone = id and W.StoneOf(id)
    local open = stone and stone.unlocked and true or false
    local lit = on and named[raid.map] and GetTime() - named[raid.map] < LIT
    row.go:SetLabel(raid.name)
    row.go:SetActive(open)
    UI.Tip(row.go, raid.name, open and "Its waystone: " .. stone.name .. ". Not in combat and not in flight."
      or stone and "You have not discovered its waystone yet: " .. stone.name .. "." or "There is no waystone near it.")
    row.go.tipHint = open and "Click: travel there" or nil
    local color = BE.Color("raidchat")
    row.lit:SetTexture(color[1], color[2], color[3], 0.35)
    UI.Show(row.lit, lit)
    if row.state then row.state:SetText(stateOf(raid) or "|cff909090-|r") end
    row.pick:SetSelected(on)
    UI.Tip(row.pick, on and "Highlighted" or "Highlight", "Messages that name this raid get a color of their own, and the raid "
      .. "lights up in this list for a minute.", on and "Click: turn it off" or "Click: turn it on")
    if row.box.raid ~= raid then
      row.box:ClearFocus()
      row.box.raid = raid
    end
    if not row.box:HasFocus() then row.box:SetText(wordsOf(raid)) end
  end)
  lists[#lists + 1] = list
  function list:Fill() self:SetData(R.Open(), true, "The server has not sent its raids.") end
  return list
end

-- The button that picks all raids, or none if there are any.
local function allButton(parent, width, onPick)
  local button = UI.Button(parent, "", width, function()
    local any = next(cfg().on) ~= nil
    wipe(cfg().on)
    if not any then
      for _, raid in ipairs(R.Open()) do cfg().on[raid.map] = true end
    end
    forget()
    onPick()
  end)
  function button:Paint()
    local any = next(cfg().on) ~= nil
    self:SetLabel(any and "Highlight none" or "Highlight all")
    UI.Tip(self, any and "Highlight none" or "Highlight all", "For all raids at once.",
      any and "Click: turn all of them off" or "Click: turn all of them on")
  end
  return button
end

-- ------------------------------------------------- page and side window --

local page, side             -- side: the tab of the small window

local function refresh()
  if page and page:IsVisible() then page:Refresh() end
  if side and side:IsVisible() then side:Refresh() end
end

function H.BuildPage(parent, top)
  page = UI.Page(parent, top, 4)
  for _, chat in ipairs(CHATS) do
    page:Put(UI.Check(page, chat[2], function() return cfg()[chat[1]] end, function(on) cfg()[chat[1]] = on end,
      chat[3] .. " Unchecked: nothing in it is highlighted."))
  end
  local status = page:Status()
  page:Put(W.SideButton(page, "raids"))
  local all = page:Put(allButton(page, 0, refresh))
  local words = page:Put(UI.Button(page, "Default words", 0, function()
    wipe(cfg().words)
    forget()
    refresh()
  end))
  UI.Tip(words, "Default words", "Takes back what you have changed in the words of all raids.", "Click: take it back")
  page:Put(UI.Check(page, "Party, raid: leader only", function() return cfg().leader end, function(on) cfg().leader = on end,
    "In the chat of your party or raid a raid is only highlighted if the leader names it. Unchecked: whoever names it. The "
    .. "other chats are not affected."))
  page:Break()

  local heads, name, state = page.y, 200, 110
  local function head(text, x)
    local label = UI.Text(page, "GameFontNormalSmall")
    label:SetPoint("TOPLEFT", x, heads)
    label:SetText(text)
  end
  head("Raid", 13)
  head("This week", name + 15)
  head("In the chat", name + state + 11)
  head("Words it goes by, with a comma between them", name + state + 95)
  page.y = heads - 18
  local list = page:Fill(newList(page, name, state, refresh))

  function page:Refresh()
    self:Sync()
    all:Paint()
    status:SetText("A message that names a picked raid looks " .. colorCode() .. "like this|r. The color is under \"Options\", on "
      .. "the tab \"Colors\".")
    list:Fill()
  end
  return page
end

local function buildSide(window, top, bottom)
  side = CreateFrame("Frame", nil, window)
  side:SetAllPoints()
  side:Hide()
  local list = newList(side, 150, nil, refresh)
  list:SetPoint("TOPLEFT", UI.PAD, -top)
  list:SetPoint("BOTTOMRIGHT", -UI.PAD, bottom)
  local width = (window.inner - UI.GAP) / 2
  local all = allButton(side, width, refresh)
  all:SetPoint("BOTTOMLEFT", UI.PAD, UI.FOOT)
  local chats = UI.Button(side, "Choose the chats", width, function() BE.OpenPage("raids") end)
  chats:SetPoint("LEFT", all, "RIGHT", UI.GAP, 0)
  UI.Tip(chats, "Choose the chats", "Channels, party, raid or guild: in which of them a raid is highlighted.",
    "Click: open that page")
  function side:Refresh()
    all:Paint()
    BE.Side.Fit("raids", max(1, min(MOST, #R.Open())) * ROW + 4)
    list:Fill()
  end
  side:SetScript("OnShow", side.Refresh)
  return side
end

BE.Side.Add({ key = "raids", name = "Raids", title = "Raids", icon = "Interface\\Icons\\Achievement_Boss_Illidan",
  page = { "raids", "Raids" }, build = buildSide })

-- --------------------------------------------------------------- start --

BE.OnReady(function()
  C.OnChange(refresh)
  BE.OnColor(function()
    forget()
    refresh()
  end)
  BE.OnServer("SEND_CHECKPOINTS_DATA", function() BE.Once("raidways.stones", 0.1, refresh) end)      -- one more is discovered
  for event in pairs(EVENTS) do ChatFrame_AddMessageEventFilter(event, filter) end
end)
