-- Testy porovnani gearu bez hry: lua5.1 tools/test_gear.lua .  (stuby WoW API, Gear.lua se nacte z adresare v arg[1])
local S = setmetatable({}, {})
getmetatable(S).__index = function() return S end
getmetatable(S).__call = function() return S end
setmetatable(_G, { __index = function(_, k) return S end })
local T = 0
function GetTime() return T end
local LVL = 60
function UnitLevel() return LVL end
function UnitClass() return 'x', CLASS end
function InCombatLockdown() return false end
DUALW = nil
CanDualWield = function() return DUALW end
local ITEMS = {}      -- link -> { loc=, lines= {text...} }
local EQ, BAG = {}, {}
function GetItemInfoInstant(link) local it = ITEMS[link] return 1, 2, 3, it and it.loc end
C_Item = { GetItemInfoInstant = function(l) return GetItemInfoInstant(l) end }
function GetInventoryItemLink(u, s) return EQ[s] end
local function td(link) local it = ITEMS[link] if not it then return nil end
  local l = {} for _, t in ipairs(it.lines) do l[#l+1] = { leftText = t } end return { lines = l } end
C_TooltipInfo = { GetInventoryItem = function(u, s) return td(EQ[s]) end, GetBagItem = function(b, s) return td(BAG[s]) end,
  GetHyperlink = td, GetItemByID = function() return nil end }
C_Container = { GetContainerNumSlots = function(b) return b == 0 and 20 or 0 end,
  GetContainerItemInfo = function(b, s) return BAG[s] and { hyperlink = BAG[s] } or nil end }
local ns = {}
ns.pc = function(f, ...) if type(f) ~= 'function' then return nil end
  return (function(ok, ...) if ok then return ... end return nil end)(pcall(f, ...)) end
ns.safe = function(v) return v end
ns.safeNum = function(v) return type(v) == 'number' and v or nil end
ns.safeBool = function(v) if type(v) == 'boolean' then return v end return nil end
ns.db = {}
ns.known = function() return false end
setmetatable(ns, { __index = function() return nil end })
CLASS = 'MAGE' ns.class = CLASS
assert(loadfile(arg[1] .. '/Gear.lua'))('ClaudeMaster', ns)
local G = ns.Gear
local function item(name, loc, lines) local link = '|Hitem:' .. name:byte(1) .. name:len() .. ':0|h[' .. name .. ']|h'
  ITEMS[link] = { loc = loc, lines = lines } return link end
local function setup(cls, spec, eq, bag) CLASS = cls ns.class = cls ns.db.gearSpec = spec ns.db.gearSpecFor = nil
  EQ, BAG = eq or {}, bag or {} T = T + 100 G.invalidate() G.clearTipCache() end
local fails = 0
local function check(name, cond, ...) print((cond and 'PASS ' or 'FAIL ') .. name, ...) if not cond then fails = fails + 1 end end

-- 1) Paladin (bez DW): offhand-only zbran -> nic
local ohw = item('OH Sword', 'INVTYPE_WEAPONOFFHAND', { 'Off Hand', '(20.0 damage per second)', '+10 Strength' })
local mh1 = item('Mace', 'INVTYPE_WEAPON', { 'One-Hand', '(30.0 damage per second)', '+5 Strength' })
local sh = item('Shield', 'INVTYPE_SHIELD', { '1000 Armor', '20 Block', '+5 Stamina' })
DUALW = false
setup('PALADIN', 'ret', { [16] = mh1, [17] = sh })
check('paladin OH weapon = nil', G.compare(ohw, (G.parse(td(ohw)))) == nil)

-- 2) Hunter s DW, na sobe obourucka, v batohu 1H zbran (jedina) a nic dalsiho
DUALW = true
local two = item('Polearm', 'INVTYPE_2HWEAPON', { 'Two-Hand', '(40.0 damage per second)', '+20 Agility' })
local h1 = item('Axe', 'INVTYPE_WEAPON', { 'One-Hand', '(30.0 damage per second)', '+15 Agility' })
setup('HUNTER', 'hunter', { [16] = two }, { [1] = h1 })
local pct, old, slot, new, oldv, partner = G.compare(h1, (G.parse(td(h1))))
check('hunter 1H vs 2H: slot 16, no self-partner', pct ~= nil and slot == 16 and partner == nil, pct, slot, new, oldv, partner)

-- 3) Hunter: dve ruzne 1H v batohu -> parak je ta druha (v offhandu s polovicnim DPS)
local h2 = item('Dagger', 'INVTYPE_WEAPON', { 'One-Hand', '(20.0 damage per second)', '+10 Agility' })
setup('HUNTER', 'hunter', { [16] = two }, { [1] = h1, [2] = h2 })
pct, old, slot, new, oldv, partner = G.compare(h1, (G.parse(td(h1))))
check('hunter 1H vs 2H: partner = other 1H', slot == 16 and partner == h2, partner, new)
-- new = Axe (15 agi + 30 dps*1) + Dagger (10 agi + 20*1 - 0.5*20*1)
check('  OH dps halved', math.abs(new - (15 + 30 + 10 + 20 - 10)) < 1e-6, new)

-- 4) Hunter: melee DPS vs ranged DPS
local bow = item('Bow', 'INVTYPE_RANGED', { 'Ranged', '(20.0 damage per second)', '+5 Agility' })
local st = (G.parse(td(bow)))
check('bow dps -> rdps', st.rdps == 20 and st.dps == nil)
check('hunter bow score uses rdps 6', math.abs(G.score(st) - (20 * 6 + 5)) < 1e-6, G.score(st))
check('hunter 2H melee dps weight small', math.abs(G.score((G.parse(td(two)))) - (40 * 1 + 20)) < 1e-6, G.score((G.parse(td(two)))))

-- 5) Mage: hulka ma hodnotu
local wand = item('Wand', 'INVTYPE_RANGEDRIGHT', { 'Ranged', '(30.0 damage per second)', '+3 Intellect' })
setup('MAGE', 'frost', {})
LVL = 30
check('mage lvl30 wand dps counts', G.score((G.parse(td(wand)))) > 30, G.score((G.parse(td(wand)))))
LVL = 60

-- 6) Unikatni prsten: nosis jeden stejny v 11, horsi prsten v 12 -> muze nahradit jen slot 11
local ringU = item('Unique Ring', 'INVTYPE_FINGER', { 'Unique', '+10 Intellect' })
local ringU2 = 'item:' .. 'x2'   -- jina kopie, jiny link, stejne ID
ringU2 = ringU:gsub('|h%[', ':9|h[')
ITEMS[ringU2] = ITEMS[ringU]
local weak = item('Weak Ring', 'INVTYPE_FINGER', { '+1 Intellect' })
setup('MAGE', 'frost', { [11] = ringU, [12] = weak })
pct, old, slot = G.compare(ringU2, (G.parse(td(ringU2))))
check('unique ring only replaces its twin', slot == 11, slot, pct)
pct, old, slot = G.compare(item('Other Ring', 'INVTYPE_FINGER', { '+5 Intellect' }), (G.parse({ lines = { { leftText = "+5 Intellect" } } })))
check('normal ring replaces weaker slot', slot == 12, slot)

-- 7) Alt-mage porovnavany z hunterova klienta: offhand zbran nejde
DUALW = true
setup('HUNTER', 'hunter', {})
local altEq = { [16] = { link = mh1, st = (G.parse(td(mh1))), loc = 'INVTYPE_WEAPON' } }
check('alt mage OH weapon = nil', G.compare(ohw, (G.parse(td(ohw))), G.weightsFor('frost', 60), altEq, 'MAGE', 60) == nil)
-- alt mage: 1H jen do main hand
pct, old, slot = G.compare(h2, (G.parse(td(h2))), G.weightsFor('frost', 60), altEq, 'MAGE', 60)
check('alt mage 1H -> slot 16', slot == 16 or pct == nil, slot)

-- 8) Paladin 2H vs 1H+stit, a hover na nasazenou obourucku
DUALW = false
setup('PALADIN', 'ret', { [16] = mh1, [17] = sh })
pct, old, slot, new, oldv = G.compare(two, (G.parse(td(two))))
check('2H vs MH+shield sums both', slot == 16 and oldv > G.score((G.parse(td(mh1)))), oldv)
setup('PALADIN', 'ret', { [16] = two })
check('hover worn 2H = nil', G.compare(two, (G.parse(td(two)))) == nil)
-- paladin s obouruckou, stit v batohu, porovnava 1H -> parak stit
setup('PALADIN', 'ret', { [16] = two }, { [3] = sh })
pct, old, slot, new, oldv, partner = G.compare(mh1, (G.parse(td(mh1))))
check('paladin 1H vs 2H partner shield', slot == 16 and partner == sh, partner)
-- stit bez 1H v batohu -> nil
setup('PALADIN', 'ret', { [16] = two }, {})
check('shield vs 2H without 1H = nil', G.compare(sh, (G.parse(td(sh)))) == nil)

-- 9) Enh-like DW: 1H do offhandu vs nasazeny offhand -> DPS napul
DUALW = true
setup('HUNTER', 'hunter', { [16] = h1, [17] = h2 })
local h3 = item('Sword', 'INVTYPE_WEAPON', { 'One-Hand', '(25.0 damage per second)', '+12 Agility' })
pct, old, slot, new, oldv = G.compare(h3, (G.parse(td(h3))))
check('DW 1H picks best gain slot', slot == 17, slot, new, oldv)

-- 10) custom vahy bez rdps: rdps = dps
ns.db.gearSpec, ns.db.gearWeights = 'custom', { dps = 7 }
check('custom weights rdps falls back to dps', G.score((G.parse(td(bow))), ns.db.gearWeights) == 140)
-- 11) Warlock: obecny "chance to hit by 1%" na caster itemu = spell hit (Spellweaver's Turban vs Crown)
ns.db.gearSpec, ns.db.gearWeights = nil, nil
local turban = item('Spellweaver Turban', 'INVTYPE_HEAD', { '73 Armor', '+13 Spirit', 'Equip: Improves your chance to hit by 1%.',
  'Equip: Increases damage and healing done by magical spells and effects by up to 33.' })
local crown = item('Crown Hollow Queen', 'INVTYPE_HEAD', { '81 Armor', '+23 Stamina', '+18 Intellect',
  'Equip: Increases damage and healing done by magical spells and effects by up to 29.', 'Equip: Your spells pierce 3 Magical Resistance.' })
setup('WARLOCK', 'destro', { [1] = turban })
st = (G.parse(td(turban)))
check('caster generic hit -> sphit', st.sphit == 1 and st.hit == nil)
pct = G.compare(crown, (G.parse(td(crown))))
check('destro: crown is not upgrade over turban', pct == nil or pct < 0, pct)
check('melee hit item keeps hit', (G.parse({ lines = { { leftText = '+10 Agility' }, { leftText = 'Equip: Improves your chance to hit by 1%.' } } })).hit == 1)
-- 12) Classic formulace Equip radku (nalezeno simulatorem tools/sim.lua)
local function p1(t) return (G.parse({ lines = { { leftText = 'x' }, { leftText = t } } })) end
check('Equip: +20 Attack Power', p1('Equip: +20 Attack Power.').ap == 20)
check('Equip: +24 ranged Attack Power', p1('Equip: +24 ranged Attack Power.').rap == 24 and p1('Equip: +24 ranged Attack Power.').ap == nil)
check('feral AP', p1('Equip: +30 Attack Power in Cat, Bear, and Dire Bear forms only.').feralap == 30)
check('AP vs undead not counted', p1('Equip: +45 Attack Power when fighting Undead.').ap == nil)
check('Increased Defense +7', p1('Equip: Increased Defense +7.').def == 7)
check('spell pen classic text', p1('Equip: Decreases the magical resistances of your spell targets by 10.').sppen == 10)
check('Forever decimal hit 1.1%', p1('Equip: Improves your chance to hit by 1.1%.').hit == 1.1)
check('Forever decimal crit 1.0%', p1('Equip: Improves your chance to get a critical strike by 1.0%.').crit == 1)
check('Forever haste', p1('Equip: Increases your attack speed and casting speed by 1.5%.').haste == 1.5)
check('Forever expertise', p1('Equip: Reduces chance to be Dodged or Parried by 1.0%.').expertise == 1)
check('Forever Dodge capital', p1('Equip: Increases your chance to Dodge an attack by 1.0%.').dodge == 1)
check('Block Value', p1('Equip: Increases the Block Value of your shield by 20.').block == 20)
-- 13) sety: aktivni bonusy cele, budouci pomerne (n/prah * SET_FUTURE)
do
  local set = { name = 'T', b = { { th = 2, st = { sp = 10 } }, { th = 4, st = { sp = 20 } } } }
  local w = { sp = 1 }
  local f = G.SET_FUTURE
  check('set value 0 pieces', G.setValue(set, 0, w) == 0)
  check('set value 1 piece (future)', math.abs(G.setValue(set, 1, w) - (10 * 0.5 * f + 20 * 0.25 * f)) < 1e-9, G.setValue(set, 1, w))
  check('set value 2 pieces', math.abs(G.setValue(set, 2, w) - (10 + 20 * 0.5 * f)) < 1e-9)
  check('set value 4 pieces', G.setValue(set, 4, w) == 30)
end
-- 14) trinket bez statu pro spec: ne "-101 %", ale "nic pro tvuj spec" / "situacni efekt"
do
  local icon = item('Vilebranch Icon', 'INVTYPE_TRINKET', { 'Trinket', 'Equip: Increases damage and healing done by magical spells and effects by up to 15.' })
  local clasp = item('Postal Clasp', 'INVTYPE_TRINKET', { 'Trinket', '+10 Frost Resistance', 'Equip: Increases running and swimming speed by 5%.' })
  setup('WARLOCK', 'destro', { [13] = icon, [14] = icon })
  local lines = {}
  local tt = { AddLine = function(_, t) lines[#lines + 1] = t end }
  local st2, bl, rq, fl = G.parse(td(clasp))
  G.myTip(tt, clasp, st2, bl, rq, fl)
  local all = table.concat(lines, ' ')
  check('no -101 %', not all:find('%-101') and not all:find('%-100'), all)
  check('situational text', all:find('situacni') ~= nil, all)
  check('rounding -12.3 -> -12', math.floor(-0.123 * 100 + 0.5) == -12)
end
print(fails == 0 and 'ALL OK' or (fails .. ' FAILED'))
