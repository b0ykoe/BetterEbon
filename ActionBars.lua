-- BetterEbon - Action Bars: keeps what lies on the bars as a template, to put it on the bars of another character.
--
-- A template is a list of buttons. Each has a short text that names what lies there without anything that is only true for
-- one character, like its place in the spellbook:
--   s = a spell in its highest rank, r = in exactly this rank, p = a spell of the pet, i = an item, c = a mount or a small
--   pet (by its spell), e = an equipment set (by its name), m = a macro with its name, its icon and its text.
-- The page "Export / Import" (ShareBuild.lua) has them in its code, and adds the template of a pasted one.
--
-- It also says which of the bars are shown, as the interface options of the game have it.
--
-- The bars of every character are remembered a moment after they have changed, so that another one can take them over as they are
-- (templateOf). What still waits for its spell counts as being there, or a character that levels would lose it in a template.
--
-- One click and a question replace the bars. What was there is kept for "Undo". A spell the character has not learned yet
-- waits: it goes to its button as soon as it is learned. The game puts a new spell on the first free button by itself, which is
-- often one that waits for another: follow() takes it off again if the template does not have it there. It only touches what
-- was learned just now, never what the player has put there. Nothing polls for it, and a box turns it off.
--
-- "Load action bars" (B.Load, an icon of the info bar, in the menu of the minimap button and in the Twink helper) brings the
-- bars up to date with the template that is on them: it fills empty buttons and puts new ranks in the place of old ones, and
-- leaves everything alone that the player has put there. Only the first time it asks whether to replace the bars, and again after
-- another template was imported: until that question is answered, it is the one B.Load is about (BE.db.bars.next).
-- B.Choose lists the templates for this class, to put any of them on the bars. The button "Load" of the Twink helper opens it when
-- there is nothing to bring up to date, and with a right click at any time.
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
local max, time, GetTime = math.max, time, GetTime

local BOOK, PET = "spell", "pet"
local ACCOUNT_MACROS, OWN_MACROS = 36, 18      -- as many as the game has room for
local LETTERS = 40                             -- of the name of a template
local EXTRA = 200
local ICONS = "Interface\\Icons\\"
local UNKNOWN = "INV_Misc_QuestionMark"
local GREEN, RED, GRAY = "|cff40ff40", "|cffff6060", "|cff909090"
local LAST = 144                               -- the last slot of the game
local CALM = 3                                 -- seconds until the spells and bars of a specialization have all arrived
local REST = 5                                 -- seconds after a change until the bars are remembered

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

-- Those that can be hidden: { first slot, its name and its box in the interface options, its name in the server's UI }
local HIDEABLE = {
  { 61, "Bottom Left Bar", "BottomLeft", "bottom_left" },
  { 49, "Bottom Right Bar", "BottomRight", "bottom_right" },
  { 25, "Right Bar", "Right", "right" },
  { 37, "Right Bar 2", "RightTwo", "left" },        -- only together with the one before it
  { EXTRA + 1, "Extra Bar" },                       -- an option of the server's UI alone
}
local RIGHT, RIGHT_TWO, EXTRA_BAR = 3, 4, 5

local EMPTY = "Set up your bars, type a name above and click \"Save my bars\". The template is there on all of your characters, "
  .. "and the page \"Export / Import\" makes a code of it for somebody else."

local character, class
local chosen                -- the template that is shown
local view
local known                 -- { spec, names = of the spells in the book, slots = [slot] = the spell on it } when it was last
                            -- looked at; nil = not known for this specialization
local calm = 0              -- until then they are still on their way, see CALM
local late = false          -- whether a fight or a vehicle was in the way of new spells
local unread = false        -- the same for remembering the bars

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

local function spellName(text) return (GetSpellInfo(tonumber(sub(text, 2)))) end

-- Whether what a template wants is what lies there.
local function sameThing(want, now)
  if want == now then return true end
  if not want or not now then return false end
  local a, b = sub(want, 1, 1), sub(now, 1, 1)
  if a == "m" and b == "m" then return BE.Trim(want:match("\t.-\t(.*)$")) == BE.Trim(now:match("\t.-\t(.*)$")) end
  if b ~= "s" then return false end
  if a == "r" then return sub(want, 2) == sub(now, 2) end        -- there is no higher rank than that one yet
  return a == "s" and spellName(want) == spellName(now)          -- another rank of the same spell
end

-- Whether there is only a lower rank of what a template wants.
local function isOlder(want, now)
  return sub(want or "", 1, 1) == "s" and sub(now or "", 1, 1) == "r" and spellName(want) == spellName(now)
end

-- ------------------------------------------------- which bars are shown --
-- As a text with a 1 or a 0 for each of HIDEABLE. The first four are the boxes in the interface options of the game: the
-- server's UI goes by them and has settings of its own for the same, so both are brought in line.

local function serverUI()
  local ui = _G.DragonUI
  return type(ui) == "table" and ui or {}
end

-- The setting of the server's UI for the extra bar; nil if it has none.
local function extraSetting()
  local ui = serverUI()
  local modules = type(ui.RefreshExtrabarSystem) == "function" and ui.db and ui.db.profile and ui.db.profile.modules
  return modules and modules.extrabar1 or nil
end

local function isShown(number)
  if number == EXTRA_BAR then return (extraSetting() or {}).enabled end
  local ask = serverUI().IsSecondaryBarEnabled
  if type(ask) == "function" then return ask(HIDEABLE[number][4]) end
  return (select(number, GetActionBarToggles()))
end

local function isOn(shown, number) return sub(shown, number, number) == "1" end

-- is(number) says it for each.
local function shownText(is)
  local text = ""
  for number in ipairs(HIDEABLE) do text = text .. (is(number) and "1" or "0") end
  return text
end

local function shownNow() return shownText(isShown) end

-- Not in combat.
local function setShown(want)
  local now = shownNow()
  if sub(want, 1, RIGHT_TWO) ~= sub(now, 1, RIGHT_TWO) then
    for number = 1, RIGHT_TWO do
      local box = _G["InterfaceOptionsActionBarsPanel" .. HIDEABLE[number][3]]
      if box and type(box.SetValue) == "function" then
        box:SetValue(sub(want, number, number))
        BlizzardOptionsPanel_CheckButton_Refresh(box)
      end
      _G["SHOW_MULTI_ACTIONBAR_" .. number] = isOn(want, number) and "1" or nil
    end
    InterfaceOptions_UpdateMultiActionBars()               -- what the boxes do; the server's UI listens to it
    local sync = serverUI().SyncBarCVarsFromProfile
    if type(sync) == "function" then sync() end
  end
  local extra = extraSetting()
  if extra and isOn(want, EXTRA_BAR) ~= isOn(now, EXTRA_BAR) then
    extra.enabled = isOn(want, EXTRA_BAR)
    serverUI().RefreshExtrabarSystem()
  end
end

-- Which ones are shown with a template on them. If it does not say so, because it is an old one: those it has buttons for,
-- and the others as they are. The extra bar is never hidden.
local function barsFor(template)
  local now, want = shownNow(), {}
  for number, bar in ipairs(HIDEABLE) do
    local used = false
    for slot = bar[1], bar[1] + 11 do used = used or template.slots[slot] ~= nil end
    if number ~= EXTRA_BAR and template.shown then
      want[number] = isOn(template.shown, number)
    else
      want[number] = isOn(now, number) or used and (number ~= EXTRA_BAR or extraSetting() ~= nil)
    end
  end
  if want[RIGHT_TWO] and not template.shown then want[RIGHT] = true end
  want[RIGHT_TWO] = want[RIGHT_TWO] and want[RIGHT]
  return shownText(function(number) return want[number] end)
end

-- The names of those that would be shown and hidden by that.
local function barChanges(want)
  local now, on, off = shownNow(), {}, {}
  for number, bar in ipairs(HIDEABLE) do
    if isOn(want, number) ~= isOn(now, number) then
      local list = isOn(want, number) and on or off
      list[#list + 1] = bar[2]
    end
  end
  return on, off
end

local function showBars(want)
  local on, off = barChanges(want)
  if #on + #off == 0 or not BE.Safe(setShown, want) then return end
  if #on > 0 then BE.Print("Shown now: " .. concat(on, ", ") .. ".") end
  if #off > 0 then BE.Print("Hidden now: " .. concat(off, ", ") .. ".") end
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
-- { open = [slot] = what waits for its spell, from = the name of its template, saved = true: that was saved from these bars,
-- not put on them, barsSet = true: the bars it has are shown, before = { slots, open, from, saved, shown } for "Undo",
-- last = { slots, shown, at }: what was on them when they were last looked at, for the other characters }
local function mine(create)
  local key = character .. " - " .. (BE.Talents.Spec() or 0)
  local own = BE.db.bars.mine[key]
  if not own and create then
    own = {}
    BE.db.bars.mine[key] = own
  end
  return own
end

-- Whether these bars are to become what their template says. Not if it only was saved from them.
local function isFollowing(own) return own ~= nil and own.from ~= nil and own.before ~= nil and not own.saved end

-- What is on the bars now, with what still waits there for its spell, and how many buttons wait.
local function barsNow()
  local slots, own, waits = readAll(), mine(), 0
  for slot, text in pairs(own and own.open or {}) do
    if not slots[slot] then slots[slot], waits = text, waits + 1 end
  end
  return slots, waits
end

local function remember()
  unread = InCombatLockdown() or locked(true) ~= nil or not BE.Talents.IsSure()
  if unread then return end
  if GetTime() < calm then return BE.Once("bars.remember", REST, remember) end
  local slots = barsNow()
  if next(slots) then mine(true).last = { slots = slots, shown = sub(shownNow(), 1, RIGHT_TWO), at = time() } end
end

local function rememberSoon() BE.Once("bars.remember", REST, remember) end

local function saveOnServer()
  local saver = ProjectEbonhold.ActionBarSaver
  if type(saver) == "table" and type(saver.SaveProfile) == "function" then BE.Safe(saver.SaveProfile, saver, "AutoSave") end
end

-- The server's UI fills empty buttons with what it has saved, half a second after a spell was learned. So it has to know the
-- bars as they are now at once, and again when the game has all names of the items on them.
local function tellServer()
  saveOnServer()
  BE.After("bars.server", 1, saveOnServer)
end

-- ------------------------------------------------------- what is new there --

local function spellOn(slot)
  local kind, id, more, spell = GetActionInfo(slot)
  if kind ~= "spell" or more == PET then return nil end
  return (id or 0) > 0 and GetSpellName(id, BOOK) or spell and GetSpellInfo(spell) or nil
end

-- Remembers the spells and where they lie, with the book as fresh() has read it.
local function takeStock()
  local names, slots = books[BOOK].names, {}
  for slot = 1, LAST do slots[slot] = spellOn(slot) end
  known = next(names) and { spec = BE.Talents.Spec(), names = names, slots = slots } or nil
end

-- Takes off what was learned since then and lies where the template has something else, or nothing.
local function takeOff(template)
  local off = {}
  if not known or known.spec ~= BE.Talents.Spec() then return off end
  for _, slot in ipairs(SLOTS) do
    local name = slot <= EXTRA and spellOn(slot)
    if name and not known.names[name] and known.slots[slot] ~= name then
      local want = template.slots[slot]
      if not (want and want:find("^[sr]") and spellName(want) == name) then
        clean(slot)
        off[#off + 1] = { name = name }
      end
    end
  end
  return off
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
  tellServer()
  takeStock()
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

local function find(name)
  for i, template in ipairs(BE.db.bars.list) do
    if template.name == name then return template, i end
  end
end

-- How a spell that is not learned yet gets to its button.
local function laterText()
  return BE.db.bars.follow and "by itself once you have" or "with \"Load action bars\" once you have"
end

local function putOn(template)
  local why = B.WhyNot()
  if why then return BE.Print(why) end
  local own = mine(true)
  own.before = { slots = readAll(), open = own.open, from = own.from, saved = own.saved, shown = shownNow() }
  BE.db.bars.next[character] = nil
  showBars(barsFor(template))                    -- first: the extra bar has no buttons before it is shown
  local changed, open, missing = apply(template.slots)
  own.open, own.from, own.saved, own.barsSet = next(open) and open or nil, template.name, nil, true
  BE.Print(format("The template \"%s\" is on your bars, %s changed. \"Undo\" on /be bars takes it back.", template.name,
    buttons(changed)))
  if own.open then
    BE.Print(format("%s wait for a spell you have not learned yet. It comes %s.", buttons(count(open)), laterText()))
  end
  if #missing > 0 then BE.Print("Left empty, because you do not have it: " .. namesOf(missing, 8) .. ".") end
  B.Refresh()
end

local function undo()
  local own, why = mine(), B.WhyNot()
  if why then return BE.Print(why) end
  if not (own and own.before) then return end
  local before = own.before
  own.before = { slots = readAll(), open = own.open, from = own.from, saved = own.saved, shown = shownNow() }
  if before.shown then showBars(before.shown) end
  apply(before.slots)
  own.open, own.from, own.saved = before.open, before.from, before.saved
  BE.Print("Your bars are as they were before. \"Undo\" again brings the others back.")
  B.Refresh()
end

-- Puts what has waited for its spell on its button. Returns what that was.
local function fillOpen(own)
  local done = {}
  for slot, text in pairs(own.open or {}) do
    local part = look(text)
    if slot > EXTRA and not extraButton(slot) then
      own.open[slot] = nil
    elseif part.pick then
      -- something else is there by now: that stays
      if not (read(slot) or (slot <= EXTRA and HasAction(slot))) and put(slot, part) then done[#done + 1] = part end
      own.open[slot] = nil
    end
  end
  if own.open and not next(own.open) then own.open = nil end
  return done
end

local onSpells

-- After spells were learned: what is new and does not belong there comes off, then what has waited goes to its button.
local function follow()
  local own = BE.Talents.IsSure() and mine()      -- while the specialization changes, these may be the bars of another one
  if not (own and own.from) or not BE.db.bars.follow then return end
  late = locked() ~= nil
  if late then return end
  if GetTime() < calm then return onSpells() end
  fresh()
  if GetCursorInfo() then
    takeStock()                -- the player is moving something, maybe just what is new: that stays
    return BE.After("bars.open", 3, follow)
  end
  local template = isFollowing(own) and find(own.from)
  local off = template and takeOff(template) or {}
  local done = fillOpen(own)
  takeStock()
  if #off + #done == 0 then return end
  tellServer()
  if #off > 0 then
    BE.Print(format("Taken off your bars again: %s. \"%s\" has %s elsewhere or not at all.", namesOf(off, 8), own.from,
      #off == 1 and "it" or "them"))
  end
  if #done > 0 then BE.Print("On your bars now: " .. namesOf(done, 8) .. ".") end
  B.Refresh()
end

function onSpells()
  local own = mine()
  if own and own.from and BE.db.bars.follow then BE.Once("bars.open", max(1, calm - GetTime()), follow) end
end

-- The server has said which specialization is active: what had to wait for that.
function B.Settled()
  if not known or known.spec ~= BE.Talents.Spec() then known, calm = nil, GetTime() + CALM end
  onSpells()
  rememberSoon()
  B.Refresh()
end

-- Whether the bars follow their template by themselves, for all characters.
function B.IsFollowing() return BE.db.bars.follow end
function B.SetFollowing(value)
  BE.db.bars.follow = value
  known = nil                  -- what has come in the meantime may be there on purpose
  onSpells()
  B.Refresh()
end
B.FOLLOW_TEXT = "Once you learn a spell, it goes to the button your template has for it. The game puts new spells on any free "
  .. "button: they come off again if the template does not have them there. What you put on your bars yourself stays. It only "
  .. "does so for a template you have put on your bars, out of combat, and the chat says what it did."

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
      local part = (empty or isOlder(want, now)) and look(want)
      if part and part.pick then
        ready[#ready + 1] = { slot = slot, part = part }
      elseif part and empty and part.waits then
        waits[#waits + 1] = part
      end
    end
  end
  return ready, waits
end

-- What lies on these bars, but not in the template. With the book as fresh() has read it.
local function strangersOf(template)
  local parts, extra = {}, false
  for slot in pairs(template.slots) do extra = extra or slot > EXTRA end
  for _, slot in ipairs(SLOTS) do
    local want, now = template.slots[slot], (slot <= EXTRA or extra and extraButton(slot)) and read(slot)
    if now and not sameThing(want, now) and not isOlder(want, now) then parts[#parts + 1] = look(now) end
  end
  return parts
end

-- The bars a template has that are hidden here, and all that should be shown then. Only once: then it is up to the player.
local function hiddenOf(template, own)
  if not isFollowing(own) or own.barsSet then return {} end
  local now, want = shownNow(), barsFor(template)
  local all = shownText(function(number) return isOn(now, number) or isOn(want, number) end)
  return (barChanges(all)), all
end

-- ------------------------------------------------------------ templates --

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
  local slots = barsNow()
  if not next(slots) then return BE.Print("There is nothing on your bars to save.") end
  if BE.Talents.IsSure() then
    local own = mine(true)
    if not own.open then own.from, own.saved = name, true end         -- it is on them already
  end
  add({ name = name, class = class, from = UnitName("player"), at = time(), slots = slots,
    shown = sub(shownNow(), 1, RIGHT_TWO) })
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
    if slot > EXTRA and not (extraButton(slot) or extraSetting()) then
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
  local others = strangersOf(template)
  if #others > 0 then lines[#lines + 1] = "Comes off your bars: " .. namesOf(others, 8) .. "." end
  local on, off = barChanges(barsFor(template))
  if #on + #off > 0 then
    lines[#lines + 1] = format("In your interface options it %s%s%s.", #on > 0 and "turns on: " .. concat(on, ", ") or "",
      #on > 0 and #off > 0 and ". It turns off: " or #off > 0 and "turns off: " or "", concat(off, ", "))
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

-- Of those for which fits(template) is true.
local function newest(fits)
  local best
  for _, template in ipairs(BE.db.bars.list) do
    if fits(template) and (not best or template.at >= best.at) then best = template end
  end
  return best
end

-- The template of this character: one that was imported and still waits for an answer, the one that is on its bars, the one that
-- is shown, or the newest for its class. The second value says whether it is on them.
local function current()
  local waiting = find(BE.db.bars.next[character])
  if waiting then return waiting, false end
  local own = mine()
  local template = own and own.from and find(own.from)
  if template then return template, true end
  template = find(chosen)
  if template and template.class == class then return template, false end
  return newest(function(other) return other.class == class end), false
end

local function isSame(a, b)
  if a.class ~= b.class or a.shown ~= b.shown then return false end
  for _, slot in ipairs(SLOTS) do
    if a.slots[slot] ~= b.slots[slot] then return false end
  end
  return true
end

-- The template that has just the same in it, if there is one: that on the bars, or the newest.
local function twinOf(template)
  local own = mine()
  local used = own and own.from and find(own.from)
  if used and isSame(template, used) then return used end
  return newest(function(other) return isSame(template, other) end)
end

-- Asks about a template that was just imported. Without an answer, or if this is not the moment for it, B.Load asks again.
local function offer(template)
  local own, why, waits = mine(), B.WhyNot(), BE.db.bars.next
  chosen = template.name
  -- one for another class is no use to B.Load, and the one that is on the bars needs no second question from it
  waits[character] = template.class == class and not (own and own.from == template.name) and template.name or nil
  ask(template)                -- says why, if it cannot
  if why then
    BE.Print(format("\"%s\" is not put on your bars yet. %s on the page \"Action Bars\" does it later.", template.name,
      waits[character] and "\"Load action bars\", or \"Put on my bars\"" or "\"Put on my bars\""))
  end
  B.Refresh()
end

local function partsOf(gaps)
  local parts = {}
  for i, gap in ipairs(gaps) do parts[i] = gap.part end
  return parts
end

B.LOAD_TEXT = "Brings your bars up to date with your template: fills the buttons that are still empty and puts new ranks in the "
  .. "place of old ones. What you have put there yourself stays. The first time it asks whether to replace your bars, and turns on "
  .. "the bars the template has. The page \"Action Bars\" has the templates. /be load does it, too."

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
  local hidden, all = hiddenOf(template, own)
  if #hidden > 0 then showBars(all) end
  own.barsSet = isFollowing(own) or nil
  for _, gap in ipairs((gapsOf(template))) do
    if put(gap.slot, gap.part) then
      done[#done + 1] = gap.part
      if own.open then own.open[gap.slot] = nil end
    end
  end
  if own.open and not next(own.open) then own.open = nil end
  local others = #done == 0 and isFollowing(own) and #strangersOf(template) or 0
  if others > 0 then
    BE.Print(format("%s on your bars %s something else than \"%s\". \"Put on my bars\" on the page \"Action Bars\" changes "
      .. "that.", buttons(others), others == 1 and "has" or "have", template.name))
  elseif #done == 0 then
    BE.Print(format("Your bars have all of \"%s\" that you can use now.", template.name))
  else
    tellServer()
    BE.Print("On your bars now: " .. namesOf(done, 8) .. ".")
  end
  B.Refresh()
end

-- Why the bars cannot be loaded now, or nil.
function B.WhyNot()
  return locked() or not BE.Talents.IsSure() and "The server has not said yet which specialization is active. Try again in a "
    .. "moment." or nil
end

local MOST = 12                                -- as many templates are in the menu, the newest ones
local menu

-- A menu at the mouse with the templates for this class: a click on one asks whether to put it on the bars.
function B.Choose()
  if menu and menu:IsShown() then return menu:Hide() end
  local why = B.WhyNot()
  if why then return BE.Print(why) end
  local fitting, entries, own = {}, {}, mine()
  for _, template in ipairs(BE.db.bars.list) do
    if template.class == class then fitting[#fitting + 1] = template end
  end
  sort(fitting, function(a, b) return a.at > b.at end)
  for i = 1, math.min(MOST, #fitting) do
    local template = fitting[i]
    local now = preview(template)
    entries[i] = { template.name .. (own and own.from == template.name and "  " .. GREEN .. "on your bars|r" or ""),
      function() ask(template) end, format("%s, you can have %d of them now. %s %s.", buttons(now.all), now.ready,
        template.pasted and "Imported" or "Saved by " .. (template.from or "?"), UI.Ago(template.at)),
      "Click: put it on your bars, it asks before" }
  end
  entries[#entries + 1] = { "|cffffd100All templates|r", function() BE.OpenPage("bars") end, "The page \"Action Bars\" shows "
    .. "what is in each of them, and saves your bars as a new one.", "Click: open the page" }
  menu = menu or UI.Menu("BetterEbonBarsMenu", "Load a template", 260)
  menu:Fill(entries)
  local x, y = GetCursorPosition()
  local scale = UIParent:GetEffectiveScale()
  menu:ClearAllPoints()
  menu:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x / scale - 12, y / scale + 6 - UIParent:GetBottom())
  GameTooltip:Hide()
  menu:Show()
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
      .. "before", run = B.Load, right = true }
  end
  local own, ready, waits = mine(), gapsOf(template)
  local hidden = hiddenOf(template, own)
  if #ready + #hidden > 0 then
    local texts, more = {}, {}
    if #ready > 0 then
      texts[1] = buttons(#ready) .. " to fill"
      more[1] = format("From \"%s\": %s. What you have put on your bars yourself stays.", template.name,
        namesOf(partsOf(ready), 12))
    end
    if #hidden > 0 then
      texts[#texts + 1] = #texts > 0 and #hidden .. " hidden" or BE.Count(#hidden, "bar") .. " hidden"
      more[#more + 1] = format("\"%s\" has buttons on bars you do not see: %s.", template.name, concat(hidden, ", "))
    end
    return { text = concat(texts, ", "), more = concat(more, "\n\n"), label = #ready > 0 and "Load " .. #ready or "Show bars",
      now = true, hint = #ready == 0 and "turn them on in your interface options" or #hidden == 0 and "put them on your bars"
      or "put them on your bars, and turn these bars on", run = B.Load, right = true }
  end
  local others = isFollowing(own) and strangersOf(template) or {}
  local wait = #waits > 0 and format("From \"%s\", as soon as you have learned them: %s.", template.name, namesOf(waits, 12))
  if #others > 0 then
    return { text = #waits > 0 and format("%d wait, %d not in it", #waits, #others) or #others .. " not in your template",
      more = format("%s\"%s\" does not have these where they are: %s.", wait and wait .. "\n\n" or "", template.name,
        namesOf(others, 12)),
      label = "Tidy up", hint = "make your bars look like the template, it asks before", run = function() ask(template) end,
      right = true }
  end
  -- nothing to do: another template can be loaded all the same
  return { text = wait and BE.Count(#waits, "spell") .. " still to learn"
      or format("All of \"%s\" is there", BE.Cut(template.name, 16)), done = not wait,
    more = wait or format("Your bars have all of \"%s\" that you can use.", template.name),
    label = "Load", hint = "choose a template to load", run = B.Choose }
end

BE.Twink.Add({ key = "bars", name = "Action bars", icon = ICONS .. "INV_Misc_Book_09", page = "bars", calm = true,
  about = "Your bars, by a template of another character. \"Load\" fills what is still empty, puts new ranks in the place of old "
    .. "ones, and shows the bars the template has. If nothing is left to do, it lets you choose a template.",
  look = function() return B.Look() end, right = { run = B.Choose, hint = "choose another template" },
  events = { "SPELLS_CHANGED", "ACTIONBAR_SLOT_CHANGED", "UNIT_EXITED_VEHICLE" },
  auto = { get = B.IsFollowing, set = B.SetFollowing, tip = B.FOLLOW_TEXT .. "\n\nFor all of your characters.", mild = true } })

StaticPopupDialogs["BETTEREBON_BARS_PUT"] = {
  text = "Put the template \"%s\" on your bars?\n\n%s",
  button1 = YES, button2 = NO,
  OnAccept = function(_, name)
    local template = find(name)
    if template then putOn(template) end
  end,
  OnCancel = function(_, name, reason)           -- "No" only: Escape leaves it for later
    if reason ~= "clicked" or BE.db.bars.next[character] ~= name then return end
    BE.db.bars.next[character] = nil
    B.Refresh()
  end,
  timeout = 0, whileDead = 1, hideOnEscape = 1, noCancelOnEscape = 1, showAlert = 1,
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
    local all, ready, hidden = 0, 0, false
    for number, one in ipairs(HIDEABLE) do hidden = hidden or one[1] == bar[1] and not isShown(number) end
    for slot = bar[1], bar[2] do
      local text = template.slots[slot]
      if text then
        local part = look(text)
        local usable = (part.pick or part.make) and true or false
        local state = usable and (part.make and "makes the macro" or "") or RED .. part.why .. "|r"
        if slot > EXTRA and not (extraButton(slot) or extraSetting()) then
          usable, state = false, RED .. "you do not use this bar|r"
        end
        if usable and sameThing(text, read(slot)) then state = GREEN .. "on your bars|r" end
        all, ready = all + 1, ready + (usable and 1 or 0)
        rows[#rows + 1] = { part = part, usable = usable, state = state,
          note = format("Button %d, %s", slot - bar[1] + 1, part.kind) }
      end
    end
    if all == 0 then
      rows[#rows] = nil
    else
      head.header = (ready == all and format("%s: %d", bar[3], all) or format("%s: %d of %d", bar[3], ready, all))
        .. (hidden and GRAY .. "  you do not see this bar now|r" or "")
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
    text = format("%s\n%s need a spell you have not learned yet. It comes to its button %s.", text, buttons(now.open),
      laterText())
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
  if not find(chosen) then
    local template = current()
    chosen = template and template.name or choices[1] and choices[1][1]
  end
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

-- The button for that on the pages of ShareBuild.lua. changed() runs after the player has chosen.
function B.NewSource(page, changed)
  listSources()
  local choice = UI.Choice(page, "Bars: ", 0, sources, function() return source end, function(value)
    source = value
    changed()
  end, "What \"Export\", \"Save as template\" and \"Update template\" take: your bars as they are now, or one of the templates of "
    .. "the page \"Action Bars\".")
  local sync = choice.Sync
  function choice:Sync()
    listSources()
    sync(self)
  end
  return choice
end

-- "CLASS;name;number of buttons;slot=text;slot=text ...;shown.1100". The last one is which bars are shown: versions before 1.29.1
-- do not write it, and read over it.
local function write()
  local template, waits = find(source), 0
  local why = not template and locked(true)
  if why then return nil, why end
  if not template then
    template = { name = UnitClass("player"), class = class, shown = sub(shownNow(), 1, RIGHT_TWO) }
    template.slots, waits = barsNow()
  end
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
  local shown = template.shown and ";shown." .. template.shown or ""
  return format("%s;%s;%d;%s%s", template.class, escape(template.name), #pieces, concat(pieces, ";"), shown),
    (find(source) and "the template \"" .. source .. "\", " or "as they are now, ") .. buttons(#pieces)
      .. (waits > 0 and format(", %d of them still to be learned", waits) or "")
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
  local template = { name = name ~= "" and name or "Template", class = who, at = time(), pasted = true, slots = slots,
    shown = rest:match(";shown%.([01][01][01][01])$") }
  local now, warning = preview(template), nil
  if who ~= class then
    warning = BE.Share.OtherClass(who) .. " Most of its spells are nothing you can learn."
  elseif now.make > 0 then
    warning = format("It brings %s you do not have%s: %s. Read %s on the page \"Action Bars\" before you use %s.",
      BE.Count(now.make, "macro"), now.scripts > 0 and ", with a script in it (/run)" or "",
      namesOf(now.macros, 8), now.make == 1 and "it" or "them", now.make == 1 and "it" or "them")
  end
  local twin = twinOf(template)
  return { template = template, warning = warning, text = format("%s, you can have %d of them now", buttons(now.all), now.ready),
    effect = twin and format("You have them as the template \"%s\" already. It asks whether to put it on your bars.", twin.name)
      or "Becomes a new template. Then it asks whether to put it on your bars." }
end

-- What is on the bars of one piece, but nowhere on those of another: names, or nil if that is nothing.
local function goneFrom(old, new)
  local before, after, has, parts = readText(old), readText(new), {}, {}
  if not before or not after then return nil end
  local function keyOf(text) return text:find("^[sr]") and spellName(text) or text end
  for _, text in pairs(after.template.slots) do has[keyOf(text)] = true end
  for _, slot in ipairs(SLOTS) do
    local text = before.template.slots[slot]
    if text and not has[keyOf(text)] then parts[#parts + 1] = look(text) end
  end
  return #parts > 0 and namesOf(parts, 8) or nil
end

-- Another character of this class: its bars as they were last, or the template that is on them.
local function barsOf(who)
  local last, used
  for key, own in pairs(BE.db.bars.mine) do
    if key:find(who .. " - ", 1, true) == 1 then
      if own.last and (not last or own.last.at > last.at) then last = own.last end
      used = used or find(own.from)
    end
  end
  return last, used
end

-- The same for ShareBuild.lua. A character that was not played since version 1.36.0 has not told its bars yet: then it is the
-- template that is on them, the one it has saved last, or any other for the class.
local function templateOf(who)
  local last, best = barsOf(who)
  if last then
    local char = BE.Chars.All()[who]
    local name = char and char.name or "Template"
    local template = { name = name, class = class, from = name, at = time(), slots = last.slots, shown = last.shown }
    local now, twin = preview(template), twinOf(template)
    return { template = template, text = format("%s, you can have %d of them now", buttons(now.all), now.ready),
      effect = twin and format("You have them as the template \"%s\" already. It asks whether to put it on your bars.", twin.name)
        or "Becomes a new template. Then it asks whether to put it on your bars." }
  end
  local isOwn = best ~= nil
  for _, template in ipairs(isOwn and {} or BE.db.bars.list) do
    if template.class == class then
      local own = template.from ~= nil and who:find(template.from .. " - ", 1, true) == 1
      if not best or own and not isOwn or own == isOwn and template.at > best.at then best, isOwn = template, own end
    end
  end
  if not best then return nil end
  local now = preview(best)
  return { template = best, isThere = true,
    text = format("\"%s\", %s, you can have %d of them now", best.name, buttons(now.all), now.ready),
    effect = "Asks whether to put this template on your bars. What you have not learned yet follows by itself.",
    warning = not isOwn and "Not the bars of this character: they are known once you have logged in with it again. This is your "
      .. "newest template." or nil }
end

BE.Share.Add({ key = "bars", name = "Action bars", icon = ICONS .. "INV_Misc_Book_09", write = write, read = readText,
  from = templateOf,
  gone = goneFrom,
  tip = "What lies on your bars, with your macros. The button beside it chooses between the bars as they are now and one of "
    .. "your templates.",
  take = function(data, setup)
    local template = data.isThere and data.template or twinOf(data.template)
    if not template then
      template = data.template
      template.name = freeName(setup or template.name)
      add(template)
    end
    offer(template)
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
  UI.Tip(use, "Put on my bars", "Makes your bars look like this template, and shows the same bars in your interface options. It "
    .. "says before what it can do and asks once. What you have not learned yet goes to its button as soon as you learn it, if "
    .. "nothing else is there by then.", "Click: see what it does")
  local back = page:Put(UI.Button(page, "Undo", 0, undo))
  UI.Tip(back, "Undo", "Puts back what was on your bars before the last template, and which bars there were, for this "
    .. "specialization. Another click "
    .. "changes it again. Macros that were made stay in your macro list.", "Click: change your bars back")
  local delete = page:Put(UI.Button(page, "Delete template", 0, function()
    if find(chosen) then StaticPopup_Show("BETTEREBON_BARS_DELETE", chosen, nil, chosen) end
  end))
  UI.Tip(delete, "Delete template", "Takes this template off the list. Your bars stay as they are.", "Click: delete it, it asks before")

  name = UI.EditBox(page, 0, "Name of a new template", function() end)
  name:SetMaxLetters(LETTERS)
  page:Put(name, max(1, page.columns - 1))
  local store = page:Put(UI.Button(page, "Save my bars", 0, function()
    local text = BE.Share.Plain(name:GetText())
    save(text ~= "" and text or freeName(UnitName("player")))
    name:SetText("")
    name:ClearFocus()
  end))
  UI.Tip(store, "Save my bars", "Keeps what is on all of your bars now, also those of your stances and forms, and which bars "
    .. "are shown, as a template for all characters. With the name of one you have it asks whether to replace that. Key bindings "
    .. "are not in it.",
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
  calm = GetTime() + CALM
  BE.On("SPELLS_CHANGED", onSpells)
  BE.On("LEARNED_SPELL_IN_TAB", onSpells)
  for _, event in ipairs({ "PLAYER_REGEN_ENABLED", "UNIT_EXITED_VEHICLE" }) do
    BE.On(event, function()
      if late then onSpells() end
      if unread then rememberSoon() end
    end)
  end
  onSpells()
  local function repaint()
    if view and view:IsVisible() then BE.Once("bars.page", 0.3, B.Refresh) end
  end
  for _, event in ipairs({ "SPELLS_CHANGED", "ACTIONBAR_SLOT_CHANGED", "UPDATE_MACROS" }) do
    BE.On(event, repaint)
    BE.On(event, rememberSoon)
  end
end)
