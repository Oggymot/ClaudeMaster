-- ClaudeMaster: detail svatku (Pruzkumnik > Svet > Svatky > klik na svatek)
--  * rucne: co stoji za to ziskat, tipy (overeno na webu pro WoW Forever, viz komentare u svatku)
--  * automaticky z ForeverDB: questy, NPC a obchod svatku (nevent = NPC jen behem eventu, gevent = nazvy eventu)
local ADDON, ns = ...
if not ns.enabled then return end

local HD = {}
ns.Holidays = HD

local function DB() return ns.Route and ns.Route.DB and ns.Route.DB() end
local function X() return ns.Explore end
local function R() return ns.Route end

-- klic = nazev svatku malymi pismeny (jak ho ma kalendar hry v ForeverDB hol)
-- ev = presne nazvy herniho eventu (ForeverDB gevent), quests = questy navic (napr. darky pod stromkem = objekty)
-- items = { id, poznamka }, tips = radky textu
HD.INFO = {
  -- zdroje: conquestcapped.com/guides/wow-forever/feast-of-winter-veil, kami-labs.fr (Forever klient), ForeverDB (drop, qrw)
  ['feast of winter veil'] = {
    ev = { 'Feast of Winter Veil', 'Feast of Winter Veil: Gifts' },
    desc = 'Greatfather Winter stoji v Ironforge (Commons), Great-father Winter v Orgrimmaru (Valley of Strength). Vedle nej jsou obchodnici Smokywood Pastures, dalsi jsou v ostatnich hlavnich mestech.',
    items = {
      { 21310, 'darek pod stromkem (lvl 20): nahodny mazlicek - Snowman Kit, Jingling Bell, Green nebo Red Helper Box' },
      { 21327, 'darek pod stromkem (lvl 40): Mechanical Greench + 5 Preserved Holly, obcas recept' },
      { 21363, 'darek pod stromkem (lvl 10): Wand of Holiday Cheer (10 dni)' },
      { 21191, 'darek pod stromkem (lvl 1): 5 Winter Veil Cookie' },
      { 21270, 'darek pod stromkem (lvl 1): svatecni jidlo' },
      { 286210, 'novinka WoW Forever, obsah zatim nikdo nepopsal' },
      { 21524, 'drop behem svatku: Emperor Dagran Thaurissan (BRD), War Master Voone (LBRS), Cannon Master Willey (Stratholme)' },
      { 21525, 'drop behem svatku: Darkmaster Gandling (Scholomance), Goraluk Anvilcrack (UBRS), Prince Tortheldrin (Dire Maul)' },
      { 21309, 'mazlicek (k vyvolani potrebujes Snowball v batohu)' },
      { 21301, 'mazlicek (k vyvolani potrebujes Snowball v batohu)' },
      { 21305, 'mazlicek (k vyvolani potrebujes Snowball v batohu)' },
      { 21308, 'mazlicek sobik' },
      { 21213, 'questy Metzen the Reindeer a The Hero of the Day (lvl 40): premeni mount na sobika' },
      { 17726, 'quest A Smokywood Pastures\' Thank You! (po Greenchovi): jeden svatecni recept (LW, krejci, kovar, alchymie, enchant, inzenyr)' },
      { 17727, 'quest Treats for Greatfather Winter: suroviny (kuze, byliny, latky nebo slitky)' },
      { 34319, 'novy vzor WoW Forever (krejci 250), zdroj zatim neznamy' },
      { 34261, 'novy vzor WoW Forever (krejci 250), zdroj zatim neznamy' },
      { 34262, 'novy vzor WoW Forever (kozedelec 285), zdroj zatim neznamy' },
    },
    tips = {
      'Darky pod stromkem v Ironforge a Orgrimmaru: v Classicu se objevi az rano 25.12. Kazda postava otevre kazdy darek jednou.',
      'Treats for Greatfather Winter: 5x Gingerbread Cookie (recept u Smokywood Pastures, Cooking 1) + Ice Cold Milk (prodava hostinsky).',
      'The Abominable Greench: elite lvl 36 v Alterac Mountains u Strange Snowmana (cca 35, 72). Od lvl 40 se da solo.',
      'Metzen the Reindeer: Searing Gorge (cca 68, 34) nebo Tanaris (cca 73, 48). Nejdriv vycisti strazce, pak pouzij Pouch of Reindeer Dust.',
      'Zimni cepice padaji jen behem svatku z bossu dungeonu, viz vyse.',
    },
    quests = { 8744, 8788, 8803, 8768, 8769, 7061, 7063 },
  },
  -- zdroj: conquestcapped.com/guides/wow-forever/wow-forever-darkmoon-faire
  ['darkmoon faire'] = {
    ev = { 'Darkmoon Faire (Elwynn)', 'Darkmoon Faire (Mulgore)' },
    desc = 'Strida se kazdy mesic: Elwynn Forest (jizne od Goldshire) a Mulgore (jihozapadne od Thunder Bluff). Od pondeli do dalsiho pondeli rano.',
    items = {
      { 19291, '50 tiketu: taska 14 slotu (neni BoP, jde poslat altovi)' },
      { 19491, '1200 tiketu: nahrdelnik lvl 60 (Agi, Str, Sta)' },
      { 19426, '1200 tiketu: nahrdelnik lvl 60 (spell dmg a heal)' },
      { 19462, 'mazlicek Jubling: 2x Dark Iron Ale Mug z BRD (Grim Guzzler), jeden poloz u Morji, druhy odevzdej (vylihne se za 7 dni)' },
      { 19288, 'Beasts Deck; na Forever upravena: 2 % pri sesilani 150 Spirit na 15 s' },
      { 19289, 'Elementals Deck: sance pri zasahu na 200-300 nature dmg' },
      { 19290, 'Portals Deck: 10 % sance ozit s 20 % zdravi a many' },
      { 19287, 'Warlords Deck: sance pri zasahu vylecit 120-180' },
    },
    tips = {
      'Tikety: suroviny odevzdavej u Yebb Neblegear (zviraci casti), Kerri Hicks (kovarstvi), Rinling (inzenyrstvi) a Chronos (kozedelnictvi). Barker v Ironforge / Orgrimmaru da tiket zdarma.',
      'Sayge: buff na 2 h, odpovedi 1 a 1 = +10 % dmg. V raidu nefunguje, smrt ho zrusi.',
      'Darkmoon karty padaji z humanoidu a nemrtvych lvl 45-60. Eso + 2 az 8 jedne barvy = balicek, ten vymenis u Professor Thaddeus Paleo za trinket.',
    },
  },
  ['lunar festival'] = {
    ev = { 'Lunar Festival', 'Lunar Festival: Minions of Omen' },
    desc = 'Navstiv Eldery po celem svete (hlavni mesta, zony i dungeony). Kazdy da Coin of Ancestry, mince vymenis v Moonglade u Valadar Starsong.',
    items = {
      { 21100, 'od kazdeho Eldera jedna, mena svatku' },
      { 21711, 'teleport do Moonglade (quest Lunar Fireworks u Lunar Festival Harbinger ve meste)' },
      { 21540, 'quest Elune\'s Blessing (lvl 40)' },
      { 21537, 'quest Festival Dumplings u Valadar Starsong (za mince)' },
      { 21722, 'quest Festive Recipes u Fariel Starsong (Moonglade, za mince)' },
      { 21723, 'quest Festive Recipes u Fariel Starsong (Moonglade, za mince)' },
    },
    tips = {
      'Elune\'s Blessing: u jezera v Moonglade se objevi Omen (elite), po jeho zabiti se postav do svetla.',
      'Eldery najdes v seznamu questu nize: klik = detail, pravy klik = sipka.',
    },
  },
  ['love is in the air'] = {
    ev = { 'Love is in the Air' },
    desc = 'Kwee Q. Peddlefeet v hlavnich mestech: odevzdavas Gift of Adoration a dostavas darky.',
    items = {
      { 22200, 'darek od Kwee Q. Peddlefeet (quest Gift Giving)' },
      { 22218, 'darek od Kwee Q. Peddlefeet (quest Gift Giving)' },
      { 21812, 'darek od Kwee Q. Peddlefeet (quest Gift Giving)' },
    },
  },
  ['midsummer fire festival'] = {
    ev = { 'Midsummer Fire Festival' },
    desc = 'Ohne v zonach u Festival Flamekeeper a Festival Talespinner. Mena svatku je Burning Blossom.',
    items = {
      { 23247, 'mena svatku z questu' },
      { 23323, 'quest A Thief\'s Reward: ukradni ohne nepratelskych hlavnich mest' },
      { 23324, 'quest Wild Fires in the Eastern Kingdoms' },
      { 23379, 'quest Wild Fires in Kalimdor' },
      { 23083, 'quest A Light in Dark Places' },
    },
  },
  ['hallow\'s end'] = {
    ev = { 'Hallow\'s End' },
    desc = 'Hostinsti davaji Treat Bag (trick or treat). Hordove slavi Wickerman Festival v Tirisfal Glades.',
    items = {
      { 20393, 'u hostinskych: sladkosti a hulky' },
      { 20413, 'premeni cil na nahodnou postavicku' },
      { 20557, 'odmena questu svatku' },
    },
  },
  ['harvest festival'] = {
    ev = { 'Harvest Festival' },
    desc = 'Svatek dikuvzdani padlym hrdinum: quest Honoring a Hero a slavnostni jidlo.',
  },
  ['stranglethorn fishing extravaganza'] = {
    ev = { 'Stranglethorn Fishing Extravaganza: Announce', 'Stranglethorn Fishing Extravaganza: Tournament', 'Stranglethorn Fishing Extravaganza: The Crew' },
    desc = 'Rybarska soutez v Stranglethorn Vale (Booty Bay). Prvni, kdo donese 40 Tastyfish Riggle Bassbaitovi, vyhrava.',
    items = {
      { 19970, 'hlavni cena (quest Master Angler)' },
      { 19979, 'hlavni cena (quest Master Angler)' },
      { 19972, 'vzacna ryba Keefer\'s Angelfish u Fishbot 5000' },
      { 19969, 'vzacna ryba Brownell\'s Blue Striped Racer u Fishbot 5000' },
      { 19971, 'vzacna ryba Dezian Queenfish u Fishbot 5000' },
    },
    tips = { 'Jang (Fishmaster Apprentice) ma na WoW Forever nove odmeny, viz obchod nize.' },
  },
  -- zdroj: worldofwarcraft.blizzard.com/news/24307308 (Battle for the Darkspear Islands)
  ['call to arms: darkspear islands'] = {
    desc = 'Bojiste WoW Forever: 15 na 15, lvl 30-60. Ctyri zakladny a vlajka uprostred, vyhrava prvni na 2000 bodu. Fronta u battlemastera v hlavnim meste nebo v Barrens (Horde: Merchant Coast, Alliance: Northwatch, portal primo do bitvy).',
    tips = { 'Vlastni reputace za kazdou frakci: gear a spotrebaky u obchodnika, na Exalted tabard. Marks of Honor jdou odevzdat za reputaci.',
      'Tento tyden je na nem Call to Arms bonus.' },
  },
  ['call to arms'] = {
    desc = 'Tento tyden ma toto bojiste bonus Call to Arms (vic honoru). Fronta u battlemastera v hlavnim meste.',
  },
  ['fireworks spectacular'] = {
    ev = { 'Fireworks', 'New Year\'s Eve' },
    desc = 'Ohnostroje v hlavnich mestech.',
  },
}

local function key(name)
  name = (name or ''):lower()
  if HD.INFO[name] then return name end
  if name:find('^call to arms') then return 'call to arms' end
end

local function coin(c) return (ns.coin and ns.coin(c)) or (math.floor(c / 100) .. 's') end

-- ID eventu (ForeverDB gevent) pro svatek
local function events(info)
  local D, set = DB(), {}
  local want = {}
  for _, n in ipairs(info.ev or {}) do want[n:lower()] = true end
  for id, n in pairs(D.gevent or {}) do if type(n) == 'string' and want[n:lower()] then set[id] = true end end
  return set
end
-- NPC svatku (jen behem eventu)
local function eventNpcs(evs)
  local D, out = DB(), {}
  if not next(evs) then return out end
  for npc, l in pairs(D.nevent or {}) do
    if type(l) == 'table' then for _, e in ipairs(l) do if evs[e] then out[npc] = true break end end end
  end
  return out
end
local function facOk(k) local r = R() return not (r and r.factionOk) or r.factionOk(k) end

function HD.detail(e, whenText)
  local D, x = DB(), X()
  if not (D and x) then return { { text = '|cff9aa6b8Detail potrebuje ForeverDB.|r' } }, e.name end
  local info = HD.INFO[key(e.name) or ''] or {}
  local me = R().playerPos and R().playerPos()
  local out = {}
  out[1] = { hero = true, icon = e.icon, title = '|cffffd200' .. e.name .. '|r', sub = whenText, tip = info.desc }
  if info.desc then out[#out + 1] = { text = info.desc } end
  -- co ziskat
  if info.items and #info.items > 0 then
    out[#out + 1] = { head = 'Co ziskat' }
    for _, it in ipairs(info.items) do
      if D.item[it[1]] then out[#out + 1] = x.itemRow(it[1], it[2], me) end
    end
  end
  if info.tips then
    out[#out + 1] = { head = 'Tipy' }
    for _, t in ipairs(info.tips) do out[#out + 1] = { text = t } end
  end
  -- questy: od NPC svatku + rucne doplnene, pro tvou frakci a povolani, stejny nazev jen jednou
  local npcs = eventNpcs(events(info))
  local qs, seen = {}, {}
  local function addQ(q)
    local Q = D.quest[q]
    if not Q or seen[q] then return end
    seen[q] = true
    local fl = D.qflag and D.qflag[q] or ''
    if fl:find('u') then return end
    if R().classOk and not R().classOk(q) then return end
    local ok = not D.qg[q]
    for _, k in ipairs(D.qg[q] or {}) do if facOk(k) then ok = true break end end
    if not ok then return end
    local t = Q[1] or ''
    if seen['t' .. t] then return end
    seen['t' .. t] = true
    qs[#qs + 1] = q
  end
  for q, g in pairs(D.qg) do
    for _, k in ipairs(type(g) == 'table' and g or {}) do
      local n = tonumber(tostring(k):match('^c(%d+)'))
      if n and npcs[n] then addQ(q) break end
    end
  end
  for _, q in ipairs(info.quests or {}) do addQ(q) end
  table.sort(qs, function(a, b)
    local A, B = D.quest[a], D.quest[b]
    if (A[3] or 1) ~= (B[3] or 1) then return (A[3] or 1) < (B[3] or 1) end
    return (A[1] or '') < (B[1] or '')
  end)
  if #qs > 0 then
    out[#out + 1] = { head = ('Questy (%d)'):format(#qs) }
    for _, q in ipairs(qs) do
      local r = x.qrow(q, me, ('od lvl %d'):format(D.quest[q][3] or 1))
      if r then out[#out + 1] = r end
    end
  end
  -- NPC svatku: obchodnici a zadavatele (nejblizsi spawn), stejne jmeno jen jednou
  local rows, names = {}, {}
  for n in pairs(npcs) do
    local sv = D.nsvc and D.nsvc[n] or ''
    local N = D.npc[n]
    if N and (sv:find('v') or sv:find('q')) and facOk('c' .. n) and not names[N[1]] then
      names[N[1]] = true
      local r = x.spotRow('Interface\\Icons\\' .. (sv:find('v') and 'INV_Misc_Bag_10' or 'INV_Misc_Note_01'), 'c' .. n, me,
        sv:find('v') and (N[2] or 'obchodnik') or 'zadava questy')
      r.d = r.right2 and tonumber((r.right2 or ''):match('^(%d+)')) or 1e9
      rows[#rows + 1] = r
    end
  end
  table.sort(rows, function(a, b) return a.d < b.d end)
  if #rows > 0 then
    out[#out + 1] = { head = 'NPC svatku' }
    for i = 1, math.min(#rows, 12) do out[#out + 1] = rows[i] end
  end
  -- obchod: co prodavaji NPC svatku
  local items, iseen = {}, {}
  for id, vs in pairs(D.vend or {}) do
    for _, v in ipairs(vs) do
      if npcs[v] and facOk('c' .. v) and not iseen[id] then
        local I = D.item[id]
        if I and type(I[1]) == 'string' and not I[1]:find('UNUSED') and not (D.nyi and D.nyi['i' .. id]) then
          iseen[id] = true
          local p = D.iprice and D.iprice[id] and D.iprice[id][1]
          items[#items + 1] = { id = id, name = I[1], p = p, who = D.npc[v] and D.npc[v][1] }
        end
        break
      end
    end
  end
  table.sort(items, function(a, b) return a.name < b.name end)
  if #items > 0 then
    out[#out + 1] = { head = ('Obchod (%d)'):format(#items) }
    for _, it in ipairs(items) do
      out[#out + 1] = x.itemRow(it.id, (it.who or '') .. (it.p and it.p > 0 and (' - ' .. coin(it.p)) or ''), me)
    end
  end
  if #out <= 2 and not info.desc then
    out[#out + 1] = { text = '|cff9aa6b8K tomuto svatku zatim nemame data (ForeverDB ani overene zdroje). Doplnime, az zacne.|r' }
  end
  out[#out + 1] = { text = '|cff9aa6b8Questy, NPC a obchod jsou z ForeverDB (cast dat pochazi z Classicu, WoW Forever se muze lisit). Klik = detail, pravy klik = sipka.|r' }
  return out, e.name
end
