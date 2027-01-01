-- BetterEbon - Talent Build: learns the talents of a link from the talent calculator on project-ebonhold.com.
--
-- Such a link names no talents: c is the class, and t has a row of digits for each tree with a "-" between them. A digit is
-- the rank of one talent, from the upper row of the tree to the lowest and in each row from left to right; zeros at the end
-- are left out. The trees of the client are in that order once they are sorted, so nothing about them is stored here.
--
-- Points are learned as the server's own talent window does it (talent_frame.lua there): new ones as preview points that
-- go in together, and a build that takes points back as a plan the server checks and sets in one go. The first is one click,
-- the second asks before. The order is that of the trees, from top to bottom, so every point is allowed when it is learned.
--
-- "Always on" (AlwaysOn.lua) does the first as soon as there is a free point. It never takes one back, waits while the
-- talent window is open, and tries again only after something has changed. Loading a setup (ShareBuild.lua) does it once as well: the
-- click on "Load" or "Import" is the one that learns the free points.
--
-- The server has five specializations, and each has a build of its own here. Its UI names the new one before the server has
-- changed it, so nothing is learned until the server has said itself which one is active.

local _, BE = ...
local UI = BE.UI
local T = {}
BE.Talents = T

local ipairs, tonumber, type = ipairs, tonumber, type
local format, min, max, sort, concat = string.format, math.min, math.max, table.sort, table.concat
local GetTime = GetTime

local PER_ROW = 5           -- points a tree needs for each row above a talent
local ANSWER = 6            -- seconds the server gets for its answer
local SETTLE = 2            -- seconds from its word about the specialization until something is learned by itself
local SPECS = 5             -- so many specializations has a character at most
local GREEN, RED, GRAY = "|cff40ff40", "|cffff6060", "|cff909090"

local EMPTY = "Choose your talents in the talent calculator on project-ebonhold.com, copy the address of that page and "
  .. "paste it above. Every specialization has a build of its own."
local REFUSED = {           -- why the server did not take a plan
  combat = "You cannot take back talents in combat.",
  points = "You do not have enough talent points for it.",
  learn = "Some points could not be learned, they are free again.",
}

local character, class
local trees                 -- [tab] = { name, list = its talents in the order of the link }
local builds = {}           -- [code] = the build it stands for
local last, confirmed       -- the specialization as the server's UI has it, and as the server itself has said
local hears = false         -- whether the server says it at all
local settled = 0           -- when that is long enough ago
local tried                 -- the free points nothing could be learned with
local waiting               -- { free, text, till }: what was learned just now, until the client knows it
local asked = false         -- true from a plan until the server's answer
local loaded                -- the code of a setup that was loaded just now: its free points are still to be learned
local view

local function group() return GetActiveTalentGroup(false, false) or 1 end

local function unspent() return GetUnspentTalentPoints(false, false, group()) or 0 end

local function points(n) return BE.Count(n, "point") end

-- ------------------------------------------------------ specialization --

local function spec()
  local module = ProjectEbonhold.Spec
  if type(module) ~= "table" or type(module.GetSelectedSpec) ~= "function" then return 1 end
  return module.GetSelectedSpec()
end

local function specName(number)
  local module = ProjectEbonhold.Spec
  return type(module) == "table" and module.GetSpecName and module.GetSpecName(number) or "Specialization " .. number
end

-- Whether what the client shows are the talents of that specialization.
local function isSure()
  local number = spec()
  return number ~= nil and number == confirmed
end

T.Spec, T.IsSure = spec, isSure          -- for ActionBars.lua: each specialization has bars of its own

-- What is saved for the active one: { code, first = the tree that comes first }.
local function saved(create)
  local number, own = spec(), BE.db.talents[character]
  if not number then return nil end
  if create then
    own = own or {}
    own[number] = own[number] or {}
    BE.db.talents[character] = own
  end
  return own and own[number]
end

-- --------------------------------------------------------------- trees --

-- Read once: only the ranks in them change.
local function readTrees()
  if trees then return trees end
  local which, found = group(), {}
  for tab = 1, GetNumTalentTabs(false, false) or 0 do
    local list, at = {}, {}
    for index = 1, GetNumTalents(tab, false, false) or 0 do
      local name, icon, row, column, _, most = GetTalentInfo(tab, index, false, false, which)
      if name then
        local node = { key = tab * 100 + index, tab = tab, index = index, name = name, icon = icon,
          row = row, column = column, most = most }
        list[#list + 1] = node
        at[row * 10 + column] = node
      end
    end
    if #list == 0 then return nil end
    for _, node in ipairs(list) do
      local row, column = GetTalentPrereqs(tab, node.index, false, false, which)
      node.needs = row and at[row * 10 + column]
    end
    sort(list, function(a, b)
      if a.row ~= b.row then return a.row < b.row end
      return a.column < b.column
    end)
    found[tab] = { name = GetTalentTabInfo(tab, false, false, which) or "Tree " .. tab, list = list }
  end
  if #found > 0 then trees = found end
  return trees
end

-- fn(node) for every talent.
local function each(fn)
  for _, tree in ipairs(trees) do
    for _, node in ipairs(tree.list) do fn(node) end
  end
end

-- The number of the talent, by which the server knows it.
local function idOf(node)
  local link = GetTalentLink(node.tab, node.index, false, false, group())
  return link and link:match("talent:(%d+)")
end

-- ranks: [key of a talent] = rank, for every talent.
local function fits(node, ranks)
  if node.needs and ranks[node.needs.key] < node.needs.most then return false end
  local above = 0
  for _, other in ipairs(trees[node.tab].list) do
    if other.row >= node.row then break end
    above = above + ranks[other.key]
  end
  return above >= (node.row - 1) * PER_ROW
end

-- Puts free points into what the build still wants, one tree after the other, and changes ranks. steps: gets the talent
-- of every point, in the order they are learned. Returns the points that are left.
local function fill(build, order, ranks, free, steps)
  for _, tab in ipairs(order) do
    local again = true          -- a talent may need one further right in its row
    while again and free > 0 do
      again = false
      for _, node in ipairs(trees[tab].list) do
        while free > 0 and ranks[node.key] < (build.ranks[node.key] or 0) and fits(node, ranks) do
          ranks[node.key] = ranks[node.key] + 1
          free = free - 1
          again = true
          if steps then steps[#steps + 1] = node end
        end
      end
    end
  end
  return free
end

-- first: the tree the player wants to have first; then the one with the most points.
local function orderOf(build, first)
  local order = {}
  for tab = 1, #trees do order[tab] = tab end
  sort(order, function(a, b)
    if (a == first) ~= (b == first) then return a == first end
    if build.points[a] ~= build.points[b] then return build.points[a] > build.points[b] end
    return a < b
  end)
  return order
end

-- ---------------------------------------------------------------- link --

-- The t of a link -> { ranks, points = of each tree, total, stuck = points the trees do not allow }, or nil and why not.
local function decode(code)
  if builds[code] then return builds[code] end
  if not readTrees() then return nil, "The game does not know your talents yet. Try again in a moment." end
  local build = { ranks = {}, points = {}, total = 0 }
  for tab = 1, #trees do build.points[tab] = 0 end
  local tab = 0
  for digits in (code .. "-"):gmatch("(%d*)%-") do
    tab = tab + 1
    for i = 1, #digits do
      local rank = tonumber(digits:sub(i, i))
      if rank > 0 then
        local node = trees[tab] and trees[tab].list[i]
        if not node or rank > node.most then
          return nil, "This link does not fit your talent trees. Is it for another class?"
        end
        build.ranks[node.key] = rank
        build.points[tab] = build.points[tab] + rank
        build.total = build.total + rank
      end
    end
  end
  if build.total == 0 then return nil, "There are no talents in this link." end
  local ranks = {}
  each(function(node) ranks[node.key] = 0 end)
  build.stuck = fill(build, orderOf(build), ranks, build.total)
  builds[code] = build
  return build
end

-- What the player has pasted -> its code, or nil and why not.
local function parse(text)
  local code = text:match("[?&;]t=([%d%-]+)") or text:match("^%d*%-[%d%-]*$")
  if not code then return nil, "This is no link of the talent calculator: it has to have a \"t=\" with numbers in it." end
  local who = text:match("[?&;]c=([^&#]+)")
  who = who and who:gsub("%A", ""):upper()
  if who and who ~= class and RAID_CLASS_COLORS[who] then
    local names = LOCALIZED_CLASS_NAMES_MALE
    return nil, format("This link is for another class: %s.", names and names[who] or who)
  end
  local build, why = decode(code)
  if not build then return nil, why end
  return code
end

-- --------------------------------------------------------------- state --

-- The points that come free when those the build does not want are taken back, and where they go. What fits stays, unless
-- it cannot stand without the others.
local function rebuild(state)
  local build, zero = state.build, {}
  local goal, total, kept = {}, state.free, 0
  each(function(node)
    local rank = state.ranks[node.key]
    goal[node.key] = min(rank, build.ranks[node.key] or 0)
    zero[node.key] = 0
    total, kept = total + rank, kept + goal[node.key]
  end)
  fill(build, state.order, goal, total - kept)
  local allowed = true
  each(function(node) allowed = allowed and (goal[node.key] == 0 or fits(node, goal)) end)
  if not allowed then
    goal = zero
    fill(build, state.order, goal, total)
  end

  local change = { spec = spec(), back = 0, add = 0, parts = {} }
  each(function(node)
    local more = goal[node.key] - state.ranks[node.key]
    if more == 0 or not change then return end
    local id = idOf(node)
    if not id then change = nil return end
    change.parts[#change.parts + 1] = id .. ":" .. goal[node.key]
    change.back, change.add = change.back + max(0, -more), change.add + max(0, more)
  end)
  return change
end

-- What is learned of the build and what a click would do now; nil without a build.
local function look()
  local entry = saved()
  local build = entry and entry.code and decode(entry.code)
  if not build then return nil end
  local which = group()
  local state = { build = build, order = orderOf(build, entry.first), ranks = {}, free = unspent(),
    have = 0, wrong = 0, steps = {}, now = {} }
  local goal = {}
  each(function(node)
    local _, _, _, _, rank = GetTalentInfo(node.tab, node.index, false, false, which)
    rank = rank or 0
    local want = build.ranks[node.key] or 0
    state.ranks[node.key], goal[node.key] = rank, rank
    state.have, state.wrong = state.have + min(rank, want), state.wrong + max(0, rank - want)
  end)
  fill(build, state.order, goal, state.free, state.steps)
  for _, node in ipairs(state.steps) do state.now[node.key] = (state.now[node.key] or 0) + 1 end
  if state.wrong > 0 and type(ProjectEbonhold.CS) == "table" and ProjectEbonhold.CS.REQUEST_APPLY_TALENT_PLAN then
    state.change = rebuild(state)
  end
  return state
end

-- "Conviction 3/5, Crusade 1/3", or only how many when these are too many talents for one line.
local function describe(state, most)
  local names, seen = {}, {}
  for _, node in ipairs(state.steps) do
    if not seen[node.key] then
      seen[node.key] = true
      names[#names + 1] = format("%s %d/%d", node.name, state.ranks[node.key] + state.now[node.key], node.most)
    end
  end
  if #names > most then return points(#state.steps) .. " in " .. #names .. " talents" end
  return concat(names, ", ")
end

-- --------------------------------------------------------------- learn --

-- Everything the free points are good for, in one go. Returns whether something was asked of the server.
local function learn(state)
  if #state.steps == 0 or asked then return false end
  local which = group()
  ResetGroupPreviewTalentPoints(false, which)
  for _, node in ipairs(state.steps) do AddPreviewTalentPoints(node.tab, node.index, 1, false, which) end
  if (GetGroupPreviewTalentPointsSpent(false, which) or 0) == 0 then return false end
  waiting = { free = state.free, text = "Talents learned: " .. describe(state, 4) .. ".", till = GetTime() + ANSWER }
  LearnPreviewTalents(false)
  return true
end

local function auto()
  local entry = saved()
  local wanted = entry and entry.code and (entry.code == loaded or BE.Always.Is("talents"))
  if not wanted or asked or not isSure() then return end
  local rest = settled - GetTime()
  if rest > 0 then return BE.After("talents.auto", rest + 0.1, auto) end
  if EbonholdTalentFrame and EbonholdTalentFrame:IsShown() then return end       -- goes on when it is closed
  loaded = nil
  local free = unspent()
  if free == 0 or free == tried then return end
  tried = free
  local state = look()
  if state then learn(state) end
end

-- Something the player has set is another one now.
local function changed()
  tried = nil
  BE.Once("talents.auto", 0.3, auto)
  T.Refresh()
end

-- ------------------------------------------------------ export and import --

-- What is learned now, written like the link of the talent calculator.
local function learnedCode()
  if not readTrees() then return nil end
  local which, rows, total = group(), {}, 0
  for tab, tree in ipairs(trees) do
    local digits = {}
    for i, node in ipairs(tree.list) do
      digits[i] = select(5, GetTalentInfo(node.tab, node.index, false, false, which)) or 0
      total = total + digits[i]
    end
    rows[tab] = concat(digits):gsub("0+$", "")
  end
  return total > 0 and concat(rows, "-") or nil
end

local function inWords(build) return format("%s, %s", concat(build.points, " / "), points(build.total)) end

local asLearned = false      -- what is exported: false = the saved build, if there is one; true = what is learned now
local sources = {}

local function listSources()
  local entry = saved()
  wipe(sources)
  if entry and entry.code then sources[1] = { false, "the saved build" } end
  sources[#sources + 1] = { true, "as they are now" }
end

-- The button for that on the pages of ShareBuild.lua. changed() runs after the player has chosen.
function T.NewSource(page, changed)
  listSources()
  local choice = UI.Choice(page, "Talents: ", 0, sources, function() return asLearned end, function(value)
    asLearned = value
    changed()
  end, "What \"Export\", \"Save as template\" and \"Update template\" take: the build you have saved on the page \"Talents\" for "
    .. "this specialization, like a link, or the talents you have learned right now. Points that are still free are not in those.")
  local sync = choice.Sync
  function choice:Sync()
    listSources()
    sync(self)
  end
  return choice
end

-- For ShareBuild.lua: the build of this specialization, or what is learned if the player wants that or there is none. That
-- depends on the level, which is the third value.
-- who: another character of this class; only a build it has saved, that of its first specialization with one.
local function write(who)
  local entry = saved()
  if who then
    entry = nil
    for number = 1, SPECS do
      local other = BE.db.talents[who] and BE.db.talents[who][number]
      if not entry and other and other.code then entry = other end
    end
    if not entry then return nil, "no build." end
  elseif asLearned then
    entry = nil
  end
  local code = entry and entry.code or learnedCode()
  if not code then return nil, asLearned and "nothing is learned." or "no build, and nothing is learned." end
  local build, why = decode(code)
  if not build then return nil, why end
  if entry and entry.code then return code .. "," .. (entry.first or ""), "the build, " .. inWords(build) end
  return code .. ",", "as you have learned them, " .. inWords(build), true
end

local function read(piece, who)
  if who ~= class then return nil, BE.Share.OtherClass(who) end
  local code, first = piece:match("^([%d%-]+),(%d?)$")
  if not code then return nil, "This part cannot be read." end
  local build, why = decode(code)
  if not build then return nil, why, trees == nil end
  local number = spec()
  if not number then return nil, "The server has not said yet which specialization is active. Try again in a moment.", true end
  local entry, free = saved(), unspent()
  return { code = code, first = trees[tonumber(first)] and tonumber(first), text = inWords(build),
    effect = format("Becomes the talent build of %s%s. %s It takes none back.", specName(number),
      entry and entry.code and entry.code ~= code and ", instead of the one you have" or "", free > 0
      and format("Learns your %s by it right away.", BE.Count(free, "free point")) or "You have no free points right now.") }
end

BE.Share.Add({ key = "talents", name = "Talents", icon = "Interface\\Icons\\Ability_Marksmanship", write = write, read = read,
  tip = "The talents of the active specialization: the build you have saved, or what you have learned. \"Talents:\" below "
    .. "chooses which. Without a build it takes what you have learned.",
  take = function(data)
    local entry = saved(true)
    entry.code, entry.first = data.code, data.first
    loaded = data.code
    changed()
  end })

-- -------------------------------------------------------------- change --

StaticPopupDialogs["BETTEREBON_TALENTS_CLEAR"] = {
  text = "Forget the talent build of %s?\n\nThe talents you have learned stay.",
  button1 = YES, button2 = NO,
  OnAccept = function(_, number)
    local own = BE.db.talents[character]
    if own then own[number] = nil end
    changed()
  end,
  timeout = 0, whileDead = 1, hideOnEscape = 1,
}

StaticPopupDialogs["BETTEREBON_TALENTS"] = {
  text = "Change your talents to the build?\n\n%s\n%s",
  button1 = YES, button2 = NO,
  OnAccept = function(_, change)
    if asked then return end
    if change.spec ~= spec() or not isSure() then
      return BE.Print("Your specialization has changed meanwhile, so nothing was done.")
    end
    if UnitAffectingCombat("player") then return BE.Print(REFUSED.combat) end
    asked = change
    BE.After("talents.answer", ANSWER, function()
      asked = false
      BE.Print("The server did not answer, your talents are as before.")
      T.Refresh()
    end)
    ProjectEbonhold.sendToServer(ProjectEbonhold.CS.REQUEST_APPLY_TALENT_PLAN, concat(change.parts, ","))
    T.Refresh()
  end,
  timeout = 0, whileDead = 1, hideOnEscape = 1, showAlert = 1,
}

-- "OK" or "FAIL,reason,talent"
local function onAnswer(body)
  if not asked then return end                   -- the answer to the server's own window
  local change = asked
  asked = false
  BE.Cancel("talents.answer")
  local reason = body:match("^FAIL,(%a+)")
  if reason then
    BE.Print("The server did not change your talents. " .. (REFUSED[reason] or "It does not allow this build."))
  else
    BE.Print(format("Your talents follow the build now: %s taken back, %s learned.", points(change.back),
      points(change.add)))
  end
  changed()
end

-- ---------------------------------------------------------------- page --

local function showTip(self)
  local item = self.item
  if not item or item.header then return end
  local node = item.node
  GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
  GameTooltip:SetTalent(node.tab, node.index, false, false, group())
  GameTooltip:AddLine(" ")
  GameTooltip:AddDoubleLine("In the build", format("%d / %d", item.want, node.most), 1, 0.82, 0, 1, 1, 1)
  GameTooltip:AddDoubleLine("Learned", format("%d / %d", item.have, node.most), 1, 0.82, 0, 1, 1, 1)
  GameTooltip:Show()
end

local function createRow(row)
  UI.ItemRow(row)
  row:SetScript("OnEnter", showTip)
  row:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

local function updateRow(row, item)
  if UI.FillItemRow(row, item) then return end
  row.icon:SetTexture(item.node.icon)
  row.icon:SetDesaturated(item.have == 0)
  row.name:SetText(item.color .. item.node.name .. "|r")
  row.count:SetText(format("%s%d / %d|r", item.color, item.have, item.want))
  row.price:SetText(item.now and format("%s+%d now|r", GREEN, item.now) or "")
end

-- The rows of the list: what is in the way, then the trees in the order they are learned.
local function collect(state)
  local rows, build = {}, state.build
  if state.wrong > 0 then
    rows[1] = { header = "Not in the build: " .. points(state.wrong) }
    each(function(node)
      local have, want = state.ranks[node.key], build.ranks[node.key] or 0
      if have > want then
        rows[#rows + 1] = { node = node, have = have, want = want, color = RED,
          note = trees[node.tab].name .. (want > 0 and ", more than the build wants" or "") }
      end
    end)
  end
  for _, tab in ipairs(state.order) do
    if build.points[tab] > 0 then
      local head, sum = {}, 0
      rows[#rows + 1] = head
      for _, node in ipairs(trees[tab].list) do
        local have, want = state.ranks[node.key], build.ranks[node.key] or 0
        sum = sum + min(have, want)
        if want > 0 and have <= want then
          local note = "Learned"
          if have < want then note = "Row " .. node.row .. (node.needs and ", after " .. node.needs.name or "") end
          rows[#rows + 1] = { node = node, have = have, want = want, now = state.now[node.key], note = note,
            color = have == want and GREEN or have > 0 and "|cffffffff" or GRAY }
        end
      end
      head.header = format("%s: %d of %d", trees[tab].name, sum, build.points[tab])
    end
  end
  return rows
end

local function summary(state)
  local build = state.build
  local text = format("%s: %s, %s. You have learned %d of them and have %s free.", specName(spec()),
    concat(build.points, " / "), points(build.total), state.have, points(state.free))
  if asked then
    text = text .. "\nWaiting for the server."
  elseif not isSure() then
    text = text .. "\nWaiting for the server to say which specialization is active."
  elseif state.wrong > 0 then
    text = format("%s\n%s%s in talents the build does not want.|r %s", text, RED, points(state.wrong), state.change
      and "\"Change to build\" takes them back, it asks before." or "Take them back in the talent window.")
  elseif state.have == build.total then
    text = text .. "\n" .. GREEN .. "You have every talent of it.|r"
  elseif #state.steps > 0 then
    text = format("%s\n%s%s can be learned now.|r", text, GREEN, points(#state.steps))
  else
    text = text .. "\nThe rest follows with your next talent points."
  end
  if build.stuck > 0 then
    text = format("%s\n%sThe rules of the trees do not allow %s of the build.|r", text, RED, points(build.stuck))
  end
  return text
end

function T.Refresh()
  BE.Twink.Refresh("talents")
  if view and view:IsVisible() then view:Refresh() end
end

-- What the button of the page and that of the Twink helper do: learn, or ask whether to take points back.
local function press()
  local state = look()            -- as it is now, not as it was painted
  if state and isSure() and not asked then
    local change = state.change
    if change then
      StaticPopup_Show("BETTEREBON_TALENTS", points(change.back) .. " taken back", points(change.add) .. " learned",
        change)
    elseif not learn(state) then
      BE.Print("The game does not take these talent points now.")
    end
  end
  T.Refresh()
end

function T.BuildPage(parent, top)
  local page = UI.Page(parent, top)
  local failed, state, box

  box = UI.PasteBox(page, "Paste a link of the talent calculator", "talents.code", function(text)
    failed = nil
    if text ~= "" then
      local code, why = parse(text)
      local entry = code and saved(true)
      if entry then
        entry.code = code
        box:SetText("")
        box:ClearFocus()
        return changed()
      end
      failed = why or "The server has not said yet which specialization is active. Try again in a moment."
    end
    page:Refresh()
  end)
  page:Put(box, max(1, page.columns - 2))
  UI.Tip(page:Put(UI.Button(page, "Open talents", 0, function() ToggleTalentFrame() end)), "Open talents",
    "The talent window of the server.", "Click: show or hide it")
  local clear = page:Put(UI.Button(page, "Clear build", 0, function()
    local number = spec()
    if number then StaticPopup_Show("BETTEREBON_TALENTS_CLEAR", specName(number), nil, number) end
  end))
  UI.Tip(clear, "Clear build", "Forgets the build of this specialization. The talents you have learned stay.",
    "Click: forget it, it asks before")

  local button = page:Put(UI.Button(page, "", 0, press))
  function button:tipMore()
    if state and not state.change and #state.steps > 0 then
      GameTooltip:AddLine("Now: " .. describe(state, 12) .. ".", 1, 0.82, 0, true)
    end
  end
  local choices = { { 0, "most points" } }
  for tab, tree in ipairs(readTrees() or {}) do choices[#choices + 1] = { tab, tree.name } end
  page:Put(UI.Choice(page, "First: ", 0, choices,
    function() return (saved() or {}).first or 0 end,
    function(value)
      local entry = saved(true)
      if entry then entry.first = value ~= 0 and value or nil end
      changed()
    end,
    "Which tree gets your points first, until it has all the build wants there. Each tree is learned from top to bottom."))
  page:Put(UI.Check(page, "Always on: learn new points by itself",
    function() return BE.Always.Is("talents") end,
    function(on) BE.Always.Set("talents", on) end,
    "Learns every free point by the build, now and with every level, without a click. It never takes a point back, and it "
    .. "waits while the talent window is open. It stays on for this character until you uncheck it, for every "
    .. "specialization that has a build.\n\n/be always turns it on or off, too." .. BE.Always.RISK))
  local status = page:Status(3)
  local list = page:Fill(UI.List(page, 34, createRow, updateRow))

  function page:Refresh()
    self:Sync()
    state = look()
    local free = state ~= nil and isSure() and not asked
    if state and state.change then
      button:SetLabel("Change to build")
      button:SetActive(free)
      UI.Tip(button, "Change to build", format("Takes back %s and learns %s, in one go and without a reset. It asks "
        .. "before.", points(state.change.back), points(state.change.add)), "Click: change your talents")
    else
      local count = state and #state.steps or 0
      button:SetLabel(count > 0 and "Learn " .. points(count) or "Learn")
      button:SetActive(free and count > 0)
      UI.Tip(button, "Learn", "Puts all free talent points into what the build still wants.", "Click: learn them")
    end
    local entry = saved()
    clear:SetActive(entry ~= nil and entry.code ~= nil)
    box.hint:SetText(state and "Build saved, paste another one" or "Paste a link of the talent calculator")
    list:SetData(state and collect(state) or {}, true, EMPTY)
    local why = failed
    -- a saved build that cannot be read: the trees have changed
    if not state and not why and entry and entry.code then why = select(2, decode(entry.code)) end
    status:SetText(why and RED .. why .. "|r" or state and summary(state) or "")
  end
  page:SetScript("OnShow", page.Refresh)
  view = page
  return page
end

-- --------------------------------------------------------------- start --

-- For the switch of AlwaysOn.lua: what it does with the talents now.
local function status()
  local number = spec()
  if not number or not isSure() then return "waits for the server to say which specialization is active." end
  local state = look()
  if not state then return "no build for " .. specName(number) .. " yet. Paste a link: /be talents" end
  local done = format("%d of %s learned", state.have, points(state.build.total))
  if state.have == state.build.total then return done .. ", complete." end
  if state.wrong > 0 then
    return format("%s. %s in talents the build does not want: /be talents takes them back.", done, points(state.wrong))
  end
  return done .. ", the next ones as soon as you have points."
end

BE.Always.Add({ key = "talents", name = "Talents", changed = changed, status = status })

-- For Twink.lua.
local function lookShort()
  if asked or not spec() or not isSure() then
    return { text = "Waiting for the server", more = "The server has not said yet which specialization is active." }
  end
  local state = look()
  if not state then
    return { text = "No build yet", more = "There is no talent build for " .. specName(spec()) .. " yet. Paste a link of the "
      .. "talent calculator, or take over the setup of another character.", label = "Paste link",
      hint = "open the page for it", run = function() BE.OpenPage("talents") end }
  end
  local item = { text = format("%d of %s", state.have, points(state.build.total)), more = summary(state) }
  if state.change then
    item.text = points(state.wrong) .. " not in the build"
    item.label, item.run, item.hint = "Change", press, "take them back, it asks before"
  elseif #state.steps > 0 then
    item.label, item.run, item.now, item.hint = "Learn " .. #state.steps, press, true, "learn them"
    item.more = "Now: " .. describe(state, 12) .. "."
  elseif state.have == state.build.total then
    item.text, item.done = "All " .. points(state.build.total) .. " are in", true
  end
  return item
end

BE.Twink.Add({ key = "talents", name = "Talents", icon = "Interface\\Icons\\Ability_Marksmanship", page = "talents",
  about = "Your talent points, by the build you have pasted.", look = lookShort,
  events = { "PLAYER_TALENT_UPDATE", "CHARACTER_POINTS_CHANGED", "PLAYER_LEVEL_UP" },
  auto = { get = function() return BE.Always.Is("talents") end, set = function(on) BE.Always.Set("talents", on) end,
    tip = "Puts every new point into your build. It never takes one back." } })

local function onTalents()
  local free = unspent()
  if free ~= tried then tried = nil end
  if waiting then
    if free < waiting.free then BE.Print(waiting.text) end
    if free < waiting.free or GetTime() > waiting.till then waiting = nil end
  end
  BE.Once("talents.auto", 0.5, auto)
  BE.Once("talents.page", 0.2, T.Refresh)
end

-- The server's UI has another specialization, or a name of one was changed.
local function onSpec(number)
  if number ~= last then
    last, tried, waiting, loaded = number, nil, nil, nil
    confirmed = not hears and number or nil
    -- the server says it by itself once it has changed it; if not, we ask
    if hears then BE.After("talents.spec", 3, ProjectEbonhold.SpecService.RequestCurrentSpec) end
  end
  T.Refresh()
end

local function onSpecSaid(body)
  confirmed = tonumber(body)
  settled = GetTime() + SETTLE
  BE.Cancel("talents.spec")
  BE.Once("talents.auto", SETTLE + 0.1, auto)
  BE.Once("talents.page", 0.2, T.Refresh)
  BE.Once("bars.settled", 0.2, BE.Bars.Settled)
end

BE.OnReady(function()
  character = BE.me
  class = select(2, UnitClass("player"))
  local module, service = ProjectEbonhold.Spec, ProjectEbonhold.SpecService
  last = spec()
  confirmed = last
  if type(module) == "table" and type(module.AddListener) == "function" then
    hears = type(service) == "table" and type(service.RequestCurrentSpec) == "function"
      and BE.OnServer("SEND_PLAYER_SPEC_INDEX", onSpecSaid)
    module.AddListener(function(number) BE.Safe(onSpec, number) end)
  end
  BE.OnServer("SEND_TALENT_PLAN_RESULT", onAnswer)
  BE.On("PLAYER_TALENT_UPDATE", onTalents)
  BE.On("CHARACTER_POINTS_CHANGED", onTalents)
  if EbonholdTalentFrame then
    EbonholdTalentFrame:HookScript("OnHide", function() BE.Once("talents.auto", 0.5, auto) end)
  end
end)
