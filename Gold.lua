-- ClaudeMaster: Kde vydelat (Pruzkumnik > Questy > Kde vydelat, /cm goldy)
--  * Mobove: kolik vynese jedno zabiti moba tveho levelu - penize (ForeverDB gold = Drop Tables / nahravky z WoW Forever)
--    + loot podle sance (cena u obchodnika, nebo aukce, kdyz je vyssi) + kuze, kdyz umis Skinning
--  * Questy: oblasti s nejvic penezi za questy (na Foreveru quest XP na 60 NEmeni na goldy, questy 48+ dostaly goldy navic;
--    presnou odmenu si addon zapamatuje pri odevzdani questu a z questu v logu)
--  * Dungeony: penize + cena lootu za beh a za hodinu (ForeverDB dstat = behy hracu WoW Forever)
--  * Suroviny: nejdrazsi byliny a rudy na aukci, ktere umis (nebo bys mohl) sbirat
--  * Z batohu: co v batohu prodat obchodnikovi a co radsi dat na aukci
-- Ceny z aukce: tvoje vlastni (Craft: posledni videna, max 3 dny), jinak ForeverDB_Full ahprice (tvuj realm a strana).
local ADDON, ns = ...
if not ns.enabled then return end
local pc, safe, safeNum = ns.pc, ns.safe, ns.safeNum

local GD = {}
ns.Gold = GD

local function R() return ns.Route end
local function X() return ns.Explore end
local function DB() return R() and R().DB and R().DB() end
local function lvl() return safeNum(pc(UnitLevel, 'player')) or 1 end
local function coin(c) return R().coinShort(c) end
local function yd(d) return d and d < 99999 and (math.floor(d + 0.5) .. ' yd') or '' end
local KILLS_PER_HOUR = 60   -- solo farmeni (odhad, jako rankedboost.com)
local AH_CUT = 0.95         -- aukce si bere 5 %

local ICON = {
  gold = 'Interface\\Icons\\INV_Misc_Coin_01',
  mob = 'Interface\\Icons\\Ability_Warrior_BattleShout',
  quest = 'Interface\\GossipFrame\\AvailableQuestIcon',
  dung = 'Interface\\Icons\\INV_Misc_Key_10',
  bag = 'Interface\\Icons\\INV_Misc_Bag_10',
  coin = 'Interface\\Icons\\INV_Misc_Coin_02',
  tip = 'Interface\\Icons\\INV_Misc_Note_01',
  Mining = 'Interface\\Icons\\Trade_Mining', Herbalism = 'Interface\\Icons\\Trade_Herbalism',
}

------------------------------------------------------------------------------------------
-- Ceny z aukce a od obchodnika z ForeverDB_Full (velka, LoadOnDemand): nacte se jednou, vytahne se mala cache
-- do ClaudeMasterAccount (podle verze Full a domu aukce) a Full se uvolni
------------------------------------------------------------------------------------------
local function fullVersion()
  local get = C_AddOns and C_AddOns.GetAddOnMetadata or GetAddOnMetadata
  local v = get and safe(pc(get, 'ForeverDB_Full', 'Version'))
  return type(v) == 'string' and v ~= '' and v or nil
end
local function mySide() local f = safe(pc(UnitFactionGroup, 'player')) return type(f) == 'string' and f or '?' end
local function myRealmId()
  local g = safe(pc(UnitGUID, 'player'))
  return type(g) == 'string' and tonumber(g:match('^Player%-(%d+)%-')) or nil
end
-- dum aukce ForeverDB: "<ruleset>|<realm>|<realm id>|<side>" -> nejlepsi shoda s postavou
local function pickHouses(houses)
  local rid, side = myRealmId(), mySide()
  local exact, neutral, sameSide, all = {}, {}, {}, {}
  for key in pairs(houses) do
    local r, s = tostring(key):match('|(%d*)|([^|]*)$')
    r = tonumber(r)
    all[#all + 1] = key
    if s == side then sameSide[#sameSide + 1] = key end
    if rid and r == rid then
      if s == side then exact[#exact + 1] = key elseif s == 'Neutral' then neutral[#neutral + 1] = key end
    end
  end
  if exact[1] then return exact, 'tvuj realm' end
  if sameSide[1] then return sameSide, 'vsechny realmy, ' .. side end
  if neutral[1] then return neutral, 'tvuj realm (neutralni aukce)' end
  return all, 'vsechny realmy'
end
local function median(t)
  if #t == 0 then return nil end
  table.sort(t)
  return t[math.floor((#t + 1) / 2)]
end
local fullTried, memo
local function fullCache0()
  ClaudeMasterAccount = ClaudeMasterAccount or {}
  local a = ClaudeMasterAccount
  local v = fullVersion()
  local key = (myRealmId() or '?') .. '|' .. mySide()
  local c = type(a.goldFull) == 'table' and a.goldFull or nil
  if c and c.fmt == 3 and c.key == key and (not v or c.ver == v) then return c end
  if not v or fullTried or (InCombatLockdown and InCombatLockdown()) then return c end
  fullTried = true
  local had = _G.ForeverDBFull ~= nil
  if not had then
    local load = C_AddOns and C_AddOns.LoadAddOn or LoadAddOn
    local ok, loaded = pcall(load, 'ForeverDB_Full')
    if not (ok and loaded) then return c end
    -- material receptu (Explore) z te same nactene Full, at se nenacita dvakrat
    if X() and X().reagMap then pcall(X().reagMap) end
  end
  local F = _G.ForeverDBFull
  if type(F) ~= 'table' then return c end
  local out = { fmt = 3, ver = v, key = key, ah = {}, sell = {}, bop = {} }
  local D = DB()
  if type(F.ahprice) == 'table' then
    -- ceny jsou nabidky (ne prodeje): jeden realm muze mit nesmyslnou nabidku (sedy item za 50 g) ->
    -- min(tvuj realm, median vsech realmu)
    local keys, label = pickHouses(F.ahprice)
    local function collect(list)
      local per = {}
      for _, h in ipairs(list) do
        for id, row in pairs(F.ahprice[h] or {}) do
          local p = type(row) == 'table' and (tonumber(row[5]) or tonumber(row[2]))
          if p and p > 0 then per[id] = per[id] or {} table.insert(per[id], p) end
        end
      end
      local m = {}
      for id, l in pairs(per) do m[id] = median(l) end
      return m
    end
    local allKeys = {}
    for h in pairs(F.ahprice) do allKeys[#allKeys + 1] = h end
    local mine, all = collect(keys), collect(allKeys)
    for id, p in pairs(all) do out.ah[id] = math.min(p, mine[id] or p) end
    out.house = label
    local day
    for _, h in ipairs(keys) do
      local hh = F.ahhouse and F.ahhouse[h]
      local d = type(hh) == 'table' and (hh.lastDay or hh[6])
      if type(d) == 'string' and (not day or d > day) then day = d end
    end
    out.day = day
  end
  -- cena u obchodnika a BoP jen pro itemy, ktere padaji z mobu nebo z kuze (at je cache mala)
  local qitem = {}
  for _, r in pairs(D and D.qrw or {}) do
    for _, k in ipairs({ 3, 4 }) do for _, iid in ipairs(type(r) == 'table' and type(r[k]) == 'table' and r[k] or {}) do qitem[iid] = true end end
  end
  local want = function(id) return D and ((D.drop and D.drop[id]) or (D.skin and D.skin[id]) or qitem[id]) end
  for id, row in pairs(type(F.iprice) == 'table' and F.iprice or {}) do
    local s = type(row) == 'table' and tonumber(row[2])
    if s and s > 0 and want(id) then out.sell[id] = s end
  end
  for id, row in pairs(type(F.iinfo) == 'table' and F.iinfo or {}) do
    if type(row) == 'table' and row[1] == 1 and want(id) then out.bop[id] = 1 end
  end
  a.goldFull = out
  if not had then _G.ForeverDBFull = nil collectgarbage('collect') end
  return out
end
-- jednou za session (GD.value se vola tisickrat): vysledek si pamatovat, po neuspechu zkusit za minutu znovu
local memoAt, last = nil, nil
local function fullCache()
  if memo then return memo end
  local now = GetTime and GetTime() or 0
  if memoAt and now - memoAt < 60 then return last end
  memoAt = now
  local c = fullCache0()
  last = c
  if c and (c.ver == fullVersion() or not fullVersion()) then memo = c end
  return c
end
GD.fullCache = fullCache

-- cena z aukce za kus: tvoje (cerstva) > ForeverDB_Full; druhe = odkud
function GD.ah(id)
  local own = ns.Craft and ns.Craft.ahPrice and ns.Craft.ahPrice(id)
  if own then return own, 'tvoje aukce' end
  local c = fullCache()
  local p = c and c.ah and c.ah[id]
  if p then return p, 'ForeverDB aukce' end
  return nil
end
-- cena u obchodnika za kus (hra, jinak ForeverDB)
function GD.sell(id)
  local s = GetItemInfo and safeNum(select(11, pc(GetItemInfo, id)))
  if s and s > 0 then return s end
  local D = DB()
  local r = D and D.iprice and D.iprice[id]
  if type(r) == 'table' and tonumber(r[2]) and r[2] > 0 then return r[2] end
  local c = fullCache()
  return c and c.sell and c.sell[id] or nil
end
-- kolik vynese jeden kus: max(obchodnik, aukce - 5 %); nil = nevime
function GD.value(id)
  local D = DB()
  local it = D and D.item[id]
  if it and it[5] == 12 then return 0, 'quest' end   -- questove itemy se neprodavaji
  local s = GD.sell(id)
  local c = fullCache()
  local bop = c and c.bop and c.bop[id]
  local a, from = nil, nil
  -- sede veci jen obchodnikovi; bile vybaveni a smeti s nabidkou 30x nad cenou obchodnika = nesmyslna nabidka
  if not bop and not (it and it[2] == 0) then
    a, from = GD.ah(id)
    local cls = it and it[5]
    if a and s and it and (it[2] or 0) <= 1 and cls ~= 7 and cls ~= 9 and cls ~= 5 and a > 30 * s then a = nil end
  end
  if a and a * AH_CUT > (s or 0) then return math.floor(a * AH_CUT), from end
  if s then return s, 'obchodnik' end
  return nil
end

------------------------------------------------------------------------------------------
-- Penize za quest: co hra opravdu dala (ucet si to pamatuje), jinak ForeverDB qrw
------------------------------------------------------------------------------------------
local function qMoneyDB()
  ClaudeMasterAccount = ClaudeMasterAccount or {}
  ClaudeMasterAccount.qMoney = type(ClaudeMasterAccount.qMoney) == 'table' and ClaudeMasterAccount.qMoney or {}
  return ClaudeMasterAccount.qMoney
end
do
  local f = CreateFrame('Frame')
  pcall(f.RegisterEvent, f, 'QUEST_TURNED_IN')
  f:SetScript('OnEvent', function(_, _, qid, _, money)
    qid, money = safeNum(qid), safeNum(money)
    if qid and money and money > 0 then qMoneyDB()[qid] = money end
  end)
end
-- penize za quest: (copper nebo nil, true = odhad z databaze)
function GD.questMoney(qid, inLog)
  if inLog and GetQuestLogRewardMoney then
    local m = safeNum(pc(GetQuestLogRewardMoney, qid))
    if m and m > 0 then qMoneyDB()[qid] = m return m end
  end
  local k = qMoneyDB()[qid]
  if k then return k end
  local D = DB()
  local r = D and D.qrw and D.qrw[qid]
  local m = type(r) == 'table' and tonumber(r[1]) or nil
  if m and m > 0 then return m, true end
  return nil
end

-- hodnota itemu z odmeny questu (ForeverDB qrw): nejdrazsi z "na vyber" + vsechny pevne; (copper, nejlepsi item)
function GD.questItems(qid)
  local D = DB()
  local r = D and D.qrw and D.qrw[qid]
  if type(r) ~= 'table' then return 0 end
  local sum, best, bestV = 0, nil, 0
  local function v(id) local x = GD.value(tonumber(id)) return x or 0 end
  for _, iid in ipairs(type(r[3]) == 'table' and r[3] or {}) do
    local x = v(iid)
    if x > bestV then best, bestV = tonumber(iid), x end
  end
  sum = bestV
  for _, iid in ipairs(type(r[4]) == 'table' and r[4] or {}) do
    local x = v(iid)
    sum = sum + x
    if x > bestV then best, bestV = tonumber(iid), x end
  end
  return sum, best
end

------------------------------------------------------------------------------------------
-- Mobove: penize za zabiti
------------------------------------------------------------------------------------------
local coinByLevel
-- typicke penize za zabiti podle levelu (median namerenych mobu) - pro moby bez dat
local function coinEstimate(L)
  if not coinByLevel then
    coinByLevel = {}
    local D, per = DB(), {}
    for npc, g in pairs(D.gold or {}) do
      local n = D.npc[npc]
      if n and type(g) == 'table' and (g[1] or 0) > 0 and (g[4] or 0) >= 3 and (n[5] or 0) == 0 then
        local l = n[3] or 0
        per[l] = per[l] or {}
        table.insert(per[l], g[1])
      end
    end
    for l, t in pairs(per) do coinByLevel[l] = median(t) end
  end
  for d = 0, 5 do
    local v = coinByLevel[L - d] or coinByLevel[L + d]
    if v then return v end
  end
  return 0
end
local function mobCoin(npc)
  local D = DB()
  local g = D.gold and D.gold[npc]
  if type(g) == 'table' and (g[4] or 0) >= 3 then return g[1] or 0, false, g[4] end
  local n = D.npc[npc]
  return coinEstimate(n and n[3] or 1), true
end
local function myProfs() return ns.Gear and ns.Gear.myProfs and ns.Gear.myProfs() or {} end
-- loot moba: { {id, ch (0-1)}, ... }; nekolik 100% polozek = jedna z nich (ForeverDB)
-- Svetove dropy (zelene+ itemy z 10+ mobu): ForeverDB ma u nekterych mobu sanci z par zabiti (Jadefire Pants
-- 100 %, Ornate Legguards 50 %), zatimco ostatni mobove maji ~0,4 %. Sance se omezi na 3x median vsech zdroju.
local function capOf(id, row)
  local D = DB()
  local it = D.item[id]
  -- recepty nepadaji casteji nez ~10 % (Frostsaber Leggings 67 % = par zabiti)
  if it and it[5] == 9 and #row < 12 then return 1000 end
  if not (it and ((it[2] or 0) >= 2 or it[5] == 2 or it[5] == 4)) or #row < 12 then return nil end
  local l = {}
  for j = 2, #row, 2 do l[#l + 1] = tonumber(row[j]) or 0 end
  local cap = math.max(50, 3 * (median(l) or 0))
  if it[5] == 9 then cap = math.min(cap, 1000) end
  return cap
end
local function addLoot(map, src, cand)
  for id, row in pairs(src or {}) do
    local cap, capped = nil, false
    for j = 1, #row - 1, 2 do
      local npc = row[j]
      if cand[npc] then
        if not capped then cap, capped = capOf(id, row), true end
        local ch = tonumber(row[j + 1]) or 0
        if cap and ch > cap then ch = cap end
        map[npc] = map[npc] or {}
        table.insert(map[npc], { id = id, ch = ch / 10000 })
      end
    end
  end
end
-- hodnota jednoho zabiti: { coin, coinEst, kills, loot, skin, total, unknown, rows = { {id, ch, each, from, val} } }
local function mobValue(npc, loot, skin)
  local c, est, kills = mobCoin(npc)
  local r = { npc = npc, coin = c, coinEst = est, kills = kills, loot = 0, skin = 0, unknown = 0, rows = {}, sure = c }
  local function sum(list, isSkin)
    local full = {}
    for _, e in ipairs(list or {}) do if e.ch >= 0.99 then full[#full + 1] = e end end
    local split = #full > 1 and (1 / #full) or 1
    for _, e in ipairs(list or {}) do
      local ch = e.ch >= 0.99 and split or e.ch
      local each, from = GD.value(e.id)
      if each then
        local v = ch * each
        if isSkin then r.skin = r.skin + v else r.loot = r.loot + v end
        if ch >= 0.1 then r.sure = r.sure + v end   -- caste veci (latky, maso, kuze): jisty prijem
        if v > 0 then r.rows[#r.rows + 1] = { id = e.id, ch = ch, each = each, from = from, val = v, skin = isSkin } end
      elseif ch >= 0.05 then
        r.unknown = r.unknown + 1
        if C_Item and C_Item.RequestLoadItemDataByID then pc(C_Item.RequestLoadItemDataByID, e.id) end
      end
    end
  end
  sum(loot)
  if skin then sum(skin, true) end
  table.sort(r.rows, function(a, b) return a.val > b.val end)
  r.total = r.coin + r.loot + r.skin
  return r
end
GD.mobValue = function(npc)
  local cand = { [npc] = true }
  local loot, skin = {}, {}
  addLoot(loot, DB().drop, cand)
  addLoot(skin, DB().skin, cand)
  return mobValue(npc, loot[npc], myProfs().Skinning and skin[npc] or nil)
end

-- moby k farmeni pro tvuj level: normalni (ne elitni), nepratelsti, ve svete (aspon 5 spawnu), dostupni na Foreveru
function GD.mobs(L, n)
  local D = DB()
  L = L or lvl()
  local lo, hi = math.max(1, L - (L >= 58 and 5 or 4)), L + 1
  local side = mySide():sub(1, 1)
  local cand, list = {}, {}
  for id, nd in pairs(D.npc) do
    local ml = nd[3] or nd[4]
    if ml and ml >= lo and ml <= hi and (nd[5] or 0) == 0 then
      local fac = D.nfac and D.nfac[id]
      local ct = D.ctype and D.ctype[id] and D.ctype[id][1]
      if not (type(fac) == 'string' and fac:find(side, 1, true)) and ct ~= 'Critter'
        and (R().spawnCount and R().spawnCount('c' .. id) or 0) >= 5 and R().lootOpen(id) then
        cand[id] = true
      end
    end
  end
  local loot, skin = {}, {}
  addLoot(loot, D.drop, cand)
  local skins = myProfs().Skinning ~= nil
  if skins then addLoot(skin, D.skin, cand) end
  for id in pairs(cand) do list[#list + 1] = mobValue(id, loot[id], skins and skin[id] or nil) end
  table.sort(list, function(a, b) if a.total ~= b.total then return a.total > b.total end return a.npc < b.npc end)
  while #list > (n or 12) do table.remove(list) end
  return list
end

local function pct(ch)
  if ch >= 0.095 then return ('%d %%'):format(math.floor(ch * 100 + 0.5)) end
  return (('%.1f'):format(ch * 100):gsub('%.0$', '')) .. ' %'
end
local function mobSub(m, nd, where)
  local lv = (nd[4] and nd[4] ~= nd[3]) and (nd[3] .. '-' .. nd[4]) or tostring(nd[3] or '?')
  local luck = m.rows[1] and m.rows[1].val > 0.5 * m.total and m.rows[1].ch < 0.05
  return ('lvl %s, %s'):format(lv, where) .. (luck and '  |cffff9933(hlavne vzacny drop)|r' or '')
end
-- tooltip moba: kratke radky popisek / hodnota
local function mobTip(m)
  local t = {
    { 'Za zabiti (prumer)', coin(m.total) },
    { '  penize z mrtvoly', (m.coinEst and '\226\137\136' or '') .. coin(m.coin) },
    { '  loot', coin(m.loot) },
  }
  if m.skin > 0 then t[#t + 1] = { '  kuze', coin(m.skin) } end
  t[#t + 1] = { 'Jisty prijem (bez vzacnych dropu)', coin(m.sure) }
  t[#t + 1] = { ('Za hodinu (~%d zabiti)'):format(KILLS_PER_HOUR), coin(m.total * KILLS_PER_HOUR) }
  local top = m.rows[1]
  if top then
    local it = DB().item[top.id]
    t[#t + 1] = { 'Hlavni drop', ('%s (%s)'):format(it and it[1] or '?', pct(top.ch)) }
    if top.val > 0.5 * m.total and top.ch < 0.05 then
      t[#t + 1] = { 'Vetsinu hodnoty dela vzacny drop - realne pocitej spis s jistym prijmem.', r = 1, g = 0.6, b = 0.2 }
    end
  end
  return t
end

-- detail moba: z ceho se sklada hodnota zabiti
function GD.mob(npc)
  local D = DB()
  local nd = D.npc[npc]
  if not nd then return { { text = '|cff9aa6b8NPC neni v databazi.|r' } }, '?' end
  local m = GD.mobValue(npc)
  local out = {}
  out[#out + 1] = { hero = true, icon = ICON.gold, title = ('|cffffd200%s|r |cff9aa6b8[%s]|r'):format(nd[1], tostring(nd[3] or '?')),
    sub = ('\226\137\136%s za zabiti v prumeru (jiste %s), \226\137\136%s za hodinu pri ~%d zabitich'):format(coin(m.total), coin(m.sure),
      coin(m.total * KILLS_PER_HOUR), KILLS_PER_HOUR),
    portrait = X().npcDisplay and X().npcDisplay(npc), spawns = X().multiSpawn and X().multiSpawn('c' .. npc) }
  out[#out + 1] = { head = 'Z ceho to je' }
  out[#out + 1] = { icon = ICON.coin, title = 'Penize z mrtvoly', right = coin(m.coin),
    sub = m.coinEst and 'odhad podle levelu (tenhle mob jeste nema namereno)' or ('namereno z %d zabiti na WoW Forever'):format(m.kills or 0) }
  for i, e in ipairs(m.rows) do
    if i > 12 then break end
    out[#out + 1] = { icon = X().itemIcon(e.id), title = X().itemName(e.id) .. (e.skin and ' |cff9aa6b8(kuze)|r' or ''),
      sub = ('sance %s, kus %s (%s)'):format(pct(e.ch), coin(e.each), e.from or '?'),
      right = coin(e.val), open = function() return X().item(e.id) end, link = 'item:' .. e.id }
  end
  if m.unknown > 0 then
    out[#out + 1] = { text = ('|cff9aa6b8%d itemu zatim bez ceny (hra je jeste nenacetla nebo je nikdo nevidel na aukci) - otevri znovu za chvili.|r'):format(m.unknown) }
  end
  out[#out + 1] = { icon = 'Interface\\Icons\\INV_Misc_Head_Human_01', title = 'Vic o mobovi', sub = 'kde je, boj, vsechny dropy',
    open = function() return X().npc(npc) end }
  return out, nd[1]
end

------------------------------------------------------------------------------------------
-- Questy: oblasti podle penez
------------------------------------------------------------------------------------------
local function questZones(L)
  local D = DB()
  local inLog = R().inLogSet()
  local atMax = R().maxLevel and R().maxLevel()
  local zones, unknown = {}, 0
  for qid, givers in pairs(D.qg) do
    if X().questOk(qid, inLog, L, atMax and 12 or 3) then
      local m, est = GD.questMoney(qid)
      local info = D.quest[qid]
      if not m and info and (info[2] or 0) >= 48 then unknown = unknown + 1 end
      local iv, best = GD.questItems(qid)
      if (m and m > 0) or iv > 0 then
        local key
        for _, k in ipairs(givers) do if R().factionOk(k) then key = k break end end
        local s = key and R().spots(key)[1]
        if s and s.map then
          local z = zones[s.map] or { map = s.map, n = 0, money = 0, items = 0, est = false, sec = 0, nsec = 0, p = s }
          z.n, z.money, z.items = z.n + 1, z.money + (m or 0), z.items + iv
          if best and (not z.bestV or GD.value(best) > z.bestV) then z.best, z.bestV = best, GD.value(best) end
          if est then z.est = true end
          local w = D.qwk and D.qwk[qid]
          if type(w) == 'table' and tonumber(w[1]) then z.sec, z.nsec = z.sec + w[1], z.nsec + 1 end
          zones[s.map] = z
        end
      end
    end
  end
  local list = {}
  for _, z in pairs(zones) do list[#list + 1] = z end
  for _, z in ipairs(list) do z.total = z.money + z.items end
  table.sort(list, function(a, b) return a.total > b.total end)
  -- v logu: co uz mas rozdelane
  local logSum, logN = 0, 0
  for qid in pairs(inLog) do
    local m = GD.questMoney(qid, true)
    local iv = GD.questItems(qid)
    if m or iv > 0 then logSum, logN = logSum + (m or 0) + iv, logN + 1 end
  end
  return list, unknown, logSum, logN
end

------------------------------------------------------------------------------------------
-- Dungeony: behy hracu WoW Forever (ForeverDB dstat)
------------------------------------------------------------------------------------------
local function dungeonRuns(L)
  local D = DB()
  local out = {}
  for key, s in pairs(type(D.dstat) == 'table' and D.dstat or {}) do
    local id = tonumber(tostring(key):match('^(%d+)'))
    if type(s) == 'table' and id and (not R().instOpen or R().instOpen(id)) then
      -- nejblizsi level hrace, ktery tam byl (do +-4), jinak celkem
      local best, bd
      for lv, e in pairs(type(s.bylv) == 'table' and s.bylv or {}) do
        local d = math.abs((tonumber(lv) or 0) - L)
        if d <= 4 and (not bd or d < bd) then best, bd = e, d end
      end
      if not best and s.lv and math.abs(s.lv - L) <= 4 then best = s end
      if best then
        local val = (best.cp or 0) + (best.vv or 0) + (best.qc or 0)
        local mins = tonumber(best.ta) or tonumber(best.t) or tonumber(s.ta)
        if val > 0 and mins and mins > 0 then
          out[#out + 1] = { name = s.n or ('#' .. key), val = val, mins = mins, perHour = val / mins * 60,
            runs = best.runs or s.runs or 0, g = s.g, cp = best.cp or 0, vv = best.vv or 0, qc = best.qc or 0 }
        end
      end
    end
  end
  -- jeden beh je jen nahoda (BRD 17 min) -> az za dungeony s vic behy
  table.sort(out, function(a, b)
    if (a.runs >= 2) ~= (b.runs >= 2) then return a.runs >= 2 end
    return a.perHour > b.perHour
  end)
  return out
end

------------------------------------------------------------------------------------------
-- Suroviny: byliny / rudy podle ceny na aukci
------------------------------------------------------------------------------------------
local ORE = { ['Copper Vein'] = 2770, ['Tin Vein'] = 2771, ['Silver Vein'] = 2775, ['Ooze Covered Silver Vein'] = 2775,
  ['Iron Deposit'] = 2772, ['Gold Vein'] = 2776, ['Ooze Covered Gold Vein'] = 2776, ['Mithril Deposit'] = 3858,
  ['Ooze Covered Mithril Deposit'] = 3858, ['Truesilver Deposit'] = 7911, ['Ooze Covered Truesilver Deposit'] = 7911,
  ['Dark Iron Deposit'] = 11370, ['Small Thorium Vein'] = 10620, ['Ooze Covered Thorium Vein'] = 10620,
  ['Rich Thorium Vein'] = 10620, ['Ooze Covered Rich Thorium Vein'] = 10620 }
local herbIds
local function nodeItem(prof, name)
  if prof == 'Mining' then return ORE[name] end
  if not herbIds then
    herbIds = {}
    for id, it in pairs(DB().item) do
      if it[1] and it[5] == 7 and it[6] == 9 and not herbIds[it[1]] then herbIds[it[1]] = id end
    end
  end
  return herbIds[name]
end
local function gatherRows(me)
  local out = {}
  local profs = myProfs()
  local NODES = X().NODES or {}
  for _, prof in ipairs({ 'Herbalism', 'Mining' }) do
    local sk = tonumber(profs[prof])
    local rows, seen = {}, {}
    for _, n in ipairs(NODES[prof] or {}) do
      local id = nodeItem(prof, n[1])
      if id and not seen[id] then
        seen[id] = true
        local p, from = GD.ah(id)
        if p and p > 0 then rows[#rows + 1] = { node = n[1], req = n[2], id = id, p = p, from = from, ok = sk and sk >= n[2] } end
      end
    end
    table.sort(rows, function(a, b) if a.ok ~= b.ok then return a.ok == true end return a.p > b.p end)
    if rows[1] then
      out[#out + 1] = { head = (prof == 'Mining' and 'Rudy' or 'Byliny') .. ' na aukci' .. (sk and (' (skill %d)'):format(sk) or ' (nemas profesi)') }
      for i, r in ipairs(rows) do
        if i > (sk and 5 or 3) then break end
        local bp, bd
        for _, oid in ipairs(X().objByName and X().objByName(r.node) or {}) do
          local p, d = X().firstSpot('o' .. oid, me)
          if p and (not bd or d < bd) then bp, bd = p, d end
        end
        out[#out + 1] = { icon = X().itemIcon(r.id), title = X().itemName(r.id),
          sub = ('%s %d%s, %s'):format(prof, r.req, r.ok and '' or (sk and ' |cffff8855(malo skillu)|r' or ' |cffff8855(potrebujes profesi)|r'),
            bp and R().mapName(bp.map) or '?'),
          right = coin(r.p), right2 = yd(bd), p = bp, open = function() return X().item(r.id) end, link = 'item:' .. r.id,
          tip = { { 'Cena za kus', coin(r.p) }, { 'Zdroj ceny', r.from or '?' } } }
      end
    end
  end
  return out
end

------------------------------------------------------------------------------------------
-- Z batohu: sedive veci obchodnikovi, neco radsi na aukci
------------------------------------------------------------------------------------------
local function bagRows()
  local out = {}
  local CC = C_Container
  if not (CC and CC.GetContainerNumSlots and CC.GetContainerItemInfo) then return out end
  local grey, greyN, ah = 0, 0, {}
  for bag = 0, 4 do
    for slot = 1, safeNum(pc(CC.GetContainerNumSlots, bag)) or 0 do
      local info = pc(CC.GetContainerItemInfo, bag, slot)
      local id = type(info) == 'table' and safeNum(info.itemID)
      if id then
        local cnt = safeNum(info.stackCount) or 1
        local q = safeNum(info.quality)
        local s = GD.sell(id) or 0
        if q == 0 then
          grey, greyN = grey + s * cnt, greyN + cnt
        elseif not (info.isBound == true) then
          local a = GD.ah(id)
          if a and a * AH_CUT > s * 1.3 and a * cnt >= 2000 then
            local e = ah[id] or { id = id, n = 0, p = a, s = s }
            e.n = e.n + cnt
            ah[id] = e
          end
        end
      end
    end
  end
  local list = {}
  for _, e in pairs(ah) do list[#list + 1] = e end
  table.sort(list, function(a, b) return a.p * a.n > b.p * b.n end)
  if greyN > 0 or list[1] then out[#out + 1] = { head = 'Z batohu' } end
  if greyN > 0 then
    out[#out + 1] = { icon = ICON.bag, title = ('Sede veci (%d ks) - prodat obchodnikovi'):format(greyN), right = coin(grey) }
  end
  for i, e in ipairs(list) do
    if i > 6 then break end
    out[#out + 1] = { icon = X().itemIcon(e.id), title = X().itemName(e.id) .. (e.n > 1 and (' x' .. e.n) or ''),
      sub = ('na aukci %s/ks, obchodnik %s'):format(coin(e.p), coin(e.s)), right = coin(e.p * e.n * AH_CUT),
      link = 'item:' .. e.id, tip = { { 'Na aukci po 5% poplatku', coin(e.p * e.n * AH_CUT) } } }
  end
  return out
end

------------------------------------------------------------------------------------------
-- Tipy podle profesi (WoW Forever: kratsi cooldowny transmutu, Black Market v Powderfuse Port)
------------------------------------------------------------------------------------------
local function tipRows()
  local out = {}
  local p = myProfs()
  local t = {}
  if p.Alchemy then
    t[#t + 1] = { 'Alchymie: transmuty', 'Na Foreveru maji transmuty kratsi cooldown (Iron to Gold, Arcanite, esence) - delej je pravidelne a prodavej.' }
  end
  if p.Tailoring then
    t[#t + 1] = { 'Krejci: Mooncloth', 'Mooncloth (Tailoring 230) z Felcloth - cooldown, dobre se prodava raiderum.' }
  end
  if p.Skinning then t[#t + 1] = { 'Skinning', 'Kuze uz jsou zapocitane v hodnote mobu nahore (zvirata maji navic kuzi).' } end
  t[#t + 1] = { 'Black Market (Powderfuse Port)', 'Ma pevne ceny napr. Arcane Crystal a Black Lotus - podle nich nastav svou cenu na aukci.' }
  out[#out + 1] = { head = 'Tipy' }
  for _, e in ipairs(t) do out[#out + 1] = { icon = ICON.tip, title = e[1], sub = e[2] } end
  return out
end

------------------------------------------------------------------------------------------
-- Prehled
------------------------------------------------------------------------------------------
function GD.view()
  if R() and R().load and not DB() then pcall(R().load) end
  if not DB() then return { { text = '|cff9aa6b8Chybi addon ForeverDB.|r' } }, 'Kde vydelat' end
  local L = lvl()
  local me = R().playerPos()
  local out = {}
  local c = fullCache()
  local src = (c and c.house) and ('ceny z aukce: ForeverDB (%s%s) + tvoje skeny'):format(c.house, c.day and (', ' .. c.day) or '')
    or (fullVersion() and 'ceny z aukce: jen tvoje skeny' or 'ceny z aukce: jen tvoje skeny (ForeverDB_Full neni nainstalovana)')
  out[#out + 1] = { hero = true, icon = ICON.gold, title = '|cffffd200Kde vydelat|r', sub = ('level %d - %s'):format(L, src) }

  -- mobove
  local mobs = GD.mobs(L, 10)
  if mobs[1] then
    out[#out + 1] = { head = ('Mobove pro tvuj level (za zabiti, ~%d zabiti/h)'):format(KILLS_PER_HOUR) }
    local top = math.max(1, mobs[1].total)
    for _, m in ipairs(mobs) do
      local nd = DB().npc[m.npc]
      local p, d = X().firstSpot('c' .. m.npc, me)
      out[#out + 1] = { icon = ICON.mob, title = '|cffffffff' .. nd[1] .. '|r',
        sub = mobSub(m, nd, p and R().mapName(p.map) or '?'),
        right = (m.coinEst and '|cff9aa6b8\226\137\136|r' or '') .. coin(m.total), right2 = yd(d), bar = m.total / top,
        p = p, spawns = X().multiSpawn and X().multiSpawn('c' .. m.npc), open = function() return GD.mob(m.npc) end,
        tip = mobTip(m) }
    end
  end

  -- questy
  local zones, unknown, logSum, logN = questZones(L)
  if zones[1] or logN > 0 or unknown > 0 then out[#out + 1] = { head = 'Questy (penize + odmeny)' } end
  if logN > 0 then
    out[#out + 1] = { icon = ICON.quest, title = ('Questy v logu (%d)'):format(logN), right = coin(logSum),
      sub = 'penize presne podle hry + cena odmen', open = function() return X().active() end }
  end
  local ztop = zones[1] and math.max(1, zones[1].total) or 1
  for i, z in ipairs(zones) do
    if i > 6 then break end
    local d = me and R().dist(me, z.p.w)
    local hr = (z.nsec >= 3 and z.sec > 0) and ((', \226\137\136%s/h'):format(coin(z.total / (z.sec * z.n / z.nsec) * 3600))) or ''
    local tip = { { 'Celkem', coin(z.total) }, { '  penize', (z.est and '\226\137\136' or '') .. coin(z.money) },
      { '  odmeny (itemy)', coin(z.items) }, { 'Questu', tostring(z.n) } }
    if z.best then
      local it = DB().item[z.best]
      tip[#tip + 1] = { 'Nejcennejsi odmena', ('%s (%s)'):format(it and it[1] or '?', coin(z.bestV or 0)) }
    end
    tip[#tip + 1] = { 'Odmeny: u volby nejdrazsi kus, cena u obchodnika (vazane) nebo z aukce.' }
    out[#out + 1] = { icon = 'Interface\\Icons\\INV_Misc_Map_01', title = '|cffffd200' .. R().mapName(z.map) .. '|r',
      sub = ('%d questu%s'):format(z.n, hr), right = (z.est and '|cff9aa6b8\226\137\136|r' or '') .. coin(z.total), right2 = yd(d),
      bar = z.total / ztop, p = z.p, open = function() return X().zone(z.map) end, tip = tip }
  end
  if unknown > 0 then
    out[#out + 1] = { text = ('|cff9aa6b8+ %d questu 48+ bez znamych penez (Forever jim pridal goldy; addon si castku zapamatuje, az je vezmes nebo odevzdas).|r'):format(unknown) }
  end

  -- dungeony
  local runs = dungeonRuns(L)
  if runs[1] then
    out[#out + 1] = { head = 'Dungeony (behy hracu WoW Forever)' }
    for i, r in ipairs(runs) do
      if i > 5 then break end
      out[#out + 1] = { icon = ICON.dung, title = '|cffff9933' .. r.name .. '|r',
        sub = ('%s za beh (%d min), %s'):format(coin(r.val), math.floor(r.mins + 0.5),
          r.runs == 1 and '|cff9aa6b81 beh - malo dat|r' or (r.runs .. (r.runs < 5 and ' behy' or ' behu'))),
        right = coin(r.perHour) .. '/h',
        tip = { { 'Za beh', coin(r.val) }, { '  penize', coin(r.cp) }, { '  loot (obchodnik)', coin(r.vv) }, { '  questy', coin(r.qc) },
          { 'Za hodinu', coin(r.perHour) }, { 'Median behu hracu; epicke dropy cenou u obchodnika.' } } }
    end
  end

  -- suroviny, batoh, tipy
  for _, r in ipairs(gatherRows(me)) do out[#out + 1] = r end
  for _, r in ipairs(bagRows()) do out[#out + 1] = r end
  for _, r in ipairs(tipRows()) do out[#out + 1] = r end
  return out, 'Kde vydelat'
end

-- /cm goldy
function GD.open()
  if not (ns.Options and ns.Options.toggle and ns.Options.exploreShow) then
    for _, r in ipairs((GD.view())) do if r.title then ns.say(r.title .. (r.sub and r.sub ~= '' and (' - ' .. r.sub) or '') .. (r.right and ('  ' .. r.right) or '')) end end
    return
  end
  ns.Options.toggle('explore')
  local list, what = GD.view()
  ns.Options.exploreShow(list, what)
end
