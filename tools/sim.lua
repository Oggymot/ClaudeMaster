-- ClaudeMaster: lokalni simulator doporuceni gearu (bez WoW). Spousti SKUTECNY kod addonu (Gear.lua, Route.lua,
-- Explore.lua) nad skutecnymi daty ForeverDB a DungeonJournalu a vypise, co by addon doporucil kazde tride / specu /
-- levelu / slotu. Kazdy doporuceny item projde nezavislou kontrolou "jde na WoW Forever ziskat?" (tools/sim/oracle.lua).
-- Navod: tools/SIM.md
--
--   lua5.1 tools/sim.lua [volby]
--     --cm DIR        ClaudeMaster (vychozi .)
--     --fdb DIR       ForeverDB addon (git clone https://github.com/foreverfraddons/forever-db -> forever-db/ForeverDB)
--     --fdj DIR       ForeverDungeonJournal (vychozi /mnt/project-files/fixtures/ForeverDungeonJournal)
--     --tips FILE     SavedVariables ClaudeMaster.lua s /cm tipy (skutecne tooltipy ze hry)
--     --sims FILE     staty z wowsims (tools/sim/wowsims2lua.py; vychozi /mnt/project-files/fixtures/sim/wowsims_items.lua)
--     --class X       jen trida (WARLOCK, MAGE, ...)      --spec X   jen spec (destro, frost, holy, ...)
--     --levels a,b,c  levely (vychozi 10,20,30,40,50,55,58,60)
--     --slot X        u kazdeho levelu vypsat poradi pro slot (Hlava, Krk, ... jako v addonu)
--     --top N         kolik itemu u --slot (vychozi 8)
--     --item ID       rozbor jednoho itemu: tooltip, staty, skore pro vsechny specy, dostupnost
--     --faction F     Alliance (vychozi) / Horde
--     --gear          vypsat i simulovane vybaveni postavy na kazdem levelu
--     --quiet         jen FAIL / VAROVANI radky a souhrn
--     --views         smoke test Pruzkumniku: vsechny dungeony / bossove, questy, itemy, NPC (detailni seznamy) bez chyb
--     --full DIR      s --views: ForeverDB_Full (material receptu v detailu craftu)
--     --mount         Pruzkumnik > Questy > Epicky mount (Mount.lua): warlock v ruznych bodech retezu na Dreadsteeda
--     --levely        Pruzkumnik > Questy > Dalsi levely (LevelUp.lua, vsech 9 trid; potrebuje --full); --class X = jen trida, --verbose 1 = vypis
--     --cq            Pruzkumnik > Questy > Class questy (vsech 9 trid) a Retezy (ClassQuests.lua); --class X = jen trida, --verbose 1 = detail
--     --gold          Pruzkumnik > Questy > Kde vydelat (Gold.lua) na levelech z --levels (s --full ceny z aukce ForeverDB_Full);
--                     --profs Herbalism=300,Mining=300,Skinning=300 = profese postavy
--     --raid          Pruzkumnik > Raid (Raid.lua) nad postavami z --tips (Kdo co z raidu, Priprava, Zaznam lootu);
--                     s --full se text "Use:" spotrebnich veci bere z ForeverDB_Full (popis kouzla)
-- Exit kod 1 = aspon jeden FAIL (nedostupny item doporucen).
local OPT = { cm = '.', fdj = '/mnt/project-files/fixtures/ForeverDungeonJournal',
  sims = '/mnt/project-files/fixtures/sim/wowsims_items.lua', top = '8', levels = '10,20,30,40,50,55,58,60' }
do
  local i = 1
  while arg[i] do
    local k = arg[i]:match('^%-%-(.+)$')
    assert(k, 'neznamy argument ' .. arg[i])
    if k == 'gear' or k == 'quiet' or k == 'views' or k == 'raid' or k == 'mount' or k == 'gold' or k == 'cq' or k == 'levely' then OPT[k] = true i = i + 1
    else OPT[k] = arg[i + 1] i = i + 2 end
  end
end
local function exists(f) local h = f and io.open(f) if h then h:close() return true end return false end
if not OPT.tips and exists('/mnt/project-files/fixtures/sim/ClaudeMaster.lua') then OPT.tips = '/mnt/project-files/fixtures/sim/ClaudeMaster.lua' end
if not exists(OPT.sims) then OPT.sims = nil end
assert(OPT.fdb, 'chybi --fdb <ForeverDB adresar> (git clone https://github.com/foreverfraddons/forever-db)')
local HERE = (arg[0]:match('^(.*)/[^/]+$') or '.') .. '/sim/'
local TIPS = dofile(HERE .. 'tips.lua')
local ORACLE = dofile(HERE .. 'oracle.lua')

------------------------------------------------------------------------------------------
-- Stub WoW API (jako tools/test_sources.lua) + simulovana postava
------------------------------------------------------------------------------------------
local S = setmetatable({}, {})
getmetatable(S).__index = function() return S end
getmetatable(S).__call = function() return S end
setmetatable(_G, { __index = function(_, k)
  if type(k) == 'string' and (k:find('^ForeverDB') or k:find('^ForeverDungeonJournal') or k:find('^ClaudeMaster')) then return nil end
  return S
end })
issecretvalue = function() return false end
local T = 1000
function GetTime() return T end
function GetServerTime() return os.time() end
time = os.time
local LVL, CLASS, FACTION = 60, 'WARLOCK', OPT.faction or 'Alliance'
function UnitLevel() return LVL end
function UnitClass() return CLASS, CLASS end
function UnitFactionGroup() return FACTION end
function UnitRace() return 'Human', 'Human' end
function InCombatLockdown() return false end
function GetLocale() return 'enUS' end
function CanDualWield() return nil end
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
    assert(n < 200000, 'nekonecna smycka timeru')
  end
end

-- ForeverDB
do
  local toc = assert(io.open(OPT.fdb .. '/ForeverDB.toc'), 'nenalezen ' .. OPT.fdb .. '/ForeverDB.toc'):read('*a')
  for f in toc:gmatch('[^\r\n]+') do
    if f:match('%.lua$') then assert(loadfile(OPT.fdb .. '/' .. f))() end
  end
end
local D = ForeverDB
assert(D and D.item and D.drop, 'ForeverDB se nenacetla')
TIPS.init(D, OPT.tips, OPT.sims)
local INVT = TIPS.INVT

-- predmety: instant info z ForeverDB (FDJ T1 kusy, ktere ForeverDB nezna: slot podle tokenu)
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
local EQ = {}   -- slot -> 'item:ID' (simulovane vybaveni)
C_Item = { GetItemInfoInstant = instant, IsItemDataCachedByID = function() return true end,
  RequestLoadItemDataByID = function() end, GetItemIconByID = function() return 'icon' end }
GetItemInfoInstant = instant
GetItemInfo = function(id) return 'x' end
C_TooltipInfo = {
  GetItemByID = function(id) return TIPS.get(id, LVL) end,
  GetHyperlink = function(l) return TIPS.get(idid(l), LVL) end,
  GetInventoryItem = function(_, s) return EQ[s] and TIPS.get(idid(EQ[s]), LVL) end,
  GetBagItem = function() return nil end,
}
GetInventoryItemLink = function(_, s) return EQ[s] end
C_Container = { GetContainerNumSlots = function() return 0 end, GetContainerItemInfo = function() return nil end }
GetContainerNumSlots = C_Container.GetContainerNumSlots

-- Dungeon Journal
do
  local FDJ = {}
  for _, f in ipairs({ 'Core/Bootstrap.lua', 'Localization/Content_NewDungeons.lua', 'Data/Dungeons.lua', 'Data/SharedLoot.lua',
    'Data/DungeonEntrances.lua', 'Data/Bosses.lua', 'Data/QuestMaps.lua', 'Data/QuestChains.lua', 'Data/QuestRewards.lua',
    'Data/QuestShareability.lua', 'Data/QuestUpdates.lua', 'Data/Breadcrumbs.lua', 'Data/DungeonAliases.lua', 'Systems/Raids.lua',
    'UI/ThemeData.lua?', 'Systems/BakedPortraits.lua?' }) do   -- ? = volitelne (obrazky dungeonu, portrety)
    local opt = f:sub(-1) == '?' f = f:gsub('%?$', '')
    local c = loadfile(OPT.fdj .. '/' .. f)
    if c then local ok, e = pcall(c, 'ForeverDungeonJournal', FDJ) if not ok then print('FDJ chyba', f, e) end
    elseif not opt then print('FDJ chybi soubor', f) end
  end
  assert(ForeverDungeonJournal_NS and ForeverDungeonJournal_NS.DB, 'DJ se nenacetl')
end

-- ClaudeMaster: skutecne moduly (Gear se NEstubuje - hodnoti se opravdu podle statu z tooltipu)
local ns = { enabled = true, db = {} }
ns.pc = function(f, ...) if type(f) ~= 'function' then return nil end
  return (function(ok, ...) if ok then return ... end return nil end)(pcall(f, ...)) end
ns.safe = function(v) return v end
ns.safeNum = function(v) return type(v) == 'number' and v or nil end
ns.safeBool = function(v) if type(v) == 'boolean' then return v end if type(v) == 'number' then return v ~= 0 end return nil end
ns.known = function() return false end
ns.coin = function(c) return tostring(c) end
ns.say = function(...) end
for _, f in ipairs({ 'MobDB.lua', 'Gear.lua', 'Route.lua', 'Explore.lua' }) do
  local c = assert(loadfile(OPT.cm .. '/' .. f))
  local ok, e = pcall(c, 'ClaudeMaster', ns)
  if not ok then print('chyba pri nacteni', f, e) end
end
local R, X, G = ns.Route, ns.Explore, ns.Gear
assert(R and X and G, 'ClaudeMaster moduly se nenacetly')
assert(R.load())
pcall(ns.MobDB.buildCache)
for id, e in pairs(R.fdjLoot() or {}) do
  if e.token and not D.item[id] then
    FDJSLOT[id] = ({ 'INVTYPE_HEAD', 'INVTYPE_SHOULDER', 'INVTYPE_CHEST', 'INVTYPE_HAND', 'INVTYPE_LEGS', 'INVTYPE_FEET' })[
      (function() for i, l in ipairs(R.T1_TOKENS) do for _, t in ipairs(l) do if t == e.token then return i end end end end)() or 1]
  end
end
ORACLE.init(D, R, X)

-- smoke test detailnich seznamu Pruzkumniku (--views)
if OPT.views then
  CLASS_ICON_TCOORDS = {} C_Map = {}   -- stuby (jinak vraci tabulku S)
  if OPT.full then
    C_AddOns = { GetAddOnMetadata = function(a) return a == 'ForeverDB_Full' and 'sim' or nil end,
      LoadAddOn = function(a)
        if a ~= 'ForeverDB_Full' then return false end
        for f in io.popen('ls ' .. OPT.full):lines() do if f:match('%.lua$') then assert(loadfile(OPT.full .. '/' .. f))() end end
        return true
      end }
    -- jmena receptu (craftIndex) bere hra z GetSpellInfo -> tady z ForeverDB_Full
    C_AddOns.LoadAddOn('ForeverDB_Full')
    C_Spell = { GetSpellName = function(sp) local e = ForeverDBFull.spell[sp] return e and e.n end }
  end
  local nOk, nErr, nRows, seen = 0, 0, 0, {}
  local function chk(what, f, ...)
    local ok, list = pcall(f, ...)
    if not ok then nErr = nErr + 1 print('CHYBA ' .. what .. ': ' .. tostring(list)) return nil end
    for _, l in ipairs(type(list) == 'table' and list or {}) do
      nRows = nRows + 1
      for k, v in pairs(l) do seen[k] = (seen[k] or 0) + 1 end
    end
    nOk = nOk + 1
    return list
  end
  for _, lv in ipairs({ 15, 40, 60 }) do
    LVL = lv
    local dl = chk("dungeons", X.dungeons) or {}
    for _, x in ipairs(chk("raids", X.dungeons, true) or {}) do dl[#dl + 1] = x end
    for _, row in ipairs(dl) do
      if row.open then
        local list = chk('dungeon', row.open) or {}
        for _, b in ipairs(list) do if b.open then chk('boss/quest', b.open) end end
      end
    end
  end
  local n = 0
  for qid in pairs(D.quest) do n = n + 1 if n > 400 then break end chk('quest ' .. qid, X.quest, qid) end
  n = 0
  for id in pairs(X.craftIndex()) do n = n + 1 if n > 300 then break end chk('craft item ' .. id, X.item, id, { id = id, pct = 0.5, better = true }) end
  n = 0
  for id in pairs(D.item) do n = n + 1 if n > 300 then break end chk('item ' .. id, X.item, id) end
  n = 0
  for id in pairs(D.npc) do n = n + 1 if n > 300 then break end chk('npc ' .. id, X.npc, id) end
  local rm = X.reagMap and X.reagMap()
  local nr = 0 for _ in pairs(rm or {}) do nr = nr + 1 end
  print(('VIEWS: %d seznamu ok, %d chyb, %d radku; art %d, portrait %d, style %d; recepty s materialem %d')
    :format(nOk, nErr, nRows, seen.art or 0, seen.portrait or 0, seen.style or 0, nr))
  os.exit(nErr > 0 and 1 or 0)
end

-- Pruzkumnik > Questy > Kde vydelat (--gold): prehled + detail kazdeho moba, kontrola dat a casu
if OPT.gold then
  CLASS_ICON_TCOORDS = {}
  -- mapy: jmena z ForeverDB umap; jen svetove souradnice (spw) -> kontinent (hra by dala zonu)
  CreateVector2D = function(x, y) return { x = x, y = y } end
  C_Map = { GetMapInfo = function(m) local u = D.umap and D.umap[m] return { name = type(u) == 'table' and u[1] or ('mapa ' .. tostring(m)), mapType = 3 } end,
    GetMapPosFromWorldPos = function(c) return ({ [0] = 1415, [1] = 1414 })[c] or 1415, { x = 0.5, y = 0.5 } end }
  UnitGUID = function() return 'Player-' .. (OPT.realm or '6933') .. '-0000ABCD' end
  local PROFS = {}
  for k, v in (OPT.profs or ''):gmatch('(%a+)=(%d+)') do PROFS[k] = tonumber(v) end
  G.myProfs = function() return PROFS end
  if OPT.full then
    C_AddOns = { GetAddOnMetadata = function(a) return a == 'ForeverDB_Full' and 'sim' or nil end,
      LoadAddOn = function(a)
        if a ~= 'ForeverDB_Full' then return false end
        for f in io.popen('ls ' .. OPT.full):lines() do if f:match('%.lua$') then assert(loadfile(OPT.full .. '/' .. f))() end end
        return true
      end }
  end
  R.done = function() return false end
  R.inLogSet = function() return {} end
  local c = assert(loadfile(OPT.cm .. '/Gold.lua'))
  local ok, e = pcall(c, 'ClaudeMaster', ns)
  if not ok then print('chyba pri nacteni Gold.lua', e) os.exit(1) end
  local GD, bad = ns.Gold, 0
  local function strip(t) return (tostring(t or ''):gsub('|c%x%x%x%x%x%x%x%x', ''):gsub('|r', ''):gsub('|TInterface\\MoneyFrame\\UI%-(%a)%a+Icon[^|]*|t', function(x) return x:lower() end):gsub('|T.-|t', ''):gsub('\n', ' / ')) end
  for lv in OPT.levels:gmatch('%d+') do
    LVL = tonumber(lv)
    local t0 = os.clock()
    local ok2, list = pcall(GD.view)
    if not ok2 then print('CHYBA view', list) os.exit(1) end
    print(('== level %d (%.2f s)'):format(LVL, os.clock() - t0))
    for _, r in ipairs(list) do
      if r.head then print('# ' .. strip(r.head)) elseif r.text then print('  ' .. strip(r.text))
      else print(('  %-38s %-12s %s'):format(strip(r.title), strip(r.right), strip(r.sub):sub(1, 150))) end
      if OPT.verbose and type(r.tip) == 'table' then
        for _, e in ipairs(r.tip) do print('      | ' .. strip(e[1]) .. (e[2] and ('  =  ' .. strip(e[2])) or '')) end
      end
      if r.tip ~= nil and type(r.tip) ~= 'table' and type(r.tip) ~= 'string' then print('CHYBA tip', type(r.tip)) bad = bad + 1 end
      if r.open then
        local ok3, l = pcall(r.open)
        if not ok3 then print('CHYBA detail', l) bad = bad + 1
        elseif OPT.verbose and r.icon and r.icon:find('BattleShout') then
          for _, x in ipairs(l) do if x.title then print('      > ' .. strip(x.title) .. '  ' .. strip(x.right) .. '  ' .. strip(x.sub)) end end
        end
      end
    end
  end
  print(bad == 0 and 'GOLD: ok' or ('GOLD: %d chyb'):format(bad))
  os.exit(bad > 0 and 1 or 0)
end

-- Pruzkumnik > Questy > Epicky mount (--mount): warlock v ruznych bodech retezu, ID questu proti ForeverDB
if OPT.mount then
  CLASS_ICON_TCOORDS = {} C_Map = {}
  CLASS = 'WARLOCK'
  local c = assert(loadfile(OPT.cm .. '/Mount.lua'))
  local ok, e = pcall(c, 'ClaudeMaster', ns)
  if not ok then print('chyba pri nacteni Mount.lua', e) os.exit(1) end
  local M, bad = ns.Mount, 0
  -- kazdy krok: quest v ForeverDB, warlock-only (qx[2] = 256), predpoklady ForeverDB jsou v nasich pre
  for _, s in ipairs(M.STEPS) do
    local q, x = D.quest[s.q], D.qx[s.q]
    if not q then print('FAIL quest neni v ForeverDB', s.q) bad = bad + 1
    else
      if q[1] ~= s.name then print('FAIL jmeno', s.q, q[1], s.name) bad = bad + 1 end
      if not (type(x) == 'table' and x[2] == 256) then print('FAIL neni warlock quest', s.q) bad = bad + 1 end
      local mine = {} for _, p in ipairs(s.pre) do mine[p] = true end
      for _, k in ipairs({ 3, 4 }) do for _, p in ipairs(type(x) == 'table' and type(x[k]) == 'table' and x[k] or {}) do
        if not mine[p] then print('FAIL predpoklad z ForeverDB chybi', s.q, p) bad = bad + 1 end end end
      for _, it in ipairs(s.items or {}) do if not D.item[it[1]] then print('FAIL item neni v ForeverDB', it[1]) bad = bad + 1 end end
    end
  end
  local function strip(t) return (tostring(t or ''):gsub('|c%x%x%x%x%x%x%x%x', ''):gsub('|r', ''):gsub('|T.-|t', ''):gsub('\n', ' / ')) end
  local DONE, LOG = {}, {}
  R.done = function(q) return DONE[q] == true end
  R.inLogSet = function() local t = {} for q in pairs(LOG) do t[q] = true end return t end
  R.objectives = function() return {} end
  for _, case in ipairs({ { 'zacatek', {}, {} }, { 'Banehollow v logu', { 7564 }, { 7623 } }, { 'pred ritualem', { 7629, 7630 }, {} } }) do
    DONE, LOG = {}, {}
    for _, q in ipairs(case[2]) do DONE[q] = true end
    for _, q in ipairs(case[3]) do LOG[q] = true end
    local ok2, list = pcall(M.view)
    if not ok2 then print('CHYBA view', list) os.exit(1) end
    print('== ' .. case[1])
    for _, r in ipairs(list) do
      if r.head then print('# ' .. strip(r.head)) elseif r.text then print('  ' .. strip(r.text))
      else print(('  %-44s %-6s %s'):format(strip(r.title), strip(r.right), strip(r.sub):sub(1, 160))) end
      if r.open then local ok3, l = pcall(r.open) if not ok3 then print('CHYBA detail', l) bad = bad + 1 end end
    end
  end
  print(bad == 0 and 'MOUNT: ok' or ('MOUNT: %d chyb'):format(bad))
  os.exit(bad > 0 and 1 or 0)
end

-- Pruzkumnik > Questy > Class questy / Retezy (--cq)
if OPT.cq then
  CLASS_ICON_TCOORDS = {} C_Map = {} C_QuestInfoSystem = {}
  UnitRace = function() local id = FACTION == 'Horde' and 2 or 1 return 'x', 'x', id end
  local c = assert(loadfile(OPT.cm .. '/ClassQuests.lua'))
  local ok, e = pcall(c, 'ClaudeMaster', ns)
  if not ok then print('chyba pri nacteni ClassQuests.lua', e) os.exit(1) end
  local Q, bad = ns.ClassQ, 0
  local function strip(t) return (tostring(t or ''):gsub('|c%x%x%x%x%x%x%x%x', ''):gsub('|r', ''):gsub('|T.-|t', ''):gsub('\n', ' / ')) end
  local function show(list, what, t0)
    local n = 0 for _, r in ipairs(list) do if r.title then n = n + 1 end end
    print(('== %s (level %d): %d radku, %.2f s'):format(what, LVL, n, os.clock() - t0))
    for _, r in ipairs(list) do
      if not OPT.quiet then
        if r.head then print('# ' .. strip(r.head)) elseif r.text then print('  ' .. strip(r.text))
        else print(('  %-46s %-7s %s'):format(strip(r.title), strip(r.right), strip(r.sub):sub(1, 170))) end
      end
      if r.open then
        local ok3, l = pcall(r.open)
        if not ok3 then print('CHYBA detail', l) bad = bad + 1
        else for _, x in ipairs(l) do
          if OPT.verbose then print('      > ' .. strip(x.head or x.title or x.text) .. '  ' .. strip(x.sub)) end
          if x.open then local ok4, e4 = pcall(x.open) if not ok4 then print('CHYBA quest', e4) bad = bad + 1 end end
        end end
      end
    end
  end
  for q in pairs(Q.SPELL) do if not D.quest[q] then print('FAIL quest neni v ForeverDB', q) bad = bad + 1 end end
  local DONE, LOG = {}, {}
  R.done = function(q) return DONE[q] == true end
  R.inLogSet = function() local t = {} for q in pairs(LOG) do t[q] = true end return t end
  -- stav kroku: vybrany krok warlockova retezu v logu -> predchozi hotove, dalsi zamcene
  CLASS = 'WARLOCK' LVL = 60 LOG = { [7624] = true } DONE = { [7564] = true }
  for _, ch in ipairs(Q.chains()) do
    if ch.st[7624] then
      for q, want in pairs({ [7623] = 'done', [7624] = 'log', [7625] = 'locked', [7626] = 'ready', [7563] = 'done', [7631] = 'locked' }) do
        if ch.st[q] ~= want then print('FAIL stav', q, ch.st[q], 'ma byt', want) bad = bad + 1 end
      end
    end
  end
  DONE, LOG = {}, {}
  for lv in OPT.levels:gmatch('%d+') do
    LVL = tonumber(lv)
    for _, k in ipairs(OPT.class and { OPT.class } or Q.CLASSES) do
      CLASS = k
      local t0 = os.clock()
      local ok2, list, what = pcall(Q.view)
      if not ok2 then print('CHYBA view', list) os.exit(1) end
      show(list, what, t0)
      if OPT.chains then
        t0 = os.clock()
        list, what = Q.chainView()
        show(list, what .. ' ' .. k, t0)
      end
    end
  end
  -- cizi trida: zadny quest, ktery by ta trida sama nevidela
  CLASS = 'MAGE'
  local list, what = Q.view('PRIEST')
  show(list, 'cizi: ' .. what, os.clock())
  if R.asClass then print('FAIL asClass zustalo nastavene') bad = bad + 1 end
  print(bad == 0 and 'CQ: ok' or ('CQ: %d chyb'):format(bad))
  os.exit(bad > 0 and 1 or 0)
end

-- Pruzkumnik > Questy > Dalsi levely (--levely): udaje o kouzlech, ktere ve hre rekne klient, dava ForeverDB_Full
if OPT.levely then
  assert(OPT.full, 'chybi --full <ForeverDB_Full>')
  if not ForeverDBFull then
    for f in assert(io.open(OPT.full .. '/ForeverDB_Full.toc')):read('*a'):gmatch('[^\r\n]+') do
      if f:match('%.lua$') then assert(loadfile(OPT.full .. '/' .. f))() end
    end
  end
  local SP, bad = ForeverDBFull.spell, 0
  local function fail(...) bad = bad + 1 print('FAIL', ...) end
  local BOOK = {}
  CLASS_ICON_TCOORDS = {} C_Map = {} C_QuestInfoSystem = {}
  Enum = { SpellBookSpellBank = { Player = 0 } }
  C_Spell = { GetSpellName = function(id) return SP[id] and SP[id].n end, GetSpellSubtext = function(id) return SP[id] and SP[id].r or '' end,
    GetSpellLevelLearned = function(id) return SP[id] and SP[id].lvl or 0 end, GetSpellTexture = function() return 'icon' end,
    IsSpellDataCached = function() return true end }
  C_SpellBook = { IsSpellKnown = function(id) return BOOK[id] == true end, IsSpellInSpellBook = function(id) return BOOK[id] == true end }
  IsPlayerSpell = function(id) return BOOK[id] == true end
  local RID = 1
  UnitRace = function() return 'x', 'x', RID end
  ns.rankCount = function() return 0 end
  ns.db = ns.db or {} ns.db.trainSpells = nil
  for _, f in ipairs({ 'ClassQuests.lua', 'LevelUp.lua' }) do
    local ok, e = pcall(assert(loadfile(OPT.cm .. '/' .. f)), 'ClaudeMaster', ns)
    if not ok then print('chyba pri nacteni ' .. f, e) os.exit(1) end
  end
  R.done = function() return false end
  R.inLogSet = function() return {} end
  local U = ns.LevelUp
  local function strip(t) return (tostring(t or ''):gsub('|c%x%x%x%x%x%x%x%x', ''):gsub('|r', ''):gsub('|T.-|t', '')) end
  for _, cls in ipairs(OPT.class and { OPT.class } or ns.ClassQ.CLASSES) do
    CLASS = cls
    -- plynuly postup: na kazdem levelu mas vse z nizsich levelu -> nic se neztrati a nic neni dvakrat
    BOOK = {}
    local total, seen = 0, {}
    for _, e in ipairs(U.classSpells(cls)) do
      total = total + 1
      local k = e.name .. '|' .. e.lv
      if seen[k] then fail(cls, 'dvakrat', k) end
      seen[k] = true
      if e.rank and e.prev and e.prev.rank and e.prev.rank >= e.rank then fail(cls, 'poradi ranku', e.name, e.prev.rank, e.rank, e.lv) end
    end
    if total < 80 then fail(cls, 'malo kouzel', total) end
    for lv in OPT.levels:gmatch('%d+') do
      LVL = tonumber(lv)
      BOOK = {}
      for _, e in ipairs(U.classSpells(cls)) do if e.lv < LVL and not e.talent then BOOK[e.id] = true end end
      local t0 = os.clock()
      local redraw
      local list = U.view(cls, function(l) redraw = l end)
      local spells, quests = 0, 0
      local function count(r)
        if type(r.link) == 'string' and r.link:find('^spell:') then
          spells = spells + 1
          if BOOK[tonumber(r.link:match('%d+'))] then fail(cls, LVL, 'uz ho umi', r.title) end
        elseif r.open then quests = quests + 1 local ok, e = pcall(r.open) if not ok then fail('detail questu', e) end end
      end
      for _, r in ipairs(list) do
        if r.icons then for _, x in ipairs(r.icons) do count(x) end elseif r.title then count(r) end
        if OPT.verbose then
          if r.head then print('# ' .. r.head .. '   [' .. strip(r.right) .. ']') elseif r.text then print('  ' .. strip(r.text))
          elseif r.icons then local t = {} for _, x in ipairs(r.icons) do t[#t + 1] = strip(x.title) end print('  ::: ' .. table.concat(t, ' | '))
          else print(('  %-46s %s'):format(strip(r.title), strip(r.sub))) end
        end
      end
      -- klik na level = prekresleni bez chyby
      for _, r in ipairs(list) do if r.run then r.run() if not redraw then fail('prekresleni') end r.run() break end end
      print(('%-8s level %2d: %3d kouzel, %2d class questu, %.2f s'):format(cls, LVL, spells, quests, os.clock() - t0))
    end
  end
  -- cizi trida
  CLASS = 'MAGE' LVL = 30
  local ok, e = pcall(U.view, 'DRUID')
  if not ok then fail('cizi trida', e) end
  if R.asClass then fail('asClass zustalo nastavene') end
  -- zaznam z trenera: presna cena, vlastni kouzlo navic
  CLASS = 'DRUID' LVL = 30 BOOK = {}
  ns.db.trainSpells = { class = 'DRUID', at = 30, v = 2, list = { { name = 'Healing Touch', rank = 'Rank 6', lvl = 32, cost = 5400 }, { name = 'Nove kouzlo', lvl = 32, cost = 100 } } }
  local hit, new = false, false
  for _, x in ipairs((U.spellsFor('DRUID', true))) do
    if x.name == 'Healing Touch' and x.lv == 32 and x.cost == 5400 then hit = true end
    if x.name == 'Nove kouzlo' then new = true end
  end
  if not (hit and new) then fail('zaznam z trenera', hit, new) end
  print(bad == 0 and 'LEVELY: ok' or ('LEVELY: %d chyb'):format(bad))
  os.exit(bad > 0 and 1 or 0)
end

-- Pruzkumnik > Raid (--raid): postavy z ClaudeMasterAccount (--tips), mag = hrac
if OPT.raid then
  CLASS_ICON_TCOORDS = {} C_Map = {}
  assert(OPT.tips, 'chybi --tips (SavedVariables s ClaudeMasterAccount.chars)')
  dofile(OPT.tips)
  local A = ClaudeMasterAccount
  local myKey
  for k, c in pairs(A.chars or {}) do if c.class == 'MAGE' and (c.level or 0) >= 60 then myKey = k end end
  assert(myKey, 'v --tips neni mag 60')
  local mc = A.chars[myKey]
  CLASS, LVL, ns.class = 'MAGE', 60, 'MAGE'
  for s, l in pairs(mc.eq) do EQ[s] = 'item:' .. l:match('item:(%d+)') end
  G.invalidate()
  UnitName = function() return mc.name end
  UnitGUID = function() return myKey end
  GetRealmName = function() return '' end
  GetNumSavedInstances = function() return 0 end
  -- testovaci alt: druid 60 resto (bez vybaveni = kazdy kus je vylepseni), at je videt vic postav
  A.chars['Player-test-druid'] = { name = 'Testdruid', full = 'Testdruid', class = 'DRUID', level = 60, spec = 'resto', eq = {},
    saved = { ["Onyxia's Lair"] = { reset = os.time() + 3600, killed = { Onyxia = true }, n = 1, total = 1 } } }
  for _, f in ipairs({ 'Account.lua', 'Raid.lua', 'Rep.lua', 'Salvage.lua', 'Calendar.lua', 'Holidays.lua' }) do
    local c = assert(loadfile(OPT.cm .. '/' .. f))
    local ok, e = pcall(c, 'ClaudeMaster', ns)
    if not ok then print('chyba pri nacteni', f, e) end
  end
  local RP = ns.Raid
  if OPT.full then
    for f in io.popen('ls ' .. OPT.full):lines() do if f:match('%.lua$') then assert(loadfile(OPT.full .. '/' .. f))() end end
    C_Spell = { GetSpellName = function(sp) local e = ForeverDBFull.spell[sp] return e and e.n end }
    C_AddOns = { GetAddOnMetadata = function(a) return a == 'ForeverDB_Full' and 'sim' or nil end, LoadAddOn = function() return true end }
    RP.useText = function(id)
      local e = D.ieff and D.ieff[id]
      local sp = type(e) == 'table' and e[1] or e
      if type(sp) == 'table' then sp = sp[1] end
      local s = sp and ForeverDBFull.spell[sp]
      return s and s.d and s.d:gsub('%$@spelldesc%d+', '') or ''
    end
  end
  local function strip(s) return (tostring(s or ''):gsub('|c%x%x%x%x%x%x%x%x', ''):gsub('|r', ''):gsub('|T.-|t', '')) end
  local function show(title, list)
    print('== ' .. title)
    for _, r in ipairs(list or {}) do
      if r.head then print('# ' .. strip(r.head))
      elseif r.text then print('  ' .. strip(r.text))
      else print(('  %-40s %-8s %s'):format(strip(r.title), strip(r.right), strip(r.sub))) end
    end
  end
  local ok, ov = pcall(RP.overview) if not ok then print('CHYBA overview', ov) os.exit(1) end
  show('Kdo co z raidu', ov)
  for _, r in ipairs(ov) do
    if r.open and strip(r.title):find('Onyxia') then local ok2, l = pcall(r.open) if not ok2 then print('CHYBA boss', l) os.exit(1) end show('detail', l) break end
  end
  if os.getenv('DBG') then
    local id = tonumber(os.getenv('DBG'))
    local st = G.parse(C_TooltipInfo.GetItemByID(id))
    print('compare', G.compare('item:' .. id, st))
    for k, v in pairs(st or {}) do print(' st', k, v) end
    local d = C_TooltipInfo.GetInventoryItem(nil, 11) print('slot11', d and #d.lines)
  end
  if OPT.full then
    C_Spell.GetSpellDescription = function(sp) local e = ForeverDBFull.spell[sp] return e and e.d end
    C_Spell.GetSpellInfo = function(sp) local e = ForeverDBFull.spell[sp] return e and { castTime = e.cast or 0 } end
    local MD = ns.MobDB
    MD.reset()
    for _, nm in ipairs({ 'Agathelos the Raging', 'Solakar Flamewreath', 'Defias Pathstalker', 'Scarlet Sorcerer', 'Mor Grayhoof' }) do
      local r = MD.byNameLevel(nm)
      local l = {}
      for _, e in ipairs(r and r.spells or {}) do l[#l + 1] = e.tag .. ':' .. e.school .. (e.cast and '+' or '') .. e.name .. (e.fdb and '*' or '') end
      print('MOB ' .. nm .. ': ' .. table.concat(l, '; ') .. ' | ' .. tostring(r and MD.describe(r)))
    end
  end
  do   -- prodat / rozlozit: Sapphiron Drape (BoE?), modry item 58
    local oldGII = GetItemInfo
    GetItemInfo = function(id) return 'x', 'l', 3, 58, 55, 'Armor', 'Cloth', 1, 'INVTYPE_CLOAK', 'i', 15000 end
    ns.Craft = { ahPrice = function(id) return 20000 end }
    A.chars[myKey].profs = { Enchanting = 300 }
    local r = ns.Salvage.info(17078, 'item:17078', { lines = {} })
    for _, e in ipairs(r and r.de and r.de.list or {}) do print('  DE', e.id, e.chance, e.min, e.max) end
    print('SALVAGE', r and r.sell, r and r.de and r.de.text, r and r.de and r.de.value, r and r.de and r.de.skill, r and r.ah, r and r.best, r and r.who and r.who.label)
    GetItemInfo = oldGII ns.Craft = nil
  end
  date = os.date
  local okc, cl = pcall(ns.Calendar.view) if not okc then print('CHYBA svatky', cl) os.exit(1) end
  show('Svatky', cl)
  for _, r in ipairs(cl) do   -- detail kazdeho svatku (Holidays.lua)
    if r.open then local okd, dl = pcall(r.open) if not okd then print('CHYBA svatek', r.title, dl) os.exit(1) end show('svatek ' .. r.title, dl) end
  end
  print('LET', ns.MobDB.flightTime('Stormwind, Elwynn', 'Ironforge, Dun Morogh'))
  show('quest 783', X.quest(783))
  if os.getenv('ITEM') then show('item', X.item(tonumber(os.getenv('ITEM')))) end
  if os.getenv('RANK') then
    local by = RP.rank(ns.Gear.weights(), 'MAGE', 60)
    for k, l in pairs(by) do for i, e in ipairs(l) do if i <= 6 then print(k, e.id, e.name, ('%.1f'):format(e.v), e.dur, (e.text:gsub('\n', ' '):sub(1, 110))) end end end
  end
  local okp, pl = pcall(RP.prep) if not okp then print('CHYBA prep', pl) os.exit(1) end
  show('Priprava', pl)
  -- reputace: mag Honored u Argent Dawn, Friendly u Cenarion Circle
  GetFactionInfoByID = function(f) local t = { [529] = 6, [609] = 5, [72] = 8 } if t[f] then return 'F' .. f, '', t[f], 0, 12000, 5000 end end
  UnitFactionGroup = function() return 'Alliance' end
  local okr, rl = pcall(ns.Rep.list) if not okr then print('CHYBA rep', rl) os.exit(1) end
  show('Reputace', rl)
  for _, r in ipairs(rl) do
    if r.open and (strip(r.title):find('Argent Dawn') or strip(r.title):find('Azeroth Commerce')) then
      local ok3, l = pcall(r.open) if not ok3 then print('CHYBA rep detail', l) os.exit(1) end show('rep detail', l)
    end
  end
  -- zaznam lootu: fiktivni zaznam
  ClaudeMasterAccount.lootLog = { ["Onyxia's Lair"] = { Onyxia = { kills = 2, lastKill = os.time(), items = { [279031] = { n = 2, q = 4, name = 'token' }, [12345] = { n = 1, q = 4, name = 'Neco noveho' } } } } }
  local okl, ll = pcall(RP.lootView) if not okl then print('CHYBA loot', ll) os.exit(1) end
  show('Zaznam lootu', ll)
  for _, r in ipairs(ll) do if r.open then show('loot boss', r.open()) end end
  os.exit(0)
end

------------------------------------------------------------------------------------------
-- Simulace
------------------------------------------------------------------------------------------
local SPECS = { MAGE = { 'frost', 'fire', 'arcane' }, WARLOCK = { 'destro', 'affli', 'demo' },
  PALADIN = { 'ret', 'holy', 'prot' }, DRUID = { 'balance', 'feral', 'resto' },
  SHAMAN = { 'shhybrid', 'shele', 'shenh', 'shresto' }, HUNTER = { 'hunter' } }
local CORDER = { 'MAGE', 'WARLOCK', 'PALADIN', 'DRUID', 'SHAMAN', 'HUNTER' }   -- tridy, ktere addon podporuje (Core.lua)
local OUT = {}
local function say(s) if not OPT.quiet then print(s) end end
local function name(id)
  local it = D.item[id]
  if it and it[1] then return it[1] end
  local e = R.fdjLoot()[id]
  return e and e.name or TIPS.name(id) or ('#' .. id)
end
local function req(id) local it = D.item[id] return it and (X.effReq(it) or 0) or 0 end
local function ids(out)
  local r = {}
  for _, row in ipairs(out or {}) do
    local id = type(row.link) == 'string' and tonumber(row.link:match('item:(%d+)'))
    if id then r[#r + 1] = { id = id, row = row } end
  end
  return r
end
local function strip(s) return (tostring(s or ''):gsub('|c%x%x%x%x%x%x%x%x', ''):gsub('|r', '')) end
local function run(fn, slot)
  local res
  local first = X[fn](function(out) res = out end, slot)
  runTimers()
  return res or first
end
local function stStr(st)
  local k = {}
  for a, v in pairs(st or {}) do k[#k + 1] = ('%s=%s'):format(a, (math.floor(v * 10 + 0.5) / 10)) end
  table.sort(k)
  return table.concat(k, ' ')
end
local function setChar(cls, spec, lvl)
  CLASS, LVL = cls, lvl
  ns.class = cls
  ns.db = { gearSpec = spec }
  G.invalidate() G.clearTipCache()
end

local fails, warns, offered = 0, 0, 0
local failSeen, warnSeen = {}, {}
local function check(cls, spec, L, where, id)
  offered = offered + 1
  local why = ORACLE.whyNot(id, cls)
  if why and not failSeen[cls .. id] then
    failSeen[cls .. id] = true
    fails = fails + 1
    print(('FAIL %s/%s lvl %d %s: %s (%d) - %s  [%s]'):format(cls, spec, L, where, name(id), id, why, ORACLE.sources(id)))
  end
  local src = TIPS.source(id)
  if not src and not warnSeen[id] then
    warnSeen[id] = true
    warns = warns + 1
    print(('VAROVANI %s/%s lvl %d %s: %s (%d) nema staty (ani z hry, ani z wowsims) - hodnoceni jen odhad'):format(cls, spec, L, where, name(id), id))
  end
  local unk = TIPS.unknownLines(id, G)
  if #unk > 0 and not warnSeen['u' .. id] then
    warnSeen['u' .. id] = true
    warns = warns + 1
    print(('VAROVANI %s: Gear.parse nerozumi radku: %s'):format(name(id) .. ' (' .. id .. ')', table.concat(unk, ' || ')))
  end
end

-- vybaveni: na kazdem levelu nasadit nejlepsi item z poradi slotu (req <= level), jak by hrac sel podle addonu
local function equipBest(cls, spec, L)
  for _, sl in ipairs(X.SLOTS) do
    for pass = 1, 2 do   -- prsten / trinket: druhy kus
      -- nejvetsi absolutni zisk (u prazdneho slotu je v addonu vsechno +100 %)
      local best
      for _, e in ipairs(ids(run('wishlist', sl))) do
        if req(e.id) <= L then
          local d = TIPS.get(e.id, L)
          local st = d and G.parse(d)
          local pct, _, slot, nw, od = G.compare('item:' .. e.id, st)
          if pct and pct > 0.005 and slot and (not best or nw - od > best.gain) then best = { id = e.id, slot = slot, gain = nw - od } end
        end
      end
      local done = best ~= nil
      if best then
        EQ[best.slot] = 'item:' .. best.id
        if best.slot == 16 and select(4, instant(best.id)) == 'INVTYPE_2HWEAPON' then EQ[17] = nil end
        if best.slot == 17 and EQ[16] and select(4, instant(EQ[16])) == 'INVTYPE_2HWEAPON' then EQ[16] = nil end
        G.invalidate()
      end
      if not done or not (sl == 'Prsten' or sl == 'Trinket') then break end
    end
  end
end
local SLOTN = { 'Hlava', 'Krk', 'Ramena', 'Kosile', 'Hrud', 'Pas', 'Nohy', 'Boty', 'Zapesti', 'Ruce', 'Prsten1', 'Prsten2',
  'Trinket1', 'Trinket2', 'Plast', 'MainHand', 'OffHand', 'Dalkova' }

-- rozbor jednoho itemu
if OPT.item then
  local id = tonumber(OPT.item)
  print(('== %s (%d), req %d, staty z: %s'):format(name(id), id, req(id), TIPS.source(id) or 'NIC'))
  local d = TIPS.get(id, 60)
  for _, l in ipairs(d and d.lines or {}) do print('   ' .. l.leftText .. (l.rightText and ('    [' .. l.rightText .. ']') or '')) end
  local st, blocked, rq, fl = G.parse(d)
  print('   parse: ' .. stStr(st) .. (fl and fl.unk and '  (unk: efekt nespocitan)' or '') .. (fl and fl.classes and ('  classes=' .. fl.classes) or ''))
  print('   zdroje: ' .. ORACLE.sources(id))
  for _, cls in ipairs(CORDER) do
    for _, spec in ipairs(SPECS[cls]) do
      setChar(cls, spec, 60)
      local cw = G.canWear(cls, 60, 'item:' .. id, fl)
      print(('   %-8s %-9s skore %6.1f  %s%s'):format(cls, spec, G.score(st), cw == false and 'NEMUZE NOSIT' or '',
        cw ~= false and (ORACLE.whyNot(id, cls) and ('  NEDOSTUPNE: ' .. ORACLE.whyNot(id, cls)) or '') or ''))
    end
  end
  os.exit(0)
end

local levels = {}
for v in OPT.levels:gmatch('%d+') do levels[#levels + 1] = tonumber(v) end
local t0 = os.clock()
for _, cls in ipairs(CORDER) do
  if not OPT.class or OPT.class:upper() == cls then
    for _, spec in ipairs(SPECS[cls]) do
      if not OPT.spec or OPT.spec == spec then
        EQ = {}
        say(('\n######## %s / %s (%s)'):format(cls, spec, G.SPECS[spec] and G.SPECS[spec].label or '?'))
        for _, L in ipairs(levels) do
          setChar(cls, spec, L)
          equipBest(cls, spec, L - 1)   -- co by mel na sobe z predchozich doporuceni
          setChar(cls, spec, L)
          if OPT.gear then
            local g = {}
            for s = 1, 18 do if EQ[s] then g[#g + 1] = SLOTN[s] .. '=' .. name(idid(EQ[s])) end end
            say(('-- lvl %d vybaveni: %s'):format(L, table.concat(g, ', ')))
          end
          say(('-- lvl %d Seznam prani:'):format(L))
          for _, e in ipairs(ids(run('wishlist'))) do
            say(('   %-36s %6s  req %2d  [%s]  %s'):format(strip(e.row.title), strip(e.row.right), req(e.id), TIPS.source(e.id) or 'BEZ STATU', strip(e.row.sub)))
            check(cls, spec, L, 'Seznam prani', e.id)
            if strip(e.row.sub):match('^%?') and not warnSeen['s' .. e.id] then
              warnSeen['s' .. e.id] = true warns = warns + 1
              print(('VAROVANI %s/%s lvl %d: %s (%d) nabidnut bez zdroje ("?")  [%s]'):format(cls, spec, L, name(e.id), e.id, ORACLE.sources(e.id)))
            end
          end
          for _, e in ipairs(ids(run('drops'))) do check(cls, spec, L, 'Dropy', e.id) end
          for _, e in ipairs(ids(run('crafts'))) do check(cls, spec, L, 'Craft', e.id) end
          if OPT.slot then
            say(('-- lvl %d %s (poradi):'):format(L, OPT.slot))
            for k, e in ipairs(ids(run('wishlist', OPT.slot))) do
              if k <= tonumber(OPT.top) then
                say(('   %2d. %-34s %6s  req %2d  [%s]  %s'):format(k, strip(e.row.title):gsub('^[^:]+: ', ''), strip(e.row.right), req(e.id), TIPS.source(e.id) or 'BEZ STATU', strip(e.row.sub)))
              end
              check(cls, spec, L, 'Seznam prani/' .. OPT.slot, e.id)
            end
          end
        end
      end
    end
  end
end
print(('\nSOUHRN: %d doporuceni zkontrolovano, %d FAIL (nedostupne na Foreveru), %d VAROVANI; tooltipy: hra %d, wowsims %d, bez statu %d; %.0f s')
  :format(offered, fails, warns, TIPS.counts.hra, TIPS.counts.sims, TIPS.counts.nic, os.clock() - t0))
if not OPT.tips then print('Pozn.: bez tooltipu ze hry (--tips) jsou staty z wowsims (Classic) - Forever vlastni itemy a zmeny statu chybi.') end
os.exit(fails > 0 and 1 or 0)
