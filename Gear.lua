-- ClaudeMaster: radce na gear. Kazdy item ohodnoti podle vah statu (podle tridy / specu)
-- a porovna s tim, co mas na sobe:
--  * tooltip itemu: sipka nahoru/dolu a o kolik % je lepsi / horsi (nebo "od lvl X")
--  * mimo boj: v batohu je lepsi kus -> tip, klik ho nasadi
--  * /cm gear = seznam vylepseni z batohu, /cm gear <spec> = jine vahy, /cm vahy str=1 sta=0.5 ... = vlastni
-- Staty cteme z tooltipu (funguje i s nahodnymi priponami "of the Owl" apod.).
local ADDON, ns = ...
local pc, safe, safeNum, safeBool = ns.pc, ns.safe, ns.safeNum, ns.safeBool

local G = {}
ns.Gear = G

------------------------------------------------------------------------------------------
-- Vahy statu (EP: kolik "bodu" ma 1 jednotka statu; % = 1 % critu/hitu)
------------------------------------------------------------------------------------------
-- Hodnoty { na lvl 45, na lvl 60 } se prolinaji podle levelu (pod 45 klesaji). Odvozeno z
-- MythicSim Forever enginu (spell power = 1, u melee sila = 1): crit/hit rostou s gearem a levelem.
G.SPECS = {
  frost = { label = 'Frost Mage', rdps = { 2, 0.5 }, sppen = 0.3, sp = 1, frostsp = 1, int = { 0.15, 0.25 }, spi = { 0.05, 0.1 }, sta = 0.2,
    spcrit = { 4.1, 10 }, sphit = { 4.8, 13 }, mp5 = 1, armor = 0.003 },
  arcane = { label = 'Arcane Mage', rdps = { 2, 0.5 }, sppen = 0.3, sp = 1, arcanesp = 1, int = { 0.4, 0.7 }, spi = 0.1, sta = 0.2,
    spcrit = { 4, 9 }, sphit = { 4.5, 12 }, mp5 = 1.2, armor = 0.003 },
  fire = { label = 'Fire Mage', rdps = { 2, 0.5 }, sppen = 0.3, sp = 1, firesp = 1, int = { 0.15, 0.25 }, spi = 0.05, sta = 0.2,
    spcrit = { 5, 11 }, sphit = { 4.8, 13 }, mp5 = 1, armor = 0.003 },
  affli = { label = 'Affliction Warlock', rdps = { 2, 0.5 }, sppen = 0.3, sp = 1, shadowsp = 1, int = { 0.25, 0.3 }, spi = { 0.2, 0.25 }, sta = 0.4,
    spcrit = { 1.5, 4 }, sphit = { 3.5, 11 }, mp5 = 0.6, armor = 0.003 },
  demo = { label = 'Demonology Warlock', rdps = { 2, 0.5 }, sppen = 0.3, sp = 1, shadowsp = 0.9, firesp = 0.2, int = { 0.25, 0.3 }, spi = 0.2, sta = 0.5,
    spcrit = { 2.5, 6 }, sphit = { 3.3, 11 }, mp5 = 0.6, armor = 0.005 },
  -- Forever: Destruction = ohen (Incinerate, Immolate, Conflagrate); stin jen Shadowburn / Searing... -> shadow skoro nic
  destro = { label = 'Destruction Warlock', rdps = { 2, 0.5 }, sppen = 0.3, sp = 1, firesp = 0.9, shadowsp = 0.1, int = { 0.25, 0.3 },
    spi = { 0.2, 0.2 }, sta = 0.35, spcrit = { 2.9, 8 }, sphit = { 3.3, 11 }, mp5 = 0.6, armor = 0.002 },
  -- ret (sila = 1 = 2 AP): spell power ~ 2 AP (Righteousness, Holy Strike, Judgement, Consecration)
  ret = { label = 'Retribution Paladin', str = 1, agi = 0.5, ap = 0.5, sp = 1, holysp = 1, sta = 0.4, int = 0.15,
    spi = 0.05, crit = 10, hit = 9, dps = 7, armor = 0.015, mp5 = 0.8, def = 0.3 },
  prot = { label = 'Protection Paladin', sta = 1, armor = 0.06, def = 1.2, block = 0.5, str = 0.7, agi = 0.6, dodge = 12,
    parry = 10, sp = 0.6, holysp = 0.6, int = 0.2, dps = 2, hit = 6 },
  -- healeri: "+X Damage and Healing" dava sp i heal -> heal uz leceni zapocita, cisty spell damage healerovi skoro nic
  -- (icy-veins WoW Forever Holy: Healing Power > Int > Crit > Spirit > MP5); drive sp ~1 = leceni 2x
  holy = { label = 'Holy Paladin', heal = 1, sp = 0.1, int = 0.8, mp5 = 2, spcrit = 8, spi = 0.2, sta = 0.2, armor = 0.003 },
  balance = { label = 'Balance Druid', sppen = 0.3, sp = 1, natsp = 0.7, arcanesp = 0.3, int = 0.3, spi = 0.2, sta = 0.2,
    spcrit = { 4, 9 }, sphit = { 4.5, 11 }, mp5 = 1, armor = 0.003 },
  -- resto: heal = 1; spirit (regenerace pri castu, Bloom talent) a int drzi manu, mp5 hodne
  resto = { label = 'Restoration Druid', heal = 1, sp = 0.1, int = 0.6, spi = 0.55, mp5 = 1.8, spcrit = 6, sta = 0.2,
    armor = 0.003 },
  feral = { label = 'Feral Druid', agi = 1.05, str = 1, ap = 0.5, feralap = 0.5, sta = 0.5, crit = 14, hit = 14, armor = 0.02 },
  -- shaman: hybrid (leveling melee + leceni) / resto / elemental / enhancement
  -- Forever: Mental Dexterity (AP = Int) a Mental Quickness (leceni = 30 % Int) -> Intellect je hlavni stat
  shhybrid = { label = 'Shaman hybrid (melee + leceni)', int = 0.9, heal = 0.4, sp = 0.4, agi = 0.4, str = 0.5, ap = 0.25,
    sta = 0.5, spi = 0.2, mp5 = 1, crit = 5, spcrit = 3, armor = 0.01, dps = 3 },
  shresto = { label = 'Restoration Shaman', heal = 1, sp = 0.1, int = 0.75, mp5 = 2, spcrit = 6, spi = 0.2, sta = 0.2,
    armor = 0.003 },
  shele = { label = 'Elemental Shaman', sppen = 0.3, sp = 1, natsp = 0.8, firesp = 0.2, int = { 0.25, 0.4 }, spi = 0.1, sta = 0.2,
    spcrit = { 4, 9 }, sphit = { 4.5, 11 }, mp5 = 1, armor = 0.003 },
  shenh = { label = 'Enhancement Shaman', str = 1, agi = 0.9, ap = 0.5, sta = 0.4, int = 0.2, crit = 12, hit = 11, dps = 5,
    armor = 0.01, sp = 0.2 },
  -- hunter: DPS strelne zbrane (rdps) je hlavni; DPS zbrane na blizko (dps) skoro nic (jen Raptor Strike / Mongoose)
  hunter = { label = 'Hunter', agi = 1, ap = 0.45, rap = 0.45, str = 0.05, int = 0.2, sta = 0.35, crit = 12, hit = 12, rdps = 6, dps = 1,
    armor = 0.01, mp5 = 0.5 },
  generic = { label = 'obecne', sta = 0.5, armor = 0.01, str = 0.5, agi = 0.5, int = 0.5, sp = 0.5,
    shadowsp = 0.4, firesp = 0.4, frostsp = 0.4, arcanesp = 0.4, natsp = 0.4, holysp = 0.4 },
}
local CLASS_DEFAULT = { MAGE = 'frost', WARLOCK = 'destro', PALADIN = 'ret', DRUID = 'balance', SHAMAN = 'shhybrid', HUNTER = 'hunter' }

function G.spec()
  local s = ns.db and ns.db.gearSpec
  -- rucni volba plati jen pro spec (talenty), pri kterem byla nastavena (dual spec)
  local det = G.treeSpec and G.treeSpec()
  if s and det and ns.db.gearSpecFor == nil then ns.db.gearSpecFor = det end
  if s and det and ns.db.gearSpecFor ~= det then s = nil end
  if s == 'custom' and ns.db.gearWeights then return 'custom' end
  if s and G.SPECS[s] then return s end
  if det then return det end
  -- druid: podle talentu (resto / balance / feral)
  if ns.class == 'SHAMAN' and ns.Shaman and ns.Shaman.spec then
    local m = { resto = 'shresto', ele = 'shele', enh = 'shenh', hybrid = 'shhybrid' }
    return m[ns.Shaman.spec()] or 'shhybrid'
  end
  if ns.class == 'DRUID' and ns.Druid and ns.Druid.spec then
    local d = ns.Druid.spec()
    if d == 'resto' then return 'resto' elseif d == 'feral' then return 'feral' end
  end
  return CLASS_DEFAULT[ns.class] or 'generic'
end
local wCache = {}
-- vahy pro libovolny spec a level (i pro partaka v parte)
function G.weightsFor(s, lvl)
  if s == 'custom' then return ns.db.gearWeights or {} end
  if not G.SPECS[s] then s = 'generic' end
  lvl = lvl or 60
  if wCache[s .. lvl] then return wCache[s .. lvl] end
  local t = (lvl - 45) / 15
  local w = {}
  for k, v in pairs(G.SPECS[s]) do
    if type(v) == 'table' then
      if t >= 0 then w[k] = v[1] + (v[2] - v[1]) * math.min(1, t)
      else w[k] = v[1] * math.max(0.6, lvl / 45) end
    elseif type(v) == 'number' then w[k] = v end
  end
  -- Forever haste (utok i kouzla) a "expertise" (mene dodge/parry): odhad z critu / hitu specu, pokud nejsou zadane
  if w.haste == nil then w.haste = 0.8 * math.max(w.crit or 0, w.spcrit or 0) end
  if w.expertise == nil then w.expertise = 0.9 * (w.hit or 0) end
  wCache[s .. lvl] = w
  return w
end
function G.weights() return G.weightsFor(G.spec(), safeNum(UnitLevel('player')) or 60) end

------------------------------------------------------------------------------------------
-- Cteni statu z radku tooltipu
------------------------------------------------------------------------------------------
local STAT = { Strength = 'str', Agility = 'agi', Stamina = 'sta', Intellect = 'int', Spirit = 'spi', Armor = 'armor',
  Defense = 'def' }
local SCHOOL = { Frost = 'frostsp', Fire = 'firesp', Shadow = 'shadowsp', Holy = 'holysp', Arcane = 'arcanesp', Nature = 'natsp' }

-- pozor: gsub vraci 2 hodnoty a tonumber(x, 0) spadne -> nejdriv do promenne
local function num(s) local x = (s or ''):gsub(',', '') return tonumber(x) end
local function parseLine(t, st)
  local v, k = t:match('^%+(%d+) (%a+)$')
  if v and STAT[k] then st[STAT[k]] = (st[STAT[k]] or 0) + num(v) return end
  v, k = t:match('^%-(%d+) (%a+)$')          -- zaporne staty ("-10 Spirit")
  if v and STAT[k] then st[STAT[k]] = (st[STAT[k]] or 0) - num(v) return end
  v = t:match('^([%d,]+) Armor$') if v then st.armor = (st.armor or 0) + num(v) return end
  -- zelene radky suffixu ("of Shadow Wrath" apod.): "+7 Shadow Spell Damage", "+12 Spell Damage", "+20 Healing Spells"
  local sv, sch0 = t:match('^%+(%d+) (%a+) Spell Damage$')
  if sv and SCHOOL[sch0] then st[SCHOOL[sch0]] = (st[SCHOOL[sch0]] or 0) + num(sv) return end
  v = t:match('^%+(%d+) Spell Damage$') or t:match('^%+(%d+) Spell Power$') or t:match('^%+(%d+) Damage and Healing Spells$')
    or t:match('^%+(%d+) Spell Damage and Healing$')
  if v then st.sp = (st.sp or 0) + num(v) if t:find('Healing') then st.heal = (st.heal or 0) + num(v) end return end
  v = t:match('^%+(%d+) Healing Spells$') or t:match('^%+(%d+) Healing$')
  if v then st.heal = (st.heal or 0) + num(v) return end
  sch0, sv = t:match('^Increases (%a+) spell damage by (%d+)')
  if sch0 and SCHOOL[sch0] then st[SCHOOL[sch0]] = (st[SCHOOL[sch0]] or 0) + num(sv) return end
  v = t:match('^(%d+) Block$') if v then st.block = (st.block or 0) + num(v) return end
  v = t:match('%(([%d%.]+) damage per second%)') if v then st.dps = (st.dps or 0) + num(v) return end
  if not t:find('^Equip:') then return end
  -- Classic klient: "Equip: +20 Attack Power.", "+24 ranged Attack Power.", "+X Attack Power in Cat, Bear, and Dire Bear forms only.",
  -- "Increased Defense +7.", "Decreases the magical resistances of your spell targets by 10." (nalezeno simulatorem tools/sim.lua)
  local fap = t:match('^Equip: %+(%d+) Attack Power in Cat')
  if fap then st.feralap = (st.feralap or 0) + num(fap) return end
  local rap = t:match('^Equip: %+(%d+) [Rr]anged [Aa]ttack [Pp]ower')
  if rap then st.rap = (st.rap or 0) + num(rap) return end
  local ap0 = t:match('^Equip: %+(%d+) [Aa]ttack [Pp]ower')
  if ap0 and not t:find('when fighting') then st.ap = (st.ap or 0) + num(ap0) return end
  -- WoW Forever vlastni staty (tooltipy z /cm tipy): haste a "expertise"
  local ha = t:match('attack speed and casting speed by (%d+%.?%d*)')
  if ha then st.haste = (st.haste or 0) + num(ha) return end
  local ex = t:match('chance to be Dodged or Parried by (%d+%.?%d*)')
  if ex then st.expertise = (st.expertise or 0) + num(ex) return end
  local bv = t:match('[Bb]lock [Vv]alue of your shield by (%d+)')
  if bv then st.block = (st.block or 0) + num(bv) return end
  local def0 = t:match('Increased Defense %+(%d+)')
  if def0 then st.def = (st.def or 0) + num(def0) return end
  local pen0 = t:match('magical resistances of your spell targets by (%d+)')
  if pen0 then st.sppen = (st.sppen or 0) + num(pen0) return end
  local h, d = t:match('healing done by up to (%d+) and damage done by up to (%d+)')
  if h then st.heal = (st.heal or 0) + num(h) st.sp = (st.sp or 0) + num(d) return end
  v = t:match('damage and healing done by magical spells and effects by up to (%d+)')
  if v then st.sp = (st.sp or 0) + num(v) st.heal = (st.heal or 0) + num(v) return end
  v = t:match('healing done by spells and effects by up to (%d+)') if v then st.heal = (st.heal or 0) + num(v) return end
  local sch
  sch, v = t:match('damage done by (%a+) spells and effects by up to (%d+)')
  if sch and SCHOOL[sch] then st[SCHOOL[sch]] = (st[SCHOOL[sch]] or 0) + num(v) return end
  v = t:match('critical strike with spells by (%d+%.?%d*)') if v then st.spcrit = (st.spcrit or 0) + num(v) return end
  v = t:match('critical strike by (%d+%.?%d*)') if v then st.crit = (st.crit or 0) + num(v) return end
  v = t:match('chance to hit with spells by (%d+%.?%d*)') if v then st.sphit = (st.sphit or 0) + num(v) return end
  v = t:match('chance to hit with all spells and attacks by (%d+%.?%d*)')
  if v then st.hit = (st.hit or 0) + num(v) st.sphit = (st.sphit or 0) + num(v) return end
  v = t:match('chance to hit by (%d+%.?%d*)') if v then st.hit = (st.hit or 0) + num(v) return end
  v = t:match('[Aa]ttack [Pp]ower by (%d+)') if v then st.ap = (st.ap or 0) + num(v) return end
  v = t:match('Restores (%d+) [Mm]ana per 5') if v then st.mp5 = (st.mp5 or 0) + num(v) return end
  v = t:match('Restores (%d+) [Hh]ealth per 5') if v then st.hp5 = (st.hp5 or 0) + num(v) return end
  v = t:match('[Dd]efense by (%d+)') if v then st.def = (st.def or 0) + num(v) return end
  v = t:match('[Dd]odge an attack by (%d+%.?%d*)') if v then st.dodge = (st.dodge or 0) + num(v) return end
  v = t:match('[Pp]arry an attack by (%d+%.?%d*)') if v then st.parry = (st.parry or 0) + num(v) return end
  v = t:match('block attacks with a shield by (%d+%.?%d*)') if v then st.blockpct = (st.blockpct or 0) + num(v) return end
  v = t:match('pierce (%d+) [Mm]agical [Rr]esistance') or t:match('[Ss]pell [Pp]enetration by (%d+)')
  if v then st.sppen = (st.sppen or 0) + num(v) return end
  v = t:match('[Ss]pell [Dd]amage by up to (%d+)') or t:match('[Ss]pell [Pp]ower by (%d+)')
  if v then st.sp = (st.sp or 0) + num(v) return end
  local lo = t:lower()
  for name, key in pairs(STAT) do
    v = lo:match(name:lower() .. ' by (%d+)')
    if v then st[key] = (st[key] or 0) + num(v) return end
  end
end
local function total(st) local n = 0 for _, x in pairs(st) do n = n + x end return n end
-- staty z volneho textu (popis enchantu, "Use:" lektvaru / jidla): "+3 Agility", "Increases Intellect by 25", spell power...
function G.statsFromText(t)
  local st = {}
  if type(t) ~= 'string' then return st end
  for v, k in t:gmatch('%+(%d+) (%a+)') do parseLine('+' .. v .. ' ' .. k, st) end
  for part in (t .. '.'):gmatch('([^%.]+)%.') do
    local tmp = {}
    parseLine('Equip: ' .. part, tmp)
    for k, v in pairs(tmp) do if not st[k] then st[k] = v end end
  end
  return st
end
local function secs(n, u)
  n = tonumber(n) or 0
  u = (u or ''):lower()
  if u:find('^min') then return n * 60 elseif u:find('^hour') then return n * 3600 end
  return n
end
-- "Use:" efekt: prumerny prinos = bonus * trvani / cooldown (odhad); co nejde spocitat -> fl.unk
local function useLine(t, st, fl)
  local d, du = t:match('for (%d+) (%a+)')
  local dur = d and secs(d, du)
  local cd
  local cm, cs = t:match('%((%d+) Min (%d+) Sec Cooldown%)')
  if cm then cd = tonumber(cm) * 60 + tonumber(cs)
  else
    local c, cu = t:match('%((%d+) (%a+) Cooldown%)')
    if c then cd = secs(c, cu) end
  end
  local body = t:gsub('^Use: ', '')
  local tmp = {}
  parseLine('Equip: ' .. body, tmp)
  if total(tmp) > 0 and dur and cd and cd > 0 then
    local k = math.min(1, dur / cd)
    for s, x in pairs(tmp) do st[s] = (st[s] or 0) + x * k end
    fl.est = true
  else
    fl.unk = true
  end
end
local function isRed(c)
  if type(c) ~= 'table' then return false end
  local ok, r, g, b = pcall(function() return c.r, c.g, c.b end)
  return ok and type(r) == 'number' and r > 0.9 and g < 0.3 and b < 0.3
end
-- data = tooltip data (C_TooltipInfo / postcall) -> staty, nelze nosit?, od levelu, priznaky
-- priznaky: est = Use: odhad, unk = efekt nelze spocitat, bound = Soulbound, classes = "Classes:" radek
-- setove bonusy: SETOF[st] = { name, k (nosis), n (celkem), b = { { th, st, active } } }
local SETOF = setmetatable({}, { __mode = 'k' })
G.SETOF = SETOF
local function setLine(t, set)
  local th, txt = t:match('^%((%d+)%) Set: (.+)$')
  local active = false
  if not txt then txt = t:match('^Set: (.+)$') active = txt ~= nil end
  if not txt then return false end
  local bst = {}
  parseLine('Equip: ' .. txt, bst)
  th = tonumber(th)
  -- prah aktivniho bonusu hra neukaze -> pamatovat si ho z doby, kdy byl jeste neaktivni "(N) Set:"
  local db = ns.db
  if db then
    db.setTh = db.setTh or {}
    if th then db.setTh[txt] = th elseif db.setTh[txt] then th = db.setTh[txt] end
  end
  set.b[#set.b + 1] = { th = th, st = bst, active = active, text = txt }
  return true
end
-- unikatni itemy ("Unique"): nejde nosit dva stejne (prsteny, trinkety)
local UNIQ = setmetatable({}, { __mode = 'k' })
G.UNIQ = UNIQ
function G.parse(data)
  if type(data) ~= 'table' or type(data.lines) ~= 'table' then return nil end
  local st, blocked, reqLvl, fl = {}, false, nil, {}
  local set, ranged
  for _, l in ipairs(data.lines) do
    local t = safe(l.leftText)
    if type(t) == 'string' then
      local sn, sk, sn2 = t:match('^(.-) %((%d+)/(%d+)%)$')
      if sn and tonumber(sn2) and tonumber(sn2) >= 2 and tonumber(sn2) <= 10 and not set then
        set = { name = sn, k = tonumber(sk), n = tonumber(sn2), b = {} }
      end
      if set and t:find('Set: ') and setLine(t, set) then
        -- setovy bonus: nepricitat k vlastnim statum itemu
      elseif t:find('^Use:') then useLine(t, st, fl)
      elseif t:find('^Chance on hit:') then fl.unk = true
      else
        local before = total(st)
        parseLine(t, st)
        if t:find('^Equip:') and total(st) == before then fl.unk = true end
      end
      if t == 'Soulbound' then fl.bound = true end
      if t == 'Unique' or t:find('^Unique%-Equipped') then fl.unique = true end
      -- strelna zbran / hulka ("Ranged" + "Bow" / "Wand"): jeji DPS se pocita zvlast (rdps)
      if t == 'Ranged' or t == 'Thrown' then ranged = true end
      if t == 'Binds when equipped' then fl.boe = true end
      fl.classes = fl.classes or t:match('^Classes: (.+)')
      if isRed(l.leftColor) or isRed(l.rightColor) then
        local lv = t:match('^Requires Level (%d+)')
        -- jen trvale prekazky (trida, rasa, profese, reputace); docasne cervene radky
        -- jako "Cannot change equip status while in combat" nebo cooldown neblokuji
        if lv then reqLvl = tonumber(lv)
        elseif t:find('^Classes:') or t:find('^Races:') or t:find('^Requires ') then blocked = true end
      end
    end
    local r = safe(l.rightText)
    if type(r) == 'string' and isRed(l.rightColor) then blocked = true end   -- napr. "Plate" cervene = neumis
  end
  -- caster item s obecnym "chance to hit by 1%" (napr. Spellweaver's Turban): hit je pro kouzla,
  -- jinak by ho caster (vaha jen sphit) nepocital vubec a kus by vypadal hur, nez je
  local caster = (st.sp or st.heal or st.shadowsp or st.firesp or st.frostsp or st.arcanesp or st.natsp or st.holysp)
    and not (st.str or st.agi or st.ap)
  if caster and st.hit and not st.sphit then st.sphit, st.hit = st.hit, nil end
  -- totez u setovych bonusu caster setu ("(2) Set: Improves your chance to hit by 1.0%." u Demonheart)
  if caster and set then
    for _, b in ipairs(set.b) do if b.st.hit and not b.st.sphit then b.st.sphit, b.st.hit = b.st.hit, nil end end
  end
  if set and #set.b > 0 then
    -- aktivni bonusy bez znameho prahu: bonusy jsou v tooltipu serazene podle prahu -> odzadu:
    -- posledni aktivni nejvys = tolik kusu, kolik nosis; pred bonusem se znamym prahem N je nejvys N-1
    local cur = set.k
    for i = #set.b, 1, -1 do
      local b = set.b[i]
      if b.active then
        if b.th then cur = math.min(cur, b.th - 1)
        else b.th = math.max(1, cur) b.guess = true cur = cur - 1 end
      end
    end
    SETOF[st] = set fl.set = set
  end
  if ranged and st.dps then st.rdps, st.dps = st.dps, nil end
  if fl.unique then UNIQ[st] = true end
  return st, blocked, reqLvl, fl
end
function G.score(st, w)
  if not st then return 0 end
  w = w or G.weights()
  local s = 0
  for k, v in pairs(st) do
    local wk = w[k]
    if k == 'rdps' and wk == nil then wk = w.dps end   -- vlastni vahy bez rdps: jako dps
    s = s + v * (wk or 0)
  end
  -- obecna spell power plati i pro skolu specu (sp = vsechny skoly)
  return s
end

------------------------------------------------------------------------------------------
-- Sloty
------------------------------------------------------------------------------------------
local SLOTS = {
  INVTYPE_HEAD = { 1 }, INVTYPE_NECK = { 2 }, INVTYPE_SHOULDER = { 3 }, INVTYPE_CHEST = { 5 }, INVTYPE_ROBE = { 5 },
  INVTYPE_WAIST = { 6 }, INVTYPE_LEGS = { 7 }, INVTYPE_FEET = { 8 }, INVTYPE_WRIST = { 9 }, INVTYPE_HAND = { 10 },
  INVTYPE_FINGER = { 11, 12 }, INVTYPE_TRINKET = { 13, 14 }, INVTYPE_CLOAK = { 15 },
  INVTYPE_WEAPON = { 16, 17 }, INVTYPE_2HWEAPON = { 16 }, INVTYPE_WEAPONMAINHAND = { 16 },
  INVTYPE_WEAPONOFFHAND = { 17 }, INVTYPE_SHIELD = { 17 }, INVTYPE_HOLDABLE = { 17 },
  INVTYPE_RANGED = { 18 }, INVTYPE_RANGEDRIGHT = { 18 }, INVTYPE_THROWN = { 18 }, INVTYPE_RELIC = { 18 },
}
local function equipLocOf(link)
  local f = C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant
  if not f then return nil end
  local _, _, _, loc = pc(f, link)
  return safe(loc)
end
-- tooltip data: presne (bag / slot postavy), jinak podle odkazu
local TI = C_TooltipInfo or {}
local tipData0
-- cteni tooltipu je drahe (stovky radku pri kazdem otevreni batohu) -> pamatovat podle odkazu itemu;
-- smaze se pri zmene levelu, vybaveni, profesi (recept "Already known") a kdyz naroste
local tipCache, tipN = {}, 0
function G.clearTipCache() tipCache, tipN = {}, 0 end
local function tipData(kind, a, b, link)
  if kind == 'bag' and link and tipCache[link] then return tipCache[link] end
  local d = tipData0(kind, a, b, link)
  if kind == 'bag' and link and type(d) == 'table' then
    if tipN > 600 then tipCache, tipN = {}, 0 end
    tipCache[link] = d tipN = tipN + 1
  end
  return d
end
tipData0 = function(kind, a, b, link)
  local d
  if kind == 'bag' and TI.GetBagItem then d = pc(TI.GetBagItem, a, b)
  elseif kind == 'inv' and TI.GetInventoryItem then d = pc(TI.GetInventoryItem, 'player', a) end
  if type(d) ~= 'table' and link and TI.GetHyperlink then d = pc(TI.GetHyperlink, link) end
  return d
end
local eqCache, eqAt = nil, -99
local function equipped()
  if eqCache and GetTime() - eqAt < 2 then return eqCache end
  local t = {}
  for slot = 1, 18 do
    local link = safe(pc(GetInventoryItemLink, 'player', slot))
    if link then
      local st = G.parse(tipData('inv', slot, nil, link))
      t[slot] = { link = link, st = st, score = G.score(st), loc = equipLocOf(link), set = st and SETOF[st] }
    end
  end
  eqCache, eqAt = t, GetTime()
  return t
end
function G.invalidate() eqCache = nil end
G.equipped = function() return equipped() end
G.tipData, G.equipLocOf = function(...) return tipData(...) end, equipLocOf

-- Porovnani: skore noveho vs. to, co by nahradil. -> pct (0.12 = +12 %), nahrazovany item, slot
-- muze postava nosit jednorucni zbran v offhandu? cls / lvl = jina postava (alt, partak)
-- (Classic: warrior a hunter se Dual Wield uci na lvl 20, rogue ho ma hned)
local DUALC = { WARRIOR = 20, ROGUE = 1, HUNTER = 20 }
function G.classCanDual(cls, lvl)
  local m = DUALC[cls]
  return m ~= nil and (lvl or 60) >= m
end
function G.canDual(cls, lvl)
  if cls then return G.classCanDual(cls, lvl) end
  if CanDualWield then
    local r = safeBool(pc(CanDualWield))
    if r ~= nil then return r end
  end
  if DUALC[ns.class] then return true end
  return ns.class == 'SHAMAN' and ns.known and ns.known('Dual Wield') or false
end
-- zbran v offhandu dava jen polovicni poskozeni -> jeji DPS se v offhandu pocita napul
local function ohAdj(st, w)
  local d = st and st.dps
  return d and -0.5 * d * ((w or G.weights()).dps or 0) or 0
end
G.ohAdj = ohAdj
local function idOf(l) return type(l) == 'string' and tonumber(l:match('item:(%d+)')) or nil end
-- nejlepsi jednorucni zbrane a offhandy/stity v batohu (k porovnani s obouruckou): po dvou, aby slo vynechat
-- prave porovnavany item; s dual wieldem se do offhandu hodi i jednorucni zbran (DPS napul)
local MH1 = { INVTYPE_WEAPON = true, INVTYPE_WEAPONMAINHAND = true }
local OHT = { INVTYPE_WEAPONOFFHAND = true, INVTYPE_SHIELD = true, INVTYPE_HOLDABLE = true }
local bbCache, bbAt = nil, -99
local function top2(list, e)
  if not list[1] or e.score > list[1].score then list[2] = list[1] list[1] = e
  elseif not list[2] or e.score > list[2].score then list[2] = e end
end
local function bagBest()
  if bbCache and GetTime() - bbAt < 3 then return bbCache end
  local r = { mh = {}, oh = {} }
  local getNum = (C_Container and C_Container.GetContainerNumSlots) or GetContainerNumSlots
  local getInfo = C_Container and C_Container.GetContainerItemInfo
  local lvl = safeNum(UnitLevel('player')) or 60
  local dual = G.canDual()
  if getNum and getInfo then
    for bag = 0, 4 do
      for slot = 1, safeNum(pc(getNum, bag)) or 0 do
        local info = pc(getInfo, bag, slot)
        local link = type(info) == 'table' and safe(info.hyperlink)
        local loc = type(link) == 'string' and equipLocOf(link)
        local asMH = loc and MH1[loc]
        local asOH = loc and (OHT[loc] and (loc ~= 'INVTYPE_WEAPONOFFHAND' or dual) or (dual and loc == 'INVTYPE_WEAPON'))
        if asMH or asOH then
          local st, blocked, req = G.parse(tipData('bag', bag, slot, link))
          if st and not blocked and not (req and req > lvl) then
            local sc = G.score(st)
            if asMH then top2(r.mh, { score = sc, link = link, st = st }) end
            if asOH then top2(r.oh, { score = sc + ohAdj(st), link = link, st = st }) end
          end
        end
      end
    end
  end
  bbCache, bbAt = r, GetTime()
  return r
end
-- hodnota setovych bonusu s prahem v (from, to]
local function setBonus(set, from, to, w)
  local v = 0
  for _, b in ipairs(set and set.b or {}) do
    if b.th and b.th > from and b.th <= to then v = v + G.score(b.st, w) end
  end
  return v
end
-- kolik kusu ktereho setu mas na sobe
local function setCounts(eq)
  local c = {}
  for _, e in pairs(eq) do if e.set then c[e.set.name] = (c[e.set.name] or 0) + 1 end end
  return c
end
-- hodnota setu pri N nasazenych kusech: aktivni bonusy cele + budouci bonusy (prah > N) pomerne N/prah
-- se slevou SET_FUTURE (dalsi kusy jeste nemas) -> kus noveho setu (Forever T1) ma cenu i pred 2. kusem a
-- odebrani kusu nasazeneho setu stoji aktivni i rozpracovane bonusy (pozadavek: nasazene sety vs budouci zmeny)
local SET_FUTURE = 0.5
G.SET_FUTURE = SET_FUTURE
local function setValue(set, n, w)
  local v = 0
  if n <= 0 then return 0 end
  for _, b in ipairs(set and set.b or {}) do
    if b.th then
      local x = G.score(b.st, w)
      if b.th <= n then v = v + x else v = v + x * (n / b.th) * SET_FUTURE end
    end
  end
  return v
end
G.setValue = setValue
-- zisk / ztrata setovych bonusu, kdyz novy item nahradi item ve slotu: +novemu, +staremu
local function setDelta(st, eq, slot, w)
  local ns0 = SETOF[st]
  local old = eq[slot] and eq[slot].set
  local cnt = setCounts(eq)
  local gain, loss = 0, 0
  if ns0 and not (old and old.name == ns0.name) then
    local c = cnt[ns0.name] or 0
    gain = setValue(ns0, c + 1, w) - setValue(ns0, c, w)
  end
  if old and not (ns0 and ns0.name == old.name) then
    local c = cnt[old.name] or 0
    loss = setValue(old, c, w) - setValue(old, c - 1, w)
  end
  return gain, loss
end
G.setDelta = setDelta
G.setBonus = setBonus
-- w = vahy (nil = aktualni spec), eqo = vybaveni k porovnani (nil = co mas na sobe)
-- cls / clvl = trida a level postavy, jejiz vybaveni je eqo (alt); nil = ty
function G.compare(link, st, w, eqo, cls, clvl)
  local loc = equipLocOf(link)
  local slots = loc and SLOTS[loc]
  if not slots then return nil end
  local dual = G.canDual(cls, clvl)
  -- offhand zbran bez dual wieldu nosit nejde
  if loc == 'INVTYPE_WEAPONOFFHAND' and not dual then return nil end
  local eq = eqo or equipped()
  local mh = eq[16]
  local mh2h = mh and mh.loc == 'INVTYPE_2HWEAPON'
  -- jednorucni zbran: bez dual wieldu jen do main hand; misto obourucky taky do main hand
  -- (jinak by se srovnavala s prazdnym offhandem a parak by byl ona sama)
  if loc == 'INVTYPE_WEAPON' and (not dual or mh2h) then slots = { 16 } end
  -- unikatni prsten / trinket: kdyz uz jeden stejny nosis, muze nahradit jen ten
  if UNIQ[st] and #slots > 1 then
    local id = idOf(link)
    for _, s in ipairs(slots) do
      if eq[s] and idOf(eq[s].link) == id then slots = { s } break end
    end
  end
  local W = w or G.weights()
  local function esc(e, s)
    if not e then return 0 end
    local v = (w or eqo) and G.score(e.st, w) or e.score
    if s == 17 then v = v + ohAdj(e.st, W) end
    return v
  end
  local base = G.score(st, w)
  local function newAt(s) return s == 17 and base + ohAdj(st, W) or base end
  local new, old, oldLink, slot
  if loc == 'INVTYPE_2HWEAPON' then
    local oh = eq[17]
    if mh and mh.link == link then return nil end       -- to uz mas na sobe
    new = base
    old = esc(mh, 16) + esc(oh, 17)
    oldLink, slot = mh and mh.link, 16
    local g, l = setDelta(st, eq, 16, w)
    new, old = new + g, old + l
  else
    local best
    for _, s in ipairs(slots) do
      local e = eq[s]
      if e and e.link == link then return nil end      -- to uz mas na sobe
      -- slot s nejvetsim ziskem, vcetne setovych bonusu, ktere by se ztratily / ziskaly
      local g, l = setDelta(st, eq, s, w)
      local n, o = newAt(s) + g, esc(e, s) + l
      if best == nil or n - o > best then best, new, old, oldLink, slot = n - o, n, o, e and e.link, s end
    end
    -- jednorucni zbran / stit misto obourucky: porovnat dvojici (s nejlepsim parakem z batohu) s obouruckou
    local partner
    if (slot == 16 or slot == 17) and mh2h then
      -- u alta jeho batoh nevidime -> bez paraka
      if not (eqo and cls) then
        for _, p in ipairs((slot == 17) and bagBest().mh or bagBest().oh) do
          if p.link ~= link then partner = p break end
        end
      end
      if slot == 17 and not partner then return nil end   -- offhand bez jednorucni zbrane nejde nosit
      if partner then
        local ps = 17
        if slot == 17 then ps = 16 end
        new = new + G.score(partner.st, w) + (ps == 17 and ohAdj(partner.st, W) or 0)
      end
      old, oldLink = esc(mh, 16), mh.link
    end
    if new <= 0 and old <= 0 then return nil end
    local pct = old > 0 and (new - old) / old or 1
    return pct, oldLink, slot, new, old, partner and partner.link
  end
  if new <= 0 and old <= 0 then return nil end
  local pct = old > 0 and (new - old) / old or 1
  return pct, oldLink, slot, new, old
end

------------------------------------------------------------------------------------------
-- Ostatni specy tve tridy (offspec): hodil by se item, kdybys prespecoval?
------------------------------------------------------------------------------------------
local CLASS_SPECS = { WARLOCK = { 'affli', 'demo', 'destro' }, MAGE = { 'arcane', 'fire', 'frost' },
  PALADIN = { 'holy', 'prot', 'ret' }, DRUID = { 'balance', 'feral', 'resto' }, SHAMAN = { 'shele', 'shenh', 'shresto' } }
local SHORT = { affli = 'Affli', demo = 'Demo', destro = 'Destro', arcane = 'Arcane', fire = 'Fire', frost = 'Frost',
  holy = 'Holy', prot = 'Prot', ret = 'Ret', balance = 'Balance', feral = 'Feral', resto = 'Resto', shele = 'Ele',
  shenh = 'Enh', shresto = 'Resto', shhybrid = 'Hybrid' }
G.SPEC_SHORT = SHORT
-- vybaveni pro spec: ulozena sada specu (gear podle specu), jinak co mas na sobe
local setEqCache = {}
local function eqForSpec(spec)
  local saved = ns.db and ns.db.gearSets and ns.db.gearSets[spec]
  if not saved or not (C_TooltipInfo and C_TooltipInfo.GetItemByID) then return nil end
  local c = setEqCache[spec]
  if c and c.saved == saved and GetTime() - c.at < 30 then return c.eq end
  local eq = {}
  for slot = 1, 18 do
    local id = saved[slot]
    if id then
      local link = safe(pc(GetInventoryItemLink, 'player', slot))
      local st
      if link and tonumber(link:match('item:(%d+)')) == id then
        st = G.parse(tipData('inv', slot, nil, link))
      else
        link = 'item:' .. id
        st = G.parse(pc(C_TooltipInfo.GetItemByID, id))
      end
      if st then eq[slot] = { link = link, st = st, loc = equipLocOf('item:' .. id), set = SETOF[st] } end
    end
  end
  setEqCache[spec] = { saved = saved, at = GetTime(), eq = eq }
  return eq
end
-- { { spec, label, pct } } pro ostatni specy, kde je item vylepsenim (> 3 %)
local offCache, offN = {}, 0
function G.offspecs(link, st)
  if ns.db and ns.db.offspecTips == false then return {} end
  local list = CLASS_SPECS[ns.class]
  if not list then return {} end
  local cur = G.spec()
  local key = link .. '@' .. tostring(cur)
  local c = offCache[key]
  if c and GetTime() - c.at < 20 then return c.r end
  local lvl = safeNum(UnitLevel('player')) or 60
  local r = {}
  for _, sp in ipairs(list) do
    if sp ~= cur then
      local pct = G.compare(link, st, G.weightsFor(sp, lvl), eqForSpec(sp))
      if pct and pct > 0.03 then r[#r + 1] = { spec = sp, label = SHORT[sp] or sp, pct = pct } end
    end
  end
  table.sort(r, function(a, b) return a.pct > b.pct end)
  if offN > 300 then offCache, offN = {}, 0 end
  offCache[key] = { at = GetTime(), r = r } offN = offN + 1
  return r
end
local function offText(r)
  local t = {}
  for _, o in ipairs(r) do t[#t + 1] = ('%s |cff40ff60+%d %%|r'):format(o.label, math.floor(o.pct * 100 + 0.5)) end
  return table.concat(t, ', ')
end
G.offText = offText

------------------------------------------------------------------------------------------
-- Tooltip itemu: sipka + %
------------------------------------------------------------------------------------------
local UP = '|TInterface\\AddOns\\ClaudeMaster\\Textures\\UpgradeArrow:14:14|t'
local DOWN = '|TInterface\\AddOns\\ClaudeMaster\\Textures\\DowngradeArrow:14:14|t'
local QUEST_TEX = 'Interface\\GossipFrame\\AvailableQuestIcon'
local COIN_TEX = 'Interface\\MoneyFrame\\UI-GoldIcon'
local function onItemTip(tt, data)
  if not ns.db or ns.db.gearTips == false then return end
  if tt ~= GameTooltip and tt ~= ItemRefTooltip then return end
  local okL, _, link = pcall(tt.GetItem, tt)
  link = okL and safe(link) or nil
  if type(link) ~= 'string' then return end
  local st, blocked, req, fl = G.parse(data)
  if not st and C_TooltipInfo and C_TooltipInfo.GetHyperlink then st, blocked, req, fl = G.parse(pc(C_TooltipInfo.GetHyperlink, link)) end
  fl = fl or {}
  -- u vendora / v bance: proc to radime prodat (kratke duvody prida myTip na svuj radek)
  local why0 = (G.merchant or G.bank) and G.sellWhy and G.sellWhy(tt, link) or nil
  if st then
    local ok, rest = pcall(G.myTip, tt, link, st, blocked, req, fl, why0)
    if ok then why0 = rest end
  end
  -- hodi se to tvym dalsim postavam? pak to neradit prodat
  local alts = {}
  if st and not fl.bound and G.altUps then
    local okA, r = pcall(G.altUps, link, st, req, fl)
    if okA and r then alts = r end
  end
  if #alts > 0 then why0 = nil end
  -- itemy na quest (hra u nich nic nepise)
  local qn = (G.questByLink and G.questByLink[link])
  if not qn then
    local iid = tonumber(link:match('item:(%d+)'))
    local MD = ns.MobDB
    if iid and MD and MD.questItemDone and MD.questItemDone(iid) then
      local names = {}
      for _, qq in ipairs(MD.itemQuests(iid) or {}) do names[#names + 1] = MD.questTitle(qq) or ('#' .. qq) end
      qn = { title = table.concat(names, ', '), done = true }
    else
      qn = G.questNeed and G.questNeed(link)
    end
  end
  if qn and qn.done then
    tt:AddLine('|T' .. QUEST_TEX .. ':14:14:0:0:64:64:0:64:0:64:140:140:140|t |cff9aa6b8Bylo na quest:|r |cffbbbbbb' .. (qn.title or '?') .. '|r |cff40ff60(hotovo)|r |cff9aa6b8- muzes prodat|r', 1, 1, 1, true)
  elseif qn then
    local cnt = (qn.need and qn.need > 0) and (' %d/%d'):format(qn.have or 0, qn.need) or ''
    local qt = qn.title or 'k zadnemu questu v logu |cff9aa6b8(asi uz splneny)|r'
    tt:AddLine('|T' .. QUEST_TEX .. ':14:14|t |cffffd100Quest:|r ' .. qt .. cnt .. ' |cff9aa6b8- neprodavat|r')
  end
  if why0 then tt:AddLine('|T' .. COIN_TEX .. ':14:14|t |cffffd100Prodat:|r |cffdddddd' .. why0 .. '|r', 1, 1, 1, true) end
  -- material / recept pro profesi partaka
  if G.matPeers and not fl.bound then
    local mp = G.matPeers(link, data)
    for i, p in ipairs(mp) do
      if i > 3 then break end
      tt:AddLine(('%s |cff66ccff%s|r |cff40ff60vyuzije (%s)|r'):format(UP, p.name, p.prof))
    end
  end
  -- tvoje dalsi postavy (jen kdyz to neni Soulbound - jinak jim to neposles)
  do
    for i, p in ipairs(alts) do
      if i > 3 then break end
      local s = p.empty and ('%s %s |cff40ff60prazdny slot|r'):format(UP, p.label)
        or ('%s %s |cff40ff60+%d %%|r'):format(UP, p.label, math.floor(p.pct * 100 + 0.5))
      if p.req then s = s .. (' |cffffcc00(od lvl %d)|r'):format(p.req) end
      tt:AddLine(s)
    end
  end
  -- parta s addonem: komu by se to hodilo (jen kdyz to neni Soulbound)
  if st and not fl.bound and G.peerUps then
    for i, p in ipairs(G.peerUps(link, st, req, fl)) do
      if i > 3 then break end
      local s = p.empty and ('%s |cff66ccff%s|r |cff40ff60muze vyuzit (prazdny slot)|r'):format(UP, p.name)
        or ('%s |cff66ccff%s|r |cff40ff60+%d %%|r'):format(UP, p.name, math.floor(p.pct * 100 + 0.5))
      if p.req then s = s .. (' |cffffcc00(od lvl %d)|r'):format(p.req) end
      tt:AddLine(s)
    end
  end
end
------------------------------------------------------------------------------------------
-- Tvoje dalsi postavy na uctu (alti): hodil by se jim item? (jejich ulozene vybaveni, spec a level)
------------------------------------------------------------------------------------------
-- zbroj (classID 4): 1 cloth, 2 leather, 3 mail, 4 plate, 6 stit, 7 libram, 8 idol, 9 totem; 0 = sperky, plast apod.
-- zbrane (classID 2): 0 1h sekera, 1 2h sekera, 2 luk, 3 puska, 4 1h palcat, 5 2h palcat, 6 kopi, 7 1h mec, 8 2h mec,
-- 10 hul, 13 pest, 15 dyka, 16 vrhaci, 18 kuse, 19 hulka
local function set(...) local t = {} for _, v in ipairs({ ... }) do t[v] = true end return t end
local PROF = {
  MAGE = { a = set(0, 1), w = set(7, 10, 15, 19) },
  WARLOCK = { a = set(0, 1), w = set(7, 10, 15, 19) },
  PRIEST = { a = set(0, 1), w = set(4, 10, 15, 19) },
  DRUID = { a = set(0, 1, 2, 8), w = set(4, 5, 10, 13, 15) },
  ROGUE = { a = set(0, 1, 2), w = set(2, 3, 4, 7, 13, 15, 16, 18) },
  HUNTER = { a = set(0, 1, 2, 3), w = set(0, 1, 2, 3, 6, 7, 8, 10, 13, 15, 16, 18), mail = 40 },
  SHAMAN = { a = set(0, 1, 2, 3, 6, 9), w = set(0, 1, 4, 5, 10, 13, 15), mail = 40 },
  WARRIOR = { a = set(0, 1, 2, 3, 4, 6), w = set(0, 1, 2, 3, 4, 5, 6, 7, 8, 10, 13, 15, 16, 18), plate = 40 },
  PALADIN = { a = set(0, 1, 2, 3, 4, 6, 7), w = set(0, 1, 4, 5, 6, 7, 8), plate = 40 },
}
-- umi to trida nosit? (nil = nevim)
local function canWear(cls, lvl, link, fl)
  local p = PROF[cls]
  if not p then return nil end
  if fl and fl.classes then
    local loc = (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[cls]) or cls
    local fem = LOCALIZED_CLASS_NAMES_FEMALE and LOCALIZED_CLASS_NAMES_FEMALE[cls]
    if not (fl.classes:find(loc, 1, true) or (fem and fl.classes:find(fem, 1, true))) then return false end
  end
  local f = C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant
  local _, _, _, _, _, ci, sc = pc(f, link)
  ci, sc = safeNum(ci), safeNum(sc)
  if ci == 4 then
    if sc and not p.a[sc] then return false end
    if sc == 3 and p.mail and (lvl or 60) < p.mail then return false end
    if sc == 4 and p.plate and (lvl or 60) < p.plate then return false end
  elseif ci == 2 then
    if sc and not p.w[sc] then return false end
  end
  return true
end
G.canWear = canWear
local altEq = {}
local function eqOfAlt(key, c)
  local sig = {}
  for s = 1, 18 do sig[#sig + 1] = c.eq[s] or '' end
  sig = table.concat(sig, '|')
  local e = altEq[key]
  if e and e.sig == sig then return e.eq end
  local eq = {}
  for slot, l in pairs(c.eq) do
    local st = G.parse(C_TooltipInfo and C_TooltipInfo.GetHyperlink and pc(C_TooltipInfo.GetHyperlink, l))
    if st then eq[slot] = { link = l, st = st, loc = equipLocOf(l), set = SETOF[st] } end
  end
  -- prazdny tooltip (item jeste nenacteny) -> nepamatovat
  local n = 0 for _ in pairs(eq) do n = n + 1 end
  local m = 0 for _ in pairs(c.eq) do m = m + 1 end
  if n >= m then altEq[key] = { sig = sig, eq = eq } end
  return eq
end
-- o kolik by item pomohl jine postave na uctu (c = zaznam z ClaudeMasterAccount.chars); nil = nemuze nosit / nejde spocitat
function G.charPct(key, c, link, st, fl)
  if not (type(c) == 'table' and c.class and type(c.eq) == 'table' and st) then return nil end
  if not canWear(c.class, c.level, link, fl or {}) then return nil end
  local w = G.weightsFor(c.spec or CLASS_DEFAULT[c.class] or 'generic', c.level or 60)
  local ok, pct = pcall(G.compare, link, st, w, eqOfAlt(key, c), c.class, c.level)
  return ok and safeNum(pct) or nil
end
-- { {label, pct, req, empty} } alti, kterym by item pomohl (> 3 %)
function G.altUps(link, st, req, fl)
  if not (ns.db and ns.db.altGearTips ~= false and ns.Account and ns.Account.alts) then return {} end
  if not (equipLocOf(link) and SLOTS[equipLocOf(link)]) then return {} end
  local out = {}
  for _, e in ipairs(ns.Account.alts()) do
    local c = e.c
    if c.class and type(c.eq) == 'table' and canWear(c.class, c.level, link, fl) then
      local w = G.weightsFor(c.spec or CLASS_DEFAULT[c.class] or 'generic', c.level or 60)
      local ok, pct, oldLink = pcall(G.compare, link, st, w, eqOfAlt(e.key, c), c.class, c.level)
      if ok and pct and pct > 0.03 then
        out[#out + 1] = { label = ns.Account.label(c, 12), pct = pct, empty = not oldLink,
          req = (req and c.level and req > c.level) and req or nil }
      end
    end
  end
  table.sort(out, function(x, y) return x.pct > y.pct end)
  return out
end
-- jeden radek: sipka + % vs nasazeny | ostatni specy | set | prodat
function G.myTip(tt, link, st, blocked, req, fl, sellWhy)
  local pct, oldLink, slot, newV, _, partner = G.compare(link, st)
  local isGear = equipLocOf(link) and SLOTS[equipLocOf(link)]
  if not pct then
    if isGear and fl.unk then tt:AddLine('|cff9aa6b8CM: efekt (proc / Use) nelze spocitat|r') end
    return sellWhy
  end
  local oldName = oldLink and oldLink:match('%[(.-)%]') or 'prazdny slot'
  if partner then oldName = oldName .. ' |cffffffff(s ' .. (partner:match('%[(.-)%]') or '?') .. ')|r' end
  local lvl = safeNum(UnitLevel('player')) or 60
  local txt
  if blocked then
    tt:AddLine('|cff888888CM: tohle nosit neumis|r')
    return sellWhy
  elseif (newV or 1) <= 0 then
    -- zadny stat, ktery tvuj spec ceni (trinket jen s Use: efektem, odolnosti...): ne "-100 %" (driv -101 % zaokrouhlenim)
    tt:AddLine(fl.unk and '|cff9aa6b8CM: jen situacni efekt (Use / proc), staty pro tvuj spec zadne|r'
      or ('|cff9aa6b8CM: nic pro tvuj spec (vs %s)|r'):format(oldName))
    return sellWhy
  elseif pct > 0.02 then
    txt = ('%s |cff40ff60+%d %%|r |cff9aa6b8vs %s|r'):format(UP, math.floor(pct * 100 + 0.5), oldName)
    if req and req > lvl then txt = txt .. (' |cffffcc00(od lvl %d)|r'):format(req) end
  elseif pct < -0.02 then
    txt = ('%s |cffff6060%d %%|r |cff9aa6b8vs %s|r'):format(DOWN, math.floor(pct * 100 + 0.5), oldName)
  else
    txt = '|cff9aa6b8= stejne jako ' .. oldName .. '|r'
  end
  local tags = {}
  if fl.est then tags[#tags + 1] = '|cffffcc00odhad Use:|r' end
  if fl.unk then tags[#tags + 1] = '|cff9aa6b8+ efekt nespocitan|r' end
  -- setove bonusy, ktere by se ziskaly / ztratily
  if slot then
    local eqn = equipped()
    local g, l = setDelta(st, eqn, slot)
    local ns1, old1, cnt1 = SETOF[st], eqn[slot] and eqn[slot].set, setCounts(eqn)
    local now = ns1 and not (old1 and old1.name == ns1.name) and setBonus(ns1, cnt1[ns1.name] or 0, (cnt1[ns1.name] or 0) + 1) or 0
    local lost = old1 and not (ns1 and ns1.name == old1.name) and setBonus(old1, (cnt1[old1.name] or 0) - 1, cnt1[old1.name] or 0) or 0
    if now > 0 then tags[#tags + 1] = '|cff40ff60vc. setoveho bonusu|r'
    elseif g > 0 then tags[#tags + 1] = '|cff40ff60krok k setovemu bonusu|r' end
    if lost > 0 then tags[#tags + 1] = '|cffff6060prijdes o setovy bonus|r'
    elseif l > 0 then tags[#tags + 1] = '|cffff8855rozbijes rozpracovany set|r' end
  end
  if #tags > 0 then txt = txt .. ' |cff667080(|r' .. table.concat(tags, '|cff667080, |r') .. '|cff667080)|r' end
  tt:AddLine(txt)
  -- ostatni specy: hodi se, kdybys prespecoval(a)
  local off = G.offspecs(link, st)
  local line2
  if #off > 0 then
    line2 = '|cff9aa6b8   offspec:|r ' .. offText(off)
    if pct <= 0.02 then line2 = line2 .. ' |cff9aa6b8- neprodavat|r' end
  end
  -- prodat (u obchodnika): kratce na stejny radek, kdyz duvod je jen "horsi / stejne"
  if #off > 0 and sellWhy and not sellWhy:find('^jen pro') and not sellWhy:find('nosit neumi') then sellWhy = nil end
  if sellWhy and (sellWhy:find('^horsi nez') or sellWhy:find('^stejne jako') or sellWhy:find('skoro bez uzitku')) then
    local coin = '|T' .. COIN_TEX .. ':12:12|t |cffffd100prodat|r'
    line2 = line2 and (line2 .. '   ' .. coin) or ('   ' .. coin)
    sellWhy = nil
  end
  if line2 then tt:AddLine(line2) end
  return sellWhy
end
if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
  pcall(TooltipDataProcessor.AddTooltipPostCall, Enum.TooltipDataType.Item, function(tt, data) pcall(onItemTip, tt, data) end)
end

------------------------------------------------------------------------------------------
-- Vylepseni v batohu
------------------------------------------------------------------------------------------
-- itemy, ktere potrebujes na quest (cile typu "5/10 Linen Cloth") -> [nazev malymi] = { title, have, need }
local qiCache, qiAt = nil, -99
function G.questItems()
  if qiCache and GetTime() - qiAt < 5 then return qiCache end
  local t = {}
  local texts = {}   -- { title, text } - popis a cile questu (pro itemy, ktere nejsou "seber X")
  local QL = C_QuestLog
  if QL and QL.GetNumQuestLogEntries and QL.GetInfo and QL.GetQuestObjectives then
    for i = 1, safeNum(pc(QL.GetNumQuestLogEntries)) or 0 do
      local info = pc(QL.GetInfo, i)
      local id = type(info) == 'table' and not info.isHeader and safeNum(info.questID)
      local objs = id and pc(QL.GetQuestObjectives, id)
      if id then
        local parts = {}
        if GetQuestLogQuestText then
          local d, o = pc(GetQuestLogQuestText, i)
          parts[#parts + 1] = safe(d) parts[#parts + 1] = safe(o)
        end
        for _, ob in ipairs(type(objs) == 'table' and objs or {}) do parts[#parts + 1] = safe(ob.text) end
        local all = {}
        for _, x in pairs(parts) do if type(x) == 'string' then all[#all + 1] = x end end
        texts[#texts + 1] = { title = safe(info.title) or '?', text = table.concat(all, ' '):lower() }
      end
      for _, o in ipairs(type(objs) == 'table' and objs or {}) do
        local txt = safe(o.text)
        if safe(o.type) == 'item' and type(txt) == 'string' then
          local name = txt:gsub('^%d+%s*/%s*%d+%s+', '')
          name = name:gsub(':%s*%d+%s*/%s*%d+$', '')
          name = name:gsub('%s+$', '')
          if name ~= '' then
            t[name:lower()] = { title = safe(info.title) or '?', have = safeNum(o.numFulfilled), need = safeNum(o.numRequired) }
          end
        end
      end
    end
  end
  qiCache, qiAt = t, GetTime()
  G.questTexts = texts
  return t
end
-- jmeno itemu vs. text cile questu: cil byva v mnozne cisle ("Gnoll Paws" vs item "Gnoll Paw")
local function qiLookup(n)
  local t = G.questItems()
  n = n:lower()
  return t[n] or t[n .. 's'] or t[n .. 'es'] or t[(n:gsub('y$', 'ies'))] or t[(n:gsub('fe?$', 'ves'))]
end
local QUEST_CLASS = (Enum and Enum.ItemClass and Enum.ItemClass.Questitem) or 12
function G.questNeed(link)
  local n = type(link) == 'string' and link:match('%[(.-)%]')
  if not n then return nil end
  local q = qiLookup(n)
  if q then return q end
  -- item tridy Quest (hra ho tak oznacuje) - i kdyz ho nejde sparovat s cilem v logu
  local gi = C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant
  local classID = gi and select(6, pc(gi, link))
  if safeNum(classID) == QUEST_CLASS then return { title = G.questByText(n), unknown = true } end
end
-- ke kteremu questu item patri podle textu questu (cele jmeno, jinak vyrazne slovo jako "Rog'mar")
local GENERIC = { report = 1, letter = 1, note = 1, orders = 1, journal = 1, book = 1, head = 1, key = 1, sample = 1,
  package = 1, crate = 1, box = 1, scroll = 1, map = 1, ring = 1, satchel = 1, supplies = 1, the = 1 }
function G.questByText(name)
  G.questItems()
  local texts = G.questTexts or {}
  local low = name:lower()
  for _, q in ipairs(texts) do if q.text:find(low, 1, true) then return q.title end end
  local best, hits
  for w in name:gmatch("[%a']+") do
    local lw = w:lower()
    if #w >= 4 and w:sub(1, 1):match('%u') and not GENERIC[lw] then
      local found, n = nil, 0
      for _, q in ipairs(texts) do if q.text:find(lw, 1, true) then found, n = q.title, n + 1 end end
      if n == 1 and (not hits or #w > #best) then best, hits = w, found end
    end
  end
  return hits and (hits .. ' (asi)') or nil
end
-- quest item podle hry (bag + slot): spolehlivejsi nez jmeno
-- neni to "quest" pro hrace: Soul Shard (warlock), Craftsman's Writ a veci jen na writy
local NOTQUEST = { [6265] = true }
local function writ(title) return type(title) == 'string' and title:find("Craftsman's Writ") ~= nil end
local function bagQuest(bag, slot, link)
  -- ForeverDB vi, na ktere questy item je: rozhoduje ona (odhad podle textu jen u neznamych itemu)
  local iid = type(link) == 'string' and tonumber(link:match('item:(%d+)'))
  if iid and NOTQUEST[iid] then return nil end
  if type(link) == 'string' and writ(link:match('%[(.-)%]')) then return nil end
  local MD = ns.MobDB
  local dbq = iid and MD and MD.itemQuests and MD.itemQuests(iid)
  if dbq and dbq[1] and MD.questTitle then
    local keep = {}
    for _, qq in ipairs(dbq) do if not writ(MD.questTitle(qq)) then keep[#keep + 1] = qq end end
    if not keep[1] then return nil end   -- jen na Craftsman's Writ questy
    dbq = keep
  end
  if dbq and dbq[1] then
    if MD.questItemDone(iid) then
      local names = {}
      for _, qq in ipairs(dbq) do names[#names + 1] = MD.questTitle(qq) or ('#' .. qq) end
      return { title = table.concat(names, ', '), done = true }
    end
    local q = G.questNeed(link)
    if q and not (type(q.title) == 'string' and q.title:find('%(asi%)')) then return q end
    local QLx = C_QuestLog
    for _, qq in ipairs(dbq) do
      if QLx and QLx.GetLogIndexForQuestID and (safeNum(pc(QLx.GetLogIndexForQuestID, qq)) or 0) > 0 then
        return { title = MD.questTitle(qq) or ('#' .. qq) }
      end
    end
    -- quest jeste nemas (ani hotovy): item se bude hodit
    for _, qq in ipairs(dbq) do
      if not (QLx and QLx.IsQuestFlaggedCompleted and safeBool(pc(QLx.IsQuestFlaggedCompleted, qq)) == true) then
        return { title = (MD.questTitle(qq) or ('#' .. qq)) .. ' |cff9aa6b8(quest jeste nemas)|r' }
      end
    end
  end
  local q = G.questNeed(link)
  if q then return q end
  local f = C_Container and C_Container.GetContainerItemQuestInfo
  local qi = f and pc(f, bag, slot)
  if type(qi) == 'table' and (safeBool(qi.isQuestItem) or safeNum(qi.questID)) then
    local id = safeNum(qi.questID)
    -- hra ho ma za questovy, ale vsechny questy, ktere ho potrebuji, mas hotove (ForeverDB) -> uz neni potreba
    local iid = type(link) == 'string' and tonumber(link:match('item:(%d+)'))
    if not id and iid and ns.MobDB and ns.MobDB.questItemDone and ns.MobDB.questItemDone(iid) then
      local names = {}
      for _, q in ipairs(ns.MobDB.itemQuests(iid) or {}) do names[#names + 1] = ns.MobDB.questTitle(q) or ('#' .. q) end
      return { title = table.concat(names, ', '), done = true }
    end
    local title = id and C_QuestLog and C_QuestLog.GetTitleForQuestID and safe(pc(C_QuestLog.GetTitleForQuestID, id))
    local starts = safeBool(qi.isActive) == false and id
    if starts then return { title = (title or 'novy quest') .. ' |cff9aa6b8(zacina quest)|r' } end
    return { title = title or G.questByText(link:match('%[(.-)%]') or ''), unknown = not title }
  end
end

-- batohy (0-4, 5 = reagent bag) + banka, kdyz je otevrena (-1 hlavni banka, -3 reagent banka, 6-16 bankovni
-- tasky / zalozky; neexistujici id vrati 0 slotu)
local BANK_IDS = { -1, -3, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16 }
local BANKSET = {}
for _, b in ipairs(BANK_IDS) do BANKSET[b] = true end
function G.isBankBag(bag) return BANKSET[bag] == true end
function G.bagIds()
  local t = { 0, 1, 2, 3, 4, 5 }
  if G.bank then for _, b in ipairs(BANK_IDS) do t[#t + 1] = b end end
  return t
end
local upCache, upAt = nil, -99
function G.upgrades(force)
  if not force and upCache and GetTime() - upAt < 3 then return upCache end
  local list = {}
  local getNum = (C_Container and C_Container.GetContainerNumSlots) or GetContainerNumSlots
  local getInfo = C_Container and C_Container.GetContainerItemInfo
  G.lastAll = {}
  G.sellMap = {}
  G.sellByLink = {}
  G.giftMap = {}
  G.peerMap, G.altMap = {}, {}   -- sipky v batohu: hodi se partakovi / tve dalsi postave
  G.questMap = {}
  G.questByLink = {}
  G.junkMap = {}
  if not (getNum and getInfo) then return list end
  local lvl = safeNum(UnitLevel('player')) or 60
  local specLabel = (G.SPECS[G.spec()] or {}).label or 'tvuj spec'
  local bankUps = {}
  for _, bag in ipairs(G.bagIds()) do
    local inBank = G.isBankBag(bag)
    for slot = 1, safeNum(pc(getNum, bag)) or 0 do
      local info = pc(getInfo, bag, slot)
      local link = type(info) == 'table' and safe(info.hyperlink)
      local key = bag .. ':' .. slot
      local value = type(link) == 'string' and not safeBool(info.hasNoValue)
      local sell, gift
      -- seda vec (junk) = na prodej
      if value and safeNum(info.quality) == 0 then sell = 'seda vec (junk)' end
      -- materialy a recepty pro profese, ktere nemas
      if value and not sell then sell = G.tradeWhy(link, bag, slot) end
      local toolP = type(link) == 'string' and G.toolProf(link, select(2, G.itemInfo(link)))
      local toolMine = toolP and ((G.myProfs() or {})[toolP] or G.profPeers({ toolP })[1])
      if toolMine then sell = nil end
      if type(link) == 'string' and not toolMine and equipLocOf(link) and SLOTS[equipLocOf(link)] then
        local st, blocked, req, fl = G.parse(tipData('bag', bag, slot, link))
        fl = fl or {}
        local why
        if not st then why = 'nejde precist'
        elseif blocked then why = 'neumis nosit'
        elseif req and req > lvl then why = 'od lvl ' .. req end
        local pct, oldLink, eqSlot, new, old, partner
        if not why then
          pct, oldLink, eqSlot, new, old, partner = G.compare(link, st)
          if not pct then why = 'uz mas na sobe' end
        end
        G.lastAll[#G.lastAll + 1] = { link = link, pct = pct, why = why, est = fl.est, unk = fl.unk }
        -- na prodej: neumis nosit, nebo neni vylepseni (budouci "od lvl X" a neznamy proc nechame)
        if value and not sell then
          local oldName = oldLink and oldLink:match('%[(.-)%]') or '?'
          if st and blocked then
            sell = fl.classes and ('jen pro: ' .. fl.classes) or 'tvoje trida to nosit neumi'
          elseif not why and pct <= 0.02 and not fl.unk then
            if old and old > 0 and new < old * 0.15 then sell = ('pro %s skoro bez uzitku (spatne staty)'):format(specLabel)
            elseif pct < -0.02 then sell = ('horsi nez %s (%d %%)'):format(oldName, math.floor(pct * 100 + 0.5))
            else sell = 'stejne jako ' .. oldName end
          end
        end
        -- hodi se pro jiny spec tve tridy (offspec) -> neprodavat
        if sell and st and not blocked and not why and G.offspecs and #G.offspecs(link, st) > 0 then sell = nil end
        local altU = st and not fl.bound and G.altUps and G.altUps(link, st, req, fl)[1]
        if altU then sell = nil G.altMap[key] = true end
        -- partak v parte by to vyuzil (a jde to predat) -> neprodavat, tooltip rekne komu
        local pu = st and not fl.bound and G.peerUps and G.peerUps(link, st, req, fl)[1]
        if pu then G.peerMap[key] = true end
        if pu and not (not why and pct and pct > 0.03) then sell, gift = nil, pu.name end
        if not why then
          if pct > 0.03 and new > 1 then
            local u = { link = link, id = safeNum(info.itemID), pct = pct, old = oldLink, slot = eqSlot, bag = bag, bslot = slot,
              partner = partner, boe = fl.boe and not fl.bound, unk = fl.unk }
            -- z banky nejde nasadit klikem: jen sipka, ne tip v panelu
            if inBank then bankUps[#bankUps + 1] = u else list[#list + 1] = u end
          end
        end
      end
      -- material / recept pro profesi partaka
      if type(link) == 'string' and not gift and G.matPeers then
        local mp = G.matPeers(link, function() return tipData('bag', bag, slot, link) end)[1]
        if mp then gift = mp.name end
      end
      if gift then G.giftMap[key] = gift sell = nil end
      -- potrebujes na quest: neprodavat, vykricnik
      local qn = type(link) == 'string' and bagQuest(bag, slot, link)
      if qn then
        G.questMap[key] = qn G.questByLink[link] = qn
        -- hotovy quest: item uz neni potreba -> klidne prodat (sedy vykricnik)
        if not qn.done then sell = nil G.giftMap[key] = nil
        elseif value and not sell then
          -- surovina pro profese / spotrebni vec (byliny, ruda, latky...): quest hotovy, ale porad k uzitku -> neprodavat
          local inst = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
          local cls = inst and safeNum(select(6, pc(inst, link)))
          if cls ~= 7 and cls ~= 0 and cls ~= 5 then sell = 'quest uz mas hotovy' end
        end
        -- hotovy quest a nejde prodat: zahodit
        if qn.done and not value then G.junkMap = G.junkMap or {} G.junkMap[key] = { link = link, why = 'quest hotovy, neda se prodat' } end
      end
      if sell then G.sellMap[key] = sell G.sellByLink[link] = sell end
    end
  end
  table.sort(list, function(a, b) return a.pct > b.pct end)
  upCache, upAt = list, GetTime()
  G.upMap = {}
  for _, u in ipairs(list) do G.upMap[u.bag .. ':' .. u.bslot] = u end
  for _, u in ipairs(bankUps) do G.upMap[u.bag .. ':' .. u.bslot] = u end
  return list
end

-- duvod prodeje pro tooltip (podle tlacitka v batohu, jinak podle odkazu)
function G.sellWhy(tt, link)
  if not G.sellMap then pcall(G.upgrades) end
  if G.questNeed(link) or (G.questByLink and G.questByLink[link]) then return nil end
  local ok, owner = pcall(tt.GetOwner, tt)
  if ok and owner and owner.GetID then
    -- jen tlacitka batohu (ne sloty postavy: tam GetID = cislo slotu)
    local okB, bag = pcall(function()
      if owner.GetBagID then return owner:GetBagID() end
      local par = owner:GetParent()
      local pn = par and par:GetName()
      if pn and pn:find('^ContainerFrame') then return par:GetID() end
    end)
    local slot = owner:GetID()
    local w = okB and bag and slot and G.sellMap and G.sellMap[bag .. ':' .. slot]
    if w then return w end
  end
  return G.sellByLink and G.sellByLink[link]
end

------------------------------------------------------------------------------------------
-- Profese: materialy / recepty, ktere nevyuzijes
------------------------------------------------------------------------------------------
local function inParty(name)
  if not UnitInParty then return true end
  local ok, r = pcall(UnitInParty, name)
  if not ok then return true end
  r = safeBool(r)
  if r ~= false then return true end
  -- raid: UnitInParty je jen pro podskupinu
  if UnitInRaid and pc(UnitInRaid, name) ~= nil then return true end
  return false
end
local PROFMAT = {
  Cloth = { 'Tailoring', 'First Aid' }, Leather = { 'Leatherworking', 'Skinning' },
  -- ruda: Mining ji tavi na pruty (Smelting) -> pro hornika to neni zbytecny material
  ['Metal & Stone'] = { 'Mining', 'Blacksmithing', 'Engineering', 'Jewelcrafting' }, Herb = { 'Alchemy', 'Herbalism', 'Inscription' },
  Cooking = { 'Cooking' }, Meat = { 'Cooking' }, Enchanting = { 'Enchanting' }, Parts = { 'Engineering' },
  Devices = { 'Engineering' }, Explosives = { 'Engineering' }, Jewelcrafting = { 'Jewelcrafting' },
}
local profCache, profAt = nil, -99
local function myProfs()
  if profCache and GetTime() - profAt < 30 then return profCache end
  local t, any = {}, false
  if GetProfessions and GetProfessionInfo then
    any = true
    local list = { pc(GetProfessions) }
    for i = 1, 6 do
      local idx = safeNum(list[i])
      local n, _, rank
      if idx then n, _, rank = pc(GetProfessionInfo, idx) end
      n = safe(n)
      if type(n) == 'string' then t[n] = safeNum(rank) or true end
    end
  end
  if GetNumSkillLines and GetSkillLineInfo then
    any = true
    for i = 1, safeNum(pc(GetNumSkillLines)) or 0 do
      local n, hdr, _, rank = pc(GetSkillLineInfo, i)
      n = safe(n)
      if type(n) == 'string' and not safeBool(hdr) then t[n] = safeNum(rank) or true end
    end
  end
  profCache, profAt = any and t or nil, GetTime()
  return profCache
end
-- nastroje profesi: neprodavat a nebrat jako gear, kdyz profesi mas ty (nebo partak)
local TOOLS = { { 'Fishing', 'Fishing' }, { 'Mining Pick', 'Mining' }, { 'Skinning Knife', 'Skinning' },
  { 'Blacksmith Hammer', 'Blacksmithing' }, { 'Arclight Spanner', 'Engineering' }, { 'Gyromatic', 'Engineering' } }
function G.toolProf(link, sub)
  local n = type(link) == 'string' and link:match('%[(.-)%]') or ''
  if sub == 'Fishing Poles' or sub == 'Fishing Pole' then return 'Fishing' end
  for _, t in ipairs(TOOLS) do if n:find(t[1], 1, true) then return t[2] end end
end
local function itemInfo(link)
  local f = C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant
  if not f then return nil end
  local _, typ, sub, loc, _, cls = pc(f, link)
  return safe(typ), safe(sub), safe(loc), safeNum(cls)
end
G.itemInfo, G.myProfs = itemInfo, myProfs
-- kdo z party (s addonem) ma nekterou z profesi -> { {name, prof}, ... }
G.peerProfs = {}
-- profese partaku si pamatujeme (i po /reload) 14 dni od posledni zpravy - i kdyz zrovna nejsou v parte,
-- at addon neradi prodat bylinky, ktere pravidelne davas partakovi (driv to zapomnel po 15 min)
-- ilvl: level materialu -> potrebny skill zhruba ilvl*5 - 40 (Peacebloom ~0, Kingsblood ~85, Sungrass ~190);
-- bez skillu ve zprave (stary addon) aspon podle levelu partaka. Nizky skill = material mu zatim k nicemu.
local function skillOk(rank, plvl, ilvl)
  if not ilvl or ilvl <= 1 then return true end
  if type(rank) == 'number' then return rank >= ilvl * 5 - 40 end
  if plvl then return plvl >= ilvl - 5 end
  return true
end
G.skillOk = skillOk
function G.itemLevel(link)
  local il = GetItemInfo and select(4, pc(GetItemInfo, link))
  return safeNum(il)
end
function G.profPeers(list, ilvl)
  local out, now = {}, time()
  local saved = ns.db and ns.db.peerProfs or {}
  for name, pp in pairs(saved) do
    if now - (pp.t or 0) < 14 * 86400 then
      for _, p in ipairs(list) do
        if pp.set[p] and skillOk(pp.set[p], pp.lvl, ilvl) then out[#out + 1] = { name = name, prof = p } break end
      end
    end
  end
  return out
end
-- tooltip: material / recept, ktery vyuzije partak
function G.matPeers(link, data)
  local typ, sub, _, cls = itemInfo(link)
  if type(data) == 'function' and (cls == 9 or typ == 'Recipe') then data = data() end
  if cls == 7 or typ == 'Trade Goods' or typ == 'Tradeskill' then
    local need = sub and PROFMAT[sub]
    return need and G.profPeers(need, G.itemLevel(link)) or {}
  end
  if (cls == 9 or typ == 'Recipe') and type(data) == 'table' and type(data.lines) == 'table' then
    for _, l in ipairs(data.lines) do
      local t = safe(l.leftText)
      local p = type(t) == 'string' and t:match('^Requires ([%a ]+) %(%d+%)')
      if p then return G.profPeers({ p }) end
    end
  end
  return {}
end
function G.tradeWhy(link, bag, slot)
  local typ, sub, _, cls = itemInfo(link)
  local pr = myProfs()
  if not pr then return nil end
  if cls == 7 or typ == 'Trade Goods' or typ == 'Tradeskill' then
    local need = sub and PROFMAT[sub]
    if not need then return nil end
    for _, p in ipairs(need) do if pr[p] then return nil end end
    if G.profPeers(need, G.itemLevel(link))[1] then return nil end
    return ('material pro %s - tu profesi nemas (na AH vic)'):format(table.concat(need, ' / '))
  end
  if cls == 9 or typ == 'Recipe' then
    local d = tipData('bag', bag, slot, link)
    if type(d) ~= 'table' or type(d.lines) ~= 'table' then return nil end
    for _, l in ipairs(d.lines) do
      local t = safe(l.leftText)
      if type(t) == 'string' and isRed(l.leftColor) then
        if t == 'Already known' then return 'recept uz umis' end
        local p = t:match('^Requires ([%a ]+) %(%d+%)')
        if p and not pr[p] and G.profPeers({ p })[1] then return nil end
        if p and not pr[p] then return 'recept pro ' .. p .. ' - tu profesi nemas (na AH vic)' end
        if t:find('^Classes:') then return 'recept pro jinou tridu' end
      end
    end
  end
  return nil
end

------------------------------------------------------------------------------------------
-- Parta: addony si posilaji, co kdo ma na sobe (skore slotu) -> "Cherri +12 %" v tooltipu
-- zprava: G^TRIDA^spec^lvl^obourucka(0/1)^slot:skore,slot:skore,...
------------------------------------------------------------------------------------------
G.peers = {}
local ARMOR = { Cloth = 1, Leather = 2, Mail = 3, Plate = 4 }
local MAXARMOR = { MAGE = 1, PRIEST = 1, WARLOCK = 1, DRUID = 2, ROGUE = 2, MONK = 2, DEMONHUNTER = 2,
  HUNTER = { 2, 3 }, SHAMAN = { 2, 3 }, WARRIOR = { 3, 4 }, PALADIN = { 3, 4 }, DEATHKNIGHT = 4, EVOKER = 3 }
local WEAP = {}
for cls, s in pairs({
  MAGE = 'Staves,One-Handed Swords,Daggers,Wands',
  WARLOCK = 'Staves,One-Handed Swords,Daggers,Wands',
  PRIEST = 'Staves,One-Handed Maces,Daggers,Wands',
  DRUID = 'Staves,One-Handed Maces,Two-Handed Maces,Daggers,Fist Weapons,Polearms,Idols',
  PALADIN = 'One-Handed Axes,Two-Handed Axes,One-Handed Maces,Two-Handed Maces,One-Handed Swords,Two-Handed Swords,Polearms,Shields,Librams',
  WARRIOR = 'One-Handed Axes,Two-Handed Axes,One-Handed Maces,Two-Handed Maces,One-Handed Swords,Two-Handed Swords,Polearms,Staves,Daggers,Fist Weapons,Shields,Bows,Guns,Crossbows,Thrown',
  HUNTER = 'One-Handed Axes,Two-Handed Axes,One-Handed Swords,Two-Handed Swords,Polearms,Staves,Daggers,Fist Weapons,Bows,Guns,Crossbows,Thrown',
  ROGUE = 'One-Handed Maces,One-Handed Swords,Daggers,Fist Weapons,Bows,Guns,Crossbows,Thrown',
  SHAMAN = 'One-Handed Axes,Two-Handed Axes,One-Handed Maces,Two-Handed Maces,Staves,Daggers,Fist Weapons,Shields,Totems',
}) do
  WEAP[cls] = {}
  for w in s:gmatch('[^,]+') do WEAP[cls][w] = true end
end
local function canUse(cls, lvl, link, loc, fl)
  if fl.classes then
    local ok = false
    for c in fl.classes:gmatch('[^,]+') do
      local k = c:gsub('%s', '')
      if k:upper() == cls then ok = true end
    end
    if not ok then return false end
  end
  local typ, sub = itemInfo(link)
  if typ == 'Armor' then
    if loc == 'INVTYPE_CLOAK' or sub == 'Miscellaneous' or not sub then return true end
    local a = ARMOR[sub]
    if a then
      local m = MAXARMOR[cls]
      if type(m) == 'table' then m = (lvl >= 40) and m[2] or m[1] end
      return m == nil or a <= m
    end
    return WEAP[cls] == nil or WEAP[cls][sub] == true      -- stity, libramy, idoly, totemy
  elseif typ == 'Weapon' then
    return WEAP[cls] == nil or WEAP[cls][sub] == true
  end
  return true
end
-- komu z party je item vylepsenim -> { {name, pct, req, empty}, ... } (nejvetsi prvni)
-- stav party pro porovnani: { {name, cls, lvl, data = true/false} }
function G.partyStatus()
  local out = {}
  local now = GetTime()
  for i = 1, 4 do
    local u = 'party' .. i
    if UnitExists and safeBool(pc(UnitExists, u)) then
      local nm = safe(pc(UnitName, u))
      if type(nm) == 'string' then
        local p = G.peers[nm]
        local fresh = p and now - p.at < 900 or false
        out[#out + 1] = { name = nm, cls = select(2, pc(UnitClass, u)), data = fresh, age = p and (now - p.at) or nil }
        if not fresh and ns.Duo and ns.Duo.rawSend and now - (G.askAt or -99) > 30 then
          G.askAt = now
          pcall(ns.Duo.rawSend, 'G^?')
        end
      end
    end
  end
  return out
end
-- jednotky skupiny (party nebo raid, bez me)
function G.groupUnits()
  local out = {}
  if IsInRaid and safeBool(pc(IsInRaid)) == true then
    local n = safeNum(pc(GetNumGroupMembers)) or 0
    for i = 1, n do
      local u = 'raid' .. i
      if safeBool(pc(UnitIsUnit, u, 'player')) ~= true and safeBool(pc(UnitExists, u)) == true then out[#out + 1] = u end
    end
  else
    for i = 1, 4 do local u = 'party' .. i if safeBool(pc(UnitExists, u)) == true then out[#out + 1] = u end end
  end
  return out
end
-- Partaci bez addonu: mimo boj si je po jednom prozkoumam (inspect) a skore slotu odhadnu z jejich vybavy
-- s vychozimi vahami classy. Data z addonu maji vzdy prednost.
local PEER_DEF = { MAGE = 'frost', WARLOCK = 'destro', PALADIN = 'ret', DRUID = 'balance', SHAMAN = 'shhybrid', HUNTER = 'hunter' }
local PEER_W = {
  WARRIOR = { str = 1, agi = 0.6, ap = 0.5, crit = 14, hit = 14, sta = 0.4, armor = 0.01, dps = 5, rdps = 1 },
  ROGUE = { agi = 1, str = 0.5, ap = 0.5, crit = 14, hit = 14, sta = 0.3, dps = 5, rdps = 1 },
  PRIEST = { heal = 1, sp = 0.1, int = 0.6, spi = 0.5, mp5 = 1.8, sta = 0.2 },
}
local insp = { at = -99, cur = nil, tried = {} }
local function inspectRead()
  local c = insp.cur
  insp.cur = nil
  if not c then return end
  if safe(pc(UnitGUID, c.unit)) ~= c.guid then return end
  local w = PEER_W[c.cls] or G.weightsFor(PEER_DEF[c.cls] or 'generic', c.lvl)
  local sc, n, two = {}, 0, false
  for s = 1, 18 do
    local link = safe(pc(GetInventoryItemLink, c.unit, s))
    if type(link) == 'string' then
      local st = G.parse(pc(C_TooltipInfo.GetHyperlink, link))
      if st then sc[s] = G.score(st, w) n = n + 1 end
      if s == 16 and equipLocOf(link) == 'INVTYPE_2HWEAPON' then two = true end
    end
  end
  if not (InspectFrame and InspectFrame:IsShown()) and ClearInspectPlayer then pcall(ClearInspectPlayer) end
  if n == 0 then return end
  local p = G.peers[c.name]
  if p and not p.insp then return end            -- mezitim prisla data z addonu
  G.peers[c.name] = { cls = c.cls, spec = PEER_DEF[c.cls] or 'odhad', lvl = c.lvl, two = two, sc = sc, at = GetTime(), insp = true, w = w }
  upCache = nil
end
local function inspectNext()
  if InCombatLockdown() or insp.cur or not (IsInGroup and IsInGroup()) then return end
  if InspectFrame and InspectFrame:IsShown() then return end
  if ns.GearPlan and ns.GearPlan.busy and ns.GearPlan.busy() then return end
  if not (ns.db and ns.db.peerInspect == true) then return end
  local now = GetTime()
  for _, u in ipairs(G.groupUnits()) do
    local nm = safe(pc(UnitName, u))
    local p = nm and G.peers[nm]
    local need = type(nm) == 'string' and (not p or (p.insp and now - p.at > 600) or (not p.insp and now - p.at > 4 * 3600))
    if need and now - (insp.tried[nm] or -99) > 60 and safeBool(pc(UnitIsConnected, u)) ~= false
      and (not CanInspect or safeBool(pc(CanInspect, u)) ~= false)
      and (not CheckInteractDistance or safeBool(pc(CheckInteractDistance, u, 1)) == true) then
      local _, cls = pc(UnitClass, u)
      insp.tried[nm] = now
      insp.cur = { unit = u, name = nm, guid = safe(pc(UnitGUID, u)), cls = safe(cls) or '?', lvl = safeNum(pc(UnitLevel, u)) or 60, at = now }
      pc(NotifyInspect, u)
      -- odpoved neprisla: uvolnit
      C_Timer.After(4, function() if insp.cur and insp.cur.at == now then insp.cur = nil end end)
      return
    end
  end
end
do
  local f = CreateFrame('Frame')
  pcall(f.RegisterEvent, f, 'INSPECT_READY')
  f:SetScript('OnEvent', function(_, _, guid)
    if insp.cur and (not guid or safe(guid) == insp.cur.guid) then C_Timer.After(0.3, inspectRead) end
  end)
  if C_Timer and C_Timer.NewTicker then C_Timer.NewTicker(3, function() pcall(inspectNext) end) end
end
function G.peerUps(link, st, req, fl)
  local out = {}
  local loc = equipLocOf(link)
  local slots = loc and SLOTS[loc]
  if not slots then return out end
  if loc == 'INVTYPE_WEAPON' then slots = { 16 } end
  local now = GetTime()
  for name, p in pairs(G.peers) do
    -- posledni znama data partaka (i z doby pred bojem / bossem - v boji zpravy mezi addony nechodi)
    -- offhand zbran jen pro tridy s dual wieldem
    if now - p.at < 4 * 3600 and inParty(name) and canUse(p.cls, p.lvl, link, loc, fl or {})
      and (loc ~= 'INVTYPE_WEAPONOFFHAND' or G.classCanDual(p.cls, p.lvl)) then
      local new = G.score(st, p.w or G.weightsFor(p.spec, p.lvl))
      local old
      if loc == 'INVTYPE_2HWEAPON' then old = (p.sc[16] or 0) + (p.sc[17] or 0)
      elseif (slots[1] == 16 or slots[1] == 17) and p.two then old = nil       -- vs obourucka: nesrovnavat
      else
        for _, s in ipairs(slots) do
          local v = p.sc[s] or 0
          if old == nil or v < old then old = v end
        end
      end
      if old and new > 0.5 then
        local pct = old > 0 and (new - old) / old or 1
        if pct > 0.02 then
          out[#out + 1] = { name = name, pct = pct, empty = old <= 0, req = (req and req > p.lvl) and req or nil, est = p.insp }
        end
      end
    end
  end
  table.sort(out, function(a, b) return a.pct > b.pct end)
  return out
end
function G.recv(name, msg)
  local f = {}
  for v in (msg .. '^'):gmatch('([^%^]*)%^') do f[#f + 1] = v end
  -- partak nema nase data: poslat znovu
  if f[2] == '?' then G.shareSoon(1) return end
  if f[2] == 'P' then
    local set = {}
    for pr in (f[3] or ''):gmatch('[^,]+') do
      local n, r = pr:match('^(.-):(%d+)$')
      if n then set[n] = tonumber(r) else set[pr] = true end
    end
    G.peerProfs[name] = { set = set, at = GetTime() }
    if ns.db then
      ns.db.peerProfs = ns.db.peerProfs or {}
      ns.db.peerProfs[name] = { set = set, t = time(), lvl = G.peers[name] and G.peers[name].lvl }
    end
    upCache = nil
    return
  end
  local old = G.peers[name]
  local p = { cls = f[2], spec = f[3], lvl = tonumber(f[4]) or 60, two = f[5] == '1', sc = {}, at = GetTime() }
  for s, v in (f[6] or ''):gmatch('(%d+):([%d%.]+)') do p.sc[tonumber(s)] = tonumber(v) end
  G.peers[name] = p
  if ns.db and ns.db.peerProfs and ns.db.peerProfs[name] then ns.db.peerProfs[name].lvl = p.lvl end
  upCache = nil
  -- novy partak: poslat mu i nase
  if not old or GetTime() - old.at > 120 then G.shareSoon(1) end
end
local function fmt1(x)
  local s = ('%.1f'):format(x or 0)
  s = s:gsub('%.0$', '')
  return s
end
function G.share()
  if not (IsInGroup and IsInGroup()) or not (ns.Duo and ns.Duo.rawSend) then return end
  local s = G.spec()
  if s == 'custom' or not G.SPECS[s] then s = CLASS_DEFAULT[ns.class] or 'generic' end
  local lvl = safeNum(UnitLevel('player')) or 60
  local w = G.weightsFor(s, lvl)
  G.invalidate()
  local eq = equipped()
  local parts = {}
  for slot = 1, 18 do
    local e = eq[slot]
    if e then parts[#parts + 1] = slot .. ':' .. fmt1(G.score(e.st, w)) end
  end
  local mh = eq[16]
  -- na konci ^~Jmeno: kdyz hra v instanci skryje odesilatele, prijemce i tak vi, od koho to je
  local me = safe(pc(UnitName, 'player')) or '?'
  local msg = ('G^%s^%s^%d^%s^%s'):format(ns.class or '?', s, lvl, (mh and mh.loc == 'INVTYPE_2HWEAPON') and '1' or '0',
    table.concat(parts, ','))
  msg = msg:sub(1, 250 - #me - 2) .. '^~' .. me
  local okS, sent = pcall(ns.Duo.rawSend, msg)
  G.shareOk = okS and sent and GetTime() or G.shareOk
  -- neodeslano (napr. omezeni rychlosti zprav): zkusit znovu za chvili
  if not (okS and sent) and C_Timer then
    G.shareRetry = (G.shareRetry or 0) + 1
    if G.shareRetry <= 6 then C_Timer.After(3 * G.shareRetry, function() pcall(G.share) end) end
    return
  end
  G.shareRetry = 0
  -- profese (pro materialy / recepty)
  local pr = myProfs()
  if pr then
    local names = {}
    for n, r in pairs(pr) do
      if n:find('^%a[%a ]*$') then names[#names + 1] = type(r) == 'number' and (n .. ':' .. r) or n end
    end
    pcall(ns.Duo.rawSend, ('G^P^' .. table.concat(names, ',')):sub(1, 250))
  end
end
local shareAt, sharePend = -99, false
function G.shareSoon(delay)
  if sharePend or not C_Timer then return end
  sharePend = true
  C_Timer.After(math.max(delay or 2, shareAt + 5 - GetTime()), function()
    sharePend = false
    shareAt = GetTime()
    pcall(G.share)
  end)
end
local sf = CreateFrame('Frame')
for _, e in ipairs({ 'PLAYER_EQUIPMENT_CHANGED', 'GROUP_ROSTER_UPDATE', 'PLAYER_LEVEL_UP', 'PLAYER_ENTERING_WORLD' }) do
  pcall(sf.RegisterEvent, sf, e)
end
sf:SetScript('OnEvent', function() G.shareSoon(3) end)
-- po boji: poslat znovu, kdyz uz dlouho nic neodeslo (behem boje / bosse zpravy nechodi)
do
  local rf = CreateFrame('Frame')
  pcall(rf.RegisterEvent, rf, 'PLAYER_REGEN_ENABLED')
  rf:SetScript('OnEvent', function()
    if IsInGroup and IsInGroup() and GetTime() - (G.shareOk or -999) > 120 then G.shareSoon(2) end
  end)
end
-- v parte jednou za 5 min znovu (at partak nezapomene)
if C_Timer and C_Timer.NewTicker then C_Timer.NewTicker(300, function() if IsInGroup and IsInGroup() then G.shareSoon(1) end end) end

function G.report()
  local s = G.spec()
  ns.say(('Gear: vahy %s   (/cm gear frost, arcane, fire, destro, ret, prot, holy, resto, balance, feral, auto)'):format(
    s == 'custom' and 'vlastni' or G.SPECS[s].label))
  local l = G.upgrades(true)
  local all = G.lastAll or {}
  if #all == 0 then ns.say('V batohu nemas zadny gear (zbran / brneni).') return end
  for _, e in ipairs(all) do
    if e.why then ns.say(('  |cff888888- %s: %s|r'):format(e.link, e.why))
    else
      ns.say(('  %s %s  %s%+d %%|r'):format(e.pct > 0.03 and UP or (e.pct < -0.03 and DOWN or '='), e.link,
        e.pct > 0.03 and '|cff40ff60' or (e.pct < -0.03 and '|cffff6060' or '|cff9aa6b8'), math.floor(e.pct * 100 + 0.5)))
    end
  end
  if #l == 0 then ns.say('Nic z batohu neni lepsi nez to, co mas na sobe.') end
end
-- /cm vahy str=1 sta=0.5 crit=14 ...  (napr. z MythicSim stat weights)
function G.setWeights(arg)
  local w, n = {}, 0
  for k, v in (arg or ''):gmatch('(%a+)%s*=%s*([%d%.]+)') do w[k:lower()] = tonumber(v) n = n + 1 end
  if n == 0 then
    ns.say('Pouziti: /cm vahy str=1 agi=0.6 sta=0.4 int=0.3 spi=0.1 sp=1 ap=0.5 crit=14 hit=14 spcrit=9 sphit=11 mp5=1 dps=7 rdps=6 armor=0.01')
    return
  end
  ns.db.gearWeights, ns.db.gearSpec = w, 'custom'
  G.invalidate() upCache = nil
  ns.say(('Vlastni vahy ulozeny (%d statu). Zpet: /cm gear auto'):format(n))
end
-- nastavit vahy bez vypisu (okno nastaveni); vraci true, kdyz se zmenily
function G.applySpec(arg)
  ns.db.gearSpecFor = G.treeSpec and G.treeSpec() or nil
  if arg == 'auto' or arg == '' or arg == nil then ns.db.gearSpec = nil
  elseif arg == 'custom' and ns.db.gearWeights then ns.db.gearSpec = 'custom'
  elseif G.SPECS[arg] then ns.db.gearSpec = arg
  else return false end
  G.invalidate() upCache = nil
  if C_Timer and G.refreshBags then C_Timer.After(0.1, function() pcall(G.refreshBags) end) end
  return true
end
function G.setSpec(arg)
  if not G.applySpec(arg) then G.report() return end
  G.report()
end

-- zmena gearu / batohu -> prepocitat
local f = CreateFrame('Frame')
for _, e in ipairs({ 'PLAYER_EQUIPMENT_CHANGED', 'BAG_UPDATE_DELAYED', 'PLAYER_LEVEL_UP', 'MERCHANT_SHOW', 'MERCHANT_CLOSED',
  'BANKFRAME_OPENED', 'BANKFRAME_CLOSED', 'PLAYERBANKSLOTS_CHANGED', 'PLAYERREAGENTBANKSLOTS_CHANGED',
  'QUEST_ACCEPTED', 'QUEST_REMOVED', 'QUEST_TURNED_IN' }) do
  pcall(f.RegisterEvent, f, e)
end
for _, e in ipairs({ 'NEW_RECIPE_LEARNED', 'SKILL_LINES_CHANGED', 'TRADE_SKILL_LIST_UPDATE', 'ITEM_LOCK_CHANGED' }) do pcall(f.RegisterEvent, f, e) end
local lockAt = 0
f:SetScript('OnEvent', function(_, ev)
  -- item zvednut / polozen: znacky hned za nim (a znovu, az batoh jineho addonu prekresli sva tlacitka)
  if ev == 'ITEM_LOCK_CHANGED' then
    local now = GetTime()
    if now - lockAt < 0.05 then return end
    lockAt = now
    upCache = nil
    if C_Timer then
      C_Timer.After(0.05, function() pcall(G.refreshBags) end)
      C_Timer.After(0.6, function() pcall(G.refreshBags) end)
    end
    return
  end
  if ev == 'PLAYER_LEVEL_UP' or ev == 'PLAYER_EQUIPMENT_CHANGED' or ev == 'NEW_RECIPE_LEARNED' or ev == 'SKILL_LINES_CHANGED'
    or ev == 'TRADE_SKILL_LIST_UPDATE' then G.clearTipCache() end
  if ev == 'NEW_RECIPE_LEARNED' or ev == 'SKILL_LINES_CHANGED' or ev == 'TRADE_SKILL_LIST_UPDATE' then return end
  if ev == 'MERCHANT_SHOW' then G.merchant = true elseif ev == 'MERCHANT_CLOSED' then G.merchant = false end
  if ev == 'BANKFRAME_OPENED' then G.bank = true elseif ev == 'BANKFRAME_CLOSED' then G.bank = false end
  if ev == 'BANKFRAME_OPENED' and C_Timer then C_Timer.After(0.6, function() pcall(G.refreshBags) end) end
  G.invalidate() upCache = nil bbCache = nil qiCache = nil
  if C_Timer and G.refreshBags then
    C_Timer.After(0.2, function() pcall(G.refreshBags) end)
    C_Timer.After(0.8, function() pcall(G.refreshBags) end)   -- batoh jineho addonu (GW2 UI) prekresluje pozdeji
  end
end)

------------------------------------------------------------------------------------------
-- Zelena sipka v rohu itemu v batohu (jako Pawn): vylepseni pro tebe
------------------------------------------------------------------------------------------
local ARROW = 'Interface\\AddOns\\ClaudeMaster\\Textures\\UpgradeArrow'   -- sipky z addonu Pawn (CC BY-NC-ND, viz Textures)
local COIN_T = 'Interface\\MoneyFrame\\UI-GoldIcon'
local QUEST_T = 'Interface\\GossipFrame\\AvailableQuestIcon'
local GIFT_T = 'Interface\\FriendsFrame\\UI-Toast-FriendOnlineIcon'
-- sipky: zelena = pro tebe, modra = pro partaka v parte, tyrkysove zelena = pro tvou dalsi postavu;
-- vic najednou = sipky lehce pres sebe vedle sebe (tvoje vpravo)
local ARROW_COL = { me = nil, peer = { 0.35, 0.65, 1 }, alt = { 0.3, 1, 0.75 } }
local function mark(btn, kinds)
  if not btn then return end
  local list = {}
  if type(kinds) == 'table' then
    for _, k in ipairs({ 'me', 'peer', 'alt' }) do if kinds[k] then list[#list + 1] = k end end
  elseif kinds then list[1] = 'me' end
  btn.cmUps = btn.cmUps or {}
  for i = 1, 3 do
    local k = list[i]
    local t = btn.cmUps[i]
    if k and not t then
      t = btn:CreateTexture(nil, 'OVERLAY', nil, 8 - i)
      t:SetTexture(ARROW) t:SetSize(16, 16)
      t:SetPoint('BOTTOMRIGHT', btn, 'BOTTOMRIGHT', 1 - (i - 1) * 7, -1)
      btn.cmUps[i] = t
    end
    if t then
      if k then
        local c = ARROW_COL[k]
        if t.SetDesaturated then t:SetDesaturated(c and true or false) end
        if c then t:SetVertexColor(c[1], c[2], c[3]) else t:SetVertexColor(1, 1, 1) end
        t:Show()
      else t:Hide() end
    end
  end
  btn.cmUp = btn.cmUps[1]
end
local function sellMark(btn, on)
  if not btn then return end
  if on and not btn.cmSell then
    local t = btn:CreateTexture(nil, 'OVERLAY', nil, 7)
    t:SetTexture(COIN_T) t:SetSize(14, 14) t:SetPoint('TOPLEFT', btn, 'TOPLEFT', 2, -4)
    btn.cmSell = t
  end
  if btn.cmSell then btn.cmSell:SetShown(on and true or false) end
end
-- postavicka = hodi se partakovi v parte (radsi dat nez prodat)
local function giftMark(btn, on)
  if not btn then return end
  if on and not btn.cmGift then
    local t = btn:CreateTexture(nil, 'OVERLAY', nil, 7)
    t:SetTexture(GIFT_T) t:SetSize(16, 16) t:SetPoint('TOPLEFT', btn, 'TOPLEFT', 1, -4)
    btn.cmGift = t
  end
  if btn.cmGift then btn.cmGift:SetShown(on and true or false) end
end
-- vykricnik = item na quest (neprodavat)
local function questMark(btn, on)
  if not btn then return end
  if on and not btn.cmQuest then
    local t = btn:CreateTexture(nil, 'OVERLAY', nil, 7)
    t:SetTexture(QUEST_T) t:SetSize(16, 16) t:SetPoint('TOPLEFT', btn, 'TOPLEFT', 1, -4)
    btn.cmQuest = t
  end
  if btn.cmQuest then
    btn.cmQuest:SetShown(on and true or false)
    -- quest uz hotovy: sedy vykricnik (bylo to na quest, ted uz neni potreba)
    local done = type(on) == 'table' and on.done
    if btn.cmQuest.SetDesaturated then btn.cmQuest:SetDesaturated(done and true or false) end
    btn.cmQuest:SetAlpha(1)
    if done then btn.cmQuest:SetVertexColor(0.95, 0.95, 0.95) else btn.cmQuest:SetVertexColor(1, 1, 1) end
    -- hotovo: tmavy podklad (at je sedy vykricnik videt i na svetle ikone) + mala zelena fajfka
    if done and not btn.cmQuestBg then
      local bg = btn:CreateTexture(nil, 'OVERLAY', nil, 6)
      bg:SetTexture('Interface\\Buttons\\WHITE8X8') bg:SetVertexColor(0, 0, 0, 0.7)
      bg:SetPoint('TOPLEFT', btn.cmQuest, 'TOPLEFT', 2, -1) bg:SetPoint('BOTTOMRIGHT', btn.cmQuest, 'BOTTOMRIGHT', -2, 1)
      btn.cmQuestBg = bg
      local ck = btn:CreateTexture(nil, 'OVERLAY', nil, 7)
      ck:SetTexture('Interface\\RaidFrame\\ReadyCheck-Ready') ck:SetSize(11, 11)
      ck:SetPoint('BOTTOMLEFT', btn.cmQuest, 'BOTTOMRIGHT', -5, -2)
      btn.cmQuestOk = ck
    end
    if btn.cmQuestBg then btn.cmQuestBg:SetShown(on and done and true or false) end
    if btn.cmQuestOk then btn.cmQuestOk:SetShown(on and done and true or false) end
  end
end
-- tlacitka itemu z batohu jinych addonu: jednou za cas projit vsechny framy (EnumerateFrames)
local other, otherAt = setmetatable({}, { __mode = 'k' }), -99
local function isBlizzBag(b)
  local p = b:GetParent()
  local n = p and p.GetName and p:GetName()
  return type(n) == 'string' and (n:find('^ContainerFrame') or n == 'BankFrame' or n:find('^BankPanel')) ~= nil
end
-- hledani po kouskach (300 framu za snimek), at hra nesekne; nejvys jednou za 20 s
local scanCo
local scanner = CreateFrame('Frame')
scanner:Hide()
scanner:SetScript('OnUpdate', function(self)
  if not scanCo then self:Hide() return end
  local ok = coroutine.resume(scanCo)
  if not ok or coroutine.status(scanCo) == 'dead' then
    scanCo = nil self:Hide()
    otherAt = GetTime()
    if C_Timer then C_Timer.After(0, function() pcall(G.refreshBags) end) end
  end
end)
function G.scanOther()
  if scanCo or not EnumerateFrames or GetTime() - otherAt < 20 then return end
  scanCo = coroutine.create(function()
    local f, n = EnumerateFrames(), 0
    while f do
      n = n + 1
      if not other[f] and not (f.IsForbidden and f:IsForbidden()) then
        local ok, yes = pcall(function()
          return type(f.GetBagID) == 'function' and f:IsObjectType('Button') and not isBlizzBag(f)
        end)
        if ok and yes then other[f] = true end
      end
      if n % 300 == 0 then coroutine.yield() end
      f = EnumerateFrames(f)
    end
  end)
  scanner:Show()
end
function G.otherButtons() return other end
local function eachButton(frame, fn)
  if not frame or not frame:IsShown() then return end
  if frame.EnumerateValidItems then
    for _, b in frame:EnumerateValidItems() do fn(b) end
  else
    local name = frame:GetName()
    for i = 1, 40 do
      local b = name and _G[name .. 'Item' .. i]
      if not b then break end
      fn(b)
    end
  end
end
function G.refreshBags()
  if not ns.db or ns.db.gearTips == false or InCombatLockdown() then return end
  pcall(G.upgrades)
  local map = G.upMap or {}
  local show = G.merchant or G.bank   -- mince / postavicka jen u vendora nebo v bance (vykricnik vzdy)
  local function upd(b, forceBag)
    local okB, bag = pcall(function()
      if forceBag then return forceBag end
      if b.GetBagID then return b:GetBagID() end
      if b.GetBankTabID then return b:GetBankTabID() end
      return b:GetParent() and b:GetParent():GetID()
    end)
    bag = okB and bag or nil
    local okS, slot = pcall(function() return b.GetContainerSlotID and b:GetContainerSlotID() or b:GetID() end)
    slot = okS and slot or nil
    local key = bag and slot and (bag .. ':' .. slot)
    local up = key and map[key] ~= nil
    local pu = key and G.peerMap and G.peerMap[key]
    local au = key and G.altMap and G.altMap[key]
    mark(b, { me = up, peer = pu, alt = au })
    sellMark(b, show and key and not up and not pu and not au and G.sellMap and G.sellMap[key])
    giftMark(b, show and key and not up and not pu and G.giftMap and G.giftMap[key])
    -- hotovy quest: jen v tooltipu (bez sedeho vykricniku)
    local qm = key and not up and G.questMap and G.questMap[key]
    questMark(b, qm and not qm.done and qm)
  end
  eachButton(_G.ContainerFrameCombinedBags, upd)
  for i = 1, 13 do eachButton(_G['ContainerFrame' .. i], upd) end
  -- batohy jinych addonu (GW2 UI apod.): tlacitka z ContainerFrameItemButtonTemplate maji GetBagID
  local okO, ob = pcall(G.otherButtons)
  for b in pairs(okO and ob or {}) do
    if b:IsVisible() then
      local okB, bag = pcall(b.GetBagID, b)
      if okB and type(bag) == 'number' and (bag >= 0 and bag <= 5 or G.bank) then pcall(upd, b) end
    end
  end
  -- banka: novy panel (zalozky) nebo stara okna BankFrameItem1..28 (= bag -1)
  if G.bank then
    local bp = _G.BankPanel
    if bp and bp:IsShown() and bp.EnumerateValidItems then pcall(function() for _, b in bp:EnumerateValidItems() do upd(b) end end) end
    for i = 1, 36 do
      local b = _G['BankFrameItem' .. i]
      if not b then break end
      if b:IsVisible() then upd(b, -1) end
    end
  end
end
-- prekreslit, kdyz se batoh otevre / zmeni (hook = bez taintu)
local function hookFrame(fr)
  if fr and not fr.cmHooked then
    fr.cmHooked = true
    if fr.UpdateItems then hooksecurefunc(fr, 'UpdateItems', function() pcall(G.refreshBags) end) end
    fr:HookScript('OnShow', function() if C_Timer then C_Timer.After(0.05, function() pcall(G.refreshBags) end) end end)
  end
end
local function anyOtherVisible()
  for b in pairs(other) do if b:IsVisible() then return true end end
  return false
end
local function soon()
  if not C_Timer then return end
  C_Timer.After(0.15, function()
    pcall(G.refreshBags)
    -- batoh jineho addonu otevreny, ale jeho tlacitka jeste nezname -> najit (po kouskach)
    if not anyOtherVisible() then pcall(G.scanOther) end
  end)
end
for _, fn in ipairs({ 'ToggleAllBags', 'OpenAllBags', 'ToggleBackpack', 'OpenBackpack', 'ToggleBag', 'OpenBag' }) do
  if type(_G[fn]) == 'function' then hooksecurefunc(fn, soon) end
end
-- batoh jineho addonu je otevreny: obcas prekreslit (jeho tlacitka se recykluji)
local tickAcc = 0
local tk = CreateFrame('Frame')
tk:SetScript('OnUpdate', function(_, el)
  tickAcc = tickAcc + el
  if tickAcc < 2.5 then return end
  tickAcc = 0
  if InCombatLockdown() or not ns.db or ns.db.gearTips == false then return end
  if anyOtherVisible() then pcall(G.refreshBags) end
end)
local hk = CreateFrame('Frame')
hk:RegisterEvent('PLAYER_LOGIN')
hk:SetScript('OnEvent', function()
  pcall(hookFrame, _G.ContainerFrameCombinedBags)
  for i = 1, 13 do pcall(hookFrame, _G['ContainerFrame' .. i]) end
  pcall(hookFrame, _G.BankFrame)
  pcall(hookFrame, _G.BankPanel)
  if C_Timer then C_Timer.After(15, function() pcall(G.scanOther) end) end   -- tlacitka batohu jinych addonu predem
end)

------------------------------------------------------------------------------------------
-- Automaticke nasazeni lepsiho kusu (volba v /cm config -> Veci a questy)
--  * jen mimo boj, ne pri castu, ne mrtvy; jeden kus za druhym
--  * jen kdyz je lepsi aspon o nastavena % a nema neznamy efekt ("Chance on hit" apod.)
--  * BoE (navaze se nasazenim) jen kdyz to hrac povoli - pak potvrdi i dotaz hry
------------------------------------------------------------------------------------------
local tried, pendingBind = {}, 0
local function canAuto()
  local db = ns.db
  if not db or not db.autoEquip or db.gearTips == false then return false end
  if InCombatLockdown() or ns.inCombat() then return false end
  if safeBool(pc(UnitIsDeadOrGhost, 'player')) then return false end
  if UnitCastingInfo and safe(pc(UnitCastingInfo, 'player')) then return false end
  if UnitChannelInfo and safe(pc(UnitChannelInfo, 'player')) then return false end
  if CursorHasItem and CursorHasItem() then return false end
  return true
end
function G.autoEquip()
  if not canAuto() then return end
  local db = ns.db
  local thr = (db.autoEquipPct or 5) / 100
  local now = GetTime()
  for k, t in pairs(tried) do if now - t > 60 then tried[k] = nil end end
  local ok, list = pcall(G.upgrades, true)
  if not ok or type(list) ~= 'table' then return end
  for _, u in ipairs(list) do
    local key = u.link .. '@' .. tostring(u.slot)
    if u.pct >= thr and not u.unk and (not u.boe or db.autoEquipBoE) and u.slot and not tried[key] then
      tried[key] = now
      if u.boe then pendingBind = now end
      local okE = pcall(EquipItemByName, u.link, u.slot)
      if okE then
        ns.toast(('Nasazeno: %s%s (+%d %%)'):format(u.link, u.old and (' misto ' .. u.old) or '', math.floor(u.pct * 100 + 0.5)))
        -- jednorucka / stit misto obouruckly: nasadit i parak
        if u.partner and C_Timer then
          local other = (u.slot == 16) and 17 or 16
          C_Timer.After(0.4, function() if canAuto() then pcall(EquipItemByName, u.partner, other) end end)
        end
      end
      if C_Timer then C_Timer.After(1.5, function() pcall(G.autoEquip) end) end   -- dalsi kus
      return
    end
  end
end
local aeQueued = false
local function queueAuto(delay)
  if aeQueued or not (ns.db and ns.db.autoEquip) or not C_Timer then return end
  aeQueued = true
  C_Timer.After(delay or 1, function() aeQueued = false pcall(G.autoEquip) end)
end
G.queueAuto = queueAuto
local ae = CreateFrame('Frame')
for _, e in ipairs({ 'BAG_UPDATE_DELAYED', 'PLAYER_REGEN_ENABLED', 'PLAYER_LEVEL_UP', 'PLAYER_ENTERING_WORLD',
  'EQUIP_BIND_CONFIRM', 'EQUIP_BIND_TRADEABLE_CONFIRM' }) do pcall(ae.RegisterEvent, ae, e) end
ae:SetScript('OnEvent', function(_, ev, a1)
  if ev == 'EQUIP_BIND_CONFIRM' or ev == 'EQUIP_BIND_TRADEABLE_CONFIRM' then
    -- dotaz "navaze se" jen na nase vlastni nasazeni BoE kusu (a jen kdyz to hrac povolil)
    if ns.db and ns.db.autoEquip and ns.db.autoEquipBoE and GetTime() - pendingBind < 3 and EquipPendingItem then
      pendingBind = 0
      pcall(EquipPendingItem, a1)
      if StaticPopup_Hide then pcall(StaticPopup_Hide, 'EQUIP_BIND') pcall(StaticPopup_Hide, 'EQUIP_BIND_TRADEABLE') end
    end
    return
  end
  queueAuto(ev == 'PLAYER_ENTERING_WORLD' and 5 or (ev == 'PLAYER_LEVEL_UP' and 2 or 1))
end)

------------------------------------------------------------------------------------------
-- Tip v panelu: mimo boj a bez cile nabidni lepsi kus z batohu (klik = nasadit)
------------------------------------------------------------------------------------------
-- Sledovani na minimape (Find Herbs / Find Minerals / Find Treasure): po smrti zmizi -> pripomenout
local TRACK_SPELLS = { { 2383, 'Find Herbs' }, { 2580, 'Find Minerals' }, { 2481, 'Find Treasure' } }
local function knownSpell(id)
  if IsPlayerSpell and safeBool(pc(IsPlayerSpell, id)) then return true end
  if IsSpellKnown and safeBool(pc(IsSpellKnown, id)) then return true end
  return false
end
-- je zapnute nejake "Find ..." sledovani? true / false / nil (nejde zjistit)
local function findTrackingActive()
  local M = C_Minimap
  if M and M.GetNumTrackingTypes and M.GetTrackingInfo then
    local n = safeNum(pc(M.GetNumTrackingTypes)) or 0
    if n > 0 then
      for i = 1, n do
        local a, b, c = pc(M.GetTrackingInfo, i)
        local name, active
        if type(a) == 'table' then name, active = safe(a.name), safeBool(a.active)
        else name, active = safe(a), safeBool(c) end
        if active and type(name) == 'string' and name:find('^Find ') then return true end
      end
      return false
    end
  end
  if GetTrackingTexture then return safe(pc(GetTrackingTexture)) ~= nil end
  return nil
end
function G.trackingHint(c)
  if ns.db.trackHint == false or c.inCombat or c.hostile or c.dead then return nil end
  if safeBool(pc(UnitIsDeadOrGhost, 'player')) then return nil end
  if UnitOnTaxi and safeBool(pc(UnitOnTaxi, 'player')) then return nil end
  local want
  for _, t in ipairs(TRACK_SPELLS) do
    if knownSpell(t[1]) then want = t break end   -- poradi: byliny, rudy, poklad
  end
  if not want or findTrackingActive() ~= false then return nil end
  local name = (C_Spell and C_Spell.GetSpellName and safe(pc(C_Spell.GetSpellName, want[1]))) or want[2]
  local icon = C_Spell and C_Spell.GetSpellTexture and safe(pc(C_Spell.GetSpellTexture, want[1]))
  return { name = 'TARGET', kind = 'hint', icon = icon or 'Interface\\Icons\\INV_Misc_Flower_02', dkey = 'track:' .. want[1],
    reason = ('Zapni %s (sledovani na minimape po smrti zmizi) - klik'):format(name),
    macro = '/cast ' .. name, macroLabel = name }
end

local E = ns.Engine
if E and E.plan then
  local origPlan = E.plan
  E.plan = function(c, ...)
    local plan, util = origPlan(c, ...)
    if not util and not c.inCombat and not c.hostile and ns.db.gearTips ~= false then
      local ok, l = pcall(G.upgrades)
      local u = ok and l and l[1]
      if u and u.id then
        util = { name = 'item:' .. u.id, kind = 'item', item = u.id,
          reason = ('Lepsi gear v batohu: %s (+%d %%) - klik = nasadit'):format(u.link:match('%[(.-)%]') or '?',
            math.floor(u.pct * 100 + 0.5)) }
      end
    end
    -- Find Herbs / Minerals vypnute (typicky po smrti) -> pripomenout (klik)
    if not util then
      local ok, h = pcall(G.trackingHint, c)
      if ok and h then util = h end
    end
    -- parta: quest, ktery partak nema -> sdilet (klik)
    if not util and not c.inCombat and ns.Quests and ns.Quests.shareHint then
      local ok, h = pcall(ns.Quests.shareHint)
      if ok and h then util = h end
    end
    return plan, util
  end
end

------------------------------------------------------------------------------------------
-- Odmena za quest: sipka na nejlepsi vylepseni, jinak mince na nejdrazsi item (na prodej)
------------------------------------------------------------------------------------------
local COIN = 'Interface\\MoneyFrame\\UI-GoldIcon'
local function badge(btn, tex)
  if not btn then return end
  local icon = btn.Icon or btn.icon or (btn.GetName and btn:GetName() and _G[btn:GetName() .. 'IconTexture']) or btn
  if not btn.cmBadge then
    local t = btn:CreateTexture(nil, 'OVERLAY', nil, 7)
    t:SetSize(18, 18)
    t:SetPoint('BOTTOMRIGHT', icon, 'BOTTOMRIGHT', 3, -3)
    btn.cmBadge = t
  end
  btn.cmBadge:SetShown(tex ~= nil)
  if tex then btn.cmBadge:SetTexture(tex) end
end
local function rewardButtons()
  local out = {}
  local rf = _G.QuestInfoRewardsFrame or (_G.QuestInfoFrame and _G.QuestInfoFrame.rewardsFrame)
  if rf and rf.RewardButtons then
    for _, b in ipairs(rf.RewardButtons) do out[#out + 1] = b end
  else
    for i = 1, 10 do
      local b = _G['QuestInfoRewardsFrameQuestInfoItem' .. i] or _G['QuestInfoItem' .. i]
      if b then out[#out + 1] = b end
    end
  end
  return out
end
function G.questRewards()
  if not ns.db or ns.db.gearTips == false then return end
  local btns = rewardButtons()
  for _, b in ipairs(btns) do badge(b, nil) end
  local n = safeNum(pc(GetNumQuestChoices)) or 0
  if n < 2 then return end
  local best, bestPct, rich, richPrice = nil, 0.02, nil, -1
  for i = 1, n do
    local link = safe(pc(GetQuestItemLink, 'choice', i))
    if type(link) == 'string' then
      local d = C_TooltipInfo and C_TooltipInfo.GetQuestItem and pc(C_TooltipInfo.GetQuestItem, 'choice', i)
      if type(d) ~= 'table' then d = tipData(nil, nil, nil, link) end
      local st, blocked = G.parse(d)
      if st and not blocked then
        local pct = G.compare(link, st)
        if pct and pct > bestPct then best, bestPct = i, pct end
      end
      local f = (C_Item and C_Item.GetItemInfo) or GetItemInfo
      local price = safeNum(select(11, pc(f, link))) or 0
      if price > richPrice then rich, richPrice = i, price end
    end
  end
  local pick, tex = best, ARROW
  if not pick then pick, tex = rich, COIN end
  if not pick then return end
  for _, b in ipairs(btns) do
    local isChoice = (b.type == nil or b.type == 'choice') and b:IsShown()
    if isChoice and b.GetID and b:GetID() == pick then badge(b, tex) end
  end
end
if hooksecurefunc and _G.QuestInfo_Display then
  hooksecurefunc('QuestInfo_Display', function()
    if C_Timer then C_Timer.After(0.1, function() pcall(G.questRewards) end) end
  end)
end

------------------------------------------------------------------------------------------
-- Need / Greed: hned ukaz, zda je to vylepseni (radek do chatu + sipka u okna hodu)
------------------------------------------------------------------------------------------
-- okna hodu jinych UI (GW2 UI, ElvUI...): najdou se podle pole rollID, pak se pamatuji
local extraRoll = setmetatable({}, { __mode = 'k' })
local function rollIdOf(fr)
  local ok, id = pcall(function() return fr.rollID or fr.rollId or fr.RollID end)
  return ok and type(id) == 'number' and id or nil
end
local function findRollFrame(rollID)
  local function scan(f, depth)
    if depth > 3 then return end
    local kids = { pcall(function() return f:GetChildren() end) }
    for i = 2, #kids do
      local k = kids[i]
      if type(k) == 'table' then
        if rollIdOf(k) == rollID then extraRoll[k] = true return k end
        local r = scan(k, depth + 1)
        if r then return r end
      end
    end
  end
  local r = scan(UIParent, 1)
  if r then return r end
  -- posledni moznost: vsechny ramce (jednou za hod)
  if EnumerateFrames then
    local f = EnumerateFrames()
    while f do
      if rollIdOf(f) == rollID then extraRoll[f] = true return f end
      f = EnumerateFrames(f)
    end
  end
end
local function rollFrames()
  local out = {}
  local c = _G.GroupLootContainer
  if c and c.rollFrames then for _, fr in pairs(c.rollFrames) do out[#out + 1] = fr end end
  for i = 1, 4 do local fr = _G['GroupLootFrame' .. i] if fr then out[#out + 1] = fr end end
  for fr in pairs(extraRoll) do out[#out + 1] = fr end
  return out
end
local function onRoll(rollID, attempt)
  attempt = attempt or 1
  if not ns.db or ns.db.gearTips == false then return end
  local link = safe(pc(GetLootRollItemLink, rollID))
  if type(link) ~= 'string' then return end
  local loc = equipLocOf(link)
  local d = C_TooltipInfo and C_TooltipInfo.GetLootRollItem and pc(C_TooltipInfo.GetLootRollItem, rollID)
  if type(d) ~= 'table' then d = tipData(nil, nil, nil, link) end
  local txt, tex, peerUp
  if loc and SLOTS[loc] and not G.toolProf(link, select(2, itemInfo(link))) then
    -- vybaveni: vylepseni pro me / pro partaky
    local st, blocked, req, fl = G.parse(d)
    if not st then return end
    local pct, oldLink = G.compare(link, st)
    local lvl = safeNum(UnitLevel('player')) or 60
    if blocked then txt = '|cff888888neumis nosit - Greed|r'
    elseif pct and pct > 0.02 then
      tex = ARROW
      txt = ('%s |cff40ff60+%d %%|r vs %s - |cff40ff60Need|r'):format(UP, math.floor(pct * 100 + 0.5),
        oldLink and oldLink:match('%[(.-)%]') or 'prazdny slot')
      if req and req > lvl then txt = txt .. (' |cffffcc00(od lvl %d)|r'):format(req) end
    elseif pct then
      txt = ('%s |cffff6060%d %%|r - Greed'):format(DOWN, math.floor(pct * 100 + 0.5))
    else txt = '|cff888888uz to mas - Greed|r' end
    -- parta s addonem: komu jinemu je to vylepsenim
    local ok, ups = pcall(G.peerUps, link, st, req, fl or {})
    if ok and ups and ups[1] then
      peerUp = true
      local mine = (not blocked and pct and pct > 0.02) and pct or 0
      for i, p in ipairs(ups) do
        if i > 2 then break end
        local s2 = p.empty and ('|cff66ccff%s|r |cff40ff60prazdny slot|r'):format(p.name)
          or ('|cff66ccff%s|r |cff40ff60+%d %%|r'):format(p.name, math.floor(p.pct * 100 + 0.5))
        if p.req then s2 = s2 .. (' |cffffcc00(od lvl %d)|r'):format(p.req) end
        if p.est then s2 = s2 .. ' |cff9aa6b8(odhad z inspectu)|r' end
        txt = txt .. '\n' .. UP .. ' ' .. s2
      end
      local best = ups[1]
      if best.pct > mine * 1.5 + 0.02 then
        txt = txt .. ('\n|cffffcc00Vic se hodi: %s - zvaz Greed / Pass|r'):format(best.name)
      end
    end
  else
    -- ostatni veci (material, recept, kamen, bedynka, quest item): komu se k necemu hodi
    local typ, sub, _, cls = itemInfo(link)
    local lines, useMe, usePeer = {}, nil, {}
    local qn = G.questNeed(link)
    if qn and qn.title then useMe = 'na quest: ' .. qn.title end
    local need
    if cls == 7 or typ == 'Trade Goods' or typ == 'Tradeskill' then need = sub and PROFMAT[sub]
    elseif cls == 9 or typ == 'Recipe' then
      for _, l in ipairs(type(d) == 'table' and type(d.lines) == 'table' and d.lines or {}) do
        local t = safe(l.leftText)
        local pr = type(t) == 'string' and t:match('^Requires ([%a ]+) %(%d+%)')
        if pr then need = { pr } break end
        if t == 'Already known' then useMe = nil need = nil break end
      end
    end
    local tp = G.toolProf(link, sub)
    if tp then need = { tp } end
    if need then
      local mine = myProfs() or {}
      for _, pr in ipairs(need) do if mine[pr] then useMe = useMe or ('do ' .. pr) end end
      usePeer = G.profPeers(need, G.itemLevel(link))
    end
    if useMe then
      tex = ARROW
      lines[#lines + 1] = ('%s |cff40ff60Hodi se ti %s - Need|r'):format(UP, useMe)
    end
    for i, p in ipairs(usePeer) do
      if i > 2 then break end
      lines[#lines + 1] = ('%s |cff66ccff%s|r |cff40ff60vyuzije (%s)|r'):format(UP, p.name, p.prof)
    end
    if usePeer[1] then peerUp = true end
    if not useMe and usePeer[1] then lines[#lines + 1] = '|cffffcc00Tobe ne - nech ho partakovi (Pass / Greed)|r' end
    if not useMe and not usePeer[1] then
      local price = GetItemInfo and safeNum(select(11, pc(GetItemInfo, link)))
      local box = (type(d) == 'table' and type(d.lines) == 'table') and (function()
        for _, l in ipairs(d.lines) do
          local t = safe(l.leftText)
          if type(t) == 'string' and (t == 'Locked' or t:find('Right Click to Open') or t:find('<Right Click to Open>')) then return true end
        end
      end)()
      local what = box and 'bedynka - k nicemu se nehodi' or 'nikomu z party se nehodi'
      lines[#lines + 1] = ('|cff9aa6b8%s - Greed%s|r'):format(what, (price and price > 0) and (' (prodej ' .. ns.coin(price) .. ')') or '')
    end
    txt = table.concat(lines, '\n')
  end
  -- partaci, od kterych nemam data (bez addonu / jeste neposlali)
  local missing, est, names = 0, 0, {}
  for _, u in ipairs(G.groupUnits()) do
    local n = safe(pc(UnitName, u))
    if type(n) == 'string' then
      local p = G.peers[n]
      -- bez dat jen ten, kdo addon ma (posila stav), ostatni nas nezajimaji
      local hasAddon = ns.Duo and ns.Duo.peers and ns.Duo.peers[n]
      if not p and hasAddon then missing = missing + 1 names[#names + 1] = n elseif p and p.insp then est = est + 1 end
    end
  end
  if est > 0 then txt = txt .. ('\n|cff667080%d bez addonu - odhad z jejich vybavy (inspect)|r'):format(est) end
  if missing > 0 then
    txt = txt .. ('\n|cffffaa55%s: addon ma, ale gear data zatim neprisla (pozadano znovu; /cm duo = diagnostika)|r')
      :format(table.concat(names, ', ', 1, math.min(#names, 4)) .. (#names > 4 and '...' or ''))
  end
  -- plny batoh: item se nevejde
  local free = 0
  local gf = (C_Container and C_Container.GetContainerNumFreeSlots) or GetContainerNumFreeSlots
  if gf then for bag = 0, 4 do free = free + (safeNum(pc(gf, bag)) or 0) end end
  if gf and free == 0 then txt = txt .. '\n|cffff5555Plny batoh - kdyz vyhrajes, nevejde se (jen do neplneho stacku)|r' end
  local shown = false
  local known = false
  for _, fr in ipairs(rollFrames()) do if fr:IsShown() and rollIdOf(fr) == rollID then known = true break end end
  if not known then findRollFrame(rollID) end
  for _, fr in ipairs(rollFrames()) do
    if fr.cmUps and rollIdOf(fr) == rollID then for _, t in ipairs(fr.cmUps) do t:Hide() end end
    -- bublina vedle okna hodu (jako Pawn), zmizi s oknem
    if fr:IsShown() and rollIdOf(fr) == rollID then
      if not fr.cmTip then
        local t = CreateFrame('Frame', nil, fr, 'BackdropTemplate')
        t:SetBackdrop({ bgFile = 'Interface\\Buttons\\WHITE8X8', edgeFile = 'Interface\\Buttons\\WHITE8X8', edgeSize = 2 })
        t:SetBackdropColor(0.05, 0.04, 0.02, 0.92) t:SetBackdropBorderColor(1, 0.8, 0.2, 0.9)
        t:SetPoint('LEFT', fr, 'RIGHT', 6, 0)
        t:SetFrameStrata('DIALOG')
        t.text = t:CreateFontString(nil, 'OVERLAY', 'GameFontHighlight')
        t.text:SetPoint('CENTER') t.text:SetJustifyH('LEFT')
        fr.cmTip = t
      end
      fr.cmTip.text:SetText('|cff66ccffClaudeMaster|r\n' .. txt)
      fr.cmTip:SetSize(math.max(140, fr.cmTip.text:GetStringWidth() + 20), fr.cmTip.text:GetStringHeight() + 16)
      fr.cmTip:Show()
      shown = true
    elseif fr.cmTip and not fr:IsShown() then
      fr.cmTip:Hide()
    end
  end
  if not shown then
    -- okno hodu se jeste neukazalo (jine UI ho vytvori pozdeji): zkusit znovu, pak aspon do chatu
    if attempt < 4 and C_Timer then C_Timer.After(0.5, function() pcall(onRoll, rollID, attempt + 1) end) return end
    ns.say(link .. ' ' .. txt)
  end
  -- sipky na ikone: zelena = pro tebe, modra = pro partaka (obe = vedle sebe)
  if tex or peerUp then
    for _, fr in ipairs(rollFrames()) do
      if fr:IsShown() and rollIdOf(fr) == rollID then
        local ic = fr.IconFrame or fr.Icon or fr.icon or fr.button or fr
        fr.cmUps = fr.cmUps or {}
        local kinds = {}
        if tex then kinds[#kinds + 1] = 'me' end
        if peerUp then kinds[#kinds + 1] = 'peer' end
        for i = 1, 2 do
          local t = fr.cmUps[i]
          if kinds[i] and not t then
            local host = (type(ic) == 'table' and ic.CreateTexture and ic ~= fr and ic.GetChildren) and ic or fr
            t = host:CreateTexture(nil, 'OVERLAY', nil, 8 - i)
            t:SetSize(20, 20) t:SetPoint('BOTTOMRIGHT', ic, 'BOTTOMRIGHT', 4 - (i - 1) * 9, -4)
            t:SetTexture(ARROW)
            fr.cmUps[i] = t
          end
          if t then
            if kinds[i] then
              local blue = kinds[i] == 'peer'
              if t.SetDesaturated then t:SetDesaturated(blue) end
              if blue then t:SetVertexColor(0.35, 0.65, 1) else t:SetVertexColor(1, 1, 1) end
              t:Show()
            else t:Hide() end
          end
        end
        fr.cmUp = fr.cmUps[1]
      elseif fr.cmUps and rollIdOf(fr) ~= rollID and not fr:IsShown() then
        for _, t in ipairs(fr.cmUps) do t:Hide() end
      end
    end
  end
end
local rf = CreateFrame('Frame')
pcall(rf.RegisterEvent, rf, 'START_LOOT_ROLL')
rf:SetScript('OnEvent', function(_, _, rollID)
  -- chybi data nekoho z party -> pozadat o ne (v boji / u bosse dojdou az po nem)
  if ns.Duo and ns.Duo.rawSend then
    for i = 1, 4 do
      local n = safe(pc(UnitName, 'party' .. i))
      if type(n) == 'string' and not G.peers[n] then pcall(ns.Duo.rawSend, 'G^?') break end
    end
  end
  -- okno hodu se vytvori az po udalosti: chvili pockat
  if C_Timer then C_Timer.After(0.3, function() pcall(onRoll, rollID) end) else pcall(onRoll, rollID) end
end)

------------------------------------------------------------------------------------------
-- U vendora: automaticka oprava, prodej sedych veci (junk) a tlacitko "prodat oznacene"
-- /cm prodej on|off, /cm oprava on|off
------------------------------------------------------------------------------------------
local JUNK = 'seda vec (junk)'
local selling = false
-- castka s ikonkami zlata / stribra / medi
local function money(c)
  c = math.floor(tonumber(c) or 0)
  local g, s, cu = math.floor(c / 10000), math.floor(c / 100) % 100, c % 100
  local function ic(n) return '|TInterface\\MoneyFrame\\UI-' .. n .. 'Icon:0:0:2:0|t' end
  local out = {}
  if g > 0 then out[#out + 1] = g .. ic('Gold') end
  if s > 0 then out[#out + 1] = s .. ic('Silver') end
  if cu > 0 or #out == 0 then out[#out + 1] = cu .. ic('Copper') end
  return table.concat(out, ' ')
end

-- prodat veci z G.sellMap (jen batohy 0-5); onlyJunk = jen sede
function G.sellMarked(onlyJunk)
  if selling or not G.merchant then return end
  pcall(G.upgrades, true)
  local getInfo = C_Container and C_Container.GetContainerItemInfo
  local use = C_Container and C_Container.UseContainerItem or UseContainerItem
  if not (getInfo and use) then return end
  local todo = {}
  for key, why in pairs(G.sellMap or {}) do
    local bag, slot = key:match('^(%-?%d+):(%d+)$')
    bag, slot = tonumber(bag), tonumber(slot)
    if bag and bag >= 0 and bag <= 5 and (why == JUNK or not onlyJunk) then
      local info = pc(getInfo, bag, slot)
      local link = type(info) == 'table' and safe(info.hyperlink)
      if type(link) == 'string' and not safeBool(info.isLocked) then
        todo[#todo + 1] = { bag = bag, slot = slot, link = link,
          price = (select(11, pc(GetItemInfo, link)) or 0) * (safeNum(info.stackCount) or 1) }
      end
    end
  end
  if #todo == 0 then
    if not onlyJunk then ns.say('Neni nic oznaceneho k prodeji') end
    return
  end
  selling = true
  local total, n, i = 0, 0, 0
  local function step()
    i = i + 1
    local t = todo[i]
    if not t or not G.merchant then
      selling = false
      if n > 0 then ns.toast(('Prodano %d %s za %s'):format(n, n == 1 and 'vec' or 'veci', money(total))) end
      return
    end
    local info = pc(getInfo, t.bag, t.slot)
    -- vec se mezitim nepohnula?
    if type(info) == 'table' and safe(info.hyperlink) == t.link then
      pc(use, t.bag, t.slot)
      total, n = total + (safeNum(t.price) or 0), n + 1
    end
    C_Timer.After(0.15, step)
  end
  step()
end

-- prehled uklidu: { {link, why, price, n} } na prodej, { {link, why} } k zahozeni
function G.cleanup()
  pcall(G.upgrades, true)
  local getInfo = C_Container and C_Container.GetContainerItemInfo
  local sl, jl = {}, {}
  for key, why in pairs(G.sellMap or {}) do
    local bag, slot = key:match('^(%-?%d+):(%d+)$')
    bag, slot = tonumber(bag), tonumber(slot)
    local info = bag and bag >= 0 and bag <= 5 and getInfo and pc(getInfo, bag, slot)
    local link = type(info) == 'table' and safe(info.hyperlink)
    if type(link) == 'string' then
      local n = safeNum(info.stackCount) or 1
      sl[#sl + 1] = { link = link, why = why, n = n, price = (safeNum(select(11, pc(GetItemInfo, link))) or 0) * n }
    end
  end
  for key, e in pairs(G.junkMap or {}) do
    local bag = tonumber(key:match('^(%-?%d+):'))
    if bag and bag >= 0 and bag <= 5 then jl[#jl + 1] = e end
  end
  table.sort(sl, function(a, b) return a.price > b.price end)
  return sl, jl
end
function G.cleanupSay()
  local sl, jl = G.cleanup()
  local total = 0
  for _, e in ipairs(sl) do total = total + e.price end
  if not sl[1] and not jl[1] then ns.say('Uklid batohu: neni co prodat ani zahodit.') return end
  if sl[1] then
    ns.say(('Uklid batohu: na prodej %d %s za %s (u obchodnika klik na minci):'):format(#sl, #sl == 1 and 'vec' or 'veci', money(total)))
    for i, e in ipairs(sl) do if i <= 10 then ns.say('  ' .. e.link .. (e.n > 1 and (' x' .. e.n) or '') .. ' - ' .. e.why) end end
  end
  if jl[1] then
    ns.say('Zahodit (neda se prodat):')
    for _, e in ipairs(jl) do ns.say('  ' .. e.link .. ' - ' .. e.why) end
  end
end

local function repair()
  if not (CanMerchantRepair and pc(CanMerchantRepair)) then return end
  local cost, can = pc(GetRepairAllCost)
  cost = safeNum(cost) or 0
  if cost <= 0 or not can then return end
  if (safeNum(GetMoney()) or 0) < cost then ns.say('Na opravu nemas dost penez (' .. money(cost) .. ')') return end
  pc(RepairAllItems, false)
  ns.toast('Opraveno za ' .. money(cost), 'Interface\\Icons\\Trade_BlackSmithing')
end

local sellBtn
local function updateBtn()
  if not sellBtn then return end
  local n = 0
  for key in pairs(G.sellMap or {}) do
    local bag = tonumber(key:match('^(%-?%d+):'))
    if bag and bag >= 0 and bag <= 5 then n = n + 1 end
  end
  sellBtn.count:SetText(n > 0 and tostring(n) or '')
  sellBtn:SetAlpha(n > 0 and 1 or 0.4)
end
local function makeBtn()
  if sellBtn or not MerchantFrame then return end
  local b = CreateFrame('Button', nil, MerchantFrame)
  b:SetSize(28, 28)
  b:SetPoint('TOPRIGHT', MerchantFrame, 'TOPRIGHT', -40, -28)
  local ic = b:CreateTexture(nil, 'ARTWORK') ic:SetAllPoints() ic:SetTexture('Interface\\Icons\\INV_Misc_Coin_01')
  b:SetHighlightTexture('Interface\\Buttons\\ButtonHilight-Square', 'ADD')
  b.count = b:CreateFontString(nil, 'OVERLAY', 'NumberFontNormal')
  b.count:SetPoint('BOTTOMRIGHT', -1, 2)
  b:SetScript('OnClick', function() G.sellMarked(false) C_Timer.After(1, updateBtn) end)
  b:SetScript('OnEnter', function(self)
    GameTooltip:SetOwner(self, 'ANCHOR_RIGHT')
    GameTooltip:AddLine('ClaudeMaster: uklid batohu')
    local sl, jl = G.cleanup()
    local total = 0
    if sl[1] then GameTooltip:AddLine('Klik = prodat:', 1, 0.82, 0) end
    for i, e in ipairs(sl) do
      total = total + e.price
      if i <= 15 then GameTooltip:AddDoubleLine(e.link .. (e.n > 1 and (' x' .. e.n) or ''), '|cff9aa6b8' .. e.why .. '|r  ' .. money(e.price), 1, 1, 1, 1, 1, 1) end
    end
    if #sl > 15 then GameTooltip:AddLine(('... a dalsich %d'):format(#sl - 15), 0.7, 0.7, 0.7) end
    if sl[1] then GameTooltip:AddDoubleLine('Celkem', money(total), 0.7, 0.7, 0.7, 1, 1, 1) end
    if jl[1] then
      GameTooltip:AddLine(' ')
      GameTooltip:AddLine('Zahodit (neda se prodat):', 1, 0.5, 0.3)
      for i, e in ipairs(jl) do if i <= 8 then GameTooltip:AddDoubleLine(e.link, '|cff9aa6b8' .. e.why .. '|r', 1, 1, 1, 1, 1, 1) end end
    end
    if not sl[1] and not jl[1] then GameTooltip:AddLine('Neni co prodat ani zahodit.', 0.7, 0.7, 0.7) end
    GameTooltip:AddLine('Sede veci se prodavaji samy. Duvod je i v tooltipu itemu.', 0.55, 0.85, 1, true)
    GameTooltip:Show()
  end)
  b:SetScript('OnLeave', function() GameTooltip:Hide() end)
  sellBtn = b
end

local mf = CreateFrame('Frame')
pcall(mf.RegisterEvent, mf, 'MERCHANT_SHOW')
mf:SetScript('OnEvent', function()
  local db = ns.db or {}
  C_Timer.After(0.3, function()
    if not G.merchant then return end
    if db.autoRepair ~= false then pcall(repair) end
    pcall(makeBtn)
    if db.autoSell ~= false then pcall(G.sellMarked, true) end
    C_Timer.After(1.5, function() pcall(updateBtn) end)
  end)
end)
