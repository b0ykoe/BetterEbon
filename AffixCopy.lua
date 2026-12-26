-- BetterEbon - Copy Affixes: puts learned affixes on spare gear in the bags, to trade it.
--
-- An affix stays learned however often it is engraved, and whoever gets the item can learn it from there.
-- The page counts what a copy of every learned affix, or of those the search finds, still requires: one
-- item each, of a kind that takes the affix. It pairs them with the gear in the bags and engraves one
-- pair for each click, which it names before.
--
-- Only gear that can be traded and has nothing to lose is used: rare or epic, not soulbound, without an
-- affix or a random enchantment. The cheapest goes first. Nothing in the server's UI says whether an
-- engraving binds the item, so that is looked at after each one, and it ends there if it does.

local _, BE = ...
local UI, A, S, P = BE.UI, BE.Affixes, BE.Summary, BE.Plan
local C = {}
BE.Copy = C

local ipairs, tonumber, select, type = ipairs, tonumber, select, type
local match, gmatch, format = string.match, string.gmatch, string.format
local min, sort = math.min, table.sort
local GetItemInfo, GetContainerItemLink = GetItemInfo, GetContainerItemLink

local REPLY_WAIT = 8          -- seconds
local LINK_WAIT = 0.3         -- seconds between two looks at the item after the server's yes
local LINK_TRIES = 10

local cfg                     -- our settings, set at login
local out                     -- this character's: familyId or "item:<id>" -> true, left out
local page
local job                     -- the engraving that is on its way: { spell, name, link, bag, slot, answered, tries }
local binds = false           -- an engraving has bound its item

-- ---------------------------------------------------------------- bags --

local BOUND = {}              -- lines of a tooltip that say an item can not be traded
for _, name in ipairs({ "ITEM_SOULBOUND", "ITEM_ACCOUNTBOUND", "ITEM_BIND_TO_ACCOUNT", "ITEM_BIND_QUEST", "ITEM_CONJURED" }) do
  if _G[name] then BOUND[_G[name]] = true end
end

local tip
local scanned = {}            -- place in the bags -> { link, bound }, since the page was opened

-- Only the tooltip knows whether an item is bound. One that can not be read counts as bound.
local function isBound(bag, slot)
  tip = tip or CreateFrame("GameTooltip", "BetterEbonBagTip", nil, "GameTooltipTemplate")
  tip:SetOwner(UIParent, "ANCHOR_NONE")
  tip:SetBagItem(bag, slot)
  local bound = tip:NumLines() < 2
  for i = 2, min(tip:NumLines(), 8) do
    if BOUND[_G["BetterEbonBagTipTextLeft" .. i]:GetText() or ""] then bound = true end
  end
  tip:Hide()
  return bound
end

local function wasBound(bag, slot, link)
  local key = bag * 100 + slot
  local seen = scanned[key]
  if not seen or seen.link ~= link then
    seen = { link = link, bound = isBound(bag, slot) }
    scanned[key] = seen
  end
  return seen.bound
end

local function byPrice(a, b)
  if a.quality ~= b.quality then return a.quality < b.quality end
  if a.level ~= b.level then return a.level < b.level end
  if a.bag ~= b.bag then return a.bag < b.bag end
  return a.slot < b.slot
end

-- What can be traded in the bags: the copies by enchantId, the free pieces with the cheapest first, those
-- left out, and how many epics are left alone. A piece: { bag, slot, link, key, quality, level, takes, icon }.
local function readBags()
  local copies, free, left, epics = {}, {}, {}, 0
  for bag = 0, NUM_BAG_SLOTS do
    for slot = 1, GetContainerNumSlots(bag) do
      local link = GetContainerItemLink(bag, slot)
      if link then
        local _, _, quality, level, _, _, _, _, equipLoc, icon = GetItemInfo(link)
        local affix, takes = A.Of(link), P.TAKES[equipLoc or ""]
        local usable = takes and (quality == 3 or quality == 4) and A.Random(link) == 0
        if (affix or usable) and not select(3, GetContainerItemInfo(bag, slot)) and not wasBound(bag, slot, link) then
          local piece = { bag = bag, slot = slot, link = link, key = "item:" .. (match(link, "item:(%d+)") or 0),
            quality = quality or 0, level = level or 0, takes = takes, icon = icon }
          if affix then
            copies[affix.enchantId] = copies[affix.enchantId] or piece
          elseif out[piece.key] then
            left[#left + 1] = piece
          elseif quality == 4 and not cfg.epic then
            epics = epics + 1
          else
            free[#free + 1] = piece
          end
        end
      end
    end
  end
  sort(free, byPrice)
  return copies, free, left, epics
end

-- Spreads the pieces over the kinds of affixes: need[kind] is how many are wanted. As many as possible find
-- a use, the first ones before the others: one that has its place moves to another kind to make room.
-- Returns kind -> its pieces.
local function spread(free, need)
  local on = {}
  for kind = 1, #P.KINDS do on[kind] = {} end
  local function place(piece, tried)
    for digit in gmatch(piece.takes, "%d") do
      local kind = tonumber(digit)
      if not tried[kind] and need[kind] > 0 then
        tried[kind] = true
        local here = on[kind]
        if #here < need[kind] then
          here[#here + 1] = piece
          return true
        end
        for i = 1, #here do
          if place(here[i], tried) then
            here[i] = piece
            return true
          end
        end
      end
    end
    return false
  end
  for _, piece in ipairs(free) do place(piece, {}) end
  return on
end

-- ------------------------------------------------------------- collect --

local function affixOf(family) return family.ranks[family.known].affix end

local function byRank(a, b)
  if a.family.known ~= b.family.known then return a.family.known > b.family.known end
  return a.family.name < b.family.name
end

local function items(count) return format("%d %s", count, count == 1 and "item" or "items") end

-- Rows for the list, two lines that sum them up, the row that comes next, and how many copies are missing.
-- A row has a family and with it a piece to engrave or a copy that is done, or only a piece left out.
local function collect(terms)
  local copies, free, left, epics = readBags()
  local groups, need, done, leftOut = {}, {}, {}, {}
  local missing, cost, foreign = 0, 0, 0
  for kind = 1, #P.KINDS do groups[kind] = {} end
  for _, family in ipairs(A.Families()) do
    if family.known > 0 and family.known >= cfg.rank and (cfg.category == 0 or family.category == cfg.category)
        and BE.HasAll(family.text, terms) then
      local affix = affixOf(family)
      local item = { family = family, copy = copies[affix.enchantId] }
      if out[family.id] then
        item.copy, item.note = nil, A.EffectOf(affix)
        leftOut[#leftOut + 1] = item
      elseif item.copy then
        item.note = item.copy.link
        done[#done + 1] = item
      elseif not A.Mine(family) then
        foreign = foreign + 1        -- the server lets only its own class engrave it
      else
        local group = groups[family.category]
        item.cost = affix.applyCost or 0
        missing, cost = missing + 1, cost + item.cost
        group[#group + 1] = item
      end
    end
  end

  local rows = {}
  local function add(title, note, list)
    if #list == 0 then return end
    rows[#rows + 1] = { header = title, note = note }
    for _, item in ipairs(list) do rows[#rows + 1] = item end
  end
  for kind, group in ipairs(groups) do
    sort(group, byRank)
    need[kind] = #group
  end
  local fitting, now, first = 0, 0, nil
  for kind, pieces in ipairs(spread(free, need)) do
    for i, item in ipairs(groups[kind]) do
      item.piece = pieces[i]
      if item.piece then
        fitting, now, first = fitting + 1, now + item.cost, first or item
        item.note = "|cffc0a060on|r " .. item.piece.link
      else
        item.note = A.EffectOf(affixOf(item.family))
      end
    end
    add(P.KINDS[kind], format("requires %s, %d in your bags: %s", items(need[kind]), #pieces, P.GOES_ON[kind]), groups[kind])
  end
  add("Ready to trade", "copies in your bags, shift click links one in the chat", done)
  add("Affixes left out", "right click takes one back in", leftOut)
  local pieces = {}
  for i, piece in ipairs(left) do pieces[i] = { left = piece, note = "not used for a copy" } end
  add("Items left out", "right click takes one back in", pieces)

  local summary = ""
  if missing > 0 then
    summary = format("|cffffd100Copy all %d - requires %s|r, %d of them in your bags", missing + #done, items(missing), fitting)
    if epics > 0 then summary = format("%s (and %d epic, not used)", summary, epics) end
    if #done > 0 then summary = format("%s, %d copied already", summary, #done) end
    summary = format("%s\nEngraving costs %s", summary, S.Coins(cost))
    if fitting > 0 and fitting < missing then
      summary = format("%s, %s for the %d you have an item for", summary, S.Coins(now), fitting)
    end
  elseif #done > 0 then
    summary = format("|cff40ff40All %d copied|r\nNothing to engrave", #done)
  end
  if foreign > 0 and summary ~= "" then
    summary = format("%s. %d more can only be engraved by their own class", summary, foreign)
  end
  return rows, summary, first, missing
end

-- ------------------------------------------------------------- engrave --

-- for AffixPlan.lua: the server's answer does not say what it is for, so only one of the two asks at a time
function C.Busy() return job ~= nil end

local function finish(text)
  job = nil
  BE.Cancel("copy.engrave")
  if text then BE.Print(text) end
  C.Refresh()
end

-- The item link follows the server's yes a moment later. Until then the item looks free, and the next click
-- would pay for it once more.
local function settle()
  local affix = A.Of(GetContainerItemLink(job.bag, job.slot))
  if affix and affix.id == job.spell then
    if not isBound(job.bag, job.slot) then return finish() end
    binds = true
    return finish("|cffff6060" .. job.name .. " is engraved, but that has bound the item to you. No more copies are made.|r")
  end
  job.tries = job.tries + 1
  if job.tries >= LINK_TRIES then
    return finish(job.name .. " was engraved, but the item does not show it yet. Look at it before you go on.")
  end
  BE.After("copy.engrave", LINK_WAIT, settle)
end

local function onReply(done, reason)
  if not job or job.answered then return end
  if not done then
    return finish(format("%s was not engraved. %s", job.name, reason or "The server refused it."))
  end
  job.answered = true
  BE.After("copy.engrave", LINK_WAIT, settle)
end

-- The server's own bag and slot numbers.
local function serverPlace(bag, slot)
  if bag == 0 then return 255, 22 + slot end
  return 18 + bag, slot - 1
end

-- One click, one engraving: exactly the pair the row shows.
local function engrave(item)
  if not item or not item.piece or job or binds or P.Busy() then return end
  local affix, piece = affixOf(item.family), item.piece
  local bag, slot = piece.bag, piece.slot
  if GetContainerItemLink(bag, slot) ~= piece.link or isBound(bag, slot) then
    BE.Print("Your bags have changed. Look at the list again.")
    scanned = {}
    return C.Refresh()
  elseif GetMoney() < item.cost then
    return BE.Print(format("Engraving that costs %s, you have %s.", S.Coins(item.cost), S.Coins(GetMoney())))
  end
  job = { spell = affix.id, name = A.NameOf(affix), link = piece.link, bag = bag, slot = slot, tries = 0 }
  BE.After("copy.engrave", REPLY_WAIT, function() finish("The server did not answer. Look at the item before you go on.") end)
  ExtractionService.RequestApplyAffix(affix.id, serverPlace(bag, slot))
  C.Refresh()
end

-- ---------------------------------------------------------------- page --

local function showTip(self)
  local item = self.item
  if not item or item.header then return end
  local family, piece = item.family, item.piece or item.copy or item.left
  GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
  if piece then
    GameTooltip:SetBagItem(piece.bag, piece.slot)
    GameTooltip:AddLine(" ")
  end
  if family and not item.copy then
    local affix = affixOf(family)
    local text = ExtractionService.DisplayText(affix) or ""
    if piece then
      GameTooltip:AddLine(format("Engrave: %s for %s", A.NameOf(affix), S.Coins(item.cost)), 1, 0.82, 0)
    else
      GameTooltip:SetText(A.NameOf(affix), 1, 1, 1)
    end
    GameTooltip:AddLine(ExtractionUI.RenderAffixText(text, false) or text, 1, 0.5, 0, true)
    GameTooltip:AddLine(format("%s: %s", P.KINDS[family.category], P.GOES_ON[family.category]), 0.7, 0.7, 0.7, true)
    if item.cost and not piece then
      GameTooltip:AddLine("Needs a piece of these in your bags: rare or epic, not soulbound, without an affix or a random enchantment.",
        1, 0.38, 0.38, true)
    end
    GameTooltip:AddLine(" ")
  end
  if item.copy then GameTooltip:AddLine("Shift click: link it in the chat", 0.1, 1, 0.1) end
  if item.left then
    GameTooltip:AddLine("Right click: may be used for a copy again", 0.1, 1, 0.1)
  else
    GameTooltip:AddLine(out[family.id] and "Right click: take this affix back in" or "Right click: leave this affix out", 0.1, 1, 0.1)
  end
  if item.piece then GameTooltip:AddLine("Shift right click: do not use this item", 0.1, 1, 0.1) end
  GameTooltip:Show()
end

local function createRow(row)
  UI.ItemRow(row)
  row.engrave = UI.Button(row, "Engrave", 70, function() engrave(row.item) end)
  row.engrave:SetHeight(16)
  row.engrave:SetPoint("TOPRIGHT", -2, -2)
  UI.Tip(row.engrave, "Engrave", "Engraves this affix on the item named below it, for the price below this button.")
  row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  row:SetScript("OnClick", function(self, mouse)
    local item = self.item
    if not item or item.header then return end
    if mouse ~= "RightButton" then
      local piece = item.copy or item.piece
      if piece then HandleModifiedItemClick(piece.link) end
      return
    end
    PlaySound("igMainMenuOptionCheckBoxOn")
    local key = item.left and item.left.key or item.piece and IsShiftKeyDown() and item.piece.key or item.family.id
    out[key] = not out[key] or nil
    GameTooltip:Hide()
    C.Refresh()
  end)
  row:SetScript("OnEnter", showTip)
  row:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

local function updateRow(row, item)
  local change = item.piece ~= nil
  UI.Show(row.engrave, change)
  row.engrave:SetActive(not job and not binds)
  row.name:SetPoint("TOPRIGHT", change and row.engrave or row.count, "TOPLEFT", -6, change and -1 or 0)
  if UI.FillItemRow(row, item) then return end
  row.icon:SetTexture(item.left and item.left.icon or item.family and item.family.icon)
  row.name:SetText(item.left and item.left.link or A.NameOf(affixOf(item.family)))
  row.count:SetText(item.copy and "|cff40ff40ready|r" or item.cost and not change and "|cffff6060needs an item|r" or "")
  row.price:SetText(item.cost and S.Coins(item.cost) or "")
end

function C.Refresh()
  if page and page:IsVisible() then page:Refresh() end
end

function C.BuildPage(parent, top)
  page = UI.Page(parent, top)
  local terms, nextItem = {}, nil
  local function get(key) return function() return cfg[key] end end
  local function set(key)
    return function(value)
      cfg[key] = value
      page:Refresh(true)
    end
  end
  local box = UI.EditBox(page, 160, "Search name or effect", function(text)
    terms = BE.ParseSearch(text)
    BE.After("copy.search", 0.1, function()
      if page:IsVisible() then page:Refresh(true) end
    end)
  end)
  box:SetPoint("TOPLEFT", 0, 0)
  page:Add(UI.Cycle(page, "Rank: ", 126, A.RANKS, get("rank"), set("rank"),
    "Only affixes you have learned in this rank. The copy always has your highest one.\nLeft click: next, right click: previous."), 166, 0)
  page:Add(UI.Cycle(page, "Kind: ", 126, A.KINDS, get("category"), set("category"),
    "The kinds of the Affix Book.\nLeft click: next, right click: previous."), 298, 0)
  page:Add(UI.Cycle(page, "Use: ", 140, { { false, "rare items" }, { true, "rare and epic" } }, get("epic"), set("epic"),
    "Which gear in your bags may be used for the copies. The cheapest goes first, and never one that is soulbound or has an affix already."), 430, 0)
  local button = UI.Button(page, "", 150, function() engrave(nextItem) end)
  button:SetPoint("TOPRIGHT", 0, 0)
  UI.Tip(button, "Engrave next", "Engraves the affix named after \"Next\" on the item named there. One click, one engraving. Works next to an Enchanted Anvil, or anywhere with the Toolbelt's Portable Affix-Anvil.")
  local status = UI.Text(page, "GameFontHighlightSmall")
  status:SetPoint("TOPLEFT", 4, -28)
  status:SetPoint("TOPRIGHT", -4, -28)
  status:SetHeight(26)
  status:SetJustifyV("TOP")
  local step = UI.Text(page, "GameFontHighlight")
  step:SetPoint("TOPLEFT", 4, -58)
  step:SetPoint("TOPRIGHT", -4, -58)
  step:SetHeight(14)
  local list = UI.List(page, 34, createRow, updateRow)
  list:SetPoint("TOPLEFT", 0, -78)
  list:SetPoint("BOTTOMRIGHT", 0, 0)

  -- reset: back to the top of the list
  function page:Refresh(reset)
    self:Sync()
    local rows, summary, first, missing = collect(terms)
    nextItem = first
    local waiting = #A.Families() == 0
    list:SetData(rows, not reset, waiting and "Waiting for the server's list of affixes ..."
      or "You have learned no affix that matches and that your class can engrave.")
    status:SetText(summary)
    button:SetLabel(job and "Engraving ..." or "Engrave next")
    button:SetActive(first ~= nil and not job and not binds)
    if binds then
      step:SetText("|cffff6060Engraving has bound an item to you, so copies can not be traded.|r")
    elseif job then
      step:SetText(format("Engraving |cff40ff40%s|r on %s ...", job.name, job.link))
    elseif first then
      step:SetText(format("Next: |cff40ff40%s|r on %s for %s", A.NameOf(affixOf(first.family)), first.piece.link, S.Coins(first.cost)))
    else
      step:SetText(missing > 0 and "|cffff6060No item in your bags fits.|r Point at an affix to see what it needs." or "")
    end
  end

  local function onBags() BE.Once("copy.bags", 0.3, C.Refresh) end
  local open = false
  page:SetScript("OnShow", function(self)
    if open then return end
    open = true
    scanned = {}
    A.Ensure()
    BE.On("BAG_UPDATE", onBags)
    self:Refresh()
  end)
  page:SetScript("OnHide", function()
    if not open then return end
    open = false
    BE.Off("BAG_UPDATE", onBags)
    BE.Cancel("copy.bags")
    BE.Cancel("copy.search")
  end)
  return page
end

BE.OnReady(function()
  cfg = BE.db.copy
  local character = (UnitName("player") or "?") .. " - " .. (GetRealmName() or "?")
  if type(BE.db.copyOut[character]) ~= "table" then BE.db.copyOut[character] = {} end
  out = BE.db.copyOut[character]
  -- the server's UI calls these for every answer to an engraving
  if type(ExtractionUI) == "table" and ExtractionUI.OnApplySuccess and ExtractionUI.OnApplyFail then
    hooksecurefunc(ExtractionUI, "OnApplySuccess", function() onReply(true) end)
    hooksecurefunc(ExtractionUI, "OnApplyFail", function(reason) onReply(false, reason) end)
  end
end)
