-- BetterEbon - "Paid" above the head of whoever has paid, as the list of players in Messages.lua has it.
--
-- The name the game itself writes above a head cannot be changed by an addon. What can be marked are the nameplates, and those of
-- other players are only there while friendly nameplates are turned on (Shift + V, unless the player has another key for it), and
-- within the distance set for them. They are the plates of the server's UI: whenever it writes the name on one, we look whether
-- that player has paid. So nothing polls. On a plate there is only our own text, and nothing of the plate is changed.

local _, BE = ...
local UI = BE.UI
local P = {}
BE.PaidMark = P

local ipairs, pairs, next = ipairs, pairs, next

local COIN = "|TInterface\\MoneyFrame\\UI-GoldIcon:12:12|t "

local paid = {}              -- [name] = true
local tags = {}              -- [what the server's UI keeps about a plate] = our text on it
local plates                 -- its nameplates, nil without them

P.TEXT = "Nameplates of other players have to be on for it: Shift + V, unless you have another key for that."

local function mark(plate)
  local row, tag = plate.minaNameRow, tags[plate]
  local on = row and plate.plateName and paid[plate.plateName]
  if on and not tag then
    tag = UI.Text(row, "GameFontNormal", "CENTER")
    tag:SetPoint("BOTTOM", row, "TOP", 0, 2)
    tags[plate] = tag
  end
  if not tag then return end
  if on then
    local color = BE.Color("paid")
    tag:SetText(COIN .. "Paid")
    tag:SetTextColor(color[1], color[2], color[3])
  end
  UI.Show(tag, on)
end

-- After somebody has paid, or was taken off the list.
function P.Refresh()
  wipe(paid)
  if BE.db.messages.heads then
    for _, player in ipairs(BE.db.messages.players) do
      if player.paid then paid[player.name] = true end
    end
  end
  if not plates or not next(paid) and not next(tags) then return end
  for _, plate in pairs(plates.module.plates) do mark(plate) end
end

function P.IsOn() return BE.db.messages.heads end
function P.SetOn(on)
  BE.db.messages.heads = on and true or false
  P.Refresh()
end

BE.OnReady(function()
  plates = DragonUI and DragonUI.Nameplates
  if not (plates and plates.module and plates.module.plates and plates.gather and plates.gather.SyncName and plates.lifecycle
    and plates.lifecycle.OnHideNameplate) then
    plates = nil
    return
  end
  hooksecurefunc(plates.gather, "SyncName", mark)
  hooksecurefunc(plates.lifecycle, "OnHideNameplate", mark)         -- the next one on this plate is somebody else
  BE.OnColor(P.Refresh)
  P.Refresh()
end)
