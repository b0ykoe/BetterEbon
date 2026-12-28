-- BetterEbon - Bank: what lies in the banks, for QuestSummary.lua and BankPull.lua, and which bags they have, for
-- Characters.lua.
--
-- The client counts the personal bank by itself, wherever the player is. It knows nothing of the server's own
-- two: the Extended Bank of a character and the Warband Bank of the account. Those come as messages for the
-- server's UI while a bank is open. We read along and remember how many there are of each item.
--
-- The server sends only the bank that is picked, at first the Extended one. So with every visit we pick the
-- Warband Bank for a moment and then the Extended one again, unless one of their windows is open. That only
-- looks. Items are taken out by BankPull.lua alone, with Take().

local _, BE = ...
local B = {}
BE.Bank = B

local pairs, tonumber, type = pairs, tonumber, type
local lower, sub, format = string.lower, string.sub, string.format
local max, floor, concat, tremove = math.max, math.floor, table.concat, table.remove
local GetItemInfo, GetItemCount, GetTime = GetItemInfo, GetItemCount, GetTime

local EXTENDED, WARBAND = 0, 1
local PICK = 240            -- ExtBankMove: not an item to move, but the bank to show
local TO_BAGS = 254         -- and the target "first free slot of the bags"
local FIRST_BAG = 20        -- the bag of an item is the slot of that bag and this
local BAG_SIZE = 20         -- hex digits of a bag in a message
local CELL_SIZE = 46        -- and of an item
local RANDOM = 36           -- where in it the random enchantment is; affixes are above 0, the suffixes of the game below
local SIGN = 2147483648
local PEEK_DELAY = 0.5      -- seconds after the Extended Bank has come in
local NAMES_AGAIN = 1       -- seconds until names that were missing are looked up again

local counts = { [EXTENDED] = {}, [WARBAND] = {} }    -- [bank][item id] = how many; the saved tables
local cells = {}            -- [bank][place] = { id, count, its random enchantment }, since the last whole list of this
                            -- session; place = slot * 256 + bag, as it comes in the messages
local places = {}           -- [bank] = { slots = open bag slots, size = slots of all bags,
                            --            bags = { { item id, slots, slot = its slot }, ... } }
local used = {}             -- [bank] = how many of these are taken
local packets = {}          -- messages that are not read yet, or not to their end
local character, realm
local seen = false          -- whether the Extended Bank of this character was ever read
local byName, namesAt       -- lower case name -> item id; when it was put together, if names were missing
local atBank, peeked = false, false
local peeking = false       -- we have picked the Warband Bank, and nobody has picked one since
local inUse = false         -- a window of one of the two banks is open
local picked = EXTENDED     -- the bank that is picked
local usable = false        -- whether the functions of the server's client are there
local own = false           -- the call of ExtBankMove is ours
local busy = false          -- BankPull.lua is taking items out: no looking around meanwhile

B.EXTENDED, B.WARBAND = EXTENDED, WARBAND
-- Set by BankPull.lua:
-- B.onRead()               a list or a change was read
-- B.onOther()              somebody else picked a bank or moved an item
-- Set by Characters.lua:
-- B.onBags(bank, place, used, gold, unlocked)      the same as onRead; place as above, the rest is the Warband Bank's

-- ------------------------------------------------------------- answers --

function B.Seen() return seen or type(ExtBank_OnPacket) ~= "function" end

-- The id of something in the two banks by its name.
function B.IdOf(name)
  if not byName or (namesAt and GetTime() - namesAt > NAMES_AGAIN) then
    byName, namesAt = {}, nil
    for _, bank in pairs(counts) do
      for id in pairs(bank) do
        local known = GetItemInfo(id)
        if known then byName[lower(known)] = id else namesAt = GetTime() end
      end
    end
  end
  return byName[lower(name)]
end

-- How many of an item lie in the banks, and where in words. The id may be missing, then the name counts.
function B.Stored(id, name)
  local item = id or name
  if not item then return 0, "" end
  id = id or B.IdOf(name)
  local total, where = 0, {}
  local function add(count, place)
    if count <= 0 then return end
    total = total + count
    where[#where + 1] = format("%d in the %s", count, place)
  end
  add((GetItemCount(item, true) or 0) - (GetItemCount(item) or 0), "bank")
  add(id and counts[EXTENDED][id] or 0, "Extended Bank")
  add(id and counts[WARBAND][id] or 0, "Warband Bank")
  return total, concat(where, ", ")
end

-- ------------------------------------------------------------- reading --

-- A number of a message: hex digits, the lowest byte first.
local function number(hex, at, bytes)
  local value = 0
  for i = bytes - 1, 0, -1 do
    value = value * 256 + (tonumber(sub(hex, at + 2 * i, at + 2 * i + 1), 16) or 0)
  end
  return value
end

local function readCell(packet)
  local hex, at, known, count = packet.hex, packet.at, packet.cells, packet.counts
  local key, id = number(hex, at, 2), number(hex, at + 4, 4)
  local amount = max(1, number(hex, at + 12, 4))
  packet.at, packet.left = at + CELL_SIZE, packet.left - 1

  local old = known[key]
  if old then
    local rest = (count[old[1]] or 0) - old[2]
    count[old[1]] = rest > 0 and rest or nil
    packet.used = packet.used - 1
  end
  if id == 0 then
    known[key] = nil
  else
    local random = number(hex, at + RANDOM, 4)
    known[key] = { id, amount, random > 0 and random < SIGN and random or nil }
    packet.used = packet.used + 1
    count[id] = (count[id] or 0) + amount
    BE.ItemName(id)         -- asks for the name if the client does not know it
  end
end

local function finish(packet)
  local bank = packet.bank
  cells[bank], counts[bank], used[bank] = packet.cells, packet.counts, packet.used
  places[bank] = packet.place or places[bank]
  local affixes = {}
  for _, cell in pairs(packet.cells) do
    if cell[3] then
      affixes[cell[1]] = affixes[cell[1]] or {}
      affixes[cell[1]][cell[3]] = (affixes[cell[1]][cell[3]] or 0) + cell[2]
    end
  end
  BE.db.bank.affixes[bank == WARBAND and realm or character] = affixes
  if bank == WARBAND then
    BE.db.bank.warband[realm] = packet.counts
  else
    BE.db.bank.own[character] = packet.counts
    seen = true
  end
  byName = nil
  if B.onRead then B.onRead() end
  if B.onBags and places[bank] and packet.gold then
    B.onBags(bank, places[bank], packet.used, packet.gold, packet.unlocked)
  end
  BE.Once("bank.refresh", 0.3, BE.Summary.Refresh)
end

-- One item for each step. A whole list replaces the old one only once it is read to its end.
local function read()
  local packet = packets[1]
  if not packet then return true end
  if not packet.cells then
    if packet.whole then
      packet.cells, packet.counts, packet.used = {}, {}, 0
    elseif cells[packet.bank] then
      packet.cells, packet.counts, packet.used = cells[packet.bank], counts[packet.bank], used[packet.bank]
    else                    -- a change to a list we have not seen
      tremove(packets, 1)
      return #packets == 0
    end
  end
  if packet.left > 0 then
    readCell(packet)
    return false
  end
  finish(packet)
  tremove(packets, 1)
  return #packets == 0
end

-- ------------------------------------------------------- Warband Bank --

local function send(from, slot, to, amount)
  own = true
  ExtBankMove(from, slot, to, 0, amount)
  own = false
end

local function pick(bank)
  peeking = false
  send(PICK, bank, 0, 0)
end

local function peek()
  if not atBank or peeked or inUse or busy then return end
  peeked = true
  pick(WARBAND)
  peeking = true
end

local function peekBack()
  if peeking then pick(EXTENDED) end
end

-- Every call, ours and those of the server's UI. When somebody else picks a bank, that is the one that stays.
local function onMove(from, bank)
  if from == PICK then picked = bank == WARBAND and WARBAND or EXTENDED end
  if own then return end
  if from == PICK then peeking = false end
  if B.onOther then B.onOther() end
end

local function onActive(active) inUse = active == 1 or active == true end

-- The bags of a whole list, each u8 bag slot, u32 id, u32 its number, u8 slots.
local function readBags(hex)
  local place = { slots = number(hex, 3, 1), size = 0, bags = {} }
  for i = 0, number(hex, 5, 1) - 1 do
    local at = 7 + i * BAG_SIZE
    local id, size = number(hex, at + 2, 4), number(hex, at + 18, 1)
    if id ~= 0 then
      place.bags[#place.bags + 1] = { id, size, slot = number(hex, at, 1) }
      place.size = place.size + size
    end
  end
  return place
end

-- The message: u8 kind (0 = whole list, else changes), u8 open bag slots, u8 bags, the bags of a whole list,
-- u16 items, the items (u8 bag, u8 slot, u32 id, u32 count, 13 bytes more), u8 bank, u64 its gold, u8 Warband
-- Bank unlocked.
local function onPacket(hex)
  if type(hex) ~= "string" or #hex < 10 then return end
  local whole = number(hex, 1, 1) == 0
  local at = 7 + (whole and number(hex, 5, 1) * BAG_SIZE or 0)
  local left = number(hex, at, 2)
  at = at + 4
  local tail = at + left * CELL_SIZE
  local bank = number(hex, tail, 1) == WARBAND and WARBAND or EXTENDED
  packets[#packets + 1] = { hex = hex, at = at, left = left, bank = bank, whole = whole,
    place = whole and readBags(hex) or nil,
    gold = #hex >= tail + 17 and number(hex, tail + 2, 8) or nil,
    unlocked = number(hex, tail + 18, 1) == 1 }
  BE.Work("bank.read", read)

  if bank == WARBAND then
    if peeking then BE.Once("bank.back", 0.05, peekBack) else peeked = true end
  elseif atBank and not peeked and number(hex, tail + 18, 1) == 1 then
    BE.Once("bank.peek", PEEK_DELAY, peek)
  end
end

-- ---------------------------------------------------------- taking out --

-- Whether one of the two banks has some of an item, as far as we know.
function B.Has(bank, id) return usable and id ~= nil and (counts[bank][id] or 0) > 0 end

-- Whether this bank is the picked one and read to its end; only then a place in it is what we think it is.
function B.IsReady(bank) return usable and picked == bank and cells[bank] ~= nil and #packets == 0 end

-- Picks a bank. Its list comes anew, so the old one is not to be trusted any more.
function B.Show(bank)
  if not usable then return end
  cells[bank] = nil
  pick(bank)
end

-- Before items are taken out. Returns the bank to go back to.
function B.Begin()
  local home = peeking and EXTENDED or picked
  busy, peeking = true, false
  return home
end

-- After it. home = nil: leave picked what is picked.
function B.Finish(home)
  busy = false
  if home and picked ~= home then B.Show(home) end
end

-- What lies in each bag of a bank: [slot of the bag] = { used, items = { [item id] = how many } }; nil if its list was
-- not read in this session.
function B.Contents(bank)
  if not cells[bank] then return nil end
  local bags = {}
  for place, cell in pairs(cells[bank]) do
    local slot = place % 256 - FIRST_BAG
    local bag = bags[slot] or { used = 0, items = {} }
    bags[slot] = bag
    bag.used, bag.items[cell[1]] = bag.used + 1, (bag.items[cell[1]] or 0) + cell[2]
  end
  return bags
end

-- The stacks of an item in a bank that is ready: [place] = how many.
function B.Stacks(bank, id)
  local stacks = {}
  for place, cell in pairs(cells[bank] or {}) do
    if cell[1] == id then stacks[place] = cell[2] end
  end
  return stacks
end

-- Moves a stack of the picked bank into the bags; amount = only that many of it, 0 = all.
function B.Take(place, amount) send(place % 256, floor(place / 256), TO_BAGS, amount) end

BE.OnReady(function()
  realm = GetRealmName() or "?"
  character = (UnitName("player") or "?") .. " - " .. realm
  local saved = BE.db.bank
  seen = saved.own[character] ~= nil
  counts[EXTENDED] = saved.own[character] or counts[EXTENDED]
  counts[WARBAND] = saved.warband[realm] or counts[WARBAND]

  if type(ExtBank_OnPacket) ~= "function" then return end
  hooksecurefunc("ExtBank_OnPacket", onPacket)
  -- without these two there is no telling whether it is safe to pick a bank: read along only
  if type(ExtBankMove) ~= "function" or type(ExtBankSetActive) ~= "function" then return end
  usable = true
  hooksecurefunc("ExtBankMove", onMove)
  hooksecurefunc("ExtBankSetActive", onActive)
  BE.On("BANKFRAME_OPENED", function() atBank, peeked, peeking = true, false, false end)
  BE.On("BANKFRAME_CLOSED", function() atBank, peeking = false, false end)
end)
