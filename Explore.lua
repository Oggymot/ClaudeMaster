-- ClaudeMaster: Pruzkumnik nad databazi ForeverDB (volitelny addon).
-- Vyhledavani questu / NPC / itemu / oblasti a chytre filtry:
--  * Kde levelit: oblasti s nejvic questy pro tvuj level (a kolik XP daji)
--  * Dropy pro tebe: zelene a lepsi itemy z mobu tveho levelu, ktere jsou pro tebe vylepsenim (vahy gearu)
--  * Craft / AH: vyrobky profesi, ktere jsou vylepsenim (a u dropu upozorneni, kdyz je craft lepsi)
--  * Blizko: questy k vzeti a rare moby pobliz
-- Vysledky = radky {text, p (pozice pro sipku), tip, link}
local ADDON, ns = ...
if not ns.enabled then return end
local pc, safe, safeNum, safeBool = ns.pc, ns.safe, ns.safeNum, ns.safeBool

local X = {}
ns.Explore = X

local function R() return ns.Route end
local function DB() return R() and R().DB() end
local function lvl() return safeNum(pc(UnitLevel, 'player')) or 1 end
local function yd(d) return d and d < 99999 and (math.floor(d + 0.5) .. ' yd') or '' end

-- prvni pozice zdroje (NPC / objekt) a vzdalenost od hrace
local function firstSpot(key, me)
  local best, bd
  for _, s in ipairs(R().spots(key)) do
    local d = R().dist(me, s.w)
    if not bd or d < bd then best, bd = s, d end
  end
  return best, bd
end
-- vic spawnu -> klic pro "vsechny spawny na mape" (Shift + klik), jinak nil
local function multi(key)
  if not key then return nil end
  local n = R().spawnCount and R().spawnCount(key) or #R().spots(key)
  return n > 1 and key or nil
end
X.multiSpawn = multi
local function where(p) return p and p.map and R().mapName(p.map) or '?' end
local function unknown(key)
  local n = key:sub(1, 1) == 'c' and DB().npc[tonumber(key:sub(2))]
  if n and (n[5] or 0) == 1 then return 'neznama poloha (elitni - asi dungeon)' end
  return 'neznama poloha'
end
-- kde je zdroj: { p, d, text } (svet / dungeon / nic)

local function locate(key, me)
  local p, d = firstSpot(key, me)
  if p then return p, d, where(p) end
  local ins = R().instance and R().instance(key)
  if ins then
    local ed = ins.p and me and R().dist(me, ins.p.w)
    return ins.p, ed, '|cffff9933' .. R().instLabel(ins.full or ins.name) .. '|r'
  end
  return nil, nil, unknown(key)
end
local QCOL = { [0] = 'ff9d9d9d', 'ffffffff', 'ff1eff00', 'ff0070dd', 'ffa335ee', 'ffff8000' }
local function itemName(id)
  local it = DB().item[id]
  return ('|c%s%s|r'):format(QCOL[it and it[2] or 1] or 'ffffffff', it and it[1] or '?')
end
local function itemIcon(id)
  local f = (C_Item and C_Item.GetItemIconByID) or GetItemIcon
  return f and pc(f, id) or 'Interface\\Icons\\INV_Misc_QuestionMark'
end
local ICON = {
  quest = 'Interface\\GossipFrame\\AvailableQuestIcon',
  zone = 'Interface\\Icons\\INV_Misc_Map_01',
  npc = 'Interface\\Icons\\INV_Misc_Head_Human_01',
  rare = 'Interface\\Icons\\INV_Misc_Bone_HumanSkull_01',
  give = 'Interface\\GossipFrame\\AvailableQuestIcon',
}

-- quest pro me: level, frakce giveru, predpoklady, ne hotovy / v logu
local function questOk(qid, inLog, L, spread)
  local D = DB()
  local info = D.quest[qid]
  if not info or inLog[qid] then return false end
  local ql, minl = info[2] or 0, info[3] or 1
  if minl > L or ql < L - (spread or 3) or ql > L + 3 then return false end
  if R().done(qid) then return false end
  if R().classOk and not R().classOk(qid) then return false end
  if R().moreOk and not R().moreOk(qid, inLog) then return false end
  local x = D.qx[qid]
  local pre = type(x) == 'table' and x[3]
  if type(pre) == 'table' then for _, p in ipairs(pre) do if D.quest[p] and not R().done(p) then return false end end end
  return true
end

X.questOk = questOk

------------------------------------------------------------------------------------------
-- Kde levelit: oblasti podle poctu questu pro tvuj level
------------------------------------------------------------------------------------------
function X.leveling()
  local D, out = DB(), {}
  local me = R().playerPos()
  local inLog, L = R().inLogSet(), lvl()
  local zones = {}
  for qid, givers in pairs(D.qg) do
    if questOk(qid, inLog, L) then
      local key
      for _, k in ipairs(givers) do if R().factionOk(k) then key = k break end end
      local s = key and R().spots(key)[1]
      if s and s.map then
        local z = zones[s.map] or { map = s.map, n = 0, xp = 0, p = s }
        z.n = z.n + 1
        local r = D.qrw and D.qrw[qid]
        z.xp = z.xp + (R().dbXP and R().dbXP(qid) or (type(r) == 'table' and r[2]) or 0)
        zones[s.map] = z
      end
    end
  end
  local list = {}
  for _, z in pairs(zones) do list[#list + 1] = z end
  table.sort(list, function(a, b) return a.xp > b.xp end)
  local maxXP = safeNum(pc(UnitXPMax, 'player')) or 0
  local top = list[1] and math.max(1, list[1].xp) or 1
  for i, z in ipairs(list) do
    if i > 12 then break end
    local d = me and R().dist(me, z.p.w)
    out[#out + 1] = { icon = ICON.zone, title = '|cffffd200' .. R().mapName(z.map) .. '|r',
      sub = ('%d questu pro tvuj level%s'):format(z.n, maxXP > 0 and (', \226\137\136%.1f levelu'):format(z.xp / maxXP) or ''),
      right = ('|cffffd200\226\137\136%d XP|r'):format(z.xp), right2 = yd(d), bar = z.xp / top,
      p = z.p, open = function() return X.zone(z.map) end, tip = 'Klik = questy v teto oblasti, pravy klik = sipka.' }
  end
  if #out == 0 then out[1] = { text = '|cff9aa6b8Zadne questy pro tvuj level nenalezeny.|r' } end
  return out
end

------------------------------------------------------------------------------------------
-- Dropy pro tebe: itemy z mobu tveho levelu, ktere jsou vylepsenim (po kouskach - hodnoceni cte tooltipy)
------------------------------------------------------------------------------------------
local SLOTNAME = { INVTYPE_HEAD = 'Hlava', INVTYPE_NECK = 'Krk', INVTYPE_SHOULDER = 'Ramena', INVTYPE_CLOAK = 'Plast',
  INVTYPE_CHEST = 'Hrud', INVTYPE_ROBE = 'Hrud', INVTYPE_WRIST = 'Zapesti', INVTYPE_HAND = 'Ruce', INVTYPE_WAIST = 'Pas',
  INVTYPE_LEGS = 'Nohy', INVTYPE_FEET = 'Boty', INVTYPE_FINGER = 'Prsten', INVTYPE_TRINKET = 'Trinket',
  INVTYPE_WEAPON = 'Zbran', INVTYPE_2HWEAPON = 'Obouruc', INVTYPE_WEAPONMAINHAND = 'Zbran', INVTYPE_WEAPONOFFHAND = 'Offhand',
  INVTYPE_SHIELD = 'Stit', INVTYPE_HOLDABLE = 'Offhand', INVTYPE_RANGED = 'Dalkova', INVTYPE_RANGEDRIGHT = 'Dalkova', INVTYPE_THROWN = 'Dalkova',
  INVTYPE_RELIC = 'Relikvie' }
local SLOTORDER = { 'Hlava', 'Krk', 'Ramena', 'Plast', 'Hrud', 'Zapesti', 'Ruce', 'Pas', 'Nohy', 'Boty', 'Prsten', 'Trinket',
  'Zbran', 'Obouruc', 'Offhand', 'Stit', 'Dalkova', 'Relikvie' }
X.SLOTS = SLOTORDER
local INST = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
local function slotOf(id) local loc = INST and select(4, pc(INST, id)) return type(loc) == 'string' and SLOTNAME[loc] or nil end
local MAXLIST = 150
-- ForeverDB: ~1300 vybaveni s item levelem 40+ ma pozadavek levelu 0 (Deathmist, Royal Seal of Eldre'Thalas - questy pro 58+,
-- bez "Requires Level") -> drive se nabizely na lvl 1-12. Odhad: item level - 5 (nalezeno tools/sim.lua)
function X.effReq(it)
  local r, il = it[3], it[4]
  if (r or 0) > 1 or not il or il < 20 then return r end
  return math.min(60, il - 5)
end
local dropJob
-- pada aspon z jednoho moba, ktery je ve hre dostupny (ne Naxx, AQ, MC...)
local function openDrop(id)
  return R().dropOpen(DB().drop[id])
end
------------------------------------------------------------------------------------------
-- Hodnoceni kandidatu (Seznam prani, Dropy, Craft): az po nacteni itemu ze serveru.
-- Nenacteny item ma tooltip bez statu a bez radku "Classes:" -> driv se nahodne vynechal
-- nebo prosel (Plagueheart u Maga) a kazde kliknuti dalo jiny vysledek.
------------------------------------------------------------------------------------------
local SCAN_WAIT = 10     -- max sekund cekani na nacteni itemu
local function itemReady(id)
  if C_Item and C_Item.IsItemDataCachedByID then
    local r = safeBool(pc(C_Item.IsItemDataCachedByID, id))
    if r ~= nil then return r end
  end
  return GetItemInfo ~= nil and safe(pc(GetItemInfo, id)) ~= nil
end
local function tipReady(data)
  if type(data) ~= 'table' or type(data.lines) ~= 'table' or #data.lines < 2 then return false end
  for _, l in ipairs(data.lines) do
    local t = safe(l.leftText)
    if type(t) == 'string' and t:find('Retrieving item information', 1, true) then return false end
  end
  return true
end
-- vybaveni jednou za beh (vsichni kandidati proti stejnemu stavu); nulove skore u nasazeneho
-- itemu = tooltip se jeste nenacetl -> precist znovu (jinak "+100 %" vsude)
local function eqSnapshot(G)
  if G.invalidate then G.invalidate() end
  local eq = G.equipped()
  local ok = true
  for s, e in pairs(eq) do
    if s ~= 4 and e.link and (e.score or 0) <= 0 then
      local d = C_TooltipInfo and C_TooltipInfo.GetHyperlink and pc(C_TooltipInfo.GetHyperlink, e.link)
      if tipReady(d) then
        local st = G.parse(d)
        if st then e.st, e.score, e.set = st, G.score(st), G.SETOF and G.SETOF[st] end
      else ok = false end
    end
  end
  return eq, ok
end
-- job = { cancel }, cands = itemy, eval(id, st, eq, fl) pro nactene a nositelne itemy, fin(nenactenych)
local function scanItems(job, cands, eval, fin)
  local G = ns.Gear
  -- stabilni poradi (pairs() je pokazde jine -> jine vitezstvi pri shode)
  local seen, list = {}, {}
  -- itemy, pro ktere server 2x po sobe neposlal data (na Foreveru nejsou): tyden je nezkouset
  local now = time and time() or 0
  local nod = ns.db and ns.db.noItemData
  local function skip(id)
    local e = nod and nod[id]
    return type(e) == 'table' and (e[2] or 0) >= 2 and now - (e[1] or 0) < 7 * 86400
  end
  for _, id in ipairs(cands) do
    if not seen[id] and not skip(id) then list[#list + 1] = id end
    seen[id] = true
  end
  table.sort(list)
  for _, id in ipairs(list) do
    if C_Item and C_Item.RequestLoadItemDataByID then pc(C_Item.RequestLoadItemDataByID, id) end
  end
  local t0 = GetTime()
  local lastNew = t0     -- kdy se naposledy nejaky item nacetl (neexistujici itemy necekat do konce)
  local eq, eqOk
  local queue, rest, i = list, {}, 0
  local function tick()
    if job.cancel then return end
    if not eqOk then
      eq, eqOk = eqSnapshot(G)
      if not eqOk and GetTime() - t0 < 3 then C_Timer.After(0.3, tick) return end
    end
    local n = 0
    while i < #queue and n < 40 do
      i, n = i + 1, n + 1
      local id = queue[i]
      local data = pc(C_TooltipInfo.GetItemByID, id)
      -- nektere itemy server nikdy "nenacte" (IsItemDataCachedByID zustane false), ale tooltip
      -- z lokalnich dat klienta je kompletni -> po 2 s cekani ho vzit (driv takto vypadly helmy)
      if not (tipReady(data) and (itemReady(id) or GetTime() - t0 > 2)) then
        rest[#rest + 1] = id
        if C_Item and C_Item.RequestLoadItemDataByID then pc(C_Item.RequestLoadItemDataByID, id) end
      else
        lastNew = GetTime()
        if nod then nod[id] = nil end
        local st, blocked, _, fl = G.parse(data)
        -- "Classes: Warlock" u Maga: hra radek nemusi obarvit cervene -> kontrola tridy zvlast
        if st and not blocked and not (G.canWear and G.canWear(ns.class, lvl(), 'item:' .. id, fl) == false) then
          eval(id, st, eq, fl)
        end
      end
    end
    if i < #queue then C_Timer.After(0.05, tick) return end
    if #rest > 0 and GetTime() - t0 < SCAN_WAIT and GetTime() - lastNew < 3 then
      queue, rest, i = rest, {}, 0
      C_Timer.After(0.5, tick)
      return
    end
    if ns.db and #rest > 0 then
      ns.db.noItemData = ns.db.noItemData or {}
      for _, id in ipairs(rest) do
        local e = ns.db.noItemData[id]
        ns.db.noItemData[id] = { now, (type(e) == 'table' and e[2] or 0) + 1 }
      end
    end
    fin(rest)
  end
  C_Timer.After(0.3, tick)
end
-- itemy bez dat ze serveru (na Foreveru casto vubec nejsou): jmenovat je, at je jasne, o co jde
local function missText(list)
  if #list == 0 then return nil end
  local names = {}
  for k, id in ipairs(list) do
    if k > 5 then break end
    local it = DB().item[id]
    names[#names + 1] = it and it[1] or ('#' .. id)
  end
  return { text = ('|cff667080%d itemu nema data ze serveru, nehodnoceno (%s%s). Na serveru nejspis nejsou.|r'):format(
    #list, table.concat(names, ', '), #list > 5 and ', ...' or '') }
end
-- loot bossu z DungeonJournal (Forever dungeony, ktere ForeverDB nema): itemy z dungeonu tveho levelu
local function fdjCands(L, below, above, slot, skip)
  local map = R().fdjLoot and R().fdjLoot()
  local F = R().FDJ and R().FDJ()
  local out = {}
  if not (map and F) then return out end
  for id, e in pairs(map) do
    local d = F.DB[e.dungeon]
    local lo, hi = R().fdjLevels(d)
    if (e.q or 0) >= 2 and lo and lo <= L + above and hi >= L - below and not (skip and skip(id))
      and slotOf(id) and (not slot or slotOf(id) == slot) then
      out[#out + 1] = id
      if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
    end
  end
  return out
end
-- odkud item z DungeonJournal je: boss / trash, u T1 kusu pres token
local function fdjWho(e)
  local who = e.trash and 'trash (bezni mobove)' or ('boss ' .. (e.boss or '?'))
  if e.token then who = who .. ' |cff9aa6b8- token ' .. (e.tokenName or ('#' .. e.token)) .. '|r' end
  return who
end
local function fdjSrc(id)
  local map = R().fdjLoot and R().fdjLoot()
  local e = map and map[id]
  if not e then return nil end
  local F = R().FDJ()
  local d = F and F.DB[e.dungeon]
  return e, d and R().fdjPt(d.entrance)
end
X.fdjSrc = fdjSrc
-- grafika z DungeonJournalu (kdyz je nainstalovany): obrazek dungeonu a portrety NPC / bossu.
-- Nic se nekopiruje - jen odkaz na soubory, ktere DJ uz ma; bez DJ zustanou ikony.
local function FDJns() return R() and R().FDJ and R().FDJ() or _G.ForeverDungeonJournal_NS end
function X.dungeonArt(n)
  local F = FDJns()
  local a = F and type(F.DUNGEON_HOME_ART) == 'table' and F.DUNGEON_HOME_ART[n]
  if type(a) ~= 'string' and F and type(F.RAIDS) == 'table' then   -- raidy maji obrazek v definici raidu
    local d = type(F.DB) == 'table' and F.DB[n]
    for _, rd in ipairs(F.RAIDS) do
      if type(rd) == 'table' and (rd.page == n or (type(d) == 'table' and d.raidKey and rd.key == d.raidKey)) then a = rd.art break end
    end
  end
  if type(a) ~= 'string' then return nil end
  local tc = type(F.DUNGEON_HOME_TEXCOORD) == 'table' and F.DUNGEON_HOME_TEXCOORD[n]
  return { file = a, tc = type(tc) == 'table' and tc or nil }
end
function X.npcDisplay(npc)
  local F = FDJns()
  local st = F and type(F.STATIC_DISPLAY_IDS) == 'table' and F.STATIC_DISPLAY_IDS
  return st and tonumber(st[tonumber(npc) or 0]) or nil
end
local function bossDisplay(b) return type(b) == 'table' and (tonumber(b.displayID) or X.npcDisplay(b.npcID)) or nil end

-- Crafty: recepty profesi z ForeverDB (SkillLineAbility) -> vyrobek podle jmena receptu (= jmeno itemu)
-- vybava (kovar, kozeluh, krejci, inzenyr) + spotrebni veci na raid (alchymie, vareni, enchanting, prvni pomoc)
local CRAFT_LINE = { [164] = 'Blacksmithing', [165] = 'Leatherworking', [197] = 'Tailoring', [202] = 'Engineering',
  [171] = 'Alchemy', [185] = 'Cooking', [333] = 'Enchanting', [129] = 'First Aid' }
local CONSUM_LINE = { [171] = true, [185] = true, [333] = true, [129] = true }
local PROF_CZ = { Blacksmithing = 'kovar', Leatherworking = 'kozeluh', Tailoring = 'krejci', Engineering = 'inzenyr',
  Alchemy = 'alchymista', Cooking = 'kuchar', Enchanting = 'enchanter', ['First Aid'] = 'prvni pomoc' }
local PROF_ICON = { Tailoring = 'Trade_Tailoring', Engineering = 'Trade_Engineering', Leatherworking = 'Trade_LeatherWorking',
  Blacksmithing = 'Trade_BlackSmithing', Alchemy = 'Trade_Alchemy', Cooking = 'INV_Misc_Food_15', Enchanting = 'Trade_Engraving',
  ['First Aid'] = 'Spell_Holy_SealOfSacrifice' }
local craftIdx
local function spellName(sp)
  if C_Spell and C_Spell.GetSpellName then local n = safe(pc(C_Spell.GetSpellName, sp)) if type(n) == 'string' then return n end end
  if GetSpellInfo then local n = safe((pc(GetSpellInfo, sp))) if type(n) == 'string' then return n end end
end
-- { [itemId] = { spell, prof, req (skill), est (req odhadnut), name, pat (item receptu), psrc } }
local craftFailAt
local function craftIndex()
  if craftIdx then return craftIdx end
  if craftFailAt and GetTime() - craftFailAt < 30 then return {} end
  local D = DB()
  if not (D and D.sla and D.item) then return {} end
  local byName, consum = {}, {}
  for id, it in pairs(D.item) do
    if type(it[1]) == 'string' and (((it[2] or 0) >= 2 and (it[5] == 2 or it[5] == 4)) or it[5] == 0) then
      local l = byName[it[1]]
      if l then l[#l + 1] = id else byName[it[1]] = { id } end
      if it[5] == 0 then consum[id] = true end
    end
  end
  local MD = ns.MobDB
  local idx, n = {}, 0
  for sp, l in pairs(D.sla) do
    local e = type(l) == 'table' and l[1]
    local prof = type(e) == 'table' and CRAFT_LINE[e[1]]
    if prof then
      local nm = spellName(sp)
      local ids = nm and byName[nm]
      if ids then
        local y, g = tonumber(e[3]) or 0, tonumber(e[4]) or 0
        local pid, psrc, preq
        if MD and MD.patternFor then local ok, a, b, _, d = pcall(MD.patternFor, nm) if ok then pid, psrc, preq = a, b, d end end
        -- pozadovany skill: z receptu (patternu), jinak odhad z barev (zluta = req + x, seda = req + 2x)
        local req = preq or ((y > 0 and g > y) and math.max(1, 2 * y - g)) or nil
        for _, id in ipairs(ids) do
          -- spotrebni vec (lektvar, jidlo, olej) jen z alchymie / vareni / enchantingu / prvni pomoci a naopak
          if not idx[id] and (consum[id] and true or false) == (CONSUM_LINE[e[1]] and true or false) then
            idx[id] = { spell = sp, prof = prof, req = req, est = not preq, name = nm, pat = pid, psrc = psrc or '' }
            n = n + 1
          end
        end
      end
    end
  end
  if n > 0 then craftIdx = idx else craftFailAt = GetTime() end   -- jmena spellu muzou byt hned po loginu jeste nedostupna
  return idx
end
X.craftIndex = craftIndex
-- material receptu: jen v ForeverDB_Full (spell.reag). Full je velka (LoadOnDemand), proto se nacte jednou,
-- vytahne se material craftovych receptu do male cache v ClaudeMasterAccount (podle verze Full) a Full se uvolni.
local reagTried
local function fullVersion()
  local get = C_AddOns and C_AddOns.GetAddOnMetadata or GetAddOnMetadata
  local v = get and safe(pc(get, 'ForeverDB_Full', 'Version'))
  return type(v) == 'string' and v ~= '' and v or nil
end
local function reagMap()
  ClaudeMasterAccount = ClaudeMasterAccount or {}
  local a = ClaudeMasterAccount
  local old = type(a.reag) == 'table' and type(a.reag.map) == 'table' and a.reag.map or nil
  local v = fullVersion()
  -- fmt 3: i recepty spotrebnich veci (alchymie, vareni...) a cile questu (a.qtext)
  if old and (not v or (a.reag.ver == v and a.reag.fmt == 3)) then return old end
  if not v or reagTried or InCombatLockdown() then return old end
  reagTried = true
  local had = _G.ForeverDBFull ~= nil
  if not had then
    local load = C_AddOns and C_AddOns.LoadAddOn or LoadAddOn
    local ok, loaded = pcall(load, 'ForeverDB_Full')
    if not (ok and loaded) then return old end
  end
  local F = _G.ForeverDBFull
  local sp = type(F) == 'table' and F.spell
  if type(sp) ~= 'table' then return old end
  local map = {}
  for _, c in pairs(craftIndex()) do
    local e = sp[c.spell]
    if type(e) == 'table' and type(e.reag) == 'table' and not map[c.spell] then
      local l = {}
      for iid, n in pairs(e.reag) do l[#l + 1] = { tonumber(iid), tonumber(n) or 1 } end
      table.sort(l, function(x, y) return x[2] > y[2] end)
      map[c.spell] = l
    end
  end
  a.reag = { ver = v, map = map, fmt = 3 }
  -- cile questu (qtext.o): kratky text "co udelat", i u questu mimo log
  local qt = {}
  for q, t in pairs(type(F.qtext) == 'table' and F.qtext or {}) do
    if type(t) == 'table' and type(t.o) == 'string' and t.o ~= '' then qt[q] = t.o end
  end
  a.qtext = { ver = v, map = qt }
  if not had then _G.ForeverDBFull = nil collectgarbage('collect') end   -- uvolnit ~desitky MB
  return map
end
X.reagMap = reagMap
-- cil questu z ForeverDB_Full ($N jmeno, $C trida, $R rasa, $B novy radek)
function X.questGoal(qid)
  local a = ClaudeMasterAccount
  local m = type(a) == 'table' and type(a.qtext) == 'table' and a.qtext.map
  if not m then reagMap() a = ClaudeMasterAccount m = type(a) == 'table' and type(a.qtext) == 'table' and a.qtext.map end
  local t = type(m) == 'table' and m[qid]
  if type(t) ~= 'string' then return nil end
  local nm = safe(pc(UnitName, 'player'))
  local cl = safe(pc(UnitClass, 'player'))
  local ra = safe(pc(UnitRace, 'player'))
  t = t:gsub('%$[Bb]', ' '):gsub('%$[Nn]', type(nm) == 'string' and nm or 'hrdino'):gsub('%$[Cc]', type(cl) == 'string' and cl or 'hrdino')
    :gsub('%$[Rr]', type(ra) == 'string' and ra or 'hrdino'):gsub('%$[Gg]([^:;]*):([^;]*);', '%1'):gsub('%s+', ' ')
  return t
end
local function itemCount(id)
  local f = (C_Item and C_Item.GetItemCount) or GetItemCount
  return f and safeNum(pc(f, id, true)) or 0
end
-- recept jde ve hre ziskat (trener, vendor, quest, nebo drop z otevreneho obsahu)
local function craftOpen(c)
  if not c.pat then return true end
  if c.psrc:find('[vq]') then return true end
  if c.psrc:find('d') then return openDrop(c.pat) end
  return true
end
local function craftCands(L, below, above, slot, skip)
  local D, out = DB(), {}
  for id, c in pairs(craftIndex()) do
    local it = D.item[id]
    local req = it and it[3] or 0
    if it and req >= L - below and req <= L + above and not (skip and skip(id)) and slotOf(id)
      and (not slot or slotOf(id) == slot) and craftOpen(c) then
      out[#out + 1] = id
      if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
    end
  end
  return out
end
local function ahPrice(id) return ns.Craft and ns.Craft.ahPrice and ns.Craft.ahPrice(id) end
local function coin(c) return ns.MobDB and ns.MobDB.coin and ns.MobDB.coin(c) or (math.floor(c / 100) .. 's') end
-- kratky popis craftu: "krejci (Tailoring 215), mas skill / recept: vendor, AH 2g 10s"
local function craftText(id, short)
  local c = craftIndex()[id]
  if not c then return nil end
  local profs = ns.Gear and ns.Gear.myProfs and ns.Gear.myProfs() or {}
  local mine = profs[c.prof]
  local reqT = c.req and ((c.est and '~' or '') .. c.req) or '?'
  local t = ('vyrobi %s (%s %s)'):format(PROF_CZ[c.prof] or c.prof, c.prof, reqT)
  if type(mine) == 'number' then
    t = t .. (mine >= (c.req or 0) and ' |cff40ff60- mas skill|r' or (' |cffffcc00- tvuj skill %d|r'):format(mine))
  end
  if not short then
    local how = not c.pat and 'u trenera' or (c.psrc:find('v') and 'u vendora') or (c.psrc:find('q') and 'z questu') or (c.psrc:find('d') and 'z dropu') or '?'
    t = t .. ', recept ' .. how
  end
  local ah = ahPrice(id)
  if ah then t = t .. ', |cffffd100AH ' .. coin(ah) .. '|r' end
  return t
end
X.craftText = craftText
function X.drops(done, slot)
  local D = DB()
  local L = lvl()
  local G = ns.Gear
  if not (G and G.parse and G.compare and C_TooltipInfo and C_TooltipInfo.GetItemByID) then
    return { { text = '|cff9aa6b8Hodnoceni gearu neni k dispozici.|r' } }
  end
  -- kandidati: zelene+ vybaveni s pozadavkem levelu blizko tveho, ktere nekde pada
  local cands = {}
  for id, it in pairs(D.item) do
    local q, req, cls = it[2], X.effReq(it), it[5]
    -- s vybranym slotem siroke rozpeti (vsechny moznosti), jinak jen blizko tveho levelu
    if (q or 0) >= 2 and (cls == 2 or cls == 4) and req and req >= L - (slot and 12 or 4) and req <= L + 2 and D.drop[id]
      and (not slot or slotOf(id) == slot) and openDrop(id) then
      cands[#cands + 1] = id
    end
  end
  local isF = {}
  for _, id in ipairs(fdjCands(L, slot and 12 or 4, 2, slot, function(i) return D.drop[i] ~= nil and openDrop(i) end)) do
    cands[#cands + 1] = id isF[id] = true
  end
  -- crafty stejneho levelu: kdyz je vyrobek lepsi nez drop, radek to rekne (at zbytecne nefarmis)
  local isC, craftBest = {}, {}
  for _, id in ipairs(craftCands(L, slot and 12 or 8, 2, slot, function(i) return D.drop[i] ~= nil end)) do
    cands[#cands + 1] = id isC[id] = true
  end
  local res = {}
  if dropJob then dropJob.cancel = true end
  local job = { cancel = false }
  dropJob = job
  local function eval(id, st, eq)
    local link = 'item:' .. id
    local pct = safeNum(pc(G.compare, link, st, nil, eq))
    if pct and pct > (slot and 0.005 or 0.05) then
      if isC[id] then
        local sl = slotOf(id)
        if sl and (not craftBest[sl] or pct > craftBest[sl].pct) then craftBest[sl] = { id = id, pct = pct } end
      elseif isF[id] then
        res[#res + 1] = { id = id, pct = pct, fdj = true, ch = 1500 }   -- boss dungeonu (sance nezname, ~15 %)
      else
        -- nejlepsi zdroj: nejvyssi sance
        local dl, bestNpc, bestCh = D.drop[id], nil, 0
        for j = 1, #dl - 1, 2 do if dl[j + 1] > bestCh and R().lootOpen(dl[j]) then bestNpc, bestCh = dl[j], dl[j + 1] end end
        res[#res + 1] = { id = id, pct = pct, npc = bestNpc, ch = bestCh }
      end
    end
  end
  local function fin(missing)
    table.sort(res, function(a, b)
      local x, y = a.pct * math.max(0.01, a.ch), b.pct * math.max(0.01, b.ch)
      if math.abs(x - y) > 1e-6 then return x > y end
      return a.id < b.id
    end)
    local out = {}
    local me = R().playerPos()
    for k, r in ipairs(res) do
      if k > MAXLIST then break end
      local key = r.npc and ('c' .. r.npc)
      local p, d, wtxt = nil, nil, '?'
      if key then p, d, wtxt = locate(key, me) end
      local npc = key and R().npcName(key) or '?'
      local sub = ('%spada z %s (%.1f %%), %s'):format(slot and '' or ((slotOf(r.id) or '?') .. ' - '), npc, (r.ch or 0) / 100, wtxt)
      local title = itemName(r.id)
      if r.fdj then
        local e, ep = fdjSrc(r.id)
        p, d = ep, ep and me and R().dist(me, ep.w)
        sub = ('%s%s, |cffff9933%s|r'):format(slot and '' or ((slotOf(r.id) or '?') .. ' - '), fdjWho(e), R().instLabel(e.dungeon or '?'))
        title = ('|c%s%s|r'):format(QCOL[e.q or 1] or 'ffffffff', e.name or ('#' .. r.id))
      end
      local cb = craftBest[slotOf(r.id) or '?']
      local alt
      if cb and cb.pct >= r.pct - 0.01 then
        alt = { id = cb.id, pct = cb.pct, better = cb.pct > r.pct + 0.01 }
        local cn = DB().item[cb.id] and DB().item[cb.id][1] or '?'
        title = title .. (' |cffffd100(craft %s)|r'):format(cb.pct > r.pct + 0.01 and 'lepsi' or 'stejny')
        sub = ('|cffffd100craft: %s +%d %%|r  |  '):format(cn, math.floor(cb.pct * 100 + 0.5)) .. sub
      end
      out[#out + 1] = { icon = itemIcon(r.id), title = title,
        sub = sub,
        right = ('|cff40ff60+%d %%|r'):format(math.floor(r.pct * 100 + 0.5)), right2 = yd(d),
        p = p, link = 'item:' .. r.id, open = function() return X.item(r.id, alt) end }
    end
    if #out == 0 then out[1] = { text = '|cff9aa6b8Zadny drop pro tvuj level by pro tebe nebyl vylepsenim' .. (slot and (' (' .. slot .. ')') or '') .. '.|r' } end
    out[#out + 1] = missText(missing)
    done(out)
  end
  scanItems(job, cands, eval, fin)
  return { { text = ('|cff9aa6b8Hodnotim %d itemu...|r'):format(#cands) } }
end

------------------------------------------------------------------------------------------
-- Seznam prani: nejlepsi dosazitelny item na kazdy slot (questy, dropy, obchodnici) pro level az +6
------------------------------------------------------------------------------------------
local wishJob
local function srcOf(id)
  local D = DB()
  local rq = D.rew and D.rew[id]
  for _, q in ipairs(type(rq) == 'table' and rq or {}) do
    if D.quest[q] and (not R().questObtainable or R().questObtainable(q)) then return ('quest %s'):format(D.quest[q][1] or ('#' .. q)), 'q', q end
  end
  local vs = D.vend and D.vend[id]
  if vs then for _, n in ipairs(vs) do if R().factionOk('c' .. n) then return 'koupit u ' .. R().npcName('c' .. n), 'v', n end end end
  local dl = D.drop[id]
  if dl then
    local bn, bc = nil, 0
    for j = 1, #dl - 1, 2 do if dl[j + 1] > bc and R().lootOpen(dl[j]) then bn, bc = dl[j], dl[j + 1] end end
    if bn then return ('pada z %s (%.1f %%)'):format(R().npcName('c' .. bn), bc / 100), 'd', bn end
  end
  local e = fdjSrc(id)
  if e then return ('%s (|cffff9933%s|r)'):format(fdjWho(e), e.dungeon or '?'), 'f', id end
  local ct = craftText(id, true)
  if ct then return ct, 'c', id end
end
X.srcOf, X.itemName, X.itemIcon, X.slotOf, X.firstSpot = function(id) return srcOf(id) end, itemName, itemIcon, slotOf, firstSpot
X.fdjSrc, X.QCOL, X.SLOTNAME = fdjSrc, QCOL, SLOTNAME
-- obchodnik tve frakce (Outrider's / Legionnaire's = hordske PvP odmeny u Aliance: driv zdroj "?"; nalezeno tools/sim.lua)
local function vendOk(D, id)
  local vs = D.vend and D.vend[id]
  if not vs then return false end
  for _, n in ipairs(vs) do if R().factionOk('c' .. n) then return true end end
  return false
end
function X.wishlist(done, slot)
  local D = DB()
  local L = lvl()
  local G = ns.Gear
  if not (G and G.parse and G.compare and C_TooltipInfo and C_TooltipInfo.GetItemByID) then
    return { { text = '|cff9aa6b8Hodnoceni gearu neni k dispozici.|r' } }
  end
  local cands = {}
  for id, it in pairs(D.item) do
    local q, req, cls = it[2], X.effReq(it), it[5]
    if (q or 0) >= 2 and (cls == 2 or cls == 4) and req and req >= L - (slot and 12 or 3) and req <= L + 6
      and (not slot or slotOf(id) == slot)
      and ((D.rew and D.rew[id]) or vendOk(D, id) or (D.drop[id] and openDrop(id)))
      and (not R().itemObtainable or R().itemObtainable(id)) then
      cands[#cands + 1] = id
      if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
    end
  end
  do
    local have = {}
    for _, id in ipairs(cands) do have[id] = true end
    for _, id in ipairs(fdjCands(L, slot and 12 or 3, 6, slot, function(i) return have[i] end)) do cands[#cands + 1] = id have[id] = true end
    for _, id in ipairs(craftCands(L, slot and 12 or 3, 6, slot, function(i) return have[i] end)) do cands[#cands + 1] = id end
  end
  if wishJob then wishJob.cancel = true end
  local job = { cancel = false }
  wishJob = job
  local best, all = {}, {}
  -- prazdny slot = vsechno +100 % -> rozhoduje skore itemu (driv nejnizsi id, nahodny kus; nalezeno tools/sim.lua)
  local function better(a, b)
    if math.abs(a.pct - b.pct) > 1e-6 then return a.pct > b.pct end
    if math.abs((a.sc or 0) - (b.sc or 0)) > 1e-6 then return (a.sc or 0) > (b.sc or 0) end
    return a.id < b.id
  end
  local function eval(id, st, eq)
    local sl = slotOf(id)
    if not sl then return end
    local pct = safeNum(pc(G.compare, 'item:' .. id, st, nil, eq))
    if pct and pct > (slot and 0.005 or 0.03) then
      local e = { id = id, pct = pct, sc = safeNum(pc(G.score, st)) or 0 }
      if slot then all[#all + 1] = e
      elseif not best[sl] or better(e, best[sl]) then best[sl] = e end
    end
  end
  local function fin(missing)
    local out = {}
    local me = R().playerPos()
    -- vybrany slot: vsechny moznosti serazene; jinak nejlepsi na kazdy slot
    local order = {}
    if slot then
      table.sort(all, better)
      for k, e in ipairs(all) do if k > MAXLIST then break end order[#order + 1] = { slot, e } end
    else
      for _, sn in ipairs(SLOTORDER) do if best[sn] then order[#order + 1] = { sn, best[sn] } end end
    end
    for _, o in ipairs(order) do
      local slot, b = o[1], o[2]
      if b then
        local src, kind, who = srcOf(b.id)
        -- vcetne aukce u BoE (GearPlan)
        if ns.GearPlan and ns.GearPlan.source then src = ns.GearPlan.source(b.id) or src end
        local p, d
        if kind == 'q' then local qg = D.qg[who] and D.qg[who][1] if qg then p, d = firstSpot(qg, me) end
        elseif kind == 'f' then local _, ep = fdjSrc(b.id) p, d = ep, ep and me and R().dist(me, ep.w)
        elseif who then p, d = firstSpot('c' .. who, me) end
        local req = D.item[b.id] and D.item[b.id][3] or 0
        local nm = itemName(b.id)
        if not D.item[b.id] then local e = fdjSrc(b.id) if e then nm = ('|c%s%s|r'):format(QCOL[e.q or 1] or 'ffffffff', e.name or '?') end end
        out[#out + 1] = { icon = itemIcon(b.id), title = slot .. ': ' .. nm,
          sub = (src or '?') .. (req > L and (' |cffff8855od lvl %d|r'):format(req) or ''),
          right = ('|cff40ff60+%d %%|r'):format(math.floor(b.pct * 100 + 0.5)), right2 = yd(d), p = p,
          link = 'item:' .. b.id, open = function() return X.item(b.id) end }
      end
    end
    if #out == 0 then out[1] = { text = '|cff9aa6b8Nic lepsiho pro tvuj level (+6) v databazi neni.|r' } end
    out[#out + 1] = missText(missing)
    done(out)
  end
  scanItems(job, cands, eval, fin)
  return { { text = ('|cff9aa6b8Hodnotim %d itemu (questy, dropy, obchodnici, crafty)...|r'):format(#cands) } }
end

------------------------------------------------------------------------------------------
-- Craft / AH: vyrobky profesi (kovar, kozeluh, krejci, inzenyr), ktere jsou pro tebe vylepsenim
------------------------------------------------------------------------------------------
local craftJob
function X.crafts(done, slot)
  local D = DB()
  local L = lvl()
  local G = ns.Gear
  if not (G and G.parse and G.compare and C_TooltipInfo and C_TooltipInfo.GetItemByID) then
    return { { text = '|cff9aa6b8Hodnoceni gearu neni k dispozici.|r' } }
  end
  if not next(craftIndex()) then
    return { { text = '|cff9aa6b8Recepty profesi nejsou k dispozici (chce to aktualni ForeverDB).|r' } }
  end
  local cands = craftCands(L, slot and 15 or 8, 6, slot)
  if craftJob then craftJob.cancel = true end
  local job = { cancel = false }
  craftJob = job
  local res = {}
  local function eval(id, st, eq)
    local pct = safeNum(pc(G.compare, 'item:' .. id, st, nil, eq))
    if pct and pct > (slot and 0.005 or 0.03) then res[#res + 1] = { id = id, pct = pct, sc = safeNum(pc(G.score, st)) or 0 } end
  end
  local function fin(missing)
    table.sort(res, function(a, b) if math.abs(a.pct - b.pct) > 1e-6 then return a.pct > b.pct end
      if math.abs(a.sc - b.sc) > 1e-6 then return a.sc > b.sc end return a.id < b.id end)
    local out = {}
    for k, r in ipairs(res) do
      if k > MAXLIST then break end
      local req = D.item[r.id] and D.item[r.id][3] or 0
      out[#out + 1] = { icon = itemIcon(r.id), title = (slot and '' or ((slotOf(r.id) or '?') .. ': ')) .. itemName(r.id),
        sub = (craftText(r.id, true) or '?') .. (req > L and (' |cffff8855od lvl %d|r'):format(req) or ''),
        right = ('|cff40ff60+%d %%|r'):format(math.floor(r.pct * 100 + 0.5)),
        right2 = ahPrice(r.id) and ('|cffffd100' .. coin(ahPrice(r.id)) .. '|r') or '',
        link = 'item:' .. r.id, open = function() return X.item(r.id) end }
    end
    if #out == 0 then out[1] = { text = '|cff9aa6b8Zadny craft pro tvuj level (+6) by pro tebe nebyl vylepsenim' .. (slot and (' (' .. slot .. ')') or '') .. '.|r' } end
    out[#out + 1] = missText(missing)
    done(out)
  end
  scanItems(job, cands, eval, fin)
  return { { text = ('|cff9aa6b8Hodnotim %d craftu...|r'):format(#cands) } }
end

------------------------------------------------------------------------------------------
-- Blizko: questy k vzeti a rare moby
------------------------------------------------------------------------------------------
function X.nearby()
  local D, out = DB(), {}
  local me = R().playerPos()
  if not me then return { { text = '|cff9aa6b8Pozice neni k dispozici.|r' } } end
  local inLog, L = R().inLogSet(), lvl()
  local qs = {}
  for qid, givers in pairs(D.qg) do
    if questOk(qid, inLog, L, 5) then
      for _, k in ipairs(givers) do
        if R().factionOk(k) then
          local p, d = firstSpot(k, me)
          if p and d < 800 then qs[#qs + 1] = { qid = qid, p = p, d = d, npc = R().npcName(k) } break end
        end
      end
    end
  end
  table.sort(qs, function(a, b) return a.d < b.d end)
  if qs[1] then out[#out + 1] = { head = 'Questy k vzeti' } end
  for i, q in ipairs(qs) do
    if i > 15 then break end
    local info = D.quest[q.qid]
    local v = R().value and R().value(q.qid, false)
    out[#out + 1] = { icon = ICON.quest, title = ('|cff9aa6b8[%d]|r %s'):format(info[2] or 0, info[1]),
      sub = ('%s, %s'):format(q.npc, where(q.p)), right = v and R().valueText(v) or '', right2 = yd(q.d),
      p = q.p, open = function() return X.quest(q.qid) end }
  end
  -- rare moby (rare: { at = { {map, x, y}, ... } })
  if D.rare then
    local rs = {}
    for npc, r in pairs(D.rare) do
      local n = D.npc[npc]
      if n and (n[3] or 0) >= L - 5 and (n[3] or 0) <= L + 5 and type(r.at) == 'table' then
        for _, a in ipairs(r.at) do
          local w = R().world(a[1], a[2], a[3])
          local d = w and R().dist(me, w)
          if d and d < 1500 then rs[#rs + 1] = { name = n[1], lvl = n[3], d = d, p = { map = a[1], x = a[2], y = a[3], w = w } } break end
        end
      end
    end
    table.sort(rs, function(a, b) return a.d < b.d end)
    if #rs > 0 then out[#out + 1] = { head = 'Rare moby pobliz' } end
    for i, r in ipairs(rs) do
      if i > 5 then break end
      out[#out + 1] = { icon = ICON.rare, title = ('|cffff9933%s|r |cff9aa6b8[%d]|r'):format(r.name, r.lvl or 0),
        sub = 'rare - ' .. where(r.p), right2 = yd(r.d), p = r.p }
    end
  end
  if #out == 0 then out[1] = { text = '|cff9aa6b8Nic pobliz.|r' } end
  return out
end

------------------------------------------------------------------------------------------
-- Suroviny: byliny / rudy pobliz podle skillu + kde farmit materialy z planu profese
------------------------------------------------------------------------------------------
local NODES = {
  Mining = { { 'Copper Vein', 1 }, { 'Incendicite Mineral Vein', 65 }, { 'Tin Vein', 65 }, { 'Silver Vein', 75 },
    { 'Lesser Bloodstone Deposit', 75 }, { 'Ooze Covered Silver Vein', 75 }, { 'Iron Deposit', 125 }, { 'Indurium Mineral Vein', 150 },
    { 'Gold Vein', 155 }, { 'Ooze Covered Gold Vein', 155 }, { 'Mithril Deposit', 175 }, { 'Ooze Covered Mithril Deposit', 175 },
    { 'Truesilver Deposit', 230 }, { 'Ooze Covered Truesilver Deposit', 230 }, { 'Dark Iron Deposit', 230 },
    { 'Small Thorium Vein', 245 }, { 'Ooze Covered Thorium Vein', 245 }, { 'Rich Thorium Vein', 275 }, { 'Ooze Covered Rich Thorium Vein', 275 } },
  Herbalism = { { 'Peacebloom', 1 }, { 'Silverleaf', 1 }, { 'Earthroot', 15 }, { 'Mageroyal', 50 }, { 'Briarthorn', 70 },
    { 'Stranglekelp', 85 }, { 'Bruiseweed', 100 }, { 'Wild Steelbloom', 115 }, { 'Grave Moss', 120 }, { 'Kingsblood', 125 },
    { 'Liferoot', 150 }, { 'Fadeleaf', 160 }, { 'Goldthorn', 170 }, { "Khadgar's Whisker", 185 }, { 'Wintersbite', 195 },
    { 'Firebloom', 205 }, { 'Purple Lotus', 210 }, { "Arthas' Tears", 220 }, { 'Sungrass', 230 }, { 'Blindweed', 235 },
    { 'Ghost Mushroom', 245 }, { 'Gromsblood', 250 }, { 'Golden Sansam', 260 }, { 'Dreamfoil', 270 },
    { 'Mountain Silversage', 280 }, { 'Plaguebloom', 285 }, { 'Icecap', 290 }, { 'Black Lotus', 300 } },
}
X.NODES = NODES
local NODEICON = { Mining = 'Interface\\Icons\\Trade_Mining', Herbalism = 'Interface\\Icons\\Trade_Herbalism' }
local objIds, poolIds
local function objByName(name)
  if not objIds then
    objIds = {}
    local want = {}
    for _, l in pairs(NODES) do for _, n in ipairs(l) do want[n[1]] = true end end
    for id, o in pairs(DB().obj or {}) do
      local nm = type(o) == 'table' and o[1] or o
      if type(nm) == 'string' and want[nm] then objIds[nm] = objIds[nm] or {} table.insert(objIds[nm], id) end
    end
  end
  return objIds[name] or {}
end
-- barva sberu jako u receptu: oranzova (jista +1), zluta, zelena, seda
local function nodeColor(sk, req)
  if sk < req then return 'ffff5555', 'malo skillu' end
  if sk < req + 25 then return 'ffff8040', 'oranzova' end
  if sk < req + 50 then return 'ffffff00', 'zluta' end
  if sk < req + 100 then return 'ff40c040', 'zelena' end
  return 'ff9d9d9d', 'seda'
end
-- kde farmit item: moby tveho levelu s nejlepsi sanci (blizsi maji prednost)
X.objByName = objByName
function X.farm(id, me, n)
  local D = DB()
  local dl = D and D.drop[id]
  if not dl then return {} end
  local L, out = lvl(), {}
  for j = 1, #dl - 1, 2 do
    local nd = D.npc[dl[j]]
    local ml = nd and (nd[3] or nd[4]) or 0
    if nd and ml <= L + 2 and ml >= L - 12 and (nd[5] or 0) ~= 1 and R().lootOpen(dl[j]) then
      local key = 'c' .. dl[j]
      local p, d = firstSpot(key, me)
      if p and d < 99999 then
        local ch = dl[j + 1] / 100
        out[#out + 1] = { key = key, name = nd[1], lvl = ml, ch = ch, p = p, d = d, score = ch / (1 + d / 3000) }
      end
    end
  end
  table.sort(out, function(a, b) return a.score > b.score end)
  while #out > (n or 5) do table.remove(out) end
  return out
end
function X.gather()
  local D, out = DB(), {}
  local me = R().playerPos()
  if not me then return { { text = '|cff9aa6b8Pozice neni k dispozici.|r' } } end
  -- 1) materialy z planu profese, ktere chybi
  local pm = ns.db and ns.db.craftPlanMats
  if type(pm) == 'table' then
    local any = false
    for id, m in pairs(pm) do
      local have = safeNum(pc(GetItemCount, id, true)) or 0
      if have < (m.need or 0) and not (ns.MobDB and ns.MobDB.isVendor and ns.MobDB.isVendor(id)) then
        local f = X.farm(id, me, 2)
        if f[1] then
          if not any then out[#out + 1] = { head = 'Farmit pro plan profese' } any = true end
          for _, e in ipairs(f) do
            out[#out + 1] = { icon = itemIcon(id), title = ('%s |cff9aa6b8(chybi %d)|r'):format(itemName(id), m.need - have),
              sub = ('%s [%d] - %.0f %%, %s'):format(e.name, e.lvl, e.ch, where(e.p)), right2 = yd(e.d), p = e.p, spawns = multi(e.key),
              open = function() return X.item(id) end }
          end
        end
      end
    end
  end
  -- 2) byliny / rudy pobliz, ktere umis
  local profs = ns.Gear and ns.Gear.myProfs and ns.Gear.myProfs() or {}
  for _, prof in ipairs({ 'Herbalism', 'Mining' }) do
    local sk = tonumber(profs[prof])
    if sk then
      local rows = {}
      for _, n in ipairs(NODES[prof]) do
        if n[2] <= sk and sk < n[2] + 100 then
          local bp, bd
          for _, oid in ipairs(objByName(n[1])) do
            local p, d = firstSpot('o' .. oid, me)
            if p and (not bd or d < bd) then bp, bd = p, d end
          end
          if bp and bd < 5000 then
            local c, cn = nodeColor(sk, n[2])
            rows[#rows + 1] = { icon = NODEICON[prof], title = ('|c%s%s|r'):format(c, n[1]),
              sub = ('%s %d (mas %d) - %s, %s'):format(prof == 'Mining' and 'Mining' or 'Herbalism', n[2], sk, cn, where(bp)),
              right2 = yd(bd), p = bp, d = bd, req = n[2] }
          end
        end
      end
      -- nejdriv to, co dava skill (vyssi pozadavek), pak blizsi
      table.sort(rows, function(a, b) if a.req ~= b.req then return a.req > b.req end return a.d < b.d end)
      if rows[1] then out[#out + 1] = { head = (prof == 'Mining' and 'Rudy' or 'Byliny') .. (' pobliz (skill %d)'):format(sk) } end
      for i, r in ipairs(rows) do if i > 8 then break end out[#out + 1] = r end
    end
  end
  -- 3) rybareni: hejna ryb, trosky, olejove skvrny pobliz
  local fsk = tonumber(profs.Fishing)
  if fsk or profs.Fishing then
    if not poolIds then
      poolIds = {}
      for id, ob in pairs(DB().obj or {}) do
        local nm = type(ob) == 'table' and ob[1] or ob
        if type(nm) == 'string' and (nm:find(' School$') or nm:find('^School of') or nm:find('Eel Swarm$')
          or nm:find('^Floating Wreckage') or nm:find('^Floating Debris') or nm:find('^Oil Spill')) then
          poolIds[#poolIds + 1] = { id = id, name = nm }
        end
      end
    end
    local rows = {}
    for _, pl in ipairs(poolIds) do
      local p, d = firstSpot('o' .. pl.id, me)
      if p and d < 3000 then rows[#rows + 1] = { name = pl.name, p = p, d = d } end
    end
    table.sort(rows, function(a, b) return a.d < b.d end)
    local seenN = {}
    local shown = 0
    for _, r in ipairs(rows) do
      if not seenN[r.name] and shown < 6 then
        if shown == 0 then out[#out + 1] = { head = ('Rybareni pobliz%s'):format(fsk and (' (skill %d)'):format(fsk) or '') } end
        seenN[r.name] = true shown = shown + 1
        out[#out + 1] = { icon = 'Interface\\Icons\\Trade_Fishing', title = r.name, sub = 'hejno / misto k rybareni - ' .. where(r.p),
          right2 = yd(r.d), p = r.p }
      end
    end
  end
  if #out == 0 then out[1] = { text = '|cff9aa6b8Nic: nemas Herbalism / Mining / Fishing, nebo plan profese nic nepotrebuje (otevri okno profese).|r' } end
  return out
end

------------------------------------------------------------------------------------------
-- Hledani: text (quest / NPC / item), nebo "z:oblast" = questy v oblasti pro tvuj level
------------------------------------------------------------------------------------------
function X.search(text)
  local D, out = DB(), {}
  text = (text or ''):lower():gsub('^%s+', ''):gsub('%s+$', '')
  if #text < 3 then return { { text = '|cff9aa6b8Napis aspon 3 znaky (nebo z:oblast, napr. z:tanaris).|r' } } end
  local me = R().playerPos()
  local L = lvl()
  local zone = text:match('^z:%s*(.+)$')
  if zone then
    local inLog = R().inLogSet()
    for qid, givers in pairs(D.qg) do
      if questOk(qid, inLog, L, 6) then
        for _, k in ipairs(givers) do
          local p = R().factionOk(k) and R().spots(k)[1]
          if p and p.map and R().mapName(p.map):lower():find(zone, 1, true) then
            local info = D.quest[qid]
            local v = R().value and R().value(qid, false)
            out[#out + 1] = { icon = ICON.quest, title = ('|cff9aa6b8[%d]|r %s'):format(info[2] or 0, info[1]),
              sub = ('%s, %s'):format(R().npcName(k), where(p)), right = v and R().valueText(v) or '',
              right2 = me and yd(R().dist(me, p.w)) or '', p = p, lv = info[2] or 0, open = function() return X.quest(qid) end }
            break
          end
        end
      end
    end
    table.sort(out, function(a, b) return (a.lv or 0) < (b.lv or 0) end)
    while #out > 30 do table.remove(out) end
    if #out == 0 then out[1] = { text = '|cff9aa6b8V teto oblasti nejsou questy pro tvuj level.|r' } end
    return out
  end
  local function add(row) if #out < 30 then out[#out + 1] = row end end
  local seen = {}
  for qid, info in pairs(D.quest) do
    if #out >= 10 then break end
    local g = D.qg[qid] and D.qg[qid][1]
    if info[1] and info[1]:lower():find(text, 1, true) and not seen[info[1] .. tostring(g)] then
      seen[info[1] .. tostring(g)] = true
      local p, d = nil, nil
      if g then p, d = firstSpot(g, me) end
      add({ icon = ICON.quest, title = ('|cff9aa6b8[%d]|r %s'):format(info[2] or 0, info[1]),
        sub = ('quest - %s%s'):format(g and R().npcName(g) or 'neznamy zadavatel', p and (', ' .. where(p)) or ''),
        right2 = yd(d), p = p, open = function() return X.quest(qid) end })
    end
  end
  local nn = 0
  for id, n in pairs(D.npc) do
    if nn >= 10 then break end
    if n[1] and n[1]:lower():find(text, 1, true) and not n[1]:find('UNUSED') then
      local p, d, wt = locate('c' .. id, me)
      do
        nn = nn + 1
        add({ icon = ICON.npc, title = ('|cff66ccff%s|r |cff9aa6b8[%s]|r'):format(n[1], n[3] or '?'),
          sub = ('NPC%s - %s'):format(n[2] and (' <' .. n[2] .. '>') or '', wt), right2 = yd(d), p = p,
          open = function() return X.npc(id) end })
      end
    end
  end
  -- objekty (moonwell, kovadlina, vyhen, truhla...): kazdy vyskyt zvlast, nejblizsi nahore
  do
    local spots = {}
    for id, o in pairs(D.obj or {}) do
      local nm = type(o) == 'table' and o[1] or o
      if type(nm) == 'string' and nm:lower():find(text, 1, true) and not nm:find('DND') and not nm:find('Spell Focus') then
        for _, sp in ipairs(R().spots('o' .. id)) do
          local dup = false
          for _, e in ipairs(spots) do if e.nm == nm and R().dist(e.p.w, sp.w) < 40 then dup = true break end end
          if not dup then spots[#spots + 1] = { nm = nm, p = sp, d = me and R().dist(me, sp.w) or 99999 } end
        end
      end
    end
    table.sort(spots, function(a, b) return a.d < b.d end)
    for k, e in ipairs(spots) do
      if k > 15 then break end
      -- obycejna "Moonwell" je spell focus: u ni jde craftit (Mooncloth apod.)
      local tag = (e.nm == 'Moonwell') and ' |cff66ccff(lze u ni craftit)|r' or ''
      out[#out + 1] = { icon = 'Interface\\Icons\\INV_Misc_Gear_01', title = '|cffffd200' .. e.nm .. '|r' .. tag,
        sub = 'objekt - ' .. where(e.p), right2 = yd(e.d < 99999 and e.d or nil), p = e.p,
        tip = 'Pravy klik = sipka, Shift+klik = ukazat na mape.' }
    end
  end
  local ni = 0
  for id, it in pairs(D.item) do
    if ni >= 10 then break end
    if it[1] and it[1]:lower():find(text, 1, true) then
      ni = ni + 1
      local dl = D.drop[id]
      local src, p, d, wt = 'item', nil, nil, nil
      if dl then
        local key = 'c' .. dl[1]
        p, d, wt = locate(key, me)
        src = ('pada z %s (%.1f %%)'):format(R().npcName(key), (dl[2] or 0) / 100)
      elseif D.vend and D.vend[id] then src = 'koupis u vendora' end
      add({ icon = itemIcon(id), title = itemName(id), sub = src .. (wt and (', ' .. wt) or ''), right2 = yd(d), p = p, link = 'item:' .. id,
        open = function() return X.item(id) end })
    end
  end
  if #out == 0 then out[1] = { text = '|cff9aa6b8Nic nenalezeno.|r' } end
  return out
end

------------------------------------------------------------------------------------------
-- Detaily (klik na vysledek): oblast -> questy, quest -> detail, item -> zdroje
------------------------------------------------------------------------------------------
local function qrow(qid, me, extra)
  local D = DB()
  local info = D.quest[qid]
  if not info then return nil end
  local g, p, d = nil, nil, nil
  for _, k in ipairs(D.qg[qid] or {}) do if R().factionOk(k) then g = k break end end
  if g then p, d = firstSpot(g, me) end
  local v = R().value and R().value(qid, false)
  local st = R().done(qid) and ' |cff40ff60(hotovo)|r' or (R().inLogSet()[qid] and ' |cff66ccff(v logu)|r' or '')
  if R().isPvP and R().isPvP(qid) then st = st .. ' |cffff5555PvP|r' end
  if R().classIcon then local ci = R().classIcon(qid, 12) if ci ~= '' then st = ' ' .. ci .. st end end
  return { icon = ICON.quest, title = ('|cff9aa6b8[%d]|r %s%s'):format(info[2] or 0, info[1] or ('#' .. qid), st),
    sub = (extra and (extra .. ' - ') or '') .. (g and (R().npcName(g) .. (p and (', ' .. where(p)) or '')) or 'neznamy zadavatel'),
    right = v and R().valueText(v) or '', right2 = yd(d), p = p, link = 'quest:' .. qid, open = function() return X.quest(qid) end }
end

X.qrow = qrow

------------------------------------------------------------------------------------------
-- Dungeony (data z addonu DungeonJournal, pokud je nainstalovany): prehled, detail, loot bossu
------------------------------------------------------------------------------------------
local QPAL = { [0] = 'ff9d9d9d', 'ffffffff', 'ff1eff00', 'ff0070dd', 'ffa335ee', 'ffff8000' }
local evalCache = {}
-- vylepseni itemu pro tebe (podle vah gearu): pct nebo nil (neznamo / neumis nosit)
local function evalItem(id)
  local c = evalCache[id]
  if c and GetTime() - c.at < 60 then return c.pct end
  local G = ns.Gear
  local pct
  if G and G.parse and G.compare and C_TooltipInfo and C_TooltipInfo.GetItemByID then
    local st, blocked = G.parse(pc(C_TooltipInfo.GetItemByID, id))
    if st and not blocked then pct = safeNum(pc(G.compare, 'item:' .. id, st)) end
  end
  evalCache[id] = { pct = pct, at = GetTime() }
  return pct
end
local function pctText(pct)
  if not pct then return '' end
  if pct > 0.02 then return ('|cff40ff60+%d %%|r'):format(math.floor(pct * 100 + 0.5)) end
  if pct < -0.02 then return ('|cffff6060%d %%|r'):format(math.floor(pct * 100 + 0.5)) end
  return '|cff9aa6b8=|r'
end
X.evalItem, X.pctText, X.itemIcon, X.itemName = evalItem, pctText, itemIcon, itemName   -- pro ClassQuests
local function myFaction() return safe(pc(UnitFactionGroup, 'player')) end
local function myClass() local _, c = pc(UnitClass, 'player') return safe(c) end
-- stav questu z DungeonJournal: 'done' / 'log' / 'ok' / 'low' / nil (neni pro tebe)
local function fdjQuestState(q, L)
  if type(q) ~= 'table' or not q.id or q.unavailable then return nil end
  if q.faction and q.faction ~= 'Both' and q.faction ~= myFaction() then return nil end
  if type(q.classOnly) == 'table' then
    local me, ok = myClass(), false
    for _, c in ipairs(q.classOnly) do if c == me then ok = true end end
    if not ok then return nil end
  end
  if R().done(q.id) then return 'done' end
  if R().inLogSet()[q.id] then return 'log' end
  if (tonumber(q.requires) or 1) > L then return 'low' end
  return 'ok'
end
local function fdjOrder()
  local F = R().FDJ and R().FDJ()
  if not (F and type(F.DB) == 'table') then return nil end
  local list, seen = {}, {}
  for _, n in ipairs(type(F.ORDER) == 'table' and F.ORDER or {}) do
    local d = F.DB[n]
    if type(d) == 'table' and not d.questChainPage and not seen[n] then list[#list + 1] = n seen[n] = true end
  end
  for n, d in pairs(F.DB) do if type(d) == 'table' and not d.questChainPage and not seen[n] then list[#list + 1] = n seen[n] = true end end
  return list, F
end
-- raids = true: jen raidy (vlastni zalozka), jinak jen dungeony
function X.dungeons(raids)
  local list, F = fdjOrder()
  if not list then
    return { { text = '|cff9aa6b8Prehled dungeonu potrebuje addon DungeonJournal (ExehnTV) - nainstaluj ho a bude tady popis, vchod, bossove, loot a questy kazdeho dungeonu.|r' } }
  end
  local L, me = lvl(), R().playerPos()
  local rows = {}
  for _, n in ipairs(list) do
    local d = F.DB[n]
    local lo, hi = R().fdjLevels(d)
    local nq, nlog, ndone = 0, 0, 0
    for _, q in ipairs(type(d.quests) == 'table' and d.quests or {}) do
      local st = fdjQuestState(q, L)
      if st == 'ok' then nq = nq + 1 elseif st == 'log' then nlog = nlog + 1 elseif st == 'done' then ndone = ndone + 1 end
    end
    local p = R().fdjPt(d.entrance)
    local dd = p and me and R().dist(me, p.w)
    local fit = lo and hi and L >= lo - 2 and L <= hi + 1
    local col = not lo and 'ffffffff' or (L < lo - 2 and 'ffff5555' or (L > hi + 3 and 'ff808080' or (fit and 'ff40ff60' or 'ffffd200')))
    local qtxt = {}
    if nlog > 0 then qtxt[#qtxt + 1] = ('|cff66ccff%d v logu|r'):format(nlog) end
    if nq > 0 then qtxt[#qtxt + 1] = ('%d k vzeti'):format(nq) end
    if ndone > 0 then qtxt[#qtxt + 1] = ('|cff808080%d hotovo|r'):format(ndone) end
    rows[#rows + 1] = { n = n, lo = lo or 0, fit = fit, raid = d.raidPage and true or false, row = {
      icon = d.icon or 'Interface\\Icons\\INV_Misc_Bone_HumanSkull_01',
      title = ('|c%s%s|r |cff9aa6b8[%s]|r'):format(col, n, d.level or '?'),
      sub = (d.location or '') .. (#qtxt > 0 and (' - questy: ' .. table.concat(qtxt, ', ')) or ''),
      right2 = yd(dd), p = p, tip = d.description, art = X.dungeonArt(n), open = function() return X.dungeon(n) end } }
  end
  -- nahore dungeony pro tvuj level, pak podle levelu
  -- raidy zvlast na konci
  table.sort(rows, function(a, b)
    if a.raid ~= b.raid then return b.raid end
    if a.fit ~= b.fit then return a.fit and true or false end
    return a.lo < b.lo
  end)
  local out = {}
  local head
  for _, r in ipairs(rows) do
    if r.raid == (raids and true or false) then
    local h = r.raid and 'Raidy' or (r.fit and 'Dungeony pro tvuj level' or 'Ostatni dungeony')
    if h ~= head then out[#out + 1] = { head = h } head = h end
    out[#out + 1] = r.row
    end
  end
  if #out == 0 then out[1] = { text = raids and '|cff9aa6b8DungeonJournal nezna zadne raidy.|r' or '|cff9aa6b8Zadne dungeony.|r' } end
  return out
end
function X.dungeon(n)
  local F = R().FDJ and R().FDJ()
  local d = F and type(F.DB) == 'table' and F.DB[n]
  if type(d) ~= 'table' then return { { text = '|cff9aa6b8Dungeon neni v DungeonJournal.|r' } }, n end
  local L, me = lvl(), R().playerPos()
  local out = {}
  out[1] = { hero = true, icon = d.icon or 'Interface\\Icons\\INV_Misc_Bone_HumanSkull_01', title = '|cffffd200' .. n .. '|r',
    sub = ('level %s - %s'):format(d.level or '?', d.location or '?'), tip = d.description, art = X.dungeonArt(n) }
  if type(d.description) == 'string' and d.description ~= '' then
    out[#out + 1] = { text = d.description }
  end
  local p = R().fdjPt(d.entrance)
  if p then
    out[#out + 1] = { icon = 'Interface\\Icons\\INV_Misc_Map_01', title = (type(d.entrance) == 'table' and d.entrance.label) or 'Vchod',
      sub = where(p) .. ((type(d.entrance) == 'table' and d.entrance.detail and d.entrance.detail ~= '') and (' - ' .. d.entrance.detail) or ''),
      right2 = yd(me and R().dist(me, p.w)), p = p }
  end
  if type(d.attunement) == 'string' then out[#out + 1] = { text = '|cffffcc00Pristup: ' .. d.attunement .. '|r' } end
  -- questy: v logu, k vzeti, pozdeji, hotove
  local qs = {}
  for _, q in ipairs(type(d.quests) == 'table' and d.quests or {}) do
    local st = fdjQuestState(q, L)
    if st and not q.hideFromMainList then qs[#qs + 1] = { q = q, st = st } end
  end
  local ORD = { log = 1, ok = 2, low = 3, done = 4 }
  table.sort(qs, function(a, b) if a.st ~= b.st then return ORD[a.st] < ORD[b.st] end return (a.q.level or 0) < (b.q.level or 0) end)
  if #qs > 0 then
    out[#out + 1] = { head = ('Questy (%d)'):format(#qs) }
    local STX = { log = ' |cff66ccff(v logu)|r', ok = '', low = ' |cffff8855(od lvl %d)|r', done = ' |cff40ff60(hotovo)|r' }
    for _, e in ipairs(qs) do
      local q = e.q
      local stx = e.st == 'low' and STX.low:format(tonumber(q.requires) or 0) or STX[e.st]
      local qp = R().fdjPoint(q.id, 'start')
      local tipt = (q.objective or '') .. (q.warning and ('\n|cffffcc00' .. q.warning .. '|r') or '') .. (q.rewards and ('\n|cff9aa6b8' .. q.rewards .. '|r') or '')
      local inDB = DB().quest[q.id]
      local xp = tonumber(q.liveXPFallback)
      out[#out + 1] = { icon = q.startsInDungeon and 'Interface\\GossipFrame\\AvailableQuestIcon' or ICON.quest,
        title = ('|cff9aa6b8[%d]|r %s%s'):format(tonumber(q.level) or 0, q.name or ('#' .. q.id), stx),
        sub = 'vzit: ' .. (q.pickup or '?'), right = xp and xp > 0 and ('|cffffd200%d XP|r'):format(xp) or '',
        right2 = yd(qp and me and R().dist(me, qp.w)), p = qp, tip = tipt, link = 'quest:' .. q.id,
        open = inDB and function() return X.quest(q.id) end or nil }
    end
  end
  -- bossove: level, co pada, kolik je pro tebe vylepseni
  if type(d.bosses) == 'table' and #d.bosses > 0 then
    out[#out + 1] = { head = ('Bossove (%d)'):format(#d.bosses) }
    local lv = type(F.BOSS_LEVELS) == 'table' and F.BOSS_LEVELS[n] or {}
    for bi, b in ipairs(d.bosses) do
      local nup, best = 0, nil
      for _, it in ipairs(type(b.loot) == 'table' and b.loot or {}) do
        local pct = tonumber(it[1]) and evalItem(tonumber(it[1]))
        if pct and pct > 0.02 then nup = nup + 1 if not best or pct > best then best = pct end end
      end
      local bl = lv[b.name]
      out[#out + 1] = { icon = 'Interface\\Icons\\INV_Misc_Bone_HumanSkull_01',
        title = (b.name or '?') .. (bl and (' |cff9aa6b8[' .. bl .. ']|r') or ''),
        sub = ('%d itemu%s'):format(type(b.loot) == 'table' and #b.loot or 0, nup > 0 and (', |cff40ff60%d vylepseni|r'):format(nup) or ''),
        right = best and pctText(best) or '', tip = b.description, portrait = bossDisplay(b), open = function() return X.dungeonBoss(n, bi) end }
    end
  end
  return out, n
end
function X.dungeonBoss(n, bi)
  local F = R().FDJ and R().FDJ()
  local d = F and F.DB and F.DB[n]
  local b = type(d) == 'table' and type(d.bosses) == 'table' and d.bosses[bi]
  if type(b) ~= 'table' then return { { text = '|cff9aa6b8Boss nenalezen.|r' } }, '?' end
  local out = {}
  out[1] = { hero = true, icon = 'Interface\\Icons\\INV_Misc_Bone_HumanSkull_01', title = '|cffffd200' .. (b.name or '?') .. '|r', sub = n, tip = b.description,
    portrait = bossDisplay(b), art = X.dungeonArt(n) }
  if type(b.description) == 'string' and b.description ~= '' then
    out[#out + 1] = { icon = 'Interface\\Icons\\INV_Misc_Book_09', title = b.description, sub = 'o bossovi (najed mysi = cely text)' }
  end
  local items = {}
  for _, it in ipairs(type(b.loot) == 'table' and b.loot or {}) do
    local id = tonumber(it[1])
    if id then
      if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
      items[#items + 1] = { id = id, name = it[2], slot = it[3], q = tonumber(it[4]) or 1, pct = evalItem(id) }
    end
  end
  -- shared loot (stejne itemy u vic bossu)
  local sh = F.GetBossSharedLoot and select(2, pcall(F.GetBossSharedLoot, n, b))
  local have = {}
  for _, e in ipairs(items) do have[e.id] = true end
  for _, it in ipairs(type(sh) == 'table' and sh or {}) do
    local id = type(it) == 'table' and tonumber(it[1])
    if id and not have[id] then have[id] = true items[#items + 1] = { id = id, name = it[2], slot = it[3], q = tonumber(it[4]) or 1, pct = evalItem(id), shared = true } end
  end
  table.sort(items, function(a, c) return (a.pct or -9) > (c.pct or -9) end)
  out[#out + 1] = { head = ('Loot (%d) - serazeno podle vylepseni pro tebe'):format(#items), style = 'loot' }
  for _, e in ipairs(items) do
    out[#out + 1] = { icon = itemIcon(e.id), title = ('|c%s%s|r'):format(QPAL[e.q] or 'ffffffff', e.name or ('#' .. e.id)),
      sub = (e.slot or '') .. (e.shared and ' - |cff9aa6b8sdileny loot|r' or ''), right = pctText(e.pct),
      link = 'item:' .. e.id, open = function() return X.item(e.id) end }
  end
  return out, b.name
end

function X.zone(map)
  local D, out = DB(), {}
  local me = R().playerPos()
  local inLog, L = R().inLogSet(), lvl()
  for qid, givers in pairs(D.qg) do
    if questOk(qid, inLog, L, 6) then
      for _, k in ipairs(givers) do
        if R().factionOk(k) then
          local hit
          for _, sp in ipairs(R().spots(k)) do if sp.map == map then hit = true break end end
          if hit then
            local r = qrow(qid, me)
            if r then r.lv = D.quest[qid][2] or 0 out[#out + 1] = r end
          end
          break
        end
      end
    end
  end
  table.sort(out, function(a, b) return a.lv < b.lv end)
  while #out > 29 do table.remove(out) end
  if #out == 0 then out[1] = { text = '|cff9aa6b8V teto oblasti nejsou questy pro tvuj level.|r' } end
  return out, R().mapName(map)
end

-- quest -> itemy z odmeny (inverzni index k D.rew: item -> {questy})
local rewIdx
local function rewards(qid)
  if not rewIdx then
    rewIdx = {}
    for it, qs in pairs(DB().rew or {}) do
      for _, q in ipairs(qs) do rewIdx[q] = rewIdx[q] or {} table.insert(rewIdx[q], it) end
    end
  end
  return rewIdx[qid] or {}
end
local function gearPct(id)
  local G = ns.Gear
  if not (G and G.parse and G.compare and C_TooltipInfo and C_TooltipInfo.GetItemByID) then return nil end
  local st, blocked = G.parse(pc(C_TooltipInfo.GetItemByID, id))
  if not st or blocked then return nil end
  return safeNum(pc(G.compare, 'item:' .. id, st))
end
local function itemRow(id, sub, me)
  local pct = gearPct(id)
  return { icon = itemIcon(id), title = itemName(id), sub = sub,
    right = pct and pct > 0.03 and ('|cff40ff60+%d %%|r'):format(math.floor(pct * 100 + 0.5)) or '',
    link = 'item:' .. id, open = function() return X.item(id) end }
end
local function spotRow0(icon, key, me, label)
  local p, d = firstSpot(key, me)
  if p then return { icon = icon, title = R().npcName(key), sub = label .. ' - ' .. where(p), right2 = yd(d), p = p, spawns = multi(key) } end
  local ins = R().instance and R().instance(key)
  if ins then
    local ed = ins.p and me and R().dist(me, ins.p.w)
    return { icon = icon, title = R().npcName(key), sub = label .. ' - |cffff9933' .. R().instLabel(ins.full or ins.name) .. '|r' .. (ins.p and (' (vchod: ' .. where(ins.p) .. ')') or ''),
      right2 = ed and ed < 99999 and ('vchod ' .. yd(ed)) or '', p = ins.p, tip = ins.p and 'Klik = sipka ke vchodu do dungeonu.' or nil }
  end
  return { icon = icon, title = R().npcName(key), sub = label .. ' - ' .. unknown(key), p = nil }
end
local function spotRow(icon, key, me, label)
  local row = spotRow0(icon, key, me, label)
  local id = key:sub(1, 1) == 'c' and tonumber(key:sub(2))
  if id then row.open = function() return X.npc(id) end row.portrait = X.npcDisplay(id) end
  return row
end

X.itemRow, X.spotRow = itemRow, spotRow   -- pro Calendar (svatky)

-- inverzni indexy retezu: [q] = questy, ktere q odemkne (x[3] predpoklad, x[7] dalsi krok); [q] = predchozi krok
local unl, prev
local function chainIdx()
  if unl then return end
  unl, prev = {}, {}
  local D = DB()
  local function add(t, k, v)
    local l = t[k] if not l then l = {} t[k] = l end
    for _, e in ipairs(l) do if e == v then return end end
    l[#l + 1] = v
  end
  for q, x in pairs(D.qx) do
    if type(x) == 'table' then
      for _, p in ipairs(type(x[3]) == 'table' and x[3] or {}) do add(unl, p, q) end
      if x[7] and D.quest[x[7]] then add(unl, q, x[7]) add(prev, x[7], q) end
    end
  end
end
local function forMe(q)
  if R().classOk and not R().classOk(q) then return false end   -- i rasa (questy druhe frakce)
  for _, k in ipairs(DB().qg[q] or {}) do if R().factionOk(k) then return true end end
  return not DB().qg[q]
end
function X.quest(qid)
  local D, out = DB(), {}
  local info = D.quest[qid]
  if not info then return { { text = '|cff9aa6b8Quest neni v databazi.|r' } }, '?' end
  local me = R().playerPos()
  local x = type(D.qx[qid]) == 'table' and D.qx[qid] or {}
  local inLogSet = R().inLogSet()
  local v = R().value(qid, inLogSet[qid] or false)
  local function state(q)
    if R().done(q) then return '|cff40ff60hotovo|r' end
    if inLogSet[q] then return '|cff66ccffv logu|r' end
    return nil
  end
  local function giverOf(q)
    for _, k in ipairs(D.qg[q] or {}) do if R().factionOk(k) then return k end end
  end
  local function enderOf(q)
    for _, k in ipairs(D.qe[q] or {}) do if R().factionOk(k) then return k end end
  end
  local st = state(qid)
  local dname = R().dungeonOf and R().dungeonOf(qid)
  out[#out + 1] = { hero = true, icon = ICON.quest, title = ('|cffffd200%s|r'):format(info[1]),
    sub = ('level %d, od levelu %d%s%s%s'):format(info[2] or 0, info[3] or 1, st and (' - ' .. st) or '',
      R().isRepeatable and R().isRepeatable(qid) and ' - |cff4da6ffopakovatelny|r' or '',
      dname and (' - |cffff9933' .. R().instLabel(dname) .. '|r') or ''),
    right = v and R().valueText(v) or '', link = 'quest:' .. qid, tip = v and R().valueTip(v) or nil }

  -- popis questu celym textem nahore (DungeonJournal, jinak cil z ForeverDB)
  local ftxt = R().fdjText and R().fdjText(qid)
  local desc = ftxt and ftxt:gsub('\n', ' ') or X.questGoal(qid)
  if desc then out[#out + 1] = { text = '|cffffd200' .. (ftxt and 'Popis' or 'Cil') .. ':|r ' .. desc } end
  -- 1) POSTUP: vzit -> splnit -> odevzdat
  out[#out + 1] = { head = 'Postup', style = 'steps' }
  local g = giverOf(qid)
  if g then out[#out + 1] = spotRow(ICON.give, g, me, '1. vzit quest')
  else
    local fp = R().fdjPoint and R().fdjPoint(qid, 'start')
    if fp then out[#out + 1] = { icon = ICON.give, title = fp.label or 'zacatek questu', sub = '1. vzit quest - ' .. where(fp), p = fp,
      right2 = yd(me and R().dist(me, fp.w)) } end
  end
  local mobs, items = type(x[8]) == 'table' and x[8] or {}, type(x[10]) == 'table' and x[10] or {}
  local any = false
  for _, nid in ipairs(mobs) do
    if D.npc[nid] then any = true out[#out + 1] = spotRow(ICON.rare, 'c' .. nid, me, '2. zabit') end
  end
  for _, iid in ipairs(items) do
    if D.item[iid] then
      any = true
      local src = '2. ziskat'
      local dl = D.drop[iid]
      if dl then
        local bn, bc = nil, 0
        for j2 = 1, #dl - 1, 2 do if (dl[j2 + 1] or 0) > bc then bn, bc = dl[j2], dl[j2 + 1] end end
        if bn then src = ('2. ziskat - pada z %s (%.0f %%)'):format(R().npcName('c' .. bn), bc / 100) end
      elseif D.odrop and D.odrop[iid] then src = '2. ziskat - sebrat (objekt)'
      elseif D.rew and D.rew[iid] then src = '2. ziskat - odmena jineho questu' end
      out[#out + 1] = itemRow(iid, src, me)
    end
  end
  local op, od = R().objective(qid, me)
  if op and (any or not enderOf(qid)) then out[#out + 1] = { icon = ICON.zone, title = 'Misto plneni', sub = '2. ' .. where(op), right2 = yd(od), p = op } end
  local e = enderOf(qid)
  if e then
    local same = e == g
    out[#out + 1] = spotRow('Interface\\GossipFrame\\ActiveQuestIcon', e, me, (any and '3.' or '2.') .. (same and ' odevzdat (tamtez)' or ' odevzdat'))
  end

  -- 2) RETEZ: vsechny kroky (predchozi + tento + dalsi), u kazdeho odkud -> kam a stav
  chainIdx()
  -- krok retezu: x[7] (dalsi), nebo quest s predpokladem = tento, ktery se bere tam, kde se tento odevzdava
  local function sameSpot(a, b)
    for _, k1 in ipairs(D.qe[a] or {}) do for _, k2 in ipairs(D.qg[b] or {}) do if k1 == k2 then return true end end end
  end
  local function nextOf(q)
    local cx = D.qx[q]
    local n7 = type(cx) == 'table' and cx[7]
    if n7 and D.quest[n7] and forMe(n7) then return n7 end
    for _, u in ipairs(unl[q] or {}) do if forMe(u) and sameSpot(q, u) then return u end end
  end
  local function prevOf1(q)
    for _, p2 in ipairs(prev[q] or {}) do if forMe(p2) then return p2 end end
    local cx = D.qx[q]
    for _, p2 in ipairs(type(cx) == 'table' and type(cx[3]) == 'table' and cx[3] or {}) do
      if D.quest[p2] and forMe(p2) and sameSpot(p2, q) then return p2 end
    end
  end
  local back, seenB, cur = {}, { [qid] = true }, qid
  for _ = 1, 10 do
    local pv = prevOf1(cur)
    if not pv or seenB[pv] then break end
    table.insert(back, 1, pv) seenB[pv] = true cur = pv
  end
  local chain = {}
  for _, q in ipairs(back) do chain[#chain + 1] = q end
  chain[#chain + 1] = qid
  local seenF, nx = { [qid] = true }, nextOf(qid)
  while nx and D.quest[nx] and not seenF[nx] and #chain < 15 do
    chain[#chain + 1] = nx seenF[nx] = true
    nx = nextOf(nx)
  end
  if #chain > 1 then
    local sum, left, unknown = 0, 0, 0
    local function chainVal(q) return R().value and R().value(q, inLogSet[q] or false) end   -- v logu presne XP ze hry
    for _, q in ipairs(chain) do
      local qv = chainVal(q)
      local xp = (qv and qv.xp) or (R().dbXP and R().dbXP(q))
      if not xp then unknown = unknown + 1 end
      sum = sum + (xp or 0)
      if not R().done(q) then left = left + (xp or 0) end
    end
    -- chybejici XP v datech neni nula: rict to
    local xpt = unknown == #chain and 'XP nezname'
      or ('zbyva \226\137\136%d XP z %d%s'):format(left, sum, unknown > 0 and (', u %d kroku XP nezname'):format(unknown) or '')
    out[#out + 1] = { head = ('Retez: %d kroku  |cff9aa6b8(%s)|r'):format(#chain, xpt), style = 'chain' }
    for i2, q in ipairs(chain) do
      local qi = D.quest[q]
      local gk, ek = giverOf(q), enderOf(q)
      local route = (gk and R().npcName(gk) or '?') .. ((ek and ek ~= gk) and (' -> ' .. R().npcName(ek)) or '')
      local s2 = q == qid and '|cffffd200<- tento|r' or state(q) or '|cff9aa6b8dalsi|r'
      local tag = R().questTag and R().questTag(q)
      local tg = (tag == 'dungeon' or tag == 'raid') and (' |cffff9933' .. tag .. '|r') or (tag == 'elite' and ' |cffff9933elitni|r' or '')
      local qv = chainVal(q)
      local rt = qv and R().valueText(qv) or ''
      if not (qv and qv.xp) and not R().maxLevel() then rt = '|cff888888XP ?|r' .. (rt ~= '' and ' ' .. rt or '') end
      local gp, gd = gk and firstSpot(gk, me)
      out[#out + 1] = { icon = ICON.quest, title = ('%d. %s%s'):format(i2, q == qid and ('|cffffd200' .. (qi and qi[1] or '?') .. '|r') or (qi and qi[1] or '?'), tg),
        sub = route .. '  ' .. s2, right = rt, right2 = yd(gd), p = gp, link = 'quest:' .. q,
        cur = q == qid, open = q ~= qid and function() return X.quest(q) end or nil }
    end
    -- odmena na konci retezu
    local last = chain[#chain]
    if last ~= qid then
      local lr = D.qrw[last]
      local fin = {}
      if type(lr) == 'table' then for _, k in ipairs({ 3, 4 }) do if type(lr[k]) == 'table' then for _, iid in ipairs(lr[k]) do fin[#fin + 1] = iid end end end end
      if fin[1] then out[#out + 1] = { head = 'Odmena na konci retezu', style = 'loot' } end
      for i3, iid in ipairs(fin) do if i3 > 4 then break end out[#out + 1] = itemRow(iid, 'odmena na konci retezu', me) end
    end
  end

  -- 3) ODMENY tohoto questu
  local rw = {}
  local qr = D.qrw[qid]
  if type(qr) == 'table' then for _, k in ipairs({ 3, 4 }) do if type(qr[k]) == 'table' then for _, iid in ipairs(qr[k]) do rw[#rw + 1] = iid end end end end
  if not rw[1] then rw = rewards(qid) end
  local fac = type(x[15]) == 'table' and x[15]
  if #rw > 0 or fac then out[#out + 1] = { head = 'Odmeny', style = 'loot' } end
  for _, id in ipairs(rw) do out[#out + 1] = itemRow(id, (type(qr) == 'table' and type(qr[3]) == 'table') and 'na vyber' or 'odmena', me) end
  if fac and fac[1] then
    local get = GetFactionInfoByID or (C_Reputation and C_Reputation.GetFactionDataByID)
    local fi = get and pc(get, fac[1])
    local fname = type(fi) == 'table' and safe(fi.name) or (type(fi) == 'string' and fi) or (D.rfac and D.rfac[fac[1]]) or ('frakce ' .. fac[1])
    out[#out + 1] = { icon = 'Interface\\Icons\\INV_Misc_Note_02', title = fname, sub = 'reputace', right = ('|cff66ccff+%d|r'):format(fac[2] or 0) }
  end

  -- 4) ODEMKNE: questy mimo retez, ktere tenhle zpristupni
  local inChain = {}
  for _, q in ipairs(chain) do inChain[q] = true end
  local opens = {}
  for _, q in ipairs(X.unlocks(qid)) do if not inChain[q] then opens[#opens + 1] = q end end
  if #opens > 0 then
    out[#out + 1] = { head = 'Odemkne i' }
    for i2, q in ipairs(opens) do if i2 > 8 then break end local r = qrow(q, me) if r then out[#out + 1] = r end end
  end
  -- predpoklady mimo retez
  local pre = {}
  local seenPre = {}
  for _, q in ipairs(type(x[3]) == 'table' and x[3] or {}) do if not inChain[q] then pre[#pre + 1] = q seenPre[q] = true end end
  -- DungeonJournal: predchozi questy (hlavne dungeonove retezy)
  local fc = R().fdjChain and R().fdjChain(qid)
  for _, st in ipairs(fc or {}) do
    local q = type(st) == 'table' and tonumber(st.id)
    if q and q ~= qid and not inChain[q] and not seenPre[q] and D.quest[q] then pre[#pre + 1] = q seenPre[q] = true end
  end
  if #pre > 0 then
    out[#out + 1] = { head = 'Nejdriv musis mit hotove' }
    for _, q in ipairs(pre) do local r = qrow(q, me) if r then out[#out + 1] = r end end
  end
  return out, info[1]
end

function X.unlocks(q)
  chainIdx()
  local out = {}
  for _, v in ipairs(unl[q] or {}) do if forMe(v) then out[#out + 1] = v end end
  table.sort(out, function(a, b) return ((DB().quest[a] or {})[2] or 0) < ((DB().quest[b] or {})[2] or 0) end)
  return out
end
function X.prevOf(q)
  chainIdx()
  local out = {}
  for _, v in ipairs(prev[q] or {}) do if forMe(v) then out[#out + 1] = v end end
  return out
end

-- Moje questy: log (hotove nahore), kam jit, XP
function X.active()
  local D, out = DB(), {}
  local QL = C_QuestLog
  if not (QL and QL.GetNumQuestLogEntries) then return { { text = '|cff9aa6b8Quest log neni k dispozici.|r' } } end
  local me = R().playerPos()
  local list = {}
  for i = 1, safeNum(pc(QL.GetNumQuestLogEntries)) or 0 do
    local info = pc(QL.GetInfo, i)
    local id = type(info) == 'table' and not info.isHeader and not info.isHidden and safeNum(info.questID)
    if id then
      local comp = QL.IsComplete and safeBool(pc(QL.IsComplete, id)) == true
      local p, d, k
      if comp then p, d, k = R().nearest(D.qe[id] or {}, me) else p, d = R().objective(id, me) end
      local v = R().value(id, true)
      local where2 = p and where(p) or '?'
      list[#list + 1] = { icon = comp and 'Interface\\GossipFrame\\ActiveQuestIcon' or ICON.quest,
        title = ('|cff9aa6b8[%d]|r %s'):format(safeNum(info.level) or (D.quest[id] and D.quest[id][2]) or 0, safe(info.title) or (D.quest[id] and D.quest[id][1]) or ('#' .. id)),
        sub = comp and ('|cff40ff60hotovo|r - odevzdat u %s, %s'):format(k and R().npcName(k) or '?', where2) or ('plnit - ' .. where2),
        right = v and R().valueText(v) or '', right2 = yd(d), p = p, comp = comp, d = d or 99999, link = 'quest:' .. id,
        open = function() return X.quest(id) end }
    end
  end
  table.sort(list, function(a, b) if a.comp ~= b.comp then return a.comp end return a.d < b.d end)
  local nc = 0 for _, r in ipairs(list) do if r.comp then nc = nc + 1 end end
  if nc > 0 then out[#out + 1] = { head = ('Hotove - odevzdat (%d)'):format(nc) } end
  for i, r in ipairs(list) do
    if i == nc + 1 then out[#out + 1] = { head = ('Rozpracovane (%d)'):format(#list - nc) } end
    out[#out + 1] = r
  end
  if #list == 0 then out[1] = { text = '|cff9aa6b8Quest log je prazdny.|r' } end
  return out
end

-- alt = { id, pct, better }: vyrobitelna alternativa ze seznamu Dropy (ukaze se v detailu)
function X.item(id, alt)
  local D, out = DB(), {}
  local it = D.item[id]
  local fe, fp = fdjSrc(id)
  local me = R().playerPos()
  if not it then
    if not fe then return { { text = '|cff9aa6b8Item neni v databazi.|r' } }, '?' end
    out[1] = { hero = true, icon = itemIcon(id), title = ('|c%s%s|r'):format(QCOL[fe.q or 1] or 'ffffffff', fe.name or ('#' .. id)),
      sub = fe.slot or 'item', link = 'item:' .. id }
  else
    local r = itemRow(id, (it[3] and it[3] > 1) and ('vyzaduje level %d'):format(it[3]) or ((it[2] or 1) >= 2 and 'vybaveni' or 'item'), me)
    r.open, r.hero = nil, true
    out[1] = r
  end
  if type(alt) == 'table' and alt.id then
    out[#out + 1] = { head = alt.better and 'Lepsi alternativa: vyrobit' or 'Stejne dobra alternativa: vyrobit', style = 'loot' }
    local ar = itemRow(alt.id, craftText(alt.id, true) or 'craft', me)
    ar.right = ('|cff40ff60+%d %%|r'):format(math.floor((alt.pct or 0) * 100 + 0.5))
    out[#out + 1] = ar
  end
  if fe then
    out[#out + 1] = { head = 'Pada z bosse (DungeonJournal)' }
    out[#out + 1] = { icon = ICON.rare, title = (fe.trash and 'Trash (bezni mobove)' or fe.boss or '?') .. (fe.token and (' - token ' .. (fe.tokenName or ('#' .. fe.token))) or ''),
      sub = '|cffff9933' .. (fe.dungeon or '?') .. '|r' .. (fp and (' (vchod: ' .. where(fp) .. ')') or ''),
      right2 = yd(fp and me and R().dist(me, fp.w)), p = fp, open = function() return X.dungeon(fe.dungeon) end }
  end
  local dl = D.drop[id]
  if dl then
    out[#out + 1] = { head = 'Pada z' }
    local list = {}
    -- boss uz je vyse z DungeonJournalu (s dungeonem a vchodem) -> neopakovat ho s "neznama poloha"
    local bossName = fe and not fe.trash and fe.boss and fe.boss:lower()
    for j = 1, #dl - 1, 2 do
      local nm = bossName and R().npcName('c' .. dl[j])
      if not (nm and nm:lower() == bossName) then list[#list + 1] = { npc = dl[j], ch = dl[j + 1] } end
    end
    table.sort(list, function(a, b) return a.ch > b.ch end)
    for k, e in ipairs(list) do
      if k > 10 then break end
      local key = 'c' .. e.npc
      local n = D.npc[e.npc]
      local why = R().srcClosedWhy and R().srcClosedWhy(key)
      local row = spotRow(ICON.rare, key, me,
        ('%.1f %%%s'):format(e.ch / 100, n and n[3] and (', level ' .. n[3]) or '') .. (why and (' |cffff5555(' .. why .. ')|r') or ''))
      out[#out + 1] = row
    end
  end
  local fm = dl and X.farm(id, me, 4) or {}
  if fm[1] then
    out[#out + 1] = { head = 'Kde farmit (tvuj level)' }
    for _, e in ipairs(fm) do
      out[#out + 1] = { icon = ICON.rare, title = ('%s |cff9aa6b8[%d]|r'):format(e.name, e.lvl), sub = ('%.1f %% - %s'):format(e.ch, where(e.p)),
        right2 = yd(e.d), p = e.p, open = function() return X.npc(tonumber(e.key:sub(2))) end }
    end
  end
  local od = D.odrop and D.odrop[id]
  if od then
    out[#out + 1] = { head = 'Z truhel / objektu' }
    for j = 1, math.min(#od - 1, 10), 2 do out[#out + 1] = spotRow('Interface\\Icons\\INV_Box_01', 'o' .. od[j], me, ('%.1f %%'):format((od[j + 1] or 0) / 100)) end
  end
  local qs = D.rew and D.rew[id]
  if qs then
    out[#out + 1] = { head = 'Odmena z questu', style = 'loot' }
    for _, q in ipairs(qs) do local qr = qrow(q, me) if qr then out[#out + 1] = qr end end
  end
  -- questy, ktere tenhle item potrebuji (cil questu)
  local need = X.neededBy(id)
  if need[1] then
    out[#out + 1] = { head = 'Potreba na quest' }
    for i, q in ipairs(need) do if i > 8 then break end local r = qrow(q, me, 'cil questu') if r then out[#out + 1] = r end end
  end
  local vs = D.vend and D.vend[id]
  if vs then
    out[#out + 1] = { head = 'Prodavaji' }
    for k, n in ipairs(vs) do
      if k > 6 then break end
      if R().factionOk('c' .. n) then out[#out + 1] = spotRow('Interface\\Icons\\INV_Misc_Bag_10', 'c' .. n, me, 'vendor') end
    end
  end
  local cr = craftIndex()[id]
  if cr then
    out[#out + 1] = { head = 'Vyrobit (' .. cr.prof .. ')' }
    out[#out + 1] = { icon = 'Interface\\Icons\\' .. (PROF_ICON[cr.prof] or 'Trade_BlackSmithing'),
      title = craftText(id) or cr.prof, sub = cr.est and 'pozadovany skill je odhad z barev receptu' or 'pozadovany skill podle receptu',
      right = ahPrice(id) and ('|cffffd100AH ' .. coin(ahPrice(id)) .. '|r') or '' }
    local rm = reagMap()
    local rl = rm and rm[cr.spell]
    if rl and rl[1] then
      out[#out + 1] = { head = 'Potrebny material', style = 'loot' }
      for _, e in ipairs(rl) do
        local have = itemCount(e[1])
        local ah = ahPrice(e[1])
        local row = itemRow(e[1], ('potreba %d x%s'):format(e[2], ah and ('  |cffffd100AH ' .. coin(ah) .. '|r') or ''), me)
        row.right = ('|c%s%d / %d|r'):format(have >= e[2] and 'ff40ff60' or 'ffff8855', have, e[2])
        out[#out + 1] = row
      end
    elseif not fullVersion() then
      out[#out + 1] = { text = '|cff9aa6b8Potrebny material ukaze addon ForeverDB_Full (neni nainstalovany).|r' }
    end
    if cr.pat and D.item[cr.pat] then
      out[#out + 1] = { icon = itemIcon(cr.pat), title = itemName(cr.pat), sub = 'recept - klik = kde ho sehnat',
        open = function() return X.item(cr.pat) end }
    end
    local co = ns.db and ns.db.craftOut and ns.db.craftOut[id]
    if co and (co.m or 0) > 0 then out[#out + 1] = { text = '|cff9aa6b8Materialy (podle cen z aukce): ' .. coin(co.m) .. '|r' } end
  end
  if #out == 1 then out[2] = { text = '|cff9aa6b8Zdroj neni v databazi znamy.|r' } end
  return out, it and it[1] or (fe and fe.name) or '?'
end

------------------------------------------------------------------------------------------
-- Tooltip itemu: zacina quest (ForeverDB)
------------------------------------------------------------------------------------------
local function inLog(qid)
  local QL = C_QuestLog
  if QL and QL.GetLogIndexForQuestID then return (safeNum(pc(QL.GetLogIndexForQuestID, qid)) or 0) > 0 end
  if QL and QL.IsOnQuest then return safeBool(pc(QL.IsOnQuest, qid)) == true end
  return false
end
local function onItem(tt, data)
  if tt ~= GameTooltip and tt ~= ItemRefTooltip then return end
  local MD = ns.MobDB
  if not (MD and MD.startsQuest) then return end
  local id = type(data) == 'table' and safeNum(data.id)
  if not id then
    local ok, _, link = pcall(tt.GetItem, tt)
    link = ok and safe(link)
    id = type(link) == 'string' and tonumber(link:match('item:(%d+)'))
  end
  local q = id and MD.startsQuest(id)
  if not q then return end
  local QL = C_QuestLog
  local st
  if QL and QL.IsQuestFlaggedCompleted and safeBool(pc(QL.IsQuestFlaggedCompleted, q.qid)) == true then st = '|cff888888uz mas hotovo - prodat|r'
  elseif inLog(q.qid) then st = '|cff66ccffuz mas v logu|r'
  else st = q.min > lvl() and ('|cffffcc00od levelu %d|r'):format(q.min) or '|cff40ff60pravym klikem prijmes|r' end
  tt:AddLine(('|TInterface\\GossipFrame\\AvailableQuestIcon:14:14|t |cffffd100Zacina quest:|r %s |cff9aa6b8[%d]|r - %s'):format(q.title, q.lvl, st))
end
if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
  pcall(TooltipDataProcessor.AddTooltipPostCall, Enum.TooltipDataType.Item, function(tt, data) pcall(onItem, tt, data) end)
end

------------------------------------------------------------------------------------------
-- Detail moba / NPC: co o nem vime (vmangos + naucene ve hre + ForeverDB)
------------------------------------------------------------------------------------------
local RANK = { [1] = '|cffffcc00elite|r', [2] = '|cffff9933rare elite|r', [3] = '|cffff5555boss|r', [4] = '|cffc0c0ffrare|r' }
function X.npc(id)
  local D, out = DB(), {}
  local n = D.npc[id]
  if not n then return { { text = '|cff9aa6b8NPC neni v databazi.|r' } }, '?' end
  local me = R().playerPos()
  local key = 'c' .. id
  local MD = ns.MobDB
  local rec = MD and MD.byNameLevel(n[1], n[3])
  local lv = n[3] and ((n[4] and n[4] ~= n[3]) and (n[3] .. '-' .. n[4]) or tostring(n[3])) or '?'
  local typ = D.ctype and D.ctype[id] and D.ctype[id][1]
  out[#out + 1] = { hero = true, icon = ICON.npc, title = ('|cff66ccff%s|r |cff9aa6b8[%s]|r%s'):format(n[1], lv, RANK[n[5] or 0] and (' ' .. RANK[n[5]]) or ''),
    sub = (n[2] and ('<' .. n[2] .. '>  ') or '') .. (typ and typ ~= 'Not specified' and typ or ''), portrait = X.npcDisplay(id), spawns = multi(key) }
  -- boj: databaze (classic) + co se addon naucil
  local fight = {}
  local desc = rec and not rec.fdbOnly and MD.describe(rec)
  if desc then fight[#fight + 1] = { t = 'Databaze', s = desc } end
  local learned = {}
  local e = ns.db and ns.db.immune and ns.db.immune[n[1]]
  if e and ns.Immune and ns.Immune.describe then
    local ok, im = pcall(ns.Immune.describe, { schools = e.schools or {}, spells = e.spells or {} })
    if ok and type(im) == 'table' and im[1] then learned[#learned + 1] = '|cffff7070imunni:|r ' .. table.concat(im, ', ') end
  end
  local casts = ns.db and ns.db.mobCasts and ns.db.mobCasts[n[1]]
  if casts then
    local l = {}
    for sp, k in pairs(casts) do l[#l + 1] = sp .. (k == 'heal' and ' (leci)' or (k == 'CC' and ' (CC)' or '')) end
    table.sort(l)
    if l[1] then learned[#learned + 1] = 'kouzli: ' .. table.concat(l, ', ') end
  end
  if learned[1] then fight[#fight + 1] = { t = 'Naucene ve hre', s = table.concat(learned, ', ') } end
  local money = MD and MD.money and MD.money(id, true)
  if #fight > 0 or money then out[#out + 1] = { head = 'Boj a odmena' } end
  for _, f in ipairs(fight) do out[#out + 1] = { icon = 'Interface\\Icons\\Ability_Warrior_BattleShout', title = f.t, sub = f.s, tip = f.s } end
  if money and money.avg > 0 then
    out[#out + 1] = { icon = 'Interface\\Icons\\INV_Misc_Coin_02', title = 'Penize \226\137\136' .. MD.coin(money.avg),
      sub = ('%s - %s, z %d zabiti'):format(MD.coin(money.min), MD.coin(money.max), money.n) }
  end
  -- kde: zony a pocet spawnu
  local zones, order = {}, {}
  for _, sp in ipairs((R().allSpots or R().spots)(key)) do
    if sp.map then
      local z = zones[sp.map]
      if not z then z = { map = sp.map, n = 0 } zones[sp.map] = z order[#order + 1] = z end
      z.n = z.n + 1
      local d = me and R().dist(me, sp.w) or 99999
      if not z.d or d < z.d then z.d, z.p = d, sp end
    end
  end
  table.sort(order, function(a, b) return (a.d or 99999) < (b.d or 99999) end)
  out[#out + 1] = { head = 'Kde' }
  for i, z in ipairs(order) do
    if i > 6 then break end
    out[#out + 1] = { icon = ICON.zone, title = R().mapName(z.map), sub = ('%d spawn%s'):format(z.n, z.n == 1 and '' or (z.n < 5 and 'y' or 'u')),
      right2 = yd(z.d), p = z.p, spawns = multi(key), open = function() return X.zone(z.map) end }
  end
  local nsp = #(R().allSpots or R().spots)(key)
  if nsp > 1 and R().showSpawns then
    out[#out + 1] = { icon = 'Interface\\Icons\\INV_Misc_Map_01', title = 'Vsechny spawny na mape',
      sub = ('%d spawnu - kruhy kolem mist, kde se objevuje'):format(nsp),
      run = function() R().showSpawns(key, n[1]) end }
  end
  if not order[1] then local r = spotRow0(ICON.npc, key, me, 'poloha') r.title = 'Poloha' r.sub = r.sub:gsub('^poloha %- ', '') out[#out + 1] = r end
  -- dropy
  local dl = MD and MD.dropsOf and MD.dropsOf(id)
  if dl and dl[1] then
    out[#out + 1] = { head = 'Dropy' }
    for _, d in ipairs(dl) do
      local r = itemRow(d.id, d.kind == 'q' and 'questovy item' or ('%.1f %%'):format(d.chance), me)
      out[#out + 1] = r
    end
  end
  -- questy: dava / odevzdava se u nej
  local qs = {}
  for qid, ks in pairs(D.qg) do for _, k in ipairs(ks) do if k == key then qs[#qs + 1] = { qid, 'dava' } break end end end
  for qid, ks in pairs(D.qe) do for _, k in ipairs(ks) do if k == key then qs[#qs + 1] = { qid, 'odevzdava se' } break end end end
  if qs[1] then
    table.sort(qs, function(a, b) return ((D.quest[a[1]] or {})[2] or 0) < ((D.quest[b[1]] or {})[2] or 0) end)
    out[#out + 1] = { head = 'Questy' }
    for i, q in ipairs(qs) do
      if i > 10 then break end
      local r = qrow(q[1], me, q[2])
      if r then out[#out + 1] = r end
    end
  end
  return out, n[1]
end

-- item -> questy, ktere ho maji jako cil (x[10])
local needIdx
function X.neededBy(item)
  if not needIdx then
    needIdx = {}
    for q, x in pairs(DB().qx) do
      if type(x) == 'table' and type(x[10]) == 'table' then
        for _, it in ipairs(x[10]) do local l = needIdx[it] or {} l[#l + 1] = q needIdx[it] = l end
      end
    end
  end
  local out = {}
  for _, q in ipairs(needIdx[item] or {}) do
    local okC = not R().classOk or R().classOk(q)
    local okF = false
    for _, k in ipairs(DB().qg[q] or {}) do if R().factionOk(k) then okF = true break end end
    if not DB().qg[q] then okF = true end
    if okC and okF then out[#out + 1] = q end
  end
  table.sort(out, function(a, b) return ((DB().quest[a] or {})[2] or 0) < ((DB().quest[b] or {})[2] or 0) end)
  return out
end
