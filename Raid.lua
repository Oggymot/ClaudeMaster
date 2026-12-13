-- ClaudeMaster: raid (Pruzkumnik > Raid)
--  * Kdo co z raidu: u kazdeho raid bosse (DungeonJournal) jaky drop / T1 token je vylepseni pro kterou tvou postavu
--    na uctu (ty + alti 55+ s ulozenym vybavenim), a kdo uz ma bosse tento tyden zabiteho (lockout)
--  * Priprava na raid: lektvary many, elixiry, flasky, jidlo, oleje a runy pro tvuj spec (hodnoceno vahami gearu
--    z textu "Use:"), kolik mas (batohy, banka, alti), co chybi a kde to vzit (craft, vendor, AH)
--  * Zaznam lootu: co z ktereho bosse opravdu padlo (okno lootu + zpravy o lootu) -> dopln mezery v DungeonJournalu
local ADDON, ns = ...
local pc, safe, safeNum = ns.pc, ns.safe, ns.safeNum

local RP = {}
ns.Raid = RP

local function R() return ns.Route end
local function DB() return R() and R().DB and R().DB() end
local function FDJ() return R() and R().FDJ and R().FDJ() end
local function G() return ns.Gear end
local function now() return time and time() or 0 end
local QCOL = { [0] = 'ff9d9d9d', 'ffffffff', 'ff1eff00', 'ff0070dd', 'ffa335ee', 'ffff8000' }
local SKULL = 'Interface\\Icons\\INV_Misc_Bone_HumanSkull_01'

local function itemIcon(id)
  local f = (C_Item and C_Item.GetItemIconByID) or GetItemIcon
  return (f and pc(f, id)) or 'Interface\\Icons\\INV_Misc_QuestionMark'
end
local function request(id)
  if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
end
local function pctText(p)
  if not p then return '' end
  if p > 0.02 then return ('|cff40ff60+%d %%|r'):format(math.floor(p * 100 + 0.5)) end
  if p < -0.02 then return ('|cffff6060%d %%|r'):format(math.floor(p * 100 + 0.5)) end
  return '|cff9aa6b8=|r'
end
local function coin(c) return ns.MobDB and ns.MobDB.coin and ns.MobDB.coin(c) or (math.floor(c / 10000) .. 'g') end
local function ahPrice(id) return ns.Craft and ns.Craft.ahPrice and ns.Craft.ahPrice(id) end
local function itemName(id, fallback, q)
  local D = DB()
  local it = D and D.item and D.item[id]
  local nm = (it and it[1]) or fallback or ('#' .. id)
  return ('|c%s%s|r'):format(QCOL[q or (it and it[2]) or 1] or 'ffffffff', nm)
end
local function short(label)
  -- "|T..|t Oggy Mott" -> jen jmeno (do kratkeho radku)
  return (tostring(label or '?'):gsub('|T.-|t%s*', ''))
end

------------------------------------------------------------------------------------------
-- Postavy na uctu, pro ktere ma raid smysl
------------------------------------------------------------------------------------------
function RP.chars()
  local A = ns.Account
  local out = {}
  local mine = A and A.mine and A.mine()
  local myLvl = safeNum(pc(UnitLevel, 'player')) or 1
  out[1] = { me = true, c = mine, class = ns.class, level = myLvl,
    label = (A and type(mine) == 'table' and A.label(mine, 12)) or safe(pc(UnitName, 'player')) or 'ty' }
  for _, e in ipairs(A and A.alts and A.alts() or {}) do
    local c = e.c
    if c.class and type(c.eq) == 'table' and (c.level or 0) >= 55 then
      out[#out + 1] = { key = e.key, c = c, class = c.class, level = c.level, label = A.label(c, 12) }
    end
  end
  return out
end

-- staty itemu z tooltipu (stejne jako Seznam prani); nil = item se jeste nenacetl
RP.nMissing = 0
local function parsed(id)
  local Gr = G()
  if not (Gr and Gr.parse and C_TooltipInfo and C_TooltipInfo.GetItemByID) then return nil end
  local d = pc(C_TooltipInfo.GetItemByID, id)
  if type(d) ~= 'table' then request(id) RP.nMissing = RP.nMissing + 1 return nil end
  return Gr.parse(d)
end
-- o kolik by item pomohl postave ch (RP.chars): cislo, nil = nemuze nosit / neznamo
function RP.pctFor(ch, id)
  local Gr = G()
  local st, blocked, _, fl = parsed(id)
  if not st then return nil end
  local link = 'item:' .. id
  if ch.me then
    if blocked then return nil end
    local ok, p = pcall(Gr.compare, link, st)
    return ok and safeNum(p) or nil
  end
  return Gr.charPct and Gr.charPct(ch.key, ch.c, link, st, fl)
end

-- T1 token -> kusy setu (Route.lua R.T1_TOKENS / T1_SETS): { {class, id, set} }
local tokIdx
local function tokenPieces(id)
  local Rt = R()
  if not (Rt and Rt.T1_TOKENS) then return nil end
  if not tokIdx then
    tokIdx = {}
    for i, l in ipairs(Rt.T1_TOKENS) do for g, t in ipairs(l) do tokIdx[t] = { i = i, g = g } end end
  end
  local t = tokIdx[id]
  if not t then return nil end
  local out = {}
  for class, sets in pairs(Rt.T1_SETS) do
    if Rt.T1_GROUP[class] == t.g then
      for _, set in ipairs(sets) do if set[t.i] then out[#out + 1] = { class = class, id = set[t.i], set = set.name } end end
    end
  end
  return out
end
RP.tokenPieces = tokenPieces

-- hodnoceni jednoho dropu pro vsechny postavy: { best, list = { {ch, pct, piece} } } (jen vylepseni > 2 %)
local evCache, evAt = {}, -999
local function evalDrop(id, chars)
  local t = GetTime and GetTime() or 0
  if t - evAt > 20 then evCache, evAt = {}, t end
  local ck = id .. ':' .. #chars
  if evCache[ck] then return evCache[ck] end
  local miss0 = RP.nMissing
  local res = { list = {} }
  local pieces = tokenPieces(id)
  for _, ch in ipairs(chars) do
    local p, piece
    if pieces then
      for _, pe in ipairs(pieces) do
        if pe.class == ch.class then
          local x = RP.pctFor(ch, pe.id)
          if x and (not p or x > p) then p, piece = x, pe end
        end
      end
    else
      p = RP.pctFor(ch, id)
    end
    if p and p > 0.02 then
      res.list[#res.list + 1] = { ch = ch, pct = p, piece = piece }
      if not res.best or p > res.best then res.best = p end
    end
  end
  table.sort(res.list, function(a, b) return a.pct > b.pct end)
  res.token = pieces and true or nil
  if RP.nMissing == miss0 then evCache[ck] = res end   -- nenactene itemy priste znovu
  return res
end
RP.evalDrop = evalDrop

-- raidy z DungeonJournalu: { {name, d} } podle jmena
local function raids()
  local F = FDJ()
  local out = {}
  for n, d in pairs(F and type(F.DB) == 'table' and F.DB or {}) do
    if type(d) == 'table' and d.raidPage and type(d.bosses) == 'table' then out[#out + 1] = { name = n, d = d } end
  end
  table.sort(out, function(a, b) return a.name < b.name end)
  return out
end
RP.raids = raids
-- loot bosse vcetne sdileneho: { {id, name, slot, q} }
local function bossLoot(n, b)
  local F = FDJ()
  local out, have = {}, {}
  for _, it in ipairs(type(b.loot) == 'table' and b.loot or {}) do
    local id = tonumber(it[1])
    if id and id > 0 and not have[id] then have[id] = true out[#out + 1] = { id = id, name = it[2], slot = it[3], q = tonumber(it[4]) } end
  end
  local sh = F and F.GetBossSharedLoot and select(2, pcall(F.GetBossSharedLoot, n, b))
  for _, it in ipairs(type(sh) == 'table' and sh or {}) do
    local id = type(it) == 'table' and tonumber(it[1])
    if id and id > 0 and not have[id] then have[id] = true out[#out + 1] = { id = id, name = it[2], slot = it[3], q = tonumber(it[4]), shared = true } end
  end
  return out
end
RP.bossLoot = bossLoot

-- kdo ma bosse tento tyden zabiteho (lockout ulozeny addonem u kazde postavy)
local function killedBy(chars, inst, boss)
  local A = ns.Account
  local who = {}
  for _, ch in ipairs(chars) do
    local s = A and A.savedIn and A.savedIn(ch.c, inst)
    if s and (s.killed[boss] or (s.total > 0 and s.n >= s.total)) then who[#who + 1] = short(ch.label) end
  end
  return who
end

-- jedna radka souhrnu: "Mott: Hlava +12 %, Nott: token +5 %"
local function upsText(res, max)
  local parts = {}
  local seen = {}
  for _, e in ipairs(res) do
    local k = e.ch.label
    if not seen[k] then
      seen[k] = true
      parts[#parts + 1] = short(k) .. ' ' .. pctText(e.pct)
      if #parts >= (max or 4) then break end
    end
  end
  return table.concat(parts, '|cff9aa6b8, |r')
end

-- itemy se nacitaji ze serveru postupne: seznam par krat prepocitat (max 5x za otevreni)
local tries = 0
local function refreshLater(fn, done)
  if not (done and C_Timer) or RP._pend then return end
  tries = tries + 1
  if tries > 5 then return end
  RP._pend = true
  C_Timer.After(1.5, function() RP._pend = false done(fn(done, true)) end)
end

-- Prehled: raidy -> bossove, u kazdeho nejlepsi vylepseni pro kazdou postavu
-- pro jine moduly (Rep.lua): fn(done, true) znovu, kdyz se od zacatku (miss0) neco nenacetlo
function RP.RETRY(fn, done, miss0, again)
  if not again then tries = 0 end
  if RP.nMissing > (miss0 or 0) then refreshLater(fn, done) end
end
function RP.overview(done, again)
  if not again then tries = 0 end
  local list = raids()
  if #list == 0 then
    return { { text = '|cff9aa6b8Raidy potrebuji addon DungeonJournal (ExehnTV). Nainstaluj ho a bude tady loot kazdeho raid bosse pro vsechny tve postavy.|r' } }
  end
  local chars = RP.chars()
  local out, missing = {}, false
  local names = {}
  for _, ch in ipairs(chars) do names[#names + 1] = short(ch.label) end
  out[#out + 1] = { text = '|cff9aa6b8Postavy: ' .. table.concat(names, ', ')
    .. '. Alti se zapocitaji od levelu 55 (po prihlaseni addon ulozi jejich vybaveni). Procenta = vylepseni proti tomu, co postava nosi.|r' }
  for _, r in ipairs(list) do
    out[#out + 1] = { head = r.name .. (r.d.level and (' |cff9aa6b8[' .. r.d.level .. ']|r') or '') }
    for bi, b in ipairs(r.d.bosses) do
      if not b.trash or (type(b.loot) == 'table' and #b.loot > 0) then
        local all, best = {}, nil
        for _, it in ipairs(bossLoot(r.name, b)) do
          local res = evalDrop(it.id, chars)
          for _, e in ipairs(res.list) do all[#all + 1] = e end
          if res.best and (not best or res.best > best) then best = res.best end
          if not parsed(it.id) and not tokenPieces(it.id) then missing = true end
        end
        table.sort(all, function(a, c) return a.pct > c.pct end)
        local dead = killedBy(chars, r.name, b.name)
        local sub = #all > 0 and upsText(all) or '|cff9aa6b8nic pro tve postavy|r'
        if #dead > 0 then sub = sub .. '  |cff808080(tento tyden zabil: ' .. table.concat(dead, ', ') .. ')|r' end
        out[#out + 1] = { icon = b.trash and 'Interface\\Icons\\INV_Misc_Bag_10' or SKULL,
          title = (b.trash and 'Trash' or (b.name or '?')) .. (#all > 0 and (' |cff40ff60(' .. #all .. ')|r') or ''),
          sub = sub, right = best and pctText(best) or '', tip = b.description,
          open = function() return RP.boss(r.name, bi) end }
      end
    end
  end
  if missing then refreshLater(RP.overview, done) end
  return out
end

-- Detail bosse: loot serazeny podle nejvetsiho vylepseni, u kazdeho itemu pro koho
function RP.boss(n, bi)
  local F = FDJ()
  local d = F and F.DB and F.DB[n]
  local b = type(d) == 'table' and type(d.bosses) == 'table' and d.bosses[bi]
  if type(b) ~= 'table' then return { { text = '|cff9aa6b8Boss nenalezen.|r' } }, '?' end
  local chars = RP.chars()
  local out = {}
  out[1] = { hero = true, icon = SKULL, title = '|cffffd200' .. (b.name or '?') .. '|r', sub = n, tip = b.description,
    art = ns.Explore and ns.Explore.dungeonArt and ns.Explore.dungeonArt(n) }
  local dead = killedBy(chars, n, b.name)
  if #dead > 0 then out[#out + 1] = { text = '|cff808080Tento tyden uz zabil: ' .. table.concat(dead, ', ') .. '|r' } end
  local items = {}
  for _, it in ipairs(bossLoot(n, b)) do
    request(it.id)
    local res = evalDrop(it.id, chars)
    items[#items + 1] = { it = it, res = res }
  end
  table.sort(items, function(a, c) return (a.res.best or -9) > (c.res.best or -9) end)
  out[#out + 1] = { head = ('Loot (%d) - pro koho je vylepseni'):format(#items), style = 'loot' }
  for _, e in ipairs(items) do
    local it, res = e.it, e.res
    local who = {}
    for _, x in ipairs(res.list) do
      local t = short(x.ch.label) .. ' ' .. pctText(x.pct)
      if x.piece then t = t .. ' |cff9aa6b8(' .. (itemName(x.piece.id, x.piece.set, 4):gsub('|c%x%x%x%x%x%x%x%x', ''):gsub('|r', '')) .. ')|r' end
      who[#who + 1] = t
    end
    local sub = (it.slot or '') .. (it.shared and ' - |cff9aa6b8sdileny loot|r' or '')
    if #who > 0 then sub = sub .. (sub ~= '' and ' - ' or '') .. table.concat(who, '|cff9aa6b8, |r')
    elseif res.token then sub = sub .. ' - |cff9aa6b8token T1 (zadna tva postava ho nepouzije)|r' end
    out[#out + 1] = { icon = itemIcon(it.id), title = itemName(it.id, it.name, it.q), sub = sub, right = res.best and pctText(res.best) or '',
      link = 'item:' .. it.id, open = ns.Explore and ns.Explore.item and function() return ns.Explore.item(it.id) end or nil }
  end
  -- co addon zaznamenal, ale DungeonJournal u bosse nema
  local extra = RP.logExtra(n, b.name, items)
  if #extra > 0 then
    out[#out + 1] = { head = 'Zaznamenany loot, ktery DungeonJournal nema', style = 'loot' }
    for _, x in ipairs(extra) do out[#out + 1] = x end
  end
  return out, b.name
end

------------------------------------------------------------------------------------------
-- Priprava na raid: spotrebni veci
------------------------------------------------------------------------------------------
local STATW = { Strength = 'str', Agility = 'agi', Stamina = 'sta', Intellect = 'int', Spirit = 'spi' }
local SCH = { frost = 'frostsp', fire = 'firesp', shadow = 'shadowsp', holy = 'holysp', arcane = 'arcanesp', nature = 'natsp' }
-- staty z textu "Use:" (Forever: "Drink to increase your Intellect by 25 and chance to critically hit by 2%")
function RP.textStats(t)
  local st = {}
  if type(t) ~= 'string' then return st end
  local l = t:lower():gsub(',', '')
  local function add(k, v) v = tonumber(v) if k and v then st[k] = (st[k] or 0) + v end end
  for nm, k in pairs(STATW) do
    local v = l:match(nm:lower() .. ' by (%d+)') or l:match('(%d+) ' .. nm:lower()) or l:match(nm:lower() .. ' and %a+ by (%d+)')
    if v then add(k, v) end
  end
  -- "Strength and Agility by 18", "Agility and Intellect by 25"
  for a, b, v in l:gmatch('(%a+) and (%a+) by (%d+)') do
    for nm, k in pairs(STATW) do
      if (a == nm:lower() or b == nm:lower()) and not (l:match(nm:lower() .. ' by (%d+)')) then add(k, v) end
    end
  end
  local sch, v = l:match('(%a+) spell damage by up to (%d+)')
  if not sch then v, sch = l:match('spell (%a+) damage by up to (%d+)') if v then sch, v = v, sch end end
  if sch and SCH[sch] then add(SCH[sch], v)
  else
    v = l:match('spell damage and healing by up to (%d+)') or l:match('damage done by magical spells and effects by up to (%d+)')
      or l:match('increases spell damage by up to (%d+)') or l:match('(%d+) spell damage')
    if v then add('sp', v) if l:find('and healing') then add('heal', v) end end
  end
  v = l:match('healing done by spells and effects by up to (%d+)') or l:match('effect of healing spells by up to (%d+)') or l:match('(%d+) healing')
  if v then add('heal', v) end
  v = l:match('critically hit by (%d+)%%') or l:match('critical strike chance by (%d+)%%') or l:match('(%d+)%% critical strike chance')
  if v then add('crit', v) add('spcrit', v) end
  v = l:match('spell critical chance by (%d+)%%') if v then add('spcrit', v) end
  v = l:match('(%d+)%% hit chance') if v then add('hit', v) add('sphit', v) end
  v = l:match('(%d+)%% haste') if v then add('haste', v) end
  v = l:match('(%d+) mana every 5 sec') or l:match('(%d+) mana per 5 sec') or l:match('restores (%d+) mana to the caster every 5')
  if v then add('mp5', v) end
  v = l:match('attack power by (%d+)') or l:match('(%d+) attack power') if v then add('ap', v) end
  v = l:match('(%d+) armor') or l:match('armor by (%d+)') if v then add('armor', v) end
  v = l:match('maximum health by (%d+)') or l:match('(%d+) maximum health') if v then add('sta', tonumber(v) / 10) end
  v = l:match('maximum mana by (%d+)') if v then add('int', tonumber(v) / 15) end
  return st
end
local function durMin(t)
  local l = type(t) == 'string' and t:lower() or ''
  local h = l:match('(%d+) hours?') if h then return tonumber(h) * 60 end
  local m = l:match('(%d+) min') if m then return tonumber(m) end
  return nil
end
-- text "Use:" itemu z tooltipu (nil = jeste nenacteny)
function RP.useText(id)
  if not (C_TooltipInfo and C_TooltipInfo.GetItemByID) then return nil end
  local d = pc(C_TooltipInfo.GetItemByID, id)
  if type(d) ~= 'table' or type(d.lines) ~= 'table' then request(id) return nil end
  local parts = {}
  for _, ln in ipairs(d.lines) do
    local t = safe(ln.leftText)
    if type(t) == 'string' and t:find('^Use:') then parts[#parts + 1] = t:gsub('^Use:%s*', '') end
  end
  return #parts > 0 and table.concat(parts, ' ') or ''
end
-- druh spotrebni veci podle jmena a textu
local function kindOf(name, t)
  local l = (t or ''):lower()
  if name:find('^Flask') then return 'flask' end
  if l:find('applied to target weapon') or l:find('applied to a weapon') then return 'oil' end
  if l:find('well fed') then return 'food' end
  if l:find('mana at the cost of') then return 'rune' end
  if name:find('Potion') or name:find('Draught') then
    if l:find('absorbs %d+ %a+ damage') then return 'prot' end
    if l:find('restores? [%d%s]+t?o? ?[%d]* ?mana') and not l:find('health') then return 'mana' end
    if l:find('restores? [%d%s]+t?o? ?[%d]* ?health') and not l:find('mana') then return 'heal' end
  end
  if name:find('Elixir') then return 'elixir' end
  return nil
end
local function amount(t)
  local a, b = (t or ''):lower():gsub(',', ''):match('restores (%d+) to (%d+)')
  if a then return (tonumber(a) + tonumber(b)) / 2 end
  return tonumber(((t or ''):lower():gsub(',', '')):match('restores (%d+)')) or 0
end
local MANA_CLASS = { MAGE = true, WARLOCK = true, PRIEST = true, PALADIN = true, DRUID = true, SHAMAN = true, HUNTER = true }
-- kolik na jeden vecer (~3 h raidu)
local NEED = { flask = 2, mana = 8, rune = 6, heal = 4, prot = 4 }
local KIND = { flask = 'Flask', elixir = 'Elixiry', food = 'Jidlo (well fed)', oil = 'Olej na zbran', mana = 'Lektvar many',
  rune = 'Runa (mana za zivoty)', heal = 'Lektvar zdravi', prot = 'Ochrana proti ohni (Onyxia)' }
local ORDER = { 'flask', 'elixir', 'food', 'oil', 'mana', 'rune', 'heal', 'prot' }
local PROF_SKILL = { [171] = 'Alchemy', [185] = 'Cooking', [333] = 'Enchanting', [129] = 'First Aid' }

-- kandidati: spotrebni veci pro level 40+ se znamym zdrojem (craft, vendor, drop), ne "nikdy v Foreveru"
local candCache
local function candidates()
  if candCache then return candCache end
  local D = DB()
  if not (D and D.item) then return {} end
  local made = {}
  for sp, it in pairs(D.smake or {}) do made[it] = sp end
  local out = {}
  for id, it in pairs(D.item) do
    if it[5] == 0 and (it[3] or 0) >= 35 and type(it[1]) == 'string' and not (D.nyi and D.nyi['i' .. id])
      and not it[1]:find('^UNUSED') and not it[1]:find('^%[') then
      local sp = made[id]
      local sk = sp and D.skt and D.skt[sp]
      local src = (sk and PROF_SKILL[sk[1]]) or (D.vend and D.vend[id]) or (D.drop and D.drop[id])
      local nm = it[1]
      if src and (nm:find('Flask') or nm:find('Elixir') or nm:find('Potion') or nm:find('Draught') or nm:find('Oil')
        or nm:find('Rune') or it[6] == 5 or it[6] == 0) then
        out[#out + 1] = { id = id, name = nm, req = it[3] or 0, prof = sk and PROF_SKILL[sk[1]], skill = sk and sk[2] }
      end
    end
  end
  candCache = out
  return out
end
RP.candidates = candidates

local function counts(id)
  local f = (C_Item and C_Item.GetItemCount) or GetItemCount
  local all = f and safeNum(pc(f, id, true)) or 0
  local alts = 0
  local A = ns.Account
  if A and A.elsewhere then
    local l = A.elsewhere(id)
    for _, e in ipairs(l) do if not e.mine then alts = alts + e.bags + e.bank end end
  end
  return all, alts
end
RP.counts = counts

-- vyhodnoceni kandidatu pro vahy w: { [kind] = { {id, name, v, text, dur} } } serazene
function RP.rank(w, cls, L)
  local by, miss = {}, 0
  local mana = MANA_CLASS[cls]
  for _, c in ipairs(candidates()) do
    if c.req <= L then
      local t = RP.useText(c.id)
      if t == nil then miss = miss + 1
      elseif t ~= '' then
        local k = kindOf(c.name, t)
        local v
        local tl = t:lower()
        -- jen do bojist (PvP draught) -> ne na raid; "Discolored": 75 % vratis pres DoT
        local suffer = tonumber(tl:match('suffer (%d+)%%')) or 0
        if tl:find('only be used in pvp') then k = nil end
        if k == 'mana' or k == 'rune' then v = mana and amount(t) * (1 - suffer / 100) or 0
        elseif k == 'heal' then v = amount(t) * (1 - suffer / 100)
        elseif k == 'prot' then v = t:lower():find('fire damage') and amount(t:gsub('Absorbs', 'restores')) or 0
        elseif k then
          v = 0
          for s, x in pairs(RP.textStats(t)) do v = v + (w[s] or 0) * x end
        end
        if k and v and v > 0 then
          by[k] = by[k] or {}
          by[k][#by[k] + 1] = { id = c.id, name = c.name, v = v, text = t, dur = durMin(t), prof = c.prof, skill = c.skill }
        end
      end
    end
  end
  for _, l in pairs(by) do table.sort(l, function(a, b) if a.v ~= b.v then return a.v > b.v end return a.id < b.id end) end
  return by, miss
end

function RP.prep(done, again)
  if not again then tries = 0 end
  local Gr = G()
  if not (Gr and DB()) then return { { text = '|cff9aa6b8Priprava potrebuje ForeverDB.|r' } } end
  local L = safeNum(pc(UnitLevel, 'player')) or 60
  local w = Gr.weights()
  local spec = Gr.SPECS[Gr.spec()] and Gr.SPECS[Gr.spec()].label or Gr.spec()
  local by, miss = RP.rank(w, ns.class, L)
  local profs = Gr.myProfs and Gr.myProfs() or {}
  local out = {}
  out[#out + 1] = { text = ('|cff9aa6b8Pro %s na jeden raidovy vecer (~3 h). Poradi podle vah gearu z textu "Use:". Pocet = batohy + banka, '
    .. 'alti zvlast. Klik = kde to vzit.|r'):format(spec or '?') }
  local short = {}
  for _, k in ipairs(ORDER) do
    local l = by[k]
    if l and #l > 0 then
      out[#out + 1] = { head = KIND[k] }
      local pick = (k == 'elixir') and 3 or 1
      local shown = 0
      for _, e in ipairs(l) do
        if shown >= pick then break end
        shown = shown + 1
        local need = NEED[k] or (e.dur and math.min(10, math.ceil(180 / e.dur))) or 3
        local have, alts = counts(e.id)
        local src = {}
        if e.prof then
          local my = profs[e.prof]
          src[#src + 1] = ('%s %s%s'):format(e.prof, e.skill or '?',
            type(my) == 'number' and (my >= (e.skill or 0) and ' |cff40ff60(mas)|r' or (' |cffffcc00(mas %d)|r'):format(my)) or '')
        end
        local D = DB()
        if D.vend and D.vend[e.id] then src[#src + 1] = 'vendor' end
        local ah = ahPrice(e.id)
        if ah then src[#src + 1] = '|cffffd100AH ' .. coin(ah) .. '|r' end
        if #src == 0 and D.drop and D.drop[e.id] then src[#src + 1] = 'drop' end
        local col = have >= need and 'ff40ff60' or 'ffff8855'
        local sub = ('mas |c%s%d / %d|r%s - %s'):format(col, have, need, alts > 0 and (' |cff66ccff(+%d u altu)|r'):format(alts) or '',
          #src > 0 and table.concat(src, ', ') or '?')
        if have < need and shown == 1 then short[#short + 1] = ('%dx %s'):format(need - have, e.name) end
        out[#out + 1] = { icon = itemIcon(e.id), title = itemName(e.id, e.name), sub = sub, tip = e.text,
          right = have >= need and '|cff40ff60ok|r' or ('|cffff8855chybi %d|r'):format(need - have), link = 'item:' .. e.id,
          open = ns.Explore and ns.Explore.item and function() return ns.Explore.item(e.id) end or nil }
      end
    end
  end
  if #short > 0 then
    table.insert(out, 2, { icon = 'Interface\\Icons\\INV_Misc_Note_01', title = '|cffffd200Nakoupit / vyrobit|r',
      sub = table.concat(short, ', '), tip = table.concat(short, '\n') })
  end
  if miss > 0 then
    out[#out + 1] = { text = ('|cff9aa6b8Nacitam popis %d veci ze serveru, seznam se za chvili doplni.|r'):format(miss) }
    refreshLater(RP.prep, done)
  end
  return out
end

------------------------------------------------------------------------------------------
-- Zaznam lootu z raidu a dungeonu (ClaudeMasterAccount.lootLog)
------------------------------------------------------------------------------------------
local function log()
  ClaudeMasterAccount = ClaudeMasterAccount or {}
  local a = ClaudeMasterAccount
  a.lootLog = type(a.lootLog) == 'table' and a.lootLog or {}
  return a.lootLog
end
RP.log = log
local cur        -- posledni zabity boss: { inst, boss, at, items = {} }
local seenSrc = {}
local function instName()
  local n, typ = pc(GetInstanceInfo)
  n, typ = safe(n), safe(typ)
  if typ ~= 'raid' and typ ~= 'party' then return nil end
  return type(n) == 'string' and n or nil
end
-- jmeno instance ze hry -> klic v DungeonJournalu (shoda jmena, jinak podle bosse)
local function djKey(inst, boss)
  local F = FDJ()
  if F and type(F.DB) == 'table' and F.DB[inst] then return inst end
  local dn = boss and R() and R().fdjBossDungeon and R().fdjBossDungeon(boss)
  return dn or inst
end
local function bossEntry(inst, boss)
  local L = log()
  inst = djKey(inst, boss)
  L[inst] = L[inst] or {}
  local e = L[inst][boss]
  if not e then e = { kills = 0, items = {} } L[inst][boss] = e end
  return e
end
local function quality(link, id)
  local q = tonumber(tostring(link or ''):match('|cnIQ(%d)'))
  if q then return q end
  local f = C_Item and C_Item.GetItemQualityByID
  q = f and safeNum(pc(f, id))
  if q then return q end
  local D = DB()
  local it = D and D.item and D.item[id]
  return it and it[2] or nil
end
local function record(boss, id, link, inst)
  if not (boss and id) then return end
  local q = quality(link, id)
  if q and q < 3 then return end   -- jen modre a lepsi (zelene / sede jsou nahodne)
  local e = bossEntry(inst, boss)
  local x = e.items[id] or { n = 0 }
  x.n = x.n + 1
  x.last = now()
  x.name = type(link) == 'string' and link:match('%[(.-)%]') or x.name
  x.q = q or x.q
  e.items[id] = x
end
local function npcOfGuid(g)
  if type(g) ~= 'string' then return nil end
  local typ, id = g:match('^(%a+)%-%d+%-%d+%-%d+%-%d+%-(%d+)')
  if typ == 'Creature' or typ == 'Vehicle' then return tonumber(id) end
end
local function onLoot()
  local inst = instName()
  if not inst then return end
  local n = safeNum(pc(GetNumLootItems)) or 0
  for i = 1, n do
    local link = safe(pc(GetLootSlotLink, i))
    local id = type(link) == 'string' and tonumber(link:match('item:(%d+)'))
    if id then
      local g = safe(pc(GetLootSourceInfo, i))
      local npc = npcOfGuid(g)
      local boss
      if npc then
        -- zdroj je znamy: boss z DungeonJournalu (jmeno z ForeverDB), jinak trash
        local isBoss = R() and R().fdjBossDungeon and R().fdjBossDungeon(npc)
        local D = DB()
        local nn = D and D.npc and D.npc[npc]
        if isBoss then boss = (cur and now() - cur.at < 600 and cur.boss) or (nn and nn[1]) end
      elseif cur and now() - cur.at < 120 then
        boss = cur.boss   -- hra zdroj skryva: chvili po zabiti bosse je to jeho loot
      end
      boss = boss or 'Trash'
      local key = tostring(g or '?') .. ':' .. id
      if not seenSrc[key] then
        seenSrc[key] = true
        if cur and boss == cur.boss then cur.items[id] = true end
        record(boss, id, link, inst)
      end
    end
  end
end
-- "Hrac receives loot: [item]" (vidis i to, co dostal nekdo jiny) - jen pro posledniho bosse, kdyz ho okno lootu nezapsalo
local function onChatLoot(msg)
  if not (cur and now() - cur.at < 300) then return end
  msg = safe(msg)
  if type(msg) ~= 'string' then return end
  local link = msg:match('(|c.-|r)')
  local id = link and tonumber(link:match('item:(%d+)'))
  if id and not cur.items[id] then
    cur.items[id] = true
    record(cur.boss, id, link, cur.inst)
  end
end
local function onKill(name)
  local inst = instName()
  name = safe(name)
  if not (inst and type(name) == 'string' and name ~= '') then return end
  if cur and cur.boss == name and now() - cur.at < 60 then return end   -- BOSS_KILL i ENCOUNTER_END
  cur = { inst = inst, boss = name, at = now(), items = {} }
  local e = bossEntry(inst, name)
  e.kills = (e.kills or 0) + 1
  e.lastKill = now()
end
local ef = CreateFrame('Frame')
for _, e in ipairs({ 'LOOT_OPENED', 'CHAT_MSG_LOOT', 'ENCOUNTER_END', 'BOSS_KILL' }) do pcall(ef.RegisterEvent, ef, e) end
ef:SetScript('OnEvent', function(_, e, a1, a2, _, _, a5)
  if ns.db and ns.db.lootLog == false then return end
  if e == 'LOOT_OPENED' then pcall(onLoot)
  elseif e == 'CHAT_MSG_LOOT' then pcall(onChatLoot, a1)
  elseif e == 'ENCOUNTER_END' then if safeNum(a5) == 1 then pcall(onKill, a2) end
  elseif e == 'BOSS_KILL' then pcall(onKill, a2) end
end)

-- itemy zaznamenane u bosse, ktere DungeonJournal nema (pro detail bosse)
function RP.logExtra(inst, boss, items)
  local L = log()
  local e = L[inst] and L[inst][boss]
  if not e then return {} end
  local have = {}
  for _, x in ipairs(items or {}) do have[(x.it and x.it.id) or x.id or 0] = true end
  local out = {}
  for id, x in pairs(e.items) do
    if not have[id] then
      out[#out + 1] = { icon = itemIcon(id), title = itemName(id, x.name, x.q),
        sub = ('padlo %dx z %d killu - |cffff8855chybi v DungeonJournalu|r'):format(x.n, e.kills or 0), link = 'item:' .. id }
    end
  end
  return out
end
-- Pruzkumnik: Zaznam lootu
function RP.lootView()
  local L = log()
  local out = {}
  out[#out + 1] = { text = '|cff9aa6b8Addon si zapisuje, co z bossu v raidech a dungeonech padlo (modre a lepsi): z okna lootu i ze zprav o lootu. '
    .. 'Oranzove = DungeonJournal u bosse nema. Data jsou spolecna pro vsechny postavy na uctu.|r' }
  local F = FDJ()
  local insts = {}
  for inst in pairs(L) do insts[#insts + 1] = inst end
  table.sort(insts)
  if #insts == 0 then out[#out + 1] = { text = '|cff9aa6b8Zatim nic. Zabij bosse v raidu nebo dungeonu a otevri loot.|r' } end
  for _, inst in ipairs(insts) do
    out[#out + 1] = { head = inst }
    local bosses = {}
    for b, e in pairs(L[inst]) do bosses[#bosses + 1] = { b = b, e = e } end
    table.sort(bosses, function(a, c) return (a.e.lastKill or 0) > (c.e.lastKill or 0) end)
    for _, x in ipairs(bosses) do
      local djItems = {}
      local d = F and F.DB and F.DB[inst]
      for _, b in ipairs(type(d) == 'table' and type(d.bosses) == 'table' and d.bosses or {}) do
        if b.name == x.b or (x.b == 'Trash' and b.trash) then for _, it in ipairs(bossLoot(inst, b)) do djItems[it.id] = true end end
      end
      local n, nx = 0, 0
      for id in pairs(x.e.items) do n = n + 1 if not djItems[id] then nx = nx + 1 end end
      out[#out + 1] = { icon = x.b == 'Trash' and 'Interface\\Icons\\INV_Misc_Bag_10' or SKULL, title = x.b,
        sub = ('%d killu, %d ruznych itemu%s'):format(x.e.kills or 0, n, nx > 0 and (', |cffff8855%d chybi v DungeonJournalu|r'):format(nx) or ''),
        open = function() return RP.lootBoss(inst, x.b) end }
    end
  end
  return out
end
function RP.lootBoss(inst, boss)
  local L = log()
  local e = L[inst] and L[inst][boss]
  if not e then return { { text = '|cff9aa6b8Nic.|r' } }, boss end
  local F = FDJ()
  local djItems = {}
  local d = F and F.DB and F.DB[inst]
  for _, b in ipairs(type(d) == 'table' and type(d.bosses) == 'table' and d.bosses or {}) do
    if b.name == boss or (boss == 'Trash' and b.trash) then for _, it in ipairs(bossLoot(inst, b)) do djItems[it.id] = true end end
  end
  local out = { { hero = true, icon = SKULL, title = '|cffffd200' .. boss .. '|r', sub = inst .. (' - %d killu'):format(e.kills or 0) } }
  local list = {}
  for id, x in pairs(e.items) do list[#list + 1] = { id = id, x = x } end
  table.sort(list, function(a, c) return a.x.n > c.x.n end)
  for _, it in ipairs(list) do
    local k = e.kills or 0
    local rate = k > 0 and (' (%d %%)'):format(math.floor(it.x.n / k * 100 + 0.5)) or ''
    out[#out + 1] = { icon = itemIcon(it.id), title = itemName(it.id, it.x.name, it.x.q),
      sub = ('padlo %dx%s'):format(it.x.n, rate) .. (djItems[it.id] and '' or ' - |cffff8855chybi v DungeonJournalu|r'),
      link = 'item:' .. it.id }
  end
  return out, boss
end
