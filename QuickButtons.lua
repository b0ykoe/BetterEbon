-- BetterEbon - Quick buttons: icons at the left end of the info bar (InfoBar.lua), one click for one action. ACTIONS
-- lists them; the page "Quick Buttons" (Panel.lua) has a card for each one.
--
-- Many of them open a part of the server's Toolbelt. Those are on the bar only while the character owns that part. What
-- sells or resets something asks first: the first click makes the icon yellow, a second one there does it.

local _, BE = ...
local UI = BE.UI
local Q = {}
BE.Quick = Q

local ipairs, pairs, type, GetTime, format = ipairs, pairs, type, GetTime, string.format

local SIZE, STEP, EDGE = 16, 21, 6       -- of an icon, from one to the next, and what is left free at both ends
local OK_TIME = 4           -- seconds an icon waits for the second click
local OK_AFTER = 0.3        -- seconds until that one counts, so that a double click is not an answer
local ASK_PAUSE = 10        -- seconds between two questions to the server about the Toolbelt
local ICONS = "Interface\\Icons\\"

local strip                 -- the info bar, once it is there
local width = 0             -- of all icons together
local buttons = {}          -- [key of an action]
local asking, askedAt       -- the icon that waits for its second click, and since when
local ways                  -- the menu with the waystones
local requestedAt = 0

local function settings() return BE.db.info.buttons end

-- ------------------------------------------------------------ toolbelt --

local function belt() return ProjectEbonhold.ToolbeltService end

local function state()
  local service = belt()
  return service and service.GetState and service.GetState() or {}
end

local function owns(part) return state().owned and state().owned[part] end

-- A click on a part of the Toolbelt: the same call as in its own menu.
local function use(name)
  return function() if belt() and belt()[name] then belt()[name]() end end
end

-- What a repair costs is only as new as the last answer of the server.
local function askBelt()
  if not belt() or not belt().Request or GetTime() - requestedAt < ASK_PAUSE then return end
  requestedAt = GetTime()
  belt().Request()
end

-- Opens or closes the server's window for character progression on one of its tabs: 1 = Echoes, 2 = skill tree. The
-- Echoes have a window of their own as well, but that is the old one.
function Q.ToggleJournal(tab)
  if ToggleCollectionsJournal then ToggleCollectionsJournal(tab) end
end

-- The shortcuts the player has chosen in the Toolbelt, with the notes of Waystones.lua. A click on one travels there.
local function toggleWays(button)
  if ways and ways:IsShown() then return ways:Hide() end
  ways = ways or UI.Menu("BetterEbonWaystones", "Waystones", 300)
  local entries = {}
  local function add(label, run, tip, hint) entries[#entries + 1] = { label, run, tip, hint } end
  for _, stone in ipairs(BE.Ways.List()) do
    add(stone.note and format("%s |cffffd100%s|r", stone.name:match("^[^,]+"), stone.note) or stone.name,
      function() BE.Ways.Travel(stone.slot) end, "Not in combat and not in flight.", "Click: travel there")
  end
  add("|cffffd100Write notes|r", function() BE.OpenPage("ways") end, "A note for each waystone, for example what you go there for.",
    "Click: open the page")
  add("|cff909090Choose them in the Toolbelt|r", BE.Ways.OpenBelt, "The server keeps which waystones these are.",
    "Click: open the Toolbelt")
  ways:Fill(entries)
  ways:ClearAllPoints()
  if BE.Info.IsBottom() then
    ways:SetPoint("BOTTOMLEFT", button, "TOPLEFT", 0, 4)
  else
    ways:SetPoint("TOPLEFT", button, "BOTTOMLEFT", 0, -4)
  end
  GameTooltip:Hide()
  ways:Show()
end

-- ------------------------------------------------------------- actions --

local function line(tip, label, value) tip:AddDoubleLine(label, value, 0.7, 0.7, 0.7, 1, 1, 1) end

local function page(key) return function() BE.TogglePage(key) end end

-- key: in the settings; about: for its card and its tooltip; owned: the part of the Toolbelt it needs; click(button);
-- fill(tooltip); why() -> why it would do nothing right now; ask: it wants a second click; warn(): runs with the first of
-- them; isOn() -> whether it is turned on, for something that can be.
local ACTIONS = {
  { key = "waystones", group = "Toolbelt", name = "Waystones", icon = ICONS .. "Spell_Arcane_PortalDalaran",
    about = "Your shortcuts, to travel there.", hint = "Click: the list of them", click = toggleWays,
    more = "The waystones in the places of the server's Toolbelt, with your notes. The list also leads to the page where "
      .. "you write them." },
  { key = "bank", group = "Toolbelt", name = "Bank", icon = "Interface\\MINIMAP\\TRACKING\\Banker", owned = "bank",
    about = "Opens it wherever you are.", click = use("OpenBank") },
  { key = "guild", group = "Toolbelt", name = "Guild Bank", icon = ICONS .. "INV_Misc_Bag_EnchantedMageweave",
    owned = "guildBank", about = "Opens it wherever you are.", click = use("OpenGuildBank") },
  { key = "mail", group = "Toolbelt", name = "Mailbox", icon = ICONS .. "INV_Letter_15", owned = "mail",
    about = "Opens it wherever you are.", click = use("OpenMailbox") },
  { key = "auction", group = "Toolbelt", name = "Auction House", icon = "Interface\\MINIMAP\\TRACKING\\Auctioneer",
    owned = "auction", about = "Opens it wherever you are.", click = use("OpenAuctionHouse") },
  { key = "vendor", group = "Toolbelt", name = "Vendor", icon = ICONS .. "INV_Misc_Coin_02", owned = "vendor",
    about = "Opens a merchant, to buy, sell and repair.", click = use("OpenMerchant") },
  { key = "repair", group = "Toolbelt", name = "Repair", icon = "Interface\\MINIMAP\\TRACKING\\Repair", owned = "vendor",
    about = "Repairs all of your gear.", hint = "Click: repair everything", click = use("Repair"),
    why = function()
      local percent = belt().GetDurabilityPct and belt().GetDurabilityPct()
      return (not percent or percent >= 100) and "Nothing to repair."
    end,
    fill = function(tip)
      askBelt()
      local cost = state().repairCost or 0
      if cost > 0 then line(tip, "It costs", BE.Stats.Money(cost)) end
    end },
  { key = "sell", group = "Toolbelt", name = "Sell junk", icon = ICONS .. "INV_Misc_Coin_16", owned = "vendor",
    about = "Sells by the rules of your Toolbelt.", ask = true, hint = "Two clicks: sell them", click = use("Sell"),
    why = function()
      local count = belt().GetSellPreview and belt().GetSellPreview() or 0
      return count == 0 and "Nothing in your bags to sell by these rules."
    end,
    fill = function(tip)
      local count, value = 0, 0
      if belt().GetSellPreview then count, value = belt().GetSellPreview() end
      if count > 0 then line(tip, BE.Count(count, "item"), BE.Stats.Money(value)) end
      tip:AddLine("You find the rules with a right click on \"Vendor\" in the Toolbelt.", 0.7, 0.7, 0.7, true)
    end },
  { key = "anvil", group = "Toolbelt", name = "Affix-Anvil", icon = ICONS .. "Trade_Engraving", owned = "anvil",
    about = "Extract and engrave affixes.",
    click = function() if ExtractionUI and ExtractionUI.Toggle then ExtractionUI.Toggle() end end },
  { key = "forge", group = "Toolbelt", name = "Forge", icon = ICONS .. "Trade_BlackSmithing", owned = "forge",
    about = "A forge and an anvil for five minutes.", hint = "Click: set them up beside you", click = use("PlaceForge") },

  { key = "window", group = "Windows", name = "BetterEbon", icon = UI.ICON,
    about = "This window, on its last page.", click = function() BE.TogglePage() end },
  { key = "side", group = "Windows", name = "Side window", icon = ICONS .. "XP_Icon",
    about = "Twink helper, waystones, raids, setups, messages.", hint = "Click: show or hide it",
    more = "A small window with a tab for each of them, always at hand while you play. Gray while it is hidden.",
    isOn = function() return BE.Side.IsShown() end, click = function() BE.Side.SetShown(not BE.Side.IsShown()) end },
  { key = "characters", group = "Windows", name = "Characters", icon = ICONS .. "INV_Misc_GroupLooking",
    about = "Gear, gold and bags of all of them.", click = page("characters") },
  { key = "stats", group = "Windows", name = "Statistics", icon = ICONS .. "INV_Misc_Spyglass_03",
    about = "What you earn and how long it takes.", click = page("stats") },
  { key = "board", group = "Windows", name = "Hero's Call Board", icon = ICONS .. "INV_Misc_Note_02",
    about = "The contracts of the board.",
    click = function()
      if SlashCmdList.EBONHOLDCALLBOARD then SlashCmdList.EBONHOLDCALLBOARD("") else BE.Dock.Open() end
    end },
  { key = "tree", group = "Windows", name = "Skill tree", icon = ICONS .. "inv_soulash",
    about = "The Soul Ash skill tree.",
    click = function() Q.ToggleJournal(2) end },
  { key = "echoes", group = "Windows", name = "Echoes", icon = ICONS .. "Spell_Holy_GuardianSpirit",
    about = "The echoes of your run, and all others.",
    click = function() Q.ToggleJournal(1) end },
  { key = "finder", group = "Windows", name = "Dungeon Finder", icon = ICONS .. "INV_Helmet_06",
    about = "Search for a dungeon.", click = function() ToggleLFDParentFrame() end },

  { key = "always", group = "Actions", name = "Always on", icon = ICONS .. "Ability_Hunter_Readiness",
    about = "New talent points go into your build.", hint = "Click: turn it on or off",
    more = BE.Always.TEXT .. BE.Always.RISK, isOn = function() return BE.Always.IsOn() end,
    click = function() BE.Always.Toggle() end,
    fill = function(tip)
      BE.Always.Fill(tip)
      tip:AddLine("New points go into your build without a click. Gray while it is off." .. BE.Always.RISK, 0.7, 0.7, 0.7,
        true)
    end },
  { key = "bars", group = "Actions", name = "Load action bars", icon = ICONS .. "INV_Misc_Book_09",
    about = "New spells and ranks on their buttons.", hint = "Click: load them",
    more = BE.Bars.LOAD_TEXT,
    why = function() return BE.Bars.WhyNot() end, click = function() BE.Bars.Load() end,
    fill = function(tip)
      if not BE.Bars.WhyNot() then tip:AddLine(BE.Bars.Look().more, 0.7, 0.7, 0.7, true) end
    end },
  { key = "reset", group = "Actions", name = "Reset dungeons", icon = ICONS .. "Spell_Nature_TimeStop",
    about = "All bosses are back the next time.", ask = true, hint = "Two clicks: reset them",
    why = function() return BE.Limit.WhyNot() end, warn = function() BE.Limit.Warn() end,
    click = function() BE.Limit.Reset() end,
    fill = function(tip)
      BE.Limit.ShowGroup(tip)
      tip:AddLine("Also in a dungeon you have not finished. The same as \"Reset all instances\" in the menu of your "
        .. "portrait. It does not give back a dungeon of the hour.", 0.7, 0.7, 0.7, true)
    end },
  { key = "portal", group = "Actions", name = "To a Demonic Portal", icon = ICONS .. "Spell_Shadow_DemonicCircleTeleport",
    about = "To the waystone next to an open one.", hint = "Click: travel there",
    why = function()
      local spot, reason = BE.Portals.Trip()
      return not spot and reason
    end,
    click = function() BE.Portals.Travel() end,
    fill = function(tip)
      local spot = BE.Portals.Trip()
      if not spot then return end
      line(tip, "Waystone", spot.stone.name)
      line(tip, "From there to the portal", format("%d yards", spot.walk))
    end },
  { key = "auto", group = "Actions", name = "AutoHeroBoard", icon = ICONS .. "INV_Misc_StoneTablet_05",
    about = "Turns it on or off. Gray while it is off.", hint = "Click: turn it on or off",
    isOn = function() return BE.Board.IsEnabled() end,
    click = function() BE.Board.SetEnabled(not BE.Board.IsEnabled()) end,
    fill = function(tip) tip:AddLine(BE.Board.Status(), 0.7, 0.7, 0.7, true) end },
  { key = "reload", group = "Actions", name = "Reload the interface", icon = ICONS .. "INV_Misc_Gear_01",
    about = "The same as /reload.", ask = true, hint = "Two clicks: reload it", click = function() ReloadUI() end },
}
for _, action in ipairs(ACTIONS) do
  if action.owned then action.more = action.about .. " Only on the bar if you own it in the server's Toolbelt." end
end
Q.ACTIONS = ACTIONS

-- --------------------------------------------------------------- icons --

local function showTip(button)
  local action = button.action
  local reason = action.why and action.why()
  GameTooltip:SetOwner(button, BE.Info.IsBottom() and "ANCHOR_TOP" or "ANCHOR_BOTTOM")
  GameTooltip:SetText(action.name, 1, 0.82, 0)
  GameTooltip:AddLine(action.about, 1, 1, 1)
  if action.fill then action.fill(GameTooltip) end
  if reason then
    GameTooltip:AddLine(reason, 1, 0.38, 0.38, true)
  elseif asking == button then
    GameTooltip:AddLine("OK? Click again: yes, do it now", 1, 0.82, 0)
  else
    UI.Hint(action.hint or "Click: open it")
  end
  UI.Hint("Right click: choose the buttons")
  GameTooltip:Show()
end

local function retell(button)
  if button and GameTooltip:IsShown() and GameTooltip:IsOwned(button) then showTip(button) end
end

local function dress(button)
  UI.Skin(button, 0, 0, 0, 1, 0.45)
  if asking == button then button:SetBackdropBorderColor(1, 0.82, 0, 1) end
  local isOn = button.action.isOn
  button.art:SetDesaturated(isOn ~= nil and not isOn())
end

local function stopAsking()
  local button = asking
  asking = nil
  BE.Cancel("quick.ok")
  if button then
    dress(button)
    retell(button)
  end
end

local function onClick(self, mouse)
  if mouse == "RightButton" then return BE.TogglePage("quick") end
  local action = self.action
  local reason = action.why and action.why()
  if reason then
    stopAsking()
    return UIErrorsFrame:AddMessage(reason, 1, 0.1, 0.1)
  end
  PlaySound("igMainMenuOptionCheckBoxOn")
  if action.ask and asking ~= self then
    stopAsking()
    asking, askedAt = self, GetTime()
    BE.After("quick.ok", OK_TIME, stopAsking)
    if action.warn then action.warn() end
    dress(self)
    return retell(self)
  end
  if action.ask and GetTime() - askedAt < OK_AFTER then return end
  stopAsking()
  action.click(self)
  dress(self)
  retell(self)
end

local function createButton(action)
  local button = CreateFrame("Button", nil, strip)
  button:SetSize(SIZE, SIZE)
  button.action = action
  button.art = button:CreateTexture(nil, "ARTWORK")
  button.art:SetTexture(action.icon)
  button.art:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  button.art:SetPoint("TOPLEFT", 1, -1)
  button.art:SetPoint("BOTTOMRIGHT", -1, 1)
  button:SetHighlightTexture("Interface\\Buttons\\WHITE8X8")
  button:GetHighlightTexture():SetVertexColor(1, 1, 1, 0.25)
  button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  button:SetScript("OnClick", onClick)
  button:SetScript("OnEnter", showTip)
  button:SetScript("OnLeave", function() GameTooltip:Hide() end)
  return button
end

-- ------------------------------------------------------------- the bar --

-- Brings the icons up to date. The values of the info bar make room for them.
function Q.Paint()
  if not strip then return end
  local x = EDGE
  for _, action in ipairs(ACTIONS) do
    local shown = settings()[action.key] and (not action.owned or owns(action.owned))
    local button = buttons[action.key]
    if shown and not button then
      button = createButton(action)
      buttons[action.key] = button
    end
    if button then
      UI.Show(button, shown)
      if shown then
        button:SetPoint("LEFT", x, 0)
        x = x + STEP
        dress(button)
      end
    end
  end
  local now = x > EDGE and x + EDGE or 0
  if now ~= width then
    width = now
    BE.Info.Arrange()
  end
end

-- From InfoBar.lua, whenever its strip is shown.
function Q.Attach(frame)
  strip = frame
  Q.Paint()
end

function Q.Width() return width end

function Q.IsShown(key) return settings()[key] end

function Q.SetShown(key, on)
  settings()[key] = on and true or false
  Q.Paint()
end

BE.OnReady(function()
  local service = belt()
  if type(service) ~= "table" or type(service.OnChange) ~= "function" then return end
  service.OnChange(function()
    Q.Paint()
    for _, button in pairs(buttons) do retell(button) end
  end)
end)
