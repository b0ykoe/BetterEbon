-- BetterEbon - Affix Worth: how much an affix is worth to this character, 0 (no use) to 100.
--
-- The server tells what an affix does, not how good it is. The numbers here are our estimate, made from
-- the effects at rank V for each kind of fighter. Nothing is measured: how often a "may" happens is not
-- known. They only compare affixes for the same character. AffixPlan.lua makes its plan with them.
--
-- The role comes from the talents, the tree with the most points, or from the player's own choice.

local _, BE = ...
local W = {}
BE.Worth = W

local ipairs, select, floor = ipairs, select, math.floor

-- What a rank is worth of rank V: the share most effects grow by.
W.RANK = { 0.2, 0.32, 0.47, 0.67, 1 }

local MELEE, RANGED, CASTER, HEAL, TANK = 1, 2, 3, 4, 5
local ROLE_NAMES = { damage = "damage", tank = "tank", heal = "healing" }
local MAX_LEVEL = 80
local EXPERIENCE = 86          -- Wisdom of the Ages
local UNRATED, UNRATED_OWN = 30, 50     -- affixes the server adds later: for everyone, for the own specialization
local OTHER_TREE = 0.6         -- share for an affix of another tree of the class, where it works without that tree

-- The affixes for every class, by family. What only works with one kind of damage, a pet or a shield is 0
-- here and rated for those who have it further down.
local GENERAL = {
  -- Offensive: melee, ranged, caster, healer, tank
  [0]  = { 75,  0,  0,  0, 60 },   -- Iron Will: Strength
  [1]  = { 15, 80,  0,  0, 20 },   -- Feral Grace: Agility
  [2]  = {  0, 10, 45, 60,  0 },   -- Arcane Mind: Intellect
  [3]  = { 90, 90, 92, 92, 60 },   -- Overwhelming Force: damage and healing
  [4]  = { 75, 75, 72, 65, 40 },   -- Keen Strikes: critical strike chance
  [5]  = { 95, 95, 90, 85, 45 },   -- Relentless Crits: critical damage and healing
  [6]  = { 75, 80,  0,  0, 40 },   -- Armor Rend: armor penetration
  [7]  = { 30, 30, 30,  0, 20 },   -- Undead
  [8]  = { 80, 80, 80, 30, 35 },   -- Devastation: critical damage for a while
  [9]  = { 95,  0,  0,  0, 55 },   -- Flurry: extra weapon attacks
  [10] = {  0, 95,  0,  0,  0 },   -- Twin Shot: extra shots
  [11] = { 80, 10,  0,  0, 65 },   -- Reaping Arc: weapon damage around you
  [12] = { 68, 65, 65, 45, 30 },   -- Ferocity: power from critical strikes
  [13] = {  0, 55,  0,  0,  0 },   -- Pet Power
  [14] = { 50, 50, 45,  0, 30 },   -- Infinite Star
  [15] = { 72, 68, 70,  0, 50 },   -- Frozen Pulse
  [16] = { 62, 62, 62,  0, 38 },   -- Hemorrhage
  [17] = { 64, 64, 66,  0, 38 },   -- Venom
  [18] = { 60, 60, 60,  0, 36 },   -- Maiming
  [19] = { 66, 62, 60,  0, 38 },   -- Execution: likelier from behind
  [20] = {  0,  0,  0,  0,  0 },   -- Pyromancy: needs Fire damage
  [21] = { 70, 70, 70,  0, 42 },   -- Cinderfall
  [22] = { 56, 56, 56,  0, 34 },   -- Incineration
  [23] = {  0,  0,  0,  0,  0 },   -- Glaciation: needs Frost damage
  [24] = { 58, 58, 58,  0, 35 },   -- Permafrost: likelier on slowed targets
  [25] = {  0,  0,  0,  0,  0 },   -- Affliction: needs Shadow damage
  [26] = { 88, 88, 88,  0, 50 },   -- Decay: nearly always up
  [27] = { 56, 56, 56,  0, 34 },   -- Wilds
  [28] = {  0,  0,  0,  0,  0 },   -- Dissolution: needs Nature damage
  [29] = { 56, 56, 56,  0, 34 },   -- Judgement
  [30] = { 62, 62, 62,  0, 50 },   -- Stormchain
  [31] = { 60, 60, 60,  0, 36 },   -- Fire Blast
  [32] = { 60, 60, 60,  0, 36 },   -- Keeper's Sting
  [33] = { 60, 60, 60,  0, 36 },   -- Frost Arrow
  [34] = { 72, 10, 15,  0, 75 },   -- Flame Wrath: burns those next to you
  [35] = { 55, 55, 55,  0, 33 },   -- Ember Guardian
  [36] = { 55, 55, 55,  0, 33 },   -- Bound Spirit
  [72] = { 62, 62, 62,  0, 30 },   -- Crippler: below 20% health
  [73] = { 64, 64, 64,  0, 30 },   -- Opening Assault: above 75% health
  [74] = { 76, 76, 73, 45, 10 },   -- Reckless: critical strikes, more damage taken
  [75] = { 64, 62, 60,  0, 50 },   -- Shockwave
  -- Defensive
  [37] = { 50, 50, 50, 50, 95 },   -- Ironhide: Stamina
  [38] = { 28, 22,  8, 10, 88 },   -- Thick Hide: armor
  [39] = { 65, 65, 65, 65, 100 },  -- Resilience: less damage taken
  [40] = { 45, 45, 45, 45, 70 },   -- Warding: less magic damage taken
  [41] = { 25, 25, 15, 15, 82 },   -- Evasive: dodge
  [42] = { 22, 10,  0,  0, 80 },   -- Fortification: parry
  [43] = {  0,  0,  0,  0,  0 },   -- Shield Block: needs a shield
  [44] = { 48, 48, 50, 50, 66 },   -- Stalwart
  [45] = { 45, 45, 45, 45, 72 },   -- Bulwark
  [46] = { 47, 47, 47, 47, 70 },   -- Resurgence
  [47] = { 62, 62, 60, 20, 60 },   -- Vampirism
  [48] = { 44, 44, 42, 40, 50 },   -- Serenity
  [76] = { 20, 20, 20, 20, 72 },   -- Regrowth: healing received
  [77] = {  0,  0,  0,  0, 15 },   -- Juggernaut: half your speed
  [78] = { 28, 22, 22, 22, 38 },   -- Cornered
  [83] = {  0,  0,  0,  0,  0 },   -- Shieldwall: needs a shield
  [84] = {  5,  5,  5, 10, 70 },   -- Ox's Burden: health for damage
  -- Resource
  [49] = {  0,  0, 12, 50,  0 },   -- Spirit Surge
  [50] = {  0, 25, 38, 75,  0 },   -- Clarity: mana
  [51] = { 45, 45, 45, 88, 50 },   -- Fury: the resource back
  [52] = { 38, 35, 38, 72, 35 },   -- Frugality: lower costs
  [53] = { 10, 10, 25, 50, 10 },   -- Overflow: more mana, rage or energy
  [79] = { 10, 10, 10, 15, 60 },   -- Blood Rage: resource from damage taken
  [80] = { 20, 18, 20, 15, 12 },   -- Reaping: resource from kills
  [81] = { 50, 35, 40, 78, 40 },   -- Free Cast
  -- Utility
  [54] = { 20, 20, 20,  5, 58 },   -- Cold: slower attacks
  [55] = { 22, 22, 22,  5, 28 },   -- Lucky Freeze
  [56] = { 30, 28, 28,  5, 42 },   -- Concussion
  [57] = { 18, 15, 15,  0, 28 },   -- Shackling
  [58] = { 42, 42, 42, 15, 72 },   -- Frailty: the target deals less damage
  [59] = { 66, 58,  0,  0, 50 },   -- Rending: the target's armor
  [60] = { 10, 10, 72,  0, 15 },   -- Vulnerability: spell damage taken
  [61] = { 10,  5,  5,  5, 50 },   -- Thorns
  [62] = { 45, 35, 38, 30, 68 },   -- Fortified by Pain
  [63] = { 42, 40, 42, 10, 30 },   -- Bloodlust: haste from kills
  [64] = { 28, 25, 25,  8, 25 },   -- Second Wind
  [65] = {  0,  0,  0, 40,  0 },   -- Living Tide: periodic heals
  [66] = {  0,  0,  0, 85,  0 },   -- Mender's Surge: critical heals
  [67] = {  0,  0,  0, 82,  0 },   -- Sanctified Ward
  [87] = { 22, 22, 22, 22, 15 },   -- Swift Rider
  -- Mobility
  [68] = { 72, 72, 72, 72, 70 },   -- Speed
  [69] = { 45, 42, 45, 40, 50 },   -- Unbound
  [70] = { 62, 62, 60, 35, 40 },   -- Momentum
  [71] = { 40, 38, 40, 35, 45 },   -- Sure Step
  [82] = { 48, 48, 48, 48, 48 },   -- Trailblazer: out of combat
  [85] = { 55, 55, 55, 50, 10 },   -- Sprinter: speed for health
}

-- The class affixes, family 88 and up: six for each tree, in the server's order.
local FIRST_OWN = 88
local OWN = {
  85, 88, 75, 40, 60, 55,   62, 48, 62, 75, 74, 68,   78, 88, 72, 62, 74, 55,   -- Warrior
  35, 82, 78, 85, 90, 80,   72, 75, 85, 88, 75, 74,   80, 55, 40, 85, 88, 72,   -- Paladin
  82, 78, 60, 35, 66, 92,   82, 82, 40, 52, 70, 40,   42, 72, 84, 60, 92, 84,   -- Hunter
  78, 88, 62, 45, 80, 88,   48, 72, 55, 45, 70, 60,   45, 50, 35, 82, 58, 65,   -- Rogue
  88, 78, 60, 50, 82, 90,   30, 88, 78, 75, 80, 82,   78, 85, 85, 48, 80, 72,   -- Priest
  62, 86, 60, 76, 75, 82,   76, 82, 40, 52, 86, 82,   50, 55, 48, 86, 78, 52,   -- Death Knight
  80, 62, 82, 35, 82, 80,   78, 32, 48, 82, 84, 82,   60, 90, 78, 35, 88, 86,   -- Shaman
  70, 42, 80, 32, 80, 84,   84, 42, 78, 72, 82, 94,   74, 68, 40, 45, 70, 82,   -- Mage
  72, 82, 66, 62, 84, 88,   66, 72, 45, 74, 72, 82,   30, 80, 35, 50, 78, 86,   -- Warlock
  55, 82, 35, 86, 82, 84,   80, 58, 62, 60, 76, 80,   76, 55, 40, 84, 90, 88,   -- Druid
}

-- On a two-handed weapon every affix counts twice. These go there before others that are rated higher (the maintainer,
-- 2027-01-01), as long as the player has not chosen a place for them.
local ON_TWO_HANDS = {
  [8] = true,                 -- Devastation: 100% more critical damage instead of 50%
}
function W.WantsTwoHands(family) return ON_TWO_HANDS[family.id] or false end

-- Class affixes that work with an ability every tree of the class has.
local ANY_TREE = {}
for _, id in ipairs({
  92, 95,                                               -- Warrior: Execute, Battle Shout
  106, 114, 120,                                        -- Paladin: Divine Shield, Consecration, Hammer of Justice
  124, 126, 132, 133, 135, 136, 139,                    -- Hunter: Kill Command, shots, Disengage, Deterrence, trap
  145, 148, 149, 154,                                   -- Rogue: Cloak of Shadows, Evasion, Eviscerate, Vanish
  162, 165, 170,                                        -- Priest: Power Word: Shield, Flash Heal
  179, 180, 182, 183, 185, 186, 187, 189, 191, 192, 193, 194,   -- Death Knight
  197, 198, 203,                                        -- Shaman: Lightning Shield, Chain Lightning, Earthbind
  215, 217, 221, 227, 228, 229,                         -- Mage: Mana Shield, Blink, wards, novas, Ice Block
  232, 235, 240, 244,                                   -- Warlock: Corruption, Demonic Circle, Shadow Ward
  250,                                                  -- Druid: Barkskin
}) do ANY_TREE[id] = true end

-- For each class: its trees as the server names them, the role of each and what differs from the numbers
-- above, by role: `all` for every tree, [1] to [3] for one of them. `style`: how each tree deals damage.
local CLASSES = {
  WARRIOR = {
    trees = { "Arms", "Fury", "Protection" }, roles = { "damage", "damage", "tank" },
    damage = { style = { MELEE, MELEE, MELEE }, all = { [51] = 40, [81] = 52 } },
    tank = { all = { [43] = 88, [83] = 65 } },
  },
  PALADIN = {
    trees = { "Holy", "Protection", "Retribution" }, roles = { "heal", "tank", "damage" },
    damage = { style = { MELEE, MELEE, MELEE }, all = { [6] = 35, [50] = 25, [59] = 40, [60] = 45 } },
    tank = { all = { [43] = 75, [83] = 72, [50] = 30 } },
    heal = { all = { [2] = 85, [49] = 5, [65] = 10, [66] = 98 } },
  },
  HUNTER = {
    trees = { "Beast Mastery", "Marksmanship", "Survival" }, roles = { "damage", "damage", "damage" },
    damage = {
      style = { RANGED, RANGED, RANGED }, all = { [28] = 45 },
      [1] = { [13] = 100 },
      [3] = { [6] = 55, [20] = 55, [28] = 55, [60] = 35 },
    },
  },
  ROGUE = {
    trees = { "Assassination", "Combat", "Subtlety" }, roles = { "damage", "damage", "damage" },
    damage = {
      style = { MELEE, MELEE, MELEE },
      all = { [0] = 20, [1] = 78, [19] = 72, [28] = 55, [51] = 62, [52] = 60, [53] = 25, [81] = 78 },
      [1] = { [6] = 55, [17] = 72, [28] = 80, [60] = 40 },
    },
  },
  PRIEST = {
    trees = { "Discipline", "Holy", "Shadow" }, roles = { "heal", "heal", "damage" },
    damage = { style = { CASTER, CASTER, CASTER }, all = { [13] = 20, [17] = 75, [25] = 82 } },
    heal = { all = { [49] = 62 }, [1] = { [65] = 25, [66] = 60 }, [2] = { [65] = 65, [66] = 82 } },
  },
  DEATHKNIGHT = {
    trees = { "Blood", "Frost", "Unholy" }, roles = { "tank", "damage", "damage" },
    damage = {
      style = { MELEE, MELEE, MELEE },
      all = { [6] = 50, [13] = 10, [23] = 35, [25] = 30, [51] = 40, [52] = 15, [53] = 0, [81] = 25 },
      [1] = { [6] = 70 },
      [2] = { [23] = 75, [24] = 65, [60] = 50 },
      [3] = { [6] = 35, [13] = 90, [23] = 40, [25] = 75, [59] = 35, [60] = 50 },
    },
    tank = { all = { [23] = 35, [25] = 30, [51] = 40, [52] = 15, [53] = 0, [79] = 45, [81] = 25 } },
  },
  SHAMAN = {
    trees = { "Elemental", "Enhancement", "Restoration" }, roles = { "damage", "damage", "heal" },
    damage = {
      style = { CASTER, MELEE, CASTER }, all = { [20] = 40, [23] = 20, [28] = 82, [30] = 72 },
      [2] = { [0] = 25, [1] = 75, [2] = 25, [6] = 45, [13] = 25, [20] = 55, [23] = 30, [28] = 75, [30] = 68,
              [50] = 30, [59] = 45, [60] = 45 },
    },
    heal = { all = { [2] = 65, [49] = 5, [65] = 45 } },
  },
  MAGE = {
    trees = { "Arcane", "Fire", "Frost" }, roles = { "damage", "damage", "damage" },
    damage = {
      style = { CASTER, CASTER, CASTER }, all = { [13] = 10, [49] = 15 },
      [1] = { [2] = 60, [50] = 45 },
      [2] = { [20] = 78, [21] = 82 },
      [3] = { [13] = 50, [23] = 78, [24] = 75 },
    },
  },
  WARLOCK = {
    trees = { "Affliction", "Demonology", "Destruction" }, roles = { "damage", "damage", "damage" },
    damage = {
      style = { CASTER, CASTER, CASTER }, all = { [13] = 55, [49] = 25 },
      [1] = { [17] = 75, [25] = 82 },
      [2] = { [13] = 90, [20] = 55, [25] = 75 },
      [3] = { [20] = 75, [21] = 78, [25] = 35 },
    },
  },
  DRUID = {
    trees = { "Balance", "Feral", "Restoration" }, roles = { "damage", "damage", "heal" },
    damage = {
      style = { CASTER, MELEE, CASTER }, all = { [13] = 15, [28] = 70, [49] = 20 },
      [2] = { [0] = 45, [1] = 80, [13] = 0, [19] = 72, [28] = 0, [42] = 0, [49] = 0, [51] = 62, [52] = 60,
              [53] = 25, [81] = 78 },
    },
    -- as a bear: no parry, and no use for what needs Rake or Ferocious Bite
    tank = { all = { [0] = 10, [1] = 80, [38] = 98, [41] = 88, [42] = 0, [256] = 20, [258] = 78, [260] = 0, [261] = 0 } },
    heal = { all = { [2] = 45, [49] = 62, [65] = 95, [66] = 60 } },
  },
}
local ROLE_ORDER = { "damage", "tank", "heal" }
local NONE = {}

local me = {}                 -- class, tree, role, style, all, own: who the numbers are for
local points = {}             -- family id -> 0 to 100, for `me`

local function classOf() return select(2, UnitClass("player")) end

-- The tree with the most points, the first one on a tie, nil without talents: the server's own rule.
local function mainTree()
  local group = GetActiveTalentGroup and GetActiveTalentGroup() or 1
  local best, most = nil, 0
  for tree = 1, 3 do
    local _, _, spent = GetTalentTabInfo(tree, false, false, group)
    if (spent or 0) > most then best, most = tree, spent end
  end
  return best
end

-- Finds out who the numbers are for. role: "damage", "tank", "heal", or nil for the one of the talents.
-- Returns true when that is someone else than before.
function W.Read(role)
  local token = classOf()
  local class = CLASSES[token]
  if not class then return false end
  local tree = mainTree()
  if not role or not class[role] then role = tree and class.roles[tree] or "damage" end
  local growing = UnitLevel("player") < MAX_LEVEL
  if me.token == token and me.tree == tree and me.role == role and me.growing == growing then return false end
  local set = class[role]
  me = {
    token = token, class = class, tree = tree, role = role, growing = growing,
    style = role == "tank" and TANK or role == "heal" and HEAL or set.style[tree or 1],
    all = set.all or NONE, own = tree and set[tree] or NONE,
  }
  points = {}
  return true
end

-- "Fury Warrior, damage"
function W.Label()
  if not me.class then return "" end
  local name = LOCALIZED_CLASS_NAMES_MALE[me.token] or me.token
  if me.tree then name = me.class.trees[me.tree] .. " " .. name end
  return name .. ", " .. ROLE_NAMES[me.role]
end

-- The choices for the role button, nil for a class that only deals damage.
function W.Roles()
  local class, choices = CLASSES[classOf()], { { "auto", "automatic" } }
  if not class then return nil end
  for _, role in ipairs(ROLE_ORDER) do
    if class[role] then choices[#choices + 1] = { role, ROLE_NAMES[role] } end
  end
  return #choices > 2 and choices or nil
end

local function rate(family)
  local id = family.id
  local tuned = me.own[id] or me.all[id]
  if family.classMask == 0 then
    if id == EXPERIENCE then return me.growing and 95 or 0 end
    return tuned or (GENERAL[id] and GENERAL[id][me.style]) or UNRATED
  end
  local role
  for tree, name in ipairs(me.class.trees) do
    if name == family.spec then role = me.class.roles[tree] end
  end
  -- what helps healing is no use to a fighter and the other way round; protection helps everyone
  if family.category ~= 2 and (role == "heal") ~= (me.role == "heal") then return 0 end
  local worth = tuned or OWN[id - FIRST_OWN + 1] or UNRATED_OWN
  if me.tree and family.spec == me.class.trees[me.tree] then return worth end
  return ANY_TREE[id] and floor(worth * OTHER_TREE) or 0
end

-- What an affix of A.Families() is worth at rank V. Only ask for those the class can use.
function W.Of(family)
  if not me.class then return UNRATED end
  local worth = points[family.id]
  if not worth then
    worth = rate(family)
    points[family.id] = worth
  end
  return worth
end

function W.Word(worth)
  return worth >= 80 and "excellent" or worth >= 60 and "good" or worth >= 35 and "fair"
    or worth > 0 and "of little use" or "of no use"
end
