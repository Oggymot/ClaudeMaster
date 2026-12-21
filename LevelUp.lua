-- ClaudeMaster: co se odemkne na dalsich levelech (Pruzkumnik > Questy > Dalsi levely, /cm levely [trida])
-- Kouzla: seznam trenera z ForeverDB (trainer / tspell) + nova kouzla Foreveru z klientske tabulky (sla);
-- jmeno, rank, level a tooltip rekne hra. Presne ceny az z navstivenych treneru (Trainer.lua) - ForeverDB ma ceny z Classicu.
-- Class questy: ClassQuests.lua (Q.unlocks).
local ADDON, ns = ...
if not ns.enabled then return end
local pc, safe, safeNum, safeBool = ns.pc, ns.safe, ns.safeNum, ns.safeBool

local U = {}
ns.LevelUp = U

local MAX = 60
local CARDS = 4   -- tolik dalsich levelu rozepsat, zbytek jen ikony (klik na level = rozepsat)
local MASK = { WARRIOR = 1, PALADIN = 2, HUNTER = 4, ROGUE = 8, PRIEST = 16, SHAMAN = 64, MAGE = 128, WARLOCK = 256, DRUID = 1024 }
local CID = { WARRIOR = 1, PALADIN = 2, HUNTER = 3, ROGUE = 4, PRIEST = 5, SHAMAN = 7, MAGE = 8, WARLOCK = 9, DRUID = 11 }

local function DB() return ns.Route and ns.Route.DB and ns.Route.DB() end
local function lvl() return safeNum(pc(UnitLevel, 'player')) or 1 end
local function myClass() local _, c = pc(UnitClass, 'player') return safe(c) end
local function set(...) local t = {} for _, k in ipairs({ ... }) do t[k] = true end return t end

-- kouzla z class questu (ne od trenera)
local QUEST = {
  WARRIOR = set(71, 355, 7386, 2458, 20252), PALADIN = set(635, 7328, 5502, 13819, 1279399, 23214),
  HUNTER = set(1515, 883, 2641, 6991, 982, 5149), ROGUE = set(2842), SHAMAN = set(8071, 3599, 5394),
  WARLOCK = set(688, 697, 712, 713, 691, 5784, 1122, 18540, 23161),
  DRUID = set(5487, 6795, 6807, 18960, 768, 8946, 1066),
  PRIEST = set(13908, 13896, 10797, 2651, 2652, 9035, 18137, 1277370, 1277331, 1277324, 1277455, 1277462),
  MAGE = {},
}
-- kouzla z knih (raidy AQ, vzacne dropy) a kouzla, ktera na Foreveru nejde naucit: ne v prehledu
local HIDE = set(23028, 21849, 21850, 21562, 21564, 27683, 10140, 28270, 28271, 28272, 28609, 28612, 468766, 29228, 31016, 31018,
  28610, 24530, 19801, 469145, 1221404, 1317257, 1302508, 1297659, 445459, 437169, 458822, 1214168, 439500, 439503, 439505, 1329328)
local function hidden(id) return HIDE[id] or (id >= 25286 and id <= 25361) end
-- kouzla z talentu (rank 1 dava talent, dalsi ranky prodava trener): seznam pro tridy, za ktere nehrajes a pro nenactene talenty.
-- ForeverDB ma v D.talent i talenty z Classicu, ktere Forever dal vsem (Aimed Shot, Nature's Grasp, Consecration...).
local TALENT = {}
for _, n in ipairs({
  'Insect Swarm', 'Lacerate', 'Primal Bite', 'Wild Growth', 'Feral Charge', 'Swiftmend', 'Shifting Power',
  'Counterattack', 'Summon Hawk', 'Trueshot Aura', 'Strider Kick', 'Sniper Shot', 'Black Arrow',
  'Arcane Blast', 'Ice Lance', 'Pyroblast', 'Arcane Wrath', 'Blast Wave', 'Ice Barrier', 'Ice Block',
  'Seal of Command', "Templar's Bulwark", 'Oath of Light', 'Swift Judgement', 'Holy Shield', 'Holy Shock', "Light's Vigil", 'Hammer of the Righteous',
  'Holy Nova', 'Mind Flay', 'Penance', 'Prayer of Mending', 'Lightwell', 'Hemorrhage', 'Death Mark', 'Mutilate',
  'Mana Tide Totem', 'Stormstrike', 'Riptide', 'Water Shield', 'Shadowburn', 'Conflagrate', 'Siphon Life', 'Bane of Havoc', 'Incinerate', 'Wrack',
  'Spearing Strike', 'Bloodthirst', 'Mortal Strike', 'Shield Slam',
  'Piercing Howl', 'Last Stand', 'Reckless Swings', 'Concussion Blow', 'Sweeping Strikes', 'Death Wish',
  'Divine Favor', 'Repentance', 'Voice of Truth', 'Deterrence', 'Intimidation', 'Scatter Shot', 'Bestial Wrath', 'Improved Mend Pet',
  'Premeditation', 'Riposte', 'Cold Blood', 'Ghostly Strike', 'Blade Flurry', 'Preparation', 'Adrenaline Rush',
  'Inner Focus', 'Vampiric Embrace', 'Silence', 'Power Infusion', 'Shadowform', "Nature's Swiftness", 'Lightning Mastery', 'Rage of the Farseer',
  'Cold Snap', 'Presence of Mind', 'Arcane Power', 'Combustion', 'Moonkin Form', 'Clearcasting', 'Frostbite', 'Impact',
  'Amplify Curse', 'Demonic Sacrifice', 'Curse of Exhaustion', 'Fel Domination', 'Soul Link', 'Pyroclasm' }) do TALENT[n] = true end
-- moje trida: k tomu skutecny strom talentu ve hre
local function talentNames(cls)
  if cls ~= myClass() or #(ns.talentList or {}) < 20 then return TALENT end
  local t = {}
  for n in pairs(TALENT) do t[n] = true end
  for _, e in ipairs(ns.talentList) do if e.name then t[e.name] = true end end
  return t
end
-- rasova kouzla kneze (id rasy) a teleporty / portaly maga podle frakce
local RACE = { ['Desperate Prayer'] = 3, ['Chastise'] = 3, ['Starshards'] = 4, ["Elune's Grace"] = 4, ['Feedback'] = 1, ['Divine Grace'] = 1,
  ['Touch of Weakness'] = 5, ['Dark Sacrifice'] = 5, ['Hex of Weakness'] = 8, ['Shadowguard'] = 8, ['Confounding Flash'] = 7, ['Contingency Plan'] = 7 }
local FACTION = { [3561] = 'Alliance', [3562] = 'Alliance', [3565] = 'Alliance', [10059] = 'Alliance', [11416] = 'Alliance', [11419] = 'Alliance',
  [3563] = 'Horde', [3566] = 'Horde', [3567] = 'Horde', [11417] = 'Horde', [11418] = 'Horde', [11420] = 'Horde' }

------------------------------------------------------------------------------------------
-- Udaje o kouzle ze hry
------------------------------------------------------------------------------------------
local missing = false
local function spellName(id)
  local f = C_Spell and C_Spell.GetSpellName or GetSpellInfo
  local n = f and safe(pc(f, id))
  return type(n) == 'string' and n ~= '' and n or nil
end
local function spellRank(id)
  local t = C_Spell and C_Spell.GetSpellSubtext and safe(pc(C_Spell.GetSpellSubtext, id))
  if type(t) ~= 'string' or t == '' then
    -- text ranku hra nacita az na vyzadani: vyzadat a seznam pak prekreslit
    local ready = C_Spell and C_Spell.IsSpellDataCached and safeBool(pc(C_Spell.IsSpellDataCached, id))
    if ready == false then
      missing = true
      if C_Spell.RequestLoadSpellData then pc(C_Spell.RequestLoadSpellData, id) end
    end
    return nil
  end
  return tonumber(t:match('(%d+)')), t
end
local function spellLevel(id)
  return C_Spell and C_Spell.GetSpellLevelLearned and safeNum(pc(C_Spell.GetSpellLevelLearned, id)) or 0
end
local function spellIcon(id)
  return C_Spell and C_Spell.GetSpellTexture and safe(pc(C_Spell.GetSpellTexture, id)) or 'Interface\\Icons\\INV_Misc_Book_09'
end
local function known(id)
  local B = C_SpellBook
  local bank = Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player or 0
  if B and B.IsSpellKnown and safeBool(pc(B.IsSpellKnown, id, bank)) == true then return true end
  if B and B.IsSpellInSpellBook and safeBool(pc(B.IsSpellInSpellBook, id, bank, false)) == true then return true end
  return IsPlayerSpell ~= nil and safeBool(pc(IsPlayerSpell, id)) == true
end

------------------------------------------------------------------------------------------
-- Seznam kouzel tridy: { id, name, lv, rank, sub, quest, train } - bez ohledu na postavu
------------------------------------------------------------------------------------------
local cache = {}
local function classSpells(cls)
  if cache[cls] then return cache[cls] end
  local D = DB()
  if not (D and type(D.trainer) == 'table') then return nil end
  local got, names = {}, talentNames(cls)
  local function add(id, lv, train)
    if got[id] or hidden(id) then return end
    local n = spellName(id)
    if not n or n:find('^zz') or n:find('^Engrave ') or n:find('Passive%d*%)?$') or n:find(' Effect$') or n:find(' Renew$') then return end
    local cl = spellLevel(id)
    -- level z klienta (Forever ho u nekterych kouzel posunul); 0 / 1 = klient ho nema, plati trener
    if cl > 1 then lv = cl end
    if not lv or lv < 1 or lv > MAX then return end
    local quest = QUEST[cls][id] or false
    if not train and not quest and lv <= 1 then return end
    got[id] = { id = id, name = n, lv = lv, train = train, quest = quest }
  end
  -- radek v klientske tabulce: { skill line, ..., [5] = zpusob ziskani (0 = trener / quest), [6] = maska trid (0 = cela skill line) }
  local sla = type(D.sla) == 'table' and D.sla or {}
  local bit1 = MASK[cls]
  local function has(m) return type(m) == 'number' and math.floor(m / bit1) % 2 == 1 end
  local lines = {}   -- skill lines tridy (bez dovednosti petu a zbrani)
  local function classRow(id, trained)
    for _, x in ipairs(type(sla[id]) == 'table' and sla[id] or {}) do
      if x[5] == 0 and (x[6] == bit1 or (x[6] == 0 and lines[x[1]])) then return x end
      -- Parry, Dual Wield, Plate Mail: spolecne pro vic trid, uci je trener
      if trained and x[5] == 2 and has(x[6]) then return x end
    end
  end
  local taught = {}
  for _, t in pairs(D.trainer) do
    if t.t == 0 and t.cl == CID[cls] then
      for s, v in pairs(t.s or {}) do
        local ts = D.tspell and D.tspell[s]
        local id = ts and tonumber(ts.learn) or s
        taught[id] = tonumber(v[4]) or 0
        for _, x in ipairs(type(sla[id]) == 'table' and sla[id] or {}) do if x[6] == bit1 and x[5] == 0 then lines[x[1]] = true end end
      end
    end
  end
  -- kouzlo, ktere klient Foreveru uz tride nedava (stare ranky apod.), vynechat
  for id, lv in pairs(taught) do if classRow(id, true) then add(id, lv, true) end end
  for id in pairs(sla) do
    local x = not taught[id] and classRow(id)
    if x and (lines[x[1]] or QUEST[cls][id] or cls ~= 'HUNTER') then add(id, nil, false) end   -- hunter: bez schopnosti petu
  end
  -- stejne jmeno i level = vedlejsi efekt kouzla (Holy Nova heal, vybuch pasti): nechat to od trenera, pak nejnizsi id
  local by, list = {}, {}
  for _, e in pairs(got) do
    local k = e.name .. '|' .. e.lv
    local o = by[k]
    local function w(a) return a.quest and 3 or (a.train and 2 or 1) end
    if not o or w(e) > w(o) or (w(e) == w(o) and e.id < o.id) then by[k] = e end
  end
  local groups = {}
  for _, e in pairs(by) do groups[e.name] = groups[e.name] or {} table.insert(groups[e.name], e) end
  for n, g in pairs(groups) do
    table.sort(g, function(a, b) if a.lv ~= b.lv then return a.lv < b.lv end return a.id < b.id end)
    local top = 0
    for _, e in ipairs(g) do e.rank, e.sub = spellRank(e.id) top = math.max(top, e.rank or 0) end
    for i, e in ipairs(g) do
      e.top, e.prev, e.talent = top, g[i - 1], names[n] == true
      e.group = g
      -- rank 1 kouzla z talentu dava talent
      if not (e.talent and not e.quest and not e.train and (e.rank or 1) <= 1) then list[#list + 1] = e end
    end
  end
  table.sort(list, function(a, b)
    if a.lv ~= b.lv then return a.lv < b.lv end
    if a.name ~= b.name then return a.name < b.name end
    return a.id < b.id
  end)
  -- talenty nacte hra az po prihlaseni: seznam sve tridy ulozit, az kdyz je strom znamy
  if list[1] and not missing and (cls ~= myClass() or names ~= TALENT) then cache[cls] = list end
  return list
end
U.classSpells = classSpells

-- zaznam z trenera (jen tahle postava): presny level a cena; doplni i kouzla, ktera ForeverDB nezna
local function trainerRecord(cls)
  local rec = ns.db and ns.db.trainSpells
  if not (rec and rec.class == cls and type(rec.list) == 'table') then return nil end
  local byId, byName = {}, {}
  for _, e in ipairs(rec.list) do
    if e.id then byId[e.id] = e end
    if type(e.name) == 'string' then byName[e.name .. '|' .. tostring(e.lvl)] = e end
  end
  return rec, byId, byName
end

-- kouzla pro postavu (own) / pro cizi tridu: { e, lv, cost, icon, state = nil / 'talent' / 'first' }
local function spellsFor(cls, own)
  local out = {}
  local _, _, race = pc(UnitRace, 'player')
  race = safeNum(race)
  local fac = safe(pc(UnitFactionGroup, 'player'))
  local rec, byId, byName
  if own then rec, byId, byName = trainerRecord(cls) end
  local used = {}
  for _, e in ipairs(classSpells(cls) or {}) do
    local ok = not (FACTION[e.id] and FACTION[e.id] ~= fac)
    if own and cls == 'PRIEST' and RACE[e.name] and RACE[e.name] ~= race then ok = false end
    local r = rec and (byId[e.id] or byName[e.name .. '|' .. e.lv])
    if r then used[r] = true end
    if ok then
      local x = { e = e, id = e.id, name = e.name, lv = r and (r.lvl or 0) > 0 and r.lvl or e.lv, cost = r and r.cost or nil, quest = e.quest }
      if own then
        -- znam ho, nebo uz mam vyssi rank (nektere ranky se v knize nahrazuji)
        local have, any = false, false
        for _, g in ipairs(e.group) do
          if known(g.id) then any = true if g.lv >= e.lv then have = true end end
        end
        if not any and ns.rankCount and ns.rankCount(e.name) > 0 then any = true end
        x.have = have
        if not any and not r and e.talent then x.state = 'talent'
        elseif not any and e.group[1] ~= e and e.group[1].quest then x.state, x.first = 'first', e.group[1] end
      elseif e.talent then x.state = 'talent' end
      if not x.have then out[#out + 1] = x end
    end
  end
  for _, r in ipairs(rec and rec.list or {}) do
    if not used[r] and type(r.name) == 'string' and (r.lvl or 0) > 0 and not (r.id and known(r.id)) then
      out[#out + 1] = { id = r.id, name = r.name, sub = r.rank, lv = r.lvl, cost = r.cost, icon = r.icon }
    end
  end
  return out, rec ~= nil
end
U.spellsFor = spellsFor

------------------------------------------------------------------------------------------
-- Zobrazeni
------------------------------------------------------------------------------------------
local function money(c) return ns.coin and ns.coin(c) or (tostring(c) .. 'c') end
local function plural(n, a, b, c) return ('%d %s'):format(n, n == 1 and a or (n < 5 and b or c)) end
local function kouzel(n) return plural(n, 'kouzlo', 'kouzla', 'kouzel') end
local function questu(n) return plural(n, 'class quest', 'class questy', 'class questu') end

local function rankText(x)
  local e = x.e
  if not e then return x.sub or '' end
  if e.rank then return e.top > 1 and ('rank %d/%d'):format(e.rank, e.top) or 'rank ' .. e.rank end
  return e.sub == 'Passive' and 'pasivni' or ''
end
local function note(x)
  if x.state == 'talent' then return '|cff808080jen s talentem|r' end
  if x.state == 'first' then return '|cffff8855nejdriv ' .. x.first.name .. ' (class quest)|r' end
  if x.quest then return '|cffffd200z class questu|r' end
  -- prvni rank = uplne nove kouzlo
  if x.e and x.e.group[1] == x.e and (x.e.rank or 1) == 1 then return '|cff40ff60nove kouzlo|r' end
  return 'u trenera'
end
local function spellRow(x)
  local rk = rankText(x)
  local tip = { { 'Level', tostring(x.lv) } }
  if x.cost and x.cost > 0 then tip[#tip + 1] = { 'Cena u trenera', money(x.cost) } end
  if x.state == 'talent' then tip[#tip + 1] = { 'Dalsi rank kouzla z talentu: u trenera ho koupis, jen kdyz talent mas.' } end
  return { icon = x.icon or spellIcon(x.id), title = (x.state == 'talent' and '|cff9aa6b8' or '|cff71d5ff') .. x.name .. '|r' .. (rk ~= '' and ('  |cffa8977a' .. rk .. '|r') or ''),
    sub = note(x), right = x.cost and x.cost > 0 and money(x.cost) or '', link = x.id and ('spell:' .. x.id) or nil, tip = tip, dim = x.state == 'talent' }
end
local function questRow(u, cls)
  local D, Q = DB(), ns.ClassQ
  local i = D.quest[u.q]
  local get = Q.getText(u.c, 3)
  local sub = '|cffffd200class quest|r'
  if not u.first then sub = sub .. ' - pokracovani retezu' end
  if u.more > 0 then sub = sub .. (' (+%d %s)'):format(u.more, u.more == 1 and 'krok' or (u.more < 5 and 'kroky' or 'kroku')) end
  return { icon = u.st == 'log' and 'Interface\\GossipFrame\\ActiveQuestIcon' or 'Interface\\GossipFrame\\AvailableQuestIcon',
    title = ('|cff9aa6b8[%d]|r %s'):format(i[2] or 0, i[1]), sub = sub .. (get ~= '' and (' - ' .. get) or ''), link = 'quest:' .. u.q,
    tip = get ~= '' and ('Retez da: ' .. Q.getText(u.c, 12)) or nil, open = function() return Q.detail(u.c, cls) end }
end

local open = {}   -- rucne rozepsane / sbalene levely: [trida .. level] = true / false

function U.view(cls, cb, try)
  if ns.Route and ns.Route.load and not DB() then pcall(ns.Route.load) end
  if not DB() then return { { text = '|cffff8855Prehled dalsich levelu potrebuje addon ForeverDB.|r' } }, 'Dalsi levely' end
  local mine = myClass()
  cls = cls or mine
  local own, L = cls == mine, lvl()
  if not MASK[cls] then return { { text = 'Neznama trida.' } }, 'Dalsi levely' end
  missing = false
  local spells, seen = spellsFor(cls, own)
  if missing and cb and C_Timer and (try or 1) <= 3 then
    C_Timer.After(try or 1, function() pcall(function() cb((U.view(cls, cb, (try or 1) + 1))) end) end)
  end
  local quests = {}
  if ns.ClassQ and ns.ClassQ.unlocks then
    local ok, q = pcall(ns.ClassQ.unlocks, cls)
    if ok then quests = q end
  end
  local out = { cap = 400 }
  local from = own and L + 1 or 1
  local at = {}
  local now, later = {}, {}
  for _, x in ipairs(spells) do
    if own and x.lv <= L then
      -- jen co jde opravdu koupit; talentove ranky bez talentu ne
      if not x.state and not x.quest then now[#now + 1] = x end
    else
      at[x.lv] = at[x.lv] or {}
      table.insert(at[x.lv], x)
    end
  end
  if own then
    table.sort(now, function(a, b) if a.lv ~= b.lv then return a.lv > b.lv end return a.name < b.name end)
    local sum, priced = 0, true
    for _, x in ipairs(now) do if x.cost then sum = sum + x.cost else priced = false end end
    local ready = {}
    for l, list in pairs(quests) do
      -- starsi class questy jsou v Class questy; tady jen cerstve odemcene
      if l <= L and l >= L - 4 then for _, u in ipairs(list) do if u.st == 'ready' or u.st == 'log' then ready[#ready + 1] = u end end end
    end
    table.sort(ready, function(a, b) return a.q < b.q end)
    if now[1] or ready[1] then
      out[#out + 1] = { head = ('Uz ted (level %d)'):format(L),
        right = now[1] and (kouzel(#now) .. ((priced and sum > 0) and (' za ' .. money(sum)) or '')) or questu(#ready) }
      for _, x in ipairs(now) do out[#out + 1] = spellRow(x) end
      for _, u in ipairs(ready) do out[#out + 1] = questRow(u, cls) end
    else
      out[#out + 1] = { text = ('|cff40ff60Na levelu %d mas od trenera vsechno.|r'):format(L) }
    end
    if L < MAX and not seen then
      out[#out + 1] = { text = '|cff9aa6b8Ceny se doplni, az se zastavis u trenera sve tridy (Forever je ma jine nez Classic).|r' }
    end
  else
    out[1] = { text = ('|cff9aa6b8%s: kouzla a class questy podle levelu. Co uz umis a ceny se ukazuji jen u tve tridy.|r'):format(ns.ClassQ and ns.ClassQ.NAME[cls] or cls) }
  end
  local shown = 0
  for l = from, MAX do
    local sp, qs = at[l] or {}, quests[l] or {}
    if sp[1] or qs[1] then
      shown = shown + 1
      table.sort(sp, function(a, b)
        local x, y = a.state == 'talent', b.state == 'talent'
        if x ~= y then return y end
        return a.name < b.name
      end)
      local key = cls .. l
      local full = open[key]
      if full == nil then full = own and shown <= CARDS end
      local n, tal, sum, priced = 0, 0, 0, true
      for _, x in ipairs(sp) do
        if x.state == 'talent' then tal = tal + 1
        else
          n = n + 1
          if x.cost then sum = sum + x.cost elseif not x.quest then priced = false end
        end
      end
      local r = {}
      if n > 0 then r[#r + 1] = kouzel(n) .. ((priced and sum > 0) and (' za ' .. money(sum)) or '') end
      if n == 0 and tal > 0 then r[#r + 1] = kouzel(tal) .. ' s talentem' end
      if qs[1] then r[#r + 1] = questu(#qs) end
      out[#out + 1] = { head = 'Level ' .. l, right = table.concat(r, ', '), expanded = full,
        run = cb and function() open[key] = not full cb((U.view(cls, cb))) end or nil }
      if full then
        for _, x in ipairs(sp) do out[#out + 1] = spellRow(x) end
        for _, u in ipairs(qs) do out[#out + 1] = questRow(u, cls) end
      else
        local ic = {}
        for _, x in ipairs(sp) do ic[#ic + 1] = spellRow(x) end
        for _, u in ipairs(qs) do ic[#ic + 1] = questRow(u, cls) end
        out[#out + 1] = { icons = ic }
      end
    end
  end
  if own and L >= MAX then out[#out + 1] = { text = '|cff9aa6b8Mas maximalni level. Tlacitky nahore se muzes podivat na jinou tridu.|r' } end
  return out, 'Dalsi levely'
end

-- /cm levely [trida]
function U.open(arg)
  local cls
  arg = (arg or ''):lower():gsub('%s', '')
  if arg ~= '' then for c in pairs(MASK) do if c:lower():find(arg, 1, true) == 1 then cls = c end end end
  if not (ns.Options and ns.Options.toggle) then return end
  ns.Options.toggle('explore')
  if ns.Options.levelUp then ns.Options.levelUp(cls) end
end
