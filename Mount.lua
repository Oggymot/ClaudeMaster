-- ClaudeMaster: pruvodce questy na epicky class mount (Pruzkumnik > Questy > Epicky mount, /cm dreadsteed)
-- Warlock: Dreadsteed of Xoroth. Kde jsi: hotove questy (IsQuestFlaggedCompleted), questy v logu (cile s pocty),
-- co uz jde vzit (predpoklady), materialy v bagu / bance / u altu a co dal.
-- ID questu, itemu a cen overene v ForeverDB (qx predpoklady, vendor Gorzeeki / Ur'dan) a DungeonJournal (popisy).
local ADDON, ns = ...
if not ns.enabled then return end
local pc, safe, safeNum, safeBool = ns.pc, ns.safe, ns.safeNum, ns.safeBool

local M = {}
ns.Mount = M

local function R() return ns.Route end
local function DB() return R() and R().DB and R().DB() end

local SPELL_DREADSTEED = 23161
local SHARD = 6265

local MZ = "Mor'zul Bloodbringer (Altar of Storms, Burning Steppes)"
local GZ = 'Gorzeeki Wildeyes (vedle Mor\'zula, Burning Steppes)'
local BH = 'Lord Banehollow (Shadow Hold, Jaedenar, Felwood)'
local SP = 'Dreadsteed Spirit (po ritualu, Dire Maul West)'
local TR = 'trener demonu v hlavnim meste'
-- kroky retezu v poradi; pre = vsechny musi byt hotove; items = { {item, kolik} } co odevzdat / mit s sebou;
-- gold = kolik stoji nakup u vendora (ForeverDB: Shadowy Potion 6 g, Stardust 150 g, Jar 150 g, Lodestone 50 g, Glyphs 50 g)
local STEPS = {
  { q = 7562, from = TR, to = MZ, name = "Mor'zul Bloodbringer", pre = {},
    how = "Vezmi quest u trenera demonu v hlavnim meste a dojdi za Mor'zulem Bloodbringerem (Altar of Storms, severozapad Burning Steppes)." },
  { q = 7563, from = MZ, to = MZ, name = 'Rage of Blood', pre = { 7562 }, items = { { 18590, 30 } },
    how = "Nasbirej 30x Raging Beast's Blood z owlbeastu ve Winterspringu a vrat se za Mor'zulem." },
  { q = 7564, from = MZ, to = GZ, name = 'Wildeyes', pre = { 7563 },
    how = "Case of Blood odnes Gorzeeki Wildeyesovi - stoji hned vedle Mor'zula." },
  { q = 7623, from = GZ, to = BH, name = 'Lord Banehollow', pre = { 7564 }, items = { { 18802, 1 } }, gold = 6,
    how = "Kup u Gorzeekiho Shadowy Potion (asi 6 g), v Jaedenaru (Felwood) ho vypij a projdi az dolu do Shadow Hold za Lordem Banehollowem. S lektvarem te demoni nechaji byt." },
  { q = 7624, from = BH, to = BH, name = 'Ulathek the Traitor', pre = { 7623 },
    how = "Zabij Ulatheka v Shadow Hold a srdce (The Traitor's Heart) vrat Banehollowovi." },
  { q = 7625, from = BH, to = GZ, name = 'Xorothian Stardust', pre = { 7624 }, gold = 150,
    how = "Kup Xorothian Stardust u Ur'dana (hned u Banehollowa, 150 g) a odnes ho Gorzeekimu do Burning Steppes." },
  { q = 7626, from = MZ, to = GZ, name = 'Bell of Dethmoora', pre = { 7564 }, items = { { 9264, 10 } },
    how = '10x Elixir of Shadow Power (alchymie nebo aukce) pro Gorzeekiho. Quest das u Mor\'zula.' },
  { q = 7627, from = MZ, to = GZ, name = 'Wheel of the Black March', pre = { 7564 }, items = { { 14344, 6 }, { 11370, 25 } },
    how = '6x Large Brilliant Shard a 25x Dark Iron Ore pro Gorzeekiho. Quest das u Mor\'zula.' },
  { q = 7628, from = MZ, to = GZ, name = 'Doomsday Candle', pre = { 7564 }, items = { { 15416, 35 } },
    how = '35x Black Dragonscale pro Gorzeekiho (aukce, nebo draci v Burning Steppes / UBRS). Quest das u Mor\'zula.' },
  { q = 7629, from = GZ, to = GZ, name = 'Imp Delivery', pre = { 7625 },
    how = "Gorzeeki ti zdarma pujci Imp in a Jar. Ve Scholomance dojdi do laboratore Rase Frostwhispera, pouzij sklenici u alchymistickeho stolu, pockej na pergamen a sklenici vrat Gorzeekimu. Ras nemusi umrit; potrebujes Skeleton Key (nebo nekoho s nim) a skupinu." },
  { q = 7630, from = GZ, to = GZ, name = 'Arcanite', pre = { 7626, 7627, 7628 }, items = { { 12360, 3 } },
    how = '3x Arcanite Bar pro Gorzeekiho. Dostanes za to Black Lodestone.' },
  { q = 7631, from = MZ, to = SP, name = 'Dreadsteed of Xoroth', pre = { 7629, 7630 }, gold = 250,
    items = { { 18663, 1 }, { 18629, 1 }, { 18670, 1 }, { SHARD, 15 } },
    how = "U Gorzeekiho kup J'eevee's Jar (150 g), Black Lodestone (50 g) a Xorothian Glyphs (50 g) - jde to bez nakupu, kdyz s tebou pujde jiny warlock, ktery je ma. "
      .. "Dire Maul West (Crescent Key, rogue s lockpickingem, nebo zevnitr): znic 5 krystalu, zabij Immol'thara, pak v jeho vezeni otevri J'eevee's Jar. "
      .. "Zvon, kolo a svice dobijej Black Lodestonem (stoji Soul Shard, 3 s cast, prerusi ho dmg), branis se proti vlnam impu a Dreadguardu asi 6 minut. "
      .. "Pak Glyphy privolaji Xorothian Dreadsteeda (v pulce prijde Lord Hel'nurath) - zabij oba a promluv s duchem kone. Vezmi 10-15 Soul Shardu a skupinu 5 lidi." },
}
local BY = {}
for i, s in ipairs(STEPS) do s.i = i BY[s.q] = s end
M.STEPS = STEPS

-- trener demonu (pickup 7562) podle frakce
local TRAINER = {
  Alliance = 'Spackle Thornberry (Stormwind) nebo Jubahl Corpseseeker (Ironforge)',
  Horde = 'Martha Strain (Undercity) nebo Kurgul (Orgrimmar)',
}

local function known(spell)
  if IsPlayerSpell and safeBool(pc(IsPlayerSpell, spell)) == true then return true end
  if IsSpellKnown and safeBool(pc(IsSpellKnown, spell)) == true then return true end
  return false
end
local function flagged(q) return R() and R().done and R().done(q) or false end
local function itemName(id)
  local D = DB()
  local it = D and D.item and D.item[id]
  local n = it and it[1]
  if not n and C_Item and C_Item.GetItemNameByID then n = safe(pc(C_Item.GetItemNameByID, id)) end
  if not n and GetItemInfo then n = safe(pc(GetItemInfo, id)) end
  return n or ('#' .. id)
end
local function itemIcon(id)
  local f = (C_Item and C_Item.GetItemIconByID) or GetItemIcon
  return (f and pc(f, id)) or 'Interface\\Icons\\INV_Misc_QuestionMark'
end
local function counts(id)
  if ns.Raid and ns.Raid.counts then return ns.Raid.counts(id) end
  local f = (C_Item and C_Item.GetItemCount) or GetItemCount
  return f and safeNum(pc(f, id, true)) or 0, 0
end
local function bagCount(id)
  local f = (C_Item and C_Item.GetItemCount) or GetItemCount
  return f and safeNum(pc(f, id)) or 0
end

-- stav vsech kroku: done / log / ready / locked; hotovy pozdejsi krok = i vsechny pred nim hotove
function M.state()
  local inLog = (R() and R().inLogSet and R().inLogSet()) or {}
  -- R.inLogSet potrebuje ForeverDB; bez ni projdi log primo
  if not next(inLog) and C_QuestLog and C_QuestLog.GetNumQuestLogEntries and C_QuestLog.GetInfo then
    local n = safeNum(pc(C_QuestLog.GetNumQuestLogEntries)) or 0
    for i = 1, n do
      local info = pc(C_QuestLog.GetInfo, i)
      local id = type(info) == 'table' and safeNum(info.questID)
      if id and BY[id] then inLog[id] = true end
    end
  end
  local all = known(SPELL_DREADSTEED)
  local st = {}
  for _, s in ipairs(STEPS) do st[s.q] = all and 'done' or (flagged(s.q) and 'done') or (inLog[s.q] and 'log') or nil end
  -- hotovy nebo rozpracovany krok => jeho predpoklady jsou hotove (i kdyz je hra neoznaci)
  local function mark(q, seen)
    for _, p in ipairs(BY[q].pre) do
      if not seen[p] then seen[p] = true st[p] = 'done' mark(p, seen) end
    end
  end
  for _, s in ipairs(STEPS) do if st[s.q] then mark(s.q, {}) end end
  for _, s in ipairs(STEPS) do
    if not st[s.q] then
      local ok = true
      for _, p in ipairs(s.pre) do if st[p] ~= 'done' then ok = false end end
      st[s.q] = ok and 'ready' or 'locked'
    end
  end
  return st, all
end

-- cile questu v logu ("12/30 Raging Beast's Blood")
local function objText(q)
  local l = R() and R().objectives and R().objectives(q)
  if not l then
    l = {}
    local raw = C_QuestLog and C_QuestLog.GetQuestObjectives and pc(C_QuestLog.GetQuestObjectives, q)
    for _, o in ipairs(type(raw) == 'table' and raw or {}) do
      l[#l + 1] = { text = safe(o.text) or '?', done = safeBool(o.finished) == true }
    end
  end
  local out, allDone = {}, #l > 0
  for _, o in ipairs(l) do
    if not o.done then allDone = false end
    local t = (o.have and o.need) and ('%s %d/%d'):format(o.text, o.have, o.need) or o.text
    out[#out + 1] = (o.done and '|cff40ff60' or '|cffffd200') .. t .. '|r'
  end
  return table.concat(out, ', '), allDone
end

-- nejblizsi NPC, ktery quest da / prijme (sipka na mape)
local function npcSpot(q, field)
  local D = DB()
  if not (D and D[field] and R().nearest) then return nil end
  local keys = {}
  for _, k in ipairs(D[field][q] or {}) do if not R().factionOk or R().factionOk(k) ~= false then keys[#keys + 1] = k end end
  if #keys == 0 then return nil end
  local p, d, k = R().nearest(keys, R().playerPos and R().playerPos())
  return p, d, k
end
local function where(p, d, k)
  if not p then return '' end
  local nm = k and R().npcName and R().npcName(k)
  local map = p.map and R().mapName and R().mapName(p.map)
  local t = table.concat({ nm or '', map or '' }, nm and map and ', ' or '')
  if d and d < 99999 then t = t .. (' (%d yd)'):format(math.floor(d + 0.5)) end
  return t
end

local ICON = {
  done = 'Interface\\RaidFrame\\ReadyCheck-Ready',
  log = 'Interface\\GossipFrame\\ActiveQuestIcon',
  ready = 'Interface\\GossipFrame\\AvailableQuestIcon',
  locked = 'Interface\\Icons\\INV_Misc_Key_03',
}
local LABEL = { done = '|cff40ff60hotovo|r', log = '|cff66ccffv logu|r', ready = '|cffffd200muzes vzit|r', locked = '|cff808080zamceno|r' }

local function stepRow(s, st, detail)
  local state = st[s.q]
  local sub, p, d, k
  if state == 'log' then
    local ot, fin = objText(s.q)
    p, d, k = npcSpot(s.q, 'qe')
    local w = where(p, d, k)
    sub = (fin and ('|cff40ff60splneno - odevzdej: |r' .. (w ~= '' and w or s.to))) or (ot ~= '' and (ot .. ' - odevzdat: ' .. s.to) or ('odevzdat: ' .. s.to))
  elseif state == 'ready' then
    p, d, k = npcSpot(s.q, 'qg')
    if s.q == 7562 then
      local fac = safe(pc(UnitFactionGroup, 'player'))
      sub = 'Vezmi u trenera demonu: ' .. (TRAINER[fac] or (TRAINER.Alliance .. ' / ' .. TRAINER.Horde))
    else
      local w = where(p, d, k)
      sub = 'Vezmi u: ' .. (w ~= '' and w or s.from)
    end
  elseif state == 'locked' then
    local miss = {}
    for _, q in ipairs(s.pre) do if st[q] ~= 'done' then miss[#miss + 1] = BY[q].name end end
    sub = '|cff808080nejdriv: ' .. table.concat(miss, ', ') .. '|r'
  else
    sub = ''
  end
  if detail and state ~= 'done' then sub = sub .. (sub ~= '' and '\n' or '') .. '|cffc8c8c8' .. s.how .. '|r' end
  local row = { icon = ICON[state], title = ('%d. %s %s'):format(s.i, s.name, LABEL[state] or ''), sub = sub,
    tip = s.how, link = 'quest:' .. s.q, p = p }
  if DB() and ns.Explore and ns.Explore.quest then row.open = function() return ns.Explore.quest(s.q) end end
  return row
end

-- materialy, ktere jeste potrebujes (jen kroky, ktere nejsou hotove)
local function shopping(st)
  local need, order = {}, {}
  local gold = 0
  for _, s in ipairs(STEPS) do
    if st[s.q] ~= 'done' then
      for _, it in ipairs(s.items or {}) do
        if not need[it[1]] then order[#order + 1] = it[1] end
        need[it[1]] = (need[it[1]] or 0) + it[2]
      end
      gold = gold + (s.gold or 0)
    end
  end
  return need, order, gold
end

function M.view()
  if R() and R().load and not DB() then pcall(R().load) end
  local _, cls = pc(UnitClass, 'player')
  cls = safe(cls)
  local out = {}
  if cls ~= 'WARLOCK' then
    out[1] = { text = '|cff9aa6b8Pruvodce Dreadsteedem je jen pro warlocka - prihlas se warlockem.|r' }
    return out, 'Epicky mount'
  end
  local st, all = M.state()
  local lvl = safeNum(pc(UnitLevel, 'player')) or 60
  local nDone = 0
  for _, s in ipairs(STEPS) do if st[s.q] == 'done' then nDone = nDone + 1 end end
  out[#out + 1] = { hero = true, icon = 'Interface\\Icons\\Ability_Mount_Dreadsteed', title = '|cffffd200Dreadsteed of Xoroth|r',
    sub = all and '|cff40ff60Dreadsteeda uz mas!|r' or ('hotovo %d z %d questu'):format(nDone, #STEPS) }
  if all then return out, 'Dreadsteed' end
  if lvl < 60 then
    out[#out + 1] = { icon = 'Interface\\Icons\\INV_Misc_PocketWatch_01', title = ('|cffff8855Retez jde vzit az na levelu 60 (ted %d).|r'):format(lvl),
      sub = 'Do te doby muzes sbirat materialy z nakupniho seznamu nize.' }
  end

  -- CO TED: rozpracovane a dostupne kroky
  out[#out + 1] = { head = 'Co ted' }
  local any = false
  for _, s in ipairs(STEPS) do
    if st[s.q] == 'log' or st[s.q] == 'ready' then any = true out[#out + 1] = stepRow(s, st, true) end
  end
  if not any then out[#out + 1] = { text = '|cff9aa6b8Nic dalsiho - zkontroluj zamcene kroky nize.|r' } end

  -- NAKUPNI SEZNAM
  local need, order, gold = shopping(st)
  if #order > 0 or gold > 0 then
    out[#out + 1] = { head = 'Co jeste potrebujes', style = 'loot' }
    for _, id in ipairs(order) do
      local all2, alts = counts(id)
      local bag = bagCount(id)
      local n = need[id]
      local col = all2 >= n and '|cff40ff60' or '|cffff8855'
      local extra = {}
      if all2 > bag then extra[#extra + 1] = ('%d v bance'):format(all2 - bag) end
      if alts and alts > 0 then extra[#extra + 1] = ('%d u altu'):format(alts) end
      local row = { icon = itemIcon(id), title = itemName(id), link = 'item:' .. id,
        sub = ('mas %s%d|r z %d'):format(col, all2, n) .. (#extra > 0 and (' (' .. table.concat(extra, ', ') .. ')') or '')
          .. (id == SHARD and ' - na ritual, rezerva' or ''),
        right = all2 >= n and '|cff40ff60OK|r' or ('|cffff8855-%d|r'):format(n - all2) }
      if DB() and ns.Explore and ns.Explore.item then row.open = function() return ns.Explore.item(id) end end
      out[#out + 1] = row
    end
    if gold > 0 then
      out[#out + 1] = { icon = 'Interface\\Icons\\INV_Misc_Coin_01', title = ('Zlato u vendoru: asi %d g'):format(gold),
        sub = 'Shadowy Potion, Xorothian Stardust a ritualni predmety (cena z ForeverDB; Jar, Lodestone a Glyphs nemusis kupovat, kdyz jde jiny warlock).' }
    end
  end

  -- CELY RETEZ
  out[#out + 1] = { head = 'Cely retez', style = 'steps' }
  for _, s in ipairs(STEPS) do out[#out + 1] = stepRow(s, st, false) end
  out[#out + 1] = { text = '|cff9aa6b8Klik na quest = detail s mapou, pravy klik = sipka. Kroky 7-9 (Bell, Wheel, Candle) muzes delat kdykoli po Wildeyes.|r' }
  return out, 'Dreadsteed'
end

-- /cm dreadsteed
function M.open()
  if not (ns.Options and ns.Options.toggle and ns.Options.exploreShow) then
    for _, r in ipairs((M.view())) do if r.title then ns.say(r.title .. (r.sub and r.sub ~= '' and (' - ' .. r.sub) or '')) end end
    return
  end
  ns.Options.toggle('explore')
  local list, what = M.view()
  ns.Options.exploreShow(list, what)
end
