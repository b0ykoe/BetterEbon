-- BetterEbon - Always on: the switch for what follows a build by itself while the character levels.
--
-- That is the talents (TalentBuild.lua). They do their work themselves, when the game or the server says that something has
-- changed, and add themselves here with A.Add(); this file only keeps what is turned on. That is saved for each character and
-- stays until the player turns it off, also over a /reload and a logout. The echoes are not a part of it: matching them needs
-- a start by hand, "Auto" of EchoMatch.lua.
--
-- The switch is a box on the page "Talents" and in the Twink helper, an icon of the info bar, an entry in the menu of the
-- minimap button, a card on the page "Options", and /be always.

local _, BE = ...
local A = {}
BE.Always = A

local ipairs, next, format = ipairs, next, string.format

local parts = {}            -- { key, name, changed() = runs after it was turned on or off, status() -> what it does now }
local character

A.TEXT = "Every new talent point goes into your talent build while you level, without a click. It never takes a point back, "
  .. "and does nothing where you have no build. It stays on for this character until you turn it off."
-- What Ebonhold says about the functions that do steps by themselves. It is the same for all of them.
A.RULES = "The rules of the server forbid automation. The GMs found this fine so far, in a first assessment that is not final. Use "
  .. "it at your own risk."
A.RISK = "\n\n|cffff9040" .. A.RULES .. "|r"

function A.Add(part) parts[#parts + 1] = part end

function A.Is(key)
  local own = character and BE.db.always[character]
  return own ~= nil and own[key] == true
end

-- Whether any part of it is on.
function A.IsOn()
  for _, part in ipairs(parts) do
    if A.Is(part.key) then return true end
  end
  return false
end

local function change(part, on)
  local own = BE.db.always[character] or {}
  own[part.key] = on or nil
  BE.db.always[character] = next(own) and own or nil
  BE.Safe(part.changed)
end

function A.Set(key, on)
  for _, part in ipairs(parts) do
    if part.key == key and A.Is(key) ~= on then
      change(part, on)
      BE.Print(format("%s: always on is %s|r.%s", part.name, on and "|cff40ff40on" or "|cffff6060off",
        on and " " .. part.status() or ""))
    end
  end
  BE.Quick.Paint()
end

function A.SetAll(on)
  for _, part in ipairs(parts) do
    if A.Is(part.key) ~= on then change(part, on) end
  end
  BE.PrintState("Always on", on, "/be always")
  if on then
    for _, part in ipairs(parts) do BE.Print(part.name .. ": " .. part.status()) end
  end
  BE.Quick.Paint()
end

function A.Toggle() A.SetAll(not A.IsOn()) end

-- What each part does right now, for a tooltip.
function A.Fill(tip)
  for _, part in ipairs(parts) do
    tip:AddLine(format("|cffffd100%s|r: %s", part.name, A.Is(part.key) and part.status() or "off"), 1, 1, 1, true)
  end
end

BE.OnReady(function()
  character = BE.me
end)
