-- ClaudeMaster: class questy a retezy (Pruzkumnik > Questy > Class questy / Retezy, /cm class)
-- Data z ForeverDB: trida questu (qx[2] / kategorie), predpoklady (qx[3] staci jeden, qx[4] vsechny), dalsi krok (qx[7]),
-- vylucujici se varianty (qx[5]), pozvanky (qx[6]). Questy spojene temito vazbami = jeden retez.
local ADDON, ns = ...
if not ns.enabled then return end
local pc, safe, safeNum = ns.pc, ns.safe, ns.safeNum

local Q = {}
ns.ClassQ = Q

local function R() return ns.Route end
local function X() return ns.Explore end
local function DB() return R() and R().DB and R().DB() end
local function myClass() local _, c = pc(UnitClass, 'player') return safe(c) end
local function lvl() return safeNum(pc(UnitLevel, 'player')) or 1 end

Q.CLASSES = { 'WARRIOR', 'PALADIN', 'HUNTER', 'ROGUE', 'PRIEST', 'SHAMAN', 'MAGE', 'WARLOCK', 'DRUID' }
local NAME = { WARRIOR = 'Warrior', PALADIN = 'Paladin', HUNTER = 'Hunter', ROGUE = 'Rogue', PRIEST = 'Priest',
  SHAMAN = 'Shaman', MAGE = 'Mage', WARLOCK = 'Warlock', DRUID = 'Druid' }
Q.NAME = NAME
local ICON = {
  done = 'Interface\\RaidFrame\\ReadyCheck-Ready', log = 'Interface\\GossipFrame\\ActiveQuestIcon',
  ready = 'Interface\\GossipFrame\\AvailableQuestIcon', level = 'Interface\\Icons\\INV_Misc_PocketWatch_01',
  locked = 'Interface\\Icons\\INV_Misc_Key_03', spell = 'Interface\\Icons\\INV_Misc_Book_09',
}

-- kouzla z questu: ForeverDB je nema (jen itemy), hra je rekne jen u nekterych questu (GetQuestRewardSpells)
local SPELL = {
  -- warlock
  [1470] = 'Summon Imp', [1485] = 'Summon Imp', [1598] = 'Summon Imp', [1599] = 'Summon Imp',
  [1471] = 'Summon Voidwalker', [1504] = 'Summon Voidwalker', [1689] = 'Summon Voidwalker',
  [1474] = 'Summon Succubus', [1513] = 'Summon Succubus', [1739] = 'Summon Succubus',
  [65597] = 'Summon Incubus', [65603] = 'Summon Incubus', [65604] = 'Summon Incubus',
  [1795] = 'Summon Felhunter', [4490] = 'Felsteed (mount)', [7603] = 'Inferno', [7583] = 'Ritual of Doom',
  [7631] = 'Dreadsteed (epicky mount)',
  -- paladin
  [1785] = 'Redemption', [1788] = 'Redemption', [1661] = 'Warhorse (mount)', [94971] = 'Warhorse (mount)',
  [7647] = 'Charger (epicky mount)', [97185] = 'Charger (epicky mount)',
  -- druid
  [6001] = 'Bear Form', [6002] = 'Bear Form', [6125] = 'Cure Poison', [6130] = 'Cure Poison',
  [5061] = 'Aquatic Form', [31] = 'Aquatic Form', [94638] = 'Bear Form',
  [98731] = 'Cat Form', [98738] = 'Cat Form', [98739] = 'Cat Form',
  -- warrior
  [1665] = 'Defensive Stance', [1678] = 'Defensive Stance', [1683] = 'Defensive Stance', [1498] = 'Defensive Stance',
  [1719] = 'Berserker Stance',
  -- hunter
  [6081] = 'ovladani peta (krmeni, trenink)', [6086] = 'ovladani peta (krmeni, trenink)', [6089] = 'ovladani peta (krmeni, trenink)',
  [6103] = 'ovladani peta (krmeni, trenink)', [94793] = 'ovladani peta (krmeni, trenink)', [94050] = 'ovladani peta (krmeni, trenink)',
}
Q.SPELL = SPELL
-- itemy z questu, ktere ForeverDB nezna (jen jmeno, overeno na webu)
local ITEMTXT = { [81924] = 'Seed of Renewal (trinket)' }
-- priest: quest se jmenuje jako kouzlo, ktere te nauci (rasova kouzla)
local SPELLTITLE = { ['Desperate Prayer'] = true, ['Divine Grace'] = true, ['Confounding Flash'] = true, ['Hex of Weakness'] = true,
  ['Touch of Weakness'] = true, ['Stars of Elune'] = true, ['Arcane Feedback'] = true, ['Dark Sacrifice'] = true, ['Chastise'] = true,
  ['Contingency Plan'] = true, ["Elune's Grace"] = true, ['Shadowguard'] = true }

local function qname(q) local i = DB().quest[q] return i and i[1] or ('#' .. q) end
local function row(q) local x = DB().qx[q] return type(x) == 'table' and x or {} end
local function tbl(v) return type(v) == 'table' and v or {} end

local function spellsOf(q)
  local nm = DB().quest[q] and DB().quest[q][1]
  if SPELL[q] then return { SPELL[q] } end
  if nm and SPELLTITLE[nm] and R().questClass(q) == 'PRIEST' then return { nm } end
  local out = {}
  local l = C_QuestInfoSystem and C_QuestInfoSystem.GetQuestRewardSpells and pc(C_QuestInfoSystem.GetQuestRewardSpells, q)
  for _, id in ipairs(tbl(l)) do
    local f = C_Spell and C_Spell.GetSpellName or GetSpellInfo
    local n = safeNum(id) and f and safe(pc(f, id))
    if type(n) == 'string' then out[#out + 1] = n end
  end
  return out
end
Q.spellsOf = spellsOf

-- itemy z odmeny questu: { {id, choice} }
local revRew
local function itemsOf(q)
  local D, out = DB(), {}
  local r = tbl(D.qrw[q])
  for _, id in ipairs(tbl(r[3])) do out[#out + 1] = { id = id, choice = true } end
  for _, id in ipairs(tbl(r[4])) do out[#out + 1] = { id = id } end
  -- rew zna i nove Forever odmeny, ktere v qrw chybi (Idol of Shifting Tides z Aquatic Form)
  if not revRew then
    revRew = {}
    for it, qs in pairs(D.rew or {}) do for _, k in ipairs(qs) do revRew[k] = revRew[k] or {} table.insert(revRew[k], it) end end
  end
  local have = {}
  for _, e in ipairs(out) do have[e.id] = true end
  for _, id in ipairs(revRew[q] or {}) do if not have[id] then out[#out + 1] = { id = id } end end
  return out
end

-- Dragonslayer's Helm / Shield / Lance: zbytek ze Season of Discovery (zadavatel nestoji nikde ve svete, zadna odmena, na webech Foreveru nejsou)
local NOTREAL = { [78132] = true, [78133] = true, [78134] = true }
-- pomocny krok: opakovatelny quest, ktery klient Foreveru nema v seznamu, ale retez ho potrebuje (Tome of Divinity,
-- Seeking the Kor Gem, Bailor's Ore Shipment, Earth Sapta). Hra ho nikdy neoznaci za hotovy.
local function helper(q)
  local D = DB()
  local fl = type(D.qflag) == 'table' and D.qflag[q]
  return type(D.qnoclient) == 'table' and D.qnoclient[q] ~= nil and type(fl) == 'string' and fl:find('p', 1, true) ~= nil
end
-- quest skoro pro vsechny tridy (Vile Familiars: vsechny krome warlocka) neni class quest
local function manyClasses(q)
  local m, n = safeNum(row(q)[2]) or 0, 0
  while m > 0 do n = n + m % 2 m = math.floor(m / 2) end
  return n > 3
end

-- jde quest pro tuhle tridu / frakci vubec vzit?
local function usable(q)
  local D = DB()
  if NOTREAL[q] or manyClasses(q) then return false end
  local info = D.quest[q]
  if not info or type(info[1]) ~= 'string' or info[1]:find('^<') then return false end
  local fl = type(D.qflag) == 'table' and D.qflag[q]
  if type(fl) == 'string' and fl:find('u', 1, true) then return false end
  if not R().classOk(q) then return false end
  local g = D.qg[q]
  if g and g[1] then
    local ok = false
    for _, k in ipairs(g) do if R().factionOk(k) then ok = true break end end
    if not ok then return false end
  end
  return R().questObtainable(q, helper(q))
end

-- vazby questu na predchozi: x[3], x[4] (zaporne = "nesmi byt", preskocit) a x[7] opacne
local function build(set)
  local pre, par = {}, {}
  for q in pairs(set) do pre[q] = {} par[q] = q end
  local function find(a) while par[a] ~= a do par[a] = par[par[a]] a = par[a] end return a end
  local function join(a, b) local x, y = find(a), find(b) if x ~= y then par[x] = y end end
  for q in pairs(set) do
    local x = row(q)
    for _, k in ipairs({ 3, 4 }) do for _, p in ipairs(tbl(x[k])) do if set[p] and p ~= q then pre[q][p] = true join(q, p) end end end
    for _, k in ipairs({ 6, 7 }) do
      local n = tonumber(x[k])
      if n and set[n] and n ~= q then pre[n][q] = true join(q, n) end
    end
    -- vedlejsi krok behem jineho questu (Seeking the Kor Gem behem The Test of Righteousness)
    local par17 = tonumber(x[17])
    if par17 and set[par17] and par17 ~= q then pre[q][par17] = true join(q, par17) end
    -- stejny quest u vic zadavatelu (vylucuji se)
    for _, e in ipairs(tbl(x[5])) do if set[e] and e ~= q and qname(e) == qname(q) then join(q, e) end end
  end
  local groups = {}
  for q in pairs(set) do local r = find(q) groups[r] = groups[r] or {} table.insert(groups[r], q) end
  -- poradi v retezu: hloubka (nejdelsi cesta od zacatku), level, id
  for _, g in pairs(groups) do
    local dep = {}
    local function depth(q, on)
      if dep[q] then return dep[q] end
      if on[q] then return 0 end
      on[q] = true
      local m = 0
      for p in pairs(pre[q]) do m = math.max(m, depth(p, on) + 1) end
      on[q] = nil dep[q] = m
      return m
    end
    for _, q in ipairs(g) do depth(q, {}) end
    table.sort(g, function(a, b)
      if dep[a] ~= dep[b] then return dep[a] < dep[b] end
      local la, lb = DB().quest[a][2] or 0, DB().quest[b][2] or 0
      if la ~= lb then return la < lb end
      return a < b
    end)
  end
  return groups, pre
end

-- stav kroku retezu: done / skip (jina varianta uz hotova) / log / ready / level / locked
local function states(g, pre, L, own)
  local st, inG = {}, {}
  for _, q in ipairs(g) do inG[q] = true end
  if not own then return st end
  local inLog = R().inLogSet()
  for _, q in ipairs(g) do st[q] = (R().done(q) and 'done') or (inLog[q] and 'log') or nil end
  local function gone(q)
    if st[q] then return false end
    local x = row(q)
    for _, e in ipairs(tbl(x[5])) do if R().done(e) or inLog[e] then return true end end
    local b = tonumber(x[6])
    return b ~= nil and b > 0 and (R().done(b) or inLog[b] ~= nil)
  end
  for _, q in ipairs(g) do if gone(q) then st[q] = 'skip' end end
  -- hotovy / rozdelany krok = jeho jediny predchozi krok je hotovy (i kdyz ho hra neoznaci)
  local function mark(q, seen)
    local one, n = nil, 0
    for p in pairs(pre[q]) do if st[p] ~= 'skip' and tonumber(row(p)[6]) ~= q then one = p n = n + 1 end end
    if n == 1 and not seen[one] then
      seen[one] = true
      if st[one] ~= 'log' then st[one] = 'done' end
      mark(one, seen)
    end
  end
  for i = #g, 1, -1 do if st[g[i]] == 'done' or st[g[i]] == 'log' then mark(g[i], {}) end end
  -- pomocny krok uz neni potreba, kdyz mas hotovy nebo rozdelany nejaky krok po nem (nebo cely zbytek retezu)
  local rest, left = false, false
  for _, q in ipairs(g) do if not helper(q) then rest = true if st[q] ~= 'done' and st[q] ~= 'skip' then left = true end end end
  local after = false
  for i = #g, 1, -1 do
    local q = g[i]
    if not helper(q) then after = after or st[q] == 'done' or st[q] == 'log'
    elseif st[q] ~= 'log' and (after or (rest and not left)) then st[q] = 'skip' end
  end
  local function isDone(p) return st[p] == 'done' or (not inG[p] and R().done(p)) end
  for _, q in ipairs(g) do
    if not st[q] then
      local x, ok = row(q), true
      local any, has = false, false
      for _, p in ipairs(tbl(x[3])) do
        if DB().quest[p] and R().classOk(p) and not R().questGone(p) then has = true if isDone(p) then any = true end end
      end
      if has and not any then ok = false end
      for _, p in ipairs(tbl(x[4])) do if p > 0 and DB().quest[p] and R().classOk(p) and not R().questGone(p) and not isDone(p) then ok = false end end
      -- krok, na ktery odkazuje predchozi (x[7]), i kdyz ho ForeverDB jako predpoklad neuvadi
      if ok and not has and not tbl(x[4])[1] then
        local need, got = false, false
        for p in pairs(pre[q]) do
          if tonumber(row(p)[7]) == q and tonumber(row(p)[6]) ~= q then need = true if isDone(p) then got = true end end
        end
        if need and not got then ok = false end
      end
      local par17 = tonumber(x[17])
      if par17 and inG[par17] and not inLog[par17] then ok = false end
      if not ok then st[q] = 'locked'
      elseif (DB().quest[q][3] or 1) > L then st[q] = 'level'
      elseif R().moreOk and not R().moreOk(q, inLog) then
        -- moreOk zna i profesi a reputaci; predchozi kroky uz jsou overene vyse
        st[q] = (tbl(x[14])[1] or tbl(x[19])[1]) and 'locked' or 'ready'
      else st[q] = 'ready' end
    end
  end
  return st
end

-- vylepseni itemu; item, ktery hra jeste nenacetla, vyzadat a seznam pak prekreslit (refresh)
local missing = false
local function pctOf(id)
  if C_Item and C_Item.IsItemDataCachedByID and ns.safeBool(pc(C_Item.IsItemDataCachedByID, id)) == false then
    missing = true
    if C_Item.RequestLoadItemDataByID then pc(C_Item.RequestLoadItemDataByID, id) end
    return nil
  end
  return X().evalItem and X().evalItem(id)
end
local function refresh(cb, f, try)
  if not (cb and missing and C_Timer) or try > 3 then return end
  C_Timer.After(try, function() pcall(function() cb((f(cb, try + 1))) end) end)
end

-- jeden retez: souhrn pro seznam
local function summary(g, pre, L, own)
  local D = DB()
  local st = states(g, pre, L, own)
  local c = { g = g, pre = pre, st = st, n = 0, done = 0, own = own, spells = {}, items = {} }
  -- stejny quest u vic zadavatelu pocitat jednou
  c.alt = {}
  local byName = {}
  c.steps = {}
  local function rank(q) local s = st[q] return s == 'done' and 1 or s == 'log' and 2 or s == 'skip' and 9 or 5 end
  for _, q in ipairs(g) do
    local prev = byName[qname(q)]
    local same = false
    if prev then for _, e in ipairs(tbl(row(q)[5])) do if e == c.steps[prev] then same = true end end end
    if same then
      local old = c.steps[prev]
      local keep, drop = old, q
      if rank(q) < rank(old) then keep, drop = q, old end
      c.steps[prev] = keep
      c.alt[keep] = c.alt[old] or c.alt[q] or {}
      table.insert(c.alt[keep], drop)
    else
      c.steps[#c.steps + 1] = q
      byName[qname(q)] = #c.steps
    end
  end
  local seenS, seenI = {}, {}
  local minNext
  for _, q in ipairs(c.steps) do
    local s = st[q]
    local i = D.quest[q]
    if s ~= 'skip' then
      c.n = c.n + 1
      if s == 'done' then c.done = c.done + 1 else
        if s == 'log' then c.log = true elseif s == 'ready' then c.ready = true
        elseif s == 'level' then minNext = math.min(minNext or 99, i[3] or 1) end
      end
      if (i[2] or 0) > 0 then c.lo = math.min(c.lo or 99, i[2]) c.hi = math.max(c.hi or 0, i[2]) end
      c.minLv = math.min(c.minLv or 99, i[3] or 1)
    end
    for _, sp in ipairs(spellsOf(q)) do if not seenS[sp] then seenS[sp] = true c.spells[#c.spells + 1] = { name = sp, q = q } end end
    if ITEMTXT[q] then c.spells[#c.spells + 1] = { name = ITEMTXT[q], q = q, item = true } end
    -- material z pomocnych kroku (Purified Kor Gem, Earth Sapta) neni odmena
    for _, it in ipairs(helper(q) and {} or itemsOf(q)) do
      local d = D.item[it.id]
      if not seenI[it.id] and d and type(d[1]) == 'string' and d[1] ~= '?' then
        seenI[it.id] = true
        c.items[#c.items + 1] = { id = it.id, choice = it.choice, q = q, qual = d[2] or 1, gear = (d[7] or 0) > 0 }
      end
    end
  end
  c.lo, c.hi, c.minLv, c.next = c.lo or 0, c.hi or 0, c.minLv or 1, minNext
  -- jmeno: posledni krok retezu
  local last = c.steps[#c.steps]
  for i = #c.steps, 1, -1 do if not helper(c.steps[i]) then last = c.steps[i] break end end
  c.name = qname(last)
  c.state = not own and 'info' or (c.done >= c.n and 'done') or (c.log and 'log') or (c.ready and 'ready') or (c.next and 'level') or 'locked'
  table.sort(c.items, function(a, b)
    if a.gear ~= b.gear then return a.gear end
    if a.qual ~= b.qual then return a.qual > b.qual end
    return a.id < b.id
  end)
  if own and c.state ~= 'done' then
    for _, it in ipairs(c.items) do
      if it.gear and st[it.q] ~= 'done' and st[it.q] ~= 'skip' then
        local p = pctOf(it.id)
        if p and (not c.best or p > c.best) then c.best = p end
      end
    end
  end
  return c
end

local function getText(c, max)
  local t = {}
  for _, s in ipairs(c.spells) do t[#t + 1] = (s.item and '|cff1eff00' or '|cff71d5ff') .. s.name .. '|r' end
  for _, it in ipairs(c.items) do if it.gear or #t == 0 then t[#t + 1] = X().itemName(it.id) end end
  local n = #t
  while #t > (max or 3) do table.remove(t) end
  return table.concat(t, ', ') .. (n > #t and (' +%d'):format(n - #t) or '')
end

local LABEL = { done = '|cff40ff60hotovo|r', log = '|cff66ccffv logu|r', ready = '|cffffd200muzes vzit|r', locked = '|cff808080zamceno|r',
  skip = '|cff808080neni potreba|r' }

-- detail retezu: co ziskas, kroky, kde zacit
local detail
detail = function(c, cls)
  local D, out = DB(), {}
  local me = R().playerPos and R().playerPos()
  out[1] = { hero = true, icon = (c.items[1] and X().itemIcon(c.items[1].id)) or ICON.spell, title = '|cffffd200' .. c.name .. '|r',
    sub = ('%s, level %d%s%s'):format(c.n > 1 and ('%d kroku'):format(c.n) or 'jeden quest', c.lo, c.hi > c.lo and ('-' .. c.hi) or '',
      c.own and (' - hotovo %d z %d'):format(c.done, c.n) or (cls and (' - ' .. (NAME[cls] or cls)) or '')) }
  if c.spells[1] or c.items[1] then out[#out + 1] = { head = 'Co ziskas', style = 'loot' } end
  for _, s in ipairs(c.spells) do
    out[#out + 1] = { icon = ICON.spell, title = (s.item and '|cff1eff00' or '|cff71d5ff') .. s.name .. '|r', sub = (s.item and 'odmena - ' or 'nauci te quest ') .. qname(s.q), link = 'quest:' .. s.q,
      open = function() return X().quest(s.q) end }
  end
  for _, it in ipairs(c.items) do
    local sub = (it.choice and 'na vyber' or 'odmena') .. ' - ' .. qname(it.q)
    if c.own then out[#out + 1] = X().itemRow(it.id, sub, me)
    else
      out[#out + 1] = { icon = X().itemIcon(it.id), title = X().itemName(it.id), sub = sub, link = 'item:' .. it.id,
        open = function() return X().item(it.id) end }
    end
  end
  -- predchozi questy mimo retez (napr. obecny quest pred class questem)
  local inG, outer, seen = {}, {}, {}
  for _, q in ipairs(c.g) do inG[q] = true end
  for _, q in ipairs(c.steps) do
    for _, p in ipairs(tbl(row(q)[3])) do
      if not inG[p] and not seen[p] and D.quest[p] and not R().questGone(p) and (R().classOk(p) or not c.own) and not (c.own and R().done(p)) then seen[p] = true outer[#outer + 1] = p end
    end
  end
  if outer[1] then
    out[#out + 1] = { head = 'Nejdriv musis mit hotove' }
    for i, p in ipairs(outer) do if i > 8 then break end local r = X().qrow(p, me) if r then out[#out + 1] = r end end
  end
  out[#out + 1] = { head = 'Kroky', style = 'steps' }
  for i, q in ipairs(c.steps) do
    local r = X().qrow(q, me)
    if r then
      local s = c.st[q]
      local info = D.quest[q]
      local tag = R().questTag and R().questTag(q)
      local lab = s == 'level' and ('|cffff8855od levelu %d|r'):format(info[3] or 1) or LABEL[s] or ('od levelu %d'):format(info[3] or 1)
      r.icon = ICON[s] or ICON.ready
      r.title = ('%d. |cff9aa6b8[%d]|r %s%s'):format(i, info[2] or 0, info[1], (tag == 'dungeon' or tag == 'raid') and (' |cffff9933' .. tag .. '|r')
        or (tag == 'elite' and ' |cffff9933elitni|r' or ''))
      local alt = c.alt[q] and #c.alt[q] or 0
      r.sub = lab .. ' - ' .. r.sub .. (alt > 0 and (' (nebo %d dalsi zadavatele)'):format(alt) or '')
      out[#out + 1] = r
    end
  end
  return out, c.name
end
Q.detail = detail

local function listRow(c, cls)
  local get = getText(c)
  local prog
  if c.state == 'done' then prog = '|cff40ff60hotovo|r'
  elseif c.state == 'level' then prog = ('|cffff8855od levelu %d|r'):format(c.next)
  elseif c.state == 'locked' then prog = '|cff808080zamceno|r'
  elseif c.state == 'info' then prog = ('od levelu %d'):format(c.minLv)
  else prog = c.log and '|cff66ccffv logu|r' or '|cffffd200muzes vzit|r' end
  if c.n > 1 then prog = (c.own and ('%d/%d '):format(c.done, c.n) or ('%d kroku, '):format(c.n)) .. prog end
  local icon = (c.state == 'done' and ICON.done) or (c.items[1] and c.items[1].gear and X().itemIcon(c.items[1].id)) or (c.spells[1] and ICON.spell)
    or (c.items[1] and X().itemIcon(c.items[1].id)) or 'Interface\\GossipFrame\\AvailableQuestIcon'
  return { icon = icon, title = ('|cff9aa6b8[%d+]|r %s'):format(c.minLv, c.name),
    sub = prog .. (get ~= '' and (' - ' .. get) or ''), right = c.best and c.best > 0.02 and X().pctText(c.best) or '',
    tip = get ~= '' and ('Ziskas: ' .. getText(c, 12)) or 'Bez itemu a kouzla (XP, penize, reputace).',
    open = function() return detail(c, cls) end }
end

local function withClass(cls, own, f, ...)
  R().asClass = (not own) and cls or nil
  local ok, a, b = pcall(f, ...)
  R().asClass = nil
  if not ok then error(a, 0) end
  return a, b
end

-- questy tridy (cls nil = moje); vraci seznam retezu
function Q.chains(cls)
  local mine = myClass()
  cls = cls or mine
  local own = cls == mine
  return withClass(cls, own, function()
    local set = {}
    for q in pairs(DB().quest) do
      if R().questClass(q) == cls and usable(q) then set[q] = true end
    end
    local groups, pre = build(set)
    local out, L = {}, lvl()
    for _, g in pairs(groups) do out[#out + 1] = summary(g, pre, L, own) end
    return out
  end), own
end

-- co se odemkne na kterem levelu (LevelUp.lua): { [level] = { {q, c = retez, st, more} } }, z retezu jen prvni krok na danem levelu
function Q.unlocks(cls)
  local list, own = Q.chains(cls)
  local out = {}
  for _, c in ipairs(list) do
    local eff = {}
    -- skutecny level kroku: i kdyz ma nizsi vlastni level, ceka na predchozi (x[3] staci jeden, ostatni vazby vsechny)
    local function lv(q, on)
      if eff[q] then return eff[q] end
      local m = DB().quest[q][3] or 1
      if on[q] then return m end
      on[q] = true
      local any, isAny = nil, {}
      for _, p in ipairs(tbl(row(q)[3])) do isAny[p] = true end
      for p in pairs(c.pre[q] or {}) do
        local l = lv(p, on)
        if isAny[p] then any = math.min(any or 99, l) else m = math.max(m, l) end
      end
      on[q] = nil
      eff[q] = math.max(m, any or 1)
      return eff[q]
    end
    local at = {}
    for i, q in ipairs(c.steps) do
      local s = c.st[q]
      if s ~= 'done' and s ~= 'skip' then
        local l = lv(q, {})
        if at[l] then at[l].more = at[l].more + 1
        else
          at[l] = { q = q, c = c, st = s, more = 0, first = i == 1 }
          out[l] = out[l] or {}
          table.insert(out[l], at[l])
        end
      end
    end
  end
  for _, l in pairs(out) do
    table.sort(l, function(a, b)
      local x, y = (a.c.spells[1] or a.c.items[1]) ~= nil, (b.c.spells[1] or b.c.items[1]) ~= nil
      if x ~= y then return x end
      return a.q < b.q
    end)
  end
  return out, own
end
Q.getText = getText

local SECT = { { 'log', 'Rozdelane' }, { 'ready', 'Muzes zacit' }, { 'level', 'Pozdeji (vyssi level)' }, { 'locked', 'Zamcene (chybi jiny quest, profese nebo reputace)' },
  { 'info', 'Questy a retezy' }, { 'done', 'Hotove' } }
local function byLevel(a, b)
  if a.minLv ~= b.minLv then return a.minLv < b.minLv end
  if a.lo ~= b.lo then return a.lo < b.lo end
  if a.name ~= b.name then return a.name < b.name end
  return a.steps[1] < b.steps[1]
end

function Q.view(cls, cb, try)
  if R() and R().load and not DB() then pcall(R().load) end
  if not DB() then return { { text = '|cffff8855Class questy potrebuji addon ForeverDB.|r' } }, 'Class questy' end
  cls = cls or myClass()
  missing = false
  local list, own = Q.chains(cls)
  refresh(cb, function(c2, t) return Q.view(cls, c2, t) end, try or 1)
  table.sort(list, byLevel)
  local out = {}
  if not own then
    out[1] = { text = ('|cff9aa6b8%s: vsechny class questy pro tvoji frakci (u rasovych questu zalezi na rase). Stav a vylepseni se ukazuji jen u tve tridy.|r'):format(NAME[cls] or cls) }
  end
  for _, s in ipairs(SECT) do
    local first = true
    -- nejdriv questy, ktere neco davaji (item / kouzlo), pak zbytek
    for pass = 1, 2 do
      for _, c in ipairs(list) do
        if c.state == s[1] and ((c.spells[1] or c.items[1]) ~= nil) == (pass == 1) then
          if first then out[#out + 1] = { head = s[2] } first = false end
          out[#out + 1] = listRow(c, cls)
        end
      end
    end
  end
  if #out == 0 or (not own and #out == 1) then out[#out + 1] = { text = '|cff9aa6b8Zadne class questy v ForeverDB.|r' } end
  return out, 'Class questy - ' .. (NAME[cls] or tostring(cls))
end

-- Retezy: vsechny questove retezy (3+ kroky), ktere jsou pro tebe a neco na nich ziskas; podle vylepseni
function Q.chainView(cb, try)
  if R() and R().load and not DB() then pcall(R().load) end
  if not DB() then return { { text = '|cffff8855Retezy potrebuji addon ForeverDB.|r' } }, 'Retezy' end
  local L = lvl()
  local set = {}
  for q, i in pairs(DB().quest) do
    if not R().isRepeatable(q) and usable(q) then set[q] = true end
  end
  local groups, pre = build(set)
  missing = false
  local list = {}
  for _, g in pairs(groups) do
    local lo, hi = 99, 0
    for _, q in ipairs(g) do
      local i = DB().quest[q]
      lo = math.min(lo, i[3] or 1) hi = math.max(hi, i[2] or 0)
    end
    -- pro tvuj level: jde zacit do +3 levelu a konec neni davno sedy (na 60 od konce 50)
    if #g >= 3 and lo <= L + 3 and hi >= L - 10 then
      local c = summary(g, pre, L, true)
      if c.n >= 3 and c.state ~= 'done' and (c.spells[1] or (c.items[1] and c.items[1].gear)) then list[#list + 1] = c end
    end
  end
  refresh(cb, Q.chainView, try or 1)
  table.sort(list, function(a, b)
    local x, y = a.best or -1, b.best or -1
    if x <= 0.02 then x = 0 end
    if y <= 0.02 then y = 0 end
    if x ~= y then return x > y end
    return byLevel(a, b)
  end)
  local out = {}
  for _, s in ipairs(SECT) do
    local first, n = true, 0
    for _, c in ipairs(list) do
      if c.state == s[1] and n < 60 then
        if first then out[#out + 1] = { head = s[2] } first = false end
        n = n + 1
        out[#out + 1] = listRow(c)
      end
    end
  end
  if not out[1] then out[1] = { text = '|cff9aa6b8Zadny retez s vybavenim pro tvuj level.|r' } end
  return out, 'Retezy'
end

-- /cm class [trida]
function Q.open(arg)
  local cls
  arg = (arg or ''):lower():gsub('%s', '')
  if arg ~= '' then for _, c in ipairs(Q.CLASSES) do if c:lower():find(arg, 1, true) == 1 then cls = c end end end
  if not (ns.Options and ns.Options.toggle) then return end
  ns.Options.toggle('explore')
  if ns.Options.classQuests then ns.Options.classQuests(cls) end
end
