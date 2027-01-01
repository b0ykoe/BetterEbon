-- BetterEbon - Craft list: beside the profession window, what the quests still want crafted, a wishlist of the
-- player's own and a search for every recipe we know of. A click on a row crafts it, or opens its profession first.
-- "Craft for quests" in the window itself takes the next one of the quests that can be made there.
--
-- A right click, or a click on a recipe without materials, shows what the recipe needs instead of the list: what is in
-- the bags, what lies in a bank, and what is to be bought and where. A click on a material gets it, see S.Act() in
-- QuestSummary.lua.
--
-- One click crafts one recipe, as often as it is needed or the materials last: that is the game's own repeat, the
-- same as its "Create" with a number. Nothing starts by itself.
--
-- Materials that are crafted themselves are jobs of their own, before what they are for. What is cheaper to buy is no
-- job: split() in QuestSummary.lua decides that.
--
-- What the quests need comes from QuestSummary.lua, and materials are counted in the bags, so it does not matter
-- what the window lists. Only a click looks for the recipe there, and crafts what it has found in that moment.
-- The search knows Recipes.lua and every recipe that was in a profession window in this session.
--
-- Opening another profession casts a spell, and only buttons of the game's secure kind may do that. They cannot be
-- changed in combat: the list stays as it is until the fight is over.

local _, BE = ...
local UI, Q = BE.UI, BE.Quests
local C = {}
BE.Craft = C

local ipairs, pairs, tonumber, tostring, type = ipairs, pairs, tonumber, tostring, type
local match, gsub, sub, lower, upper = string.match, string.gsub, string.sub, string.lower, string.upper
local format = string.format
local ceil, floor, max, min = math.ceil, math.floor, math.max, math.min
local sort, tremove, concat = table.sort, table.remove, table.concat
local GetItemCount, GetItemIcon, GetItemInfo, GetTime = GetItemCount, GetItemIcon, GetItemInfo, GetTime
local InCombatLockdown = InCombatLockdown

local WIDTH = 280
local TABS = 36             -- width of the server's profession tabs, between its window and our list
local WAIT = 5              -- seconds a click waits for the other profession to open
local FOUND = 60            -- results of a search, at most
local READ_TRIES = 3        -- looks at a profession while the client still loads its items
local NAME_TRIES = 5        -- refreshes while names of materials are on their way from the server
local UNKNOWN = "Interface\\Icons\\INV_Misc_QuestionMark"

local cfg, wishlist         -- our settings and the wishlist of this character, set at login
local panel, list, questButton, dock       -- dock: our icon in the profession window
local searchBox, listFooter, viewFooter, amountBox, wishButton
local open = false          -- the profession window is on screen
local quests = {}           -- the jobs of the quests, see complete()
local bought = 0            -- how many items the quests want are cheaper to buy than to craft
local professions           -- name -> { spellID, line } of what the character has learned; nil = read it again
local learned = {}          -- [item id] = true: a recipe for it was in a profession window, in this session
local whole = {}            -- [profession] = true: its whole list was seen, so what is not in learned is missing
local seen, made = {}, {}   -- the recipes of those windows, see describe(): by the recipe, by the item they make
local readSkill, readTotal  -- what of it was read last
local readTries = 0
local wanted, wantedAt      -- the job whose recipe is to be selected as soon as the window lists it
local terms = {}            -- what is searched for
local view                  -- the recipe whose materials are shown: { base, crafts, uses, back }; back = the one before
local moved = false         -- the list shows something else than before: start at its top
local nameTries = 0

-- --------------------------------------------------------- professions --

local function readProfessions()
  professions = {}
  local book = ProjectEbonhold.ProfessionBook
  local entries = type(book) == "table" and book.OpenableProfessions and book.OpenableProfessions() or {}
  for _, entry in ipairs(entries) do professions[entry.skill] = entry end
end

-- Whether the character has learned a profession.
function C.Has(skill)
  if not professions then readProfessions() end
  return professions[skill] ~= nil
end

-- Whether the character can make an item, as far as we know: not without the profession, and not if its whole list was
-- seen without the recipe. An enchantment has no id: there we do not know about the recipe.
function C.Able(skill, id)
  if not professions then readProfessions() end
  if not ProjectEbonhold.ProfessionBook then return true end      -- nobody tells us which ones there are
  return professions[skill] ~= nil and not (id and whole[skill] and not learned[id])
end

-- The profession in the window, nil if it is somebody else's. Afterwards, professions is filled.
local function openSkill()
  if not professions then readProfessions() end
  local line = GetTradeSkillLine()
  if not line or line == "UNKNOWN" or IsTradeSkillLinked() then return nil end
  for skill, entry in pairs(professions) do
    if entry.line == line then return skill end
  end
  return line
end

local function idIn(link, kind) return tonumber(match(link or "", kind .. ":(%d+)")) end

local function madeAt(place) return max(1, GetTradeSkillNumMade(place) or 1) end

-- Where the window lists the recipe of a job right now: by the recipe if that is known, else by what it makes, and how
-- many. Some have others beside them that make ten or a hundred at once; without the right one, that for the fewest.
local function placeOf(job)
  local other
  for i = 1, GetNumTradeSkills() do
    local _, kind = GetTradeSkillInfo(i)
    if kind and kind ~= "header" then
      if job.recipe then
        if idIn(GetTradeSkillRecipeLink(i), "enchant") == job.recipe then return i end
      elseif idIn(GetTradeSkillItemLink(i), "item") == job.id then
        if madeAt(i) == job.makes then return i end
        if not other or madeAt(i) < madeAt(other) then other = i end
      end
    end
  end
  return other
end

-- What the window says about a recipe: { recipe, id, name, skill, icon, makes, reagents }, see complete(). The second
-- value is false while the client still loads one of its items.
local function describe(place, skill)
  local name, kind = GetTradeSkillInfo(place)
  if not name or kind == "header" then return nil end
  local recipe = idIn(GetTradeSkillRecipeLink(place), "enchant")
  if not recipe then return nil end
  local link = GetTradeSkillItemLink(place)
  local base, loaded = {
    recipe = recipe, id = idIn(link, "item"), name = name, skill = skill, icon = GetTradeSkillIcon(place),
    makes = madeAt(place), reagents = {},
  }, link ~= nil
  for i = 1, GetTradeSkillNumReagents(place) do
    local _, _, count = GetTradeSkillReagentInfo(place, i)
    local id = idIn(GetTradeSkillReagentItemLink(place, i), "item")
    if id and (count or 0) > 0 then
      base.reagents[#base.reagents + 1] = { id, count }
    else
      loaded = false
    end
  end
  return base, loaded
end

-- Whether the window lists everything: no search, no filter, no collapsed group.
local function listsAll()
  local box = TradeSkillFrameSearchBox
  if box and BE.Trim(box:GetText()) ~= "" then return false end
  if TradeSkillFrameAvailableFilterCheckButton:GetChecked() then return false end
  if not GetTradeSkillSubClassFilter(0) or not GetTradeSkillInvSlotFilter(0) then return false end
  for i = 1, GetNumTradeSkills() do
    local _, kind, _, expanded = GetTradeSkillInfo(i)
    if kind == "header" and not expanded then return false end
  end
  return true
end

local function listAll()
  if TradeSkillFrameSearchBox then TradeSkillFrameSearchBox:SetText("") end
  SetTradeSkillItemLevelFilter(0, 0)
  SetTradeSkillItemNameFilter("")
  TradeSkillFrameAvailableFilterCheckButton:SetChecked(nil)
  TradeSkillOnlyShowMakeable(nil)
  SetTradeSkillSubClassFilter(0, 1, 1)
  UIDropDownMenu_SetSelectedID(TradeSkillSubClassDropDown, 1)
  UIDropDownMenu_SetText(TradeSkillSubClassDropDown, ALL_SUBCLASSES)
  SetTradeSkillInvSlotFilter(0, 1, 1)
  UIDropDownMenu_SetSelectedID(TradeSkillInvSlotDropDown, 1)
  UIDropDownMenu_SetText(TradeSkillInvSlotDropDown, ALL_INVENTORY_SLOTS)
  ExpandTradeSkillSubClass(0)
end

-- ---------------------------------------------------------------- jobs --

-- A job: { id, recipe, name, icon, skill, makes, crafts, reagents, uses, wish, viewed, result }. id = the item it makes,
-- recipe = the spell; what comes from Recipes.lua has only the first, an enchantment only the second. crafts = how often
-- it is to be done, wish = its entry on the wishlist, viewed = its materials are on display, result = found by the
-- search, step = it is a material for another job, parts = see hasParts(). This adds what depends on the moment:
--   here       its profession is the one in the window
--   possible   how many of the crafts the materials in the bags are enough for
--   stored     none so far, but with what lies in the banks they would be
--   missing    the profession or the recipe is not learned
local function complete(job, skill)
  local known = professions[job.skill]
  local possible, withBanks = job.crafts, job.crafts
  for _, reagent in ipairs(job.reagents) do
    local bags = GetItemCount(reagent[1]) or 0
    possible = min(possible, floor(bags / reagent[2]))
    withBanks = min(withBanks, floor((bags + BE.Bank.Stored(reagent[1])) / reagent[2]))
  end
  job.possible, job.stored = possible, possible == 0 and withBanks > 0
  job.here = job.skill == skill
  job.missing = not (known or job.here) or (not job.recipe and whole[job.skill] and not learned[job.id]) or false
  job.spell = known and not job.here and not job.missing and known.spellID or nil
  job.rank = job.missing and 4 or possible == 0 and 3 or job.here and 1 or 2
  return job
end

local function jobOf(base, crafts, skill)
  return complete({
    id = base.id, recipe = base.recipe, name = base.name, icon = base.icon, skill = base.skill, makes = base.makes,
    reagents = base.reagents, crafts = crafts,
  }, skill)
end

local function byRank(a, b)
  if a.rank ~= b.rank then return a.rank < b.rank end
  if a.skill ~= b.skill then return a.skill < b.skill end
  if a.step ~= b.step then return a.step end
  return a.name < b.name
end

-- An entry of Recipes.lua in the form of describe().
local function baseOf(name, recipe)
  return { id = recipe.id, name = name, skill = recipe.skill, makes = recipe.makes, reagents = recipe.reagents }
end

-- The recipe for a material, nil if nobody crafts it.
local function recipeFor(id, name)
  if made[id] then return made[id] end
  local recipe = name and BE.Summary.Recipe(lower(name))
  return recipe and recipe.id == id and baseOf(name, recipe) or nil
end

-- Whether what a job lacks can all be crafted first. ready: [item id] = true for what can be crafted right now, or once
-- its own materials are.
local function hasParts(job, ready)
  if job.possible > 0 then return false end
  for _, reagent in ipairs(job.reagents) do
    if (GetItemCount(reagent[1]) or 0) < reagent[2] and not ready[reagent[1]] then return false end
  end
  return true
end

-- What is to be crafted for the quests, or for the wishlist if wishes is "only". Then ready, see hasParts(), whether
-- names of materials are still loading, and how many items are cheaper to buy.
local function jobsFor(skill, wishes)
  local items, loading, readyMade = BE.Summary.ToCraft(wishes)
  local jobs, ready = {}, {}
  for i = #items, 1, -1 do                  -- from the materials to what is made of them
    local item = items[i]
    local recipe = item.recipe
    local job = jobOf(baseOf(item.name or "...", recipe), item.crafts, skill)      -- the game does not know every name yet
    job.uses, job.step, job.wishes = item.uses, item.mat or false, wishes
    job.parts = hasParts(job, ready)
    if job.id and not job.missing and (job.possible > 0 or job.parts) then ready[job.id] = true end
    jobs[#jobs + 1] = job
  end
  sort(jobs, byRank)
  return jobs, ready, loading, readyMade
end

local function wishJob(wish, skill)
  local job = jobOf(wish, wish.count, skill)
  job.wish = wish
  return job
end

local function viewJob(base, crafts, skill)
  local job = jobOf(base, crafts, skill)
  job.viewed = true
  return job
end

-- The same job with the numbers of this moment; nil if there is nothing left to do.
local function renew(job)
  local skill = openSkill()
  if job.viewed then return viewJob(job, job.crafts, skill) end
  if job.wish then return wishJob(job.wish, skill) end
  for _, other in ipairs((jobsFor(skill, job.wishes))) do
    if other.id == job.id then return other end
  end
end

-- What "Craft for quests" does next: the first one the materials are enough for, else one to look at.
local function nextJob()
  for _, job in ipairs(quests) do
    if job.here and not job.missing then return job end
  end
end

-- What a click on a job does: "view" its materials, "open" its profession, "craft" it, "show" it in the window.
local function actionOf(job)
  if job.result or not job.viewed and (job.missing or job.possible == 0) then return "view" end
  if job.missing then return "none" end
  if not job.here then return "open" end
  return job.possible > 0 and "craft" or "show"
end

-- -------------------------------------------------------------- search --

local index                 -- what Recipes.lua has: { key, id, skill, text }, made at the first search
local SMALL = { ["of"] = true, ["the"] = true, ["and"] = true, ["to"] = true, ["in"] = true, ["with"] = true,
  ["for"] = true, ["from"] = true, ["a"] = true }

local function buildIndex()
  index = {}
  for key, data in pairs(BE.Recipes) do
    local id, skill
    if type(data) == "string" then
      id, skill = match(data, "^(%d+);%d+;([^;]+)")
    else
      id, skill = data.id, data.skill
    end
    if id then index[#index + 1] = { key = key, id = tonumber(id), skill = skill, text = key .. " " .. lower(skill) } end
  end
end

-- "bolt of linen cloth" -> "Bolt of Linen Cloth", while the client does not know the item.
local function titled(key)
  return (gsub(key, "[%w']+", function(word)
    if not SMALL[word] then return upper(sub(word, 1, 1)) .. sub(word, 2) end
  end))
end

local function byMatch(a, b)
  if a.starts ~= b.starts then return a.starts end
  if a.known ~= b.known then return a.known end
  return a.text < b.text
end

local function resultRows(skill)
  if not index then buildIndex() end
  local found, first = {}, terms[1]
  local function look(text, profession, base, key)
    if not BE.HasAll(text, terms) then return end
    found[#found + 1] = { text = text, base = base, key = key, known = professions[profession] ~= nil,
      starts = sub(text, 1, #first) == first }
  end
  for _, base in pairs(seen) do look(base.text, base.skill, base) end
  for _, entry in ipairs(index) do
    if not made[entry.id] then look(entry.text, entry.skill, nil, entry.key) end
  end
  sort(found, byMatch)

  local rows = { { header = "Recipes", note = #found == 0 and "Nothing found"
    or #found > FOUND and format("The first %d of %d", FOUND, #found) or "Click: what it needs" } }
  for i = 1, min(#found, FOUND) do
    local base = found[i].base
    if not base then
      local recipe = BE.Summary.Recipe(found[i].key)
      base = baseOf(GetItemInfo(recipe.id) or titled(found[i].key), recipe)
    end
    local job = jobOf(base, 1, skill)
    job.result = true
    rows[i + 1] = job
  end
  return rows
end

-- --------------------------------------------------------------- craft --

local paint

local function notLearned(job) BE.Print(format("You have not learned how to make %s.", job.name)) end

-- Shows the recipe in the window, with the number to craft.
local function selectPlace(place, crafts)
  TradeSkillFrame_SetSelection(place)
  TradeSkillInputBox:SetNumber(max(1, crafts))
  local first = FauxScrollFrame_GetOffset(TradeSkillListScrollFrame)
  if place <= first or place > first + TRADE_SKILLS_DISPLAYED then
    local top = max(0, place - 1 - floor(TRADE_SKILLS_DISPLAYED / 2))
    TradeSkillListScrollFrameScrollBar:SetValue(top * TRADE_SKILL_HEIGHT)
  end
  TradeSkillFrame_Update()
end

-- For a click, with the job's profession in the window: crafts it, or only shows it while there are no materials.
local function work(job)
  if UnitCastingInfo("player") then
    return UIErrorsFrame:AddMessage(SPELL_FAILED_SPELL_IN_PROGRESS, 1, 0.1, 0.1)
  end
  wanted = nil
  local place = placeOf(job)
  if not place then
    if listsAll() then return notLearned(job) end
    listAll()
    wanted, wantedAt = job, GetTime()     -- the window selects its first recipe once the new list is there
    place = placeOf(job)
    if not place then return end
  end
  local _, _, possible = GetTradeSkillInfo(place)
  local crafts = min(ceil(job.crafts * job.makes / madeAt(place)), max(0, possible or 0))
  selectPlace(place, crafts)
  if crafts > 0 then DoTradeSkill(place, crafts) end
end

local function findWanted()
  if not wanted then return end
  if GetTime() - wantedAt > WAIT then
    wanted = nil
    return
  end
  if openSkill() ~= wanted.skill then return end
  local job, place = wanted, placeOf(wanted)
  if place then
    wanted = nil
    selectPlace(place, job.possible)
  elseif listsAll() then
    wanted = nil
    notLearned(job)
  else
    listAll()               -- its event leads here again
  end
end

-- ---------------------------------------------------------- one recipe --

-- The list cannot change in combat.
local function inCombat()
  if not InCombatLockdown() then return false end
  UIErrorsFrame:AddMessage(ERR_NOT_IN_COMBAT, 1, 0.1, 0.1)
  return true
end

-- base: what describe() returns, or a job.
local function openView(base, crafts, uses)
  if inCombat() then return end
  view = { base = base, crafts = max(1, crafts), uses = uses, back = view }
  moved, nameTries = true, 0
  searchBox:ClearFocus()
  amountBox:ClearFocus()
  paint()
end

local function closeView()
  if not view or inCombat() then return end
  view, moved = view.back, true
  amountBox:ClearFocus()
  paint()
end

-- A row of the view. take = how many of the missing ones lie in the banks, buy = how many are still missing then,
-- holders = the other characters who have some.
local function material(reagent, crafts)
  local id, need = reagent[1], reagent[2] * crafts
  local bags = GetItemCount(id) or 0
  local stored, where = BE.Bank.Stored(id)
  local lack = max(0, need - bags)
  local take = min(lack, stored)
  local holders = lack > take and select(2, BE.Chars.Elsewhere(id)) or {}
  return { mat = true, id = id, name = BE.ItemName(id), need = need, bags = bags, where = where, take = take,
    buy = lack - take, holders = holders }
end

local function viewRows(skill)
  local job = viewJob(view.base, view.crafts, skill)
  job.uses = view.uses
  local rows, cost, lacking, loading = { job, false }, 0, false, false
  for _, reagent in ipairs(job.reagents) do
    local mat = material(reagent, job.crafts)
    rows[#rows + 1] = mat
    if not mat.name then loading = true end
    if mat.take + mat.buy > 0 then lacking = true end
    if mat.buy > 0 then
      local more = BE.Summary.CostOf(mat.id, mat.name, mat.buy)
      cost = more and cost and cost + more or nil      -- nil: one of them has no price, or there are too few
    end
  end
  rows[2] = { header = "Materials", note = not lacking and "All of them are in your bags"
    or cost and cost > 0 and "Click one to get it, about " .. BE.Summary.Coins(cost) or "Click one to get it" }
  if loading and nameTries < NAME_TRIES then
    nameTries = nameTries + 1
    BE.After("craft.names", 1, paint)
  end
  return rows
end

local function setAmount(crafts)
  if not view then return end
  view.crafts = max(1, min(999, crafts))
  paint()
end

local function onQuestButton()
  local shown = nextJob()
  if not shown then return paint() end
  if shown.possible == 0 then return openView(shown, shown.crafts, shown.uses) end
  local job = renew(shown)
  -- never something else than the button said
  if job and job.crafts == shown.crafts and job.possible == shown.possible then work(job) else paint() end
end

-- ------------------------------------------------------------ wishlist --

-- For QuestSummary.lua.
function C.Wishes() return wishlist or {} end

local function wishIndex(base)
  for i, wish in ipairs(wishlist) do
    if wish.recipe and base.recipe then
      if wish.recipe == base.recipe then return i end
    elseif wish.id and wish.id == base.id then
      return i
    end
  end
end

local function changed()
  BE.Summary.Refresh()      -- its lists count the wishlist, too
  paint()
end

-- Puts a recipe on the list. Once more: only the number changes.
local function addWish(base, count)
  local at = wishIndex(base) or #wishlist + 1
  wishlist[at] = {
    recipe = base.recipe or wishlist[at] and wishlist[at].recipe, id = base.id, name = base.name, skill = base.skill,
    icon = base.icon, makes = base.makes, reagents = base.reagents, count = count,
  }
  changed()
end

-- The recipe that is selected in the window, and the number beside "Create".
local function selected()
  local skill, place = openSkill(), GetTradeSkillSelectionIndex()
  if not skill or not place or place == 0 then return nil end
  local base, loaded = describe(place, skill)
  if not base then return nil end
  if not loaded then
    BE.Print("The game is still loading this recipe. Try again in a moment.")
    return nil
  end
  return base, TradeSkillInputBox:IsShown() and max(1, TradeSkillInputBox:GetNumber()) or 1
end

local function onAdd()
  local base, count = selected()
  if not base then return end
  searchBox:SetText("")     -- back to the wishlist
  addWish(base, count)
end

local function onMaterials()
  local base, count = selected()
  if base then openView(base, count) end
end

local function onWishButton()
  if not view then return end
  local at = wishIndex(view.base)
  if at and wishlist[at].count == view.crafts then
    tremove(wishlist, at)
    changed()
  else
    addWish(view.base, view.crafts)
  end
end

-- ---------------------------------------------------------------- rows --

local function showMaterial(mat)
  local each, price = BE.Vendor.Price(mat.id), BE.Summary.PriceOf(mat.name)
  GameTooltip:SetHyperlink("item:" .. mat.id)
  GameTooltip:AddLine(" ")
  GameTooltip:AddLine(format("%d needed, %d in your bags%s.", mat.need, mat.bags,
    mat.where ~= "" and ", " .. mat.where or ""), 1, 1, 1, true)
  if #mat.holders > 0 then
    GameTooltip:AddLine("On your other characters:", 1, 0.82, 0)
    BE.Chars.AddHolders(GameTooltip, mat.holders)
  end
  if mat.buy > 0 and BE.Vendor.Sells(mat.id) then
    GameTooltip:AddLine(each and format("Sold by vendors, %s each.", BE.Summary.Coins(each)) or "Sold by trade vendors.",
      0.4, 0.65, 1)
  end
  if mat.buy > 0 and price and price[1] > 0 then
    local cost = BE.Summary.CostOf(mat.id, mat.name, mat.buy)
    GameTooltip:AddLine(format("Auction house: %s each, ", BE.Summary.Coins(price[1]))
      .. (cost and format("%s for the %d you miss.", BE.Summary.Coins(cost), mat.buy)
        or format("too few for the %d you miss.", mat.buy)), 1, 1, 1, true)
  end
  if not BE.Bank.Seen() then
    GameTooltip:AddLine("Open your bank once, then the Extended Bank and the Warband Bank count, too.",
      0.7, 0.7, 0.7, true)
  end
  UI.Hint(BE.Summary.ActText(mat))
  if recipeFor(mat.id, mat.name) then UI.Hint("Right click: how to craft it") end
  GameTooltip:Show()
end

local function showTip(row)
  local job = row.item
  if not job or job.header then return end
  row.priced = job.mat and job.buy > 0
  GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
  if job.mat then return showMaterial(job) end
  if job.id then
    GameTooltip:SetHyperlink("item:" .. job.id)
  else
    GameTooltip:SetHyperlink("enchant:" .. job.recipe)
  end
  GameTooltip:AddLine(" ")
  if not job.viewed then
    GameTooltip:AddLine(format("%s, materials for %d:", job.skill, job.crafts * job.makes), 1, 0.82, 0)
    for _, reagent in ipairs(job.reagents) do
      local have, need = GetItemCount(reagent[1]) or 0, reagent[2] * job.crafts
      local enough = have >= need
      GameTooltip:AddDoubleLine(BE.ItemName(reagent[1]) or "...", format("%d / %d", have, need), 1, 1, 1,
        enough and 0.25 or 1, enough and 1 or 0.38, enough and 0.25 or 0.38)
      if not enough then
        local stored, where = BE.Bank.Stored(reagent[1])
        if stored > 0 then GameTooltip:AddLine("   " .. where, 0.5, 0.84, 0.63) end
        local far, holders = BE.Chars.Elsewhere(reagent[1])
        if far > 0 then GameTooltip:AddLine("   " .. BE.Chars.Where(holders), 0.78, 0.63, 1) end
      end
    end
  end
  if job.uses then UI.UseLines(job) end
  local far, holders = BE.Chars.Elsewhere(job.id)
  if far > 0 then
    GameTooltip:AddLine("Finished ones on your other characters:", 1, 0.82, 0)
    BE.Chars.AddHolders(GameTooltip, holders)
  end
  if job.missing then GameTooltip:AddLine("You have not learned this.", 1, 0.38, 0.38) end
  local action = actionOf(job)
  if action == "view" then
    UI.Hint("Click: what it needs, and where to get it")
  elseif action == "open" then
    UI.Hint(format("Click: open %s", job.skill))
  elseif action == "craft" then
    UI.Hint(format("Click: craft %d", job.possible * job.makes))
  elseif action == "show" then
    UI.Hint("Click: show the recipe")
  end
  if action ~= "view" and not job.viewed then
    UI.Hint("Right click: what it needs, and where to get it")
  end
  GameTooltip:Show()
end

-- Runs after the click of the secure button, which has opened the profession if it is another one.
local function onRow(row, mouse)
  local job = row.item
  if not job or job.header then return end
  if mouse == "RightButton" then
    if job.viewed then return end
    if not job.mat then return openView(job, job.crafts, job.uses) end
    local base = recipeFor(job.id, job.name)
    if base then openView(base, ceil((job.buy > 0 and job.buy or job.need) / base.makes)) end
    return
  end
  if job.id and IsModifiedClick("CHATLINK") then
    local _, link = GetItemInfo(job.id)
    if link then ChatEdit_InsertLink(link) end
    return
  end
  PlaySound("igMainMenuOptionCheckBoxOn")
  if job.mat then return BE.Summary.Act(job) end
  local action = actionOf(job)
  if action == "view" then return openView(job, job.crafts, job.uses) end
  if action == "none" then return notLearned(job) end
  if job.here and openSkill() == job.skill then
    job = renew(job)
    if job then work(job) else paint() end
  else
    wanted, wantedAt = job, GetTime()
  end
end

local function createRow(row)
  UI.ItemRow(row)
  row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  row:SetScript("PostClick", onRow)
  row:SetScript("OnEnter", showTip)
  row:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

local function updateMaterial(row, mat)
  local summary = BE.Summary
  local price, note = "|cff40ff40ready|r", ""
  if mat.take > 0 then
    price = format("|cff80d6a0take %d|r", mat.take)
    note = mat.where .. (mat.buy > 0 and format(", buy %d", mat.buy) or "")
  elseif mat.buy > 0 then
    note = "buy " .. mat.buy
    if BE.Vendor.Sells(mat.id) then
      local each = BE.Vendor.Price(mat.id)
      price = (each and summary.Coins(each * mat.buy) .. "  " or "") .. "|cff60a0ffvendor|r"
    else
      price = summary.OfferText(mat.name, summary.TooFew(mat.name, mat.buy))
      if recipeFor(mat.id, mat.name) then note = note .. ", or craft it" end
    end
  end
  if #mat.holders > 0 then note = note .. "; " .. BE.Chars.Where(mat.holders) end
  row.icon:SetTexture(GetItemIcon(mat.id) or UNKNOWN)
  row.name:SetText(mat.name or "|cff909090loading ...|r")
  row.note:SetText(note)
  row.count:SetText(format("|cff%s%d|r / %d", mat.bags >= mat.need and "40ff40" or "ff6060", mat.bags, mat.need))
  row.price:SetText(price)
end

local function updateRow(row, job)
  local spell = not job.header and not job.mat and actionOf(job) == "open" and job.spell or nil
  row:SetAttribute("type1", spell and "spell" or nil)
  row:SetAttribute("spell", spell)
  if UI.FillItemRow(row, job) then return end
  if job.mat then return updateMaterial(row, job) end
  row.icon:SetTexture(job.icon or job.id and GetItemIcon(job.id) or UNKNOWN)
  row.name:SetText(job.missing and "|cff909090" .. job.name .. "|r" or job.name)
  row.note:SetText(job.step and job.skill .. ", for " .. concat(job.uses, ", ") or job.skill)
  row.count:SetText(job.crafts * job.makes .. "x")
  if job.missing then
    row.price:SetText("|cff909090not learned|r")
  elseif job.possible >= job.crafts then
    row.price:SetText("|cff40ff40ready|r")
  elseif job.possible > 0 then
    row.price:SetText(format("|cffffd100only %d|r", job.possible * job.makes))
  else
    row.price:SetText(job.stored and "|cff80d6a0in your bank|r" or job.parts and "|cffffd100parts first|r"
      or "|cffff6060no materials|r")
  end
end

-- -------------------------------------------------------------- window --

local function paintButton()
  local job = cfg.list and nextJob()
  UI.Show(questButton, job)
  if not job then return end
  if job.possible > 0 then
    questButton:SetLabel(format("Craft for quests: %dx %s", job.possible * job.makes, job.name))
  else
    questButton:SetLabel((job.stored and "Materials in your bank: " or job.parts and "Craft its parts first: "
      or "No materials: ") .. job.name)
  end
  questButton:SetSelected(job.possible > 0)
  questButton.tipHint = job.possible > 0 and "Click: craft it" or "Click: show what is missing"
end

local function paintFooter()
  UI.Show(listFooter, not view)
  UI.Show(viewFooter, view)
  if not view then return end
  if not amountBox:HasFocus() then
    amountBox.last = tostring(view.crafts)     -- not a change by the player
    amountBox:SetText(amountBox.last)
  end
  local at = wishIndex(view.base)
  wishButton:SetLabel(not at and "Add to wishlist"
    or wishlist[at].count == view.crafts and "Remove from wishlist" or format("Wishlist: make it %d", view.crafts))
  wishButton.tipHint = not at and "Click: put it on the list" or wishlist[at].count == view.crafts and "Click: take it off"
    or "Click: change the number"
end

local function listRows(skill)
  local help = "Click: craft, right click: materials"
  local rows = { { header = "For your quests", note = bought > 0 and BE.Count(bought, "item is", "items are")
    .. " cheaper to buy, see Quest Summary" or #quests > 0 and help or "Nothing left to craft" } }
  for _, job in ipairs(quests) do rows[#rows + 1] = job end
  rows[#rows + 1] = { header = "Wishlist",
    note = #wishlist > 0 and help or "Search a recipe, or add the selected one" }
  if #wishlist == 0 then return rows end
  local jobs, ready = jobsFor(skill, "only")
  for _, job in ipairs(jobs) do
    if job.step then rows[#rows + 1] = job end
  end
  for _, wish in ipairs(wishlist) do
    local job = wishJob(wish, skill)
    job.parts = hasParts(job, ready)
    rows[#rows + 1] = job
  end
  return rows
end

function paint()
  if not open or not panel then return end
  local rows = {}
  if cfg.list then
    local skill = openSkill()
    local jobs, _, loading, readyMade = jobsFor(skill)
    quests, bought = jobs, readyMade
    if loading and not view and nameTries < NAME_TRIES then
      nameTries = nameTries + 1
      BE.After("craft.names", 1, paint)
    end
    rows = view and viewRows(skill) or #terms > 0 and resultRows(skill) or listRows(skill)
  end
  paintButton()
  dock:SetSelected(cfg.list)
  if InCombatLockdown() then return end     -- once more when it is over
  UI.Show(panel, cfg.list)
  TradeSkillFrame:SetClampRectInsets(0, cfg.list and TABS + 8 + WIDTH or TABS, 0, 0)
  list:SetData(rows, not moved)
  moved = false
  paintFooter()
  list:RefreshTip(showTip)
end

local function refreshSoon()
  if open then BE.Once("craft.paint", 0.2, paint) end
end

local function onSearch(text)
  terms = BE.ParseSearch(text)
  view, moved = nil, true
  BE.Once("craft.search", 0.2, paint)
end

-- Notes the recipes of the profession in the window.
local function readRecipes()
  local skill, total = openSkill(), GetNumTradeSkills()
  if not skill or total == 0 or (skill == readSkill and total == readTotal) then return end
  if skill ~= readSkill then readTries = 0 end
  readSkill, readTotal = skill, total
  local at, all, gaps = 0, listsAll(), false
  BE.Work("craft.read", function()
    at = at + 1
    if not open or GetNumTradeSkills() ~= total then return true end
    if at > total then
      if gaps and readTries < READ_TRIES then
        readTries = readTries + 1
        BE.After("craft.reread", 1, function()
          readTotal = nil
          if open then readRecipes() end
        end)
      elseif all and not gaps and openSkill() == skill then
        whole[skill] = true
      end
      refreshSoon()
      return true
    end
    local base, loaded = describe(at, skill)
    if base and base.id then learned[base.id] = true end
    if base and loaded then
      base.text = lower(format("%s %s %s", base.name, base.id and GetItemInfo(base.id) or "", skill))
      seen[base.recipe] = base
      -- of those that make one, ten or a hundred the one for the fewest
      if base.id and not (made[base.id] and made[base.id].makes < base.makes) then made[base.id] = base end
    elseif base then
      gaps = true
    end
    return false
  end)
end

local function onOpen()
  if open then return end
  open = true
  Q.Open()                  -- quests below a collapsed header count, too
  BE.On("BAG_UPDATE", refreshSoon)
  BE.On("QUEST_LOG_UPDATE", refreshSoon)
  if BE.Summary.UsesBoard() then BE.Board.Refresh(60) end
  questButton:SetFrameLevel(TradeSkillFrame:GetFrameLevel() + 8)
  nameTries = 0
  paint()
end

local function onClose()
  if not open then return end
  open, readSkill = false, nil
  BE.Off("BAG_UPDATE", refreshSoon)
  BE.Off("QUEST_LOG_UPDATE", refreshSoon)
  BE.Cancel("craft.paint")
  BE.Cancel("craft.search")
  BE.Cancel("craft.names")
  BE.Cancel("craft.reread")
  BE.StopWork("craft.read")
  Q.Close()
end

local function footer()
  local frame = CreateFrame("Frame", nil, panel)
  frame:SetPoint("BOTTOMLEFT", UI.PAD, UI.FOOT)
  frame:SetSize(WIDTH - 2 * UI.PAD, 22)
  return frame
end

local function buildFooters()
  listFooter = footer()
  local half = (WIDTH - 2 * UI.PAD - UI.GAP) / 2
  local add = UI.Button(listFooter, "Add selected recipe", half, onAdd)
  add:SetPoint("LEFT")
  UI.Tip(add, "Add selected recipe", "Puts the recipe you have selected on your wishlist, with the number beside \"Create\". "
    .. "A click there crafts that many. Add it again to change the number. Every character has a list of its own.",
    "Click: add it")
  local needs = UI.Button(listFooter, "Show its materials", half, onMaterials)
  needs:SetPoint("RIGHT")
  UI.Tip(needs, "Show its materials", "What the recipe you have selected needs, for the number beside \"Create\": what you have, "
    .. "what is in your bank, and what you have to buy.", "Click: show them")

  viewFooter = footer()
  local back = UI.Button(viewFooter, "Back", 44, closeView)
  back:SetPoint("LEFT")
  UI.Tip(back, "Back", "Your quests and your wishlist again.", "Click: back to the list")
  local function step(sign)
    amountBox:ClearFocus()
    if view then setAmount(view.crafts + sign * (IsShiftKeyDown() and 10 or 1)) end
  end
  local less = UI.Button(viewFooter, "-", 20, function() step(-1) end)
  less:SetPoint("LEFT", back, "RIGHT", UI.GAP, 0)
  amountBox = UI.EditBox(viewFooter, 38, "", function(text) setAmount(tonumber(text) or 1) end)
  amountBox:SetNumeric(true)
  amountBox:SetMaxLetters(3)
  amountBox:SetJustifyH("CENTER")
  amountBox:SetTextInsets(2, 2, 0, 0)
  amountBox:SetScript("OnEscapePressed", amountBox.ClearFocus)
  amountBox:SetScript("OnEditFocusLost", refreshSoon)     -- what was typed becomes the number that counts
  amountBox:SetPoint("LEFT", less, "RIGHT", 2, 0)
  local more = UI.Button(viewFooter, "+", 20, function() step(1) end)
  more:SetPoint("LEFT", amountBox, "RIGHT", 2, 0)
  UI.Tip(less, "How often to craft it", "The materials above are for that many.", "Click: one less, with Shift 10")
  UI.Tip(more, "How often to craft it", "The materials above are for that many.", "Click: one more, with Shift 10")
  UI.Tip(amountBox, "How often to craft it", "The materials above are for that many.")
  wishButton = UI.Button(viewFooter, "", 118, onWishButton)
  wishButton:SetPoint("RIGHT")
  UI.Tip(wishButton, "Wishlist", "What is on your wishlist counts in the Quest Summary: \"Pull from bank\" takes its "
    .. "materials out, and they are on the lists beside merchants and the auction house. It stays on the wishlist until "
    .. "you take it off here.")
  viewFooter:Hide()
end

-- The list belongs to the server's tabs: they are secure buttons as well, and the server's UI leaves the frame they
-- are in alone in combat.
local function build()
  local tabs = TradeSkillFrameProfessionTabs
  panel = CreateFrame("Frame", "BetterEbonCraftList", tabs or TradeSkillFrame)
  panel:SetSize(WIDTH, TradeSkillFrame:GetHeight())
  panel:SetPoint("TOPLEFT", TradeSkillFrame, "TOPRIGHT", TABS + 8, 0)
  panel:EnableMouse(true)
  UI.Skin(panel)
  UI.Head(panel, "Craft list", function() C.SetEnabled(false) end, "Turns the list off, and the button \"Craft for "
    .. "quests\" with it. Our icon beside the cross of the profession window brings both back.")
  dock = UI.Dock(TradeSkillFrame, "Craft list", "What your quests still want crafted, your wishlist, and a search for "
    .. "any recipe with its materials.", "Click: turn the list on or off", function() C.SetEnabled(not cfg.list) end)
  UI.Version(panel)

  searchBox = UI.EditBox(panel, WIDTH - 2 * UI.PAD, "Search a recipe of any profession", onSearch)
  searchBox:SetPoint("TOPLEFT", UI.PAD, -UI.TOP)
  list = UI.List(panel, 34, createRow, updateRow, "SecureActionButtonTemplate")
  list:SetPoint("TOPLEFT", UI.PAD, -UI.TOP - UI.LINE)
  list:SetPoint("BOTTOMRIGHT", -UI.PAD, UI.FOOT + UI.LINE)
  buildFooters()

  questButton = UI.GameButton(TradeSkillFrame, " ", 316, onQuestButton)
  questButton:SetPoint("BOTTOMRIGHT", -16, 48)
  local text = questButton:GetFontString()  -- a longer name is cut off
  text:SetWidth(296)
  text:SetHeight(12)
  UI.Tip(questButton, "Craft for quests", "Crafts what the button says: as many as your quests still need, or as your "
    .. "materials are enough for. Then it names the next one. What is in your banks is not crafted again. Without "
    .. "materials it shows what is missing, and where to get it.")

  TradeSkillFrame:HookScript("OnShow", function() BE.Safe(onOpen) end)
  TradeSkillFrame:HookScript("OnHide", function() BE.Safe(onClose) end)
end

-- The window was opened, or what it lists has changed.
local function onList()
  if not TradeSkillFrame or not TradeSkillFrame:IsVisible() then return end
  if not panel then
    if InCombatLockdown() then return end   -- once more when it is over
    build()
  end
  onOpen()
  readRecipes()
  findWanted()
  refreshSoon()
end

local function onListSoon() BE.Once("craft.list", 0.05, onList) end

function C.IsEnabled() return cfg.list end

function C.SetEnabled(value)
  cfg.list = value
  paint()
end

function C.Toggle()
  C.SetEnabled(not cfg.list)
  BE.PrintState("The craft list", cfg.list, "/be craft", not open and "It comes up beside the profession window." or nil)
end

BE.OnReady(function()
  cfg = BE.db.craft
  local character = BE.me
  if type(cfg.wish[character]) ~= "table" then cfg.wish[character] = {} end
  wishlist = cfg.wish[character]

  -- something was learned, maybe a recipe: look at it all again
  local function forget()
    professions, readSkill, whole = nil, nil, {}
    if open then onListSoon() end
  end
  BE.On("SPELLS_CHANGED", forget)
  BE.On("SKILL_LINES_CHANGED", forget)
  BE.On("TRADE_SKILL_SHOW", onListSoon)
  BE.On("TRADE_SKILL_UPDATE", onListSoon)
  BE.On("TRADE_SKILL_FILTER_UPDATE", onListSoon)
  BE.On("PLAYER_REGEN_ENABLED", function()
    if TradeSkillFrame and TradeSkillFrame:IsVisible() then BE.Once("craft.list", 0.2, onList) end
  end)
  BE.Summary.Watch(refreshSoon)
end)
