-- BetterEbon - Export / Import: the setup of a character as one code, for another character or somebody else, or kept as a
-- template for all characters of the account.
--
-- What can be in it are the parts that add themselves here with X.Add(): the echo build (EchoBuild.lua), which echoes come
-- up most and are to be banished (EchoDraws.lua), the talent build (TalentBuild.lua), the wishlist for affixes
-- (AffixPlan.lua), the waystones of the Toolbelt (Waystones.lua) and the bars (ActionBars.lua). Each writes and reads its own
-- piece; this file only puts them together, and has the pages for it.
--
-- The body is "CLASS:key=piece:key=piece". A piece may not have ":" in it: X.Escape() takes care of that. The code is
-- "BEX1:" .. a checksum of the body .. the body made shorter by pack() .. "=", all of it in the letters of Base64. So nothing in
-- it breaks in a chat or a forum, and a code that was cut off or changed is noticed. A template is such a code with a name.
--
-- Nothing is imported before the click, and the list says before it what each part will do. The code can be from anybody, so
-- a part checks everything it reads.
--
-- The setup of a new character (Setup.lua) shows the same page for importing. X.From() reads the parts of another character
-- of the account without a code. The tab "Setups" of the small window at the side (SideWindow.lua) loads a template or another
-- character again with one click; making a code or a template is only on the page.

local _, BE = ...
local UI = BE.UI
local X = {}
BE.Share = X

local ipairs, pairs, next, select, tonumber, type = ipairs, pairs, next, select, tonumber, type
local format, gsub, sub, byte, char = string.format, string.gsub, string.sub, string.byte, string.char
local concat, floor, min, max = table.concat, math.floor, math.min, math.max

local HEAD = "BEX1"
local GREEN, RED, GRAY = "|cff40ff40", "|cffff6060", "|cff909090"
local ORDER = { "echoes", "bans", "talents", "affixes", "ways", "bars" }      -- the bars at the end: they ask a question
local EMPTY = "Paste a code above, or choose a template or one of your characters. You see here what is in it before anything "
  .. "changes."
local NAME = 40             -- letters of the name of a template
local WORDS = 4096          -- pack() knows at most: as many as two letters of Base64 can tell apart
local MOST = 200000         -- letters of a body. More is no setup but somebody's joke
local TRIES, AGAIN = 5, 2   -- how often a part that cannot be read yet is tried again, and after how many seconds

-- { key, name, icon, tip,
--   write(who) -> its piece and what that is in words, or nil and why there is none. who: another character of this class,
--     nil for the one that is played,
--   read(piece, class it was exported by) -> data with text = what is in it, effect = what importing it does and maybe
--     warning; or nil and why it cannot be used,
--   from(who) -> data of another character, for a part that does not need the way through a piece,
--   take(data) }
local parts = {}

function X.Add(part) parts[part.key] = part end

-- ----------------------------------------------------------------- code --

local LETTER, VALUE = {}, {}            -- [0 to 63] = a letter of Base64, and the other way around by its byte
do
  local all = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
  for i = 1, #all do
    LETTER[i - 1] = sub(all, i, i)
    VALUE[byte(all, i)] = i - 1
  end
end

-- A number below WORDS as two letters.
local function pair(number) return LETTER[floor(number / 64)] .. LETTER[number % 64] end

-- Four letters that are others as soon as anything in the text is.
local function sumOf(text)
  local sum = 5381
  for i = 1, #text do sum = (sum * 33 + byte(text, i)) % 16777216 end
  return pair(floor(sum / 4096)) .. pair(sum % 4096)
end

-- LZW: what has come up before is one word, and each word is two letters. Both sides build the same list of words on the way.
local function pack(text)
  local words, size, out, run = {}, 256, {}, ""
  for i = 0, 255 do words[char(i)] = i end
  for i = 1, #text do
    local letter = sub(text, i, i)
    local longer = run .. letter
    if words[longer] then
      run = longer
    else
      out[#out + 1] = pair(words[run])
      if size < WORDS then words[longer], size = size, size + 1 end
      run = letter
    end
  end
  if run ~= "" then out[#out + 1] = pair(words[run]) end
  return concat(out)
end

-- nil for a code that pack() cannot have made.
local function unpackCode(code)
  local words, size, out, length, before = {}, 256, {}, 0, nil
  for i = 0, 255 do words[i] = char(i) end
  for i = 1, #code, 2 do
    local high, low = VALUE[byte(code, i)], VALUE[byte(code, i + 1) or 0]
    if not high or not low then return nil end
    local number = high * 64 + low
    local word = words[number]
    if not word then                    -- the one that is only made in this step
      if number ~= size or not before then return nil end
      word = before .. sub(before, 1, 1)
    end
    length = length + #word
    if length > MOST then return nil end
    out[#out + 1] = word
    if before and size < WORDS then words[size], size = before .. sub(word, 1, 1), size + 1 end
    before = word
  end
  return concat(out)
end

local lastCode, lastBody                -- a page asks for the same one again and again

local function bodyOf(code)
  if code ~= lastCode then
    local body = unpackCode(sub(code, 5))
    lastCode, lastBody = code, body and sumOf(body) == sub(code, 1, 4) and body or nil
  end
  return lastBody
end

function X.Escape(text)
  return (gsub(text, "[^%w_%-%.]", function(letter) return format("%%%02X", letter:byte()) end))
end

function X.Unescape(text)
  text = gsub(text, "%%(%x%x)", function(code) return string.char(tonumber(code, 16)) end)
  return (gsub(text, "[%z\1-\9\11-\31]", ""))              -- of these only the new line of a macro makes sense
end

-- A name out of a text of somebody else: it must not bring colors, icons or links of its own.
function X.Plain(text) return BE.Trim(gsub(gsub(text, "|", ""), "\n", " ")) end

-- "All of this cannot be used: it is for another class."
function X.OtherClass(class)
  local names = LOCALIZED_CLASS_NAMES_MALE
  return "It is for another class: " .. (names and names[class] or class) .. "."
end

local function write()
  local pieces, class = {}, select(2, UnitClass("player"))
  for _, key in ipairs(ORDER) do
    local piece = BE.db.share[key] and parts[key].write()
    if piece then pieces[#pieces + 1] = key .. "=" .. piece end
  end
  if #pieces == 0 then return nil end
  local body = class .. ":" .. concat(pieces, ":")
  return HEAD .. ":" .. sumOf(body) .. pack(body) .. "="
end

-- What the player has pasted -> { [key] = { part, data or why } }, or nil and why not.
local function read(text)
  text = gsub(text, "%s", "")
  local code = text:match(HEAD .. ":([%w%+/]+)=")
  if not code then
    if text:find(HEAD, 1, true) then return nil, "The end of this code is missing. Copy all of it once more." end
    return nil, "This is no code of \"Export\": one begins with \"" .. HEAD .. ":\". Links of the website and codes of the Echo "
      .. "Journal go on the pages \"Talents\" and \"Echo Build\"."
  end
  local class, pieces = (bodyOf(code) or ""):match("^(%u+)(:.+)$")
  if not class or not RAID_CLASS_COLORS[class] then
    return nil, "A part of this code is missing or damaged. Copy all of it once more."
  end
  local found, any = {}, false
  for key, piece in pieces:gmatch(":(%l+)=([^:]*)") do
    local part = parts[key]
    if part and not found[key] then
      local data, why = part.read(piece, class)
      found[key], any = { part = part, data = data, why = why }, true
    end
  end
  if not any then return nil, "There is nothing in this code that can be imported." end
  return found
end

-- The same for what another character of this class has: only what there is, or nil if that is nothing.
function X.From(who)
  local found, class = {}, select(2, UnitClass("player"))
  for _, key in ipairs(ORDER) do
    local part = parts[key]
    local data, why
    if part.from then
      data = part.from(who)
    else
      local piece = part.write(who)
      if piece then data, why = part.read(piece, class) end
    end
    if data or why then found[key] = { part = part, data = data, why = why } end
  end
  return next(found) and found or nil
end

-- Takes over what was found, without the parts in skipped. from: see listSources(). Returns the names of the parts, or nil if
-- there was nothing to take.
local function take(found, from, skipped)
  local names = {}
  for _, key in ipairs(ORDER) do
    local item = found and found[key]
    if item and item.data and not (skipped and skipped[key]) and BE.Safe(item.part.take, item.data) then
      names[#names + 1] = item.part.name
    end
  end
  if #names == 0 then return nil end
  if type(from) == "table" then BE.db.share.taken[BE.me] = { name = from.name, at = time() } end
  return concat(names, ", ")
end

-- ----------------------------------------------------------------- list --

-- What was found, one row for each part; a click leaves one out. changed() runs after that.
local function newList(page, changed)
  local skipped, found = {}, nil         -- skipped: [key] = true, the player does not want this part

  local function createRow(row)
    UI.ItemRow(row)
    row.mark = UI.CheckMark(row)
    row.mark:SetPoint("RIGHT", -6, 0)
    row.mark:EnableMouse(false)
    row.count:ClearAllPoints()
    row.count:SetPoint("TOPRIGHT", -34, -3)            -- the texts end before the box
    row.price:ClearAllPoints()
    row.price:SetPoint("TOPRIGHT", -34, -19)
    row:SetScript("OnClick", function(self)
      local item = self.item
      if not item or not item.data then return end
      PlaySound("igMainMenuOptionCheckBoxOn")
      skipped[item.part.key] = not skipped[item.part.key] or nil
      changed()
    end)
    row:SetScript("OnEnter", function(self)
      local item = self.item
      if not item then return end
      GameTooltip:SetOwner(self, "ANCHOR_CURSOR")
      GameTooltip:SetText(item.part.name, 1, 0.82, 0)
      GameTooltip:AddLine(item.data and item.data.text or item.why, 1, 1, 1, true)
      if item.data then
        GameTooltip:AddLine(item.data.effect, 1, 1, 1, true)
        if item.data.warning then GameTooltip:AddLine(item.data.warning, 1, 0.38, 0.38, true) end
        UI.Hint(skipped[item.part.key] and "Click: take it, too" or "Click: leave it out")
      end
      GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
  end

  local function updateRow(row, item)
    UI.FillItemRow(row, item)
    local data, use = item.data, item.data and not skipped[item.part.key]
    row.icon:SetTexture(item.part.icon)
    row.icon:SetDesaturated(not use)
    row.name:SetText(format("%s%s|r%s", use and "|cffffd100" or GRAY, item.part.name, data and ": " .. data.text or ""))
    row.note:SetText(not data and RED .. item.why .. "|r" or data.warning and RED .. data.warning .. "|r" or data.effect)
    row.count:SetText("")
    row.price:SetText("")
    UI.Show(row.mark, data ~= nil)
    row.mark:SetChecked(use and true or false)
  end

  local list = UI.List(page, 34, createRow, updateRow)

  -- new: from read() or X.From(). Returns whether there is something to take.
  function list:SetParts(new, empty)
    local rows, ready = {}, false
    found = new
    for _, key in ipairs(ORDER) do
      local item = found and found[key]
      if item then
        rows[#rows + 1] = item
        ready = ready or item.data ~= nil and not skipped[key]
      end
    end
    self:SetData(rows, true, empty)
    return ready
  end
  function list:TakeAll() wipe(skipped) end               -- for another text or another character

  -- Takes over what is checked. Returns the names of these parts, or nil without any.
  function list:Take(from) return take(found, from, skipped) end
  return list
end

-- ------------------------------------------------------------ templates --

local exports, imports = nil, {}        -- the pages, to bring them up to date

local function templates() return BE.db.share.list end

-- A template and its place in the list.
local function find(name)
  for i, template in ipairs(templates()) do
    if template.name == name then return template, i end
  end
end

local function keep(name, code)
  local _, place = find(name)
  templates()[place or #templates() + 1] = { name = name, class = select(2, UnitClass("player")), code = code, at = time() }
  if exports then exports:Kept(name) end
end

StaticPopupDialogs["BETTEREBON_SHARE_REPLACE"] = {
  text = "There is a template \"%s\" already.\n\nReplace it with the setup of this character?",
  button1 = YES, button2 = NO,
  OnAccept = function(_, data) keep(data.name, data.code) end,
  timeout = 0, whileDead = 1, hideOnEscape = 1,
}

StaticPopupDialogs["BETTEREBON_SHARE_DELETE"] = {
  text = "Delete the template \"%s\"?\n\nWhat your characters have taken from it stays.",
  button1 = YES, button2 = NO,
  OnAccept = function(_, name)
    local _, place = find(name)
    if place then table.remove(templates(), place) end
    for _, page in ipairs(imports) do page:Relist() end
  end,
  timeout = 0, whileDead = 1, hideOnEscape = 1,
}

-- -------------------------------------------------------------- export --

function X.BuildPage(parent, top)
  local page = UI.Page(parent, top)
  local own, note                        -- the code that was written, and what was done last
  local out, name

  local function forget()                -- the code is not what is chosen any more
    own, note = nil, nil
    out:SetText("")
    page:Refresh()
  end

  page:Heading("What is in it")
  for _, key in ipairs(ORDER) do
    local part = parts[key]
    page:Put(UI.Check(page, part.name, function() return BE.db.share[key] end, function(on)
      BE.db.share[key] = on
      forget()
    end, part.tip))
  end
  page:Put(BE.Bars.NewSource(page, forget))
  local contents = page:Status(#ORDER)

  page:Heading("As a code, for somebody else or another account")
  out = UI.EditBox(page, 0, "\"Export\" writes the code here", function(text)
    if text == "" then
      if own then forget() end
    elseif text ~= own then              -- it is only there to be copied
      out:SetText(own or "")
    end
  end)
  out:SetMaxLetters(0)
  page:Put(out, max(1, page.columns - 1))
  local export = page:Put(UI.Button(page, "Export", 0, function()
    own = write()
    note = own and "Copy the code with Ctrl+C."
    out:SetText(own or "")
    if own then
      out:SetFocus()
      out:HighlightText()
    end
    page:Refresh()
  end))
  UI.Tip(export, "Export", "Makes one code of everything that is checked above. Copy it with Ctrl+C, and paste it on the tab "
    .. "\"Import\" of another character or send it to somebody. Your macros are in it with all of their text if the bars are.",
    "Click: write the code")

  page:Heading("As a template, for all characters of this account")
  name = UI.EditBox(page, 0, "Name of the template", function() end)
  name:SetMaxLetters(NAME)
  page:Put(name, max(1, page.columns - 1))
  local save = page:Put(UI.Button(page, "Save as template", 0, function()
    local code, label = write(), X.Plain(name:GetText())
    if not code then return page:Refresh() end
    if label == "" then label = UnitName("player") end
    if find(label) then
      StaticPopup_Show("BETTEREBON_SHARE_REPLACE", label, nil, { name = label, code = code })
    else
      keep(label, code)
    end
  end))
  UI.Tip(save, "Save as template", "Keeps everything that is checked above, as it is now. Your other characters find it on the "
    .. "tab \"Import\", and a new one is asked about it. Without a name it gets that of this character.", "Click: save it")
  local status = page:Status()

  function page:Kept(label)
    note = format("Saved: \"%s\". It is on the tab \"Import\" of all your characters.", label)
    name:SetText("")
    name:ClearFocus()
    for _, other in ipairs(imports) do other:Relist() end
    if self:IsVisible() then self:Refresh() end
  end
  function page:Refresh()
    self:Sync()
    local lines, any = {}, false
    for _, key in ipairs(ORDER) do
      local part = parts[key]
      if BE.db.share[key] then
        local piece, text = part.write()
        any = any or piece ~= nil
        lines[#lines + 1] = format("%s: %s", part.name, piece and text or GRAY .. text .. "|r")
      end
    end
    contents:SetText(concat(lines, "\n"))
    export:SetActive(any)
    save:SetActive(any)
    status:SetText(note and GREEN .. note .. "|r" or not any and RED .. "There is nothing to export.|r" or "")
  end
  function page:OnClose() note = nil end
  exports = page
  return page
end

-- -------------------------------------------------------------- import --

-- Where a setup can come from, in this order: a pasted code, templates of this class, characters of this class with those of the
-- highest level first, templates of other classes. The value is false, the template, or the name of the character.
local function listSources(sources)
  wipe(sources)
  sources[1] = { false, "a pasted code" }
  local class, found, others = select(2, UnitClass("player")), {}, {}
  for _, template in ipairs(templates()) do
    if template.class == class then
      sources[#sources + 1] = { template, template.name .. " (template)" }
    else
      local names = LOCALIZED_CLASS_NAMES_MALE
      others[#others + 1] = { template, format("%s (template, %s)", template.name, names and names[template.class] or template.class) }
    end
  end
  for key, who in pairs(BE.Chars.All()) do
    if key ~= BE.me and who.class == class then
      local ok, has = BE.Safe(X.From, key)
      if ok and has then found[#found + 1] = { key, who.name or key, level = who.level or 0 } end
    end
  end
  table.sort(found, function(a, b)
    if a.level ~= b.level then return a.level > b.level end
    return a[1] < b[1]
  end)
  for _, source in ipairs(found) do sources[#sources + 1] = source end
  for _, source in ipairs(others) do sources[#sources + 1] = source end
  return found[1]
end

-- What there is in a source: { [key] = { part, data or why } }, or nil and why not.
local function look(from)
  if type(from) == "table" then return read(from.code) end
  return X.From(from)
end

local importPage                       -- the one of the window of /be

-- The page for it, also for Setup.lua. fresh: it begins with the character that has come farthest, not with an empty box.
function X.BuildImport(parent, top, fresh)
  local page = UI.Page(parent, top, 4)
  local timer = fresh and "setup" or "share"
  local sources, from, pasted, note, touched = {}, false, nil, nil, not fresh
  local box, list
  local listed, tries = false, 0
  sources[1] = { false, "a pasted code" }

  local function changed()
    note = nil
    list:TakeAll()
    page:Refresh()
  end
  local function chosen()                -- as it is now, not as it was painted
    if from then return look(from) end
    if pasted then return read(pasted) end
  end

  page:Put(UI.Choice(page, "From: ", 0, sources, function() return from end, function(value)
    from, touched = value, true
    changed()
  end, "A code that \"Export\" has written, a template you have saved, or another character of yours with the same class."))
  box = UI.PasteBox(page, "Paste a code of \"Export\"", timer .. ".code", function(text)
    if text == (pasted or "") then return end
    pasted = text ~= "" and text or nil
    if pasted then from, touched = false, true end
    changed()
  end)
  page:Put(box)
  local import = page:Put(UI.Button(page, "Import", 0, function()
    list:SetParts((chosen()))
    local names = list:Take(from)
    if not names then return page:Refresh() end
    note = "Imported: " .. names .. "."
    BE.Print(note)
    if pasted then
      pasted = nil
      box:SetText("")
      box:ClearFocus()
    end
    page:Refresh()
  end))
  UI.Tip(import, "Import", "Takes over every part that is checked in the list below, each does what its row says. The bars "
    .. "become a template of the page \"Action Bars\" first, and it asks before it puts them on yours.",
    "Click: import what is checked")
  local delete = page:Put(UI.Button(page, "Delete template", 0, function()
    if type(from) == "table" then StaticPopup_Show("BETTEREBON_SHARE_DELETE", from.name, nil, from.name) end
  end))
  UI.Tip(delete, "Delete template", "Takes the chosen template off the list. What your characters have taken from it stays.",
    "Click: delete it, it asks before")
  local status = page:Status(2)
  list = page:Fill(newList(page, function() page:Refresh() end))

  function page:Relist()
    listed = false
    if self:IsVisible() then self:Refresh() end
  end
  function page:Refresh()
    if not listed then
      listed, tries = true, 0
      local best = listSources(sources)
      if not touched and best then from = best[1] end
      local there = false
      for _, source in ipairs(sources) do there = there or source[1] == from end
      if not there then from = false end
    end
    self:Sync()
    local found, why = chosen()
    import:SetActive(list:SetParts(found, EMPTY))
    delete:SetActive(type(from) == "table")
    -- right after the login the server may not have sent everything yet that a part goes by
    for _, item in pairs(found or {}) do
      if item.why and tries < TRIES then
        tries = tries + 1
        BE.After(timer .. ".again", AGAIN, function() if page:IsVisible() then page:Refresh() end end)
        break
      end
    end
    status:SetText(why and RED .. why .. "|r" or note and GREEN .. note .. "|r"
      or found and "Click a row to leave that part out." or #sources == 1 and "No template yet, and none of your other "
        .. "characters of this class has a build. Paste a code, or go on: talents, echoes and bars each have a page of their own."
      or "")
  end
  function page:OnClose()
    note, listed = nil, false
    BE.Cancel(timer .. ".again")
    box:ClearFocus()
  end
  function page:Choose(value)            -- as if it was picked from the list
    from, touched = value, true
    changed()
  end
  imports[#imports + 1] = page
  if not fresh then importPage = page end
  return page
end

-- --------------------------------------------------------- side window --

-- What loading a source would do, part by part, in the tooltip of its button.
local function addParts(button)
  local found, why = look(button:GetParent().item[1])
  if why then GameTooltip:AddLine(why, 1, 0.38, 0.38, true) end
  for _, key in ipairs(ORDER) do
    local item = found and found[key]
    if item then
      GameTooltip:AddLine(" ")
      GameTooltip:AddLine(item.part.name .. (item.data and ": " .. item.data.text or ""), 1, 0.82, 0, true)
      if not item.data then
        GameTooltip:AddLine(item.why, 1, 0.38, 0.38, true)
      else
        GameTooltip:AddLine(item.data.effect, 1, 1, 1, true)
        if item.data.warning then GameTooltip:AddLine(item.data.warning, 1, 0.38, 0.38, true) end
      end
    end
  end
end

local SETUP, LEAST, MANY = 38, 3, 6        -- the height of a row, and how many the window has room for before it scrolls

local function buildSetups(window, top, bottom)
  local tab = CreateFrame("Frame", nil, window)
  tab:SetAllPoints()
  tab:Hide()
  local sources, own = {}, select(2, UnitClass("player"))
  local list = UI.List(tab, SETUP, function(row)
    row.name = UI.Text(row, "GameFontHighlight")
    row.name:SetPoint("TOPLEFT", 8, -5)
    row.name:SetPoint("RIGHT", -100, 0)
    row.name:SetHeight(14)
    row.note = UI.Text(row, "GameFontHighlightSmall")
    row.note:SetPoint("TOPLEFT", 8, -21)
    row.note:SetPoint("RIGHT", -100, 0)
    row.note:SetHeight(12)
    row.load = UI.Button(row, "Load", 82, function()
      local from = row.item[1]
      local found, why = look(from)
      local names = take(found, from)
      BE.Print(names and format("Loaded \"%s\": %s.", row.label, names) or why or "There is nothing in it that can be loaded.")
      tab:Relist()
    end)
    row.load:SetPoint("RIGHT", -4, 0)
    row.load.tipMore = addParts
    row:SetScript("OnClick", function(self)
      PlaySound("igMainMenuOptionCheckBoxOn")
      local from = self.item[1]
      BE.OpenPage("import")
      importPage:Choose(from)
    end)
    row:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:SetText(self.label, 1, 0.82, 0)
      GameTooltip:AddLine("On the page you can leave parts of it out before you take it.", 1, 1, 1, true)
      UI.Hint("Click: open it on the page \"Export / Import\"")
      GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
  end, function(row, source)
    local from, last = source[1], BE.db.share.taken[BE.me]
    local note
    if type(from) == "table" then
      note = GRAY .. "Template, saved " .. UI.Ago(from.at) .. "|r"
      if from.class ~= own then
        note = note .. GRAY .. ", of another class|r"
      elseif last and last.name == from.name then
        note = note .. (from.at > last.at and "  |cffffd100changed since you loaded it|r" or "  " .. GREEN .. "loaded|r")
      end
    else
      note = format("%sCharacter, level %d|r", GRAY, source.level)
    end
    row.label = type(from) == "table" and from.name or source[2]
    row.name:SetText(row.label)
    row.note:SetText(note)
    UI.Tip(row.load, "Load \"" .. row.label .. "\"", "Takes over all of it for this character. What you have there now is "
      .. "replaced, only your bars ask first.", "Click: load it")
  end)
  list:SetPoint("TOPLEFT", UI.PAD, -top)
  list:SetPoint("BOTTOMRIGHT", -UI.PAD, bottom)
  local make = UI.Text(tab, "GameFontDisableSmall")
  make:SetPoint("BOTTOMLEFT", UI.PAD, UI.FOOT + 5)
  make:SetText("You make templates on the page \"Export / Import\", the gear leads there.")

  function tab:Relist()
    if not self:IsVisible() then return end
    listSources(sources)
    table.remove(sources, 1)             -- the pasted code
    BE.Side.Fit("setups", max(LEAST, min(MANY, #sources)) * SETUP + 4)
    list:SetData(sources, true, "No template yet, and none of your other characters of this class has a build.")
  end
  tab:SetScript("OnShow", tab.Relist)
  imports[#imports + 1] = tab
  return tab
end

BE.Side.Add({ key = "setups", name = "Setups", title = "Load a setup", icon = "Interface\\Icons\\INV_Scroll_03",
  page = { "import", "Export / Import" }, build = buildSetups })
