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
-- character again with one click; making a code or a template is only on the page. Its tab "Templates" lists them all and does
-- the rest with them: update, rename, copy the code, delete.
--
-- A part that has templates of its own, like the bars, keeps them in step with ours: it hears of every save and update (kept), and
-- is told which template of ours it reads or takes a piece from.
--
-- Which talents and which bars go into a code or a template is chosen with the buttons of T.NewSource (TalentBuild.lua) and
-- B.NewSource (ActionBars.lua). They are on the tab "Export" and on "Templates" for "Update template", and say the same on both.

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
--   read(piece, class it was exported by, template) -> data with text = what is in it, effect = what importing it does and maybe
--     warning; or nil, why it cannot be used, and true if that is only because the server has not sent something yet,
--   from(who) -> data of another character, for a part that does not need the way through a piece,
--   gone(old piece, new piece) -> the names of what is only in the old one, or nil; not every part can tell,
--   kept(piece, template): a template was saved with this piece; only for a part that wants to know,
--   take(data, template) }
-- template: the one of ours the piece is from, nil for a pasted code or another character.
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

local function className(class)
  local names = LOCALIZED_CLASS_NAMES_MALE
  return names and names[class] or class
end

-- "All of this cannot be used: it is for another class."
function X.OtherClass(class) return "It is for another class: " .. className(class) .. "." end

-- Writes the setup of this character. only: { [key] = true } for each part to take, without it what is checked on the page. Returns
-- the code, or nil if there is nothing; a line for each part that is in it; and one for each part there is nothing of, with why.
local function write(only)
  local pieces, class, lines, none = {}, select(2, UnitClass("player")), {}, {}
  for _, key in ipairs(ORDER) do
    if (only or BE.db.share)[key] then
      local piece, text = parts[key].write()
      if piece then
        pieces[#pieces + 1], lines[#lines + 1] = key .. "=" .. piece, parts[key].name .. ": " .. text
      else
        none[#none + 1] = parts[key].name .. ": " .. text
      end
    end
  end
  if #pieces == 0 then return nil end
  local body = class .. ":" .. concat(pieces, ":")
  return HEAD .. ":" .. sumOf(body) .. pack(body) .. "=", concat(lines, "\n"), concat(none, "\n")
end

local inCode = {}                       -- the code of a template -> what partsIn() has found in it

-- Which parts a code of ours has: { [key] = true }.
local function partsIn(code)
  local has = inCode[code]
  if not has then
    has = {}
    local pieces = (bodyOf(code:match(HEAD .. ":([%w%+/]+)=") or "") or ""):match("^%u+(:.+)$") or ""
    for key in pieces:gmatch(":(%l+)=") do has[key] = true end
    inCode[code] = has
  end
  return has
end

-- The piece of one part in a code of ours, or nil.
local function pieceOf(code, key)
  local body = bodyOf(code:match(HEAD .. ":([%w%+/]+)=") or "")
  return body and body:match(":" .. key .. "=([^:]*)")
end

-- What a code of ours has that another one, made of the same parts, does not have any more: a line for each part that can tell.
local function lostIn(old, new)
  local lines = {}
  for _, key in ipairs(ORDER) do
    local part, before, after = parts[key], pieceOf(old, key), pieceOf(new, key)
    local names = part.gone and before and after and part.gone(before, after)
    if names then lines[#lines + 1] = part.name .. ": " .. names end
  end
  return concat(lines, "\n")
end

-- What the player has pasted -> { [key] = { part, data or why } }, or nil and why not. template: the one of ours it is from, if any.
local function read(text, template)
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
      local data, why, soon = part.read(piece, class, template)
      found[key], any = { part = part, data = data, why = why, soon = soon }, true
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
    local data, why, soon
    if part.from then
      data = part.from(who)
    else
      local piece = part.write(who)
      if piece then data, why, soon = part.read(piece, class) end
    end
    if data or why then found[key] = { part = part, data = data, why = why, soon = soon } end
  end
  return next(found) and found or nil
end

-- Takes over one part. template: the one it comes from, if any. Returns its name, or nil; the chat says why not.
local function takeOne(item, template)
  if item.data and BE.Safe(item.part.take, item.data, template) then return item.part.name end
  BE.Print(format("%sNot loaded|r: %s. %s", RED, item.part.name, item.why or "Something went wrong, try it again."))
end

-- Right after the login the server has not sent everything yet. The click was for these parts as well, so they follow: looks for them
-- again, a few times. again() -> what was found, as it is then.
local function takeLater(keys, again, template, tries)
  BE.After("share.later", AGAIN, function()
    local found, left, names = again(), {}, {}
    for _, key in ipairs(keys) do
      local item = found and found[key]
      if item and item.soon and tries < TRIES then
        left[#left + 1] = key
      elseif item then
        names[#names + 1] = takeOne(item, template)
      end
    end
    if #names > 0 then BE.Print("Loaded now as well: " .. concat(names, ", ") .. ".") end
    if #left > 0 then takeLater(left, again, template, tries + 1) end
  end)
end

-- Takes over what was found, without the parts in skipped. from: see listSources(), again: see takeLater(). Returns the names of the
-- parts, or nil if there was nothing to take.
local function take(found, from, skipped, again)
  local names, later, waits, template = {}, {}, {}, type(from) == "table" and from or nil
  for _, key in ipairs(ORDER) do
    local item = found and found[key]
    if item and not (skipped and skipped[key]) then
      if item.soon then
        later[#later + 1], waits[#waits + 1] = key, item.part.name
      else
        names[#names + 1] = takeOne(item, template)
      end
    end
  end
  if #later > 0 then
    BE.Print("Follows as soon as the server has sent what it needs: " .. concat(waits, ", ") .. ".")
    takeLater(later, again, template, 1)
  end
  if #names == 0 then return nil end
  if template then BE.db.share.taken[BE.me] = { name = template.name, at = time() } end
  return concat(names, ", ")
end

-- ----------------------------------------------------------------- list --

-- What was found, one row for each part; a click leaves one out. changed() runs after that; without it the list only shows them.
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
      if not changed or not item or not (item.data or item.soon) then return end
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
      elseif changed and item.soon then
        GameTooltip:AddLine("If you import now, it follows by itself a moment later.", 1, 1, 1, true)
      end
      if changed and (item.data or item.soon) then
        UI.Hint(skipped[item.part.key] and "Click: take it, too" or "Click: leave it out")
      end
      GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
  end

  local function updateRow(row, item)
    UI.FillItemRow(row, item)
    local data, can = item.data, item.data ~= nil or item.soon
    local use = can and not skipped[item.part.key]
    row.icon:SetTexture(item.part.icon)
    row.icon:SetDesaturated(not use)
    row.name:SetText(format("%s%s|r%s", use and "|cffffd100" or GRAY, item.part.name, data and ": " .. data.text or ""))
    row.note:SetText(not data and RED .. item.why .. "|r" or data.warning and RED .. data.warning .. "|r" or data.effect)
    row.count:SetText("")
    row.price:SetText("")
    UI.Show(row.mark, changed and can)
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
  function list:Take(from, again) return take(found, from, skipped, again) end
  return list
end

-- Right after the login the server may not have sent everything yet that a part goes by: looks at the page again then, a few times.
-- page.tries: how often it has. key: a name for the timer.
local function lookAgain(page, found, key)
  for _, item in pairs(found or {}) do
    if item.why and page.tries < TRIES then
      page.tries = page.tries + 1
      return BE.After(key, AGAIN, function() if page:IsVisible() then page:Refresh() end end)
    end
  end
end

-- A box with a code that is only there to be copied. box:Offer(code) shows and selects it, nil empties the box. emptied() runs
-- when the player has done that.
local function newCodeBox(page, placeholder, emptied)
  local box, code
  box = UI.EditBox(page, 0, placeholder, function(text)
    if text == "" then
      if not code then return end
      code = nil
      emptied()
    elseif text ~= code then
      box:SetText(code or "")
    end
  end)
  box:SetMaxLetters(0)
  function box:Offer(new)
    code = new
    self:SetText(new or "")
    if not new then return end
    self:SetFocus()
    self:HighlightText()
  end
  return box
end

-- ------------------------------------------------------------ templates --

local exports, manage                   -- the pages "Export" and "Templates"
local lists = {}                        -- everything that lists the templates, to bring it up to date

local function templates() return BE.db.share.list end
local function relist() for _, page in ipairs(lists) do page:Relist() end end

-- A template and its place in the list.
local function find(name)
  for i, template in ipairs(templates()) do
    if template.name == name then return template, i end
  end
end

-- Saves the setup of this character. A template with that name stays the same table: a page may have it chosen.
local function keep(name, code)
  local template = find(name)
  if not template then
    template = { name = name }
    templates()[#templates() + 1] = template
  end
  template.class, template.code, template.at = select(2, UnitClass("player")), code, time()
  local last = BE.db.share.taken[BE.me]
  if last and last.name == name then last.at = time() end         -- it is the setup of this character, so nothing new for it
  for _, key in ipairs(ORDER) do
    local part = parts[key]
    local piece = part.kept and pieceOf(code, key)
    if piece then BE.Safe(part.kept, piece, template) end
  end
  relist()
end

-- Whether this character has loaded it, in words; "" if not.
local function loadedText(template)
  local last = BE.db.share.taken[BE.me]
  if not last or last.name ~= template.name then return "" end
  return template.at > last.at and "|cffffd100changed since you loaded it|r" or GREEN .. "loaded|r"
end

StaticPopupDialogs["BETTEREBON_SHARE_REPLACE"] = {
  text = "There is a template \"%s\" already.\n\nReplace it with the setup of this character?%s",
  button1 = YES, button2 = NO,
  OnAccept = function(_, data)
    keep(data.name, data.code)
    exports:Kept(data.name)
  end,
  timeout = 0, whileDead = 1, hideOnEscape = 1,
}

StaticPopupDialogs["BETTEREBON_SHARE_UPDATE"] = {
  text = "Replace what is in the template \"%s\" with the setup of this character?\n\nIt gets:\n%s",
  button1 = YES, button2 = NO,
  OnAccept = function(_, data)
    if not find(data.name) then return end                -- it has been deleted or renamed in the meantime
    keep(data.name, data.code)
    manage:Say(format("Updated: \"%s\".", data.name))
  end,
  timeout = 0, whileDead = 1, hideOnEscape = 1,
}

StaticPopupDialogs["BETTEREBON_SHARE_DELETE"] = {
  text = "Delete the template \"%s\"?\n\nWhat your characters have taken from it stays.",
  button1 = YES, button2 = NO,
  OnAccept = function(_, name)
    local _, place = find(name)
    if place then table.remove(templates(), place) end
    local taken = BE.db.share.taken
    for who, last in pairs(taken) do
      if last.name == name then taken[who] = nil end           -- another one may get that name later
    end
    relist()
  end,
  timeout = 0, whileDead = 1, hideOnEscape = 1,
}

-- -------------------------------------------------------------- export --

function X.BuildPage(parent, top)
  local page = UI.Page(parent, top)
  local out, name, note                  -- note: what was done last

  local function drop()                  -- the code is not what is chosen any more
    note = nil
    out:Offer(nil)
  end
  local function forget()
    drop()
    page:Refresh()
  end
  page.Drop = drop                       -- for the tab "Templates"

  page:Heading("What is in it")
  for _, key in ipairs(ORDER) do
    local part = parts[key]
    page:Put(UI.Check(page, part.name, function() return BE.db.share[key] end, function(on)
      BE.db.share[key] = on
      forget()
    end, part.tip))
  end
  page:Put(BE.Talents.NewSource(page, forget))
  page:Put(BE.Bars.NewSource(page, forget))
  local contents = page:Status(#ORDER)

  page:Heading("As a code, for somebody else or another account")
  out = newCodeBox(page, "\"Export\" writes the code here", forget)
  page:Put(out, max(1, page.columns - 1))
  local export = page:Put(UI.Button(page, "Export", 0, function()
    local code = write()
    note = code and "Copy the code with Ctrl+C."
    out:Offer(code)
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
    local same = find(label)
    if same then
      local lost = lostIn(same.code, code)
      StaticPopup_Show("BETTEREBON_SHARE_REPLACE", label, lost ~= "" and "\n\nNo longer in it:\n" .. lost or "",
        { name = label, code = code })
    else
      keep(label, code)
      page:Kept(label)
    end
  end))
  UI.Tip(save, "Save as template", "Keeps everything that is checked above, as it is now. Your other characters find it on the "
    .. "tab \"Import\", and a new one is asked about it. Without a name it gets that of this character.", "Click: save it")
  local status = page:Status()

  function page:Kept(label)
    note = format("Saved: \"%s\". It is on the tabs \"Import\" and \"Templates\" of all your characters.", label)
    name:SetText("")
    name:ClearFocus()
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
-- highest level first and of these the one played last, templates of other classes. The value is false, the template, or the name of
-- the character. Returns the one a new character begins with: the newest template of its class, or the first character.
local function listSources(sources)
  wipe(sources)
  sources[1] = { false, "a pasted code" }
  local class, found, others, newest = select(2, UnitClass("player")), {}, {}, nil
  for _, template in ipairs(templates()) do
    if template.class == class then
      sources[#sources + 1] = { template, template.name .. " (template)" }
      if not newest or template.at > newest[1].at then newest = sources[#sources] end
    else
      others[#others + 1] = { template, format("%s (template, %s)", template.name, className(template.class)) }
    end
  end
  for key, who in pairs(BE.Chars.All()) do
    if key ~= BE.me and who.class == class then
      local ok, has = BE.Safe(X.From, key)
      if ok and has then found[#found + 1] = { key, who.name or key, level = who.level or 0, seen = who.seen or 0 } end
    end
  end
  table.sort(found, function(a, b)
    if a.level ~= b.level then return a.level > b.level end
    if a.seen ~= b.seen then return a.seen > b.seen end
    return a[1] < b[1]
  end)
  for _, source in ipairs(found) do sources[#sources + 1] = source end
  for _, source in ipairs(others) do sources[#sources + 1] = source end
  return newest or found[1]
end

-- What there is in a source: { [key] = { part, data or why } }, or nil and why not.
local function look(from)
  if type(from) == "table" then return read(from.code, from) end
  return X.From(from)
end

local importPage                       -- the one of the window of /be

-- The page for it, also for Setup.lua. fresh(ready): given by that one. The page begins with what listSources() proposes then, not
-- with an empty box, and tells it whenever there is something to import that was not imported yet: its button to go on does that.
function X.BuildImport(parent, top, fresh)
  local page = UI.Page(parent, top, 4)
  local timer = fresh and "setup" or "share"
  local sources, from, pasted, note, touched = {}, false, nil, nil, not fresh
  local box, list
  local listed, done = false, false      -- done: what is chosen was imported
  page.tries = 0
  sources[1] = { false, "a pasted code" }

  local function changed()
    note, done = nil, false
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
  page:Put(box, 2)
  function page:Import()
    local source, text = from, pasted
    list:SetParts((chosen()))
    local names = list:Take(source, function()
      if source then return (look(source)) end
      return (read(text))
    end)
    if not names then return self:Refresh() end
    note, done = "Imported: " .. names .. ".", true
    BE.Print(note)
    if pasted then
      pasted = nil
      box:SetText("")
      box:ClearFocus()
    end
    self:Refresh()
  end
  local import = page:Put(UI.Button(page, "Import", 0, function() page:Import() end))
  UI.Tip(import, "Import", "Takes over every part that is checked in the list below, each does what its row says. The bars "
    .. "become a template of the page \"Action Bars\" first, or a version of the one you have, and it asks before it puts them on "
    .. "yours.",
    "Click: import what is checked")
  local status = page:Status(2)
  list = page:Fill(newList(page, function()
    done = false
    page:Refresh()
  end))

  function page:Relist()
    listed = false
    if self:IsVisible() then self:Refresh() end
  end
  function page:Refresh()
    if not listed then
      listed, self.tries = true, 0
      local best = listSources(sources)
      if not touched and best then from = best[1] end
      local there = false
      for _, source in ipairs(sources) do there = there or source[1] == from end
      if not there then from = false end
    end
    self:Sync()
    local found, why = chosen()
    local ready = list:SetParts(found, EMPTY)
    import:SetActive(ready)
    if fresh then fresh(ready and not done) end
    lookAgain(self, found, timer .. ".again")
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
  lists[#lists + 1] = page
  if not fresh then importPage = page end
  return page
end

-- ----------------------------------------------------------- templates --

local SETUP = 38                        -- the height of a row for a template
local CONTENTS = #ORDER * 34 + 4        -- the height of the list with the parts of one

-- The page with all templates: what is in the chosen one, and what can be done with it.
function X.BuildManage(parent, top)
  local page = UI.Page(parent, top, 4)
  local own = select(2, UnitClass("player"))
  local selected, note, wrong            -- the name of the chosen one; what was done last, or why it was not
  local name, out, rename, list, choose

  local function chosen() return (find(selected)) end
  local function newName()               -- what "Rename template" makes of it, nil if that is no other name
    local label = X.Plain(name:GetText())
    return selected and label ~= "" and label ~= selected and label or nil
  end

  local load = page:Put(UI.Button(page, "Load template", 0, function()
    local template = chosen()
    if not template then return end
    BE.OpenPage("import")
    importPage:Choose(template)
  end))
  UI.Tip(load, "Load template", "Opens the tab \"Import\" with it. There you see what each part would change for this character, and "
    .. "can leave parts out, before you take it.", "Click: open it on the tab \"Import\"")
  local update = page:Put(UI.Button(page, "Update template", 0, function()
    local template = chosen()
    if not template or template.class ~= own then return end
    local code, gets, none = write(partsIn(template.code))
    if not code then
      note, wrong = nil, "This character has nothing of what is in this template."
      return page:Refresh()
    end
    local lost = lostIn(template.code, code)
    if lost ~= "" then none = none ~= "" and none .. "\n" .. lost or lost end
    StaticPopup_Show("BETTEREBON_SHARE_UPDATE", selected, gets .. (none ~= "" and "\n\nNo longer in it:\n" .. none or ""),
      { name = selected, code = code })
  end))
  local copy = page:Put(UI.Button(page, "Copy code", 0, function()
    local template = chosen()
    if not template then return end
    note, wrong = "Copy the code with Ctrl+C.", nil
    out:Offer(template.code)
    page:Refresh()
  end))
  UI.Tip(copy, "Copy code", "Shows its code in the box below, already selected, so that you only have to press Ctrl+C. With it "
    .. "somebody else, or another account of yours, can import the same setup.", "Click: show the code")
  local delete = page:Put(UI.Button(page, "Delete template", 0, function()
    if chosen() then StaticPopup_Show("BETTEREBON_SHARE_DELETE", selected, nil, selected) end
  end))
  UI.Tip(delete, "Delete template", "Takes the chosen template off the list. What your characters have taken from it stays.",
    "Click: delete it, it asks before")

  -- What "Update template" takes. The tab "Export" goes by it as well, so a code that is still shown there is an old one.
  local function rechoose()
    note, wrong = nil, nil
    if exports then exports.Drop() end
    page:Refresh()
  end
  local talents = page:Put(BE.Talents.NewSource(page, rechoose), 2)
  local bars = page:Put(BE.Bars.NewSource(page, rechoose), 2)

  name = UI.EditBox(page, 0, "New name of the template", function() rename:SetActive(newName()) end)
  name:SetMaxLetters(NAME)
  page:Put(name, 3)
  rename = page:Put(UI.Button(page, "Rename template", 0, function()
    local template, label = chosen(), newName()
    if not template or not label then return end
    if find(label) then
      note, wrong = nil, format("There is a template \"%s\" already.", label)
      return page:Refresh()
    end
    for _, last in pairs(BE.db.share.taken) do
      if last.name == selected then last.name = label end          -- a character that has loaded it still has
    end
    local before = selected
    template.name, selected = label, label
    name:SetText(label)
    name:ClearFocus()
    relist()
    page:Say(format("Renamed: \"%s\" is now \"%s\".", before, label))
  end))
  UI.Tip(rename, "Rename template", "Gives the chosen template the name in the box beside it. What is in it stays the same.",
    "Click: rename it")

  out = newCodeBox(page, "\"Copy code\" shows the code here", function()
    note = nil
    page:Refresh()
  end)
  page:Put(out, 4)
  local status = page:Status()

  local function showTip(row)
    local template = row.item
    GameTooltip:SetOwner(row, "ANCHOR_CURSOR")
    GameTooltip:SetText(template.name, 1, 0.82, 0)
    GameTooltip:AddLine("The buttons above do something with the template that is chosen. What is in it is listed below.", 1, 1, 1,
      true)
    if template.name ~= selected then UI.Hint("Click: choose it") end
    GameTooltip:Show()
  end
  list = UI.List(page, SETUP, function(row)
    row.bar = row:CreateTexture(nil, "BORDER")
    row.bar:SetTexture(UI.ACCENT[1], UI.ACCENT[2], UI.ACCENT[3], 0.28)
    row.bar:SetPoint("TOPLEFT", 0, -1)
    row.bar:SetPoint("BOTTOMRIGHT", 0, 1)
    row.name = UI.Text(row, "GameFontHighlight")
    row.name:SetPoint("TOPLEFT", 8, -5)
    row.name:SetPoint("RIGHT", -190, 0)
    row.name:SetHeight(14)
    row.state = UI.Text(row, "GameFontHighlightSmall", "RIGHT")
    row.state:SetPoint("TOPRIGHT", -8, -6)
    row.note = UI.Text(row, "GameFontDisableSmall")
    row.note:SetPoint("TOPLEFT", 8, -21)
    row.note:SetPoint("RIGHT", -8, 0)
    row.note:SetHeight(12)
    row:SetScript("OnClick", function(self)
      PlaySound("igMainMenuOptionCheckBoxOn")
      choose(self.item)
      list:RefreshTip(showTip)
    end)
    row:SetScript("OnEnter", showTip)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
  end, function(row, template)
    local has, names = partsIn(template.code), {}
    for _, key in ipairs(ORDER) do
      if has[key] then names[#names + 1] = parts[key].name end
    end
    UI.Show(row.bar, template.name == selected)
    row.name:SetText(UI.ClassIcon(template.class, 14) .. " " .. UI.ClassName(template.name, template.class))
    row.state:SetText(loadedText(template))
    row.note:SetText(format("%s, saved %s: %s", className(template.class), UI.Ago(template.at), concat(names, ", ")))
  end)
  page:Fill(list, CONTENTS + 18 + UI.GAP)
  local contents = newList(page)
  contents:SetPoint("BOTTOMLEFT")
  contents:SetPoint("BOTTOMRIGHT")
  contents:SetHeight(CONTENTS)
  local title = UI.Text(page, "GameFontNormal")
  title:SetPoint("BOTTOMLEFT", contents, "TOPLEFT", 0, 4)

  function choose(template)
    selected, note, wrong, page.tries = template and template.name or nil, nil, nil, 0
    out:Offer(nil)
    name:SetText(selected or "")
    name:ClearFocus()
    page:Refresh()
  end
  function page:Say(text)
    note, wrong = text, nil
    out:Offer(nil)                       -- a code that is still there may be the one from before
    if self:IsVisible() then self:Refresh() end
  end
  function page:Relist()
    if self:IsVisible() then self:Refresh() end
  end
  function page:Refresh()
    local rows = {}
    for _, mine in ipairs({ true, false }) do              -- those of this class first
      for _, template in ipairs(templates()) do
        if (template.class == own) == mine then rows[#rows + 1] = template end
      end
    end
    local template = chosen()
    if not template and selected ~= (rows[1] and rows[1].name) then return choose(rows[1]) end
    local mine = template ~= nil and template.class == own
    local has = mine and partsIn(template.code) or {}
    self:Sync()
    talents:SetActive(has.talents)
    bars:SetActive(has.bars)
    load:SetActive(template)
    update:SetActive(mine)
    copy:SetActive(template)
    delete:SetActive(template)
    rename:SetActive(newName())
    UI.Tip(update, "Update template", "Replaces what is in it with what this character has now. It takes the same parts as before, "
      .. "whatever is checked on the tab \"Export\". Which talents and which bars it takes, you choose below. The bars become a new "
      .. "version of their template, the page \"Action Bars\" keeps the older ones.", template and not mine
      and "Only a character of the same class can update it." or "Click: replace what is in it, it asks before")
    list:SetData(rows, true, "No template yet. You save one on the tab \"Export\".")
    local found, why
    if template then found, why = read(template.code, template) end
    title:SetText(template and format("What is in \"%s\"", template.name) or "")
    contents:SetParts(found, why and RED .. why .. "|r" or "")
    status:SetText(wrong and RED .. wrong .. "|r" or note and GREEN .. note .. "|r" or "")
    lookAgain(self, found, "templates.again")
  end
  function page:OnClose()
    note, wrong, self.tries = nil, nil, 0
    out:Offer(nil)
    name:ClearFocus()
    BE.Cancel("templates.again")
  end
  page.tries = 0
  lists[#lists + 1] = page
  manage = page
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

local LEAST, MANY = 3, 6                -- so many rows the window has room for before it scrolls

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
      local names = take(found, from, nil, function() return (look(from)) end)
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
    local from = source[1]
    local note
    if type(from) == "table" then
      note = GRAY .. "Template, saved " .. UI.Ago(from.at) .. "|r"
      if from.class ~= own then
        note = note .. GRAY .. ", of another class|r"
      else
        note = note .. "  " .. loadedText(from)
      end
    else
      note = format("%sCharacter, level %d|r", GRAY, source.level)
    end
    row.label = type(from) == "table" and from.name or source[2]
    row.name:SetText(row.label)
    row.note:SetText(note)
    UI.Tip(row.load, "Load \"" .. row.label .. "\"", "Takes over all of it for this character, and learns your free talent points "
      .. "by it. What you have there now is replaced, only your bars ask first.", "Click: load it")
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
    BE.Side.Fit("setups", max(LEAST, min(MANY, #sources)) * SETUP + 4, SETUP + 4)
    list:SetData(sources, true, "No template yet, and none of your other characters of this class has a build.")
  end
  tab:SetScript("OnShow", tab.Relist)
  lists[#lists + 1] = tab
  return tab
end

BE.Side.Add({ key = "setups", name = "Setups", title = "Load a setup", icon = "Interface\\Icons\\INV_Scroll_03",
  page = { "import", "Export / Import" }, build = buildSetups })
