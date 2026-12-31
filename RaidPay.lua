-- BetterEbon - Raid Pay: how many Soul Shards a raid pays for its clear, and how many clears a rank of the skill tree
-- takes. The page "Node Ranks" (NodeRanks.lua) shows it below a node.
--
-- A raid pays each character once a week, when its last boss is dead: a fixed amount that grows with the Torment, times
-- the Soul Shard multiplier of the character. The server only names it to who is inside, in the message for its instance
-- tracker. BASE is what the clears of 2026-12-30 come to for the raids that were open then. When the server says
-- something else, that takes its place, and a raid that is not in there gets its amount the same way. Whether that message has
-- the multiplier in it shows with the raids of BASE, and is kept for the others.
--
-- Soul Shards pay for the Milestones of the tree. A Prestige turns them into Soul Essence, and Endless Harvest costs that.

local _, BE = ...
local UI, S, C, R = BE.UI, BE.Stats, BE.Chars, BE.Raids
local P = {}
BE.RaidPay = P

local ipairs, pairs, tonumber, type, strsplit = ipairs, pairs, tonumber, type, strsplit
local abs, ceil, floor, log, max, min = math.abs, math.ceil, math.floor, math.log, math.max, math.min
local format, concat, sort = string.format, table.concat, table.sort

local TOP = 10              -- up to this Torment the amount grows by GROWTH each, above it as the server's own table says
local GROWTH = 1.1314
local LAST, STEP = 30, 1.15 -- that table in short, should it be missing: STEP for each Torment up to LAST
local BASE = {              -- [map] = what the raid pays on Torment TOP, without any multiplier
  [533] = 9600, [409] = 6400, [532] = 5600, [565] = 2000, [544] = 1200, [615] = 1200, [616] = 1200,
}
local PER_BOSS, LEAST = 640, 1200      -- about that much for each boss, but no raid pays less: for one that is not in BASE
local CLEAR = 1.5           -- from this multiplier on a message says for sure whether it is in there
local SAME = 0.02           -- a difference up to this is only rounding
local ELIXIR, ELIXIR_SPELL = 1.25, 600177      -- the Elixir of Shards
local LIMITED = 15          -- so many times a Prestige has a limit
local LINES = 7             -- of the text above the raids
local GRAY = "|cff909090"
local ELSE = { ash = "Soul Ashes", artisan = "Artisan Souls" }   -- what raids do not pay for their clear

local pane
local asked = false         -- the server was asked for the numbers of the Prestige

local function bridge() return ProjectEbonhold.SkillTree.RebuildBridge end
local function thousands(n) return bridge().FormatThousands(floor(n + 0.5)) end

-- ---------------------------------------------------------- what it pays --

-- How much more than Torment TOP a higher one pays.
local function above(torment)
  if torment <= TOP then return 1 end
  local tiers = ProjectEbonhold.TormentTierData
  local tier = tiers and tiers[min(torment + 1, #tiers)]
  return tier and tier.rewards and tier.rewards.clear_shard_multiplier or STEP ^ (min(torment, LAST) - TOP)
end

-- The Soul Shards of a clear without any multiplier; nil if they are not known.
function P.Base(raid, torment)
  local said = BE.db.raidPay[raid.map] or {}
  if said[torment] then return said[torment] * above(torment) end
  local top = said[TOP] or BASE[raid.map]
  if not top then                       -- only seen on lower ones: the highest of them comes closest
    local from
    for tier in pairs(said) do from = max(from or 0, tier) end
    if not from then return nil end
    top = said[from] * GROWTH ^ (TOP - from)
  end
  return top / GROWTH ^ max(0, TOP - torment) * above(torment)
end

-- What Endless Harvest alone makes of a Soul Shard: 1% more for each rank, twice as much for every ten. Nil until the
-- skill tree is there.
local function harvest()
  local tree, realm, tiers = bridge(), ProjectEbonhold.RealmSkillTree, ProjectEbonhold.SkillTree.InfiniteTiers
  local ranks = tree and tree.ValidatedRanks and tree.ValidatedRanks()
  if not (ranks and realm) then return nil end
  local rank = ranks[realm.harvestNodeId] or 0
  if tiers and tiers.CountedRank then rank = tiers.CountedRank(realm.harvestNodeId, rank) end
  return (1 + rank / 100) * 2 ^ floor(rank / 10)
end

-- What every Soul Shard of this character is multiplied by, and whether an Elixir of Shards is a part of it. The server
-- says the number, but not whether the elixir is in there: it is not if Endless Harvest alone comes to it.
function P.Multiplier()
  local run, name = EbonholdPlayerRunData, GetSpellInfo(ELIXIR_SPELL)
  local factor = 1 + (type(run) == "table" and run.soulShardsBonusPct or 0) / 100
  local elixir = name and UnitBuff("player", name) and true or false
  local alone = elixir and harvest()
  if alone and abs(factor / alone - 1) < SAME then factor = factor * ELIXIR end
  return factor, elixir
end

local function raidNamed(name)
  for _, raid in ipairs(R.All()) do
    if raid.name == name then return raid end
  end
end

-- "<name>|<raid>|<Torment>|<cleared>|<Soul Shards>|...": while bosses are left, that is what the clear will pay. It is
-- not said whether the multiplier is in there already. That can make hundreds of times as much, so whatever comes closest
-- to what we expect is the amount without it.
local function onTracker(body)
  local name, isRaid, torment, cleared, shards = strsplit("|", body)
  torment, shards = tonumber(torment), tonumber(shards)
  if isRaid ~= "1" or cleared == "1" or not torment or not shards or shards <= 0 then return end
  if UnitLevel("player") < R.LEVEL then return end
  local raid = raidNamed(BE.Trim(name))
  if not raid then return end

  local known, sure = P.Base(raid, torment), BASE[raid.map]
  -- never by what was read before: a wrong amount would confirm itself
  local expected = (sure or max(LEAST, PER_BOSS * #raid.bosses)) / GROWTH ^ max(0, TOP - torment) * above(torment)
  local factor, elixir = P.Multiplier()
  local pays = shards
  local function try(amount)
    if abs(log(amount / expected)) < abs(log(pays / expected)) then pays = amount end
  end
  local inside = BE.db.raidPayFull       -- whether the multiplier is in there, once a raid of BASE has shown it
  if not sure and inside ~= nil then
    pays = inside and shards / factor or shards
  else
    try(shards / factor)
    if sure and factor > CLEAR and abs(pays / expected - 1) < SAME then BE.db.raidPayFull = pays ~= shards end
    if elixir and sure then             -- only one of the two may be in there
      try(shards / ELIXIR)
      try(shards / factor * ELIXIR)
    end
  end
  if known and abs(pays / known - 1) < SAME then return end

  BE.db.raidPay[raid.map] = BE.db.raidPay[raid.map] or {}
  BE.db.raidPay[raid.map][min(torment, TOP)] = pays / above(torment)
  P.Refresh()
end

-- The last clear in the statistics, of any character: an entry of the log.
local function lastClear(raid)
  local last
  for _, char in pairs(S.Chars()) do
    local list = char.log or {}
    for i = #list, 1, -1 do
      local entry = list[i]
      if entry.kind == "raid" and entry.won and entry.name == raid.name and (entry.c.s or 0) > 0 then
        if not last or entry.at > last.at then last = entry end
        break
      end
    end
  end
  return last
end

-- -------------------------------------------------------- what is missing --

-- The Soul Shards in the runs of all characters here, and in how many: an offering or the end of the run banks them.
local function inRuns()
  local sum, count, realm = 0, 0, C.Mine().realm
  for _, char in pairs(C.All()) do
    if char.realm == realm and (char.shards or 0) > 0 then sum, count = sum + char.shards, count + 1 end
  end
  return sum, count
end

-- The part of the server's UI that knows the Prestige; nil until the server has said its numbers.
local function prestige()
  local service = ProjectEbonhold.PrestigeService
  if not (service and service.GetShardsPerEssence and service.IsGateProgressKnown) then return nil end
  if service.IsGateProgressKnown() then return service end
  if not asked and service.RequestPrestigeData then
    asked = true
    service.RequestPrestigeData()
  end
end

-- What a cost in the tree takes: { left = the Soul Shards that are still to be earned, lines = the text about it }. left
-- is nil if raids do not help with it, or if we cannot say.
local function need(cost, currency)
  if ELSE[currency] then
    return { lines = { "This node costs " .. ELSE[currency] .. ", and the clear of a raid pays Soul Shards.",
      "Those buy the Milestones of the tree, or a Prestige makes them the Soul Essence for Endless Harvest." } }
  end
  if cost <= 0 then return { left = 0, lines = { "You have this rank already." } } end

  local lines, shards, banked = {}, cost, max(0, bridge().Pool("shard") or 0)
  if currency == "essence" then
    local service = prestige()
    if not service then return { lines = { "The server has not said yet what a Soul Essence costs." } } end
    local essence, rate = max(0, cost - max(0, bridge().Pool("essence") or 0)), service.GetShardsPerEssence()
    if essence == 0 then return { left = 0, lines = { "You have enough Soul Essence for it." } } end
    shards, banked = essence * rate, (service.GetPendingEssence())
    lines[1] = format("%sMissing:|r %s Soul Essence, that is %s Soul Shards at %d each", GRAY, thousands(essence),
      S.Short(shards), rate)
    if service.GetTotalPrestiges() < LIMITED and essence > rate then
      lines[2] = format("%sYour next Prestige brings %d Soul Essence at most, so this takes more than one.|r", GRAY,
        rate)
    end
  else
    lines[1] = format("%sIt costs:|r %s Soul Shards", GRAY, thousands(shards))
  end
  local held, runs = inRuns()
  local left = max(0, shards - banked - held)
  lines[#lines + 1] = format("%sYou have:|r %s banked and %s in %s.  %sLeft to earn:|r %s", GRAY, S.Short(banked),
    S.Short(held), BE.Count(runs, "run"), GRAY,
    left == 0 and "|cff40ff40nothing|r" or "|cffffd100" .. S.Short(left) .. "|r")
  return { left = left, lines = lines }
end

-- ----------------------------------------------------------------- pane --

-- The raids that are open here, the one that pays the most first, and the characters that can go there:
-- { { raid, base, free = how many of them still can this week }, ... }, { { char, of = { [raid] = an entry of R.Of() } } }
local function collect(torment)
  local realm, crew, raids = C.Mine().realm, {}, {}
  local release = C.Settings().release[realm] or 1
  for _, char in pairs(C.All()) do
    local found = char.realm == realm and (char.level or 0) >= R.LEVEL and R.Of(char)
    if found then
      local one = { char = char, of = {} }
      for _, state in ipairs(found) do one.of[state.raid] = state end
      crew[#crew + 1] = one
    end
  end
  sort(crew, function(a, b) return a.char.name < b.char.name end)
  for i, raid in ipairs(R.All()) do
    if raid.release and raid.release <= release then
      local item = { raid = raid, base = P.Base(raid, torment), free = 0, place = i }
      for _, one in ipairs(crew) do
        if one.of[raid] and one.of[raid].left > 0 then item.free = item.free + 1 end
      end
      raids[#raids + 1] = item
    end
  end
  sort(raids, function(a, b)
    if (a.base or 0) ~= (b.base or 0) then return (a.base or 0) > (b.base or 0) end
    return a.place < b.place
  end)
  return raids, crew
end

local function factorText(factor) return format(factor < 100 and "x%.2f" or "x%.1f", factor) end

local function fillTip(tip, item, crew, torment)
  local factor, elixir = P.Multiplier()
  tip:SetText(item.raid.name .. ", " .. S.TierName(torment), 1, 0.82, 0)
  if item.base then
    local yours, bonus = item.base * factor, C.Mine().bonus or 0
    local function line(label, amount) tip:AddDoubleLine(label, amount, 1, 1, 1, 1, 1, 1) end
    line("The clear pays", thousands(item.base))
    line(elixir and "Your multiplier, with the elixir" or "Your multiplier", factorText(factor))
    line("Into your run", thousands(yours))
    if not elixir then line("With an Elixir of Shards", thousands(yours * ELIXIR)) end
    if bonus > 0 then
      line(format("Banked by an offering now, %.0f%% bonus", bonus), thousands(yours * (1 + bonus / 100)))
    end
  else
    tip:AddLine("Not known yet. The server says it once you are inside.", 1, 1, 1, true)
  end
  local last = lastClear(item.raid)
  if last then
    tip:AddLine(" ")
    tip:AddDoubleLine("Your last clear", thousands(last.c.s), 1, 0.82, 0, 1, 1, 1)
    tip:AddLine(S.TierName(last.tier or 0) .. ", " .. UI.Ago(last.at) .. ". What else paid in there is part of it.",
      0.7, 0.7, 0.7, true)
  end
  if #crew > 0 then tip:AddLine(" ") end
  for _, one in ipairs(crew) do
    local state = one.of[item.raid]
    if state then tip:AddDoubleLine(UI.ClassName(one.char.name, one.char.class), R.State(state)) end
  end
  tip:AddLine("Each character is paid once a week, when all bosses are dead.", 0.7, 0.7, 0.7, true)
end

-- "2 weeks, this one included": how long the characters need for it.
local function weeksText(left, now, week)
  if left <= now then return "That is enough." end
  local weeks = 1 + ceil((left - now) / week)
  return format("It takes %s weeks, this one included.", weeks < 1000 and weeks or S.Short(weeks))
end

-- parent: the page. pane:Refresh(cost, currency, torment): what the wanted rank still costs.
function P.Build(parent)
  pane = CreateFrame("Frame", nil, parent)
  local facts = UI.Text(pane, "GameFontHighlightSmall")
  facts:SetPoint("TOPLEFT")
  facts:SetPoint("TOPRIGHT")
  facts:SetHeight(LINES * 12 + 2)
  facts:SetJustifyV("TOP")
  local top = -(LINES * 12 + 8)
  local list = UI.Table(pane, {
    { "Raid", x = 6, width = 150 }, { "It pays", right = 226, width = 66 }, { "For you", right = 298, width = 66 },
    { "This week", right = 376, width = 72 }, { "Clears needed", right = 458, width = 80 },
  }, top)
  list:SetPoint("TOPLEFT", 0, top - 18)
  list:SetPoint("BOTTOMRIGHT")

  function pane:Refresh(cost, currency, torment)
    local info, factor, elixir = need(cost, currency), P.Multiplier()
    local raids, crew = collect(torment)
    local function clears(each)
      if not info.left or each <= 0 then return "" end
      return info.left == 0 and "-" or S.Short(ceil(info.left / each))
    end

    local rows, sum, now, free = {}, 0, 0, 0
    for i, item in ipairs(raids) do
      local yours = item.base and item.base * factor
      if yours then
        sum, now, free = sum + item.base, now + yours * item.free, free + item.free
      end
      rows[i] = {
        cells = { item.raid.name, yours and thousands(item.base) or "?", yours and S.Short(yours) or "?",
          item.free .. " of " .. #crew, yours and clears(yours) or "" },
        tip = function(tip) fillTip(tip, item, crew, torment) end,
      }
    end
    if #rows > 1 then
      rows[#rows + 1] = { head = true, cells = { "All of them once", thousands(sum), S.Short(sum * factor),
        free .. " left", clears(sum * factor) } }
    end

    local lines, week = info.lines, sum * factor * #crew
    lines[#lines + 1] = format("%sYour multiplier:|r %s%s", GRAY, factorText(factor),
      elixir and ", with an Elixir of Shards" or GRAY .. ", an Elixir of Shards makes it 25% more|r")
    if week > 0 then
      lines[#lines + 1] = format("%sWith %s:|r %s are left this week, %s in a whole one. %s", GRAY,
        BE.Count(#crew, "character"), S.Short(now), S.Short(week),
        (info.left or 0) > 0 and weeksText(info.left, now, week) or "")
    end
    facts:SetText(concat(lines, "\n"))
    list:SetData(rows, true, "The raids are not known yet.")
  end
  return pane
end

function P.Refresh()
  if pane and pane:IsVisible() then BE.Ranks.Refresh() end
end

BE.OnReady(function()
  BE.OnServer("SEND_INSTANCE_TRACKER", onTracker)
  BE.OnServer("SEND_PRESTIGE_DATA", P.Refresh)
  C.OnChange(P.Refresh)
end)
