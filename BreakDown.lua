-- BetterEbon - Break Down: mills, prospects and disenchants what the player has marked.
--
-- The marks, the list and what is protected are those of CleanUp.lua, whose third page this is. In here is what an item can
-- be broken down by, and the bar with the button that does it.
--
-- The game lets no addon cast a spell. Only a button of its secure kind may, and only for a click, a key or a turn of the
-- mouse wheel of the player, one spell for each. So the button says what comes next, and onPress() writes that into its
-- attributes right before the game takes the click. Nothing in here goes on by itself.
--
-- Such a button cannot be shown, hidden or changed in combat, and neither can what it lies on. So it has a bar of its own
-- and is no part of our window, and that bar is away as long as a fight goes on.

local _, BE = ...
local UI, C = BE.UI, BE.Clean
local B = {}
BE.Break = B

local _G, ipairs, pairs = _G, ipairs, pairs
local find, format, gsub, match, sub = string.find, string.format, string.gsub, string.match, string.sub
local floor, sort = math.floor, table.sort
local InCombatLockdown, IsSpellKnown = InCombatLockdown, IsSpellKnown

local NAME = "BetterEbonBreakButton"        -- the keys need one, and a macro can /click it
local WEAPON, ARMOR = GetAuctionItemClasses()
local UNCOMMON, EPIC = 2, 4                 -- the qualities that can be disenchanted
local SENT = 1.5            -- seconds the server gets to begin with the spell
local CAST = 6              -- the longest of them takes three, hits make it longer
local ANSWER = 3            -- from the end of the spell until the loot is there
local SETTLE = 1            -- from the end of the loot until the bags have changed
local WHEEL = { "MOUSEWHEELUP", "MOUSEWHEELDOWN" }

-- line: what the tooltip of an item says if it can be used for it. The client only writes that for a character who has the
-- profession, and in red if the skill is too low. takes: how many of an item at once. room: free places in the bags it
-- needs for what comes out.
local KINDS = {
  { key = "mill", spell = 51005, line = ITEM_MILLABLE, takes = 5, room = 2, verb = "Mill", doing = "Milling",
    title = "To mill", about = "five herbs each time, for pigments",
    tip = "Crushes five of these herbs into pigments. The herbs are gone then." },
  { key = "prospect", spell = 31252, line = ITEM_PROSPECTABLE, takes = 5, room = 3, verb = "Prospect", doing = "Prospecting",
    title = "To prospect", about = "five ore each time, for gems",
    tip = "Searches five of this ore for gems. The ore is gone then." },
  { key = "disenchant", spell = 13262, takes = 1, room = 1, verb = "Disenchant", doing = "Disenchanting",
    title = "To disenchant", about = "weapons and armor, for enchanting materials",
    tip = "Turns this item into enchanting materials.\n|cffff6060The item is destroyed, and nothing brings it back.|r" },
}
local MILL, PROSPECT, DISENCHANT = unpack(KINDS)
for rank, kind in ipairs(KINDS) do kind.rank = rank end
B.KINDS = KINDS

-- What the game says about an item that will never work, or not with this skill. Anything else, like moving or being
-- mounted, is only about this one try.
local REFUSALS = {}
for _, name in ipairs({ "SPELL_FAILED_CANT_BE_DISENCHANTED", "SPELL_FAILED_CANT_BE_DISENCHANTED_SKILL",
    "SPELL_FAILED_CANT_BE_MILLED", "SPELL_FAILED_CANT_BE_PROSPECTED", "SPELL_FAILED_LOW_CASTLEVEL" }) do
  if _G[name] then REFUSALS[_G[name]] = true end
end
local MIN_SKILL = match(SPELL_FAILED_MIN_SKILL or "", "^[^%%]+")      -- what comes after that is different each time
local LOW = "your skill is not high enough for it"

local cfg                   -- our settings, set at login
local open = false          -- the player wants the bar; in combat it is away all the same
local bar, button, catcher
local step                  -- what comes next, see plan()
local times = 0             -- how often there is something to do
local job                   -- the step that is on its way: { kind, stack, spell = its name, merge, done, loot, looted }
local last                  -- the stack of the last one, for what the game says about it
local seen = {}             -- [item id] = { kind, no }, what its tooltip says
local refused = {}          -- [key of an item] = what the game has said about it
local pressed = false       -- the button is down: letting it go is not another step
local bound = {}            -- [key] = true: leads to our button right now
local wheeling = false      -- the mouse is on the button, and the wheel leads there

-- --------------------------------------------------------------- items --

local tip

-- Herbs and ore, by their tooltip.
local function read(stack)
  if not tip then tip = CreateFrame("GameTooltip", "BetterEbonBreakTip", nil, "GameTooltipTemplate") end
  tip:SetOwner(UIParent, "ANCHOR_NONE")
  tip:SetBagItem(stack.bag, stack.slot)
  local found = {}
  for i = 2, tip:NumLines() do
    local line = _G["BetterEbonBreakTipTextLeft" .. i]
    local text = line:GetText()
    for _, kind in ipairs(KINDS) do
      if text and text == kind.line then
        local _, green = line:GetTextColor()
        found.kind, found.no = kind, green < 0.5 and LOW or nil
      end
    end
  end
  tip:Hide()
  return found
end

-- What this character can break a stack down by, one of KINDS or nil, and why that is not possible right now, if so.
-- class: the first kind of the item, as GetItemInfo names it.
function B.HowOf(stack, class)
  if not class then return nil end                -- the game does not know it yet
  local kind, no
  if class == WEAPON or class == ARMOR then
    if stack.quality >= UNCOMMON and stack.quality <= EPIC then kind = DISENCHANT end
  elseif IsSpellKnown(MILL.spell) or IsSpellKnown(PROSPECT.spell) then
    if not seen[stack.id] then seen[stack.id] = read(stack) end
    kind, no = seen[stack.id].kind, seen[stack.id].no
  end
  if not kind or not IsSpellKnown(kind.spell) then return nil end
  return kind, no or refused[stack.key]
end

-- Looks at everything once more: the skill may be higher by now.
function B.Forget() seen, refused = {}, {} end

-- The second line of a row: how often, and what it is worth.
function B.NoteOf(item, price)
  if item.no then return item.no end
  local takes = item.how.takes
  if takes == 1 then return price end
  local count = floor(item.total / takes)
  local note = count > 0 and BE.Count(count, "time") or format("too few, it takes %d", takes)
  return price ~= "" and note .. ", " .. price or note
end

-- ---------------------------------------------------------------- plan --

local function byKind(a, b)
  if a.kind ~= b.kind then return a.kind.rank < b.kind.rank end
  if a.name ~= b.name then return a.name < b.name end
  return a.key < b.key
end

local function fewestFirst(a, b)
  if a.count ~= b.count then return a.count < b.count end
  if a.bag ~= b.bag then return a.bag < b.bag end
  return a.slot < b.slot
end

-- From the marked stacks: what comes next, { kind, stack, total = pieces of it, onto = the stack it is put on before, if
-- none of them is enough by itself }, and how often there is something to do, in all and by kind.
local function plan(list)
  local groups, byKey, sum, each = {}, {}, 0, {}
  for _, stack in ipairs(list) do
    local group = byKey[stack.key]
    if not group then
      group = { key = stack.key, name = stack.name, kind = stack.how, total = 0 }
      byKey[stack.key] = group
      groups[#groups + 1] = group
    end
    group[#group + 1] = stack
    group.total = group.total + stack.count
  end
  sort(groups, byKind)
  local first
  for _, group in ipairs(groups) do
    local kind = group.kind
    local count = floor(group.total / kind.takes)
    sum, each[kind.key] = sum + count, (each[kind.key] or 0) + count
    if count > 0 and not first then first = group end
  end
  if not first then return nil, 0, each end
  sort(first, fewestFirst)
  for _, stack in ipairs(first) do
    if stack.count >= first.kind.takes then
      return { kind = first.kind, stack = stack, total = first.total }, sum, each
    end
  end
  return { kind = first.kind, stack = first[1], onto = first[#first], total = first.total }, sum, each
end

-- "Milling 12 times, Disenchanting once", or nil if nothing in the list can be done. list: as for B.Paint.
function B.Status(list)
  local _, _, each = plan(list)
  local parts = {}
  for _, kind in ipairs(KINDS) do
    local count = each[kind.key] or 0
    if count > 0 then parts[#parts + 1] = format("%s %s", kind.doing, count == 1 and "once" or count .. " times") end
  end
  return #parts > 0 and table.concat(parts, ", ") or nil
end

-- ---------------------------------------------------------------- keys --

-- "CTRL-MOUSEWHEEL" stands for both of its directions.
local function keysOf(key)
  if find(key, "MOUSEWHEEL$") then return { key .. "UP", key .. "DOWN" } end
  return { key }
end

local function keyName()
  if cfg.key == "" then return nil end
  if find(cfg.key, "MOUSEWHEEL$") then return (gsub(cfg.key, "MOUSEWHEEL$", "mouse wheel")) end
  return GetBindingText(cfg.key, "KEY_")
end

-- What else does the same as a click, for the tooltip.
local function otherWays()
  if cfg.key == "MOUSEWHEEL" then return "Mouse wheel, anywhere" end
  local key = keyName()
  return key and format("Mouse wheel here, or %s", key) or "Mouse wheel here"
end

-- One key after the other and never ClearOverrideBindings(): the server's UI would go through all of its keys after that.
local function unbind()
  for key in pairs(bound) do
    SetOverrideBinding(bar, false, key, nil)
    bound[key] = nil
  end
end

-- The key only leads to our button while the bar is there. Otherwise it does what it always does.
local function bind()
  if not bar or InCombatLockdown() then return end
  unbind()
  if cfg.key == "" or not bar:IsShown() then return end
  for _, key in ipairs(keysOf(cfg.key)) do
    SetOverrideBindingClick(bar, false, key, NAME, "LeftButton")
    bound[key] = true
  end
end

-- The mouse wheel turns our button as long as the mouse is on it.
local function setWheel(on)
  if on == wheeling or InCombatLockdown() then return end
  wheeling = on
  for _, key in ipairs(WHEEL) do
    if on then
      SetOverrideBindingClick(button, true, key, NAME, "LeftButton")
    else
      SetOverrideBinding(button, true, key, nil)
    end
  end
end

local function setKey(key)
  cfg.key = key
  bind()
  C.Refresh()
end

local SILENT = { LSHIFT = true, RSHIFT = true, LCTRL = true, RCTRL = true, LALT = true, RALT = true, UNKNOWN = true }
local BUTTONS = { MiddleButton = "BUTTON3", Button4 = "BUTTON4", Button5 = "BUTTON5" }

local function onKey(self, key)
  if SILENT[key] then return end
  self:Hide()
  if key == "ESCAPE" then return end
  setKey((IsAltKeyDown() and "ALT-" or "") .. (IsControlKeyDown() and "CTRL-" or "") .. (IsShiftKeyDown() and "SHIFT-" or "")
    .. key)
end

-- Waits for the key the player wants, over the whole screen.
local function catchKey()
  if not catcher then
    catcher = CreateFrame("Button", nil, UIParent)
    catcher:Hide()
    catcher:SetAllPoints()
    catcher:SetFrameStrata("TOOLTIP")
    catcher:EnableKeyboard(true)
    catcher:EnableMouseWheel(true)
    catcher:RegisterForClicks("AnyUp")
    local dark = catcher:CreateTexture(nil, "BACKGROUND")
    dark:SetAllPoints()
    dark:SetTexture(0, 0, 0, 0.7)
    local text = UI.Text(catcher, "GameFontNormalLarge", "CENTER")
    text:SetPoint("CENTER")
    text:SetSpacing(6)
    text:SetText("Press a key for \"Break Down\", or turn the mouse wheel\n|cffffffffEscape or a click: leave it as it is|r")
    catcher:SetScript("OnKeyDown", onKey)
    catcher:SetScript("OnMouseWheel", function(self) onKey(self, "MOUSEWHEEL") end)
    catcher:SetScript("OnClick", function(self, mouse) onKey(self, BUTTONS[mouse] or "ESCAPE") end)
  end
  catcher:Show()
end

-- A button for the page that shows the key and changes it.
function B.KeyButton(parent)
  local key = UI.Button(parent, "", 0, function(_, mouse)
    if InCombatLockdown() then return UIErrorsFrame:AddMessage(ERR_NOT_IN_COMBAT, 1, 0.1, 0.1) end
    if mouse == "RightButton" then setKey("") else catchKey() end
  end)
  key:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  UI.Tip(key, "Key", "A key, a button of the mouse or its wheel that does the same as a click on the button of the bar, one "
    .. "step each time. It only does that while the bar is on the screen; otherwise it does what it always does.",
    "Click: choose another one\nRight click: none")
  function key:Sync() self:SetLabel("Key: " .. (keyName() or "none")) end
  return key
end

-- ----------------------------------------------------------------- bar --

local function paint()
  if not bar or InCombatLockdown() then return end
  local now = job or step
  if not now then
    bar.text:SetText("|cff909090Nothing is left of what you have marked.|r")
    button:SetLabel("Break down")
    UI.Tip(button, "Break down", "Mills, prospects or disenchants what you have marked, one step for each click.",
      "Choose something first")
  else
    local merge, kind = job and job.merge or not job and step.onto, now.kind
    bar.text:SetText(format("%s  %s%s", job and "Now:" or "Next:", now.stack.link,
      now.total > 1 and " x" .. now.total or ""))
    if job then
      button:SetLabel(merge and "Putting together ..." or kind.doing .. " ...")
    else
      button:SetLabel(format("%s (%d)", merge and "Put together" or kind.verb, times))
    end
    UI.Tip(button, merge and "Put together" or kind.verb, merge and format("None of these stacks has the %d it takes, so two "
      .. "of them are put together first.", kind.takes) or kind.tip,
      format("Click: do it once\n%s: the same\nRight click: take its mark back", otherWays()))
  end
  button:SetSelected(now ~= nil)
  button:SetActive(now ~= nil)
  if GameTooltip:IsOwned(button) then button:GetScript("OnEnter")(button) end
end

-- list: the stacks that are marked and can be broken down, from CleanUp.lua, which looks at the bags.
function B.Paint(list)
  step, times = plan(list)
  paint()
end

-- ---------------------------------------------------------------- step --

local function say(text) UIErrorsFrame:AddMessage(text, 1, 0.1, 0.1) end

local function endJob()
  BE.Cancel("break.wait")
  job = nil
  BE.Once("clean.refresh", 0.05, C.Refresh)
  paint()
end

-- It is over once the bags have changed.
local function settle()
  if job and (job.looted or job.merge) and not C.IsThere(job.stack) then endJob() end
end

local function isOurs(unit, spell) return job and unit == "player" and spell == job.spell end

local function onStart(unit, spell)
  if isOurs(unit, spell) then BE.After("break.wait", CAST, endJob) end
end

local function onDone(unit, spell)
  if not isOurs(unit, spell) then return end
  job.done, last = true, nil
  BE.After("break.wait", ANSWER, endJob)
end

-- Also comes for another try while the first one goes on.
local function onFailed(unit, spell)
  if isOurs(unit, spell) and not job.done and not UnitCastingInfo("player") then endJob() end
end

-- What came out goes into the bags, also without the game's own "Auto Loot". auto: 1 if that does it.
local function onLoot(auto)
  if not job or job.merge then return end
  job.loot = true
  if auto and auto ~= 0 then return end
  for slot = GetNumLootItems(), 1, -1 do LootSlot(slot) end
end

local function onLooted()
  if not job or not job.loot then return end
  job.looted = true
  BE.After("break.wait", SETTLE, endJob)
  settle()
end

local function onError(text)
  if not last or not text then return end
  if not (REFUSALS[text] or MIN_SKILL and sub(text, 1, #MIN_SKILL) == MIN_SKILL) then return end
  refused[last.key], last = "the game says: " .. text, nil
  BE.Once("clean.refresh", 0.05, C.Refresh)
end

local function freePlaces()
  local count = 0
  for bag = 0, NUM_BAG_SLOTS do
    local free, family = GetContainerNumFreeSlots(bag)
    if family == 0 then count = count + (free or 0) end        -- not in a quiver or a bag for herbs
  end
  return count
end

local function isLocked(stack) return select(2, C.IsThere(stack)) end

-- Two small stacks become one. Nothing is used up by that.
local function merge()
  local stack, onto = step.stack, step.onto
  if isLocked(onto) then return end
  job = { kind = step.kind, stack = stack, total = step.total, merge = true }
  BE.After("break.wait", SENT, endJob)
  PickupContainerItem(stack.bag, stack.slot)
  if CursorHasItem() then PickupContainerItem(onto.bag, onto.slot) end
  ClearCursor()
  paint()
end

-- Runs right before the game takes the click: what it finds in the attributes of the button is what it does. A click comes
-- twice, down and up, and a turn of the wheel maybe only once; whatever comes first is the step.
local function onPress(self, mouse, down)
  if InCombatLockdown() then return end
  self:SetAttribute("*type1", nil)
  if mouse == "RightButton" then
    if step and not job then C.Unmark(step.stack.key) end
    return
  end
  if down then
    pressed = true
  elseif pressed then
    pressed = false
    return
  end

  if job or UnitCastingInfo("player") or UnitChannelInfo("player") then return end      -- the wheel turns faster than that
  if GetNumLootItems() > 0 then return say("Take what is in the loot window first.") end
  if GetCursorInfo() or SpellIsTargeting() then return say("You hold something.") end
  local said = step
  C.Refresh()
  -- never something else than the button said
  if not said or not step or said.stack.key ~= step.stack.key or not said.onto ~= not step.onto then return end
  local stack, kind = step.stack, step.kind
  if isLocked(stack) then return end
  if step.onto then return merge() end
  if freePlaces() < kind.room then
    return say(format("%s needs %s in your bags.", kind.doing, BE.Count(kind.room, "free place")))
  end
  self:SetAttribute("*type1", "spell")          -- also with a modifier, which the key may have
  self:SetAttribute("spell", kind.spell)
  self:SetAttribute("target-bag", stack.bag)
  self:SetAttribute("target-slot", stack.slot)
  job = { kind = kind, stack = stack, total = step.total, spell = GetSpellInfo(kind.spell) }
  last = stack
  BE.After("break.wait", SENT, endJob)
  paint()
end

local function afterPress(self)
  if not InCombatLockdown() then self:SetAttribute("*type1", nil) end
end

-- ------------------------------------------------------- open and close --

local EVENTS = {
  UNIT_SPELLCAST_START = onStart, UNIT_SPELLCAST_SUCCEEDED = onDone, UNIT_SPELLCAST_FAILED = onFailed,
  UNIT_SPELLCAST_INTERRUPTED = onFailed, LOOT_OPENED = onLoot, LOOT_CLOSED = onLooted, BAG_UPDATE = settle,
  UI_ERROR_MESSAGE = onError,
}

local function showHelp()
  GameTooltip:SetText("Break down", 1, 0.82, 0)
  GameTooltip:AddLine("Mills, prospects and disenchants what you have marked. The button says what comes next, and each click "
    .. "on it does one step.", 1, 1, 1, true)
  GameTooltip:AddLine("Point at the button and turn the mouse wheel, that is a step for each turn as well. It is away while "
    .. "you fight.", 0.7, 0.7, 0.7, true)
end

-- Brings the bar, or takes it away.
local function show()
  if not bar or InCombatLockdown() then return end
  UI.Show(bar, open)
  bind()
  paint()
end

-- A fight begins: this is the last moment in which the bar can go away.
local function rest()
  if catcher then catcher:Hide() end
  if not open or InCombatLockdown() then return end
  job = nil
  BE.Cancel("break.wait")
  unbind()
  bar:Hide()
end

local function build()
  bar = UI.Bar(52, cfg, showHelp, function() B.SetOpen(false) end, "\"Show the bar\" on the page \"Break Down\" (/be breakdown) brings it back.")
  bar.gear:LeadTo("breakdown", "Break Down")
  bar.text = UI.Text(bar, "GameFontHighlightSmall")
  bar.text:SetPoint("TOPLEFT", 8, -7)
  bar.text:SetPoint("TOPRIGHT", -44, -7)
  bar.text:SetHeight(12)

  button = UI.Button(bar, "", 170, nil, NAME)
  button:SetPoint("BOTTOMLEFT", 8, 6)
  button:RegisterForClicks("LeftButtonDown", "LeftButtonUp", "RightButtonUp")
  button:SetScript("PreClick", onPress)
  button:SetScript("PostClick", afterPress)
  button:HookScript("OnEnter", function() setWheel(true) end)
  button:HookScript("OnLeave", function() setWheel(false) end)
  button:HookScript("OnHide", function()
    pressed = false
    setWheel(false)
  end)
  function button:tipMore()
    if times > 1 then GameTooltip:AddLine(format("%d times in all.", times), 0.7, 0.7, 0.7) end
  end

  bar.choose = UI.Button(bar, "Choose items", 100, function() BE.OpenPage("breakdown") end)
  bar.choose:SetPoint("LEFT", button, "RIGHT", UI.GAP, 0)
  UI.Tip(bar.choose, "Choose items", "The page with everything this character can mill, prospect or disenchant.",
    "Click: open it")
end

function B.IsOpen() return open end

function B.SetOpen(on)
  on = on and true or false
  if on == open then return end
  if on and InCombatLockdown() then return say(ERR_NOT_IN_COMBAT) end
  open = on
  if on then
    if not bar then build() end
    C.Watch()
    for event, fn in pairs(EVENTS) do BE.On(event, fn) end
  else
    for event, fn in pairs(EVENTS) do BE.Off(event, fn) end
    BE.Cancel("break.wait")
    job, last = nil, nil
    C.Unwatch()
  end
  show()
  C.Refresh()
end

BE.OnReady(function()
  cfg = BE.db.breakdown
  BE.On("SKILL_LINES_CHANGED", B.Forget)
  BE.On("PLAYER_REGEN_DISABLED", rest)
  BE.On("PLAYER_REGEN_ENABLED", show)
end)
