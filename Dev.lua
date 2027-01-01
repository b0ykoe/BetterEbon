-- BetterEbon - Dev: takes the pictures for the readme. It is only there in a build whose version has a suffix, like
-- "1.9.0-dev"; in a release this file does nothing at all.
--
--   /bedev shots             every page, every tab of the side window, and the windows and bars in WINDOWS, one after the other
--   /bedev shots stats draws only these, by their keys
--   /bedev watch             what only the player can open, see WATCHED: it takes the picture as soon as the window is there
--   /bedev echoes            the same for "Match run" and an echo choice
--   /bedev shot 8            the whole screen in 8 seconds (5 without a number): time to point at something
--   /bedev stop              ends it
--
-- The pictures land in the folder "Screenshots" of the game, as .tga: without loss, and easy to cut out, because everything
-- but what they are about is black. Before each one the names and notes we know of are replaced on the screen, see known(),
-- and afterwards they are put back. That is no promise: look at a picture before it is published.
--
-- Some settings are turned on for a picture and put back right after it, for example all rings of the skill tree. For an echo
-- choice the cards get the labels we want to show, see pose(): the build and the run stay as they are, and nothing is spent.
-- It opens windows, but never buys, sells, rolls, forgets or travels. "watch" looks twice a second for a window as long as it
-- runs; that is why this must stay out of a release.

local _, BE = ...
if not BE.version:find("-", 1, true) then return end

local ipairs, pairs, type, tonumber = ipairs, pairs, type, tonumber
local find, gsub, match, lower, format = string.find, string.gsub, string.match, string.lower, string.format

local SETTLE = 1.6          -- seconds a page gets to fill itself; a picture is named by its second, so never below 1
local SHORT = 0.2           -- from the new names to the picture: they have to be drawn first
local GIVE_UP = 4           -- without a word from the game about the picture
local DELAY = 5             -- of /bedev shot
local MANY = 300            -- a frame with more regions than this only has pictures: the skill tree has thousands, its lines

local PAGES = { "summary", "settings", "custom", "abandon", "twink", "talents", "echoes", "draws", "affixes", "plan", "copy",
  "bars", "clean", "destroy", "breakdown", "ways", "raids", "characters", "stats", "friends", "ranks", "messages", "notes", "options",
  "windows", "colors", "info", "quick", "share", "import", "templates" }
local TABS = { "twink", "ways", "raids", "setups", "messages" }      -- of the side window: "side:twink" and so on
local WINDOWS = { "win:info", "win:bars", "win:break", "win:menu", "win:setup", "win:friends", "win:quests", "win:map", "win:board",
  "win:echoes", "win:tree", "win:found" }                            -- see SCENES
local WATCHED = { "merchant", "auction", "bank", "craft", "healer", "choice", "loot", "anvil", "talentwindow" }
local AUCTION = { "quests", "affixes", "echoes", "buy", "sell" }     -- the pages of our list there
local SEARCH = "critical strike"     -- what the skill tree is searched for
local ALIASES = { "Aldric", "Brenna", "Corvin", "Dessa", "Eldon", "Fenja", "Garrick", "Hilda", "Ivor", "Jorina", "Kelmar",
  "Lysa", "Merrick", "Nerys", "Osric", "Petra", "Quill", "Rowena", "Soren", "Tilda" }

local cover                 -- the black frame around what is in the picture
local queue, at             -- while it runs: the pictures to take, and which one it is
local taken                 -- how many there are by now
local busy                  -- one of them is being taken
local missing, since        -- of WATCHED: [key] = true, and [key] = when its window was first seen
local before                -- how everything was: { format, side, tab, sideUsed }
local leave                 -- puts back what the picture on its way has changed
local painted, hidden = {}, {}       -- [font string] = { what it said, what it says now }, [edit box] = its alpha
local faded = {}            -- [frame] = its alpha: what is not in the picture

-- --------------------------------------------------------------- names --

-- Only whole words: a friend called "Ash" must not turn up in "Ashes". A note can begin or end with something else.
local LETTER = "[%w\128-\255]"
local START, STOP = "%f" .. LETTER, "%f[^%w\128-\255]"

-- Everything we have saved that is a name or a note: { text, alias, start and body = its pattern }, the longest first.
local function known()
  local list, seen, count = {}, {}, 0
  local function add(text, alias)
    if type(text) ~= "string" or #text < 2 or seen[text] then return end
    seen[text] = true
    if not alias then
      count = count + 1
      alias = ALIASES[count] or "Player " .. count
    end
    list[#list + 1] = { text = text, alias = alias, start = match(text, "^" .. LETTER) and START or "",
      body = gsub(text, "%p", "%%%0") .. (match(text, LETTER .. "$") and STOP or "") }
  end
  -- a note that is only the name of a raid says nothing, but that raid would lose its name on every page
  local raids = {}
  for _, raid in ipairs(BE.Raids.Open()) do raids[#raids + 1] = lower(raid.name) end
  raids = table.concat(raids, "\n")
  local function note(text)
    if type(text) == "string" and find(raids, lower(text), 1, true) then return end
    add(text, "a note of your own")
  end

  add(UnitName("player"))
  for key, char in pairs(BE.db.characters.list) do
    add(match(key, "^(.-) %- ") or key)
    if type(char) == "table" then note(char.note) end
  end
  for key in pairs(BE.db.stats.chars) do add(match(key, "^(.-) %- ") or key) end
  add(BE.db.friends.name)
  for _, realm in pairs(BE.db.friends.realms) do
    for _, person in pairs(realm.people or {}) do
      add(person.name)
      add(person.nick)
      add(person.alias)
      note(person.note)
      for name in pairs(person.chars or {}) do add(name) end
    end
    for name in pairs(realm.mine or {}) do add(name) end
    for name in pairs(realm.asks or {}) do add(name) end
  end
  for _, player in ipairs(BE.db.messages.players) do
    add(player.name)
    note(player.note)
  end
  for _, text in pairs(BE.db.ways.notes) do note(text) end
  for i = 1, GetNumRaidMembers() do add((UnitName("raid" .. i))) end
  for i = 1, GetNumPartyMembers() do add((UnitName("party" .. i))) end
  for i = 1, GetNumFriends() do
    local name, _, _, _, _, _, text = GetFriendInfo(i)
    add(name)
    note(text)
  end
  for _, list in ipairs({ "list", "owner", "bidder" }) do          -- who sells and who bids at the auction house
    for i = 1, GetNumAuctionItems(list) or 0 do
      local bidder, seller = select(11, GetAuctionItemInfo(list, i))
      add(type(bidder) == "string" and bidder)
      add(seller)
    end
  end
  for i = 1, 4 do add((UnitName("party" .. i))) end
  for i = 1, GetNumRaidMembers() do add((UnitName("raid" .. i))) end
  add((UnitName("target")))
  add((GetGuildInfo("player")), "The Guild")
  table.sort(list, function(a, b) return #a.text > #b.text end)
  return list
end

-- A color code in front of a name ends with a letter or a number, so that one goes first.
local function disguise(text, names)
  for _, one in ipairs(names) do
    if find(text, one.text, 1, true) then
      text = gsub(text, "(|c%x%x%x%x%x%x%x%x)" .. one.body, "%1" .. one.alias)
      text = gsub(text, one.start .. one.body, one.alias)
    end
  end
  return text
end

local function disguiseRegions(names, ...)
  for i = 1, select("#", ...) do
    local region = select(i, ...)
    if region:GetObjectType() == "FontString" and region:IsVisible() then
      local text, now = region:GetText(), painted[region]
      local new = text and not (now and now[2] == text) and disguise(text, names)
      if new and new ~= text then
        region:SetText(new)
        painted[region] = { text, new }
      end
    end
  end
end

-- Another text in an edit box would be taken for something the player has typed, so the whole box goes instead.
local function mask()
  local names = known()
  local frame = EnumerateFrames()
  while frame do
    if frame:IsVisible() then
      if frame:GetObjectType() == "EditBox" then
        local text = frame:GetText() or ""
        if not hidden[frame] and disguise(text, names) ~= text then
          hidden[frame] = frame:GetAlpha()
          frame:SetAlpha(0)
        end
      elseif frame:GetNumRegions() <= MANY then
        disguiseRegions(names, frame:GetRegions())
      end
    end
    frame = EnumerateFrames(frame)
  end
end

local function unmask()
  for region, texts in pairs(painted) do
    if region:GetText() == texts[2] then region:SetText(texts[1]) end
  end
  for box, alpha in pairs(hidden) do box:SetAlpha(alpha) end
  for frame, alpha in pairs(faded) do frame:SetAlpha(alpha) end
  painted, hidden, faded = {}, {}, {}
end

-- ------------------------------------------------------------ pictures --

-- strata: everything below it is black. Behind the info bar only "BACKGROUND" is.
local function showCover(strata)
  if not cover then
    cover = CreateFrame("Frame")
    cover:SetAllPoints(WorldFrame)
    local black = cover:CreateTexture(nil, "BACKGROUND")
    black:SetAllPoints()
    black:SetTexture(0, 0, 0, 1)
  end
  cover:SetFrameStrata(strata)
  cover:SetFrameLevel(0)
  cover:Show()
end

local function showChat(alpha)
  for i = 1, NUM_CHAT_WINDOWS do
    local chat = _G["ChatFrame" .. i]
    if chat then chat:SetAlpha(alpha) end
  end
end

local function closeWindow()
  if BetterEbonWindow then BetterEbonWindow:Hide() end
end

-- The frame that hangs right on the screen and has this one in it.
local function rootOf(frame)
  local parent = frame:GetParent()
  while parent and parent ~= UIParent do frame, parent = parent, parent:GetParent() end
  return frame
end

-- Everything but what this scene is about goes, until unmask(). Returns false if there is nothing of it on the screen.
local function alone(scene)
  local keep, any = {}, false
  for _, frame in pairs(scene.frames and scene.frames() or {}) do
    if frame:IsVisible() then keep[rootOf(frame)], any = true, true end
  end
  local frame = EnumerateFrames()
  while frame do
    local parent = frame:GetParent()
    if (not parent or parent == UIParent) and frame ~= UIParent and frame ~= WorldFrame and frame ~= cover
        and frame:IsShown() then
      local stays = keep[frame]
      if frame.ours == "bar" then
        stays = frame:GetFrameStrata() == scene.bars
      elseif frame.ours == "window" and not stays then
        stays = frame.beside and keep[rootOf(frame.beside)] or scene.window and frame ~= BE.Side.Window()
      end
      if stays then
        any = true
      elseif not faded[frame] then
        faded[frame] = frame:GetAlpha()
        frame:SetAlpha(0)
      end
    end
    frame = EnumerateFrames(frame)
  end
  return any
end

-- -------------------------------------------------------------- scenes --
-- What is not a page of ours: { open(), ready() -> it is complete, act() once it is, wait = seconds from then to the picture,
-- frames() -> what stays on the screen, bars = the strata of those of our bars that stay, window = our own windows stay,
-- close(), patience = seconds until it goes on without ready() }.

local SCENES = {}

-- Turns something on for a picture, and back.
local function switched(part, scene)
  local was
  function scene.open()
    was = part.IsEnabled()
    if not was then part.SetEnabled(true) end
  end
  function scene.close()
    if not was then part.SetEnabled(false) end
  end
  return scene
end

SCENES["win:info"] = switched(BE.Info, { frames = function() return { BetterEbonInfoBar } end })
SCENES["win:bars"] = switched(BE.Portals, { bars = "MEDIUM" })
SCENES["win:break"] = switched({ IsEnabled = BE.Break.IsOpen, SetEnabled = BE.Break.SetOpen }, { bars = "MEDIUM" })
SCENES["win:menu"] = {
  open = function() BetterEbonMinimapButton:Click("RightButton") end,
  frames = function() return { BetterEbonMenu } end,
  close = function() if BetterEbonMenu then BetterEbonMenu:Hide() end end,
}
SCENES["win:setup"] = {
  open = function() BE.Setup.Open() end,
  frames = function() return { BetterEbonSetup } end,
  close = function() if BetterEbonSetup then BetterEbonSetup:Hide() end end,
}
for key, name in pairs({ ["win:friends"] = "FriendsFrame", ["win:quests"] = "QuestLogFrame", ["win:map"] = "WorldMapFrame" }) do
  SCENES[key] = {
    open = function() if not _G[name]:IsShown() then ShowUIPanel(_G[name]) end end,
    frames = function() return { _G[name] } end,
    close = function() HideUIPanel(_G[name]) end,
  }
end
SCENES["win:board"] = {
  open = function() BE.Dock.Open("settings") end,
  frames = function() return { BetterEbonBoardBar } end,
  close = function()
    for _, frame in pairs({ EbonholdCallboardFrame or false, EbonholdCallboardCompactFrame or false }) do
      if frame then frame:Hide() end
    end
  end,
}

local function openJournal(tab) return function() SetCollectionsJournalShown(true, tab) end end
local function closeJournal() SetCollectionsJournalShown(false) end
local function journal() return { CollectionsJournal, ProjectEbonholdEchoJournal } end

SCENES["win:echoes"] = { open = openJournal(1), frames = journal, close = closeJournal }

-- The skill tree with everything it can show: every ring, and the marks of a search. They do not pulse, or it would be luck
-- how bright they are.
local LIGHTS = { pulse = false }
for _, key in ipairs({ "enabled", "descriptions", "list", "mine", "ready", "started", "learned", "kept", "shard", "essence",
  "artisan", "found", "foundKept", "flash", "dim" }) do LIGHTS[key] = true end

local function treeScene(wait, act)
  local was = {}
  return {
    open = function()
      for key, value in pairs(LIGHTS) do was[key], BE.db.tree[key] = BE.db.tree[key], value end
      BE.Tree.Changed()
      SetCollectionsJournalShown(true, 2)
    end,
    ready = function() return BetterEbonTreeSearch and BetterEbonTreeSearch:IsVisible() end,
    patience = 30,                      -- the game builds the tree when it is opened for the first time
    act = act, wait = wait, frames = journal,
    close = function()
      closeJournal()
      for key, value in pairs(was) do BE.db.tree[key] = value end
      BE.Tree.Changed()
    end,
  }
end

local function searchTree() BetterEbonTreeSearch:SetText(SEARCH) end

SCENES["win:tree"] = treeScene(3)
SCENES["win:found"] = treeScene(6, searchTree)

SCENES["win:match"] = { window = true, bars = "FULLSCREEN" }

-- An echo choice in which the build needs one card, one is an upgrade and one is too many. The buttons above the cards ask
-- E.Compare() what the build makes of them; for the picture it gets another answer about these three. Nothing of it is saved.
local realCompare

local function currentChoice()
  local service = ProjectEbonhold.PerkService
  local choice = service and service.GetCurrentChoice and service.GetCurrentChoice()
  return choice and #choice > 0 and choice or nil
end

local function posed(have, want, held)
  return { want = want, have = have, missing = math.max(0, want - have), extra = math.max(0, have - want), loose = have,
    open = have < want, asked = {}, held = { [held] = have }, free = { [held] = have }, ids = {}, same = 0, higher = 0,
    lower = 0, upgradeable = 0, stacks = { same = {}, higher = {}, lower = { [held] = have }, upgradeable = {}, over = {} } }
end

local function pose()
  if realCompare then return end
  BE.Match.Stop("It rests for a picture.")
  realCompare = BE.Echoes.Compare
  BE.Echoes.Compare = function()
    local state, learned, banished = realCompare()
    local cards, best = {}, nil
    for _, card in ipairs(currentChoice() or {}) do
      if not card.isGuaranteed and #cards < 3 then
        cards[#cards + 1] = card
        if card.quality > 0 and (not best or card.quality > best.quality) then best = card end
      end
    end
    local first = true
    for _, card in ipairs(cards) do
      local echo
      if card == best then
        echo = posed(2, 2, card.quality - 1)          -- one of a lower quality is there: an upgrade
      elseif first then
        echo, first = posed(2, 5, card.quality), false          -- "Take it (2 / 5)"
      else
        echo = posed(6, 5, card.quality)              -- "Overflow (6 / 5)"
      end
      echo.id, echo.asked[card.quality] = card.spellId, echo.want
      state.byKey[BE.Echoes.KeyOf(card.spellId)] = echo
      state.avoided[card.spellId] = nil
    end
    return state, learned, banished
  end
  BE.Match.Refresh()
end

local function unpose()
  if not realCompare then return end
  BE.Echoes.Compare, realCompare = realCompare, nil
  BE.Match.Refresh()
end

SCENES["choice"] = {
  open = pose, close = unpose, bars = "FULLSCREEN",
  frames = function()
    local list = { ProjectEbonholdPerkFrame }
    for i = 1, 6 do list[#list + 1] = _G["PerkChoice" .. i] end
    return list
  end,
}

-- The windows only the player can open: { name for the chat, find() -> its frame if it is there }.
local WATCH = {
  merchant = { "a merchant", function() return MerchantFrame end },
  auction = { "the auction house", function() return BetterEbonAuctionPane end },
  bank = { "your bank", function()
    for _, name in ipairs({ "ExtBankBankTab3", "ExtBankFrameTab3" }) do
      local tab = _G[name]
      if tab and tab:IsVisible() then return tab:GetParent() end
    end
    return BankFrame
  end },
  craft = { "a profession", function() return TradeSkillFrame end },
  healer = { "the Spirit Healer's contracts", function() return EbonholdContractsFrame end },
  choice = { "an echo choice", function()
    local frame = ProjectEbonholdPerkFrame
    return currentChoice() and frame and not frame.perksHidden and frame or nil
  end },
  loot = { "loot cards", function() return EbonholdCacheCards end },
  anvil = { "the Enchanted Anvil", function() return EbonholdExtractionFrame end },
  talentwindow = { "the talent window", function() return EbonholdTalentFrame end },
}
for key, info in pairs(WATCH) do
  SCENES[key] = SCENES[key] or { frames = function() return { info[2]() } end }
end
for _, tab in ipairs(AUCTION) do
  local was
  SCENES["auction:" .. tab] = {
    open = function()
      was = BE.db.summary.tab
      if BetterEbonAuctionPane then BetterEbonAuctionPane:Select(tab) end
    end,
    frames = function() return { BetterEbonAuctionPane } end,
    close = function() BetterEbonAuctionPane:Select(was) end,
  }
end

-- ----------------------------------------------------------------- run --

local onShot, nextOne

-- text: why it ends, or nil once everything is taken.
local function finish(text)
  if not queue then return end
  for _, key in ipairs({ "dev.settle", "dev.shot", "dev.next", "dev.watch" }) do BE.Cancel(key) end
  BE.Off("SCREENSHOT_SUCCEEDED", onShot)
  unmask()
  local close = leave
  queue, busy, missing, since, leave = nil, nil, nil, nil, nil
  if close then BE.Safe(close) end
  if cover then cover:Hide() end
  showChat(1)
  SetCVar("screenshotFormat", before.format)
  local side = BE.Side.Window()
  if side then side:SetFrameStrata("LOW") end
  if before.sideUsed then BE.Side.SetShown(before.side, before.tab) end
  BE.Print(format("%s %s in the folder Screenshots of the game.", text or "Done:", BE.Count(taken, "picture")))
end

function onShot()
  taken = taken + 1
  unmask()
  BE.After("dev.next", 0.3, nextOne)
end

-- If a name could not be replaced, there is no picture.
local function masked()
  if BE.Safe(mask) then return true end
  unmask()
  BE.Print("Left out: " .. queue[at] .. ". The names in it could not be replaced.")
  BE.After("dev.next", 0.3, nextOne)
end

-- The names twice: what has painted itself anew meanwhile has the real ones again.
local function shoot(isPage)
  if not masked() then return end
  BE.After("dev.shot", SHORT, function()
    if isPage then GameTooltip:Hide() end
    if not masked() then return end
    BE.After("dev.next", GIVE_UP, function() finish("The game has not said that it took a picture. Stopped.") end)
    local take = TakeScreenshot or Screenshot
    take()
  end)
end

-- Once the scene is there, it gets some time to fill itself.
local function await(key, scene, till)
  if scene.ready and not scene.ready() and GetTime() < till then
    return BE.After("dev.settle", 0.3, function() await(key, scene, till) end)
  end
  if scene.act and (not scene.ready or scene.ready()) then scene.act() end
  BE.After("dev.settle", scene.wait or SETTLE, function()
    if alone(scene) then return shoot(true) end
    unmask()
    BE.Print(format("Left out: %s. There is nothing of it on the screen right now.", key))
    nextOne()
  end)
end

-- What "watch" still waits for, or the end of it.
local function rest()
  local names = {}
  for _, key in ipairs(WATCHED) do
    if missing[key] then names[#names + 1] = WATCH[key][1] end
  end
  if #names == 0 then return finish() end
  if cover then cover:Hide() end
  BE.Print(format("%s so far. Open one of these, and leave it open until its picture is taken: %s. /bedev stop ends it.",
    BE.Count(taken, "picture"), table.concat(names, ", ")))
end

local function look()
  if not missing then return end
  BE.After("dev.watch", 0.5, look)
  if busy or InCombatLockdown() then return end
  for _, key in ipairs(WATCHED) do
    if missing[key] then
      local frame = WATCH[key][2]()
      if not (frame and frame:IsVisible()) then
        since[key] = nil
      elseif not since[key] then
        since[key] = GetTime()
      elseif GetTime() - since[key] >= 1 then
        missing[key] = nil
        if key == "auction" then
          for _, tab in ipairs(AUCTION) do queue[#queue + 1] = "auction:" .. tab end
        else
          queue[#queue + 1] = key
        end
        return nextOne()
      end
    end
  end
end

function nextOne()
  local close = leave
  leave = nil
  if close then BE.Safe(close) end
  if InCombatLockdown() then return finish("Stopped, you are in combat.") end
  local key = queue[at + 1]
  if not key then
    busy = false
    if missing then return rest() end
    return finish()
  end
  at, busy = at + 1, true
  local scene = SCENES[key]
  if scene then
    closeWindow()
    showCover("BACKGROUND")
    leave = scene.close
    if scene.open then BE.Safe(scene.open) end
    return await(key, scene, GetTime() + (scene.patience or GIVE_UP))
  end
  if key == "screen" then
    showCover("BACKGROUND")
    showChat(0)
    return shoot(false)
  end
  showCover("DIALOG")
  local tab = match(key, "^side:(.+)")
  if tab then
    closeWindow()
    before.sideUsed = true
    BE.Side.SetShown(true, tab)
    BE.Side.Window():SetFrameStrata("DIALOG")
  else
    BE.OpenPage(key)
  end
  BE.After("dev.settle", SETTLE, function() shoot(true) end)
end

local function start(list)
  if queue then return BE.Print("It is at it already. /bedev stop ends it.") end
  if InCombatLockdown() then return BE.Print("Not in combat.") end
  local own = BE.db.side.chars[BE.me]
  before = { format = GetCVar("screenshotFormat"), side = BE.Side.IsShown(), tab = own and own.tab }
  queue, at, taken = list, 0, 0
  SetCVar("screenshotFormat", "tga")
  BE.On("SCREENSHOT_SUCCEEDED", onShot)
end

-- ------------------------------------------------------------- command --

local function everything()
  local list = {}
  for _, key in ipairs(PAGES) do list[#list + 1] = key end
  for _, key in ipairs(TABS) do list[#list + 1] = "side:" .. key end
  for _, key in ipairs(WINDOWS) do list[#list + 1] = key end
  return list
end

-- The keys that were typed, or nil and the one that does not exist.
local function chosen(text)
  local list, there = {}, {}
  for _, key in ipairs(everything()) do there[key] = true end
  for key in text:gmatch("%S+") do
    if not there[key] then return nil, key end
    list[#list + 1] = key
  end
  return #list > 0 and list or everything()
end

SLASH_BETTEREBONDEV1 = "/bedev"
SlashCmdList["BETTEREBONDEV"] = function(text)
  local command, rest = match(lower(text), "^%s*(%S*)%s*(.-)%s*$")
  if command == "shots" then
    local list, unknown = chosen(rest)
    if not list then return BE.Print(format("There is no \"%s\". Keys: %s", unknown, table.concat(everything(), " "))) end
    BE.Print(format("%d pictures, about %d seconds. Leave the mouse at the edge of the screen. /bedev stop ends it.", #list,
      #list * 3))
    start(list)
    if queue == list then BE.After("dev.next", 2, nextOne) end
  elseif command == "shot" then
    local list, delay = { "screen" }, tonumber(rest) or DELAY
    start(list)
    if queue ~= list then return end
    BE.Print(format("A picture of the screen in %d seconds.", delay))
    BE.After("dev.next", delay, nextOne)
  elseif command == "watch" or command == "echoes" then
    local echoes = command == "echoes"
    if echoes and not BE.Echoes.FitsClass() then return BE.Print("It needs an echo build for your class first.") end
    local list = {}
    start(list)
    if queue ~= list then return end
    missing, since = {}, {}
    for _, key in ipairs(WATCHED) do missing[key] = not echoes or key == "choice" or nil end
    if echoes then
      closeWindow()
      BE.Match.Open()
      if not currentChoice() then
        list[1] = "win:match"
        BE.Print("There is no choice on the table. \"Forget it\" in this window brings one: it names the echo it takes and "
          .. "costs 1 Orb. Your next level brings one as well. One choice is enough, whatever is in it.")
      end
    end
    BE.After("dev.next", 0.5, nextOne)
    BE.After("dev.watch", 1, look)
  elseif command == "stop" then
    finish("Stopped.")
  else
    BE.Print("/bedev shots takes a picture of every page and window, /bedev shots stats win:tree only of these, /bedev watch "
      .. "of the windows you open, /bedev echoes of an echo choice, /bedev shot 8 of the screen in 8 seconds. /bedev stop "
      .. "ends it.")
  end
end
