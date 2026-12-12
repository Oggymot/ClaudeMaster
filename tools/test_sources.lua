-- Offline test zdroju itemu (Seznam prani, Dropy, Craft) nad skutecnymi daty ForeverDB a Dungeon Journalu.
-- Nic z toho nejde do addonu. Spusteni:
--   lua5.1 tools/test_sources.lua <ClaudeMaster> <ForeverDB addon dir> <ForeverDungeonJournal dir> [trida] [level]
-- ForeverDB: git clone https://github.com/foreverfraddons/forever-db (adresar ForeverDB/ uvnitr)
-- DungeonJournal: kopie nainstalovaneho addonu (Core/, Data/, Localization/Content_NewDungeons.lua, Systems/Raids.lua)
-- Vystup: co by addon nabidl kazde tride / levelu (bez hodnoceni statu: kazdy nositelny item = vylepseni)
-- a nezavisla kontrola "jde to na WoW Forever ziskat?" -> FAIL radky + exit 1.
local CM, FDBDIR, FDJDIR, ONLYCLASS, ONLYLVL = arg[1], arg[2], arg[3], arg[4], tonumber(arg[5])
assert(CM and FDBDIR and FDJDIR, 'pouziti: lua5.1 tools/test_sources.lua <ClaudeMaster> <ForeverDB> <FDJ> [trida] [level]')

-- univerzalni stub WoW API
local S = setmetatable({}, {})
getmetatable(S).__index = function() return S end
getmetatable(S).__call = function() return S end
-- globalni tabulky addonu (X = X or {}) nesmi dostat stub
setmetatable(_G, { __index = function(_, k)
  if type(k) == 'string' and (k:find('^ForeverDB') or k:find('^ForeverDungeonJournal') or k:find('^ClaudeMaster')) then return nil end
  return S
end })
issecretvalue = function() return false end
local T = 1000
function GetTime() return T end
function GetServerTime() return 1797033600 end   -- 2026-12-11
time = os.time
local LVL, CLASS, FACTION = 60, 'WARLOCK', 'Alliance'
function UnitLevel() return LVL end
function UnitClass() return CLASS, CLASS end
function UnitFactionGroup() return FACTION end
function UnitRace() return 'Human', 'Human' end
function InCombatLockdown() return false end
function GetLocale() return 'enUS' end
LOCALIZED_CLASS_NAMES_MALE = { WARRIOR = 'Warrior', PALADIN = 'Paladin', HUNTER = 'Hunter', ROGUE = 'Rogue', PRIEST = 'Priest',
  SHAMAN = 'Shaman', MAGE = 'Mage', WARLOCK = 'Warlock', DRUID = 'Druid' }
LOCALIZED_CLASS_NAMES_FEMALE = LOCALIZED_CLASS_NAMES_MALE
local timers = {}
C_Timer = { After = function(_, f) timers[#timers + 1] = f end, NewTicker = function() return S end }
local function runTimers()
  local n = 0
  while #timers > 0 do
    local f = table.remove(timers, 1)
    T = T + 0.5
    f()
    n = n + 1
    assert(n < 100000, 'nekonecna smycka timeru')
  end
end
-- kolik bitu ma trida v allowableClass
local CBIT = { WARRIOR = 1, PALADIN = 2, HUNTER = 4, ROGUE = 8, PRIEST = 16, SHAMAN = 64, MAGE = 128, WARLOCK = 256, DRUID = 1024 }
local CORDER = { 'WARRIOR', 'PALADIN', 'HUNTER', 'ROGUE', 'PRIEST', 'SHAMAN', 'MAGE', 'WARLOCK', 'DRUID' }
local INVT = { 'INVTYPE_HEAD', 'INVTYPE_NECK', 'INVTYPE_SHOULDER', 'INVTYPE_BODY', 'INVTYPE_CHEST', 'INVTYPE_WAIST', 'INVTYPE_LEGS',
  'INVTYPE_FEET', 'INVTYPE_WRIST', 'INVTYPE_HAND', 'INVTYPE_FINGER', 'INVTYPE_TRINKET', 'INVTYPE_WEAPON', 'INVTYPE_SHIELD',
  'INVTYPE_RANGED', 'INVTYPE_CLOAK', 'INVTYPE_2HWEAPON', 'INVTYPE_BAG', 'INVTYPE_TABARD', 'INVTYPE_ROBE', 'INVTYPE_WEAPONMAINHAND',
  'INVTYPE_WEAPONOFFHAND', 'INVTYPE_HOLDABLE', 'INVTYPE_AMMO', 'INVTYPE_THROWN', 'INVTYPE_RANGEDRIGHT', 'INVTYPE_QUIVER', 'INVTYPE_RELIC' }

-- ForeverDB (soubory podle .toc)
do
  local toc = assert(io.open(FDBDIR .. '/ForeverDB.toc')):read('*a')
  for f in toc:gmatch('[^\r\n]+') do
    if f:match('%.lua$') then assert(loadfile(FDBDIR .. '/' .. f))() end
  end
end
local D = ForeverDB
assert(D and D.item and D.drop, 'ForeverDB se nenacetla')
-- FDJ itemy, ktere ForeverDB nezna (T1 kusy): typ z FDJ textu slotu
local FDJSLOT = {}
local function idid(id)
  if type(id) == 'string' then id = tonumber(id:match('item:(%d+)')) end
  return tonumber(id)
end
local function instant(id)
  id = idid(id)
  local it = id and D.item[id]
  if it then return id, nil, nil, INVT[it[7] or 0] or '', nil, it[5], it[6] end
  local fs = id and FDJSLOT[id]
  if fs then return id, nil, nil, fs, nil, 4, nil end
  return nil
end
C_Item = { GetItemInfoInstant = instant, IsItemDataCachedByID = function() return true end,
  RequestLoadItemDataByID = function() end, GetItemIconByID = function() return 'icon' end }
GetItemInfoInstant = instant
GetItemInfo = function(id) return 'x' end
C_TooltipInfo = { GetItemByID = function(id) return { id = id, lines = { { leftText = 'x' }, { leftText = 'y' } } } end,
  GetHyperlink = function() return nil end }

-- Dungeon Journal
do
  local FDJ = {}
  for _, f in ipairs({ 'Core/Bootstrap.lua', 'Localization/Content_NewDungeons.lua', 'Data/Dungeons.lua', 'Data/SharedLoot.lua',
    'Data/DungeonEntrances.lua', 'Data/Bosses.lua', 'Data/QuestMaps.lua', 'Data/QuestChains.lua', 'Data/QuestRewards.lua',
    'Data/QuestShareability.lua', 'Data/QuestUpdates.lua', 'Data/Breadcrumbs.lua', 'Data/DungeonAliases.lua', 'Systems/Raids.lua' }) do
    local c = loadfile(FDJDIR .. '/' .. f)
    if c then local ok, e = pcall(c, 'ForeverDungeonJournal', FDJ) if not ok then print('FDJ chyba', f, e) end
    else print('FDJ chybi soubor', f) end
  end
  assert(ForeverDungeonJournal_NS and ForeverDungeonJournal_NS.DB, 'DJ se nenacetl')
end

-- ClaudeMaster
local ns = { enabled = true, db = {} }
ns.pc = function(f, ...) if type(f) ~= 'function' then return nil end
  return (function(ok, ...) if ok then return ... end return nil end)(pcall(f, ...)) end
ns.safe = function(v) return v end
ns.safeNum = function(v) return type(v) == 'number' and v or nil end
ns.safeBool = function(v) if type(v) == 'boolean' then return v end if type(v) == 'number' then return v ~= 0 end return nil end
ns.known = function() return false end
ns.coin = function(c) return tostring(c) end
for _, f in ipairs({ 'MobDB.lua', 'Gear.lua', 'Route.lua', 'Explore.lua' }) do
  local c = assert(loadfile(CM .. '/' .. f))
  local ok, e = pcall(c, 'ClaudeMaster', ns)
  if not ok then print('chyba pri nacteni', f, e) end
end
local R, X, G = ns.Route, ns.Explore, ns.Gear
assert(R and X and G, 'ClaudeMaster moduly se nenacetly')
assert(R.load())
pcall(ns.MobDB.buildCache)
-- T1 kusy z DJ: slot podle tokenu
for id, e in pairs(R.fdjLoot() or {}) do
  if e.token and not D.item[id] then
    local tok = D.item[e.token]
    FDJSLOT[id] = ({ 'INVTYPE_HEAD', 'INVTYPE_SHOULDER', 'INVTYPE_CHEST', 'INVTYPE_HAND', 'INVTYPE_LEGS', 'INVTYPE_FEET' })[
      (function() for i, l in ipairs(R.T1_TOKENS) do for _, t in ipairs(l) do if t == e.token then return i end end end end)() or 1]
  end
end
-- hodnoceni bez statu: nositelny item = vylepseni; trida podle allowableClass (jako radek "Classes:")
local realCanWear = G.canWear
local function classesLine(id)
  local it = D.item[id]
  local m = it and tonumber(it[9])
  if not m or m <= 0 or m == 32767 or m == 1535 or m == 1503 then return nil end
  local l = {}
  for _, c in ipairs(CORDER) do if math.floor(m / CBIT[c]) % 2 == 1 then l[#l + 1] = LOCALIZED_CLASS_NAMES_MALE[c] end end
  return table.concat(l, ', ')
end
ns.Gear = setmetatable({
  parse = function(data) return { x = 1 }, false, nil, { classes = classesLine(data.id) } end,
  -- 'vylepseni' = item level (vyssi = lepsi), at Seznam prani vybira jako ve hre nejsilnejsi kusy (tam byvaji chyby)
  compare = function(link) local id = idid(link) local it = id and D.item[id] return ((it and it[4]) or 70) / 100 end,
  equipped = function() return {} end,
  invalidate = function() end,
  canWear = realCanWear,
  myProfs = function() return {} end,
}, { __index = G })

------------------------------------------------------------------------------------------
-- Nezavisla kontrola dostupnosti (orakulum): neopisuje logiku addonu, jen tvrda fakta o WoW Forever
------------------------------------------------------------------------------------------
-- instance, ktere na Foreveru nejsou (map id ze spw)
local CLOSED = { [409] = 'Molten Core', [469] = 'Blackwing Lair', [309] = "Zul'Gurub", [509] = 'AQ20', [531] = 'AQ40', [533] = 'Naxxramas' }
-- sety, ktere na Foreveru nejsou (T1 z MC, T2, T2.5, T3, ZG a AQ sety; Forever ma vlastni T1 z tokenu)
local CLOSEDSET = {}
local SETWORDS = { 'Cenarion', 'Lawbringer', 'Giantstalker', 'Nightslayer', 'Prophecy', 'Earthfury', 'Arcanist', 'Felheart', 'Might',
  'Stormrage', 'Judgement', 'Dragonstalker', 'Bloodfang', 'Transcendence', 'Ten Storms', 'Netherwind', 'Nemesis', 'Wrath',
  'Genesis', 'Avenger', 'Striker', 'Deathdealer', 'Oracle', 'Stormcaller', 'Enigma', 'Doomcaller', 'Conqueror',
  'Dreamwalker', 'Redemption', 'Cryptstalker', 'Bonescythe', 'Faith', 'Earthshatter', 'Frostfire', 'Plagueheart', 'Dreadnaught',
  "Haruspex", "Freethinker", "Predator", "Madcap", "Confessor", "Augur", "Illusionist", "Demoniac", "Vindicator",
  'Symbols of Unending Life', 'Battlegear of Unyielding Strength', 'Emblems of Veiled Shadows', 'Gift of the Gathering Storm',
  'Trappings of the Unseen Path', 'Trappings of Vaulted Secrets', 'Implements of Unspoken Names', 'Finery of Infinite Wisdom',
  'Battlegear of Eternal Justice' }
for sid, s in pairs(type(D.iset) == 'table' and D.iset or {}) do
  local n = type(s) == 'table' and s.n
  if type(n) == 'string' then
    for _, w in ipairs(SETWORDS) do
      -- PvP sety (Field Marshal's Redemption...) ano, ty na Foreveru jsou
      local pvp = n:find("Marshal's") or n:find("Commander's") or n:find("Warlord's") or n:find("General's") or n:find("Champion's") or n:find("Lieutenant") or n:find("Legionnaire") or n:find('Blood Guard')
      if n:find(w, 1, true) and not pvp and not n:find('Glory') and not n:find('Justice Batt') then
        for _, iid in ipairs(type(s.items) == 'table' and s.items or {}) do CLOSEDSET[iid] = n end
      end
    end
  end
end
local function spawnsOnlyClosed(npc)
  local l = D.spw and D.spw['c' .. npc]
  if type(l) ~= 'table' or #l == 0 then return nil end
  for _, e in ipairs(l) do if not CLOSED[e[1]] then return false end end
  return CLOSED[l[1][1]]
end
-- bossove, kteri na Foreveru nejsou (raidy MC/BWL/ZG/AQ/Naxx + world bossove, k 6. 12. 2026 zadni)
local CLOSEDNPC = {}
for _, n in ipairs({ 'Lucifron', 'Magmadar', 'Gehennas', 'Garr', 'Baron Geddon', 'Shazzrah', 'Sulfuron Harbinger',
  'Golemagg the Incinerator', 'Majordomo Executus', 'Ragnaros', 'Razorgore the Untamed', 'Vaelastrasz the Corrupt',
  'Broodlord Lashlayer', 'Firemaw', 'Ebonroc', 'Flamegor', 'Chromaggus', 'Nefarian', 'Hakkar', 'Bloodlord Mandokir',
  'Ossirian the Unscarred', "C'Thun", 'Ouro', "Kel'Thuzad", 'Sapphiron', 'Lord Kazzak', 'Azuregos', 'Emeriss', 'Lethon',
  'Taerar', 'Ysondre' }) do CLOSEDNPC[n] = true end
-- questy z zavreneho obsahu (AQ, Naxx, BWL, MC)
local CLOSEDQUEST = { ['The Fall of Ossirian'] = 1, ['The Savior of Kalimdor'] = 1, ['The Lord of Blackrock'] = 1,
  ['Rise, Thunderfury!'] = 1, ['The Path of the Conqueror'] = 1, ['The Path of the Protector'] = 1, ['The Path of the Invoker'] = 1,
  ['The Balance of Light and Shadow'] = 1, ['Glacial Wrists'] = 1, ['Glacial Vest'] = 1, ['Glacial Gloves'] = 1, ['Glacial Cloak'] = 1,
  ['Polar Tunic'] = 1, ['Polar Gloves'] = 1, ['Polar Bracers'] = 1, ['Icy Scale Gauntlets'] = 1, ['Icy Scale Breastplate'] = 1,
  ['Icy Scale Bracers'] = 1, ['Icebane Gauntlets'] = 1, ['Icebane Bracers'] = 1, ['Icebane Breastplate'] = 1,
  ['The Nightmare Manifests'] = 1, ['The Wrath of Neptulon'] = 1, ['The Only Prescription'] = 1,
  ['Signet of the Dukes'] = 1, ['Scepter of the Council'] = 1, ['Abyssal Contacts'] = 1 }
local AVNPC = { ['Ivus the Forest Lord'] = 1, ['Lokholar the Ice Lord'] = 1 }
for _, n in ipairs({ 'Lumbering Horror', 'Spirit of the Damned', 'Bone Witch', 'Scorn', 'Qiraji Captain', "Qiraji Captain Ka'ark",
    'Qiraji Lieutenant', 'Qiraji Lieutenant Jo-rel', 'Qiraji Lieutenant General', 'Qiraji Officer', 'Qiraji Officer Zod',
    'Eroded Anubisath Warbringer' }) do CLOSEDNPC[n] = true end
-- aspon jeden zdroj, o kterem nezavisle vime, ze na Foreveru je
local function evidence(id)
  if D.vend and D.vend[id] then return 'vendor' end
  if R.fdjLoot()[id] then return 'DJ' end
  if X.craftIndex()[id] then return 'craft' end
  local dl = D.drop[id]
  local nospawn = 0
  for j = 1, #(dl or {}) - 1, 2 do
    local n = D.npc[dl[j]]
    if n and AVNPC[n[1]] then return 'drop (Alterac Valley)' end
    -- world drop: aspon 3 mobove, kteri nejsou v zavrenem obsahu (sance 0 = neznama)
    if spawnsOnlyClosed(dl[j]) ~= false or (D.spm and D.spm['c' .. dl[j]]) then if not (n and CLOSEDNPC[n[1]]) then nospawn = nospawn + 1 end end
  end
  if nospawn >= 3 then return 'drop (world drop)' end
  for j = 1, #(dl or {}) - 1, 2 do
    local n = D.npc[dl[j]]
    if (dl[j + 1] or 0) > 0 and not (n and CLOSEDNPC[n[1]]) and spawnsOnlyClosed(dl[j]) == false then return 'drop' end
    if (dl[j + 1] or 0) > 0 and not (n and CLOSEDNPC[n[1]]) and D.spm and D.spm['c' .. dl[j]] then return 'drop' end
  end
  local ol = D.odrop and D.odrop[id]
  for j = 1, #(ol or {}) - 1, 2 do
    local l = D.spw and D.spw['o' .. ol[j]]
    if type(l) == 'table' then for _, e in ipairs(l) do if not CLOSED[e[1]] then return 'objekt' end end end
  end
  for _, q in ipairs(D.rew and D.rew[id] or {}) do
    local qi = D.quest[q]
    if qi and not CLOSEDQUEST[qi[1]] and not (D.qgone and D.qgone[q]) and not (D.qnoclient and D.qnoclient[q]) then return 'quest' end
  end
  return nil
end
-- proc item NEJDE ziskat (nil = v poradku / nevime)
local function whyNot(id, cls)
  if CLOSEDSET[id] then return 'set ' .. CLOSEDSET[id] .. ' (na Foreveru neni)' end
  local it = D.item[id]
  local m = it and tonumber(it[9])
  if m and m > 0 and m ~= 32767 and math.floor(m / CBIT[cls]) % 2 == 0 then return 'jina trida (allowableClass ' .. m .. ')' end
  if D.nyi and D.nyi['i' .. id] then return 'nyi: nikdy implementovano na Foreveru' end
  if not evidence(id) then return 'zadny overitelne dostupny zdroj' end
  return nil
end
-- popis zdroju itemu (pro rucni kontrolu)
local function sources(id)
  local p = {}
  local dl = D.drop[id]
  if dl then
    local s = {}
    for j = 1, math.min(#dl - 1, 6), 2 do
      local n = D.npc[dl[j]]
      local cl = spawnsOnlyClosed(dl[j])
      s[#s + 1] = ('%s%s %.1f%%'):format(n and n[1] or ('npc ' .. dl[j]), cl and (' [' .. cl .. ']') or '', (dl[j + 1] or 0) / 100)
    end
    p[#p + 1] = 'drop: ' .. table.concat(s, ', ') .. (#dl > 6 and ' ...' or '')
  end
  if D.rew and D.rew[id] then
    local s = {}
    for _, q in ipairs(D.rew[id]) do
      local qi = D.quest[q]
      s[#s + 1] = (qi and qi[1] or ('q' .. q)) .. ((D.qgone and D.qgone[q]) and ' [qgone]' or '') .. ((D.qnoclient and D.qnoclient[q]) and ' [qnoclient]' or '')
    end
    p[#p + 1] = 'quest: ' .. table.concat(s, ', ')
  end
  if D.vend and D.vend[id] then p[#p + 1] = 'vendor' end
  if D.odrop and D.odrop[id] then p[#p + 1] = 'objekt' end
  local fe = R.fdjLoot()[id]
  if fe then p[#p + 1] = 'DJ: ' .. (fe.boss or '?') .. ' / ' .. (fe.dungeon or '?') .. (fe.token and (' token ' .. fe.token) or '') end
  local c = X.craftIndex()[id]
  if c then p[#p + 1] = 'craft ' .. c.prof .. ' recept ' .. (c.pat and (c.pat .. ' ' .. c.psrc) or 'trener') end
  return table.concat(p, ' | ')
end
-- itemy z vystupu (radky s link = 'item:ID')
local function ids(out)
  local r = {}
  for _, row in ipairs(out or {}) do local id = type(row.link) == 'string' and tonumber(row.link:match('item:(%d+)')) if id then r[#r + 1] = { id, row } end end
  return r
end
local function run(fn, slot)
  local res
  local first = X[fn](function(out) res = out end, slot)
  runTimers()
  return res or first
end

local fails, total = 0, 0
local classes = ONLYCLASS and { ONLYCLASS:upper() } or CORDER
local levels = ONLYLVL and { ONLYLVL } or { 20, 30, 40, 50, 55, 58, 60 }
local SLOTS = X.SLOTS
for _, cls in ipairs(classes) do
  CLASS = cls ns.class = cls
  for _, L in ipairs(levels) do
    LVL = L
    local seen = {}
    local function check(kind, out, slot)
      for _, e in ipairs(ids(out)) do
        local id = e[1]
        total = total + 1
        local why = whyNot(id, cls)
        local key = kind .. id
        if why and not seen[key] then
          seen[key] = true
          fails = fails + 1
          local it = D.item[id]
          print(('FAIL %s lvl %d %s%s: %s (%d) - %s  [%s]'):format(cls, L, kind, slot and ('/' .. slot) or '', it and it[1] or (e[2].title or '?'), id, why, sources(id)))
        end
      end
    end
    local wl = run('wishlist')
    check('Seznam prani', wl)
    if os.getenv('VERBOSE') then
      for _, e in ipairs(ids(wl)) do print(('  %s %d prani: %s (%d) <- %s'):format(cls, L, D.item[e[1]] and D.item[e[1]][1] or '?', e[1], sources(e[1]))) end
    end
    check('Dropy', run('drops'))
    check('Craft', run('crafts'))
    if os.getenv('SLOTS') then
      for _, sl in ipairs(SLOTS) do
        local o = run('wishlist', sl)
        check('Seznam prani', o, sl)
        if os.getenv('VERBOSE') then
          for k, e in ipairs(ids(o)) do if k <= (tonumber(os.getenv('TOPN')) or 8) then print(('  %s %d %s: %s (%d) <- %s'):format(cls, L, sl, D.item[e[1]] and D.item[e[1]][1] or (e[2].title or '?'), e[1], sources(e[1]))) end end
        end
        check('Dropy', run('drops', sl), sl)
      end
    end
  end
end
-- co se nabizet MUSI (aby filtry nebyly prilis prisne)
local MUST = {
  { 'WARLOCK', 60, 'Hlava', 280887, 'Demonheart Skullcap (T1 z tokenu, Onyxia)' },
  { 'MAGE', 60, 'Hlava', 280455, 'Manaflare T1 helma (token, Onyxia)' },
  { 'WARRIOR', 60, 'Zbran', 17075, "Vis'kag the Bloodletter (Onyxia z DJ)" },
}
for _, m in ipairs(MUST) do
  if (not ONLYCLASS or ONLYCLASS:upper() == m[1]) and (not ONLYLVL or ONLYLVL == m[2]) then
    CLASS, LVL = m[1], m[2] ns.class = m[1]
    local found = false
    for _, e in ipairs(ids(run('wishlist', m[3]))) do if e[1] == m[4] then found = true end end
    if not found then fails = fails + 1 print('FAIL chybi: ' .. m[1] .. ' ' .. m[2] .. ' ' .. m[3] .. ': ' .. m[5]) else print('PASS nabizi: ' .. m[5]) end
  end
end
print(('%d nabidnutych itemu zkontrolovano, %d FAIL'):format(total, fails))
os.exit(fails > 0 and 1 or 0)
