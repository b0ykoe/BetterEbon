-- BetterEbon - Prices in tooltips: what an item costs at the auction house, wherever the player points at one, in the bags
-- as well as in the chat.
--
-- It only shows what QuestSummary.lua remembers from searches and scans, and looks nothing up. A row of ours that says
-- the price in its own words has row.priced, then nothing is added there.

local _, BE = ...
local P = {}
BE.PriceTip = P

local type, ipairs = type, ipairs
local match = string.match

local done = {}             -- [tooltip] = true: it has our lines already; for a recipe the game says twice what it is

-- Under a price for one: how many lie in the slot the player points at, if there are several.
local function stackOf(owner)
  local count = owner and owner.count
  return type(count) == "number" and count > 1 and count or nil
end

local function addPrice(tip)
  if done[tip] or not BE.db.summary.tooltips then return end
  local owner = tip:GetOwner()
  if owner and owner.priced then return end
  local name, link = tip:GetItem()
  name = link and match(link, "%[(.-)%]") or name
  if not name or name == "" then return end
  done[tip] = true

  local S, added = BE.Summary, false
  local function line(label, text)
    tip:AddDoubleLine(label, text, 1, 0.82, 0, 1, 1, 1)
    added = true
  end
  local price, count = S.PriceOf(name), stackOf(owner)
  if price and price[1] > 0 then
    line(count and "Auction house, each" or "Auction house", S.PriceText(price))
    if count then line("All " .. count, S.Coins(price[1] * count)) end
  elseif price and price[4] then
    line("Nobody sells it. It was", S.PriceText({ price[4], price[2], true }))
  end
  local affix = S.PriceOf(BE.Affixes.Key(link))
  if affix and affix[1] > 0 then line("Anything with its affix", S.PriceText(affix)) end
  if added then tip:Show() end          -- it grows by the new lines
end

function P.IsEnabled() return BE.db.summary.tooltips end
function P.SetEnabled(on) BE.db.summary.tooltips = on and true or false end

BE.OnReady(function()
  for _, tip in ipairs({ GameTooltip, ItemRefTooltip }) do
    tip:HookScript("OnTooltipSetItem", function(self) BE.Safe(addPrice, self) end)
    tip:HookScript("OnTooltipCleared", function(self) done[self] = nil end)
  end
end)
