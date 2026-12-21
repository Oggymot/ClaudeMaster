-- ClaudeMaster: plan trasy questu (s databazi ForeverDB, volitelny addon - GPL-3, viz jeho LICENSE-DATA).
-- Kdyz je ForeverDB nainstalovana, addon si ji na vyzadani nacte a:
--  * z questu v logu sestavi poradi zastavek s co nejkratsi cestou (odevzdat / splnit)
--  * u odevzdani rekne, jaky quest navazuje a kam vede (aby se nelitalo zpatky)
--  * nabidne questy "po ceste" pro tvuj level (quest-giveri u trasy)
--  * pri otevreni mapy letu varuje, co jeste v teto oblasti zbyva
-- /cm trasa = okno s trasou (prvni otevreni databazi nacte - chvili to sekne)
local ADDON, ns = ...
if not ns.enabled then return end
local pc, safe, safeNum, safeBool = ns.pc, ns.safe, ns.safeNum, ns.safeBool

local R = {}
ns.Route = R
local QL = C_QuestLog
local DB

------------------------------------------------------------------------------------------
-- Databaze
------------------------------------------------------------------------------------------
function R.available()
  if ForeverDB and ForeverDB.quest then return true end
  local get = C_AddOns and C_AddOns.GetAddOnInfo or GetAddOnInfo
  if not get then return false end
  local name, _, _, loadable, reason = pc(get, 'ForeverDB')
  return name ~= nil and reason ~= 'MISSING'
end
function R.load()
  if DB then return true end
  if not (ForeverDB and ForeverDB.quest) then
    if InCombatLockdown() then return false, 'v boji ne' end
    local load = C_AddOns and C_AddOns.LoadAddOn or LoadAddOn
    if not load then return false, 'nejde nacist' end
    local ok, loaded, why = pcall(load, 'ForeverDB')
    if not ok or not loaded then return false, tostring(why or 'ForeverDB neni nainstalovana') end
  end
  if not (ForeverDB and ForeverDB.quest and ForeverDB.spm) then return false, 'ForeverDB bez dat' end
  DB = ForeverDB
  if ns.MobDB then
    if ns.MobDB.cacheFresh and not ns.MobDB.cacheFresh() then pcall(ns.MobDB.buildCache) end
    if ns.MobDB.reset then pcall(ns.MobDB.reset) end
  end
  return true
end
-- po prihlaseni: jen kdyz tooltipova cache chybi / je ze starsi verze ForeverDB (jinak se databaze nenacita = setri pamet a FPS)
do
  local f = CreateFrame('Frame')
  pcall(f.RegisterEvent, f, 'PLAYER_ENTERING_WORLD')
  local tries = 0
  local function try()
    if DB or not ns.db or ns.db.fdbAuto == false or not R.available() then return end
    if ns.MobDB and ns.MobDB.cacheFresh and ns.MobDB.cacheFresh() then return end
    tries = tries + 1
    if InCombatLockdown() then if tries < 30 and C_Timer then C_Timer.After(10, try) end return end
    pcall(R.load)
  end
  f:SetScript('OnEvent', function()
    f:UnregisterEvent('PLAYER_ENTERING_WORLD')
    if C_Timer then C_Timer.After(12, try) end
  end)
end

------------------------------------------------------------------------------------------
-- Pozice: mapa (uiMap) + procenta*10 z databaze -> svetove souradnice (yardy)
------------------------------------------------------------------------------------------
local wcache = {}
local function world(map, x, y)
  local key = map .. ':' .. x .. ':' .. y
  local w = wcache[key]
  if w == nil then
    w = false
    if C_Map and C_Map.GetWorldPosFromMapPos and CreateVector2D then
      local cont, v = pc(C_Map.GetWorldPosFromMapPos, map, CreateVector2D(x / 1000, y / 1000))
      if cont and v then
        local wx, wy = v.x or (v.GetXY and v:GetXY()), v.y
        if type(wx) == 'number' and type(wy) == 'number' then w = { c = cont, x = wx, y = wy } end
      end
    end
    wcache[key] = w
  end
  return w or nil
end
local function playerPos()
  local map = C_Map and safeNum(pc(C_Map.GetBestMapForUnit, 'player'))
  if not map then return nil end
  local p = pc(C_Map.GetPlayerMapPosition, map, 'player')
  if not p then return nil end
  local x, y = p.x, p.y
  if p.GetXY then x, y = p:GetXY() end
  x, y = safeNum(x), safeNum(y)
  if not (x and y) or (x == 0 and y == 0) then return nil end
  local cont, v = pc(C_Map.GetWorldPosFromMapPos, map, p)
  if not cont or not v then return nil end
  return { c = cont, x = v.x, y = v.y, map = map }
end
local function dist(a, b)
  if not (a and b) then return 99999 end
  if a.c ~= b.c then return 99999 end
  local dx, dy = a.x - b.x, a.y - b.y
  return math.sqrt(dx * dx + dy * dy)
end
local function mapName(map)
  local i = C_Map and C_Map.GetMapInfo and pc(C_Map.GetMapInfo, map)
  return type(i) == 'table' and safe(i.name) or ('mapa ' .. tostring(map))
end
-- kontinent / svet -> konkretni zona (aby "Kde levelit" neukazovalo Eastern Kingdoms)
local ctype = {}
local function isContinent(map)
  if ctype[map] == nil then
    local i = C_Map and C_Map.GetMapInfo and pc(C_Map.GetMapInfo, map)
    local t = type(i) == 'table' and safeNum(i.mapType)
    ctype[map] = (t ~= nil and t <= 2) or false
  end
  return ctype[map]
end
local function toZone(map, x, y, w)
  if not (map and x and w and isContinent(map) and C_Map.GetMapInfoAtPosition and CreateVector2D) then return map, x, y end
  local z = pc(C_Map.GetMapInfoAtPosition, map, x / 1000, y / 1000)
  local zid = type(z) == 'table' and safeNum(z.mapID)
  if not zid or zid == map or isContinent(zid) then return map, x, y end
  local um, v = pc(C_Map.GetMapPosFromWorldPos, w.c, CreateVector2D(w.x, w.y), zid)
  if not (um and v and v.x) then return map, x, y end
  return zid, math.floor(v.x * 1000), math.floor(v.y * 1000)
end
-- body jednoho zdroje ("c123" / "o456"): { {map, x, y, w}, ... }
local scache = {}
local function spots(key)
  if scache[key] then return scache[key] end
  local out = {}
  local m = DB.spm[key]
  if type(m) == 'table' then
    for map, xy in pairs(m) do
      for i = 1, #xy - 1, 2 do
        local w = world(map, xy[i], xy[i + 1])
        if w then
          local zm, zx, zy = toZone(map, xy[i], xy[i + 1], w)
          out[#out + 1] = { map = zm, x = zx, y = zy, w = w }
        end
      end
    end
  end
  -- jen svetove souradnice (spw: { {kontinent, x, y, x, y, ...} }) -> mapa pro sipku pres hru
  if #out == 0 and type(DB.spw) == 'table' and type(DB.spw[key]) == 'table' then
    for _, e in ipairs(DB.spw[key]) do
      local cont = e[1]
      -- instance (dungeon) se preskoci: viz R.instance
      for i = 2, (cont == 0 or cont == 1 or cont == 530) and math.min(#e - 1, 12) or 0, 2 do
        local w = { c = cont, x = e[i], y = e[i + 1] }
        local map, mx, my
        if C_Map and C_Map.GetMapPosFromWorldPos and CreateVector2D then
          local um, v = pc(C_Map.GetMapPosFromWorldPos, cont, CreateVector2D(e[i], e[i + 1]))
          if um and v then map, mx, my = um, math.floor((v.x or 0) * 1000), math.floor((v.y or 0) * 1000) end
          if map then map, mx, my = toZone(map, mx, my, w) end
        end
        out[#out + 1] = { map = map, x = mx, y = my, w = w }
      end
    end
  end
  scache[key] = out
  return out
end
-- vsechny spawny zdroje (spots() bere u spw jen prvnich 6 kvuli rychlosti trasy) - pro kruhy na mape a pocty
local acache = {}
local function allSpots(key)
  if acache[key] then return acache[key] end
  local out = spots(key)
  if not (type(DB.spm) == 'table' and DB.spm[key]) and type(DB.spw) == 'table' and type(DB.spw[key]) == 'table' then
    out = {}
    for _, e in ipairs(DB.spw[key]) do
      local cont = e[1]
      for i = 2, (cont == 0 or cont == 1 or cont == 530) and #e - 1 or 0, 2 do
        if #out >= 600 then break end
        local w = { c = cont, x = e[i], y = e[i + 1] }
        local map, mx, my
        if C_Map and C_Map.GetMapPosFromWorldPos and CreateVector2D then
          local um, v = pc(C_Map.GetMapPosFromWorldPos, cont, CreateVector2D(e[i], e[i + 1]))
          if um and v then map, mx, my = um, math.floor((v.x or 0) * 1000), math.floor((v.y or 0) * 1000) end
          if map then map, mx, my = toZone(map, mx, my, w) end
        end
        out[#out + 1] = { map = map, x = mx, y = my, w = w }
      end
    end
  end
  acache[key] = out
  return out
end
R.allSpots = allSpots
-- pocet spawnu bez prepoctu map (rychle, pro seznamy)
function R.spawnCount(key)
  if acache[key] then return #acache[key] end
  if type(DB.spm) == 'table' and DB.spm[key] then return #spots(key) end
  local n = 0
  for _, e in ipairs(type(DB.spw) == 'table' and DB.spw[key] or {}) do
    if e[1] == 0 or e[1] == 1 or e[1] == 530 then n = n + math.floor((#e - 1) / 2) end
  end
  return n
end
-- dungeony: id instance (spw) -> nazev, vchod (D.dng podle jmena)
local INST = { [30] = 'Alterac Valley', [33] = 'Shadowfang Keep', [34] = 'The Stockade', [36] = 'The Deadmines',
  [43] = 'Wailing Caverns', [47] = 'Razorfen Kraul', [48] = 'Blackfathom Deeps', [70] = 'Uldaman', [90] = 'Gnomeregan',
  [109] = "The Temple of Atal'Hakkar", [129] = 'Razorfen Downs', [189] = 'Scarlet Monastery', [209] = "Zul'Farrak",
  [229] = 'Blackrock Spire', [230] = 'Blackrock Depths', [249] = "Onyxia's Lair", [289] = 'Scholomance', [309] = "Zul'Gurub",
  [329] = 'Stratholme', [349] = 'Maraudon', [369] = 'Deeprun Tram', [389] = 'Ragefire Chasm', [409] = 'Molten Core',
  [429] = 'Dire Maul', [449] = "Champions' Hall", [450] = 'Hall of Legends', [469] = 'Blackwing Lair', [489] = 'Warsong Gulch',
  [509] = "Ruins of Ahn'Qiraj", [529] = 'Arathi Basin', [531] = "Temple of Ahn'Qiraj", [533] = 'Naxxramas' }
local SHOW = { ["The Temple of Atal'Hakkar"] = 'Sunken Temple' }
-- raid nebo dungeon (popisky "raid X" / "dungeon X"): DungeonJournal raidPage + zname raidy Classic / Forever
local RAIDNAMES = { ['Molten Core'] = true, ["Onyxia's Lair"] = true, ['Blackwing Lair'] = true, ["Zul'Gurub"] = true,
  ["Ruins of Ahn'Qiraj"] = true, ["Ahn'Qiraj"] = true, ["Temple of Ahn'Qiraj"] = true, ['Naxxramas'] = true,
  ['Hyjal Summit'] = true, ['Barrow Deeps'] = true }
function R.isRaid(name)
  if type(name) ~= 'string' then return false end
  if RAIDNAMES[name] then return true end
  local F = R.FDJ and R.FDJ()
  local d = F and type(F.DB) == 'table' and F.DB[name]
  return type(d) == 'table' and d.raidPage and true or false
end
-- "raid X" / "dungeon X"
function R.instLabel(name, cap)
  local k = R.isRaid(name) and 'raid' or 'dungeon'
  if cap then k = k:sub(1, 1):upper() .. k:sub(2) end
  return k .. ' ' .. tostring(name or '?')
end
local entr = {}
local function entrance(name)
  if entr[name] == nil then
    entr[name] = false
    for _, d in pairs(DB.dng or {}) do
      local e = type(d) == 'table' and d[1] == name and type(d[3]) == 'table' and d[3]
      if e then
        local w = world(e[1], e[2], e[3])
        if w then entr[name] = { map = e[1], x = e[2], y = e[3], w = w } break end
      end
    end
  end
  return entr[name] or nil
end
-- kridla dungeonu (jedna instance, vic casti s vlastnim vstupem): boss / mob -> kridlo
local WINGS = {
  [429] = { -- Dire Maul
    East = { 'Zevrim Thornhoof', 'Hydrospawn', 'Lethtendris', 'Pusillin', 'Alzzin the Wildshaper', 'Isalien', 'Old Ironbark',
      'Warpwood Crusher', 'Warpwood Treant', 'Warpwood Stomper', 'Warpwood Tangler', 'Phase Lasher', 'Fel Lash', 'Whip Lasher', 'Death Lash' },
    West = { 'Tendris Warpwood', 'Illyanna Ravenoak', 'Magister Kalendris', "Immol'thar", 'Prince Tortheldrin', "Tsu'zee",
      "Lord Hel'nurath", 'Revanchion', 'Highborne Summoner', 'Arcane Aberration', 'Mana Remnant', 'Eldreth Spectre',
      'Eldreth Sorcerer', 'Eldreth Darter', 'Residual Monstrosity', 'Petrified Treant', 'Ironbark Protector', 'Skeletal Highborne' },
    North = { "Guard Mol'dar", 'Stomper Kreeg', 'Guard Fengus', "Guard Slip'kik", 'Captain Kromcrush', "Cho'Rush the Observer",
      'King Gordok', 'Gordok Brute', 'Gordok Mage-Lord', 'Gordok Warlock', 'Gordok Captain', 'Gordok Reaver', 'Carrion Swarmer' },
  },
  [189] = { -- Scarlet Monastery
    Graveyard = { 'Interrogator Vishas', 'Bloodmage Thalnos', 'Ironspine', 'Azshir the Sleepless', 'Fallen Champion',
      'Scarlet Torturer', 'Haunting Phantasm', 'Anguished Dead', 'Unfettered Spirit' },
    Library = { 'Houndmaster Loksey', 'Arcanist Doan', 'Scarlet Adept', 'Scarlet Gallant', 'Scarlet Diviner', 'Scarlet Beastmaster', 'Scarlet Chaplain' },
    Armory = { 'Herod', 'Scarlet Myrmidon', 'Scarlet Defender', 'Scarlet Protector', 'Scarlet Guardsman' },
    Cathedral = { 'Scarlet Commander Mograine', 'High Inquisitor Whitemane', 'High Inquisitor Fairbanks', 'Scarlet Champion',
      'Scarlet Centurion', 'Scarlet Abbot', 'Scarlet Monk', 'Scarlet Wizard', 'Scarlet Sorcerer' },
  },
  [229] = { -- Blackrock Spire
    Lower = { 'Highlord Omokk', "Shadow Hunter Vosh'gajin", 'War Master Voone', 'Mother Smolderweb', 'Urok Doomhowl',
      'Quartermaster Zigris', 'Halycon', 'Gizrul the Slavener', 'Overlord Wyrmthalak', 'Spirestone Butcher',
      'Spirestone Battle Lord', 'Spirestone Lord Magus', 'Ghok Bashguud', 'Bannok Grimaxe', 'Crystal Fang', 'Burning Felguard' },
    Upper = { 'Pyroguard Emberseer', 'Solakar Flamewreath', 'Goraluk Anvilcrack', 'Jed Runewatcher', 'Gyth',
      'Warchief Rend Blackhand', 'The Beast', 'General Drakkisath', 'Lord Valthalak', 'Mor Grayhoof',
      'Rage Talon Dragonspawn', 'Blackhand Dragon Handler', 'Chromatic Elite Guard', 'Chromatic Dragonspawn', 'Blackhand Elite' },
  },
  [329] = { -- Stratholme
    ['Main Gate (Live)'] = { 'Timmy the Cruel', 'Malor the Zealous', 'Cannon Master Willey', 'Archivist Galford', 'Balnazzar',
      'Hearthsinger Forresten', 'The Unforgiven', 'Skul', 'Stratholme Courier', 'Fras Siabi', 'Crimson Hammersmith',
      'Postmaster Malown', 'Sothos', 'Jarien', 'Crimson Conjuror', 'Crimson Gallant', 'Crimson Sorcerer', 'Crimson Battle Mage' },
    ['Service Entrance (Undead)'] = { 'Magistrate Barthilas', "Nerub'enkan", 'Baroness Anastari', 'Maleki the Pallid',
      'Ramstein the Gorger', 'Baron Rivendare', 'Black Guard Swordsmith', 'Stonespine', 'Thuzadin Shadowcaster',
      'Thuzadin Necromancer', 'Venom Belcher', 'Bile Spewer', 'Black Guard Sentry' },
  },
  [349] = { -- Maraudon
    ['Orange (Wicked Grotto)'] = { 'Noxxion', 'Razorlash' },
    ['Purple (Foulspore Cavern)'] = { 'Lord Vyletongue', 'Meshlok the Harvester' },
    ['Inner (Earth Song Falls)'] = { 'Celebras the Cursed', 'Landslide', 'Tinkerer Gizlock', 'Rotgrip', 'Princess Theradras' },
  },
}
local wingBy   -- jmeno -> { id, wing }
local function wingOf(name)
  if not wingBy then
    wingBy = {}
    for id, ws in pairs(WINGS) do for w, list in pairs(ws) do for _, n in ipairs(list) do wingBy[n] = { id = id, wing = w } end end end
  end
  return name and wingBy[name]
end
-- { id, name, wing, full, p = vchod } nebo nil
function R.instance(key)
  local list = type(DB.spw) == 'table' and DB.spw[key]
  local nid = tonumber(key:sub(2))
  local nm = key:sub(1, 1) == 'c' and DB.npc[nid] and DB.npc[nid][1]
  local wg = wingOf(nm)
  local function make(id)
    local name = INST[id]
    if not name and GetRealZoneText then local z = safe(pc(GetRealZoneText, id)) if type(z) == 'string' and z ~= '' then name = z end end
    name = name or ('instance ' .. id)
    local w = wg and wg.id == id and wg.wing or nil
    local show = SHOW[name] or name
    local full = w and (show .. ' ' .. w) or show
    -- DungeonJournal zna kridlo bosse presne (napr. "Dire Maul: East", "Lower Blackrock Spire")
    local fk = R.fdjBossDungeon and (R.fdjBossDungeon(nid) or R.fdjBossDungeon(nm))
    if fk and fk ~= show then full = fk end
    return { id = id, name = show, wing = w, full = full, p = entrance(name) }
  end
  if type(list) ~= 'table' then
    if wg then return make(wg.id) end   -- boss bez spawnu, ale vime kde je
    return nil
  end
  for _, e in ipairs(list) do
    local id = e[1]
    if id ~= 0 and id ~= 1 and id ~= 530 then return make(id) end
  end
end
------------------------------------------------------------------------------------------
-- Obsah WoW Forever: instance, ktere ve hre zatim nejsou, a ty, ktere se otevrou k datu
-- (podle novinek; projit a aktualizovat pri kazde zmene obsahu - CONTENT.checked)
------------------------------------------------------------------------------------------
R.CONTENT = {
  checked = '2026-12-06',
  -- id instance (spw) -> nazev; ve WoW Forever nejsou ani na roadmape
  locked = { [409] = 'Molten Core', [469] = 'Blackwing Lair', [309] = "Zul'Gurub",
    [509] = "Ruins of Ahn'Qiraj", [531] = "Temple of Ahn'Qiraj", [533] = 'Naxxramas' },
  -- otevre se k datu (UTC epoch); Onyxia, Barrow Deeps a Hyjal Summit 9. 12. 2026
  opens = { [249] = 1796774400 },
  -- instance, kde ma ForeverDB loot z WoW Classic, ale WoW Forever tam dava jiny (Onyxia: T1 tokeny misto T2):
  -- dropy z nich se v Pruzkumniku nenabizi (skutecny loot je v Dungeon Journalu)
  classicLoot = { [249] = "Onyxia's Lair" },
  -- bossove bez spawnu v databazi (raidy) a world bossove, kteri ve hre nejsou: jmeno -> kde
  lockedNpc = {
    ['Molten Core'] = { 'Lucifron', 'Magmadar', 'Gehennas', 'Garr', 'Baron Geddon', 'Shazzrah', 'Sulfuron Harbinger',
      'Golemagg the Incinerator', 'Majordomo Executus', 'Ragnaros', 'Flamewaker Elite', 'Prince Thunderaan' },
    ['Blackwing Lair'] = { 'Razorgore the Untamed', 'Vaelastrasz the Corrupt', 'Broodlord Lashlayer', 'Firemaw', 'Ebonroc',
      'Flamegor', 'Chromaggus', 'Nefarian' },
    ["Zul'Gurub"] = { "High Priestess Jeklik", 'High Priest Venoxis', "High Priestess Mar'li", 'High Priest Thekal',
      'High Priestess Arlokk', 'Hakkar', 'Bloodlord Mandokir', "Jin'do the Hexxer", "Gahz'ranka", "Gri'lek", "Hazza'rah",
      'Renataki', 'Wushoolay', 'Ohgan' },
    ["Ruins of Ahn'Qiraj"] = { 'Kurinnaxx', 'General Rajaxx', 'Moam', 'Buru the Gorger', 'Ayamiss the Hunter', 'Ossirian the Unscarred' },
    ["Temple of Ahn'Qiraj"] = { 'The Prophet Skeram', 'Vem', 'Lord Kri', 'Princess Yauj', 'Battleguard Sartura', 'Fankriss the Unyielding',
      'Viscidus', 'Princess Huhuran', "Emperor Vek'lor", "Emperor Vek'nilash", 'Ouro', "C'Thun", "Eye of C'Thun" },
    ['Naxxramas'] = { "Anub'Rekhan", 'Grand Widow Faerlina', 'Maexxna', 'Noth the Plaguebringer', 'Heigan the Unclean', 'Loatheb',
      'Instructor Razuvious', 'Gothik the Harvester', "Thane Korth'azz", 'Lady Blaumeux', 'Highlord Mograine', 'Sir Zeliek',
      'Patchwerk', 'Grobbulus', 'Gluth', 'Thaddius', 'Sapphiron', "Kel'Thuzad", 'Atiesh' },
    -- world bossove: na Foreveru zatim zadni (jen jednodenni event na konci bety), k 6. 12. 2026
    ['world boss (zatim neni)'] = { 'Lord Kazzak', 'Azuregos', 'Emeriss', 'Lethon', 'Taerar', 'Ysondre' },
    -- Scourge Invasion (event k Naxxramasu): na Foreveru neni
    ['Scourge Invasion (event)'] = { 'Lumbering Horror', 'Spirit of the Damned', 'Bone Witch', 'Scorn', 'Sever',
      'Balzaphon', "Lady Falther'ess", 'Revanchion', 'Malformed Revenant' },
    ['Silithus (world boss)'] = { 'Prince Skaldrenox', 'Lord Skwol', 'Baron Kazum', 'High Marshal Whirlaxis',
      'Colossus of Zora', 'Colossus of Regal', 'Colossus of Ashi', 'The Duke of Cynders', 'The Duke of Fathoms',
      'The Duke of Shards', 'The Duke of Zephyrs', 'Crimson Templar', 'Azure Templar', 'Hoary Templar', 'Earthen Templar' },
    -- invaze Qiraji do Kalimdoru (valecne usili AQ): bez otevreni AQ se nespawnuji; jejich loot = world dropy (nalezeno tools/sim.lua)
    ["Ahn'Qiraj invaze (event)"] = { 'Qiraji Captain', 'Qiraji Captain Ka\'ark', 'Qiraji Lieutenant', 'Qiraji Lieutenant Jo-rel',
      'Qiraji Lieutenant General', 'Qiraji Officer', 'Qiraji Officer Zod', 'Eroded Anubisath Warbringer' },
  },
}
-- npc id -> kde (z lockedNpc podle jmena v DB)
local lockedIds
local function lockedNpc(id)
  if not lockedIds then
    lockedIds = {}
    local byName = {}
    for where, list in pairs(R.CONTENT.lockedNpc) do for _, n in ipairs(list) do byName[n] = where end end
    for nid, n in pairs(DB.npc or {}) do local w = type(n) == 'table' and byName[n[1]] if w then lockedIds[nid] = w end end
  end
  return lockedIds[id]
end
local function now() return safeNum(pc(GetServerTime)) or (time and time()) or 0 end
function R.instOpen(id)
  local C = R.CONTENT
  if C.locked[id] then return false end
  local t = C.opens[id]
  if t and now() < t then return false end
  return true
end
-- zdroj (npc id nebo klic 'c123') je ve hre dostupny: aspon jeden spawn mimo zamcene instance
function R.srcOpen(npc)
  local key = type(npc) == 'number' and ('c' .. npc) or npc
  if lockedNpc(tonumber(key:sub(2))) then return false end
  local list = type(DB.spw) == 'table' and DB.spw[key]
  if type(list) ~= 'table' or #list == 0 then return true end
  for _, e in ipairs(list) do if R.instOpen(e[1]) then return true end end
  return false
end
-- zdroj lootu: dostupny a jeho loot v ForeverDB plati i pro WoW Forever (ne Classic tabulky Onyxie apod.)
function R.lootOpen(npc)
  if not R.srcOpen(npc) then return false end
  local key = type(npc) == 'number' and ('c' .. npc) or npc
  local list = type(DB.spw) == 'table' and DB.spw[key]
  if type(list) ~= 'table' or #list == 0 then return true end
  local CL = R.CONTENT.classicLoot
  for _, e in ipairs(list) do if R.instOpen(e[1]) and not CL[e[1]] then return true end end
  return false
end
-- spawny zdroje (mob 'c123' / objekt 'o45'): true = aspon jeden v otevrenem obsahu, false = vsechny v zavrenem
-- (nebo zamceny boss), nil = databaze o spawnu nic nevi
local function spawnOpen(key)
  if key:sub(1, 1) == 'c' and lockedNpc(tonumber(key:sub(2)) or 0) then return false end
  local list = type(DB.spw) == 'table' and DB.spw[key]
  if type(list) == 'table' and #list > 0 then
    local CL = R.CONTENT.classicLoot
    for _, e in ipairs(list) do if R.instOpen(e[1]) and not CL[e[1]] then return true end end
    return false
  end
  if type(DB.spm) == 'table' and DB.spm[key] then return true end   -- poloha z WoW Forever (mapa)
  return nil
end
-- drop list itemu ({id, sance, ...}) ma zdroj, ktery na Foreveru jde: mob / objekt se spawnem v otevrenem obsahu.
-- Zdroj bez spawnu v databazi (Flamewaker Healer v MC) se pocita jen tehdy, kdyz zadny jiny zdroj neni prokazatelne
-- v zavrenem obsahu (Bracers of Might: Molten Giant [MC] + Flamewaker Healer [bez spawnu] -> nedostupne).
-- -> jde (spawn v otevrenem obsahu), nevime (zdroj bez spawnu), zavreno (zdroj jen v zavrenem obsahu)
local function dropState(dl, prefix)
  local unknown, closed = false, false
  if type(dl) ~= 'table' then return false, false, false end
  for j = 1, #dl - 1, 2 do
    local ch = dl[j + 1] or 0
    if ch > 0 or prefix == 'o' then
      local o = spawnOpen((prefix or 'c') .. dl[j])
      -- objekt se sanci 0 (= neznama): jen "nevime" (Wind Stone v Silithu: Abyssal Signet ve skutecnosti pada z vevody)
      if o and ch == 0 then o = nil end
      if o then return true, unknown, closed elseif o == false then closed = true else unknown = true end
    end
  end
  return false, unknown, closed
end
function R.dropOpen(dl, prefix)
  local open, unknown, closed = dropState(dl, prefix)
  return open or (unknown and not closed)
end
-- quest na WoW Forever neni: smazany (qgone) nebo ho klient Foreveru nezna (qnoclient, napr. Dreadnaught z Naxxu)
function R.questGone(qid)
  if type(DB.qgone) == 'table' and DB.qgone[qid] then return true end
  return type(DB.qnoclient) == 'table' and DB.qnoclient[qid] ~= nil
end
-- questy, ktere potrebuji item, o kterem ForeverDB nevi (bez nej quest nejde vzit / videt)
-- The Balance of Light and Shadow (Benediction / Anathema): Eris Havenfire je videt jen s The Eye of Divinity z MC
R.CONTENT.questNeeds = { [7621] = { 18646 }, [7622] = { 18646 } }
-- frakce, ktere se na Foreveru nedaji vyfarmit (rep jen z zavrenych raidu)
R.CONTENT.closedRep = { [910] = 'Brood of Nozdormu (AQ)', [270] = 'Zandalar Tribe (ZG)' }
-- item -> questy, ktere item zacina (ForeverDB start: item -> quest)
local startBy
local function startItems(qid)
  if not startBy then
    startBy = {}
    for iid, q in pairs(type(DB.start) == 'table' and DB.start or {}) do
      q = tonumber(q)
      if q then local l = startBy[q] if l then l[#l + 1] = iid else startBy[q] = { iid } end end
    end
  end
  return startBy[qid]
end
-- jde item na WoW Forever ziskat? (drop z dostupneho moba / objektu, obchodnik, odmena dostupneho questu, raid z DJ)
-- Vysledky se pamatuji (databaze se za behu nemeni); behem vypoctu = "zatim ano" (cykly v retezech questu).
local itemMemo, questMemo = {}, {}
local itemOk, questOk
-- R.asClass: prehled class questu jine tridy (ClassQuests.lua) - questy se posuzuji, jako bys za ni hral
local function clsKey() if R.asClass then return R.asClass .. '*' end local _, c = pc(UnitClass, 'player') return tostring(safe(c) or '') end
itemOk = function(iid, depth)
  if (depth or 0) > 6 then return true end
  local ikey = iid .. ':' .. clsKey()
  local m = itemMemo[ikey]
  if m ~= nil then return m end
  itemMemo[ikey] = true
  local r
  local fl = R.fdjLoot and R.fdjLoot()
  if (type(DB.vend) == 'table' and DB.vend[iid]) or (fl and fl[iid]) then r = true end
  local known = false
  if not r and ((type(DB.odrop) == 'table' and DB.odrop[iid]) or (DB.drop and DB.drop[iid])) then
    known = true
    -- moby i objekty dohromady: zdroj bez spawnu (objekt, kam Abyssal Signet padne pri vyvolani vevody) se
    -- pocita jen kdyz zadny jiny zdroj neni v zavrenem obsahu
    local o1, u1, c1 = dropState(DB.drop and DB.drop[iid])
    local o2, u2, c2 = dropState(type(DB.odrop) == 'table' and DB.odrop[iid], 'o')
    if o1 or o2 or ((u1 or u2) and not (c1 or c2)) then r = true end
    -- questovy item nebo klic se sanci 0 = NPC ho da / vznikne pri questu (Symbol of Life, Whirlwind Weapon, Imprisoned Felhound Spirit)
    local it = DB.item and DB.item[iid]
    local dl = not r and type(it) == 'table' and (it[5] == 12 or it[5] == 13) and DB.drop and DB.drop[iid]
    if type(dl) == 'table' then
      local unknown, closed = false, false
      for j = 1, #dl - 1, 2 do
        if (dl[j + 1] or 0) == 0 then
          local o = spawnOpen('c' .. dl[j])
          if o then r = true break elseif o == nil then unknown = true else closed = true end
        end
      end
      if unknown and not closed and not c1 and not c2 then r = true end
    end
  end
  local rq = not r and DB.rew and DB.rew[iid]
  if type(rq) == 'table' then
    known = true
    -- material / questovy item z questu, ktery klient jen nezna (viz soft u questOk): vybava ale jen ze skutecneho questu
    local it = DB.item and DB.item[iid]
    local soft = type(it) == 'table' and (it[7] or 0) == 0
    for _, q in ipairs(rq) do if questOk(q, (depth or 0) + 1, soft) then r = true break end end
  end
  if r == nil then r = not known end      -- o zdroji nic nevime -> neblokovat
  itemMemo[ikey] = r
  return r
end
-- quest pro tebe dostupny: neni smazany, tvoje trida, rep jde ziskat, da se zacit (questgiver / item, ktery ho
-- zacina, jde ziskat), predchozi questy jdou splnit a potrebne itemy / cile jsou v otevrenem obsahu
-- (ne Vek'nilash's Circlet a The Fall of Ossirian z AQ, Glacial Wrists z Naxxu, The Lord of Blackrock z BWL)
-- soft: nevadi, ze quest nezna klient Foreveru (qnoclient) - ze ~780 takovych je 95 % opakovatelnych (odevzdavani materialu:
-- Fine Gold Thread, Essence of the Exile) a zbytek spoustece (Tome of Divinity); navazujici quest v klientovi je
questOk = function(qid, depth, soft)
  local key = qid .. ':' .. clsKey() .. (soft and 's' or '')
  local m = questMemo[key]
  if m ~= nil then return m end
  questMemo[key] = true
  local function res(v) questMemo[key] = v return v end
  depth = (depth or 0) + 1
  if depth > 6 then return res(true) end
  if (soft and type(DB.qgone) == 'table' and DB.qgone[qid]) or (not soft and R.questGone(qid)) or not (DB.quest and DB.quest[qid]) then return res(false) end
  local cls, mine = R.questClass(qid)
  if cls and not mine then return res(false) end
  local x = DB.qx and DB.qx[qid]
  x = type(x) == 'table' and x or {}
  -- reputace jen z zavrenych raidu (Brood of Nozdormu)
  if type(x[19]) == 'table' and R.CONTENT.closedRep[tonumber(x[19][1]) or 0] then return res(false) end
  -- jak quest zacit: questgiver na otevrenem miste, nebo item, ktery quest zacina
  local givers = DB.qg and DB.qg[qid]
  if type(givers) == 'table' and #givers > 0 then
    local any, closed = false, false
    for _, g in ipairs(givers) do
      local o = type(g) == 'string' and spawnOpen(g)
      if o == false then closed = true else any = true end
    end
    if closed and not any then return res(false) end
  else
    local st = startItems(qid) or (tonumber(x[18]) and { tonumber(x[18]) }) or nil
    if st then
      local ok = false
      for _, iid in ipairs(st) do if itemOk(iid, depth) then ok = true break end end
      if not ok then return res(false) end
    end
  end
  -- predchozi questy: x[3] staci jeden z nich, x[4] vsechny
  if type(x[3]) == 'table' and #x[3] > 0 then
    local ok = false
    for _, q in ipairs(x[3]) do if questOk(q, depth, true) then ok = true break end end
    if not ok then return res(false) end
  end
  for _, q in ipairs(type(x[4]) == 'table' and x[4] or {}) do
    -- zaporne = quest, ktery hotovy byt nesmi
    if q > 0 and not questOk(q, depth, true) then return res(false) end
  end
  for _, iid in ipairs(type(x[10]) == 'table' and x[10] or {}) do
    if not itemOk(iid, depth) then return res(false) end
  end
  for _, iid in ipairs(R.CONTENT.questNeeds[qid] or {}) do
    if not itemOk(iid, depth) then return res(false) end
  end
  -- zabit cil v zavrenem obsahu (Ossirian, C'Thun)
  for _, nid in ipairs(type(x[8]) == 'table' and x[8] or {}) do
    nid = tonumber(type(nid) == 'table' and nid[1] or nid)
    if nid and spawnOpen('c' .. nid) == false then return res(false) end
  end
  return res(true)
end
function R.questObtainable(qid, soft) return questOk(qid, 0, soft) end
function R.itemObtainable(iid) return itemOk(iid, 0) end
-- proc nedostupny: nazev instance + kdy (nebo nil)
function R.srcClosedWhy(npc)
  local key = type(npc) == 'number' and ('c' .. npc) or npc
  local ln = lockedNpc(tonumber(key:sub(2)))
  if ln then return ln .. ' - zatim neni ve hre' end
  local list = type(DB.spw) == 'table' and DB.spw[key]
  if type(list) ~= 'table' or R.srcOpen(key) then return nil end
  local id = list[1] and list[1][1]
  local C = R.CONTENT
  if C.locked[id] then return C.locked[id] .. ' - zatim neni ve hre' end
  if C.opens[id] then return (INST[id] or 'instance') .. ' - otevre se ' .. date('%d.%m.', C.opens[id]) end
  return 'zatim neni ve hre'
end
local function npcName(key)
  local id = tonumber(key:sub(2))
  local t = key:sub(1, 1) == 'c' and DB.npc[id] or DB.obj and DB.obj[id]
  return t and t[1] or key
end
-- nejblizsi bod ze seznamu zdroju
local function nearest(keys, from)
  local best, bd, bk
  for _, k in ipairs(keys or {}) do
    for _, s in ipairs(spots(k)) do
      local d = dist(from, s.w)
      if not bd or d < bd then best, bd, bk = s, d, k end
    end
  end
  return best, bd, bk
end
-- misto plneni questu (qsp: { [map] = {x,y,...} }), nejblizsi bod
local function gameWaypoint(qid)
  -- navigace hry (sipka questu): mapa + pozice dalsiho kroku / odevzdani
  if not (QL.GetNextWaypoint) then return nil end
  local map, x, y = pc(QL.GetNextWaypoint, qid)
  map, x, y = safeNum(map), safeNum(x), safeNum(y)
  if not (map and x and y) then return nil end
  local px, py = math.floor(x * 1000), math.floor(y * 1000)
  local w = world(map, px, py)
  return w and { map = map, x = px, y = py, w = w } or nil
end
local zcache = {}
local function zoneOf(map)
  if not map then return nil end
  if zcache[map] ~= nil then return zcache[map] or nil end
  local m, guard = map, 0
  while m and guard < 6 do
    local i = C_Map and C_Map.GetMapInfo and pc(C_Map.GetMapInfo, m)
    local t = type(i) == 'table' and safeNum(i.mapType)
    if not t or t <= 3 then break end
    m = safeNum(i.parentMapID) guard = guard + 1
  end
  zcache[map] = m or false
  return m
end
-- poloha questu z mapy hry (modra oblast / tecka): hledame na mapach, kde quest podle databaze je + zona hrace
local gpc = {}
local function gamePoi(qid, from)
  if not QL.GetQuestsOnMap then return nil end
  local c = gpc[qid]
  if c and GetTime() - c.at < 3 then
    if not c.p then return nil end
    return c.p, dist(from, c.p.w)
  end
  local maps = {}
  local me = playerPos()
  if me and me.map then maps[#maps + 1] = me.map local z = zoneOf(me.map) if z and z ~= me.map then maps[#maps + 1] = z end end
  local MD = ns.MobDB
  local o, t = MD and MD.questMaps and MD.questMaps(qid)
  for m in pairs(o or {}) do maps[#maps + 1] = m end
  for m in pairs(t or {}) do maps[#maps + 1] = m end
  local best, bd
  for _, m in ipairs(maps) do
    local l = pc(QL.GetQuestsOnMap, m)
    for _, q in ipairs(type(l) == 'table' and l or {}) do
      if safeNum(q.questID) == qid and safeNum(q.x) and safeNum(q.y) then
        local x, y = math.floor(q.x * 1000), math.floor(q.y * 1000)
        local w = world(m, x, y)
        local d = w and dist(from, w) or 99999
        if w and (not bd or d < bd) then best, bd = { map = m, x = x, y = y, w = w }, d end
      end
    end
  end
  gpc[qid] = { at = GetTime(), p = best }
  return best, bd
end
local function objective(qid, from)
  -- 1) hra (presna oblast cile), 2) databaze (qsp / x[16]), 3) moby k zabiti / zdroje potrebnych itemu
  local gp, gd = gamePoi(qid, from)
  if gp then return gp, gd end
  local m = DB.qsp and DB.qsp[qid]
  local x = DB.qx and DB.qx[qid]
  if type(m) ~= 'table' and type(x) == 'table' and type(x[16]) == 'table' then m = x[16] end
  if type(m) ~= 'table' then
    local g = gameWaypoint(qid)
    if g then return g, dist(from, g.w) end
    if type(x) == 'table' then
      local keys = {}
      for _, nid in ipairs(type(x[8]) == 'table' and x[8] or {}) do keys[#keys + 1] = 'c' .. nid end
      for _, iid in ipairs(type(x[10]) == 'table' and x[10] or {}) do
        local dl = DB.drop[iid]
        if dl then for j = 1, math.min(#dl - 1, 6), 2 do keys[#keys + 1] = 'c' .. dl[j] end end
        local od = DB.odrop and DB.odrop[iid]
        if od then for j = 1, math.min(#od - 1, 6), 2 do keys[#keys + 1] = 'o' .. od[j] end end
      end
      if keys[1] then
        local p, d = nearest(keys, from)
        if p then return p, d end
        -- cil jen v dungeonu: vchod do dungeonu
        for _, k in ipairs(keys) do
          local ins = R.instance and R.instance(k)
          if ins and ins.p and ins.p.w then return ins.p, dist(from, ins.p.w) end
        end
      end
    end
    return nil
  end
  local best, bd
  for map, xy in pairs(m) do
    for i = 1, #xy - 1, 2 do
      local w = world(map, xy[i], xy[i + 1])
      local d = w and dist(from, w)
      if w and (not bd or d < bd) then best, bd = { map = map, x = xy[i], y = xy[i + 1], w = w }, d end
    end
  end
  if best then best.map, best.x, best.y = toZone(best.map, best.x, best.y, best.w) end
  return best, bd
end
local function done(qid) return QL.IsQuestFlaggedCompleted and safeBool(pc(QL.IsQuestFlaggedCompleted, qid)) == true end

------------------------------------------------------------------------------------------
-- Hodnota questu: XP (z hry u questu v logu, jinak z databaze s ohledem na level), penize, odmeny
------------------------------------------------------------------------------------------
local function xpFactor(qlvl)
  local lvl = safeNum(pc(UnitLevel, 'player')) or 1
  local d = lvl - (qlvl or lvl)
  if d >= 10 then return 0.1 elseif d >= 9 then return 0.2 elseif d >= 8 then return 0.4
  elseif d >= 7 then return 0.6 elseif d >= 6 then return 0.8 end
  return 1
end
-- XP questu z ForeverDB: u casti questu (hlavne level 50+) je hodnota 10x vetsi nez ve hre
-- (Strange Sources 58000 vs 5800, median na levelu 60 66000 vs 6600). Nad 20000 -> deleno 10.
------------------------------------------------------------------------------------------
-- Addon DungeonJournal (ForeverDungeonJournal_NS), pokud je nainstalovany: overene XP questu,
-- sdilitelnost questu a mista zacatku / odevzdani / cile u questu, ktere ForeverDB nezna
------------------------------------------------------------------------------------------
local function FDJ() local t = _G.ForeverDungeonJournal_NS return type(t) == 'table' and t or nil end
R.FDJ = FDJ
-- false = quest se neda sdilet, true = da, nil = nevime
function R.shareable(qid)
  local F = FDJ()
  local a = F and type(F.QUEST_SHAREABILITY_AUDIT) == 'table' and F.QUEST_SHAREABILITY_AUDIT[qid]
  if a == nil then return nil end
  return a == true
end
local function fdjPt(t)
  if type(t) ~= 'table' then return nil end
  local m, x, y = tonumber(t.mapID), tonumber(t.x), tonumber(t.y)
  if not (m and x and y) then return nil end
  x, y = math.floor(x * 1000 + 0.5), math.floor(y * 1000 + 0.5)
  local w = world(m, x, y)
  return w and { map = m, x = x, y = y, w = w, label = t.label } or nil
end
R.fdjPt = fdjPt
-- loot bossu z DungeonJournal: itemID -> { boss, dungeon, npc, slot, q, name }
local fdjLootMap, fdjBossMap
local T1_PART = { 'hlava', 'ramena', 'hrud', 'ruce', 'nohy', 'boty' }
function R.fdjLoot()
  local F = FDJ()
  if not (F and type(F.DB) == 'table') then return nil end
  if fdjLootMap then return fdjLootMap end
  fdjLootMap, fdjBossMap = {}, {}
  for dn, d in pairs(F.DB) do
    -- lootFilterPage = docasna stranka s vysledky filtru lootu v DJ (kopie itemu z jinych dungeonu), ne dungeon
    if type(d) == 'table' and type(d.bosses) == 'table' and not d.questChainPage and not d.lootFilterPage then
      for _, b in ipairs(d.bosses) do
        if type(b) == 'table' and type(b.name) == 'string' then
          -- DungeonJournal 3.x: "Trash Drops" (b.trash) = loot z bezne havete, neni to boss
          if not b.trash then
            fdjBossMap[b.name] = dn
            if b.npcID then fdjBossMap[tonumber(b.npcID) or 0] = dn end
          end
          for _, it in ipairs(type(b.loot) == 'table' and b.loot or {}) do
            local id = type(it) == 'table' and tonumber(it[1])
            if id and id <= 0 then id = nil end   -- DJ: item, jehoz id jeste nikdo nezjistil (napr. Eskhandar's Left Claw)
            local old = id and fdjLootMap[id]
            -- item u bosse i v trash lootu: zdroj = boss (pairs() ma nahodne poradi)
            if id and (not old or (old.trash and not b.trash)) then
              fdjLootMap[id] = { boss = b.name, dungeon = dn, npc = tonumber(b.npcID), name = it[2], slot = it[3], q = tonumber(it[4]), trash = b.trash and true or nil }
            end
          end
        end
      end
    end
  end
  -- sdileny loot (stejny item u vic bossu)
  for dn, byB in pairs(type(F.SHARED_BY_BOSS) == 'table' and F.SHARED_BY_BOSS or {}) do
    for bn, list in pairs(type(byB) == 'table' and byB or {}) do
      for _, it in ipairs(type(list) == 'table' and list or {}) do
        local id = type(it) == 'table' and tonumber(it[1])
        if id and id > 0 and not fdjLootMap[id] then fdjLootMap[id] = { boss = bn, dungeon = dn, name = it[2], slot = it[3], q = tonumber(it[4]) } end
      end
    end
  end
  -- T1 na WoW Forever: raidovi bossove (Onyxia, Hyjal Summit, Barrow Deeps) davaji tokeny ("Corrupted Helm of the
  -- Harbinger"), ktere se meni za kus Forever T1 setu tve tridy -> kus setu ma stejny zdroj jako jeho token
  for class, sets in pairs(R.T1_SETS) do
    local g = R.T1_GROUP[class]
    for _, set in ipairs(sets) do
      for i, piece in ipairs(set) do
        local tok = R.T1_TOKENS[i] and R.T1_TOKENS[i][g]
        local e = tok and fdjLootMap[tok]
        if e and not fdjLootMap[piece] then
          local di = type(DB) == 'table' and type(DB.item) == 'table' and DB.item[piece]
          local nm = type(di) == 'table' and di[1] or (set.name .. ' - ' .. T1_PART[i])
          fdjLootMap[piece] = { boss = e.boss, dungeon = e.dungeon, npc = e.npc, q = 4, name = nm, token = tok, tokenName = e.name, set = set.name, trash = e.trash }
        end
      end
    end
  end
  return fdjLootMap
end
-- Forever T1 (z DungeonJournal 3.0.7, Systems/TierSets.lua - tam je lokalni, addon ho nevystavuje):
-- tokeny po slotech (hlava, ramena, hrud, ruce, nohy, boty) x skupina trid, a kusy setu ve stejnem poradi
R.T1_TOKENS = {
  { 279031, 279032, 279033 }, { 279028, 279029, 279030 }, { 279024, 279025, 279026 },
  { 279034, 279035, 279036 }, { 279037, 279038, 279039 }, { 279040, 279041, 279042 },
}
R.T1_GROUP = { HUNTER = 1, MAGE = 1, DRUID = 1, PALADIN = 2, ROGUE = 2, PRIEST = 2, WARRIOR = 3, SHAMAN = 3, WARLOCK = 3 }
R.T1_SETS = {
  WARRIOR = { { name = 'Battlegear of Glory', 280904, 280903, 280902, 280899, 280901, 280900 },
              { name = 'Battleplate of Glory', 280910, 280909, 280908, 280905, 280907, 280906 } },
  PALADIN = { { name = 'Justice Battlegear', 280930, 280929, 280928, 280925, 280927, 280926 },
              { name = 'Justice Armor', 280936, 280935, 280934, 280931, 280933, 280932 },
              { name = 'Justice Battleplate', 280937, 280942, 280941, 280938, 280940, 280939 } },
  HUNTER  = { { name = 'Wildstalker Armor', 280898, 280897, 280896, 280893, 280895, 280894 } },
  ROGUE   = { { name = 'Grimstitch Armor', 280877, 280876, 280879, 280875, 280872, 280878 } },
  PRIEST  = { { name = 'Vestments of Conviction', 280918, 280917, 280912, 280913, 280915, 280914 },
              { name = 'Raiments of Conviction', 280924, 280923, 280919, 280920, 280922, 280921 } },
  SHAMAN  = { { name = 'The Spiritcaller', 280951, 280944, 280950, 280949, 280947, 280945 },
              { name = "The Spiritcaller's Rage", 280957, 280956, 280955, 280952, 280954, 280953 },
              { name = "The Spiritcaller's Storm", 280963, 280962, 280961, 280958, 280960, 280959 } },
  MAGE    = { { name = 'Manaflare Regalia', 280455, 280454, 280450, 280451, 280453, 280452 } },
  WARLOCK = { { name = 'Demonheart Raiment', 280887, 280882, 280883, 280888, 280886, 280889 } },
  DRUID   = { { name = 'Grovekeeper Raiment', 280977, 280976, 280974, 280965, 280971, 280967 },
              { name = 'Grovekeeper Rage', 280986, 280987, 280988, 280991, 280989, 280990 },
              { name = 'Grovekeeper Eclipse', 280998, 280999, 281000, 281003, 281001, 281002 },
              { name = 'Grovekeeper Ferocity', 280992, 280993, 280994, 280997, 280995, 280996 } },
}
-- boss (jmeno nebo npc id) -> klic dungeonu v DungeonJournal (napr. "Dire Maul: East")
function R.fdjBossDungeon(nameOrId)
  if not R.fdjLoot() then return nil end
  return fdjBossMap[nameOrId]
end
-- level dungeonu "54-60" -> 54, 60
function R.fdjLevels(d)
  local lo, hi = tostring(d and d.level or ''):match('(%d+)%D+(%d+)')
  lo, hi = tonumber(lo), tonumber(hi)
  if not lo then lo = tonumber(tostring(d and d.level or ''):match('(%d+)')) hi = lo end
  return lo, hi
end
-- kind: 'start' / 'end' / 'obj'
function R.fdjPoint(qid, kind)
  local F = FDJ()
  if not (F and qid) then return nil end
  local d = type(F.QUEST_PREREQ_DETAILS) == 'table' and F.QUEST_PREREQ_DETAILS[qid]
  d = type(d) == 'table' and d or {}
  if kind == 'start' then return fdjPt(d.map) or fdjPt(type(F.QUEST_START_MAPS) == 'table' and F.QUEST_START_MAPS[qid]) or fdjPt(d.hubMap)
  elseif kind == 'end' then return fdjPt(d.turninMap)
  else return fdjPt(d.objectiveMap) end
end
-- predchozi questy podle DungeonJournal: { {id, name}, ... }
function R.fdjChain(qid)
  local F = FDJ()
  local c = F and type(F.QUEST_PREREQ_CHAINS) == 'table' and F.QUEST_PREREQ_CHAINS[qid]
  return type(c) == 'table' and c or nil
end
function R.fdjText(qid)
  local F = FDJ()
  local d = F and type(F.QUEST_PREREQ_DETAILS) == 'table' and F.QUEST_PREREQ_DETAILS[qid]
  return type(d) == 'table' and type(d.objective) == 'string' and d.objective or nil
end
-- XP questu, ktere v ForeverDB ani DungeonJournalu chybi (WoW Forever, plna hodnota na levelu questu; overeno na webu
-- 2026-12-21: Icy Veins DB, Out of Games, talentsforever). 78090 A Second Opinion nikde neni = nezname.
R.QUEST_XP = { [78088] = 2450, [78089] = 1850, [78091] = 2450, [78092] = 3050, [78093] = 4600 }
-- nil = XP nezname (ne nula!)
function R.dbXP(qid)
  -- DungeonJournal ma XP overene ve WoW Forever
  local F = FDJ()
  local fx = F and type(F.FOREVER_QUEST_XP_FALLBACK) == 'table' and tonumber(F.FOREVER_QUEST_XP_FALLBACK[qid])
  if fx then return fx end
  if R.QUEST_XP[qid] then return R.QUEST_XP[qid] end
  local r = DB and DB.qrw and DB.qrw[qid]
  local xp = type(r) == 'table' and tonumber(r[2]) or nil
  if not xp then return nil end
  if xp >= 20000 then xp = math.floor(xp / 10 + 0.5) end
  return xp
end
-- postava na max levelu (60): XP z questu propada (WoW Forever ho nemeni na goldy), ukazuj goldy a itemy
function R.maxLevel()
  local lvl = safeNum(pc(UnitLevel, 'player')) or 1
  local mx = GetMaxPlayerLevel and safeNum(pc(GetMaxPlayerLevel)) or nil
  return lvl >= ((mx and mx > 1) and mx or 60)
end
-- kratke penize do radku: jen nejvyssi dve jednotky (3g 96s, 45s 20c)
function R.coinShort(c)
  c = math.floor((tonumber(c) or 0) + 0.5)
  local g, sv, cu = math.floor(c / 10000), math.floor(c / 100) % 100, c % 100
  local function ic(n) return '|TInterface\\MoneyFrame\\UI-' .. n .. 'Icon:0:0:2:0|t' end
  local out = {}
  if g > 0 then out[#out + 1] = '|cffffffff' .. g .. '|r' .. ic('Gold') if sv > 0 then out[#out + 1] = '|cffffffff' .. sv .. '|r' .. ic('Silver') end
  elseif sv > 0 then out[#out + 1] = '|cffffffff' .. sv .. '|r' .. ic('Silver') if cu > 0 then out[#out + 1] = '|cffffffff' .. cu .. '|r' .. ic('Copper') end
  else out[#out + 1] = '|cffffffff' .. cu .. '|r' .. ic('Copper') end
  return table.concat(out, ' ')
end
local vcache = {}
local UP = '|TInterface\\AddOns\\ClaudeMaster\\Textures\\UpgradeArrow:12:12|t'
function R.value(qid, inLog)
  local c = vcache[qid]
  if c and GetTime() - c.at < 30 then return c end
  local v = { at = GetTime(), items = {} }
  if inLog and GetQuestLogRewardXP then v.xp = safeNum(pc(GetQuestLogRewardXP, qid)) end
  if inLog and GetQuestLogRewardMoney then v.money = safeNum(pc(GetQuestLogRewardMoney, qid)) end
  if not v.xp or v.xp == 0 then
    local r = DB.qrw and DB.qrw[qid]
    local info = DB.quest[qid]
    local dx = R.dbXP(qid)
    if dx then v.xp = math.floor(dx * xpFactor(info and info[2])) v.est = true end
  end
  -- odmeny (jen quest v logu - hra je zna presne): nejlepsi vylepseni podle vah gearu
  if inLog and GetQuestLogItemLink then
    local G = ns.Gear
    local function scan(kind, n)
      for i = 1, n do
        local link = safe(pc(GetQuestLogItemLink, kind, i, qid))
        if type(link) == 'string' then
          local it = { link = link, kind = kind }
          if G and G.parse and G.compare and C_TooltipInfo and C_TooltipInfo.GetHyperlink then
            local st, blocked = G.parse(pc(C_TooltipInfo.GetHyperlink, link))
            if st and not blocked then
              local pct = pc(G.compare, link, st)
              it.pct = safeNum(pct)
            end
          end
          v.items[#v.items + 1] = it
          if it.pct and it.pct > 0.03 and (not v.best or it.pct > v.best.pct) then v.best = it end
        end
      end
    end
    scan('choice', safeNum(pc(GetNumQuestLogChoices, qid, true)) or safeNum(pc(GetNumQuestLogChoices, qid)) or 0)
    scan('reward', safeNum(pc(GetNumQuestLogRewards, qid)) or 0)
  end
  -- quest mimo log: penize a itemy z ForeverDB ({penize, xp, {na vyber}, {odmena}})
  local rw = DB and DB.qrw and DB.qrw[qid]
  if type(rw) == 'table' then
    if (not v.money or v.money == 0) and tonumber(rw[1]) and tonumber(rw[1]) > 0 then v.money = tonumber(rw[1]) v.moneyEst = true end
    if not v.items[1] then
      v.dbItems = {}
      for _, k in ipairs({ 3, 4 }) do
        for _, iid in ipairs(type(rw[k]) == 'table' and rw[k] or {}) do
          if tonumber(iid) then v.dbItems[#v.dbItems + 1] = { id = tonumber(iid), kind = k == 3 and 'choice' or 'reward' } end
        end
      end
    end
  end
  local maxXP = safeNum(pc(UnitXPMax, 'player'))
  v.pctLvl = (v.xp and maxXP and maxXP > 0) and (v.xp / maxXP * 100) or nil
  vcache[qid] = v
  return v
end
-- kratky text hodnoty do radku
local function itemIcons(v, max)
  local ids = {}
  for _, it in ipairs(v.items or {}) do local id = tonumber(it.link:match('item:(%d+)')) if id then ids[#ids + 1] = id end end
  if not ids[1] then for _, it in ipairs(v.dbItems or {}) do ids[#ids + 1] = it.id end end
  local t = {}
  for i, id in ipairs(ids) do
    if i > max then t[#t + 1] = ('|cff9aa6b8+%d|r'):format(#ids - max) break end
    local ic = ns.itemIcon and ns.itemIcon(id) or 134400
    t[#t + 1] = ('|T%s:14:14:0:0:64:64:5:59:5:59|t'):format(tostring(ic))
  end
  return table.concat(t, '')
end
R.itemIcons = itemIcons
function R.valueText(v, noPct)
  local p = {}
  if R.maxLevel() then
    -- level 60: misto XP penize a ikony odmen (itemy a procenta v tooltipu)
    if v.best then p[#p + 1] = UP end
    local ic = itemIcons(v, 3)
    if ic ~= '' then p[#p + 1] = ic end
    if v.money and v.money > 0 then p[#p + 1] = (v.moneyEst and '|cff9aa6b8\226\137\136|r' or '') .. R.coinShort(v.money) end
    return table.concat(p, ' ')
  end
  if v.xp and v.xp > 0 then
    local col = (v.pctLvl and v.pctLvl >= 5) and '|cff40ff60' or ((v.pctLvl and v.pctLvl < 1) and '|cff888888' or '|cffffd200')
    p[#p + 1] = ('%s%s%d XP%s|r'):format(col, v.est and '\226\137\136' or '+', v.xp, (v.pctLvl and not noPct) and (' (%d %%)'):format(math.floor(v.pctLvl + 0.5)) or '')
  end
  if v.best then
    -- v trase (uzky radek) jen zelena sipka; item a procenta jsou v tooltipu
    if noPct then table.insert(p, 1, UP)
    else p[#p + 1] = ('%s|cff40ff60%s +%d %%|r'):format(UP, (v.best.link:match('%[(.-)%]') or '?'), math.floor(v.best.pct * 100 + 0.5)) end
  end
  return table.concat(p, ' ')
end
-- tooltip: vsechny odmeny
function R.valueTip(v)
  local t = {}
  if v.xp and not R.maxLevel() then t[#t + 1] = ('XP: %d%s'):format(v.xp, v.pctLvl and (' (%d %% levelu)'):format(math.floor(v.pctLvl + 0.5)) or '') end
  if v.money and v.money > 0 then t[#t + 1] = 'Penize: ' .. ns.coin(v.money) end
  for _, it in ipairs(v.items) do
    t[#t + 1] = ('%s %s%s'):format(it.kind == 'choice' and 'na vyber:' or 'odmena:', it.link,
      it.pct and (it.pct > 0.03 and (' |cff40ff60+%d %%|r'):format(math.floor(it.pct * 100 + 0.5))
        or (' |cff888888%d %%|r'):format(math.floor(it.pct * 100 + 0.5))) or '')
  end
  return table.concat(t, '\n')
end

------------------------------------------------------------------------------------------
-- Questy v logu -> zastavky
------------------------------------------------------------------------------------------
local function logQuests()
  local out = {}
  for i = 1, safeNum(pc(QL.GetNumQuestLogEntries)) or 0 do
    local info = pc(QL.GetInfo, i)
    local id = type(info) == 'table' and not info.isHeader and not info.isHidden and safeNum(info.questID)
    if id then
      local comp = QL.IsComplete and safeBool(pc(QL.IsComplete, id))
      out[#out + 1] = { id = id, title = safe(info.title) or (DB.quest[id] and DB.quest[id][1]) or ('#' .. id), complete = comp == true }
    end
  end
  return out
end

-- trasa: nejblizsi soused od hrace (max 10 zastavek)
------------------------------------------------------------------------------------------
-- Parta: questy partaku (RL^id:stav,...; stav 1 = splneno) -> spolecna trasa
------------------------------------------------------------------------------------------
R.peerLogs = {}   -- [jmeno] = { q = { [id] = complete }, at }
local function short(name) return (name or '?'):gsub('%-.*$', '') end
local function inParty(name)
  for i = 1, 4 do
    local u = 'party' .. i
    if UnitExists(u) and short(safe(pc(UnitName, u))) == short(name) then return u end
  end
end
local logBuf = {}
function R.recvLog(name, msg)
  local q, prog = {}, {}
  local merge = false
  -- RU^ = jen zmenene questy: doplnit do posledniho logu
  -- RQ^ = partak nema nas log: poslat cely
  if msg:sub(1, 3) == 'RQ^' then R.sendFullSoon() return end
  -- RS^qid = partak chce, abys mu quest nasdilel
  if msg:sub(1, 3) == 'RS^' then R.shareAsked(name, tonumber(msg:match('^RS%^(%d+)'))) return end
  -- prvni kontakt s partakem: poslat mu hned i nas log
  if not R.peerLogs[name] then R.sendFullSoon() end
  if msg:sub(1, 3) == 'RU^' then
    local old = R.peerLogs[name]
    if not old then
      -- zmeny bez zakladu: vyzadat si cely log
      local D = ns.Duo
      if D and D.rawSend then D.rawSend('RQ^') end
      return
    end
    q, prog, merge = {}, {}, true
    for id, v in pairs(old.q) do q[id] = v end
    for id, v in pairs(old.prog or {}) do prog[id] = v end
  end
  -- vicedilna zprava: casti sbirat, ulozit az po posledni
  local k, n, body = msg:match('^RL%^(%d+)/(%d+)%^(.*)$')
  if k then
    k, n = tonumber(k), tonumber(n)
    local b = logBuf[name]
    if k == 1 or not b or b.n ~= n then b = { n = n, q = {}, prog = {}, got = 0 } logBuf[name] = b end
    q, prog = b.q, b.prog
    b.got = b.got + 1
    msg = 'RL^' .. body
    if k < n then
      for e in body:gmatch('[^,]+') do
        local id, c, pr = e:match('^(%d+):(%d):?(.*)$')
        if id then q[tonumber(id)] = c == '1' if pr and pr ~= '' then prog[tonumber(id)] = pr end end
      end
      return
    end
    logBuf[name] = nil
    -- nektera cast se ztratila: neprepsat, jen doplnit (jinak by questy z chybejici casti zmizely)
    if b.got < n and R.peerLogs[name] then
      local old = R.peerLogs[name]
      for id, v in pairs(old.q) do if q[id] == nil then q[id] = v prog[id] = prog[id] or (old.prog or {})[id] end end
    end
  end
  for e in msg:sub(4):gmatch('[^,]+') do
    local id, c, pr = e:match('^(%d+):(%d):?(.*)$')
    if id then
      if c == '2' then q[tonumber(id)], prog[tonumber(id)] = nil, nil   -- odevzdany / zruseny
      else
        q[tonumber(id)] = c == '1'
        if pr and pr ~= '' then prog[tonumber(id)] = pr else prog[tonumber(id)] = nil end
      end
    end
  end
  local old = R.peerLogs[name]
  local changed = not old
  if old then
    for id, v in pairs(q) do if old.q[id] ~= v or (old.prog or {})[id] ~= prog[id] then changed = true break end end
    if not changed then for id in pairs(old.q) do if q[id] == nil then changed = true break end end end
  end
  -- partak dokoncil quest (zvuk + chat) / odevzdal driv nez ty
  if old and ns.db and ns.db.routeNotify ~= false then
    for id, v in pairs(q) do
      if v == true and old.q[id] == false then
        local t = (DB and DB.quest[id] and DB.quest[id][1]) or ('#' .. id)
        ns.toast(('|cff66ccff%s|r ma hotovo: |cffffd200%s|r'):format(name, t), 'Interface\\RaidFrame\\ReadyCheck-Ready')
        R.flash = R.flash or {} R.flash[id] = GetTime() + 4
        -- vlastni zvuk (odlisny od zvuku hry pri tvem questu): "ping" jako ping na minimape
        if PlaySound then pcall(PlaySound, (SOUNDKIT and SOUNDKIT.MAP_PING) or 3175, 'Master') end
      end
    end
    for id in pairs(old.q) do
      if q[id] == nil and QL.GetLogIndexForQuestID and (safeNum(pc(QL.GetLogIndexForQuestID, id)) or 0) > 0
        and not (QL.IsComplete and safeBool(pc(QL.IsComplete, id))) then
        local t = (DB and DB.quest[id] and DB.quest[id][1]) or ('#' .. id)
        ns.toast(('|cff66ccff%s|r uz |cffffd200%s|r odevzdal(a) / zrusil(a) - tobe jeste chybi.'):format(name, t), 'Interface\\GossipFrame\\IncompleteQuestIcon')
      end
    end
  end
  R.peerLogs[name] = { q = q, prog = prog, at = GetTime() }
  -- partak postoupil: prekreslit trasu hned (v boji jen bez questovych tlacitek)
  local fr = _G.ClaudeMasterRoute
  if changed and fr and fr:IsShown() and not (R.itemCombatLock and R.itemCombatLock()) and C_Timer then
    C_Timer.After(0.3, function() pcall(R.refresh) end)
  end
end
-- cile questu v mem logu: { {text, done, have, need}, ... }
local function objectives(qid)
  local out = {}
  local l = QL.GetQuestObjectives and pc(QL.GetQuestObjectives, qid)
  for _, o in ipairs(type(l) == 'table' and l or {}) do
    local t = safe(o.text)
    if type(t) == 'string' and t ~= '' then
      local name, a, b = t:match('^(.-):%s*(%d+)%s*/%s*(%d+)$')
      if not name then a, b, name = t:match('^(%d+)%s*/%s*(%d+)%s+(.+)$') end   -- Forever: "0/1 Ancient Egg"
      out[#out + 1] = { text = name or t, done = safeBool(o.finished) == true,
        have = tonumber(a) or safeNum(o.numFulfilled), need = tonumber(b) or safeNum(o.numRequired) }
    end
  end
  return out
end
R.objectives = objectives
-- prvni nesplneny cil s pocty ("5/15") - kompaktni rezim
local function progShort(qid)
  for _, o in ipairs(objectives(qid)) do
    if not o.done and o.need and o.need >= 1 then return (o.have or 0) .. '/' .. o.need end
  end
end
-- vsechny cile pro partu: "5/15+0/1" (cil bez poctu = 1/1 nebo 0/1)
local function progAll(qid)
  local p = {}
  for _, o in ipairs(objectives(qid)) do
    local need = o.need or 1
    local have = o.need and (o.have or 0) or (o.done and 1 or 0)
    if o.done then have = need end
    p[#p + 1] = have .. '/' .. need
  end
  return p[1] and table.concat(p, '+') or nil
end
local function parseProg(s)
  local out = {}
  for a, b in (s or ''):gmatch('(%d+)/(%d+)') do out[#out + 1] = { have = tonumber(a), need = tonumber(b) } end
  return out
end
local lastSent, lastFullAt = {}, -99
local sendLog
-- novy partak / partak nas nezna: cely log hned (ne az za 90 s)
local fullPend = false
-- sdileni questu: pozadat partaka (on dostane dotaz a jednim klikem nasdili)
function R.askShare(qid, who)
  local D = ns.Duo
  if not (qid and D and D.rawSend) then return end
  if R.shareable(qid) == false then ns.say('Tenhle quest se sdilet neda (DungeonJournal) - musis si ho vzit sam(a).') return end
  D.rawSend('RS^' .. qid)
  ns.say(('Pozadal(a) jsem %s o sdileni questu.'):format(who or 'partaka'))
end
function R.shareAsked(name, qid)
  if not qid then return end
  local idx = QL.GetLogIndexForQuestID and safeNum(pc(QL.GetLogIndexForQuestID, qid))
  if not idx or idx == 0 then return end
  local title = (QL.GetTitleForQuestID and safe(pc(QL.GetTitleForQuestID, qid))) or ('#' .. qid)
  if QL.IsPushableQuest and safeBool(pc(QL.IsPushableQuest, qid)) == false then
    ns.say(('%s chce quest %s, ale ten se sdilet neda.'):format(name, title)) return
  end
  if not StaticPopupDialogs then return end
  StaticPopupDialogs.CLAUDEMASTER_SHARE = StaticPopupDialogs.CLAUDEMASTER_SHARE or {
    text = '%s chce quest: %s\nNasdilet?', button1 = YES or 'Ano', button2 = NO or 'Ne', timeout = 30, whileDead = true, hideOnEscape = true,
    OnAccept = function(self)
      local id = self.data
      if QL.SetSelectedQuest then pc(QL.SetSelectedQuest, id) end
      if QuestLogPushQuest then pc(QuestLogPushQuest) end
    end,
  }
  local dlg = StaticPopup_Show and StaticPopup_Show('CLAUDEMASTER_SHARE', name, title)
  if dlg then dlg.data = qid end
end
function R.sendFullSoon()
  if fullPend then return end
  fullPend = true
  lastFullAt = -99
  local function go() fullPend = false pcall(sendLog) end
  if C_Timer then C_Timer.After(0.5 + math.random() * 0.5, go) else go() end
end
local function retrySoon()
  if C_Timer then C_Timer.After(1.5, function() pcall(sendLog) end) end
end
function sendLog()
  local D = ns.Duo
  if not (D and D.rawSend and D.ok and IsInGroup and IsInGroup()) or not QL.GetNumQuestLogEntries then return end
  -- posila se i v boji (addon zpravy boj neomezuje): partak hned vidi, kdyz neco zabijes / seberes
  local all, map = {}, {}
  for i = 1, safeNum(pc(QL.GetNumQuestLogEntries)) or 0 do
    local info = pc(QL.GetInfo, i)
    local id = type(info) == 'table' and not info.isHeader and not info.isHidden and safeNum(info.questID)
    if id then
      local comp = QL.IsComplete and safeBool(pc(QL.IsComplete, id))
      local pr = not comp and progAll(id)
      local e = id .. ':' .. (comp and '1' or '0') .. (pr and (':' .. pr) or '')
      all[#all + 1] = e map[id] = e
    end
  end
  -- co se zmenilo proti tomu, co partak zna
  -- vzaty / zmeneny quest = jeho zaznam, odevzdany / zruseny = "id:2"
  local changed = {}
  for id, e in pairs(map) do
    if lastSent[id] ~= e then changed[#changed + 1] = e end
  end
  for id in pairs(lastSent) do if map[id] == nil then changed[#changed + 1] = id .. ':2' end end
  local now = GetTime()
  local delta = 'RU^' .. table.concat(changed, ',')
  -- mala zprava jen se zmenami (spolehlivejsi nez cely log); cely log jednou za 90 s
  if now - lastFullAt < 90 then
    if not changed[1] then return end
    if #delta <= 240 then
      if D.rawSend(delta) then
        for id, e in pairs(map) do lastSent[id] = e end
      else retrySoon() end
      return
    end
  end
  -- cely log po castech "RL^k/N^..." (max. 255 znaku na zpravu)
  local chunks, cur, len = {}, {}, 0
  for _, p in ipairs(all) do
    if len + #p + 1 > 235 and cur[1] then chunks[#chunks + 1] = cur cur, len = {}, 0 end
    cur[#cur + 1] = p len = len + #p + 1
  end
  chunks[#chunks + 1] = cur
  if not D.rawSend(('RL^1/%d^%s'):format(#chunks, table.concat(chunks[1], ','))) then retrySoon() return end
  lastSent, lastFullAt = map, now
  for k = 2, #chunks do
    local msg = ('RL^%d/%d^%s'):format(k, #chunks, table.concat(chunks[k], ','))
    -- rozestup, at hra zpravy nezahodi (limit rychlosti)
    if C_Timer then C_Timer.After(0.5 * (k - 1), function() pcall(D.rawSend, msg) end) else D.rawSend(msg) end
  end
end
R.sendLog = sendLog
-- nekdo se pridal do party (nebo jsi se pridal ty): cely log hned
do
  local rf, lastN = CreateFrame('Frame'), 0
  pcall(rf.RegisterEvent, rf, 'GROUP_ROSTER_UPDATE')
  pcall(rf.RegisterEvent, rf, 'PLAYER_ENTERING_WORLD')
  rf:SetScript('OnEvent', function()
    local n = safeNum(pc(GetNumGroupMembers)) or 0
    if n > lastN and n > 1 then R.sendFullSoon() end
    lastN = n
  end)
end
-- aktivni partaci s addonem (posledni log mladsi nez 2 min a jsou v parte)
local function peers()
  local out = {}
  for name, l in pairs(R.peerLogs) do
    if GetTime() - l.at < 200 and inParty(name) then out[#out + 1] = { name = name, unit = inParty(name), q = l.q, prog = l.prog or {} } end
  end
  table.sort(out, function(a, b) return a.name < b.name end)
  return out
end
R.peers = peers
-- pozice clena party (stejny start trasy pro vsechny = stejna trasa)
local function unitPos(unit)
  if unit == 'player' then return playerPos() end
  local map = C_Map and safeNum(pc(C_Map.GetBestMapForUnit, unit))
  local p = map and pc(C_Map.GetPlayerMapPosition, map, unit)
  if not p then return nil end
  local x, y = p.x, p.y
  if p.GetXY then x, y = p:GetXY() end
  if not (safeNum(x) and safeNum(y)) or (x == 0 and y == 0) then return nil end
  local cont, v = pc(C_Map.GetWorldPosFromMapPos, map, p)
  if not cont or not v then return nil end
  return { c = cont, x = v.x, y = v.y, map = map }
end

function R.plan()
  if not DB then return nil, 'databaze neni nactena' end
  local me = playerPos()
  if not me then return nil, 'pozice neni k dispozici (instance?)' end
  local myName = short(safe(pc(UnitName, 'player')))
  -- kdo ma jaky quest: [id] = { title, obj = {jmena}, turn = {jmena}, mine = 'obj'/'turnin' }
  local Qs = {}
  local function note(id, who, complete, title)
    local e = Qs[id] or { id = id, title = title or (DB.quest[id] and DB.quest[id][1]) or ('#' .. id), obj = {}, turn = {} }
    if title then e.title = title end
    table.insert(complete and e.turn or e.obj, who)
    Qs[id] = e
  end
  for _, q in ipairs(logQuests()) do note(q.id, myName, q.complete, q.title) end
  local ps = peers()
  for _, pr in ipairs(ps) do for id, c in pairs(pr.q) do if DB.quest[id] then note(id, short(pr.name), c) end end end
  -- start: hrac s abecedne prvnim jmenem (u vsech stejny) - kdyz jeho pozici zname
  local start = me
  if #ps > 0 then
    local names = { { n = myName, u = 'player' } }
    for _, pr in ipairs(ps) do names[#names + 1] = { n = short(pr.name), u = pr.unit } end
    table.sort(names, function(a, b) return a.n < b.n end)
    start = unitPos(names[1].u) or me
  end
  local stops, ids = {}, {}
  for id in pairs(Qs) do ids[#ids + 1] = id end
  table.sort(ids)
  for _, id in ipairs(ids) do
    local e = Qs[id]
    local q = { id = id, title = e.title }
    local tag = R.questTag and R.questTag(id)
    if #e.turn > 0 then stops[#stops + 1] = { q = q, kind = 'turnin', keys = DB.qe[id] or {}, who = e.turn } end
    if #e.obj > 0 then stops[#stops + 1] = { q = q, kind = 'obj', who = e.obj, tag = tag } end
  end
  local function mineIn(s) for _, w in ipairs(s.who) do if w == myName then return true end end end
  -- vchod do dungeonu questu (zona questu je v ForeverDB dng: { nazev, ?, { mapa, x, y } })
  local function dngEntrance(qid, pos)
    local x = DB.qx[qid]
    local zd = type(x) == 'table' and DB.dng and tonumber(x[11]) and DB.dng[tonumber(x[11])]
    local e = type(zd) == 'table' and zd[3]
    if type(e) == 'table' and e[1] and e[2] then
      local w = world(e[1], e[2], e[3])
      if w then return { map = e[1], x = e[2], y = e[3], w = w }, dist(pos, w) end
    end
  end
  local function locate(s, pos)
    if s.kind == 'turnin' then
      local p, d, k = nearest(s.keys, pos)
      if not p and mineIn(s) then p = gameWaypoint(s.q.id) d = p and dist(pos, p.w) end
      if not p and mineIn(s) then p, d = gamePoi(s.q.id, pos) end
      -- odevzdani uvnitr dungeonu (oltar v Sunken Temple...): vchod
      if not p then
        for _, k2 in ipairs(s.keys or {}) do
          local ins = R.instance(k2)
          if ins and ins.p and ins.p.w then p, d, k = ins.p, dist(pos, ins.p.w), k2 break end
        end
      end
      if not p then p = R.fdjPoint(s.q.id, 'end') d = p and dist(pos, p.w) end
      if not p then p, d = dngEntrance(s.q.id, pos) end
      return p, d, k
    end
    local p, d = objective(s.q.id, pos)
    if not p then p = R.fdjPoint(s.q.id, 'obj') d = p and dist(pos, p.w) end
    if not p then p, d = dngEntrance(s.q.id, pos) end
    -- misto plneni nezname: aspon NPC na odevzdani / zadavatel (zona sedi) - poznamka v tooltipu
    if not p then
      local keys = {}
      for _, k2 in ipairs(DB.qe[s.q.id] or {}) do keys[#keys + 1] = k2 end
      for _, k2 in ipairs(DB.qg[s.q.id] or {}) do keys[#keys + 1] = k2 end
      p, d = nearest(keys, pos)
      if not p then p = R.fdjPoint(s.q.id, 'end') or R.fdjPoint(s.q.id, 'start') d = p and dist(pos, p.w) end
      if p then s.approx = true end
    end
    return p, d
  end
  local route, pos, left = {}, start, stops
  -- nejdriv vse v zone, kde hrac je; pak zbytek (nejblizsi soused)
  local myZone = zoneOf(me.map)
  -- sam (bez party): elitni / dungeonove ukoly az na konec
  local solo = not (IsInGroup and IsInGroup())
  -- rezim A (vsechny questy): vic kroku
  while #left > 0 and #route < ((ns.db and ns.db.routeAll) and 40 or 14) do
    local bi, bp, bd, bk, hi, hp, hd, hk
    local anyFree = false
    if solo then for _, s in ipairs(left) do if not s.tag then anyFree = true break end end end
    for i, s in ipairs(left) do
      if not (solo and anyFree and s.tag) then
        local p, d, k = locate(s, pos)
        if p and (not bd or d < bd - 0.01) then bi, bp, bd, bk = i, p, d, k end
        if p and myZone and zoneOf(p.map) == myZone and (not hd or d < hd - 0.01) then hi, hp, hd, hk = i, p, d, k end
      end
    end
    if hi then bi, bp, bd, bk = hi, hp, hd, hk end
    if not bi and solo and anyFree then
      -- zbyle volne ukoly nemaji polohu: vzit i oznacene
      for i, s in ipairs(left) do
        local p, d, k = locate(s, pos)
        if p and (not bd or d < bd - 0.01) then bi, bp, bd, bk = i, p, d, k end
      end
    end
    if not bi then break end
    local s = table.remove(left, bi)
    s.p, s.d, s.npc, s.mine = bp, dist(me, bp.w), bk, mineIn(s)
    -- na stejnem miste (u stejneho NPC / do 40 yd) se vyridi i dalsi questy
    s.also = {}
    for i = #left, 1, -1 do
      local o = left[i]
      local p, d, k = locate(o, bp.w)
      -- dva cile "zabit / sebrat" blizko sebe (do 150 yd): plnit naraz
      -- odevzdani blizko sebe (jeden tabor / mesto, do 120 yd) = jeden uzel
      if p and (d < 40 or (k and k == bk) or (s.kind == 'obj' and o.kind == 'obj' and d < 150)
        or (s.kind == 'turnin' and o.kind == 'turnin' and d < 120)) then
        table.remove(left, i)
        o.p, o.npc, o.mine = p, k, mineIn(o)
        table.insert(s.also, 1, o)
      end
    end
    -- navazujici quest (qx[7]) po odevzdani
    if s.kind == 'turnin' then
      local x = DB.qx[s.q.id]
      local nxt = type(x) == 'table' and x[7]
      if nxt and DB.quest[nxt] and not done(nxt) and not R.inLogSet()[nxt] then
        local op = objective(nxt, bp.w)
        s.next = { id = nxt, title = DB.quest[nxt][1], where = op and mapName(op.map) or nil, v = R.value(nxt, false),
          far = op and dist(bp.w, op.w) or nil }
      end
    end
    route[#route + 1] = s
    pos = bp.w
  end
  -- sledovany (oznaceny) quest vzdy nahoru, i kdyz je daleko
  local sup = R.activeId()
  if sup then
    local top, rest = {}, {}
    for _, st in ipairs(route) do table.insert(st.q.id == sup and top or rest, st) end
    if top[1] and route[1] ~= top[1] then
      route = top
      for _, st in ipairs(rest) do route[#route + 1] = st end
    end
  end
  -- moje questy bez zname polohy (nebo nad limit): at nezmizi, ukazou se dole
  local nopos, seenNo = {}, {}
  for _, st in ipairs(left) do
    if mineIn(st) and not seenNo[st.q.id] then seenNo[st.q.id] = true nopos[#nopos + 1] = st end
  end
  R.noPos = nopos
  R.lastRoute, R.lastMe, R.lastMyName = route, me, myName
  return route
end

-- questy k vzeti blizko trasy (giver do 250 yd od tebe nebo 150 yd od zastavky)
local myFac
local function factionOk(key)
  if not myFac then
    local f = safe(pc(UnitFactionGroup, 'player'))
    myFac = f == 'Horde' and 'H' or 'A'
  end
  local id = tonumber(key:sub(2))
  local nf = DB.nfac and key:sub(1, 1) == 'c' and DB.nfac[id]
  return not nf or nf:find(myFac, 1, true) ~= nil
end
local pickAt, pickCache = -99, nil
-- class questy (qx[2] = maska class): ikona classy, a questy jinych class nenabizet
local CLASSBIT = { WARRIOR = 1, PALADIN = 2, HUNTER = 4, ROGUE = 8, PRIEST = 16, SHAMAN = 64, MAGE = 128, WARLOCK = 256, DRUID = 1024 }
local CLASSORDER = { 'WARRIOR', 'PALADIN', 'HUNTER', 'ROGUE', 'PRIEST', 'SHAMAN', 'MAGE', 'WARLOCK', 'DRUID' }
local function hasBit(m, b) return math.floor(m / b) % 2 == 1 end
local function myClass() if R.asClass then return R.asClass end local _, c = pc(UnitClass, 'player') return safe(c) end
-- trida questu: nil = pro vsechny; jinak token classy (moje, kdyz je mezi nimi)
-- kategorie questu misto zony (qx[11] zaporne) = tridni quest (Divine Grace: -262 = Priest)
local SORTCLASS = { [-61] = 'WARLOCK', [-81] = 'WARRIOR', [-82] = 'SHAMAN', [-141] = 'PALADIN', [-161] = 'MAGE',
  [-162] = 'ROGUE', [-261] = 'HUNTER', [-262] = 'PRIEST', [-263] = 'DRUID' }
-- questy vic trid, u kterych ForeverDB masku tridy nema (overeno na webu): Brought to Heel = hunter + druid (Infernal Lasso)
R.MULTICLASS = { [81919] = { HUNTER = true, DRUID = true } }
function R.questClass(qid)
  local mc = R.MULTICLASS[qid]
  if mc then
    local me = myClass()
    if mc[me] then return me, true end
    return (next(mc)), false
  end
  local x = DB and DB.qx and DB.qx[qid]
  local m = type(x) == 'table' and safeNum(x[2])
  if not m or m <= 0 then
    local sc = type(x) == 'table' and SORTCLASS[tonumber(x[11]) or 0]
    if sc then return sc, sc == myClass() end
    return nil
  end
  local list = {}
  for _, c in ipairs(CLASSORDER) do if hasBit(m, CLASSBIT[c]) then list[#list + 1] = c end end
  if #list == 0 or #list >= 9 then return nil end
  local me = myClass()
  for _, c in ipairs(list) do if c == me then return c, true end end
  return list[1], false
end
-- rasa: ForeverDB qx[1] = maska ras (dolnich 32 bitu; 0 = vsechny). Napr. 77 = aliance, 178 = horda
-- (Cleansing Felwood u Maybess Riverbreeze je jen pro hordu - NPC je neutralni, quest ne)
local myRaceBit
function R.raceOk(qid)
  local x = DB and DB.qx and DB.qx[qid]
  local m = type(x) == 'table' and tonumber(x[1]) or nil
  if not m then return true end
  -- jina trida (R.asClass): rasu neznam, staci moje frakce (bity 33 / 34 = nove rasy Foreveru, aliance / horda)
  if R.asClass and m > 0 then
    local horde = safe(pc(UnitFactionGroup, 'player')) == 'Horde'
    for _, b in ipairs(horde and { 2, 16, 32, 128, 8589934592 } or { 1, 4, 8, 64, 4294967296 }) do if hasBit(m, b) then return true end end
    return false
  end
  local newOnly = m > 0 and m % 4294967296 == 0   -- jen pro nove rasy Foreveru
  m = m % 4294967296
  if m == 0 and not newOnly then return true end
  if not myRaceBit then
    local _, _, rid = pc(UnitRace, 'player')
    rid = safeNum(rid)
    if not rid then return true end
    myRaceBit = 2 ^ (rid - 1)
  end
  if newOnly then return myRaceBit >= 4294967296 end
  return math.floor(m / myRaceBit) % 2 == 1
end
function R.classOk(qid)
  if not R.raceOk(qid) then return false end
  local c, mine = R.questClass(qid)
  return c == nil or mine
end
function R.classIcon(qid, size)
  local c = R.questClass(qid)
  local t = c and CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[c]
  if not t then return '' end
  size = size or 14
  return ('|TInterface\\GLUES\\CHARACTERCREATE\\UI-CHARACTERCREATE-CLASSES:%d:%d:0:0:256:256:%d:%d:%d:%d|t'):format(size, size,
    math.floor(t[1] * 256 + 0.5), math.floor(t[2] * 256 + 0.5), math.floor(t[3] * 256 + 0.5), math.floor(t[4] * 256 + 0.5))
end
local function cname(c) return c and (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[c] or (c:sub(1, 1) .. c:sub(2):lower())) end

-- dalsi podminky questu z ForeverDB (qx): [4] aspon jeden z predchozich, [5] vylucuje se s, [6] odkaz (breadcrumb) na quest,
-- [14] skill profese {id, hodnota}, [19] reputace {frakce, minimum}
local SKILLNAME = { [185] = 'Cooking', [129] = 'First Aid', [356] = 'Fishing', [171] = 'Alchemy', [164] = 'Blacksmithing',
  [333] = 'Enchanting', [202] = 'Engineering', [182] = 'Herbalism', [165] = 'Leatherworking', [186] = 'Mining',
  [393] = 'Skinning', [197] = 'Tailoring', [755] = 'Jewelcrafting', [773] = 'Inscription' }
-- predchozi krok retezu: quest A ma qx[7] = B (dalsi) -> B jde vzit az po odevzdani A
-- (ForeverDB u B tuhle podminku casto neuvadi: Cleansed Water Returns to Felwood -> Dousing the Flames of Protection)
local prevIdx
local function prevOf(qid)
  if not prevIdx then
    prevIdx = {}
    for q, x in pairs(DB.qx) do
      local nx = type(x) == 'table' and tonumber(x[7])
      if nx and nx ~= q then prevIdx[nx] = prevIdx[nx] or {} table.insert(prevIdx[nx], q) end
    end
  end
  return prevIdx[qid]
end
local function moreOk(qid, inLog, depth)
  local x = DB.qx[qid]
  if type(x) ~= 'table' then return true end
  inLog = inLog or {}
  local pv = prevOf(qid)
  if pv then
    -- staci jeden odevzdany z predchozich, ktere jsou pro tebe (questy pro jinou rasu / tridu se nepocitaji)
    local mine, ok = 0, false
    for _, p in ipairs(pv) do
      if R.classOk(p) then
        mine = mine + 1
        if done(p) then ok = true break end
      end
    end
    if mine > 0 and not ok then return false end
  end
  -- (pravidlo "alternativni cesty se vylucuji" odebrano: byl to odhad, ve hre to tak byt nemusi)
  if type(x[4]) == 'table' and x[4][1] then
    -- aspon jeden z predchozich odevzdany; questy, ktere databaze nezna, se nepocitaji (kdyz zna aspon jeden)
    local any, known = false, false
    for _, p in ipairs(x[4]) do
      if DB.quest[p] then known = true if done(p) then any = true break end end
    end
    if known and not any then return false end
  end
  if type(x[5]) == 'table' then
    for _, e in ipairs(x[5]) do if done(e) or inLog[e] then return false end end
  end
  local bc = tonumber(x[6])
  if bc and (done(bc) or inLog[bc]) then return false end

  if type(x[14]) == 'table' and x[14][1] then
    local nm = SKILLNAME[x[14][1]]
    local profs = nm and ns.Gear and ns.Gear.myProfs and ns.Gear.myProfs()
    if profs then
      local sk = tonumber(profs[nm])
      if not profs[nm] or (sk and sk < (x[14][2] or 0)) then return false end
    end
  end
  if type(x[19]) == 'table' and x[19][1] then
    local get = GetFactionInfoByID
    if get then
      local _, _, _, _, _, bar = pc(get, x[19][1])
      bar = safeNum(bar)
      if bar and bar < (x[19][2] or 0) then return false end
    end
  end
  return true
end
R.moreOk = moreOk
-- quest "odevzdej item" u objektu (Corrupted Songflower apod.): bez potrebneho itemu v batohu nema smysl
local function needsMissingItem(qid)
  local x = DB.qx[qid]
  local items = type(x) == 'table' and type(x[10]) == 'table' and x[10]
  if not (items and items[1]) or (type(x[8]) == 'table' and x[8][1]) then return false end
  local g, e = DB.qg[qid], DB.qe[qid]
  if not (g and e and g[1] and g[1]:sub(1, 1) == 'o') then return false end
  local same = false
  for _, a in ipairs(g) do for _, b in ipairs(e) do if a == b then same = true end end end
  if not same then return false end
  for _, iid in ipairs(items) do
    if (safeNum(pc(GetItemCount, iid)) or 0) > 0 then return false end
  end
  return true
end
R.needsMissingItem = needsMissingItem
-- muzu tenhle quest vzit (pro sdileni v parte)? nil = nevim (ForeverDB neni nactena)
-- trida, rasa, predchozi questy, vylucujici se questy, profese a reputace
function R.canTake(qid, inLog)
  if not (DB and DB.qx and qid) then return nil end
  if done(qid) or not R.classOk(qid) then return false end
  local x = DB.qx[qid]
  local pre = type(x) == 'table' and x[3]
  if type(pre) == 'table' then for _, p in ipairs(pre) do if not done(p) then return false end end end
  local ok, r = pcall(moreOk, qid, inLog)
  if ok and r == false then return false end
  return true
end
function R.pickups(route)
  if not DB then return {} end
  if pickCache and GetTime() - pickAt < 10 then return pickCache end
  local me = R.lastMe or playerPos()
  if not me then return {} end
  local inLog = {}
  for _, q in ipairs(logQuests()) do inLog[q.id] = true end
  local lvl = safeNum(pc(UnitLevel, 'player')) or 1
  local pts = { me }
  for _, s in ipairs(route or {}) do if s.p then pts[#pts + 1] = s.p.w end end
  local out = {}
  for qid, givers in pairs(DB.qg) do
    local info = DB.quest[qid]
    -- vsechno, co neni sede (dava XP), do +3 levelu
    if info and type(info[1]) == 'string' and not inLog[qid] and (info[3] or 1) <= lvl and (info[2] or 0) <= lvl + 3 and not R.isGray(qid) then
      local x = DB.qx[qid]
      local pre = type(x) == 'table' and x[3]
      local ok = true
      if type(pre) == 'table' then for _, p in ipairs(pre) do if not done(p) then ok = false break end end end
      if ok and not done(qid) and R.classOk(qid) and not needsMissingItem(qid) and moreOk(qid, inLog) then
        for _, k in ipairs(givers) do
          if factionOk(k) then
            for _, s in ipairs(spots(k)) do
              local d0 = dist(me, s.w)
              local near = d0 < 250
              if not near then for i = 2, #pts do if dist(pts[i], s.w) < 150 then near = true break end end end
              if near then
                out[#out + 1] = { id = qid, title = info[1], lvl = info[2], npc = npcName(k), p = s, d = d0, v = R.value(qid, false) }
                break
              end
            end
          end
          if out[#out] and out[#out].id == qid then break end
        end
      end
    end
  end
  -- vyhodnost: XP za cestu (bliz a vic XP = driv)
  local atMax = R.maxLevel()
  local function score(q)
    if atMax then return (((q.v and q.v.money) or 0) + ((q.v and q.v.dbItems and q.v.dbItems[1]) and 5000 or 0)) / (q.d + 150) end
    return ((q.v and q.v.xp) or 0) / (q.d + 150)
  end
  table.sort(out, function(a, b) return score(a) > score(b) end)
  while #out > 6 do table.remove(out) end
  pickCache, pickAt = out, GetTime()
  return out
end

-- questy k vzeti v zone (pro mapu: podle toho, kam se divas); cache na mapu 30 s
local amCache = {}
function R.availableOnMap(mapID)
  if not (DB and mapID) then return {} end
  local zone = zoneOf(mapID) or mapID
  local c = amCache[zone]
  if c and GetTime() - c.at < 30 then return c.list end
  local inLog = {}
  for _, q in ipairs(logQuests()) do inLog[q.id] = true end
  local lvl = safeNum(pc(UnitLevel, 'player')) or 1
  local me = R.lastMe or playerPos()
  local out, seen = {}, {}
  for qid, givers in pairs(DB.qg) do
    local info = DB.quest[qid]
    if info and type(info[1]) == 'string' and not inLog[qid] and (info[3] or 1) <= lvl and (info[2] or 0) <= lvl + 4 and not R.isGray(qid) then
      local x = DB.qx[qid]
      local pre = type(x) == 'table' and x[3]
      local ok = not seen[info[1]]
      if ok and type(pre) == 'table' then for _, p in ipairs(pre) do if not done(p) then ok = false break end end end
      if ok and not done(qid) and R.classOk(qid) and not needsMissingItem(qid) and moreOk(qid, inLog) then
        for _, k in ipairs(givers) do
          if factionOk(k) then
            for _, sp in ipairs(spots(k)) do
              -- patri do zony: podle mapy spawnu, nebo (jen svetove souradnice -> kontinent) podle polohy v obdelniku zony
              local inZone = sp.map == zone or zoneOf(sp.map) == zone
              if not inZone and sp.w and CreateVector2D and C_Map.GetMapPosFromWorldPos then
                local _, v = pc(C_Map.GetMapPosFromWorldPos, sp.w.c, CreateVector2D(sp.w.x, sp.w.y), zone)
                local vx, vy = v and safeNum(v.x), v and safeNum(v.y)
                if vx and vy and vx >= 0 and vx <= 1 and vy >= 0 and vy <= 1 then
                  local cz = zoneOf(sp.map)
                  local ci = cz and C_Map.GetMapInfo and pc(C_Map.GetMapInfo, cz)
                  -- jen kdyz spawn neni prirazeny jine zone (kontinent / nic)
                  inZone = not (type(ci) == 'table' and safeNum(ci.mapType) == 3)
                end
              end
              if inZone then
                out[#out + 1] = { id = qid, title = info[1], lvl = info[2], npc = npcName(k), p = sp, d = me and dist(me, sp.w) or 99999, v = R.value(qid, false) }
                seen[info[1]] = true
                break
              end
            end
          end
          if seen[info[1]] then break end
        end
      end
    end
  end
  -- nejblizsi prvni, max. 150 (driv strop 60 v nahodnem poradi -> nektere questy chybely, dokud jsi nebyl blizko)
  table.sort(out, function(a, b) return (a.d or 99999) < (b.d or 99999) end)
  while #out > 150 do table.remove(out) end
  amCache[zone] = { at = GetTime(), list = out }
  return out
end

------------------------------------------------------------------------------------------
-- Sipka na mape
------------------------------------------------------------------------------------------
function R.waypoint(p, title)
  if not (p and p.map and p.x and C_Map and C_Map.SetUserWaypoint and UiMapPoint) then return end
  local pt = UiMapPoint.CreateFromCoordinates(p.map, p.x / 1000, p.y / 1000)
  pc(C_Map.SetUserWaypoint, pt)
  if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then pc(C_SuperTrack.SetSuperTrackedUserWaypoint, true) end
  ns.toast('Sipka: ' .. (title or '?'), 'Interface\\Minimap\\Tracking\\None')
  -- zapamatovat: addon ji sam smaze, az dorazis / promluvis s NPC / odevzdas quest
  R.wp = { map = p.map, x = p.x / 1000, y = p.y / 1000, w = p.w or world(p.map, p.x, p.y), title = title, qid = R.focusQid, at = GetTime() }
end
-- smazat sipku nastavenou addonem (jen kdyz je to porad ta nase)
function R.clearWaypoint(why)
  local wp = R.wp
  R.wp = nil
  if not wp or not (C_Map and C_Map.ClearUserWaypoint) then return end
  local cur = C_Map.GetUserWaypoint and pc(C_Map.GetUserWaypoint)
  if type(cur) == 'table' then
    local m = safeNum(cur.uiMapID)
    local pos = cur.position
    local cx, cy = pos and safeNum(pos.x), pos and safeNum(pos.y)
    if m ~= wp.map or not cx or math.abs(cx - wp.x) > 0.002 or math.abs(cy - wp.y) > 0.002 then return end   -- uz je to jina sipka
  elseif C_Map.HasUserWaypoint and not pc(C_Map.HasUserWaypoint) then return end
  pc(C_Map.ClearUserWaypoint)
  ns.toast(('Hotovo: %s - sipka odebrana%s'):format(wp.title or 'cil', why and (' (' .. why .. ')') or ''), 'Interface\\RaidFrame\\ReadyCheck-Ready')
end
do
  local wf, acc = CreateFrame('Frame'), 0
  for _, e in ipairs({ 'GOSSIP_SHOW', 'QUEST_GREETING', 'QUEST_DETAIL', 'QUEST_PROGRESS', 'QUEST_COMPLETE', 'MERCHANT_SHOW',
    'TAXIMAP_OPENED', 'TRAINER_SHOW', 'QUEST_TURNED_IN', 'QUEST_LOG_UPDATE', 'LOOT_OPENED' }) do pcall(wf.RegisterEvent, wf, e) end
  local function near(r)
    local wp = R.wp
    local me = wp and wp.w and playerPos()
    return me and dist(me, wp.w) < r
  end
  wf:SetScript('OnEvent', function(_, e, a1)
    local wp = R.wp
    if not wp or (ns.db and ns.db.routeWpAuto == false) then return end
    if e == 'QUEST_TURNED_IN' then
      if safeNum(a1) == wp.qid then R.clearWaypoint('quest odevzdan') end
    elseif e == 'QUEST_LOG_UPDATE' then
      -- cil questu splnen: sipka na misto plneni uz neni potreba
      if wp.qid and QL.IsComplete and safeBool(pc(QL.IsComplete, wp.qid)) == true and GetTime() - wp.at > 2 then R.clearWaypoint('cil splnen') end
    elseif near(35) then
      R.clearWaypoint('promluvil(a) jsi s NPC')
    end
  end)
  wf:SetScript('OnUpdate', function(_, el)
    acc = acc + el
    if acc < 1 then return end
    acc = 0
    local wp = R.wp
    if not wp or (ns.db and ns.db.routeWpAuto == false) or GetTime() - wp.at < 3 then return end
    if near(15) then R.clearWaypoint('jsi na miste') end
  end)
end

-- aktivovat quest jako ve hre (zluta oblast na mape, sipka, nahore v seznamu); kdyz ho hra na mape
-- nezna (casto na Foreveru) nebo neni v logu, sipka na misto z databaze. Shift = otevrit mapu.
-- aktivni quest pro trasu: sledovany hrou, jinak posledni aktivovany z trasy (u questu bez polohy ve hre
-- se misto sledovani questu nastavi sipka na misto -> hra pak zadny quest nesleduje)
function R.activeId()
  local sup = ns.Quests and ns.Quests.superId and ns.Quests.superId()
  if sup then return sup end
  local f = R.focusQid
  if f and QL.GetLogIndexForQuestID and (safeNum(pc(QL.GetLogIndexForQuestID, f)) or 0) > 0 then return f end
end
function R.focus(qid, p, title)
  local inLog = qid and QL.GetLogIndexForQuestID and (safeNum(pc(QL.GetLogIndexForQuestID, qid)) or 0) > 0
  R.focusQid = inLog and qid or nil
  if inLog then
    local w = QL.GetQuestWatchType and pc(QL.GetQuestWatchType, qid)
    if w == nil and QL.AddQuestWatch and not InCombatLockdown() then pc(QL.AddQuestWatch, qid) end
    -- zna hra polohu? (quest je na mape cile / hra ma dalsi bod cesty)
    local known = gameWaypoint(qid) ~= nil
    if not known and p and p.map and QL.GetQuestsOnMap then
      local l = pc(QL.GetQuestsOnMap, p.map)
      for _, q in ipairs(type(l) == 'table' and l or {}) do if safeNum(q.questID) == qid then known = true break end end
    end
    if known and C_SuperTrack and C_SuperTrack.SetSuperTrackedQuestID then
      if C_Map and C_Map.ClearUserWaypoint then pc(C_Map.ClearUserWaypoint) end
      pc(C_SuperTrack.SetSuperTrackedQuestID, qid)
      ns.toast('Aktivni quest: ' .. (title or ('#' .. qid)), 'Interface\\GossipFrame\\AvailableQuestIcon')
    elseif p then
      if C_SuperTrack and C_SuperTrack.SetSuperTrackedQuestID then pc(C_SuperTrack.SetSuperTrackedQuestID, qid) end
      R.waypoint(p, title)
    elseif C_SuperTrack and C_SuperTrack.SetSuperTrackedQuestID then
      pc(C_SuperTrack.SetSuperTrackedQuestID, qid)
      ns.toast('Aktivni quest: ' .. (title or ('#' .. qid)) .. ' (polohu hra ani databaze nezna)', 'Interface\\GossipFrame\\AvailableQuestIcon')
    end
    if ns.Quests and ns.Quests.update then pcall(ns.Quests.update) end
  elseif p then
    R.waypoint(p, title)
  end
  -- trasa: hned rozbalit cile aktivovaneho questu
  if C_Timer and frame and frame:IsShown() and not InCombatLockdown() then C_Timer.After(0.15, function() pcall(R.refresh) end) end
  -- Shift: otevrit mapu na zone cile
  if IsShiftKeyDown and IsShiftKeyDown() and p and p.map and not InCombatLockdown() then
    if R.showOnMap then R.showOnMap(p, title) end
  end
end

-- elitni / skupinovy / dungeonovy quest (stitek hry): 'elite' / 'dungeon' / 'raid' / nil
local tagc = {}
function R.questTag(qid)
  if not qid then return nil end
  if tagc[qid] ~= nil then return tagc[qid] or nil end
  local t
  if QL.GetQuestTagInfo then
    local ti = pc(QL.GetQuestTagInfo, qid)
    local id = type(ti) == 'table' and safeNum(ti.tagID)
    local nm = type(ti) == 'table' and safe(ti.tagName)
    if id == 81 or (type(nm) == 'string' and nm:find('Dungeon')) then t = 'dungeon'
    elseif id == 62 or (type(nm) == 'string' and nm:find('Raid')) then t = 'raid'
    elseif id == 1 or (type(nm) == 'string' and (nm:find('Elite') or nm:find('Group'))) then t = 'elite' end
    if type(ti) == 'table' then tagc[qid] = t or false end
  end
  if not t then
    local title = QL.GetTitleForQuestID and safe(pc(QL.GetTitleForQuestID, qid))
    if type(title) == 'string' then
      if title:find('%(Dungeon%)') then t = 'dungeon' elseif title:find('%(Raid%)') then t = 'raid' elseif title:find('%(Elite%)') then t = 'elite' end
    end
  end
  return t
end
local SKULL = '|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_8:13:13|t'
local TAGICON = { elite = SKULL, dungeon = SKULL, raid = SKULL .. '|cffff5555R|r' }
R.TAGICON = TAGICON

-- lety: nejblizsi letecky bod tve frakce (ForeverDB taxi: {jmeno, kontinent, x, y, z, ?, aliance, horda})
local taxiKnown = {}
local function taxiNodes()
  local out = {}
  local f = safe(pc(UnitFactionGroup, 'player'))
  for _, t in pairs(DB and DB.taxi or {}) do
    if type(t) == 'table' and t[1] and t[3] then
      -- [7] = gryf/netopyr hordy, [8] = aliance
      local ok = (f == 'Horde' and (t[7] or 0) > 0) or (f ~= 'Horde' and (t[8] or 0) > 0)
      local sw = ns.db and ns.db.taxiSwap
      if ok and not t[1]:find('zzOLD') then out[#out + 1] = { name = t[1], w = { c = t[2], x = sw and t[4] or t[3], y = sw and t[3] or t[4] } } end
    end
  end
  return out
end
function R.nearestTaxi(w)
  local best, bd
  for _, n in ipairs(taxiNodes()) do
    local d = dist(w, n.w)
    if d < 99999 and (not bd or d < bd) then best, bd = n, d end
  end
  if best then best.known = (ns.db and ns.db.taxiKnown and ns.db.taxiKnown[best.name]) or nil end
  return best, bd
end
do
  local tf = CreateFrame('Frame')
  pcall(tf.RegisterEvent, tf, 'TAXIMAP_OPENED')
  tf:SetScript('OnEvent', function()
    if not ns.db then return end
    ns.db.taxiKnown = ns.db.taxiKnown or {}
    -- kalibrace os (hrac stoji u letce): ktere poradi souradnic sedi
    if DB and DB.taxi then
      local me = playerPos()
      local function best(swap)
        local bd
        for _, t in pairs(DB.taxi) do
          if type(t) == 'table' and t[3] and me then
            local d = dist(me, { c = t[2], x = swap and t[4] or t[3], y = swap and t[3] or t[4] })
            if not bd or d < bd then bd = d end
          end
        end
        return bd or 99999
      end
      local a, b = best(false), best(true)
      if a < 80 or b < 80 then ns.db.taxiSwap = b < a or nil end
    end
    local T = C_TaxiMap
    local map = C_Map and safeNum(pc(C_Map.GetBestMapForUnit, 'player'))
    local list = T and T.GetAllTaxiNodes and map and pc(T.GetAllTaxiNodes, map)
    if type(list) == 'table' then
      for _, n in ipairs(list) do
        local st = safeNum(n.state)
        if safe(n.name) and (st == 0 or st == 1) then ns.db.taxiKnown[safe(n.name)] = true end
      end
    elseif NumTaxiNodes and TaxiNodeName and TaxiNodeGetType then
      for i = 1, safeNum(pc(NumTaxiNodes)) or 0 do
        local nm, ty = safe(pc(TaxiNodeName, i)), safe(pc(TaxiNodeGetType, i))
        if nm and (ty == 'CURRENT' or ty == 'REACHABLE') then ns.db.taxiKnown[nm] = true end
      end
    end
  end)
end

-- odkud cil questu: nejblizsi mob k zabiti / zdroj potrebneho itemu (s sanci)
local srcCache = {}
function R.objSources(qid, from)
  local c = srcCache[qid]
  local now = GetTime and GetTime() or 0
  if c and now - c.t < 15 then return c.v end
  local v = R.objSources0(qid, from)
  srcCache[qid] = { t = now, v = v }
  return v
end
function R.objSources0(qid, from)
  local x = DB and DB.qx and DB.qx[qid]
  if type(x) ~= 'table' then return {} end
  local out = {}
  for _, nid in ipairs(type(x[8]) == 'table' and x[8] or {}) do
    local p, d = nearest({ 'c' .. nid }, from)
    if p and d < 99999 then out[#out + 1] = { text = 'Zabit: ' .. npcName('c' .. nid), p = p, d = d } end
  end
  -- zdroj itemu: drop z moba (sance > 0), objekt (rostlina / truhla), obchodnik, nebo odmena jineho questu
  -- (napr. Videre Elixir = odmena questu u Gregana, ktery chce Evoroot z Un'Goro) -> mezikrok "nejdriv"
  local function itemSources(iid, depth, label)
    local it = DB.item[iid]
    local nm = it and it[1] or 'item'
    local dl = DB.drop[iid]
    local best, bd, bch, bn
    if dl then
      for j = 1, math.min(#dl - 1, 16), 2 do
        if (dl[j + 1] or 0) > 0 then
          local p, d = nearest({ 'c' .. dl[j] }, from)
          if p and d < 99999 and (not best or (dl[j + 1] / (d + 200)) > (bch / (bd + 200))) then best, bd, bch, bn = p, d, dl[j + 1], dl[j] end
        end
      end
    end
    if best then out[#out + 1] = { text = ('%s%s: %s (%.0f %%)'):format(label or '', nm, npcName('c' .. bn), bch / 100), p = best, d = bd, pre = depth > 0, item = nm } return end
    local od = DB.odrop and DB.odrop[iid]
    if od then
      local keys = {}
      for j = 1, math.min(#od - 1, 10), 2 do keys[#keys + 1] = 'o' .. od[j] end
      local p, d, k = nearest(keys, from)
      if p and d < 99999 then out[#out + 1] = { text = ('%s%s: sebrat (%s)'):format(label or '', nm, npcName(k)), p = p, d = d, pre = depth > 0, item = nm } return end
    end
    local vs = DB.vend and DB.vend[iid]
    if vs then
      local keys = {}
      for _, n in ipairs(vs) do if factionOk('c' .. n) then keys[#keys + 1] = 'c' .. n end end
      local p, d, k = nearest(keys, from)
      if p and d < 99999 then out[#out + 1] = { text = ('%s%s: koupit u %s'):format(label or '', nm, npcName(k)), p = p, d = d, pre = depth > 0, item = nm } return end
    end
    -- odmena jineho questu: kde ho vzit + co k nemu potrebujes (jedna uroven)
    local rq = DB.rew and DB.rew[iid]
    if rq and depth < 2 then
      for _, q2 in ipairs(rq) do
        if q2 ~= qid then
          -- zadavatel: NPC prednostne (u nekterych questu je mezi zadavateli i objekt)
          local gk = {}
          for _, k0 in ipairs(DB.qg[q2] or {}) do if k0:sub(1, 1) == 'c' and factionOk(k0) then gk[#gk + 1] = k0 end end
          if not gk[1] then gk = DB.qg[q2] or {} end
          local p, d, k = nearest(gk, from)
          if p and d < 99999 then
            out[#out + 1] = { text = ('%s%s: dostanes u %s'):format(label or '', nm, npcName(k)), p = p, d = d, pre = depth > 0, item = nm }
            local x2 = DB.qx[q2]
            for _, i2 in ipairs(type(x2) == 'table' and type(x2[10]) == 'table' and x2[10] or {}) do
              if (safeNum(pc(GetItemCount, i2)) or 0) == 0 then itemSources(i2, depth + 1, 'nejdriv ') end
            end
            return
          end
        end
      end
    end
  end
  for _, iid in ipairs(type(x[10]) == 'table' and x[10] or {}) do
    itemSources(iid, 0)
  end
  return out
end

-- PvP quest: battleground zona v databazi (AV / WSG / AB / kategorie Battlegrounds) nebo stitek hry "PvP"
local BG = { [2597] = true, [3277] = true, [3358] = true, [-25] = true }
local pvpc = {}
function R.isPvP(qid)
  if not qid then return false end
  if pvpc[qid] ~= nil then return pvpc[qid] end
  local x = DB and DB.qx and DB.qx[qid]
  local r = type(x) == 'table' and BG[x[11]] == true or false
  local sure = r or not QL.GetQuestTagInfo
  if not r and QL.GetQuestTagInfo then
    local t = pc(QL.GetQuestTagInfo, qid)
    if type(t) == 'table' then
      local id, nm = safeNum(t.tagID), safe(t.tagName)
      r = id == 41 or (type(nm) == 'string' and nm:find('PvP') ~= nil)
      sure = true
    end
  end
  if sure then pvpc[qid] = r end   -- hra data questu jeste nema: zkusit priste
  return r
end
local function pvpIcon()
  local f = safe(pc(UnitFactionGroup, 'player'))
  return '|TInterface\\Icons\\INV_BannerPVP_0' .. (f == 'Horde' and '2' or '1') .. ':14:14:0:0:64:64:5:59:5:59|t'
end

-- hezci tooltip kroku: nazev, co a kde, odmeny, cile (vc. partaka)
local function richTip(tt)
  local G = GameTooltip
  G:AddLine(tt.title, 1, 0.82, 0)
  if tt.pvp then G:AddLine(pvpIcon() .. ' PvP quest', 1, 0.35, 0.35) end
  if tt.qid then
    local c, mine = R.questClass(tt.qid)
    if c then G:AddLine(R.classIcon(tt.qid) .. ' Class quest: ' .. cname(c) .. (mine and '' or ' |cffff5555(ne pro tebe)|r'), 0.85, 0.75, 1) end
  end
  G:AddDoubleLine(tt.action, tt.dist or '', 1, 1, 1, 0.7, 0.7, 0.7)
  if tt.approx then G:AddLine('Misto plneni databaze nezna - ukazuji NPC questu (zona sedi)', 0.6, 0.6, 0.6, true) end
  if tt.dungeon then G:AddLine('|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_8:13:13|t ' .. (R.isRaid(tt.dungeon) and 'Raid: ' or 'Dungeon: ') .. tt.dungeon, 1, 0.6, 0.3) end
  if tt.tag then
    G:AddLine(TAGICON[tt.tag] .. (tt.tag == 'elite' and ' Elitni / skupinovy quest' or (tt.tag == 'dungeon' and ' Dungeon quest' or ' Raid quest'))
      .. ((IsInGroup and IsInGroup()) and '' or ' |cff9aa6b8- sam: zarazeno az na konec|r'), 1, 0.6, 0.3)
  end
  if tt.lvl then G:AddLine('|cff40ff60^|r Timto odevzdanim das dalsi level', 0.4, 1, 0.5) end
  if tt.nextQ then G:AddLine('|TInterface\\ChatFrame\\ChatFrameExpandArrow:12:12|t Navazuje: ' .. tt.nextQ, 0.85, 0.85, 0.85) end
  if tt.qid and R.isRepeatable(tt.qid) then G:AddLine('Opakovatelny quest', 0.3, 0.65, 1) end
  if tt.gray then G:AddLine('Sedy quest: skoro zadne XP - zvaz ho zrusit', 0.6, 0.6, 0.6) end
  if tt.time then G:AddDoubleLine('Odhad casu', '\226\137\136' .. tt.time, 0.55, 0.6, 0.7, 1, 1, 1) end
  if tt.hearth then G:AddDoubleLine('|TInterface\\Icons\\INV_Misc_Rune_01:14:14|t Hearthstone', tt.hearth, 0.55, 0.6, 0.7, 1, 1, 1) end
  if tt.share then G:AddLine('Quest ma jen ' .. tt.share .. ': Shift + pravy klik = pozadat o sdileni', 0.4, 0.8, 1) end
  if tt.fly then G:AddDoubleLine('|TInterface\\TaxiFrame\\UI-Taxi-Icon-Green:14:14|t Let', tt.fly, 0.55, 0.6, 0.7, 1, 1, 1) end
  if tt.zone then G:AddDoubleLine('Zona', tt.zone, 0.55, 0.6, 0.7, 1, 1, 1) end
  if tt.who then G:AddDoubleLine('Parta', tt.who, 0.55, 0.6, 0.7, 0.4, 0.8, 1) end
  local v = tt.v
  if v and (v.xp or (v.money and v.money > 0) or (v.items and v.items[1]) or (v.dbItems and v.dbItems[1])) then
    G:AddLine(' ')
    if v.xp and v.xp > 0 and not R.maxLevel() then
      G:AddDoubleLine('XP', ('%s%d%s'):format(v.est and '|cffffd200\226\137\136' or '|cffffd200', v.xp,
        v.pctLvl and ('  |cff888888(%d %% levelu)|r'):format(math.floor(v.pctLvl + 0.5)) or ''), 0.55, 0.6, 0.7, 1, 1, 1)
    end
    if v.money and v.money > 0 then
      G:AddDoubleLine('Penize', ns.coin(v.money), 0.55, 0.6, 0.7, 1, 1, 1)
    end
    for _, it in ipairs(v.items or {}) do
      local pct = it.pct and (it.pct > 0.03 and (' |cff40ff60+%d %%|r'):format(math.floor(it.pct * 100 + 0.5))
        or (' |cff888888%d %%|r'):format(math.floor(it.pct * 100 + 0.5))) or ''
      G:AddDoubleLine(it.kind == 'choice' and 'Na vyber' or 'Odmena', it.link .. pct, 0.55, 0.6, 0.7, 1, 1, 1)
    end
    if not (v.items and v.items[1]) then
      for _, it in ipairs(v.dbItems or {}) do
        local di = DB and DB.item and DB.item[it.id]
        local nm = (GetItemInfo and safe(pc(GetItemInfo, it.id))) or (type(di) == 'table' and di[1]) or ('#' .. it.id)
        G:AddDoubleLine(it.kind == 'choice' and 'Na vyber' or 'Odmena', ('|T%s:14|t %s'):format(tostring(ns.itemIcon and ns.itemIcon(it.id) or 134400), nm), 0.55, 0.6, 0.7, 1, 1, 1)
      end
    end
  end
  if tt.objs and tt.objs[1] then
    G:AddLine(' ')
    G:AddLine('Cile', 0.4, 0.8, 1)
    for _, o in ipairs(tt.objs) do G:AddDoubleLine(o[1], o[2] or '', 1, 1, 1, 1, 1, 1) end
  end
  if tt.src and tt.src[1] then
    G:AddLine(' ')
    G:AddLine('Kde to ziskat (nejblizsi)', 0.4, 0.8, 1)
    for _, o in ipairs(tt.src) do G:AddDoubleLine(o[1], o[2] or '', 0.9, 0.9, 0.9, 0.7, 0.7, 0.7) end
  end
end

------------------------------------------------------------------------------------------
-- Okno
------------------------------------------------------------------------------------------
local frame
local function yd(d) return d and d < 99999 and (math.floor(d + 0.5) .. ' yd') or 'jiny kontinent' end
local RH = 30
local function cfg() return ns.db end
local function W() return math.max(300, math.min(900, (cfg() and cfg().routeW) or 440)) end
local function openQuest(qid)
  if not (qid and ns.Options and ns.Options.toggle and ns.Explore) then return end
  ns.Options.toggle('explore')
  if ns.Options.exploreShow then ns.Options.exploreShow(ns.Explore.quest(qid)) end
end
local icon
local function applyLook(f)
  local T = ns.THEME
  local tr = cfg().routeAlpha
  f:SetBackdropColor(T.bg[1], T.bg[2], T.bg[3], tr and 0.3 or 0.94)
  local b = T.border
  f:SetBackdropBorderColor(b[1], b[2], b[3], tr and 0.15 or (b[4] or 1))
  if f.btns then
    f.btns.c.t:SetTextColor(cfg().routeCompact and 1 or 0.55, cfg().routeCompact and 0.82 or 0.6, cfg().routeCompact and 0 or 0.7)
    f.btns.a.t:SetTextColor(tr and 1 or 0.55, tr and 0.82 or 0.6, tr and 0 or 0.7)
    local al = cfg().routeAll
    if f.btns.all then f.btns.all.t:SetTextColor(al and 1 or 0.55, al and 0.82 or 0.6, al and 0 or 0.7) end
  end
end
local function build()
  local f = CreateFrame('Frame', 'ClaudeMasterRoute', UIParent, 'BackdropTemplate')
  f:SetBackdrop({ bgFile = 'Interface\\Buttons\\WHITE8X8', edgeFile = 'Interface\\Buttons\\WHITE8X8', edgeSize = 1 })
  local T = ns.THEME
  f:SetFrameStrata('MEDIUM') f:SetSize(W(), 200)
  f:SetMovable(true) f:EnableMouse(true) f:RegisterForDrag('LeftButton') f:SetClampedToScreen(true)
  if f.SetResizeBounds then f:SetResizeBounds(300, 80, 900, 1000) elseif f.SetMinResize then f:SetMinResize(300, 80) f:SetMaxResize(900, 1000) end
  f:SetResizable(true)
  f:SetScript('OnDragStart', function(self)
    if R.itemCombatLock and R.itemCombatLock() then return end   -- zabezpecena tlacitka: v boji okno nehybat
    self:StartMoving()
  end)
  f:HookScript('OnHide', function() if R.hideItems then R.hideItems() end end)
  f:SetScript('OnDragStop', function(self)
    self:StopMovingOrSizing()
    local p, _, rp, x, y = self:GetPoint()
    ns.db.routePoint = { p, rp, x, y }
  end)
  local pt = ns.db.routePoint
  if pt then f:SetPoint(pt[1], UIParent, pt[2], pt[3], pt[4]) else f:SetPoint('RIGHT', -260, 80) end
  f.title = f:CreateFontString(nil, 'OVERLAY', 'GameFontNormal') f.title:SetPoint('TOPLEFT', 10, -8)
  f.title:SetText('Trasa questu') f.title:SetTextColor(unpack(T.title))
  f.sum = f:CreateFontString(nil, 'OVERLAY', 'GameFontHighlightSmall') f.sum:SetPoint('TOPLEFT', 10, -24)
  f.sum:SetTextColor(0.6, 0.65, 0.73)
  local sh = CreateFrame('Frame', nil, f)
  sh:SetPoint('TOPLEFT', f.sum, 'TOPLEFT', -2, 2) sh:SetPoint('BOTTOMRIGHT', f.sum, 'BOTTOMRIGHT', 2, -2)
  sh:EnableMouse(true)
  sh:SetScript('OnEnter', function(self)
    if not R.sumTip then return end
    GameTooltip:SetOwner(self, 'ANCHOR_TOP') GameTooltip:AddLine(R.sumTip, 1, 1, 1, true) GameTooltip:Show()
  end)
  sh:SetScript('OnLeave', function() GameTooltip:Hide() end)
  -- tlacitka v hlavicce: kompaktni / pruhledny / minimalizovat / zavrit
  local function hb(txt, tipT, tipD, onClick)
    local b = CreateFrame('Button', nil, f)
    b:SetSize(18, 18)
    b.t = b:CreateFontString(nil, 'OVERLAY', 'GameFontNormal') b.t:SetPoint('CENTER') b.t:SetText(txt)
    b:SetHighlightTexture('Interface\\Buttons\\WHITE8X8', 'ADD') b:GetHighlightTexture():SetVertexColor(1, 1, 1, 0.12)
    b:SetScript('OnClick', onClick)
    b:SetScript('OnEnter', function(self)
      GameTooltip:SetOwner(self, 'ANCHOR_TOP') GameTooltip:AddLine(tipT, 1, 1, 1) GameTooltip:AddLine(tipD, 0.8, 0.8, 0.8, true) GameTooltip:Show()
    end)
    b:SetScript('OnLeave', function() GameTooltip:Hide() end)
    return b
  end
  local x = CreateFrame('Button', nil, f, 'UIPanelCloseButton') x:SetSize(20, 20) x:SetPoint('TOPRIGHT', 2, 2)
  x:SetScript('OnClick', function()
    if R.itemCombatLock and R.itemCombatLock() then ns.say('Trasu s questovymi tlacitky zavres az po boji.') return end
    cfg().routeOpen, cfg().routeMin = nil, nil f:Hide()
  end)
  f.btns = {}
  f.btns.m = hb('_', 'Minimalizovat', 'Schova okno do ikony. Najeti na ikonu ukaze trasu, klik ji zase otevre.', function() R.minimize(true) end)
  f.btns.m:SetPoint('RIGHT', x, 'LEFT', -2, 0)
  f.btns.a = hb('T', 'Pruhledny rezim', 'Skoro pruhledne pozadi, okno tolik neprekazi.', function()
    cfg().routeAlpha = not cfg().routeAlpha or nil applyLook(f) R.refresh() end)
  f.btns.a:SetPoint('RIGHT', f.btns.m, 'LEFT', -2, 0)
  f.btns.c = hb('K', 'Kompaktni rezim', 'Jeden radek na krok, bez podrobnosti (ty jsou v tooltipu).', function()
    cfg().routeCompact = not cfg().routeCompact or nil applyLook(f) R.refresh() end)
  f.btns.c:SetPoint('RIGHT', f.btns.a, 'LEFT', -2, 0)
  f.btns.all = hb('A', 'Vsechny questy', 'Ukaze vsechny questy z logu (i ty daleko a bez zname polohy), porad po zonach. Znovu klik = jen trasa.', function()
    cfg().routeAll = not cfg().routeAll or nil applyLook(f) R.refresh() end)
  f.btns.all:SetPoint('RIGHT', f.btns.c, 'LEFT', -2, 0)
  -- zmena velikosti (sirka + max. vyska), kolecko = posun
  local grip = CreateFrame('Button', nil, f)
  grip:SetSize(14, 14) grip:SetPoint('BOTTOMRIGHT', -1, 1) grip:SetFrameLevel(f:GetFrameLevel() + 10)
  grip:SetNormalTexture('Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up')
  grip:SetHighlightTexture('Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight')
  grip:SetPushedTexture('Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down')
  grip:SetScript('OnMouseDown', function() f.sizing = true f:StartSizing('BOTTOMRIGHT') end)
  grip:SetScript('OnMouseUp', function()
    f:StopMovingOrSizing() f.sizing = false
    cfg().routeW = math.floor(f:GetWidth() + 0.5) cfg().routeH = math.floor(f:GetHeight() + 0.5)
    local p, _, rp, xx, yy = f:GetPoint() cfg().routePoint = { p, rp, xx, yy }
    R.refresh()
  end)
  grip:SetScript('OnDoubleClick', function() cfg().routeW, cfg().routeH = nil, nil f:SetWidth(W()) R.refresh() end)
  grip:SetScript('OnEnter', function(self)
    GameTooltip:SetOwner(self, 'ANCHOR_TOP') GameTooltip:AddLine('Velikost okna', 1, 1, 1)
    GameTooltip:AddLine('Tahni za roh (sirka a max. vyska). Dvojklik = puvodni. Kolecko mysi = posun seznamu.', 0.8, 0.8, 0.8, true) GameTooltip:Show()
  end)
  grip:SetScript('OnLeave', function() GameTooltip:Hide() end)
  f.scroll, f.sizing = 0, false
  f:EnableMouseWheel(true)
  f:SetScript('OnMouseWheel', function(_, d) f.scroll = math.max(0, (f.scroll or 0) - d * 2) R.refresh() end)
  f.rows = {}
  for i = 1, 40 do
    local b = CreateFrame('Button', nil, f)
    b:SetSize(W() - 12, RH)
    b.bg = b:CreateTexture(nil, 'BACKGROUND') b.bg:SetAllPoints()
    b.stripe = b:CreateTexture(nil, 'ARTWORK') b.stripe:SetTexture('Interface\\Buttons\\WHITE8X8') b.stripe:SetWidth(2)
    b.stripe:SetPoint('TOPLEFT') b.stripe:SetPoint('BOTTOMLEFT')
    b.num = b:CreateFontString(nil, 'OVERLAY', 'GameFontNormal') b.num:SetPoint('LEFT', 6, 0) b.num:SetWidth(18) b.num:SetJustifyH('RIGHT')
    b.text = b:CreateFontString(nil, 'OVERLAY', 'GameFontHighlight') b.text:SetJustifyH('LEFT') b.text:SetWordWrap(false)
    b.sub = b:CreateFontString(nil, 'OVERLAY', 'GameFontHighlightSmall') b.sub:SetJustifyH('LEFT') b.sub:SetWordWrap(false)
    b.sub:SetTextColor(0.6, 0.64, 0.72)
    b.right = b:CreateFontString(nil, 'OVERLAY', 'GameFontHighlightSmall') b.right:SetJustifyH('RIGHT')
    b.right2 = b:CreateFontString(nil, 'OVERLAY', 'GameFontHighlightSmall') b.right2:SetPoint('BOTTOMRIGHT', -6, 3) b.right2:SetJustifyH('RIGHT')
    b.right2:SetTextColor(0.6, 0.64, 0.72)
    b:SetHighlightTexture('Interface\\Buttons\\WHITE8X8', 'ADD') b:GetHighlightTexture():SetVertexColor(1, 1, 1, 0.06)
    b:RegisterForClicks('LeftButtonUp', 'RightButtonUp')
    b:SetScript('OnClick', function(self, btn)
      -- hlavicka zony: sbalit / rozbalit
      if self.zoneKey then
        cfg().routeZoneOpen = cfg().routeZoneOpen or {}
        cfg().routeZoneOpen[self.zoneKey] = not self.zoneOpen
        R.refresh() return
      end
      -- navazujici quest: klik = detail; krok: klik = sipka, pravy klik = detail
      if btn == 'RightButton' and IsShiftKeyDown() and self.shareQ then R.askShare(self.shareQ, self.shareFrom) return end
      if self.qid and (btn == 'RightButton' or self.detailFirst) then openQuest(self.qid) return end
      if self.qid or self.p then R.focus(self.qid, self.p, self.label) end
    end)
    b:SetScript('OnEnter', function(self)
      if not (self.tip or self.qid or self.tt) then return end
      GameTooltip:SetOwner(self, 'ANCHOR_LEFT')
      if self.tt then richTip(self.tt)
      elseif self.tip then GameTooltip:AddLine(self.tip, 1, 1, 1, true) end
      GameTooltip:AddLine(' ')
      local H = { 0.45, 0.5, 0.58 }
      if self.detailFirst then GameTooltip:AddLine('Klik: detail questu', H[1], H[2], H[3])
      else
        if self.qid then GameTooltip:AddLine('Klik: aktivovat  -  Shift: i mapa  -  Pravy: detail', H[1], H[2], H[3])
        elseif self.p then GameTooltip:AddLine('Klik: sipka na mape', H[1], H[2], H[3]) end
      end
      GameTooltip:Show()
    end)
    b:SetScript('OnLeave', function() GameTooltip:Hide() end)
    f.rows[i] = b
  end
  applyLook(f)
  f:Hide()
  return f
end

local KIND = { turnin = { '|TInterface\\RaidFrame\\ReadyCheck-Ready:15:15|t', 0.25, 1, 0.38, 'Odevzdat' },
  obj = { '|TInterface\\GossipFrame\\IncompleteQuestIcon:15:15|t', 1, 0.82, 0, 'Splnit' } }
-- zona mapy (podzona / mesto / patro -> zona), at jde porovnat "tady" vs. jinde
-- obsah trasy (bez vykresleni): radky + souhrn
-- kratke info o questu do tooltipu (mapa): level, XP, penize, co udelat, odmeny
local QCOL = { [0] = '9d9d9d', 'ffffff', '1eff00', '0070dd', 'a335ee', 'ff8000' }
function R.questBrief(G, qid)
  local info = DB and DB.quest[qid]
  if not info then return end
  local x = type(DB.qx[qid]) == 'table' and DB.qx[qid] or {}
  G:AddDoubleLine('Level', ('%d|cff9aa6b8 (od %d)|r'):format(info[2] or 0, info[3] or 1), 0.55, 0.6, 0.7, 1, 1, 1)
  local v = R.value(qid, false)
  if v and v.xp and v.xp > 0 and not R.maxLevel() then
    local mx = safeNum(pc(UnitXPMax, 'player'))
    G:AddDoubleLine('XP', ('%s%d%s'):format(v.est and '\226\137\136' or '', v.xp, (mx and mx > 0) and (v.xp / mx < 0.005 and ' |cff888888(<1 % levelu)|r' or (' |cff888888(%d %% levelu)|r'):format(math.floor(v.xp / mx * 100 + 0.5))) or ''),
      0.55, 0.6, 0.7, 1, 0.82, 0)
  end
  local rw = DB.qrw and DB.qrw[qid]
  local money = type(rw) == 'table' and tonumber(rw[1]) or (v and v.money)
  if money and money > 0 then G:AddDoubleLine('Penize', ns.coin and ns.coin(money) or tostring(money), 0.55, 0.6, 0.7, 1, 1, 1) end
  -- co udelat: moby k zabiti, itemy k ziskani
  local todo = {}
  for i, nid in ipairs(type(x[8]) == 'table' and x[8] or {}) do
    if i > 4 then break end
    todo[#todo + 1] = 'Zabit: ' .. ((DB.npc[nid] and DB.npc[nid][1]) or ('#' .. nid))
  end
  local dungeon
  for i, iid in ipairs(type(x[10]) == 'table' and x[10] or {}) do
    if i > 4 then break end
    -- odkud: nejlepsi drop (u dungeonu nazev dungeonu)
    local src = ''
    local dl = DB.drop[iid]
    if dl then
      local bn, bc = nil, 0
      for j = 1, #dl - 1, 2 do if (dl[j + 1] or 0) > bc then bn, bc = dl[j], dl[j + 1] end end
      if bn then
        local ins = R.instance and R.instance('c' .. bn)
        if ins and not spots('c' .. bn)[1] then
          src = (' |cffff9933(%s, %s)|r'):format(npcName('c' .. bn), R.instLabel(ins.full or ins.name or '?'))
          dungeon = ins.name
        else src = (' |cff9aa6b8(%s)|r'):format(npcName('c' .. bn)) end
      end
    elseif DB.odrop and DB.odrop[iid] then src = ' |cff9aa6b8(sebrat)|r' end
    todo[#todo + 1] = 'Ziskat: ' .. ((DB.item[iid] and DB.item[iid][1]) or ('#' .. iid)) .. src
  end
  for i, nid in ipairs(type(x[8]) == 'table' and x[8] or {}) do
    local ins = R.instance and not spots('c' .. nid)[1] and R.instance('c' .. nid)
    if ins then dungeon = ins.name break end
  end
  -- zona questu je dungeon (ForeverDB dng podle oblasti)
  local zd = DB.dng and tonumber(x[11]) and DB.dng[tonumber(x[11])]
  if not dungeon and type(zd) == 'table' and zd[1] then dungeon = zd[1] end
  if dungeon then G:AddLine('|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_8:13:13|t ' .. (R.isRaid(dungeon) and 'Raid quest: ' or 'Dungeon quest: ') .. dungeon, 1, 0.6, 0.3) end
  local qe = DB.qe[qid] and DB.qe[qid][1]
  local qg = DB.qg[qid] and DB.qg[qid][1]
  if not todo[1] and qe and qe ~= qg then todo[1] = 'Dojit za: ' .. npcName(qe) end
  if todo[1] then
    G:AddLine('Ukol', 0.4, 0.8, 1)
    for _, t in ipairs(todo) do G:AddLine('  ' .. t, 0.9, 0.9, 0.9) end
  end
  -- odmeny (itemy)
  local items = {}
  if type(rw) == 'table' then
    for _, k in ipairs({ 3, 4 }) do
      if type(rw[k]) == 'table' then for _, iid in ipairs(rw[k]) do items[#items + 1] = iid end end
    end
  end
  if items[1] then
    G:AddLine('Odmeny', 0.4, 0.8, 1)
    for i, iid in ipairs(items) do
      if i > 5 then break end
      local it = DB.item[iid]
      G:AddLine(('  |cff%s%s|r'):format(QCOL[it and it[2] or 1] or 'ffffff', it and it[1] or ('#' .. iid)))
    end
  end
end
-- opakovatelny quest (ForeverDB qx[13] = specialFlags, bit 1)
function R.isRepeatable(qid)
  local x = DB and DB.qx and DB.qx[qid]
  local f = type(x) == 'table' and tonumber(x[13]) or nil
  return f ~= nil and f % 2 == 1
end
-- sedy quest (moc nizky level): skoro zadne XP
function R.isGray(qid)
  local qi = DB and DB.quest[qid]
  local ql = qi and qi[2]
  if not ql or ql <= 0 then return false end
  local L = safeNum(pc(UnitLevel, 'player')) or 1
  local range = (GetQuestGreenRange and safeNum(pc(GetQuestGreenRange)))
    or (UnitQuestTrivialLevelRange and safeNum(pc(UnitQuestTrivialLevelRange, 'player')))
    or (L <= 9 and 5 or (L <= 19 and 6 or (L <= 29 and 7 or (L <= 39 and 8 or 9))))
  return L - ql > range
end
-- odhad casu kroku (s): cesta + zbyvajici cile
local function speed()
  if IsMounted and safeBool(pc(IsMounted)) then return 11 end
  local L = safeNum(pc(UnitLevel, 'player')) or 1
  return L >= 40 and 10 or 7   -- od 40 se pocita s mountem (cast nasednuti)
end
local function stepSecs(s, from, obj)
  local t = 0
  if from and s.p and s.p.w then
    local d = dist(from, s.p.w)
    if d < 99999 then t = t + d / speed() end
  end
  if s.kind == 'turnin' then return t + 10 end
  local left = 0
  for _, o in ipairs(obj or {}) do
    if not o.done then left = left + math.max(1, (o.need or 1) - (o.have or 0)) end
  end
  if not obj or not obj[1] then left = 5 end
  return t + left * 20   -- ~20 s na kus (zabit / sebrat / drop)
end
local function mins(sec) return sec < 90 and '<2 min' or (math.floor(sec / 60 + 0.5) .. ' min') end
-- Hearthstone: misto a cooldown
local function hearthInfo()
  local bind = GetBindLocation and safe(pc(GetBindLocation))
  if type(bind) ~= 'string' then return nil end
  local st, du = nil, nil
  local f = (C_Container and C_Container.GetItemCooldown) or GetItemCooldown
  if f then st, du = pc(f, 6948) end
  st, du = safeNum(st), safeNum(du)
  local left = (st and du and du > 1.5) and math.max(0, st + du - GetTime()) or 0
  return bind, left
end

-- dungeon quest? -> nazev dungeonu (stitek hry, zona questu v ForeverDB dng, nebo cile jen v instanci)
local dngc = {}
function R.dungeonOf(qid)
  if dngc[qid] ~= nil then return dngc[qid] or nil end
  local name
  local x = DB and DB.qx[qid]
  if type(x) == 'table' then
    local zd = DB.dng and tonumber(x[11]) and DB.dng[tonumber(x[11])]
    if type(zd) == 'table' and zd[1] then name = zd[1] end
    if not name then
      local keys = {}
      for _, nid in ipairs(type(x[8]) == 'table' and x[8] or {}) do keys[#keys + 1] = nid end
      for _, iid in ipairs(type(x[10]) == 'table' and x[10] or {}) do
        local dl = DB.drop[iid]
        if dl then
          local bn, bc = nil, 0
          for j = 1, #dl - 1, 2 do if (dl[j + 1] or 0) > bc then bn, bc = dl[j], dl[j + 1] end end
          if bn then keys[#keys + 1] = bn end
        end
      end
      for _, nid in ipairs(keys) do
        if not spots('c' .. nid)[1] then
          local ins = R.instance('c' .. nid)
          if ins then name = ins.name break end
        end
      end
    end
  end
  if not name then
    local t = R.questTag and R.questTag(qid)
    if t == 'dungeon' or t == 'raid' then name = t == 'raid' and 'raid' or 'dungeon' end
  end
  dngc[qid] = name or false
  return name
end
-- stala barva zony (pruh u kroku a v hlavicce)
local ZCOL = { { 0.35, 0.8, 0.45 }, { 0.35, 0.65, 1 }, { 1, 0.65, 0.25 }, { 0.85, 0.45, 1 }, { 1, 0.85, 0.3 },
  { 0.3, 0.9, 0.9 }, { 1, 0.45, 0.45 }, { 0.7, 0.85, 0.35 } }
function R.zoneColor(z) return ZCOL[((tonumber(z) or 0) % #ZCOL) + 1] end

local function collect()
  local lines = {}
  local target = lines
  local function add(l) target[#target + 1] = l end
  local sumXP, steps = 0, 0
  local atMax = R.maxLevel()
  local sumMoney = 0
  local curXP, maxXP0 = safeNum(pc(UnitXP, 'player')), safeNum(pc(UnitXPMax, 'player'))
  local needXP = (not atMax) and curXP and maxXP0 and maxXP0 > 0 and (maxXP0 - curXP) or nil
  local lvlAt
  local totSec, prevW = 0, R.lastMe
  if not DB then
    add({ msg = '|cffff8855ForeverDB neni nactena.|r' })
  else
    local route, why = R.plan()
    if not route then add({ msg = '|cff9aa6b8' .. tostring(why) .. '|r' })
    else
      if #route == 0 then add({ msg = '|cff9aa6b8Zadne questy v logu se znamou polohou.|r' }) end
      local me = R.lastMyName
      -- partak ma quest taky: modra postavicka (jen partak, ty ne: oranzova); jmena jsou v tooltipu
      local function people(n, mine, size)
        local c = mine and '102:204:255' or '255:170:60'
        local one = ('|TInterface\\FriendsFrame\\UI-Toast-FriendOnlineIcon:%d:%d:0:0:32:32:2:30:2:30:%s|t'):format(size, size, c)
        return ' ' .. one:rep(math.min(n, 3))
      end
      local function whoTag(s)
        local n = 0
        for _, w in ipairs(s.who or {}) do if w ~= me then n = n + 1 end end
        if n == 0 then return '' end
        return people(n, s.mine, 14)
      end
      local myZone = R.lastMe and zoneOf(R.lastMe.map)
      local function here(p) return p and p.map and myZone and zoneOf(p.map) == myZone end
      -- kroky po zonach: kazda zona = sbalitelna hlavicka (pocet, XP, vzdalenost) + barevny pruh zony
      local buckets, border = {}, {}
      local supId = R.activeId()
      for i, s in ipairs(route) do
        local where = s.p and mapName(s.p.map) or '?'
        local isHere = here(s.p)
        local zk = (s.p and s.p.map and zoneOf(s.p.map)) or 0
        -- dungeonove cile: zvlastni sekce na konci (barva radku podle zony vchodu)
        local dname = (s.kind == 'obj' or not (s.npc and spots(s.npc)[1])) and R.dungeonOf(s.q.id)
        local bkey = dname and 'dng' or zk
        local b = buckets[bkey]
        if not b then
          b = { zone = bkey, name = dname and 'Dungeony' or (zk ~= 0 and mapName(zk) or where), rows = {}, n = 0, xp = 0, money = 0, d = s.d, here = isHere and not dname, dng = dname and true or nil }
          buckets[bkey] = b
          if not dname then border[#border + 1] = b end
        end
        local rowZone = zk
        if supId and s.q.id == supId then b.focus = true end
        if s.d and (not b.d or s.d < b.d) then b.d = s.d end   -- nejblizsi krok zony od tebe
        b.n = b.n + 1
        target = b.rows
        local firstRow = #b.rows + 1
        local v = s.mine and R.value(s.q.id, true) or R.value(s.q.id, false)
        if s.mine and v and v.xp then b.xp = b.xp + v.xp end
        if s.mine and s.kind == 'turnin' and v and v.money then b.money = b.money + v.money sumMoney = sumMoney + v.money end
        steps = steps + 1
        if s.mine and s.kind == 'turnin' and v.xp then sumXP = sumXP + v.xp end
        local lvlHere = needXP and not lvlAt and sumXP >= needXP
        if lvlHere then lvlAt = steps end
        local k = KIND[s.kind]
        -- cile (jen rozpracovane): moje pocty + postup partaku
        local obj = (s.kind == 'obj' and s.mine) and objectives(s.q.id) or {}
        -- postup partaku po cilech: [i] = { "Cherri 0/12", ... }
        local peerAt, peerAny = {}, false
        if s.kind == 'obj' then
          for _, pr in ipairs(R.peers()) do
            local pg = pr.prog and pr.prog[s.q.id]
            for i, c in ipairs(parseProg(pg)) do
              local col = c.have >= c.need and '|cff40ff60' or '|cff66ccff'
              peerAt[i] = peerAt[i] or {}
              table.insert(peerAt[i], ('%s%s %d/%d|r'):format(col, short(pr.name), c.have, c.need))
              peerAny = true
            end
          end
        end
        local function peerTxt(i) return peerAt[i] and ('  ' .. table.concat(peerAt[i], ', ')) or '' end
        local objTip = {}
        for i, o in ipairs(obj) do
          objTip[#objTip + 1] = (o.done and '|cff40ff60' or '|cffffffff') .. (o.need and ((o.have or 0) .. '/' .. o.need .. ' ') or '- ') .. o.text .. '|r' .. peerTxt(i)
        end
        if not obj[1] and peerAny then
          for i in ipairs(peerAt) do objTip[#objTip + 1] = (i .. '. cil:') .. peerTxt(i) end
        end
        local ps = s.mine and s.kind == 'obj' and progShort(s.q.id)
        -- v teto zone: kdo / kde + vzdalenost; jinde jen zona
        local sub
        if isHere then sub = s.kind == 'turnin' and (s.npc and npcName(s.npc) or '?') or 'misto plneni'
        else sub = where end
        local objs = {}
        for oi, o in ipairs(obj) do
          objs[#objs + 1] = { (o.done and '|cff40ff60' or '|cffffffff') .. (o.need and ((o.have or 0) .. '/' .. o.need .. ' ') or '') .. o.text .. '|r', peerTxt(oi) }
        end
        if not obj[1] and peerAny then for oi in ipairs(peerAt) do objs[#objs + 1] = { (oi .. '. cil'), peerTxt(oi) } end end
        local others = {}
        for _, w in ipairs(s.who or {}) do if w ~= me then others[#others + 1] = w end end
        local pvp = R.isPvP(s.q.id)
        local tt = { title = s.q.title, zone = where, dist = yd(s.d), v = s.mine and v or nil, objs = objs, pvp = pvp,
          who = others[1] and (s.mine and ('ty + ' .. table.concat(others, ', ')) or (table.concat(others, ', ') .. ' (ty ho nemas)')) or nil,
          action = s.kind == 'turnin' and ('|TInterface\\RaidFrame\\ReadyCheck-Ready:14:14|t |cff40ff60Odevzdat|r u ' .. (s.npc and npcName(s.npc) or '?'))
            or '|TInterface\\GossipFrame\\IncompleteQuestIcon:14:14|t |cffffd200Splnit|r - misto plneni' }
        local ci = R.classIcon(s.q.id)
        tt.qid = s.q.id
        if s.approx then tt.approx = true end
        -- odhad casu (jen moje kroky)
        if s.mine then
          local sec = stepSecs(s, prevW, obj)
          totSec = totSec + sec
          tt.time = mins(sec)
        end
        if s.p and s.p.w then prevW = s.p.w end
        -- sedy quest: skoro zadne XP
        local gray = s.mine and R.isGray(s.q.id)
        tt.gray = gray or nil
        -- daleko: Hearthstone?
        if not isHere and s.d and s.d > 3000 and s.d < 99999 then
          local bind, left = hearthInfo()
          if bind then tt.hearth = bind .. (left > 0 and (' |cff9aa6b8(za ' .. mins(left) .. ')|r') or ' |cff40ff60(pripraven)|r') end
        end
        -- quest ma jen partak: pozadat o sdileni
        local shareFrom = (not s.mine) and R.shareable(s.q.id) ~= false and others[1] or nil
        tt.share = shareFrom
        -- elitni / dungeon: lebka
        local qtag = R.questTag(s.q.id)
        tt.tag = qtag
        if qtag then ci = (ci ~= '' and (ci .. ' ') or '') .. TAGICON[qtag] end
        -- daleko v jine zone: doporucit let
        if not isHere and s.d and s.d > 2500 and s.p and s.p.w then
          local dn, dd = R.nearestTaxi(s.p.w)
          local mn = R.lastMe and R.nearestTaxi(R.lastMe)
          if dn and dd < 1500 and not (mn and mn.name == dn.name) then
            tt.fly = (mn and (mn.name .. ' -> ') or '') .. dn.name .. (dn.known and '' or ' |cffff8855(nemas objeveno)|r')
            sub = '|TInterface\\TaxiFrame\\UI-Taxi-Icon-Green:12:12|t ' .. sub
          end
        end
        -- odkud cil: nejblizsi mob / zdroj itemu
        local preRows
        if s.kind == 'obj' and s.mine then
          local src = R.objSources(s.q.id, R.lastMe)
          if src[1] then
            tt.src = {}
            for j = 1, math.min(#src, 4) do tt.src[j] = { src[j].text, yd(src[j].d) } end
            -- mezikroky (item na quest se ziska jinde): radky pod krokem, klik = sipka
            for _, e in ipairs(src) do if e.pre then preRows = preRows or {} preRows[#preRows + 1] = e end end
          end
        end
        local pv = (pvp and (pvpIcon() .. ' ') or '') .. (ci ~= '' and (ci .. ' ') or '')
        local lvl = lvlHere and ' |cff40ff60^lvl|r' or ''
        if lvlHere then tt.lvl = true end
        local gt = gray and ' |cff808080(sedy)|r' or ''
        add({ num = i, color = k, first = i == 1, tt = tt, here = isHere or false, gray = gray, shareQ = shareFrom and s.q.id, shareFrom = shareFrom,
          text = k[1] .. ' ' .. pv .. s.q.title .. gt .. whoTag(s) .. lvl, right = s.mine and R.valueText(v, true) or '',
          ctext = k[1] .. ' ' .. pv .. s.q.title .. (ps and (' |cffffffff' .. ps .. '|r') or '') .. whoTag(s) .. lvl, objTip = objTip,
          sub = sub, right2 = isHere and yd(s.d) or '', p = s.p, label = s.q.title, qid = s.q.id, short = s.q.title,
          tip = k[5] .. ': ' .. s.q.title .. '\n' .. (s.kind == 'turnin' and ('Odevzdat u %s (%s)'):format(s.npc and npcName(s.npc) or '?', where) or ('Misto plneni: ' .. where))
            .. (isHere and '' or (', ' .. yd(s.d))) .. '\n' .. R.valueTip(v) })
        -- radky cilu pod krokem (jako seznam questu ve hre); v kompaktnim rezimu jen v tooltipu
        local nobj = 0
        for i, o in ipairs(obj) do
          nobj = nobj + 1
          if nobj > 4 then break end
          add({ small = true, obj = true, here = isHere or false, qid = s.q.id, p = s.p, label = s.q.title,
            text = ('        %s%s%s|r%s'):format(o.done and '|cff40ff60' or '|cffdddddd', o.need and ((o.have or 0) .. '/' .. o.need .. ' ') or '- ', o.text, peerTxt(i)) })
        end
        for pi, e in ipairs(preRows or {}) do
          if pi > 2 then break end
          add({ small = true, here = isHere or false, p = e.p, label = e.item, detailFirst = false,
            tip = 'Nejdriv potrebujes: ' .. e.text .. '\nKlik = sipka', right = yd(e.d),
            text = ('        |TInterface\\ChatFrame\\ChatFrameExpandArrow:12:12|t |cffffd200%s|r'):format(e.text) })
        end
        -- quest ma jen partak (moje cile nezname): aspon jeho pocty
        if not obj[1] and peerAny then
          for i in ipairs(peerAt) do
            if i > 4 then break end
            add({ small = true, obj = true, here = isHere or false, qid = s.q.id, p = s.p, label = s.q.title, text = '        ' .. peerTxt(i):sub(3) })
          end
        end
        for _, o in ipairs(s.also or {}) do
          local ov = o.mine and R.value(o.q.id, true)
          if o.mine and o.kind == 'turnin' and ov and ov.xp then sumXP = sumXP + ov.xp end
          if o.mine and o.kind == 'turnin' and ov and ov.money then sumMoney = sumMoney + ov.money end
          local who = {}
          for _, w in ipairs(o.who or {}) do who[#who + 1] = (w == me) and 'ty' or w end
          -- stejne misto: ikona + quest + kdo, XP vpravo (jako krok, jen mensi)
          local oth = {}
          for _, w in ipairs(o.who or {}) do if w ~= me then oth[#oth + 1] = w end end
          local tag = oth[1] and people(#oth, o.mine, 12) or ''
          local ico = o.kind == 'turnin' and '|TInterface\\RaidFrame\\ReadyCheck-Ready:12:12|t' or '|TInterface\\GossipFrame\\IncompleteQuestIcon:12:12|t'
          local oobjs = {}
          if o.kind == 'obj' and o.mine then
            for _, ob in ipairs(objectives(o.q.id)) do
              oobjs[#oobjs + 1] = { (ob.done and '|cff40ff60' or '|cffffffff') .. (ob.need and ((ob.have or 0) .. '/' .. ob.need .. ' ') or '') .. ob.text .. '|r' }
            end
          end
          local ott = { title = o.q.title, zone = o.p and mapName(o.p.map) or nil, v = ov or nil, objs = oobjs, pvp = R.isPvP(o.q.id),
            who = oth[1] and (o.mine and ('ty + ' .. table.concat(oth, ', ')) or (table.concat(oth, ', ') .. ' (ty ho nemas)')) or nil,
            action = (o.kind == 'turnin' and ('|TInterface\\RaidFrame\\ReadyCheck-Ready:14:14|t |cff40ff60Odevzdat|r u ' .. (o.npc and npcName(o.npc) or (s.npc and npcName(s.npc)) or '?'))
              or '|TInterface\\GossipFrame\\IncompleteQuestIcon:14:14|t |cffffd200Splnit|r') .. ' |cff9aa6b8(na stejnem miste)|r' }
          ott.qid = o.q.id
          local oci = R.classIcon(o.q.id, 12)
          add({ small = true, here = isHere or false, tt = ott, text = ('        %s %s%s%s'):format(ico, oci ~= '' and (oci .. ' ') or '', o.q.title, tag), right = ov and R.valueText(ov, true) or '',
            p = o.p, label = o.q.title, qid = o.q.id,
            tip = ('Na stejnem miste %s i: %s'):format(o.kind == 'turnin' and 'odevzdat' or 'splnit', o.q.title) .. ' (' .. table.concat(who, ' + ') .. ')' })
          -- aktivovany (klikem) quest na stejnem miste: rozbalit jeho cile
          if supId and o.q.id == supId and o.kind == 'obj' and o.mine then
            for oi, ob in ipairs(objectives(o.q.id)) do
              if oi > 4 then break end
              add({ small = true, obj = true, here = isHere or false, qid = o.q.id, p = o.p, label = o.q.title,
                text = ('              %s%s%s|r'):format(ob.done and '|cff40ff60' or '|cffdddddd', ob.need and ((ob.have or 0) .. '/' .. ob.need .. ' ') or '- ', ob.text) })
            end
          end
        end
        -- navazujici quest: radek jen u sledovaneho questu, jinak jen v tooltipu kroku
        if s.next and not (supId and s.q.id == supId) then
          local nvt = s.next.v and R.valueText(s.next.v, true) or ''
          tt.nextQ = s.next.title .. (nvt ~= '' and (' (' .. nvt .. ')') or '')
        end
        if s.next and supId and s.q.id == supId then
          local far = s.next.far and s.next.far > 400
          local nq = DB.quest[s.next.id]
          local gv = DB.qg[s.next.id] and DB.qg[s.next.id][1]
          add({ small = true, here = isHere or false, qid = s.next.id, detailFirst = true, right = R.valueText(s.next.v, true),
            tt = { qid = s.next.id, title = (nq and nq[2] and ('[%d] '):format(nq[2]) or '') .. s.next.title, zone = s.next.where, v = s.next.v, pvp = R.isPvP(s.next.id),
              dist = s.next.far and (math.floor(s.next.far + 0.5) .. ' yd od kroku') or nil,
              action = '|TInterface\\ChatFrame\\ChatFrameExpandArrow:14:14|t |cffd8d8d8Navazuje|r - vezmes u ' .. (gv and npcName(gv) or '?') },
            tip = 'Navazujici quest: ' .. s.next.title .. (s.next.where and ('\n' .. s.next.where .. (far and ' (daleko)' or ' (blizko)')) or ''),
            text = ('        |TInterface\\ChatFrame\\ChatFrameExpandArrow:12:12|t |cff9aa6b8dal:|r |cffd8d8d8%s|r'):format(s.next.title) })
        end
        -- radky kroku: barva podle zony (i v sekci Dungeony); u dungeonu nazev do tooltipu
        for ri = firstRow, #b.rows do b.rows[ri].zc = rowZone end
        if dname and b.rows[firstRow] and b.rows[firstRow].tt then b.rows[firstRow].tt.dungeon = dname end
      end
      -- poradi zon: sledovany quest, tvoje zona, pak podle vzdalenosti nejblizsiho kroku od tebe; dungeony na konci
      table.sort(border, function(a, b2)
        if (a.focus or false) ~= (b2.focus or false) then return a.focus == true end
        if (a.here or false) ~= (b2.here or false) then return a.here == true end
        return (a.d or 99999) < (b2.d or 99999)
      end)
      if buckets.dng then border[#border + 1] = buckets.dng end
      -- poskladat zony: aktualni zona a zona sledovaneho questu rozbalene, ostatni sbalene (klik prepne)
      target = lines
      local open = cfg().routeZoneOpen or {}
      for _, b in ipairs(border) do
        local isOpen = open[b.zone]
        if isOpen == nil then isOpen = b.here or b.focus or b.dng or false end
        local c = b.dng and { 1, 0.45, 0.3 } or R.zoneColor(b.zone)
        local bar = ('|TInterface\\Buttons\\WHITE8X8:12:4:0:0:8:8:0:8:0:8:%d:%d:%d|t '):format(math.floor(c[1] * 255), math.floor(c[2] * 255), math.floor(c[3] * 255))
        add({ head = ('%s%s %s|r  |cff9aa6b8%d %s%s%s|r'):format(bar, isOpen and '|cff66ccff' or '|cff8fb8d8', b.name, b.n,
            b.n == 1 and 'krok' or (b.n < 5 and 'kroky' or 'kroku'), atMax and (b.money > 0 and ('  ' .. R.coinShort(b.money)) or '') or (b.xp > 0 and ('  +' .. b.xp .. ' XP') or ''),
            b.here and '' or (b.d and b.d < 99999 and ('  ' .. yd(b.d)) or '')) .. (isOpen and '' or '  |cff9aa6b8[+]|r'),
          zoneKey = b.zone, zoneOpen = isOpen, tip = isOpen and 'Klik = sbalit zonu' or 'Klik = rozbalit zonu' })
        if isOpen then
          for _, l in ipairs(b.rows) do
            local rc = l.zc and R.zoneColor(l.zc) or c
            if l.color and not l.small then l.color = { '', rc[1], rc[2], rc[3] } end
            add(l)
          end
        end
      end
      local pick = {}
      -- stejny nazev vic questu (Corrupted Songflower apod.): jen nejblizsi
      local seenT = {}
      for _, q in ipairs(R.pickups(route)) do
        local t = q.title or ('#' .. tostring(q.id))
        if not seenT[t] then seenT[t] = q pick[#pick + 1] = q
        elseif (q.d or 99999) < (seenT[t].d or 99999) then
          for i2, p2 in ipairs(pick) do if p2 == seenT[t] then pick[i2] = q end end
          seenT[t] = q
        end
      end
      R.lastPick = pick
      -- rezim A: i questy bez zname polohy (jinak schovane)
      if cfg().routeAll and R.noPos and R.noPos[1] then
        -- sbalitelne jako zony (klic 'nopos'; ve vychozim stavu sbalene)
        local zo = cfg().routeZoneOpen or {}
        local npOpen = zo.nopos == true
        add({ head = ('|cff9aa6b8Bez polohy (%d)|r%s'):format(#R.noPos, npOpen and '' or '  |cff9aa6b8[+]|r'),
          zoneKey = 'nopos', zoneOpen = npOpen, tip = npOpen and 'Klik = sbalit' or 'Klik = rozbalit' })
        for _, st in ipairs(npOpen and R.noPos or {}) do
          local k2 = KIND[st.kind]
          local v2 = R.value(st.q.id, true)
          add({ text = k2[1] .. ' |cffb0b0b0' .. st.q.title .. '|r', ctext = k2[1] .. ' |cffb0b0b0' .. st.q.title .. '|r', right = R.valueText(v2, true),
            qid = st.q.id, label = st.q.title, here = false, color = { '', 0.5, 0.5, 0.5 },
            tt = { qid = st.q.id, title = st.q.title, v = v2, action = (st.kind == 'turnin' and 'Odevzdat' or 'Splnit') .. ' - poloha neni v databazi ani ve hre' } })
        end
      end
      if R.mapPinsRefresh then pcall(R.mapPinsRefresh) end
      if #pick > 0 then
        add({ head = 'Po ceste muzes vzit' })
        -- nejdriv questy v teto zone (zvyraznene), pak ostatni (tlumene, jen zona)
        local near, far = {}, {}
        for _, q in ipairs(pick) do table.insert(here(q.p) and near or far, q) end
        local ICO = '|TInterface\\GossipFrame\\AvailableQuestIcon:15:15|t '
        -- opakovatelny quest: modry vykricnik
        local BLUE = '|TInterface\\GossipFrame\\DailyQuestIcon:15:15|t '
        local BLUE12 = '|TInterface\\GossipFrame\\DailyQuestIcon:13:13|t '
        for _, q in ipairs(near) do
          local pvp = R.isPvP(q.id)
          local ci = R.classIcon(q.id)
          add({ here = true, tt = { qid = q.id, title = ('[%d] %s'):format(q.lvl or 0, q.title), zone = mapName(q.p.map), dist = yd(q.d), v = q.v, pvp = pvp,
              action = '|TInterface\\GossipFrame\\AvailableQuestIcon:14:14|t |cffffd200Vzit|r u ' .. q.npc },
            text = (R.isRepeatable(q.id) and BLUE or ICO) .. (pvp and (pvpIcon() .. ' ') or '') .. (ci ~= '' and (ci .. ' ') or '') .. ('|cff9aa6b8[%d]|r |cffffffff%s|r'):format(q.lvl or 0, q.title), right = R.valueText(q.v, true), sub = q.npc,
            right2 = yd(q.d), p = q.p, label = q.title, qid = q.id, color = { '', 0.3, 1, 0.45 }, first = q.d and q.d < 400, bright = true,
            tip = ('Quest dava %s (%s), %s\n%s'):format(q.npc, mapName(q.p.map), yd(q.d), R.valueTip(q.v)) })
        end
        for _, q in ipairs(far) do
          local pvp = R.isPvP(q.id)
          local ci = R.classIcon(q.id)
          add({ tt = { qid = q.id, title = ('[%d] %s'):format(q.lvl or 0, q.title), zone = mapName(q.p.map), dist = yd(q.d), v = q.v, pvp = pvp,
              action = '|TInterface\\GossipFrame\\AvailableQuestIcon:14:14|t |cffffd200Vzit|r u ' .. q.npc },
            text = (R.isRepeatable(q.id) and BLUE12 or '') .. (pvp and (pvpIcon() .. ' ') or '') .. (ci ~= '' and (ci .. ' ') or '') .. ('|cff777777[%d] %s|r'):format(q.lvl or 0, q.title), right = R.valueText(q.v, true), sub = mapName(q.p.map),
            right2 = '', p = q.p, label = q.title, qid = q.id, color = { '', 0.4, 0.5, 0.6 },
            tip = ('Quest dava %s (%s), %s\n%s'):format(q.npc, mapName(q.p.map), yd(q.d), R.valueTip(q.v)) })
        end
      end
    end
  end
  local maxXP = maxXP0
  local sum = steps > 0 and ('%d krok%s  -  odevzdanim ziskas |cffffd200+%d XP|r'):format(steps, steps == 1 and '' or (steps < 5 and 'y' or 'u'), sumXP) or ''
  if atMax and steps > 0 then
    sum = ('%d krok%s  -  odevzdanim ziskas %s'):format(steps, steps == 1 and '' or (steps < 5 and 'y' or 'u'), R.coinShort(sumMoney))
  end
  -- do dalsiho levelu: kolik chybi a kterym krokem ho das
  local lvlLine
  if needXP and steps > 0 then
    if lvlAt then lvlLine = ('Do levelu chybi %d XP - das ho %d. krokem (|cff40ff60^lvl|r).'):format(needXP, lvlAt)
    else lvlLine = ('Do levelu chybi %d XP - odevzdanim das %d, zbyde %d XP.'):format(needXP, sumXP, needXP - sumXP) end
    sum = sum .. (lvlAt and '  |cff40ff60(lvl)|r' or '')
  end
  -- cas trasy a XP za hodinu
  local timeLine
  if totSec > 0 then
    sum = sum .. '  |cff9aa6b8\226\137\136' .. mins(totSec) .. '|r'
    timeLine = atMax and ('Odhad: %s (cesta + zbyvajici cile), \226\137\136%s za hodinu.'):format(mins(totSec), ns.coin(sumMoney / totSec * 3600))
      or ('Odhad: %s (cesta + zbyvajici cile), \226\137\136%d XP za hodinu.'):format(mins(totSec), math.floor(sumXP / totSec * 3600 + 0.5))
  end
  -- partaci daleko od tebe
  local far = {}
  local me = playerPos()
  for _, pr in ipairs(R.peers()) do
    local up = pr.unit and unitPos(pr.unit)
    local d = me and up and dist(me, up)
    if d and d > 250 then far[#far + 1] = ('%s %s'):format(pr.name, d < 99999 and (math.floor(d / 10 + 0.5) * 10 .. ' yd') or 'jinde') end
  end
  if far[1] then sum = sum .. '  |cffff9933' .. table.concat(far, ', ') .. '|r' end
  if timeLine then lvlLine = (lvlLine and (lvlLine .. '\n') or '') .. timeLine end
  if far[1] then lvlLine = (lvlLine and (lvlLine .. '\n') or '') .. 'Daleko od tebe: ' .. table.concat(far, ', ') .. ' (pockej, at plnite spolu).' end
  if atMax then
    R.sumTip = steps > 0 and (('Odevzdanim vsech kroku ziskas %s (na levelu 60 XP propada).'):format(ns.coin(sumMoney)) .. (lvlLine and ('\n' .. lvlLine) or '')) or nil
    return lines, sum, steps
  end
  R.sumTip = (steps > 0 and maxXP and maxXP > 0) and (('Odevzdanim vsech kroku ziskas %d XP = %d %% levelu.'):format(sumXP, math.floor(sumXP / maxXP * 100 + 0.5)) .. (lvlLine and ('\n' .. lvlLine) or '')) or nil
  return lines, sum, steps
end

-- tlacitka questovych itemu (jako v quest trackeru hry): zabezpecena tlacitka, v boji se s nimi nesmi hybat,
-- proto se rozlozeni trasy meni jen mimo boj; tlacitka jsou na UIParent, ukotvena k radkum
local itemBtns, itemShown = {}, false
local function questItem(qid)
  local idx = QL.GetLogIndexForQuestID and safeNum(pc(QL.GetLogIndexForQuestID, qid))
  if not idx or idx == 0 or not GetQuestLogSpecialItemInfo then return nil end
  local link, icon, charges, showDone = pc(GetQuestLogSpecialItemInfo, idx)
  link = safe(link)
  if type(link) ~= 'string' then return nil end
  local comp = QL.IsComplete and safeBool(pc(QL.IsComplete, qid))
  if comp and not safeBool(showDone) then return nil end
  return { link = link, icon = safe(icon), charges = safeNum(charges), idx = idx, id = tonumber(link:match('item:(%d+)')) }
end
local function itemBtn(i)
  if itemBtns[i] then return itemBtns[i] end
  local b = CreateFrame('Button', 'ClaudeMasterRouteItem' .. i, UIParent, 'SecureActionButtonTemplate, BackdropTemplate')
  b:SetSize(18, 18) b:SetFrameStrata('MEDIUM')
  b:SetBackdrop({ edgeFile = 'Interface\\Buttons\\WHITE8X8', edgeSize = 1 })
  b:SetBackdropBorderColor(0, 0, 0, 0.9)
  b.icon = b:CreateTexture(nil, 'ARTWORK') b.icon:SetPoint('TOPLEFT', 1, -1) b.icon:SetPoint('BOTTOMRIGHT', -1, 1)
  b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  b.count = b:CreateFontString(nil, 'OVERLAY', 'NumberFontNormalSmall') b.count:SetPoint('BOTTOMRIGHT', 1, -1)
  b.cd = CreateFrame('Cooldown', nil, b, 'CooldownFrameTemplate') b.cd:SetAllPoints(b.icon)
  b:SetHighlightTexture('Interface\\Buttons\\ButtonHilight-Square', 'ADD')
  b:RegisterForClicks('AnyUp', 'AnyDown')
  b:SetAttribute('type', 'item')
  b:SetScript('OnEnter', function(self)
    if not self.link then return end
    GameTooltip:SetOwner(self, 'ANCHOR_LEFT')
    pcall(GameTooltip.SetHyperlink, GameTooltip, self.link)
    GameTooltip:AddLine('Klik = pouzit (questovy item)', 0.55, 0.85, 1)
    GameTooltip:Show()
  end)
  b:SetScript('OnLeave', function() GameTooltip:Hide() end)
  b:Hide()
  itemBtns[i] = b
  return b
end
local function hideItems()
  if InCombatLockdown() then return false end
  for _, b in ipairs(itemBtns) do b:Hide() b:ClearAllPoints() end
  itemShown = false
  return true
end
local function itemCooldowns()
  for _, b in ipairs(itemBtns) do
    if b:IsShown() and b.idx and GetQuestLogSpecialItemCooldown then
      local st, du, en = pc(GetQuestLogSpecialItemCooldown, b.idx)
      st, du = safeNum(st), safeNum(du)
      if st and du and du > 1.5 then pcall(b.cd.SetCooldown, b.cd, st, du) else pcall(b.cd.Clear, b.cd) end
    end
  end
end
R.itemCooldowns = itemCooldowns
R.itemCombatLock = function() return itemShown and InCombatLockdown() end
R.hideItems = hideItems
do
  local ef = CreateFrame('Frame')
  pcall(ef.RegisterEvent, ef, 'PLAYER_REGEN_ENABLED')
  pcall(ef.RegisterEvent, ef, 'BAG_UPDATE_COOLDOWN')
  ef:SetScript('OnEvent', function(_, e)
    if e == 'BAG_UPDATE_COOLDOWN' then itemCooldowns() return end
    -- po boji: okno mezitim zavrene -> tlacitka pryc; jinak prekreslit
    if not (frame and frame:IsShown()) then hideItems() elseif C_Timer then C_Timer.After(0.2, function() pcall(R.refresh) end) end
  end)
end
-- cooldowny tlacitek (i v boji - to je jen vzhled)


function R.refresh()
  if not frame or not frame:IsShown() or frame.sizing then return end
  -- v boji s questovymi tlacitky se nesmi menit rozlozeni (zabezpecena tlacitka)
  if itemShown and InCombatLockdown() then return end
  -- chyba pri vypoctu: ukazat ji v okne (jinak by okno zustalo prazdne)
  local okC, lines, sum = pcall(collect)
  if not okC then
    local err = tostring(lines):gsub('^.-ClaudeMaster\\', '')
    if R.lastErr ~= err then R.lastErr = err ns.say('|cffff5555Chyba trasy:|r ' .. err) end
    lines, sum = { { msg = '|cffff5555Chyba trasy|r - cela hlaska je v chatu, posli mi ji prosim.' }, { msg = '|cff9aa6b8' .. err:sub(1, 60) .. '|r' } }, ''
  end
  local compact, tr = cfg().routeCompact, cfg().routeAlpha
  local w = W()
  local np = #R.peers()
  frame:SetWidth(w)
  local ttl = cfg().routeAll and 'Vsechny questy' or 'Trasa questu'
  frame.title:SetText((np > 0 and (ttl .. ' |cff66ccff- parta (%d)|r'):format(np + 1) or ttl)
    .. (((frame.scroll or 0) > 0) and ('  |cffffd200^%d nahore|r'):format(frame.scroll) or ''))
  frame.sum:SetText(sum) frame.sum:SetShown(not compact)
  local maxH = cfg().routeH
  local rh = compact and 17 or RH
  local y, odd = compact and -26 or -42, false
  local start = math.min(frame.scroll or 0, math.max(0, #lines - 1))
  frame.scroll = start
  local sup = R.activeId()
  if compact then
    -- kompaktne: cile (pocty) jen u aktualne sledovaneho questu, ostatni sbalene
    local f = {}
    for _, l in ipairs(lines) do if not l.obj or (sup and l.qid == sup) then f[#f + 1] = l end end
    lines = f
  end
  local shown = 0
  -- questova tlacitka: nejdriv vsechna schovat, pak priradit radkum
  local nItem = 0
  hideItems()
  for i, r in ipairs(frame.rows) do
    local l = lines[i + start]
    local h = l and ((l.small or l.msg) and (compact and 15 or 16) or (l.head and (compact and 18 or 22) or rh))
    if not l or (maxH and -y + h + 8 + (l.num and 4 or 0) > maxH) then r:Hide()
    else
      shown = shown + 1
      r:SetWidth(w - 12)
      -- mezera mezi kroky (misto cisel)
      if l.num and shown > 1 then y = y - (compact and 2 or 4) end
      r:SetHeight(h) r:ClearAllPoints() r:SetPoint('TOPLEFT', 6, y) y = y - h
      r.p, r.label, r.tip, r.qid, r.detailFirst, r.tt = l.p, l.label, l.tip, l.qid, l.detailFirst, l.tt
      r.shareQ, r.shareFrom = l.shareQ, l.shareFrom
      r.zoneKey, r.zoneOpen = l.zoneKey, l.zoneOpen
      if compact and l.sub then r.tip = (l.sub .. (l.right2 and l.right2 ~= '' and (', ' .. l.right2) or '')) .. (l.tip and ('\n' .. l.tip) or '') end
      if l.objTip and l.objTip[1] then r.tip = (r.tip and (r.tip .. '\n') or '') .. '|cffffd200Cile:|r\n' .. table.concat(l.objTip, '\n') end
      r.num:SetText('')
      r.right:SetText(l.right or '') r.right2:SetText((not compact) and l.right2 or '')
      r.right:ClearAllPoints()
      if compact then r.right:SetPoint('RIGHT', -6, 0) else r.right:SetPoint('TOPRIGHT', -6, -3) end
      r.text:ClearAllPoints() r.sub:SetText((not compact) and l.sub or '')
      r.stripe:SetShown(l.color ~= nil and not l.head)
      -- odsazeni: hlavicka zony vlevo, kroky pod ni posunute doprava (pruh i pozadi)
      local IND = l.head and 0 or 12
      r.stripe:ClearAllPoints() r.stripe:SetPoint('TOPLEFT', IND, 0) r.stripe:SetPoint('BOTTOMLEFT', IND, 0)
      r.bg:ClearAllPoints() r.bg:SetPoint('TOPLEFT', IND, 0) r.bg:SetPoint('BOTTOMRIGHT')
      local focus = sup and l.qid == sup and not l.small and not l.head
      local herePlus = l.here and not focus and not l.small and not l.head
      r.stripe:SetWidth(focus and 4 or 2)
      local fc = (l.color and l.color[2]) and l.color or { '', 1, 0.82, 0 }
      if focus then r.stripe:Show() r.stripe:SetVertexColor(fc[2], fc[3], fc[4], 1)
      elseif l.color then r.stripe:SetVertexColor(l.color[2], l.color[3], l.color[4], (l.first or herePlus) and 1 or (l.here == false and 0.25 or 0.45)) end
      if herePlus then r.stripe:SetWidth(3) end
      local a = tr and 0.5 or 1
      r.text:SetAlpha(1) r.sub:SetAlpha(1) r.right:SetAlpha(1) r.num:SetAlpha(1)
      if l.head then
        r.bg:SetColorTexture(0, 0, 0, 0)
        r.text:SetPoint('BOTTOMLEFT', 0, 3) r.text:SetText('|cff66ccff' .. l.head .. '|r')
        odd = false
      elseif l.small or l.msg then
        r.bg:SetColorTexture(0, 0, 0, 0)
        r.right:ClearAllPoints() r.right:SetPoint('RIGHT', -6, 0)
        local rw = (l.right and l.right ~= '') and (r.right:GetStringWidth() or 0) + 8 or 0
        r.text:SetPoint('LEFT', 4 + IND, 0) r.text:SetText(l.text or l.msg) r.text:SetWidth(w - 24 - IND - rw)
        local dim = l.here == false and 0.55 or 1   -- pod krokem z jine zony: taky tlumene
        r.text:SetAlpha(dim) r.right:SetAlpha(dim)
      else
        odd = not odd
        if focus then r.bg:SetColorTexture(fc[2], fc[3], fc[4], 0.16 * a)
        elseif l.here then r.bg:SetColorTexture(0.45, 0.75, 1, (l.first and 0.17 or (odd and 0.13 or 0.105)) * a)   -- v teto zone: modre
        else r.bg:SetColorTexture(1, 1, 1, (l.first and 0.08 or (odd and 0.035 or 0.012)) * a) end
        -- jinde nez v teto zone: o trochu tlumenejsi
        local dim = (l.here == false and not focus) and 0.55 or 1
        if l.gray and not focus then dim = math.min(dim, 0.5) end
        -- partak prave dokoncil: kratce zelene
        if l.qid and R.flash and R.flash[l.qid] and GetTime() < R.flash[l.qid] then r.bg:SetColorTexture(0.25, 1, 0.4, 0.25 * a) end
        r.text:SetAlpha(dim) r.sub:SetAlpha(dim) r.right:SetAlpha(dim) r.num:SetAlpha(dim)
        local rw = math.max(r.right:GetStringWidth() or 0, compact and 0 or (r.right2:GetStringWidth() or 0))
        local left = 10 + IND
        if compact then r.text:SetPoint('LEFT', left, 0) else r.text:SetPoint('TOPLEFT', left, -3) end
        r.text:SetText(compact and l.ctext or l.text) r.text:SetWidth(w - 24 - left - rw - 8)
        r.sub:ClearAllPoints() r.sub:SetPoint('BOTTOMLEFT', left, 3) r.sub:SetWidth(w - 24 - left - rw - 8)
      end
      -- questovy item: male tlacitko vlevo od XP
      local qi = l.qid and not l.head and not l.obj and not l.detailFirst and l.tt and questItem(l.qid)
      if qi and not InCombatLockdown() then
        nItem = nItem + 1
        local b = itemBtn(nItem)
        local sz = l.small and 14 or (compact and 15 or 19)
        local rw = math.max(r.right:GetStringWidth() or 0, (compact or l.small) and 0 or (r.right2:GetStringWidth() or 0))
        b:SetSize(sz, sz) b:SetFrameLevel(frame:GetFrameLevel() + 30)
        b:ClearAllPoints() b:SetPoint('RIGHT', r, 'RIGHT', -(rw + 12), 0)
        b.link, b.idx = qi.link, qi.idx
        b:SetAttribute('item', qi.id and ('item:' .. qi.id) or qi.link)
        b.icon:SetTexture(qi.icon or 'Interface\\Icons\\INV_Misc_QuestionMark')
        b.count:SetText(qi.charges and qi.charges > 1 and qi.charges or '')
        b:SetAlpha(r.text:GetAlpha() < 1 and 0.7 or 1)
        b:Show()
        r.text:SetWidth(math.max(40, (r.text:GetWidth() or 100) - sz - 4))
      end
      r:Show()
    end
  end
  itemShown = nItem > 0
  itemCooldowns()
  local more = #lines - start - shown
  frame.sum:SetText(sum .. ((start > 0 or more > 0) and ('  |cff888888(%s%s)|r'):format(start > 0 and ('^' .. start .. ' ') or '', more > 0 and ('v' .. more) or '') or ''))
  frame:SetHeight(maxH or (-y + 8))
end

-- minimalizace do ikony (najeti = prehled trasy, klik = otevrit, pravy klik = zavrit)
local function buildIcon()
  local b = CreateFrame('Button', 'ClaudeMasterRouteIcon', UIParent, 'BackdropTemplate')
  b:SetSize(34, 34) b:SetFrameStrata('MEDIUM') b:SetClampedToScreen(true)
  b:SetBackdrop({ bgFile = 'Interface\\Buttons\\WHITE8X8', edgeFile = 'Interface\\Buttons\\WHITE8X8', edgeSize = 1 })
  b:SetBackdropColor(0, 0, 0, 0.6) b:SetBackdropBorderColor(unpack(ns.THEME.border))
  b.tex = b:CreateTexture(nil, 'ARTWORK') b.tex:SetPoint('TOPLEFT', 3, -3) b.tex:SetPoint('BOTTOMRIGHT', -3, 3)
  b.tex:SetTexture('Interface\\Icons\\INV_Misc_Map_01') b.tex:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  b.n = b:CreateFontString(nil, 'OVERLAY', 'NumberFontNormal') b.n:SetPoint('BOTTOMRIGHT', -2, 2)
  b.at = 0
  b:SetMovable(true) b:RegisterForDrag('LeftButton')
  b:SetScript('OnDragStart', b.StartMoving)
  b:SetScript('OnDragStop', function(self)
    self:StopMovingOrSizing()
    local p, _, rp, x, y = self:GetPoint()
    cfg().routeIconPoint = { p, rp, x, y }
  end)
  local pt = cfg().routeIconPoint
  if pt then b:SetPoint(pt[1], UIParent, pt[2], pt[3], pt[4])
  elseif frame then b:SetPoint('TOPRIGHT', frame, 'TOPRIGHT', 0, 0) else b:SetPoint('RIGHT', -260, 80) end
  b:RegisterForClicks('LeftButtonUp', 'RightButtonUp')
  b:SetScript('OnClick', function(_, btn)
    if btn == 'RightButton' then cfg().routeMin, cfg().routeOpen = nil, nil b:Hide() return end
    R.minimize(false)
  end)
  b:SetScript('OnEnter', function(self)
    GameTooltip:SetOwner(self, 'ANCHOR_LEFT')
    GameTooltip:AddLine('Trasa questu', 1, 0.82, 0)
    local ok, lines, sum = pcall(collect)
    if ok then
      if sum ~= '' then GameTooltip:AddLine(sum, 0.8, 0.8, 0.8) end
      local n = 0
      for _, l in ipairs(lines) do
        if l.num or l.head then
          n = n + 1
          if n > 14 then break end
          if l.head then GameTooltip:AddLine(l.head, 0.4, 0.8, 1)
          else
            local sup = R.activeId()
            GameTooltip:AddDoubleLine((sup and l.qid == sup and '|cffffd200>|r ' or '') .. (l.ctext or l.text), l.right2 or '', 1, 1, 1, 0.6, 0.6, 0.6)
          end
        elseif not l.small and l.text then
          n = n + 1
          if n > 14 then break end
          GameTooltip:AddDoubleLine('  ' .. l.text, l.right2 or '', 0.85, 0.85, 0.85, 0.6, 0.6, 0.6)
        elseif l.msg then GameTooltip:AddLine(l.msg, 1, 1, 1, true) end
      end
    end
    GameTooltip:AddLine('Klik = otevrit, pravy klik = zavrit, tahem presunout', 0.55, 0.85, 1)
    GameTooltip:Show()
  end)
  b:SetScript('OnLeave', function() GameTooltip:Hide() end)
  return b
end
function R.minimize(on)
  if not frame then frame = build() end
  if on and R.itemCombatLock() then ns.say('Trasu s questovymi tlacitky minimalizujes az po boji.') return end
  if on then
    cfg().routeMin, cfg().routeOpen = true, true
    frame:Hide()
    icon = icon or buildIcon()
    local ok, _, _, steps = pcall(collect)
    icon.n:SetText(ok and steps and steps > 0 and steps or '')
    icon:Show()
  else
    cfg().routeMin = nil
    if icon then icon:Hide() end
    frame:Show()
    R.refresh()
  end
end

function R.toggle()
  if not frame then frame = build() end
  if frame:IsShown() then
    if R.itemCombatLock() then ns.say('Trasu s questovymi tlacitky zavres az po boji.') return end
    cfg().routeOpen = nil frame:Hide() return
  end
  if icon and icon:IsShown() then R.minimize(false) return end
  if not DB then
    if not R.available() then
      ns.say('Trasa potrebuje addon ForeverDB (nainstaluj ho vedle ClaudeMasteru, napr. pres WowUp).')
      return
    end
    ns.say('Nacitam ForeverDB (chvili to muze seknout)...')
    local ok, why = R.load()
    if not ok then ns.say('ForeverDB se nepodarilo nacist: ' .. tostring(why)) return end
  end
  cfg().routeOpen = true
  frame:Show()
  R.refresh()
end

-- po restartu hry / /reload: okno trasy (nebo ikona) zase tam, kde bylo, ve stejnem stylu
do
  local f = CreateFrame('Frame')
  pcall(f.RegisterEvent, f, 'PLAYER_ENTERING_WORLD')
  local tries = 0
  local function restore()
    local db = ns.db
    if not db or not (db.routeOpen or db.routeMin) then return end
    if frame and (frame:IsShown() or (icon and icon:IsShown())) then return end
    tries = tries + 1
    if InCombatLockdown() then if tries < 30 and C_Timer then C_Timer.After(5, restore) end return end
    if not DB then
      if not R.available() then return end
      local ok = R.load()
      if not ok then return end
    end
    if not frame then frame = build() end
    if db.routeMin then R.minimize(true) else frame:Show() R.refresh() end
  end
  f:SetScript('OnEvent', function()
    f:UnregisterEvent('PLAYER_ENTERING_WORLD')
    if C_Timer then C_Timer.After(3, restore) else restore() end
  end)
end

-- prubezne obnovovani okna (mimo boj, kazde 3 s)
local acc, sendAcc = 0, 0
local lastPos, lastRefresh, logDirty = nil, 0, true
local qev = CreateFrame('Frame')
pcall(qev.RegisterEvent, qev, 'QUEST_LOG_UPDATE')
pcall(qev.RegisterEvent, qev, 'SUPER_TRACKING_CHANGED')
-- sdileny focus v parte: kdo zmeni aktivni quest, tomu druhemu se aktivuje taky (kdyz ho ma)
local lastFocus, applying = nil, false
local function curSuper() return R.activeId() end
function R.recvFocus(name, msg)
  if not ns.db or ns.db.partyFocus == false then return end
  local id = tonumber(msg:match('^RF%^(%d+)'))
  if not id or id == curSuper() then lastFocus = id return end
  if not (QL.GetLogIndexForQuestID and (safeNum(pc(QL.GetLogIndexForQuestID, id)) or 0) > 0) then return end
  if not (C_SuperTrack and C_SuperTrack.SetSuperTrackedQuestID) then return end
  applying, lastFocus = true, id
  pc(C_SuperTrack.SetSuperTrackedQuestID, id)
  if C_Timer then C_Timer.After(0.5, function() applying = false end) else applying = false end
end
local sendPend = false
qev:SetScript('OnEvent', function(_, e)
  logDirty = true
  -- zmena postupu: poslat parte do 1 s (davka zmen najednou)
  if e == 'QUEST_LOG_UPDATE' and not sendPend and C_Timer then
    sendPend = true
    C_Timer.After(1, function() sendPend = false pcall(sendLog) end)
    -- pocty cilu se nekdy propisou az chvili po udalosti: jeste jednou
    C_Timer.After(3, function() pcall(sendLog) end)
  end
  if e == 'SUPER_TRACKING_CHANGED' and not applying and ns.db and ns.db.partyFocus ~= false then
    local id = curSuper()
    local D = ns.Duo
    if id and id ~= lastFocus and D and D.rawSend and D.ok and IsInGroup and IsInGroup() then
      lastFocus = id
      D.rawSend('RF^' .. id)
    end
  end
  -- zmena aktivniho questu: hned prekreslit zvyrazneni
  if e == 'SUPER_TRACKING_CHANGED' and frame then frame.scroll = 0 end   -- sledovany quest je nahore: ukazat ho
  if e == 'SUPER_TRACKING_CHANGED' and frame and frame:IsShown() and not InCombatLockdown() then
    if C_Timer then C_Timer.After(0.1, function() pcall(R.refresh) end) else pcall(R.refresh) end
  end
end)
-- 7) sipka sama na dalsi krok: sledovany quest dokoncen / odevzdan -> prepocitat trasu a ukazat prvni krok
do
  local wasDone, lastSup = {}, nil
  local an = CreateFrame('Frame')
  pcall(an.RegisterEvent, an, 'QUEST_LOG_UPDATE')
  pcall(an.RegisterEvent, an, 'QUEST_TURNED_IN')
  local pend = false
  local function goNext(skip)
    if pend or not (ns.db and ns.db.routeAutoNext ~= false) or not DB then return end
    pend = true
    C_Timer.After(1, function()
      pend = false
      local ok, route = pcall(R.plan)
      if not ok or type(route) ~= 'table' then return end
      for _, st in ipairs(route) do
        if st.mine and st.q.id ~= skip then
          pcall(R.focus, st.q.id, st.p, st.q.title)
          return
        end
      end
    end)
  end
  an:SetScript('OnEvent', function(_, e, qid)
    if not C_Timer then return end
    local sup = curSuper()
    if e == 'QUEST_TURNED_IN' then
      qid = safeNum(qid)
      if qid and (qid == lastSup or not sup) then goNext(qid) end
      return
    end
    if sup then lastSup = sup end
    if sup then
      local comp = QL.IsComplete and safeBool(pc(QL.IsComplete, sup)) == true
      -- prave dokonceno: nejblizsi dalsi krok (muze to byt i odevzdani tohohle questu - pak ukaze hra)
      if comp and wasDone[sup] == false then goNext() end
      wasDone[sup] = comp
    end
  end)
end
-- vykricniky na svetove mape: questy "po ceste muzes vzit", barva podle obtiznosti (jako ve hre)
do
  local pins, holder = {}, nil
  local function diffColor(lvl)
    if GetQuestDifficultyColor then
      local c = pc(GetQuestDifficultyColor, lvl or 1)
      if type(c) == 'table' and c.r then return c.r, c.g, c.b end
    end
    local d = (lvl or 1) - (safeNum(pc(UnitLevel, 'player')) or 1)
    if d >= 5 then return 1, 0.1, 0.1 elseif d >= 3 then return 1, 0.5, 0.25 elseif d >= -2 then return 1, 1, 0 end
    return 0.25, 0.75, 0.25
  end
  -- barva vykricniku: opakovatelny = modra ikona hry; jinak zluta ikona odbarvena do seda a obarvena podle obtiznosti
  -- (prima barva na zlute ikone michala barvy: modra -> zelena)
  -- skupina: barva podle nejdulezitejsiho questu (bezny pred opakovatelnym, z beznych nejtezsi)
  function R.paintGroup(b)
    local g = b.group or { b.q }
    local best, rep
    for _, e in ipairs(g) do
      if R.isRepeatable(e.id) then rep = true
      elseif not best or (e.lvl or 0) > (best.lvl or 0) then best = e end
    end
    R.paintPin(b, best or g[1])
    b.dot:SetShown(best ~= nil and rep == true)
  end
  function R.paintPin(b, q)
    if R.isRepeatable(q.id) then
      local ok = b.t:SetTexture('Interface\\GossipFrame\\DailyQuestIcon')
      if ok == false then
        -- ikona ve hre neni: odbarvit zlutou a obarvit modre
        b.t:SetTexture('Interface\\GossipFrame\\AvailableQuestIcon')
        if b.t.SetDesaturated then b.t:SetDesaturated(true) end
        b.t:SetVertexColor(0.35, 0.7, 1)
      else
        if b.t.SetDesaturated then b.t:SetDesaturated(false) end
        b.t:SetVertexColor(1, 1, 1)
      end
    else
      b.t:SetTexture('Interface\\GossipFrame\\AvailableQuestIcon')
      if b.t.SetDesaturated then b.t:SetDesaturated(true) end
      local r, g, bl = diffColor(q.lvl)
      -- odbarvena ikona je tmavsi: zesvetlit
      b.t:SetVertexColor(math.min(1, r * 1.25), math.min(1, g * 1.25), math.min(1, bl * 1.25))
    end
  end
  local function setupPin(b)
    b.t = b:CreateTexture(nil, 'OVERLAY') b.t:SetAllPoints() b.t:SetTexture('Interface\\GossipFrame\\AvailableQuestIcon')
    b.cnt = b:CreateFontString(nil, 'OVERLAY', 'NumberFontNormalSmall') b.cnt:SetPoint('BOTTOMRIGHT', 4, -2)
    -- skupina obsahuje i opakovatelny quest: mala modra tecka
    b.dot = b:CreateTexture(nil, 'OVERLAY') b.dot:SetSize(6, 6) b.dot:SetPoint('TOPRIGHT', 1, 0)
    b.dot:SetTexture('Interface\\Buttons\\WHITE8X8') b.dot:SetVertexColor(0.3, 0.65, 1) b.dot:Hide()
    b:SetScript('OnEnter', function(self)
      local q = self.q
      if not q then return end
      GameTooltip:SetOwner(self, 'ANCHOR_RIGHT')
      -- vic questu na jednom miste (jeden NPC): seznam
      local g = self.group
      if g and #g > 1 then
        GameTooltip:AddLine(('%d questu - %s'):format(#g, q.npc or '?'), 1, 0.82, 0)
        for i, e in ipairs(g) do
          if i > 15 then GameTooltip:AddLine(('... a dalsich %d'):format(#g - 15), 0.7, 0.7, 0.7) break end
          local r2, g2, b2 = diffColor(e.lvl)
          if R.isRepeatable(e.id) then r2, g2, b2 = 0.3, 0.65, 1 end
          GameTooltip:AddDoubleLine(('[%d] %s'):format(e.lvl or 0, e.title), e.v and e.v.xp and e.v.xp > 0 and (e.v.xp .. ' XP') or '', r2, g2, b2, 1, 0.82, 0)
        end
        GameTooltip:AddLine('Klik: sipka  -  Pravy klik: podrobnosti prvniho', 0.45, 0.5, 0.58)
        GameTooltip:Show()
        return
      end
      GameTooltip:AddLine(('[%d] %s'):format(q.lvl or 0, q.title), diffColor(q.lvl))
      if R.isRepeatable(q.id) then GameTooltip:AddLine('Opakovatelny quest', 0.3, 0.65, 1) end
      GameTooltip:AddLine('Vzit u: ' .. (q.npc or '?'), 1, 1, 1)
      pcall(R.questBrief, GameTooltip, q.id)
      GameTooltip:AddLine('Klik: sipka  -  Pravy klik: podrobnosti', 0.45, 0.5, 0.58)
      GameTooltip:Show()
    end)
    b:SetScript('OnLeave', function() GameTooltip:Hide() end)
    b:RegisterForClicks('LeftButtonUp', 'RightButtonUp')
    b:SetScript('OnClick', function(self, btn)
      if not self.q then return end
      if btn == 'RightButton' then openQuest(self.q.id) return end
      R.focus(self.q.id, self.q.p, self.q.title)
    end)
  end
  local function pin(i, canvas)
    local b = pins[i]
    if not b then
      b = CreateFrame('Button', nil, canvas)
      setupPin(b)
      pins[i] = b
    end
    if b:GetParent() ~= canvas then b:SetParent(canvas) end
    return b
  end
  -- znacka "ukaz na mape" (hvezda) - z Pruzkumniku / trasy, plati 5 minut
  local mark
  local function drawMark(M, canvas, mapID)
    local mk = R.mapMark
    if mark then mark:Hide() end
    if not (mk and mk.p and mk.p.w) or GetTime() - mk.at > (mk.ttl or 300) then return end
    if not mark then
      mark = CreateFrame('Button', nil, canvas)
      mark.t = mark:CreateTexture(nil, 'OVERLAY') mark.t:SetAllPoints()
      mark.t:SetTexture('Interface\\TargetingFrame\\UI-RaidTargetingIcon_1')
      mark.ring = mark:CreateTexture(nil, 'ARTWORK') mark.ring:SetPoint('CENTER') mark.ring:SetSize(44, 44)
      mark.ring:SetTexture('Interface\\Minimap\\Ping\\ping5') mark.ring:SetBlendMode('ADD')
      mark:RegisterForClicks('RightButtonUp')
      mark:SetScript('OnClick', function() R.mapMark = nil mark:Hide() pcall(R.mapPinsRefresh) end)
      mark:SetScript('OnEnter', function(self)
        GameTooltip:SetOwner(self, 'ANCHOR_RIGHT')
        GameTooltip:AddLine(R.mapMark and R.mapMark.title or '?', 1, 0.82, 0)
        if R.mapMark and R.mapMark.sub then GameTooltip:AddLine(R.mapMark.sub, 0.8, 0.8, 0.8, true) end
        GameTooltip:AddLine((R.mapMark and R.mapMark.spawns) and 'Pravy klik = skryt i kruhy spawnu' or 'Pravy klik = skryt', 0.55, 0.85, 1)
        GameTooltip:Show()
      end)
      mark:SetScript('OnLeave', function() GameTooltip:Hide() end)
    end
    if mark:GetParent() ~= canvas then mark:SetParent(canvas) end
    local w = mk.p.w
    local OM = _G.OpenMapAPI
    local om = OM and OM.major == 1 and (OM.version or 0) >= 2 and OM.IsStitched and OM.IsStitched()
    local x, y
    if om then
      x, y = pc(OM.CanvasFromWorldPos, w.c, w.x, w.y)
      x, y = safeNum(x), safeNum(y)
    elseif CreateVector2D and C_Map.GetMapPosFromWorldPos then
      local _, v = pc(C_Map.GetMapPosFromWorldPos, w.c, CreateVector2D(w.x, w.y), mapID)
      x, y = v and safeNum(v.x), v and safeNum(v.y)
      if x and y and not (x >= 0 and x <= 1 and y >= 0 and y <= 1) then x, y = nil, nil end
    end
    if not (x and y) then return end
    local sc = M.ScrollContainer and M.ScrollContainer.GetCanvasScale and M.ScrollContainer:GetCanvasScale() or 1
    local scl = 1 / math.max(0.3, sc)
    local lvl = canvas:GetFrameLevel() + 2100
    if om and OM.ArtTopLevel then local a = safeNum(pc(OM.ArtTopLevel)) if a then lvl = math.max(lvl, a + 20) end end
    mark:SetScale(scl) mark:SetSize(24, 24) mark:SetFrameLevel(lvl)
    mark:ClearAllPoints() mark:SetPoint('CENTER', canvas, 'TOPLEFT', x * canvas:GetWidth() / scl, -y * canvas:GetHeight() / scl)
    mark:Show()
  end
  -- vsechny spawny jednoho moba / objektu: kruhy kolem shluku spawnu + tecka za kazdy spawn (plati 15 minut)
  -- shluk = spawny blize nez 80 yd od sebe (retizkem); kruh = stred shluku, polomer = nejvzdalenejsi spawn + 25 yd
  local function clusters(list)
    local P = {}
    for _, s in ipairs(list) do
      if s.w and #P < 600 then P[#P + 1] = s.w end
    end
    local par = {}
    for i = 1, #P do par[i] = i end
    local function root(i) while par[i] ~= i do par[i] = par[par[i]] i = par[i] end return i end
    local LIM = 80 * 80
    for i = 1, #P do
      local a = P[i]
      for j = i + 1, #P do
        local b = P[j]
        if a.c == b.c then
          local dx, dy = a.x - b.x, a.y - b.y
          if dx * dx + dy * dy < LIM then
            local ra, rb = root(i), root(j)
            if ra ~= rb then par[rb] = ra end
          end
        end
      end
    end
    local byRoot, out = {}, {}
    for i = 1, #P do
      local r = root(i)
      local c = byRoot[r]
      if not c then c = { c = P[i].c, pts = {} } byRoot[r] = c out[#out + 1] = c end
      c.pts[#c.pts + 1] = P[i]
    end
    for _, c in ipairs(out) do
      local sx, sy = 0, 0
      for _, p in ipairs(c.pts) do sx, sy = sx + p.x, sy + p.y end
      c.x, c.y = sx / #c.pts, sy / #c.pts
      local m = 0
      for _, p in ipairs(c.pts) do m = math.max(m, math.sqrt((p.x - c.x) ^ 2 + (p.y - c.y) ^ 2)) end
      c.r = m + 25
    end
    return out
  end
  R.spawnClusters = clusters
  local discs, dots = {}, {}
  local function disc(pool, i, canvas, withText)
    local f = pool[i]
    if not f then
      f = CreateFrame('Frame', nil, canvas)
      f:EnableMouse(false)
      f.t = f:CreateTexture(nil, 'ARTWORK') f.t:SetAllPoints() f.t:SetTexture('Interface\\Buttons\\WHITE8X8')
      if f.CreateMaskTexture then
        local m = f:CreateMaskTexture()
        m:SetTexture('Interface\\CharacterFrame\\TempPortraitAlphaMask', 'CLAMPTOBLACKADDITIVE', 'CLAMPTOBLACKADDITIVE')
        m:SetAllPoints(f.t) f.t:AddMaskTexture(m)
      end
      if withText then
        f.txt = f:CreateFontString(nil, 'OVERLAY', 'GameFontNormalSmall') f.txt:SetPoint('CENTER')
      end
      pool[i] = f
    end
    if f:GetParent() ~= canvas then f:SetParent(canvas) end
    return f
  end
  local function drawSpawns(M, canvas, mapID)
    for _, f in ipairs(discs) do f:Hide() end
    for _, f in ipairs(dots) do f:Hide() end
    local mk = R.mapMark
    if not (mk and mk.spawns) or GetTime() - mk.at > (mk.ttl or 300) then return end
    local OM = _G.OpenMapAPI
    local om = OM and OM.major == 1 and (OM.version or 0) >= 2 and OM.IsStitched and OM.IsStitched()
    local function pos(c, wx, wy, loose)
      local x, y
      if om then
        x, y = pc(OM.CanvasFromWorldPos, c, wx, wy)
        x, y = safeNum(x), safeNum(y)
      elseif CreateVector2D and C_Map.GetMapPosFromWorldPos then
        local _, v = pc(C_Map.GetMapPosFromWorldPos, c, CreateVector2D(wx, wy), mapID)
        x, y = v and safeNum(v.x), v and safeNum(v.y)
        if not loose and x and y and not (x >= -0.05 and x <= 1.05 and y >= -0.05 and y <= 1.05) then x, y = nil, nil end
      end
      return x, y
    end
    local W, H = canvas:GetWidth(), canvas:GetHeight()
    local sc = M.ScrollContainer and M.ScrollContainer.GetCanvasScale and M.ScrollContainer:GetCanvasScale() or 1
    local scl = 1 / math.max(0.3, sc)
    local lvl = canvas:GetFrameLevel() + 1950
    if om and OM.ArtTopLevel then local a = safeNum(pc(OM.ArtTopLevel)) if a then lvl = math.max(lvl, a + 6) end end
    local col = mk.color or { 1, 0.25, 0.2 }
    local nd, nt = 0, 0
    for _, c in ipairs(mk.spawns) do
      local x, y = pos(c.c, c.x, c.y)
      if x and y and nd < 150 then
        -- polomer v pixelech platna: bod o r yardu vedle stredu
        local x2, y2 = pos(c.c, c.x + c.r, c.y, true)
        local rp = (x2 and y2) and math.sqrt(((x2 - x) * W) ^ 2 + ((y2 - y) * H) ^ 2) or 0
        rp = math.max(rp, 9 / math.max(0.3, sc))   -- aspon ~9 px na obrazovce
        nd = nd + 1
        local f = disc(discs, nd, canvas, true)
        f:SetScale(1) f:SetFrameLevel(lvl)
        f:SetSize(rp * 2, rp * 2)
        f.t:SetVertexColor(col[1], col[2], col[3], 0.28)
        f.txt:SetText(#c.pts > 1 and tostring(#c.pts) or '')
        if f.txt.SetScale then pcall(f.txt.SetScale, f.txt, scl) end
        f:ClearAllPoints() f:SetPoint('CENTER', canvas, 'TOPLEFT', x * W, -y * H)
        f:Show()
        for _, p in ipairs(c.pts) do
          if nt >= 400 then break end
          local px, py = pos(p.c, p.x, p.y)
          if px and py then
            nt = nt + 1
            local d = disc(dots, nt, canvas)
            d:SetScale(scl) d:SetSize(6, 6) d:SetFrameLevel(lvl + 1)
            d.t:SetVertexColor(col[1], col[2], col[3], 0.95)
            d:ClearAllPoints() d:SetPoint('CENTER', canvas, 'TOPLEFT', px * W / scl, -py * H / scl)
            d:Show()
          end
        end
      end
    end
  end
  -- otevrit mapu na nejblizsim spawnu zdroje key ('c123' / 'o45') a zakreslit kruhy vsech spawnu
  function R.showSpawns(key, title, sub)
    if not (DB and key) then return end
    local list = allSpots(key)
    if not list[1] then return end
    local me = playerPos()
    local best, bd = list[1], nil
    for _, s in ipairs(list) do
      local d = me and dist(me, s.w) or 99999
      if s.map and (not bd or d < bd) then best, bd = s, d end
    end
    local cl = clusters(list)
    -- pocty spawnu po zonach (do tooltipu hvezdy)
    local zones, zl = {}, {}
    for _, s in ipairs(list) do
      if s.map then
        local z = zones[s.map]
        if not z then z = { map = s.map, n = 0 } zones[s.map] = z zl[#zl + 1] = z end
        z.n = z.n + 1
      end
    end
    table.sort(zl, function(a, b) return a.n > b.n end)
    local info = ('%d spawn%s, %d mist%s'):format(#list, #list == 1 and '' or (#list < 5 and 'y' or 'u'),
      #cl, #cl == 1 and 'o' or (#cl < 5 and 'a' or ''))
    if #zl > 1 then info = info .. (', %d zon'):format(#zl) end
    local lines = { info }
    for i, z in ipairs(zl) do
      if i > 8 then lines[#lines + 1] = ('... a dalsi %d zon'):format(#zl - 8) break end
      lines[#lines + 1] = ('  %s: %d'):format(mapName(z.map), z.n)
    end
    lines[#lines + 1] = 'Cislo v kruhu = pocet spawnu na tom miste'
    R.showOnMap(best, title, (sub and (sub .. '\n') or '') .. table.concat(lines, '\n'))
    R.mapMark.spawns, R.mapMark.ttl = cl, 900
    ns.toast(('%s: %s na mape'):format(title or '?', info), 'Interface\\Icons\\INV_Misc_Map_01')
  end
  -- otevrit mapu na miste p (zona mista) a oznacit ho hvezdou
  function R.showOnMap(p, title, sub)
    if not (p and p.map) then return end
    p.w = p.w or world(p.map, p.x, p.y)
    R.mapMark = { p = p, title = title, sub = sub, at = GetTime() }
    local M = WorldMapFrame
    if not M then return end
    if not M:IsShown() then
      if ToggleWorldMap then pc(ToggleWorldMap) elseif ShowUIPanel then pc(ShowUIPanel, M) end
    end
    if M.SetMapID then pc(M.SetMapID, M, p.map) end
    if C_Timer then C_Timer.After(0.15, function() pcall(R.mapPinsRefresh) end) end
  end
  function R.mapPinsRefresh()
    local M = WorldMapFrame
    if not (M and M:IsShown() and M.GetCanvas and M.GetMapID) then return end
    local canvas = M:GetCanvas()
    local mapID = safeNum(M:GetMapID())
    for _, b in ipairs(pins) do b:Hide() end
    if canvas and mapID then pcall(drawSpawns, M, canvas, mapID) pcall(drawMark, M, canvas, mapID) end
    if not (canvas and mapID) or (ns.db and ns.db.routeMapPins == false) then return end
    local base = R.lastPick
    if not base and DB then
      local ok, l = pcall(R.pickups, R.lastRoute or {})
      base = ok and l or nil
    end
    -- k tomu questy v zone, na kterou se na mape divas (OpenMap: zona pod stredem pohledu)
    -- zony v pohledu: bezna mapa = zobrazena zona; OpenMap = zony pod stredem a okolo (spojena mapa ukazuje i sousedy)
    local OMv = _G.OpenMapAPI
    local views, seenZ = {}, {}
    local function addZone(m)
      m = safeNum(m)
      if not m or seenZ[m] then return end
      seenZ[m] = true
      local mi = C_Map and C_Map.GetMapInfo and pc(C_Map.GetMapInfo, m)
      local mt = type(mi) == 'table' and safeNum(mi.mapType)
      if mt and mt >= 3 then views[#views + 1] = m end
    end
    if OMv and OMv.IsStitched and OMv.IsStitched() and OMv.GetView and OMv.MapAt then
      local u, v, zoom = pc(OMv.GetView)
      u, v, zoom = safeNum(u), safeNum(v), safeNum(zoom)
      if u and v then
        addZone(pc(OMv.MapAt, u, v))
        -- jen pri priblizeni (na celem kontinentu by toho bylo moc)
        if zoom and zoom >= 4 then
          local r = 0.3 / zoom
          for _, o in ipairs({ { -r, 0 }, { r, 0 }, { 0, -r }, { 0, r }, { -r, -r }, { r, r }, { -r, r }, { r, -r } }) do
            if #views >= 5 then break end
            addZone(pc(OMv.MapAt, u + o[1], v + o[2]))
          end
        end
      end
    else
      addZone(mapID)
    end
    local list, ids = {}, {}
    for _, q in ipairs(base or {}) do list[#list + 1] = q ids[q.id] = true end
    if DB then
      for _, vm in ipairs(views) do
        local ok, extra = pcall(R.availableOnMap, vm)
        for _, q in ipairs(ok and extra or {}) do if not ids[q.id] then list[#list + 1] = q ids[q.id] = true end end
      end
    end
    local W, H = canvas:GetWidth(), canvas:GetHeight()
    local sc = M.ScrollContainer and M.ScrollContainer.GetCanvasScale and M.ScrollContainer:GetCanvasScale() or 1
    local sz = 20 / math.max(0.3, sc)
    local n = 0
    -- OpenMap (spojena mapa pro WoW Forever): pozice pres jeho API, i mimo mapu pod pohledem
    local OM = _G.OpenMapAPI
    local om = OM and OM.major == 1 and (OM.version or 0) >= 2 and OM.IsStitched and OM.IsStitched()
    local lvl = canvas:GetFrameLevel() + 2000
    if om and OM.ArtTopLevel then local a = safeNum(pc(OM.ArtTopLevel)) if a then lvl = math.max(lvl, a + 10) end end
    local placed = {}
    for _, q in ipairs(list or {}) do
      local w = q.p and q.p.w
      local x, y
      if w and om then
        x, y = pc(OM.CanvasFromWorldPos, w.c, w.x, w.y)
        x, y = safeNum(x), safeNum(y)
      elseif w and CreateVector2D and C_Map.GetMapPosFromWorldPos then
        local _, v = pc(C_Map.GetMapPosFromWorldPos, w.c, CreateVector2D(w.x, w.y), mapID)
        x, y = v and safeNum(v.x), v and safeNum(v.y)
        if x and y and not (x >= 0 and x <= 1 and y >= 0 and y <= 1) then x, y = nil, nil end
      end
      do
        -- stejne misto (jeden NPC) = jeden vykricnik s poctem
        -- seskupit vykricniky blize nez ~14 px na obrazovce
        local key = x and y and (math.floor(x * W * sc / 14 + 0.5) .. ':' .. math.floor(y * H * sc / 14 + 0.5))
        local same = key and placed[key]
        if same then
          table.insert(same.group, q)
          same.cnt:SetText(#same.group)
          R.paintGroup(same)
          x, y = nil, nil
        end
        if x and y then
          n = n + 1
          local b = pin(n, canvas)
          b.q = q
          b.group = { q }
          b.cnt:SetText('')
          placed[key] = b
          -- stala velikost na obrazovce: cely vykricnik (i s cislem) zmensit proti zoomu mapy
          local scl = 1 / math.max(0.3, sc)
          b:SetScale(scl)
          b:SetSize(20, 20)
          b:SetFrameLevel(lvl)
          b:ClearAllPoints() b:SetPoint('CENTER', canvas, 'TOPLEFT', x * W / scl, -y * H / scl)
          -- opakovatelny: modry vykricnik (jako ve hre), jinak barva obtiznosti
          R.paintGroup(b)
          b:Show()
        end
      end
    end
  end
  -- minimapa: questy v dosahu minimapy (zoom, interier, rotace)
  local mpins = {}
  local OUT = { [0] = 233.33, 200, 166.67, 133.33, 100, 66.67 }
  local IN = { [0] = 150, 120, 90, 60, 40, 25 }
  local mmList, mmListAt = nil, 0
  local lastKey
  function R.minimapPins()
    local MM = Minimap
    if not (MM and MM:IsShown() and DB) or (ns.db and ns.db.routeMiniPins == false) then
      if lastKey then for _, b in ipairs(mpins) do b:Hide() end lastKey = nil end
      return
    end
    local pmap = C_Map and safeNum(pc(C_Map.GetBestMapForUnit, 'player'))
    local pp = pmap and pc(C_Map.GetPlayerMapPosition, pmap, 'player')
    if not pp then return end
    local px, py = pp.x, pp.y
    if pp.GetXY then px, py = pp:GetXY() end
    px, py = safeNum(px), safeNum(py)
    local mw, mh = pc(C_Map.GetMapWorldSize, pmap)
    mw, mh = safeNum(mw), safeNum(mh)
    if not (px and py and mw and mh and mw > 0) then return end
    -- seznam: trasa + zona hrace (obnova po 5 s)
    if not mmList or GetTime() - mmListAt > 5 then
      local list, ids = {}, {}
      for _, q in ipairs(R.lastPick or {}) do list[#list + 1] = q ids[q.id] = true end
      local ok, extra = pcall(R.availableOnMap, pmap)
      for _, q in ipairs(ok and extra or {}) do if not ids[q.id] then list[#list + 1] = q ids[q.id] = true end end
      mmList, mmListAt = list, GetTime()
    end
    local zoom = safeNum(pc(MM.GetZoom, MM)) or 0
    local indoor = IsIndoors and safeBool(pc(IsIndoors)) == true
    local radius = (indoor and IN or OUT)[zoom] or 233
    local half = (MM:GetWidth() or 140) / 2
    local rot = GetCVar and GetCVar('rotateMinimap') == '1'
    local facing = rot and safeNum(pc(GetPlayerFacing)) or 0
    -- vykon: prepocet jen kdyz se neco zmenilo (pohyb, otoceni, zoom, novy seznam)
    local key = ('%.4f:%.4f:%.2f:%d:%s:%s:%d'):format(px, py, facing, zoom, tostring(indoor), tostring(pmap), math.floor(mmListAt))
    if key == lastKey then return end
    lastKey = key
    for _, b in ipairs(mpins) do b:Hide() end
    local sn, cs = math.sin(facing), math.cos(facing)
    local n = 0
    local mplaced = {}
    for _, q in ipairs(mmList) do
      local w = q.p and q.p.w
      if w and CreateVector2D then
        local _, v = pc(C_Map.GetMapPosFromWorldPos, w.c, CreateVector2D(w.x, w.y), pmap)
        local qx, qy = v and safeNum(v.x), v and safeNum(v.y)
        if qx and qy then
          local dx, dy = (qx - px) * mw, (qy - py) * mh   -- yardy: vychod +, jih +
          if rot then dx, dy = dx * cs - dy * sn, dx * sn + dy * cs end
          local mkey = math.floor(qx * 2000 + 0.5) .. ':' .. math.floor(qy * 2000 + 0.5)
          local same = mplaced[mkey]
          if same then
            table.insert(same.group, q) same.cnt:SetText(#same.group) R.paintGroup(same)
          elseif dx * dx + dy * dy < (radius * 0.95) ^ 2 then
            n = n + 1
            local b = mpins[n]
            if not b then b = CreateFrame('Button', nil, MM) setupPin(b) mpins[n] = b end
            b.q = q
            b.group = { q } b.cnt:SetText('')
            mplaced[mkey] = b
            b:SetSize(13, 13) b:SetFrameLevel(MM:GetFrameLevel() + 5)
            b:ClearAllPoints() b:SetPoint('CENTER', MM, 'CENTER', dx / radius * half, -dy / radius * half)
            R.paintGroup(b)
            b:Show()
          end
        end
      end
    end
  end
  do
    local mf, acc = CreateFrame('Frame'), 0
    mf:SetScript('OnUpdate', function(_, el)
      acc = acc + el
      if acc < 0.15 then return end
      acc = 0
      pcall(R.minimapPins)
    end)
  end
  local hooked = false
  local function hook()
    local M = WorldMapFrame
    if hooked or not M then return end
    hooked = true
    M:HookScript('OnShow', function() pcall(R.mapPinsRefresh) end)
    -- pri zavreni schovat, at po otevreni neproblikne stary stav
    M:HookScript('OnHide', function() for _, b in ipairs(pins) do b:Hide() end end)
    if M.OnMapChanged then hooksecurefunc(M, 'OnMapChanged', function() pcall(R.mapPinsRefresh) end) end
    -- zoom mapy: velikost vykricniku
    local acc, lastSc = 0, nil
    M:HookScript('OnUpdate', function(_, el)
      acc = acc + el
      if acc < 0.25 then return end
      acc = 0
      local sc = M.ScrollContainer and M.ScrollContainer.GetCanvasScale and M.ScrollContainer:GetCanvasScale()
      if sc and sc ~= lastSc then lastSc = sc pcall(R.mapPinsRefresh) end
    end)
  end
  local omHooked = false
  local function hookOM()
    local OM = _G.OpenMapAPI
    if omHooked or not (OM and OM.RegisterCallback) then return end
    omHooked = true
    local owner = {}
    pcall(OM.RegisterCallback, owner, 'OpenMap_ViewChanged', function() pcall(R.mapPinsRefresh) end)
    pcall(OM.RegisterCallback, owner, 'OpenMap_StitchedChanged', function() pcall(R.mapPinsRefresh) end)
  end
  local hf = CreateFrame('Frame')
  pcall(hf.RegisterEvent, hf, 'PLAYER_ENTERING_WORLD')
  pcall(hf.RegisterEvent, hf, 'ADDON_LOADED')
  hf:SetScript('OnEvent', function() if WorldMapFrame then hook() end hookOM() end)
end
local tick = CreateFrame('Frame')
tick:SetScript('OnUpdate', function(_, el)
  acc = acc + el
  if acc < 3 then return end
  acc = 0
  if icon and icon:IsShown() and (logDirty or GetTime() - (icon.at or 0) > 20) and not InCombatLockdown() then
    icon.at, logDirty = GetTime(), false
    local ok, _, _, steps = pcall(collect)
    icon.n:SetText(ok and steps and steps > 0 and steps or '')
  end
  sendAcc = (sendAcc or 0) + 1
  if sendAcc >= 2 then sendAcc = 0 pcall(sendLog) end
  -- v boji jen pri zmene questu (postup) a bez questovych tlacitek
  if frame and frame:IsShown() and not (InCombatLockdown() and (itemShown or not logDirty)) then
    -- prepocet jen pri pohybu (25+ yd), zmene logu nebo jednou za 15 s
    local me = playerPos()
    local now = GetTime()
    local moved = not (me and lastPos) or dist(me, lastPos) > 25
    if moved or logDirty or now - lastRefresh > 15 then
      lastPos, lastRefresh, logDirty = me, now, false
      pcall(R.refresh)
    end
  end
end)

------------------------------------------------------------------------------------------
-- Pred odletem: co v teto oblasti jeste zbyva
------------------------------------------------------------------------------------------
local ev = CreateFrame('Frame')
pcall(ev.RegisterEvent, ev, 'TAXIMAP_OPENED')
ev:SetScript('OnEvent', function()
  if not ns.db or ns.db.routeWarn == false then return end
  if not DB then return end   -- jen kdyz je databaze uz nactena (Pruzkumnik / trasa); kvuli tomu ji nenacitame
  local me = playerPos()
  if not me then return end
  local turn, obj = {}, {}
  for _, q in ipairs(logQuests()) do
    if q.complete then
      local p, d = nearest(DB.qe[q.id], me)
      if p and d < 600 then turn[#turn + 1] = q.title end
    else
      local p, d = objective(q.id, me)
      if p and d < 600 then obj[#obj + 1] = q.title end
    end
  end
  if #turn + #obj == 0 then return end
  ns.toast('|cffffd200Nez odletis:|r' .. (#turn > 0 and (' odevzdat tady ' .. table.concat(turn, ', ') .. '.') or '')
    .. (#obj > 0 and (' Dokoncit tady: ' .. table.concat(obj, ', ') .. '.') or ''))
end)

-- pro Pruzkumnika (Explore.lua)
R.spots, R.world, R.dist, R.playerPos, R.mapName, R.npcName, R.done, R.factionOk, R.objective, R.nearest =
  spots, world, dist, playerPos, mapName, npcName, done, factionOk, objective, nearest
function R.DB() return DB end
function R.inLogSet()
  local t = {}
  if not DB then return t end
  for _, q in ipairs(logQuests()) do t[q.id] = true end
  return t
end
