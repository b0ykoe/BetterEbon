-- BetterEbon - Characters: remembers what each character of the account has: level, gear, gold, its run, the offerings
-- of the week, its bags and its banks. CharactersPage.lua shows it, InfoBar.lua a part of it.
--
-- The game only tells about the character that is played. So each one is written down while it is, from events and from
-- the messages of the server to its own UI, and the others are what they were at their last logout. The personal bank
-- can only be read while it is open; the two banks of the server come from Bank.lua.

local _, BE = ...
local C = {}
BE.Chars = C

local ipairs, pairs, tonumber, time, strsplit = ipairs, pairs, tonumber, time, strsplit
local match, gmatch, gsub, format, lower = string.match, string.gmatch, string.gsub, string.format, string.lower
local floor, max, min = math.floor, math.max, math.min
local sort, concat = table.sort, table.concat
local GetItemInfo, GetInventoryItemLink, GetTime = GetItemInfo, GetInventoryItemLink, GetTime
local GetContainerNumSlots, GetContainerItemInfo = GetContainerNumSlots, GetContainerItemInfo
local GetContainerItemLink = GetContainerItemLink

local WEEK = 604800
local RESET = 442800        -- the first Tuesday of 1970, 3:00 UTC: the server begins its weeks at that time
local BANK = -1             -- the bank itself, as a bag; its bags come after those of the character
local ASK_POOLS = 25        -- seconds after the login until we ask for what the skill tree can spend
local NAMES_AGAIN = 0.5     -- seconds until names that were missing are looked up again
local ASK = 20              -- names the server is asked for at once
local BOUND_LINES = 5       -- of a tooltip: "Binds when picked up" is one of the first
local STRIPPED = 3          -- worn pieces up to which a character counts as stripped
local TRIES, AGAIN = 5, 2   -- how often gear the client does not know yet is read again, and after how many seconds

-- The slots of the gear, in the order of the page. Shirt and tabard are left out.
C.SLOTS = {}
for i, name in ipairs({ "HeadSlot", "NeckSlot", "ShoulderSlot", "BackSlot", "ChestSlot", "WristSlot", "HandsSlot",
  "WaistSlot", "LegsSlot", "FeetSlot", "Finger0Slot", "Finger1Slot", "Trinket0Slot", "Trinket1Slot", "MainHandSlot",
  "SecondaryHandSlot", "RangedSlot" }) do
  local id, empty = GetInventorySlotInfo(name)
  C.SLOTS[i] = { id = id, empty = empty, name = _G[name:upper()] or name }
end
C.MAIN, C.OFF = 16, 17

local saved                 -- BE.db.characters
local mine                  -- what it has of this character
local realm
local atBank = false
local told = false          -- the server has said what the skill tree can spend
local tries = 0
local scan                  -- a hidden tooltip, for heirlooms
local watchers = {}

-- ------------------------------------------------------------- answers --

-- Runs fn after something has changed, at most a few times a second.
function C.OnChange(fn) watchers[#watchers + 1] = fn end

local function tell()
  for _, fn in ipairs(watchers) do fn() end
end

local function changed() BE.Once("chars.changed", 0.2, tell) end

function C.Mine() return mine end
function C.All() return saved.list end
function C.Warband(name) return saved.warband[name or realm] end
function C.Settings() return saved end

-- What the skill tree can spend. An offering or the end of a run brings it, and the whole account shares it:
-- { ash = { can be spent, banked in all }, shard = ..., essence = ..., artisan = ... }; nil until the server has said it.
function C.Pools(name) return saved.pools[name or realm] end

-- What lies in a place of a character, "bags", "bank", "extended" or "warband": [item id] = how many. Nil if that is not
-- known. The two banks of the server are kept by Bank.lua.
function C.Items(char, place)
  if place == "warband" then return BE.db.bank.warband[char.realm] end
  if place == "extended" then return BE.db.bank.own[char.name .. " - " .. char.realm] end
  return char[place] and char[place].items
end

-- The item level of a worn piece.
function C.LevelOf(char, slot)
  return char.levels and char.levels[slot] or select(4, GetItemInfo(char.gear[slot]))
end

local function weekNow() return floor((time() - RESET) / WEEK) end

-- The offerings a character has left this week, and how many it gets; nil if that is not known.
function C.Offerings(char)
  if not char.most then return nil end
  local used = char.week == weekNow() and char.used or 0
  return max(0, char.most - used), char.most
end

-- "equipped" | "gaps" | "stripped", and how many slots are empty; nil if the character was not seen yet.
function C.GearState(char)
  if not char.gear then return nil end
  local state = char.open == 0 and "equipped" or char.worn <= STRIPPED and "stripped" or "gaps"
  return state, char.open
end

-- Through how many slots the item level is divided: the server leaves out an empty off hand.
local function slotsOf(gear) return gear[C.OFF] and #C.SLOTS or #C.SLOTS - 1 end
function C.SlotsOf(char) return slotsOf(char.gear) end

-- "12,345g"; less than 100 gold with its silver
function C.Gold(copper)
  if copper < 1000000 then return BE.Stats.Money(copper) end
  local text, more = format("%d", floor(copper / 10000)), 1
  while more > 0 do text, more = gsub(text, "^(%d+)(%d%d%d)", "%1,%2") end
  return text .. "g"
end

-- For characters that were deleted. One that is played again is back.
function C.Forget(key)
  local char = saved.list[key]
  if not char or char == mine then return end
  saved.list[key] = nil
  BE.db.bank.own[key] = nil
  if char.realm == realm then BE.Friends.Forget(char.name) end
  changed()
end

-- ---------------------------------------------------------------- gear --

-- An heirloom has item level 1; the level it has right now is only in its tooltip.
local function heirloomLevel(link)
  scan = scan or CreateFrame("GameTooltip", "BetterEbonCharTip", nil, "GameTooltipTemplate")
  scan:SetOwner(UIParent, "ANCHOR_NONE")
  scan:SetHyperlink(link)
  local pattern = gsub(ITEM_LEVEL or "Item Level %d", "%%d", "(%%d+)")
  for i = 2, scan:NumLines() do
    local text = _G["BetterEbonCharTipTextLeft" .. i]:GetText()
    local level = text and match(text, pattern)
    if level then return tonumber(level) end
  end
  return 1
end

-- The item level is the average as the character window of the server shows it: an empty slot counts as 0, an empty off
-- hand does not count.
local function readGear()
  local gear, levels, worn, total, unknown, both = {}, {}, 0, 0, false, false
  for _, slot in ipairs(C.SLOTS) do
    local link = GetInventoryItemLink("player", slot.id)
    if link then
      local _, _, _, level, _, _, _, _, kind = GetItemInfo(link)
      if not level then unknown = true end
      if level == 1 then level = heirloomLevel(link) end
      if slot.id == C.MAIN then both = kind == "INVTYPE_2HWEAPON" end
      gear[slot.id], levels[slot.id] = link, level
      worn, total = worn + 1, total + (level or 0)
    end
  end
  mine.gear, mine.levels, mine.worn = gear, levels, worn
  mine.open = #C.SLOTS - worn - (both and not gear[C.OFF] and 1 or 0)
  if unknown and tries < TRIES then
    tries = tries + 1
    BE.After("chars.gear", AGAIN, readGear)
  else
    tries = 0
    mine.itemLevel = floor(total / slotsOf(gear))
  end
  changed()
end

local function onGear(unit)
  if not unit or unit == "player" then BE.Once("chars.gear", 0.5, readGear) end
end

-- ---------------------------------------------------------- everywhere --
-- Where an item lies, over all characters. A holder is { count, where = "bank, bags", key and char, or name }, the last
-- for the Warband Bank, which belongs to all of them: there is one list of it for a realm, from the last look at it.

local PLACES = { { "bags", "bags" }, { "bank", "bank" }, { "extended", "Extended Bank" } }

local names, ids = {}, {}   -- [item id] = its lower case name, as far as the client knows it; [name] = its id
local namedAt
local nameless, asked = 0, 0        -- how many names are missing, and how many were asked for just now
local bound = {}            -- [item id] = it can not be given to another character

local function eachPlace(fn)
  for key, char in pairs(saved.list) do
    for _, place in ipairs(PLACES) do
      local items = C.Items(char, place[1])
      if items then fn(items, key, char, place[2]) end
    end
  end
  for name, items in pairs(BE.db.bank.warband) do fn(items, name) end
end

local function readNames()
  if namedAt and GetTime() - namedAt < NAMES_AGAIN then return end
  namedAt, nameless, asked = GetTime(), 0, 0
  local known = {}
  eachPlace(function(items)
    for id in pairs(items) do
      if not names[id] and not known[id] then
        local name = GetItemInfo(id)
        if name then
          names[id] = lower(name)
          ids[names[id]] = id
        else
          known[id], nameless = true, nameless + 1
          if asked < ASK and select(2, BE.ItemName(id)) then asked = asked + 1 end
        end
      end
    end
  end)
end

-- The id of something one of the characters has, by its name.
function C.IdOf(name)
  name = lower(name)
  if not ids[name] then readNames() end
  return ids[name]
end

local function isBound(id)
  if bound[id] ~= nil then return bound[id] end
  if not GetItemInfo(id) then return false end
  scan = scan or CreateFrame("GameTooltip", "BetterEbonCharTip", nil, "GameTooltipTemplate")
  scan:SetOwner(UIParent, "ANCHOR_NONE")
  scan:SetHyperlink("item:" .. id)
  bound[id] = false
  for i = 2, min(BOUND_LINES, scan:NumLines()) do
    local text = _G["BetterEbonCharTipTextLeft" .. i]:GetText()
    if text and (text == ITEM_BIND_ON_PICKUP or text == ITEM_BIND_QUEST) then bound[id] = true end
  end
  return bound[id]
end

local function byCount(a, b)
  if a.count ~= b.count then return a.count > b.count end
  return (a.key or "") < (b.key or "")
end

-- What the other characters of this realm have of an item that can be sent: how many together, and the holders, the most
-- first. The Warband Bank is not among them, Bank.lua counts it for every character.
function C.Elsewhere(id, name)
  id = id or name and C.IdOf(name)
  local total, holders = 0, {}
  if not id then return total, holders end
  for key, char in pairs(saved.list) do
    if char ~= mine and char.realm == realm then
      local holder
      for _, place in ipairs(PLACES) do
        local items = C.Items(char, place[1])
        local count = items and items[id]
        if count then
          holder = holder or { count = 0, key = key, char = char }
          holder.count, holder.where = holder.count + count, (holder.where and holder.where .. ", " or "") .. place[2]
        end
      end
      if holder then
        holders[#holders + 1] = holder
        total = total + holder.count
      end
    end
  end
  if total > 0 and isBound(id) then return 0, {} end
  sort(holders, byCount)
  return total, holders
end

-- Every item whose name has all the terms: { { id, total, holders }, ... }. Then how many names the client does not know
-- yet, and how many of them were asked for just now.
function C.Find(terms)
  readNames()
  local found, byId = {}, {}
  eachPlace(function(items, key, char, place)
    for id, count in pairs(items) do
      local item = byId[id]
      if item == nil then
        item = false
        if names[id] and BE.HasAll(names[id], terms) then
          item = { id = id, total = 0, holders = {} }
          found[#found + 1] = item
        end
        byId[id] = item
      end
      if item then
        local last = item.holders[#item.holders]
        if last and last.key == key and char then          -- the places of a character come one after the other
          last.count, last.where = last.count + count, last.where .. ", " .. place
        else
          item.holders[#item.holders + 1] = { count = count, key = char and key, char = char, where = place,
            name = not char and key or nil }
        end
        item.total = item.total + count
      end
    end
  end)
  for _, item in ipairs(found) do sort(item.holders, byCount) end
  return found, nameless, asked
end

-- "20 on Name (bank), 5 in the Warband Bank"
function C.Where(holders)
  local parts = {}
  for i, holder in ipairs(holders) do
    parts[i] = holder.char and format("%d on %s (%s)", holder.count,
      BE.UI.ClassName(holder.char.name, holder.char.class), holder.where) or holder.count .. " in the Warband Bank"
  end
  return concat(parts, ", ")
end

-- The same as lines of a tooltip.
function C.AddHolders(tip, holders)
  for _, holder in ipairs(holders) do
    local char = holder.char
    tip:AddDoubleLine(char and BE.UI.ClassName(char.name, char.class) or "Warband Bank",
      holder.count .. (char and "  |cff909090" .. holder.where .. "|r" or ""), 1, 1, 1, 1, 1, 1)
  end
end

-- ---------------------------------------------------------------- bags --
-- A place is { size = slots in all, free, slots = how many bags fit in, bags = { { item id, slots, free, items }, ... },
-- at = when, own, items }. items = { [item id] = how many }, of one bag or of all; the latter only for the bags and the
-- personal bank, see C.Items. own: the backpack or the bank itself, a bag without an item id.

-- Counts what is in a bag. Returns how many of its slots are free.
local function countBag(bag, size, items)
  local free = 0
  for slot = 1, size do
    local texture, amount = GetContainerItemInfo(bag, slot)
    if texture then
      local id = tonumber(match(GetContainerItemLink(bag, slot) or "", "item:(%d+)"))
      if id then items[id] = (items[id] or 0) + max(1, amount or 1) end
    else
      free = free + 1
    end
  end
  return free
end

local function lookInto(own, first, last, slots)
  local place = { size = 0, free = 0, slots = slots, bags = {}, items = {}, at = time() }
  for i = first - 1, last do
    local bag = i < first and own or i
    local size = GetContainerNumSlots(bag) or 0
    if size > 0 then
      local one = { 0, size, items = {} }
      one.free = countBag(bag, size, one.items)
      place.size, place.free = place.size + size, place.free + one.free
      for id, amount in pairs(one.items) do place.items[id] = (place.items[id] or 0) + amount end
      if bag == own then
        place.own = one
      else
        local link = GetInventoryItemLink("player", ContainerIDToInventoryID(bag))
        one[1] = tonumber(link and match(link, "item:(%d+)")) or 0
        place.bags[#place.bags + 1] = one
      end
    end
  end
  return place
end

local function readBags()
  local place = lookInto(0, 1, NUM_BAG_SLOTS, NUM_BAG_SLOTS)
  if place.size > 0 then mine.bags = place end
  changed()
end

local function readBank()
  if not atBank then return end
  local place = lookInto(BANK, NUM_BAG_SLOTS + 1, NUM_BAG_SLOTS + NUM_BANKBAGSLOTS, (GetNumBankSlots()))
  if place.size > 0 then mine.bank = place end
  changed()
end

local function onBags()
  BE.Once("chars.bags", 1, readBags)
  if atBank then BE.Once("chars.bank", 0.5, readBank) end
end

-- Sorts what lies in one of the server's banks into its bags.
local function readContents(bank)
  local contents = BE.Bank.Contents(bank)
  local place = bank == BE.Bank.WARBAND and saved.warband[realm] or bank ~= BE.Bank.WARBAND and mine.extended
  if not contents or not place then return end
  for _, bag in ipairs(place.bags) do
    local inside = contents[bag.slot] or { used = 0, items = {} }
    bag.free, bag.items = max(0, bag[2] - inside.used), inside.items
  end
  changed()
end

-- From Bank.lua, after a list or a change was read. place: { slots, size, bags }.
local function onServerBank(bank, place, used, gold, unlocked)
  local found = { size = place.size, free = max(0, place.size - used), slots = place.slots, bags = place.bags,
    at = time() }
  if bank == BE.Bank.WARBAND then
    -- one for all characters: whoever was there last has the newest
    found.by = mine.name
    saved.warband[realm] = found
  else
    mine.extended = found
    if not unlocked and not saved.warband[realm] then
      saved.warband[realm] = { size = 0, free = 0, slots = 0, bags = {}, at = time(), by = mine.name }
    end
  end
  -- the gold of the Warband Bank comes with both of them
  local warband = saved.warband[realm]
  if warband then warband.gold, warband.locked = gold, not unlocked end
  BE.Once("chars.contents" .. bank, 1, function() readContents(bank) end)
  changed()
end

-- ----------------------------------------------------------------- run --

local function setOfferings(used, most)
  if not used or not most or most <= 0 then return end
  mine.used, mine.most, mine.week = used, most, weekNow()
end

-- "<Soul Ashes of the run>;...;<20th: its Soul Shards>;...;<24th: offerings used this week>;<25th: offerings a week>"
local function onRun(body)
  local fields = { strsplit(";", body) }
  mine.ashes = tonumber(fields[1]) or mine.ashes
  mine.shards = tonumber(fields[20]) or mine.shards
  setOfferings(tonumber(fields[24]), tonumber(fields[25]))
  changed()
end

-- Two messages tell what C.Pools() answers. ash and rest are the places of the first two numbers and of the six for the
-- other currencies in them.
local function readPools(text, ash, rest)
  local n = {}
  for number in gmatch(text or "", "%d+") do n[#n + 1] = tonumber(number) end
  if not n[rest + 5] then return end
  told = true
  saved.pools[realm] = { ash = { n[ash], n[ash + 1] }, shard = { n[rest], n[rest + 1] },
    essence = { n[rest + 2], n[rest + 3] }, artisan = { n[rest + 4], n[rest + 5] } }
  changed()
end

local function onMultiplier(body)
  mine.multiplier = tonumber(body) or mine.multiplier
  changed()
end

-- "<bonus in percent>;<offerings used>;<offerings a week>;..."
local function onContracts(body)
  local bonus, used, most = strsplit(";", body)
  mine.bonus = tonumber(bonus) or mine.bonus
  setOfferings(tonumber(used), tonumber(most))
  changed()
end

local function onMoney()
  mine.gold = GetMoney()
  changed()
end

local function onLevel()
  mine.level = UnitLevel("player")
  changed()
end

-- --------------------------------------------------------------- start --

local function add(name, home, class, level, seen)
  local key = name .. " - " .. home
  local char = saved.list[key]
  if not char then
    char = { name = name, realm = home, class = class, level = level, seen = seen }
    saved.list[key] = char
  end
  return char
end

-- The first time: whoever the statistics and the friends list know already, so that nobody is forgotten.
local function seed()
  if saved.seeded then return end
  saved.seeded = true
  for _, one in pairs(BE.Stats.Chars()) do
    if one.name and one.realm then
      add(one.name, one.realm, one.class, one.level, one.session and one.session.e or one.since)
    end
  end
  for name, one in pairs(BE.Friends.Mine()) do add(name, realm, one.class, one.level, one.seen) end
end

-- It says so when the skill tree is built, a few seconds after the login. If that is turned off, we ask once.
local function askPools()
  if not told and ProjectEbonhold.RequestLoadoutFromServer then ProjectEbonhold.RequestLoadoutFromServer() end
end

local function onWorld()
  onLevel()
  onMoney()
  onGear()
  onBags()
end

BE.OnReady(function()
  saved = BE.db.characters
  realm = GetRealmName() or "?"
  seed()
  mine = add(UnitName("player") or "?", realm)
  mine.class, mine.level, mine.seen = select(2, UnitClass("player")), UnitLevel("player"), time()

  local run = EbonholdPlayerRunData
  if type(run) == "table" then
    mine.ashes, mine.shards = run.soulPoints or mine.ashes, run.soulShards or mine.shards
    mine.multiplier = run.soulPointsMultiplier or mine.multiplier
    setOfferings(run.banksUsedWeek, run.banksMaxWeek)
  end
  BE.OnServer("SEND_PLAYER_RUN_DATA", onRun)
  BE.OnServer("SEND_PLAYER_SOUL_POINTS_MULTIPLIER", onMultiplier)
  BE.OnServer("SEND_CONTRACTS", onContracts)
  BE.OnServer("SEND_PLAYER_UPDATED_COMMITTED_SOUL_POINTS", function(body) readPools(body, 1, 3) end)
  BE.OnServer("SEND_LOADOUTS", function(body) readPools(match(body, "^[^_]*"), 2, 5) end)
  BE.After("chars.pools", ASK_POOLS, askPools)
  BE.Bank.onBags = onServerBank

  BE.On("PLAYER_ENTERING_WORLD", onWorld)
  BE.On("PLAYER_EQUIPMENT_CHANGED", function() onGear() end)
  BE.On("UNIT_INVENTORY_CHANGED", onGear)
  BE.On("BAG_UPDATE", onBags)
  BE.On("PLAYERBANKSLOTS_CHANGED", onBags)
  BE.On("PLAYERBANKBAGSLOTS_CHANGED", onBags)
  BE.On("BANKFRAME_OPENED", function()
    atBank = true
    BE.Once("chars.bank", 0.3, readBank)
  end)
  BE.On("BANKFRAME_CLOSED", function() atBank = false end)
  BE.On("PLAYER_MONEY", onMoney)
  BE.On("PLAYER_LEVEL_UP", function() BE.Once("chars.level", 0.5, onLevel) end)
  BE.On("PLAYER_LOGOUT", function() mine.seen = time() end)
  onWorld()
end)
