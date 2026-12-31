-- BetterEbon - Action Bars: keeps what lies on the bars as a template, to put it on the bars of another character.
--
-- A template is a list of buttons. Each has a short text that names what lies there without anything that is only true for
-- one character, like its place in the spellbook:
--   s = a spell in its highest rank, r = in exactly this rank, p = a spell of the pet, i = an item, c = a mount or a small
--   pet (by its spell), e = an equipment set (by its name), m = a macro with its name, its icon and its text.
-- The page "Export / Import" (ShareBuild.lua) has them in its code, and adds the template of a pasted one.
--
-- One click and a question replace the bars. What was there is kept for "Undo". A spell the character has not learned yet
-- waits: it goes to its button as soon as it is learned, if that is still empty. Nothing polls for it.
--
-- "Load action bars" (B.Load, an icon of the info bar, in the menu of the minimap button and in the Twink helper) brings the
-- bars up to date with the template that is on them: it fills empty buttons and puts new ranks in the place of old ones, and
-- leaves everything alone that the player has put there. Only the first time it asks whether to replace the bars.
--
-- The game lets nobody change buttons in combat, and in a vehicle the bars are not ours. The server's UI keeps the bars as
-- well (actionBarSaver.lua there): it puts what it has saved on empty buttons, so it is told to save the new ones.
--
-- Slots 121 to 132 belong to what is possessed and are left alone. The extra bar of the server's UI has no slots of the
-- game; its buttons are counted from 201 here and are filled the way the mouse does it.

local _, BE = ...
local UI = BE.UI
local B = {}
BE.Bars = B

local _G, ipairs, pairs, next, tonumber, type = _G, ipairs, pairs, next, tonumber, type
local format, gsub, sub, concat, sort = string.format, string.gsub, string.sub, table.concat, table.sort
local max, time = math.max, time

local BOOK, PET = "spell", "pet"
local ACCOUNT_MACROS, OWN_MACROS = 36, 18      -- as many as the game has room for
local LETTERS = 40                             -- of the name of a template
local EXTRA = 200
local ICONS = "Interface\\Icons\\"
local UNKNOWN = "INV_Misc_QuestionMark"
local GREEN, RED, GRAY = "|cff40ff40", "|cffff6060", "|cff909090"

-- { first slot, last slot, name }, in the order of the list
local BARS = {
  { 1, 12, "Main bar" },
  { 61, 72, "Bar above it on the left" },
  { 49, 60, "Bar above it on the right" },
  { 25, 36, "Bar at the right edge" },
  { 37, 48, "Second bar at the right edge" },
  { EXTRA + 1, EXTRA + 12, "Extra bar" },
  { 13, 24, "Main bar, page 2" },
  { 73, 84, "Main bar in the first stance or form" },
  { 85, 96, "Main bar in the second one" },
  { 97, 108, "Main bar in the third one" },
  { 109, 120, "Main bar in the fourth one" },
  { 133, 144, "Other buttons" },
}
local SLOTS, IS_SLOT = {}, {}
for _, bar in ipairs(BARS) do
  for slot = bar[1], bar[2] do
    SLOTS[#SLOTS + 1] = slot
    IS_SLOT[slot] = true
  end
end

local EMPTY = "Set up your bars, type a name above and click \"Save my bars\". The template is there on all of your characters, "
  .. "and the page \"Export / Import\" makes a code of it for somebody else."

local character, class
local chosen                -- the template that is shown
local view

-- ---------------------------------------------------------- spellbook --

-- { names = [name] = the place of its highest rank in the book, ranks = [name|rank] = the place of that rank }
local function readBook(book)
  local names, ranks, i = {}, {}, 1
  while true do
    local name, rank = GetSpellName(i, book)
    if not name then break end
    names[name] = i
    ranks[name .. "|" .. (rank or "")] = i
    i = i + 1
  end
  return { names = names, ranks = ranks }
end

local books                 -- read again for every look at the bars, see fresh()

local function fresh() books = { [BOOK] = readBook(BOOK), [PET] = readBook(PET) } end

-- ----------------------------------------------------- what lies there --

local function spellAt(place, book, id)
  local link = place > 0 and GetSpellLink(place, book)
  local spell = link and tonumber(link:match("spell:(%d+)")) or tonumber(id)
  if not spell then return nil end
  if book == PET then return "p" .. spell end
  local name = place > 0 and GetSpellName(place, BOOK)       -- 0: it is on the bar, but not in the book
  local highest = name and books[BOOK].names[name]
  return (highest and highest ~= place and "r" or "s") .. spell
end

local function macroText(name, icon, body)
  icon = (icon or ""):match("([^\\/]+)$") or UNKNOWN
  return "m" .. (name or "") .. "\t" .. icon .. "\t" .. (body or "")
end

local function extraButton(slot) return _G["DragonUI_ExtraBarButton" .. slot - EXTRA] end

local function readExtra(slot)
  local button = extraButton(slot)
  local data = button and type(button.GetSlotData) == "function" and button:GetSlotData()
  if type(data) ~= "table" then return nil end
  if data.type == "spell" and data.spellID then return "s" .. data.spellID end
  if data.type == "item" and tonumber(data.item) then return "i" .. data.item end
  if data.type == "companion" and data.spellID then return "c" .. data.spellID end
  if data.type == "macro" and data.macrotext then
    local name, icon, body
    if data.macro then name, icon, body = GetMacroInfo(data.macro) end
    if body ~= data.macrotext then name = nil end          -- the macros have moved since then
    return macroText(name or "Macro", data.texture or icon, data.macrotext)
  end
end

-- What lies on a button, as the text a template has for it; nil if it is empty or cannot be kept.
local function read(slot)
  if slot > EXTRA then return readExtra(slot) end
  local kind, id, more, spell = GetActionInfo(slot)
  if not kind or not id then return nil end
  if kind == "spell" then return spellAt(id, more == PET and PET or BOOK, spell) end
  if kind == "item" then return "i" .. id end
  if kind == "equipmentset" then return "e" .. id end
  if kind == "macro" then
    local name, icon, body = GetMacroInfo(id)
    return name and macroText(name, icon, body)
  end
  if kind == "companion" then
    spell = spell or select(3, GetCompanionInfo(more, id))
    return spell and "c" .. spell
  end
end

local function readAll()
  fresh()
  local slots = {}
  for _, slot in ipairs(SLOTS) do slots[slot] = read(slot) end
  return slots
end

-- ------------------------------------------------- what this one has of it --

local function findMacro(name, body)
  local same
  for i = 1, ACCOUNT_MACROS + OWN_MACROS do
    local other, _, text = GetMacroInfo(i)
    if other and BE.Trim(text) == BE.Trim(body) then
      if other == name then return i end
      same = same or i
    end
  end
  return same
end

local function findCompanion(spell)
  for _, kind in ipairs({ "MOUNT", "CRITTER" }) do
    for i = 1, GetNumCompanions(kind) or 0 do
      local _, _, id, icon = GetCompanionInfo(kind, i)
      if id == spell then return kind, i, icon end
    end
  end
end

-- What a text stands for: { name, icon, kind, link or body, pick = puts it on the cursor, nil if this character cannot
-- have it, why = why not, waits = it may still be learned, make = the macro has to be made first }.
local function look(text)
  local kind, rest = sub(text, 1, 1), sub(text, 2)
  local id = tonumber(rest)
  if kind == "s" or kind == "r" or kind == "p" then
    local book = kind == "p" and PET or BOOK
    local name, rank, icon = GetSpellInfo(id)
    local place = name and (kind == "r" and books[book].ranks[name .. "|" .. (rank or "")] or books[book].names[name])
    return { name = name or "Spell " .. id, icon = icon, link = "spell:" .. id, waits = kind ~= "p",
      kind = kind == "p" and "Spell of the pet" or kind == "r" and rank ~= "" and "Spell, " .. (rank or "") or "Spell",
      pick = place and function() PickupSpell(place, book) end, why = kind == "p" and "not there" or "not learned yet" }
  elseif kind == "i" then
    local have = (GetItemCount(id) or 0) > 0 or IsEquippedItem(id)
    return { name = BE.ItemName(id) or "Item " .. id, icon = GetItemIcon(id), link = "item:" .. id, kind = "Item",
      pick = have and function() PickupItem(id) end, why = "not in your bags" }
  elseif kind == "c" then
    local companion, place, icon = findCompanion(id)
    local name, _, own = GetSpellInfo(id)
    return { name = name or "Companion " .. id, icon = icon or own, link = "spell:" .. id, kind = "Mount or pet",
      pick = place and function() PickupCompanion(companion, place) end, why = "you do not have it" }
  elseif kind == "e" then
    local icon = GetEquipmentSetInfoByName(rest)
    return { name = rest, icon = icon and ICONS .. icon, kind = "Equipment set",
      pick = icon and function() PickupEquipmentSetByName(rest) end, why = "no such set" }
  end
  local name, icon, body = rest:match("^([^\t]*)\t([^\t]*)\t(.*)$")
  local place = findMacro(name, body)
  return { name = name, icon = ICONS .. icon, body = body, kind = "Macro", texture = icon, make = not place,
    pick = place and function() PickupMacro(place) end, why = "no room for its macro" }
end

local function sameThing(a, b)
  if a == b then return true end
  if not a or not b or sub(a, 1, 1) ~= "s" or sub(b, 1, 1) ~= "s" then return false end
  return GetSpellInfo(tonumber(sub(a, 2))) == GetSpellInfo(tonumber(sub(b, 2)))      -- another rank of the same spell
end

-- ------------------------------------------------------------- changing --

local function clean(slot)
  if slot > EXTRA then
    extraButton(slot):Clear()
  else
    PickupAction(slot)
    ClearCursor()
  end
end

local function iconNumber(icon, body)
  -- the game shows the icon of the spell itself for a macro that asks for it, but only on top of the question mark
  local want = (body:lower():find("#show", 1, true) and UNKNOWN or icon):lower()
  for i = 1, GetNumMacroIcons() do
    local path = GetMacroIconInfo(i)
    if path and path:lower():match("([^\\/]+)$") == want then return i end
  end
  return 1
end

local function roomForMacros()
  local account, own = GetNumMacros()
  return max(0, OWN_MACROS - own), max(0, ACCOUNT_MACROS - account)
end

local function makeMacro(part)
  local own, account = roomForMacros()
  if own + account == 0 then return end
  CreateMacro(part.name, iconNumber(part.texture, part.body), part.body, own > 0 and 1 or nil)
  local place = findMacro(part.name, part.body)
  part.pick = place and function() PickupMacro(place) end
end

-- Puts what the cursor gets on an empty button. Returns whether there was something.
local function put(slot, part)
  ClearCursor()
  part.pick()
  if not GetCursorInfo() then return false end
  if slot > EXTRA then
    local button = extraButton(slot)
    button:GetScript("OnReceiveDrag")(button)
  else
    PlaceAction(slot)
  end
  ClearCursor()
  return true
end

-- Why the bars cannot be changed now, or nil. reading: they shall only be read.
local function locked(reading)
  if not reading and InCombatLockdown() then return "Not in combat: the game does not let anybody change the bars then." end
  if UnitHasVehicleUI("player") or UnitInVehicle("player") or (IsPossessBarVisible and IsPossessBarVisible()) then
    return "Not in a vehicle: the bars are not yours there."
  end
end

-- Each specialization has bars of its own, so what belongs to them is kept for each.
-- { open = [slot] = what waits for its spell, from = the name of its template, before = { slots, open, from } for "Undo" }
local function mine(create)
  local key = character .. " - " .. (BE.Talents.Spec() or 0)
  local own = BE.db.bars.mine[key]
  if not own and create then
    own = {}
    BE.db.bars.mine[key] = own
  end
  return own
end

-- The server's UI fills empty buttons with what it has saved; after that these are the bars as they are now.
local function tellServer()
  local saver = ProjectEbonhold.ActionBarSaver
  if type(saver) == "table" and type(saver.SaveProfile) == "function" then BE.Safe(saver.SaveProfile, saver, "AutoSave") end
end

-- Makes the bars look like slots. Returns how many buttons have changed, what waits for its spell, and what is missing for
-- another reason.
local function apply(slots)
  local changed, open, missing, extra = 0, {}, {}, false
  for slot in pairs(slots) do extra = extra or slot > EXTRA end
  fresh()
  for _, slot in ipairs(SLOTS) do
    local want, now = slots[slot], read(slot)
    -- the extra bar is left alone by a template that has nothing for it, or if this character does not use it
    if slot > EXTRA and not (extra and extraButton(slot)) then
      if want then missing[#missing + 1] = look(want) end
    elseif not sameThing(want, now) then
      if now or (slot <= EXTRA and HasAction(slot)) then clean(slot) end
      local part, done = want and look(want), false
      if part then
        if part.make then makeMacro(part) end
        done = part.pick and put(slot, part)
        if not done and part.waits then
          open[slot] = want
        elseif not done then
          missing[#missing + 1] = part
        end
      end
      if done or now then changed = changed + 1 end
    end
  end
  if MacroFrame and MacroFrame:IsShown() and MacroFrame_Update then MacroFrame_Update() end
  BE.After("bars.server", 1, tellServer)
  return changed, open, missing
end

local function count(t)
  local n = 0
  for _ in pairs(t) do n = n + 1 end
  return n
end

local function buttons(n) return BE.Count(n, "button") end

local function namesOf(parts, most)
  local names, seen = {}, {}
  for _, part in ipairs(parts) do
    if not seen[part.name] then
      seen[part.name] = true
      names[#names + 1] = part.name
    end
  end
  local more = #names - most
  if more > 0 then return concat(names, ", ", 1, most) .. format(" and %d more", more) end
  return concat(names, ", ")
end

local function putOn(template)
  local why = B.WhyNot()
  if why then return BE.Print(why) end
  local own = mine(true)
  own.before = { slots = readAll(), open = own.open, from = own.from }
  local changed, open, missing = apply(template.slots)
  own.open, own.from = next(open) and open or nil, template.name
  BE.Print(format("The template \"%s\" is on your bars, %s changed. \"Undo\" on /be bars takes it back.", template.name,
    buttons(changed)))
  if own.open then
    BE.Print(format("%s wait for a spell you have not learned yet. It comes by itself once you have.", buttons(count(open))))
  end
  if #missing > 0 then BE.Print("Left empty, because you do not have it: " .. namesOf(missing, 8) .. ".") end
  B.Refresh()
end

local function undo()
  local own, why = mine(), B.WhyNot()
  if why then return BE.Print(why) end
  if not (own and own.before) then return end
  local before = own.before
  own.before = { slots = readAll(), open = own.open, from = own.from }
  apply(before.slots)
  own.open, own.from = before.open, before.from
  BE.Print("Your bars are as they were before. \"Undo\" again brings the others back.")
  B.Refresh()
end

-- A spell was learned, or something has ended that was in the way.
local function fillOpen()
  local own = BE.Talents.IsSure() and mine()      -- while the specialization changes, these may be the bars of another one
  if not (own and own.open) or locked() then return end
  if GetCursorInfo() then return BE.After("bars.open", 3, fillOpen) end         -- the player is moving something
  fresh()
  local done = {}
  for slot, text in pairs(own.open) do
    local part = look(text)
    if slot > EXTRA and not extraButton(slot) then
      own.open[slot] = nil
    elseif part.pick then
      -- something else is there by now: that stays
      if not (read(slot) or (slot <= EXTRA and HasAction(slot))) and put(slot, part) then done[#done + 1] = part end
      own.open[slot] = nil
    end
  end
  if not next(own.open) then own.open = nil end
  if #done > 0 then
    BE.Print("On your bars now: " .. namesOf(done, 8) .. ".")
    B.Refresh()
  end
end

local function onSpells()
  local own = mine()
  if own and own.open then BE.Once("bars.open", 1, fillOpen) end
end

-- The server has said which specialization is active: what had to wait for that.
function B.Settled()
  onSpells()
  B.Refresh()
end

-- What a template can still do on these bars without taking anything away: { slot, part } for each empty button and each
-- lower rank of the same spell; and what waits until it is learned.
local function gapsOf(template)
  local ready, waits = {}, {}
  fresh()
  for _, slot in ipairs(SLOTS) do
    local want = template.slots[slot]
    if want and (slot <= EXTRA or extraButton(slot)) then
      local now = read(slot)
      local empty = not now and (slot > EXTRA or not HasAction(slot))
      local old = now and sub(want, 1, 1) == "s" and sub(now, 1, 1) == "r"
        and GetSpellInfo(tonumber(sub(want, 2))) == GetSpellInfo(tonumber(sub(now, 2)))
      local part = (empty or old) and look(want)
      if part and part.pick then
        ready[#ready + 1] = { slot = slot, part = part }
      elseif part and empty and part.waits then
        waits[#waits + 1] = part
      end
    end
  end
  return ready, waits
end

-- ------------------------------------------------------------ templates --

local function find(name)
  for i, template in ipairs(BE.db.bars.list) do
    if template.name == name then return template, i end
  end
end

-- "Name", or "Name 2" if there is one already.
local function freeName(name)
  local new, number = name, 1
  while find(new) do
    number = number + 1
    new = name .. " " .. number
  end
  return new
end

local function add(template)
  local _, place = find(template.name)
  local list = BE.db.bars.list
  list[place or #list + 1] = template
  chosen = template.name
  B.Refresh()
end

-- Saves the bars as they are now; asks before if there is a template with this name.
local function save(name, sure)
  local why = locked(true)
  if why then return BE.Print(why) end
  if find(name) and not sure then return StaticPopup_Show("BETTEREBON_BARS_REPLACE", name, nil, name) end
  local slots = readAll()
  if not next(slots) then return BE.Print("There is nothing on your bars to save.") end
  if BE.Talents.IsSure() then
    local own = mine(true)
    if not own.open then own.from = name end         -- it is on them already
  end
  add({ name = name, class = class, from = UnitName("player"), at = time(), slots = slots })
  BE.Print(format("The template \"%s\" is saved: %s.", name, buttons(count(slots))))
end

-- ------------------------------------------------------------- questions --

-- What a click would do with this template now: { all, ready, open, missing, make, scripts = numbers, macros = the parts it
-- has to make a macro for }.
local function preview(template)
  local result, new = { all = 0, ready = 0, open = 0, missing = 0, make = 0, scripts = 0, macros = {} }, {}
  local own, account = roomForMacros()
  fresh()
  for slot, text in pairs(template.slots) do
    local part = look(text)
    result.all = result.all + 1
    if part.make and not new[text] then
      new[text] = true
      result.make = result.make + 1
      result.macros[result.make] = part
      local body = "\n" .. part.body:lower()
      if body:find("\n%s*/run") or body:find("\n%s*/script") then result.scripts = result.scripts + 1 end
    end
    if slot > EXTRA and not extraButton(slot) then
      result.missing = result.missing + 1
    elseif part.pick or (part.make and result.make <= own + account) then
      result.ready = result.ready + 1
    elseif part.waits then
      result.open = result.open + 1
    else
      result.missing = result.missing + 1
    end
  end
  return result
end

local function ask(template)
  local why = B.WhyNot()
  if why then return BE.Print(why) end
  local now = preview(template)
  local lines = { format("%d of its %s can be filled now. It replaces everything on the bars of this specialization, "
    .. "\"Undo\" brings that back.", now.ready, buttons(now.all)) }
  if now.open > 0 then
    lines[#lines + 1] = format("%s wait until you have learned the spell.", buttons(now.open))
  end
  if now.make > 0 then
    lines[#lines + 1] = format("It makes %s you do not have yet: %s.", BE.Count(now.make, "macro"), namesOf(now.macros, 8))
    if template.pasted then
      lines[#lines + 1] = format("%sSomebody else may have written %s: read the text in the list before you use it.%s|r", RED,
        now.make == 1 and "that macro" or "those macros", now.scripts > 0 and " There is a script in it (/run)." or "")
    end
  end
  StaticPopup_Show("BETTEREBON_BARS_PUT", template.name, concat(lines, "\n\n"), template.name)
end

-- The template of this character: the one that is on its bars already, else the one that is shown or the first for its class.
-- The second value says whether it is on them.
local function current()
  local own = mine()
  local template = own and own.from and find(own.from)
  if template then return template, true end
  template = find(chosen)
  if template and template.class == class then return template, false end
  for _, other in ipairs(BE.db.bars.list) do
    if other.class == class then return other, false end
  end
end

local function partsOf(gaps)
  local parts = {}
  for i, gap in ipairs(gaps) do parts[i] = gap.part end
  return parts
end

B.LOAD_TEXT = "Brings your bars up to date with your template: fills the buttons that are still empty and puts new ranks in the "
  .. "place of old ones. What you have put there yourself stays. The first time it asks whether to replace your bars. The page "
  .. "\"Action Bars\" has the templates. /be load does it, too."

function B.Load()
  local why = B.WhyNot()
  if why then return BE.Print(why) end
  local template, used = current()
  if not template then
    BE.Print("There is no template for your class yet. Save the bars of another character here, or import a code.")
    return BE.OpenPage("bars")
  end
  if not used then return ask(template) end
  local own, done = mine(true), {}
  for _, gap in ipairs((gapsOf(template))) do
    if put(gap.slot, gap.part) then
      done[#done + 1] = gap.part
      if own.open then own.open[gap.slot] = nil end
    end
  end
  if own.open and not next(own.open) then own.open = nil end
  if #done == 0 then
    BE.Print(format("Your bars have all of \"%s\" that you can use now.", template.name))
  else
    BE.After("bars.server", 1, tellServer)
    BE.Print("On your bars now: " .. namesOf(done, 8) .. ".")
  end
  B.Refresh()
end

-- Why the bars cannot be loaded now, or nil.
function B.WhyNot()
  return locked() or not BE.Talents.IsSure() and "The server has not said yet which specialization is active. Try again in a "
    .. "moment." or nil
end

-- How far the bars are, for Twink.lua and QuickButtons.lua.
function B.Look()
  local why = B.WhyNot()
  if why then return { text = "Not right now", more = why } end
  local template, used = current()
  if not template then
    return { text = "No template yet", more = "There is no template for your class yet. Save the bars of another character as "
      .. "one, or import a code.", label = "Open page", hint = "open the page for it", run = function() BE.OpenPage("bars") end }
  end
  if not used then
    return { text = "\"" .. template.name .. "\"", more = format("The template \"%s\" is not on your bars yet. What you have not "
      .. "learned by now follows as you level.", template.name), label = "Load", now = true, hint = "see what it does, it asks "
      .. "before", run = B.Load }
  end
  local ready, waits = gapsOf(template)
  if #ready > 0 then
    return { text = buttons(#ready) .. " to fill", more = format("From \"%s\": %s. What you "
      .. "have put on your bars yourself stays.", template.name, namesOf(partsOf(ready), 12)), label = "Load " .. #ready,
      now = true, hint = "put them on your bars", run = B.Load }
  elseif #waits > 0 then
    return { text = #waits .. " wait for their spell", more = format("From \"%s\", as soon as you have learned them: %s.",
      template.name, namesOf(waits, 12)) }
  end
  return { text = "All of it is there", more = format("Your bars have all of \"%s\" that you can use.", template.name),
    done = true }
end

BE.Twink.Add({ key = "bars", name = "Action bars", icon = ICONS .. "INV_Misc_Book_09", page = "bars", calm = true,
  about = "Your bars, by a template of another character. New spells go to their buttons by themselves; \"Load\" also fills what "
    .. "is still empty and puts new ranks in the place of old ones.", look = function() return B.Look() end,
  events = { "SPELLS_CHANGED", "ACTIONBAR_SLOT_CHANGED", "UNIT_EXITED_VEHICLE" } })

StaticPopupDialogs["BETTEREBON_BARS_PUT"] = {
  text = "Put the template \"%s\" on your bars?\n\n%s",
  button1 = YES, button2 = NO,
  OnAccept = function(_, name)
    local template = find(name)
    if template then putOn(template) end
  end,
  timeout = 0, whileDead = 1, hideOnEscape = 1, showAlert = 1,
}

StaticPopupDialogs["BETTEREBON_BARS_REPLACE"] = {
  text = "There is a template \"%s\" already.\n\nReplace it with your bars as they are now?",
  button1 = YES, button2 = NO,
  OnAccept = function(_, name) save(name, true) end,
  timeout = 0, whileDead = 1, hideOnEscape = 1,
}

StaticPopupDialogs["BETTEREBON_BARS_DELETE"] = {
  text = "Delete the template \"%s\"?\n\nWhat is on your bars stays there.",
  button1 = YES, button2 = NO,
  OnAccept = function(_, name)
    local _, place = find(name)
    if place then table.remove(BE.db.bars.list, place) end
    B.Refresh()
  end,
  timeout = 0, whileDead = 1, hideOnEscape = 1,
}

-- ------------------------------------------------------------- the list --

local function showTip(self)
  local item = self.item
  if not item or item.header then return end
  local part = item.part
  GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
  if part.link then
    GameTooltip:SetHyperlink(part.link)
  else
    GameTooltip:SetText(part.name, 1, 0.82, 0)
    if part.body then GameTooltip:AddLine((gsub(part.body, "|", "||")), 1, 1, 1, true) end
  end
  GameTooltip:Show()
end

local function createRow(row)
  UI.ItemRow(row)
  row:SetScript("OnEnter", showTip)
  row:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

local function updateRow(row, item)
  if UI.FillItemRow(row, item) then return end
  row.icon:SetTexture(item.part.icon or ICONS .. UNKNOWN)
  row.icon:SetDesaturated(not item.usable)
  row.name:SetText((item.usable and "|cffffffff" or GRAY) .. item.part.name .. "|r")
  row.count:SetText("")
  row.price:SetText(item.state)
end

local function collect(template)
  local rows = {}
  fresh()
  for _, bar in ipairs(BARS) do
    local head = {}
    rows[#rows + 1] = head
    local all, ready = 0, 0
    for slot = bar[1], bar[2] do
      local text = template.slots[slot]
      if text then
        local part = look(text)
        local usable = (part.pick or part.make) and true or false
        local state = usable and (part.make and "makes the macro" or "") or RED .. part.why .. "|r"
        if slot > EXTRA and not extraButton(slot) then usable, state = false, RED .. "you do not use this bar|r" end
        if usable and sameThing(text, read(slot)) then state = GREEN .. "on your bars|r" end
        all, ready = all + 1, ready + (usable and 1 or 0)
        rows[#rows + 1] = { part = part, usable = usable, state = state,
          note = format("Button %d, %s", slot - bar[1] + 1, part.kind) }
      end
    end
    if all == 0 then
      rows[#rows] = nil
    else
      head.header = ready == all and format("%s: %d", bar[3], all) or format("%s: %d of %d", bar[3], ready, all)
    end
  end
  return rows
end

local function summary(template)
  local now, own = preview(template), mine()
  local text = format("%s, %s: %s, you can have %d of them now.", template.pasted and "From a pasted code"
    or "Saved by " .. (template.from or "?"), UI.Ago(template.at), buttons(now.all), now.ready)
  if template.class ~= class then
    text = format("%s\n%sIt is for another class: %s. Most of its spells are nothing you can learn.|r", text, RED,
      LOCALIZED_CLASS_NAMES_MALE[template.class] or template.class)
  elseif now.open > 0 then
    text = format("%s\n%s need a spell you have not learned yet. It comes to its button by itself once you have.", text,
      buttons(now.open))
  end
  if own and own.open then
    text = format("%s\n%sYour bars still wait for %s of \"%s\".|r", text, GREEN,
      BE.Count(count(own.open), "spell"), own.from or "?")
  end
  return text
end

function B.Refresh()
  if view and view:IsVisible() then view:Refresh() end
  BE.Twink.Refresh("bars")
end

-- The templates for the button that chooses one: those of this class first. Always the same table.
local choices = {}
local function listChoices()
  wipe(choices)
  for _, template in ipairs(BE.db.bars.list) do
    choices[#choices + 1] = { template.name, UI.ClassName(template.name, template.class), own = template.class == class }
  end
  sort(choices, function(a, b)
    if a.own ~= b.own then return a.own end
    return a[1]:lower() < b[1]:lower()
  end)
  if not find(chosen) then chosen = choices[1] and choices[1][1] end
  if #choices == 0 then choices[1] = { false, "none yet" } end
end

-- ------------------------------------------------------ export and import --

local source = false        -- what is exported: false = the bars as they are now, or the name of a template
local sources = {}

local function listSources()
  listChoices()
  if not find(source) then source = false end
  wipe(sources)
  sources[1] = { false, "as they are now" }
  for _, choice in ipairs(choices) do
    if choice[1] then sources[#sources + 1] = { choice[1], choice[2] } end
  end
end

-- The button for that on the page of ShareBuild.lua. changed() runs after the player has chosen.
function B.NewSource(page, changed)
  listSources()
  local choice = UI.Choice(page, "Bars: ", 0, sources, function() return source end, function(value)
    source = value
    changed()
  end, "Your bars as they are now, or one of the templates of the page \"Action Bars\".")
  local sync = choice.Sync
  function choice:Sync()
    listSources()
    sync(self)
  end
  return choice
end

-- "CLASS;name;number of buttons;slot=text;slot=text ..."
local function write()
  local template = find(source)
  local why = not template and locked(true)
  if why then return nil, why end
  template = template or { name = UnitClass("player"), class = class, slots = readAll() }
  local escape, pieces = BE.Share.Escape, {}
  for _, slot in ipairs(SLOTS) do
    local text = template.slots[slot]
    if text then
      local rest = sub(text, 2)
      if sub(text, 1, 1) == "m" then
        local name, icon, body = rest:match("^([^\t]*)\t([^\t]*)\t(.*)$")
        rest = escape(name) .. "," .. escape(icon) .. "," .. escape(body)
      else
        rest = escape(rest)
      end
      pieces[#pieces + 1] = slot .. "=" .. sub(text, 1, 1) .. rest
    end
  end
  if #pieces == 0 then return nil, "there is nothing on your bars." end
  return format("%s;%s;%d;%s", template.class, escape(template.name), #pieces, concat(pieces, ";")),
    (find(source) and "the template \"" .. source .. "\", " or "as they are now, ") .. buttons(#pieces)
end

local function readPiece(kind, rest)
  local unescape, plain = BE.Share.Unescape, BE.Share.Plain
  if kind == "m" then
    local name, icon, body = rest:match("^([^,]*),([^,]*),([^,]*)$")
    if not name then return nil end
    name, icon, body = plain(unescape(name)), unescape(icon), unescape(body)
    if #body > 255 or not icon:find("^[%w_%-%. ]+$") then return nil end
    return macroText(BE.Cut(name ~= "" and name or "Macro", 16), icon, body)
  elseif kind == "e" then
    return "e" .. plain(unescape(rest))
  end
  return kind:find("[srpic]") and rest:find("^%d+$") and #rest < 8 and kind .. rest or nil
end

local function readText(text)
  local who, name, total, rest = text:match("^(%u+);([^;]*);(%d+);(.+)$")
  if not who or not RAID_CLASS_COLORS[who] then return nil, "This part cannot be read." end
  local slots, found = {}, 0
  for slot, kind, piece in rest:gmatch("(%d+)=(%a)([^;]*)") do
    slot = tonumber(slot)
    local one = IS_SLOT[slot] and not slots[slot] and readPiece(kind, piece)
    if one then
      slots[slot] = one
      found = found + 1
    end
  end
  if found ~= tonumber(total) then return nil, "This part cannot be read." end
  name = BE.Cut(BE.Share.Plain(BE.Share.Unescape(name)), LETTERS)
  local template = { name = name ~= "" and name or "Template", class = who, at = time(), pasted = true, slots = slots }
  local now, warning = preview(template), nil
  if who ~= class then
    warning = BE.Share.OtherClass(who) .. " Most of its spells are nothing you can learn."
  elseif now.make > 0 then
    warning = format("It brings %s you do not have%s: %s. Read %s on the page \"Action Bars\" before you use %s.",
      BE.Count(now.make, "macro"), now.scripts > 0 and ", with a script in it (/run)" or "",
      namesOf(now.macros, 8), now.make == 1 and "it" or "them", now.make == 1 and "it" or "them")
  end
  return { template = template, warning = warning, text = format("%s, you can have %d of them now", buttons(now.all), now.ready),
    effect = "Becomes a new template. Then it asks whether to put it on your bars." }
end

-- Another character of this class: the template it has saved last, or any other for the class. They are there for all
-- characters, so nothing has to be copied.
local function templateOf(who)
  local best
  for _, template in ipairs(BE.db.bars.list) do
    if template.class == class then
      local own, bestOwn = template.from ~= nil and who:find(template.from .. " - ", 1, true) == 1, best and best.isOwn
      if not best or own and not bestOwn or own == bestOwn and template.at > best.template.at then
        best = { template = template, isOwn = own }
      end
    end
  end
  if not best then return nil end
  local now = preview(best.template)
  return { template = best.template, isThere = true,
    text = format("\"%s\", %s, you can have %d of them now", best.template.name, buttons(now.all), now.ready),
    effect = "Asks whether to put this template on your bars. What you have not learned yet follows by itself." }
end

BE.Share.Add({ key = "bars", name = "Action bars", icon = ICONS .. "INV_Misc_Book_09", write = write, read = readText,
  from = templateOf,
  tip = "What lies on your bars, with your macros. The button beside it chooses between the bars as they are now and one of "
    .. "your templates.",
  take = function(data)
    if not data.isThere then
      data.template.name = freeName(data.template.name)
      add(data.template)
    end
    ask(data.template)
  end })

-- ----------------------------------------------------------------- page --

function B.BuildPage(parent, top)
  local page = UI.Page(parent, top)
  local name
  listChoices()

  page:Put(UI.Choice(page, "Template: ", 0, choices, function() return chosen or false end, function(value)
    chosen = value or nil
    page:Refresh()
  end, "The templates of all your characters, those for this class first. The list below shows what is in it."),
    max(1, page.columns - 3))
  local use = page:Put(UI.Button(page, "Put on my bars", 0, function()
    local template = find(chosen)
    if template then ask(template) end
  end))
  UI.Tip(use, "Put on my bars", "Makes your bars look like this template. It says before what it can do and asks once. What "
    .. "you have not learned yet goes to its button as soon as you learn it, if nothing else is there by then.",
    "Click: see what it does")
  local back = page:Put(UI.Button(page, "Undo", 0, undo))
  UI.Tip(back, "Undo", "Puts back what was on your bars before the last template, for this specialization. Another click "
    .. "changes it again. Macros that were made stay in your macro list.", "Click: change your bars back")
  local delete = page:Put(UI.Button(page, "Delete", 0, function()
    if find(chosen) then StaticPopup_Show("BETTEREBON_BARS_DELETE", chosen, nil, chosen) end
  end))
  UI.Tip(delete, "Delete", "Takes this template off the list. It asks before, and your bars stay as they are.")

  name = UI.EditBox(page, 0, "Name of a new template", function() end)
  name:SetMaxLetters(LETTERS)
  page:Put(name, max(1, page.columns - 1))
  local store = page:Put(UI.Button(page, "Save my bars", 0, function()
    local text = BE.Share.Plain(name:GetText())
    save(text ~= "" and text or freeName(UnitName("player")))
    name:SetText("")
    name:ClearFocus()
  end))
  UI.Tip(store, "Save my bars", "Keeps what is on all of your bars now, also those of your stances and forms, as a template "
    .. "for all characters. With the name of one you have it asks whether to replace that. Key bindings are not in it.",
    "Click: save them")

  local status = page:Status(3)
  local list = page:Fill(UI.List(page, 34, createRow, updateRow))

  function page:Refresh()
    listChoices()
    self:Sync()
    local template, own = find(chosen), mine()
    use:SetActive(template ~= nil)
    delete:SetActive(template ~= nil)
    back:SetActive(own ~= nil and own.before ~= nil)
    list:SetData(template and collect(template) or {}, list.shown == chosen, EMPTY)
    list.shown = chosen
    status:SetText(template and summary(template) or "")
  end
  page:SetScript("OnShow", page.Refresh)
  view = page
  return page
end

-- ---------------------------------------------------------------- start --

BE.OnReady(function()
  character = BE.me
  class = select(2, UnitClass("player"))
  BE.On("SPELLS_CHANGED", onSpells)
  BE.On("LEARNED_SPELL_IN_TAB", onSpells)
  BE.On("PLAYER_REGEN_ENABLED", onSpells)
  BE.On("UNIT_EXITED_VEHICLE", onSpells)
  local function repaint()
    if view and view:IsVisible() then BE.Once("bars.page", 0.3, B.Refresh) end
  end
  for _, event in ipairs({ "SPELLS_CHANGED", "ACTIONBAR_SLOT_CHANGED", "UPDATE_MACROS" }) do BE.On(event, repaint) end
end)
