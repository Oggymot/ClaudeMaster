-- ClaudeMaster: radce pro talenty.
-- Buildy pro vsechny classy (3 smery + vlastni ulozeny); ret a resto podle MythicSim (Forever); v tooltipu talentu napise, kolik bodu sem dat a proc,
-- u ostatnich proc ne a co ho zamyka (body ve vetvi, sipka). Pri volnem bodu napise do chatu, co vzit.
-- /cm talent = dalsi 3 doporucene body.
local ADDON, ns = ...
if not ns.enabled then return end
local pc, safe, safeNum, safeBool = ns.pc, ns.safe, ns.safeNum, ns.safeBool

local T = {}
ns.Talents = T

-- { jmeno, cilovy pocet bodu, proc } v poradi priority (ktery volny talent brat driv).
-- Talent, ktery ve hre neexistuje, se preskoci; cil se zkrati na max. rank talentu ve hre.
-- band = hlavni vetev (1-3 zleva), gear = vahy statu v Gear.lua, druid = spec rotace druida.
-- sim = build overeny simulatorem (MythicSim); ostatni jsou pripravene podle klasickych buildu.
local BUILDS = {
  ------------------------------------------------------------------ PALADIN
  ret = {
    class = 'PALADIN', band = 3, gear = 'ret', sim = true,
    label = 'Retribution (2H)', desc = 'Dvourucni zbran, Judgement a sealy. Nejlepsi na questovani solo.',
    trees = { 'Holy', 'Protection', 'Retribution' },
    list = {
      { 'Benediction', 5, 'Instantni kouzla (Judgement, sealy, Consecration) stoji min many - vydrzis bez piti dele.' },
      { 'Conviction', 3, '+2 % krit za bod ke vsem utokum i kouzlum.' },
      { 'Improved Judgement', 2, 'Judgement o 1 s za bod casteji - je to tvuj hlavni damage.' },
      { 'Sanctified Judgement', 3, 'Judgement ti vraci cast many.' },
      { 'Pursuit of Justice', 2, 'Rychlejsi pohyb pesky i na koni - rychlejsi questovani.' },
      { 'Vindication', 2, 'Tvoje udery oslabi utok moba - dostavas mensi rany.' },
      { 'Two-Handed Weapon Specialization', 3, 'Mas 2H zbran: +2 % damage za bod (fyzicky i holy) a mene threatu.' },
      { 'Sacred Arbiter', 1, 'Holy Strike bije vic a obnovi Judgement na cili.' },
      { 'Vengeance', 3, 'Po kritu bijes silneji (stackuje se).' },
      { 'Champion of the Light', 5, 'Kouzla (Judgement, Exorcism, sealy) sili s Intellectem.' },
      { 'Unyielding Faith', 2, 'Vetsi odolnost proti fear a disorient.' },
      { 'Divine Strength', 5, '+2 % Strength za bod = silnejsi udery.' },
      { 'Improved Seals', 5, 'Sealy a Judgement bijou o 3 % za bod vic.' },
      { 'Holy Conduit', 2, 'Levnejsi Consecration, Exorcism, Holy Wrath a Hammer of Wrath.' },
      { 'Purifying Power', 2, 'Exorcism a Holy Wrath casteji.' },
      { 'Divine Intellect', 5, '+2 % Intellect za bod: vic many a s Champion of the Light i vic damage.' },
      { 'Reverence', 1, 'Cast regenerace many bezi i pri castovani.' },
    },
    no = {
      ['Seal of Command'] = 'Addon drzi Seal of Righteousness (podle simu lepsi), Command by nepouzival.',
      ['Deflection'] = 'Parry je obrana pro tanka - ty bijes.',
      ['Eye for an Eye'] = 'Vraci jen kousek damage, kdyz te nekdo kritne - malo.',
      ['Repentance'] = 'CC na par sekund - v PvE malo platne, body jinde daji vic damage.',
      ['Turn Evil'] = 'Jen vylepseni Turn Undead.',
      ['Unsealed Wrath'] = 'Funguje jen pri stridani sealu - addon drzi jeden seal.',
      ['Holy Shock'] = 'Dobre kouzlo, ale hluboko v Holy - prisel bys o body v Retribution.',
    },
    tree = {
      'Leceni. Jako Ret odsud ber jen Divine Strength, Improved Seals, Holy Conduit, Purifying Power a Reverence.',
      'Tankovani se stitem - s 2H zbrani zbytecne (vyjimka: Divine Intellect).',
      'Tvoje hlavni vetev, ale tenhle talent ti malo pomuze.',
    },
  },
  prot = {
    class = 'PALADIN', band = 2, gear = 'prot',
    label = 'Protection (tank)', desc = 'Stit, Holy Shield, Holy Strike (Iron Creed, Shieldsworn), Righteous Fury. Tankovani v dungeonech. Podle talentu Foreveru.',
    trees = { 'Holy', 'Protection', 'Retribution' },
    list = {
      { 'Redoubt', 5, 'Po zasahu blokujes stitem casteji.' },
      { 'Precision', 3, '+hit: udery (a threat) netrefi vedle.' },
      { "Guardian's Favor", 2, 'Blessing of Protection casteji, Freedom dele.' },
      { "Templar's Bulwark", 1, 'Stit za 100 % tvych zivotu na 8 s - nouzove tlacitko.' },
      { 'Shield Specialization', 2, 'Stit pohlti o 30 % vic a blok ti vraci 4 % many.' },
      { 'Toughness', 5, '+armor z vybaveni = mensi rany.' },
      { 'Improved Righteous Fury', 3, 'S Righteous Fury dostavas o 6 % mene damage.' },
      { 'Anticipation', 5, '+20 defense: mene kritu a crushu do tebe.' },
      { 'Holy Shield', 1, 'Blok + holy damage pri kazdem bloku - hlavni tankovaci kouzlo.' },
      { 'Swift Judgement', 1, 'Dalsi Judgement s vlastnim cooldownem - vic threatu.' },
      { 'Reckoning', 5, 'Po bloku nebo kritu do tebe utok navic (threat).' },
      { 'Iron Creed', 3, 'Holy Strike +30 % threatu a s Righteous Fury -15 % damage na 6 s.' },
      { 'Shieldsworn', 1, 'Holy Strike stitem: spusti Holy Shield a blokuje i kouzla.' },
      { 'Sacred Duty', 2, 'Divine Shield, Protection a Bulwark o minutu casteji.' },
      { 'Stoicism', 2, 'Kratsi stun a charm.' },
      { 'Divine Intellect', 5, 'Vic many - tank s manou drzi aggro dele.' },
      { 'Benediction', 5, 'Levnejsi Judgement, sealy a Holy Strike (z Retribution).' },
      { 'Improved Hammer of Justice', 3, 'Hammer of Justice casteji.' },
    },
    no = {
      ['Deflection'] = 'Parry je fajn, ale body v Protection (Redoubt, Anticipation) chrani vic.',
      ['Two-Handed Weapon Specialization'] = 'Tank ma stit - 2H zbran nepouziva.',
    },
    tree = {
      'Leceni - jako tank odsud nic nepotrebujes.',
      'Tvoje hlavni vetev, ale tenhle talent tankovi malo pomuze.',
      'Damage s 2H zbrani - tank ma stit (vyjimka: Benediction).',
    },
  },
  holy = {
    class = 'PALADIN', band = 1, gear = 'holy',
    label = 'Holy (lecitel)', desc = 'Holy Light, Flash of Light, Holy Shock, Oath of Light, Light\'s Vigil. Leceni party. Podle talentu Foreveru.',
    trees = { 'Holy', 'Protection', 'Retribution' },
    list = {
      { 'Spiritual Focus', 5, 'Leceni se pri zasahu nezdrzuje.' },
      { 'Healing Light', 3, 'Holy Light, Flash of Light a Holy Shock leci o 4 % vic.' },
      { 'Reverence', 2, '30 % regenerace many i pri castovani.' },
      { 'Purifying Power', 2, 'Levnejsi Cleanse a Purify.' },
      { 'Divine Favor', 1, 'Jisty krit pristiho leceni - nouzove tlacitko.' },
      { 'Illumination', 5, 'Krit leceni ti vrati polovinu ceny kouzla.' },
      { 'Infusion of Light', 2, 'Krit Holy Shock / Flash of Light zrychli dalsi Holy Light o 1 s.' },
      { 'Oath of Light', 1, 'Prisaha na tanka: Holy Light, Flash a Holy Shock na nej leci vic.' },
      { 'Holy Shock', 1, 'Okamzite leceni (nebo damage).' },
      { 'Boundless Light', 2, 'Vic kritu Holy Shock na ostatni (mimo Oath).' },
      { 'Holy Power', 5, 'Silnejsi krity leceni.' },
      { 'Divine Precision', 1, 'Holy kouzla mene minou, kratsi silence.' },
      { "Light's Vigil", 1, 'Dalsi Holy Shock bez cooldownu vyleci celou partu.' },
      { 'Divine Intellect', 5, 'Vic many = delsi leceni bez piti (z Protection).' },
      { 'Benediction', 5, 'Levnejsi instantni kouzla - Holy Shock (z Retribution).' },
      { 'Conviction', 3, '+krit i pro leceni = vic many z Illumination (z Retribution).' },
      { 'Sacred Duty', 2, 'Divine Shield a Protection o minutu casteji (z Protection).' },
      { "Guardian's Favor", 2, 'Blessing of Protection casteji (z Protection).' },
      { 'Divine Precision', 2, 'Druhy bod.' },
      { 'Consecrated Ground', 2, 'Vic holy damage v Consecration.' },
    },
    no = {
      ['Divine Strength'] = 'Strength lecitel nepotrebuje.',
      ['Improved Seals'] = 'Sealy jsou na boj zblizka, ne na leceni.',
    },
    tree = {
      'Tvoje hlavni vetev, ale tenhle talent lecitelovi malo pomuze.',
      'Tankovani - jako lecitel odsud jen Divine Intellect, Sacred Duty a Guardian\'s Favor.',
      'Damage - jako lecitel odsud jen Benediction a Conviction.',
    },
  },
  ------------------------------------------------------------------ DRUID
  resto = {
    class = 'DRUID', band = 3, gear = 'resto', druid = 'resto', sim = true,
    label = 'Restoration (lecitel)', desc = 'HoTy, Swiftmend, Wild Growth. Leceni party. 44 bodu Restoration + 7 do Feral na rychlou kocku (kdyz neni co lecit, bojujes v kocce bez many).',
    trees = { 'Balance', 'Feral', 'Restoration' },
    list = {
      { 'Heart of the Wild', 5, 'Vic Intellectu = vic many a silnejsi leceni (v kocce navic +10 % Strength).' },
      { "Nature's Focus", 5, 'Kdyz te mob bije, leceni se tolik nezdrzuje.' },
      { 'Furor', 5, 'Kocka si po premene vrati energii, kterou mela, plus 10 energie za kazdou sekundu mimo ni - z leceni hned zpatky do boje. Zaroven odemyka Feral Swiftness.' },
      { 'Feral Swiftness', 2, '+30 % rychlost v kocce (i v dungeonech) a +4 % dodge. Proto tech 5 bodu ve Furor.' },
      { 'Reflection', 3, 'Polovina regenerace many bezi i pri castovani - mene piti.' },
      { 'Naturalist', 5, 'Healing Touch a Wild Growth o 0,5 s rychlejsi, +10 % damage (i v kocce).' },
      { 'Gift of Nature', 5, '+2 % za bod ke vsem lecenim.' },
      { 'Swiftmend', 1, 'Okamzite velke leceni (spotrebuje Rejuvenation/Regrowth) - nouzove tlacitko.' },
      { 'Improved Rejuvenation', 3, 'Rejuvenation leci vic - je to tvuj hlavni HoT.' },
      { "Nature's Swiftness", 1, 'Pristi Healing Touch / Regrowth / Wild Growth okamzite - zachrana umirajiciho.' },
      { 'Wild Growth', 1, 'Vrchol stromu: HoT na celou partu naraz.' },
      { 'Improved Regrowth', 5, 'Regrowth casteji kritne (vetsi leceni).' },
      { 'Bloom', 1, 'Leceni navic k tvym HoTum.' },
      { 'Living Spirit', 3, '+5 % Spirit za bod - rychlejsi regenerace many.' },
      { 'Natural Shapeshifter', 3, 'Premena do kocky stoji o 30 % mene many - casto prepinas mezi lecenim a kockou.' },
      { 'Tranquil Spirit', 3, 'Healing Touch a Tranquility stoji mene many (3 body; zbytek sel do kocky).' },
    },
    no = {
      ['Subtlety'] = 'Body sly do Furor + Feral Swiftness (rychla kocka). Kdyz casto strhavas aggro, vrat sem 3 body misto Tranquil Spirit a Natural Shapeshifter.',
      ['Improved Tranquility'] = 'Tranquility pouzivas zridka - body sly do rychle kocky.',
      ['Ferocity'] = 'Mene energie za Claw/Rake - jako lecitel bojujes v kocce jen obcas, Furor (energie pri prepinani) da vic.',
    },
    tree = {
      'Damage kouzla (moonkin). Jako resto lecis - tady body chybi v leceni.',
      'Medved a kocka. Jako lecitel odsud jen Furor (5) a Feral Swiftness (2) na rychlou kocku.',
      'Tenhle talent ti jako lecitel malo pomuze.',
    },
  },
  balance = {
    class = 'DRUID', band = 1, gear = 'balance', druid = 'balance',
    label = 'Balance (moonkin)', desc = 'Wrath, Starfire, Moonfire, Insect Swarm. Kouzelnik na dalku.',
    trees = { 'Balance', 'Feral', 'Restoration' },
    list = {
      { 'Starlight Wrath', 5, 'Rychlejsi Wrath i Starfire a Wrath za polovinu many.' },
      { "Nature's Reach", 2, '+4 % hit a delsi dosah - mene minuti.' },
      { 'Moonglow', 3, 'Utocna kouzla o 25 % levnejsi.' },
      { "Nature's Majesty", 2, '+krit kouzel.' },
      { 'Moon and Stars', 2, 'Silnejsi Moonfire a Starfire se neprerusuje.' },
      { 'Insect Swarm', 1, 'Dalsi DoT na cil, snizuje jeho sanci zasahnout.' },
      { 'Vengeance', 5, 'Krity kouzel bijou mnohem vic.' },
      { "Nature's Splendor", 1, 'Moonfire a Insect Swarm vydrzi dele.' },
      { "Nature's Grace", 1, 'Po kritu rychlejsi kouzla a kratsi GCD.' },
      { 'Eclipse', 3, '+20 % krit Wrath a rychlejsi Starfire.' },
      { 'Genesis', 5, 'Silnejsi DoTy (Moonfire, Insect Swarm) - doplni 30 bodu pro Moonkin.' },
      { 'Moonkin Form', 1, '+10 % damage, armor a krit pro partu.' },
      { 'Heart of the Wild', 5, '+10 % Intellect (z Restoration).' },
      { "Nature's Focus", 5, 'Kouzla se mene prerusuji pri zasahu (z Restoration).' },
      { 'Reflection', 3, 'Mana se obnovuje i pri castovani (z Restoration).' },
      { 'Improved Starfire', 2, 'Starfire obcas omraci cil.' },
      { 'Dreamstate', 5, 'Innervate na spoluhrace da manu i tobe - az nakonec.' },
    },
    no = {
      ['Improved Entangling Roots'] = 'Jen na korenky - do damage nic.',
      ['Overgrowth'] = 'Vic cilu pro Entangling Roots - zbytecne.',
    },
    tree = {
      'Tvoje hlavni vetev, ale tenhle talent ti malo pomuze.',
      'Medved a kocka - jako moonkin je nepotrebujes.',
      'Leceni - jako moonkin odsud Heart of the Wild, Nature\'s Focus a Reflection.',
    },
  },
  feral = {
    class = 'DRUID', band = 2, gear = 'feral', druid = 'feral',
    label = 'Feral (kocka / medved)', desc = 'Kocka na damage, medved na tankovani.',
    trees = { 'Balance', 'Feral', 'Restoration' },
    list = {
      { 'Ferocity', 5, 'Levnejsi Maul, Swipe, Claw, Rake - vic uderu.' },
      { 'Furor', 5, '10 rage po premene do medveda, kocka si vrati energii, kterou mela.' },
      { 'Feral Instinct', 5, 'Vic threatu v medvedovi a lepsi plizeni kocky.' },
      { 'Thick Hide', 5, 'Vic armoru - mensi rany.' },
      { 'Sharpened Claws', 3, '+krit ve forme.' },
      { 'Feral Charge', 1, 'Skok k cili a preruseni kouzla.' },
      { 'Feral Swiftness', 2, '+30 % rychlost v kocce (i v dungeonech) a +4 % dodge ve vsech formach.' },
      { 'Shredding Attacks', 2, 'Levnejsi Shred a Lacerate.' },
      { 'Predatory Strikes', 3, '+utok ve forme podle levelu.' },
      { 'Blood Frenzy', 2, 'Krit kocky = extra combo bod.' },
      { 'Savage Fury', 2, 'Silnejsi Claw, Rake, Maul, Swipe.' },
      { 'Heart of the Wild', 5, '+Strength v kocce, +Stamina v medvedovi.' },
      { 'Leader of the Pack', 1, '+krit pro celou partu.' },
      { 'Brutal Impact', 2, 'Delsi omraceni (Bash).' },
      { 'Primal Bite', 1, 'Talent Foreveru: silny uder ve forme.' },
      { 'Rend and Tear', 5, 'Silnejsi Maul a Shred na krvacejici cil.' },
      { 'Natural Instinct', 5, 'Talent Foreveru z Feral.' },
      { 'Predatory Discipline', 3, 'Talent Foreveru z Feral.' },
      { 'Natural Reaction', 3, 'Vic dodge v medvedovi.' },
      { 'Lacerate', 1, 'Krvaceni a threat v medvedovi.' },
      { 'Shifting Power', 1, 'Talent Foreveru z Feral.' },
    },
    no = {},
    tree = {
      'Kouzla na dalku - ve forme je nepouzijes.',
      'Tvoje hlavni vetev, ale tenhle talent ti malo pomuze.',
      'Leceni - jako feral odsud jen Heart of the Wild.',
    },
  },
  ------------------------------------------------------------------ MAGE
  frost = {
    class = 'MAGE', band = 3, gear = 'frost',
    label = 'Frost', desc = 'Frostbolt, Fingers of Frost + Ice Lance, Shatter s Frost Novou, Ice Barrier. Nejbezpecnejsi na questy i dungeony. Podle talentu Foreveru.',
    trees = { 'Arcane', 'Fire', 'Frost' },
    list = {
      { 'Improved Frostbolt', 5, 'Frostbolt se castuje rychleji - tvuj hlavni damage.' },
      { 'Precision', 3, '+6 % zasah vsech kouzel - mene minuti.' },
      { 'Ice Shards', 5, '+100 % damage kritu mrazivych kouzel.' },
      { 'Frostbite', 3, 'Zpomaleni obcas zmrazi cil na 5 s - Shatter a bezpeci.' },
      { 'Frost Channeling', 3, 'Mrazova kouzla o 15 % levnejsi a mene threatu.' },
      { 'Ice Lance', 1, 'Na zmrazeny cil 4x damage - s Fingers of Frost hlavni burst.' },
      { 'Permafrost', 3, 'Zpomaleni vydrzi dele a zpomali vic.' },
      { 'Shatter', 3, '+krit na zmrazene cile.' },
      { 'Arctic Reach', 2, 'Delsi dosah Frostboltu, Ice Lance a Blizzardu.' },
      { 'Ice Block', 1, 'Nouzove: imunita na 10 s.' },
      { 'Fingers of Frost', 2, 'Proc: 2 dalsi kouzla jako na zmrazeny cil (Ice Lance!).' },
      { 'Cold Snap', 1, 'Obnovi mrazive cooldowny (Nova, Ice Block, Barrier).' },
      { 'Improved Cone of Cold', 3, 'Silnejsi Cone of Cold na AoE.' },
      { "Winter's Chill", 5, 'Stacky zesili dalsi Cone of Cold (+20 % a vic spell damage).' },
      { 'Ice Barrier', 1, 'Stit + az +20 % mrazivy damage a castovani bez zdrzeni - drz ho porad.' },
      { 'Improved Frost Nova', 2, 'Frost Nova o 4 s casteji.' },
      { 'Improved Blizzard', 3, 'Blizzard zpomaluje - AoE kiting.' },
      { 'Incineration', 5, '+6 % krit Ice Lance (z Fire) - nejlepsi misto pro poslednich 5 bodu.' },
      { 'Frost Warding', 2, 'Vic armoru a odolnosti z Frost / Ice Armor.' },
    },
    no = {
      ['Improved Channeling'] = 'Plati jen na Arcane Missiles, Arcane Blast a Arcane Wrath - Frost z toho nic nema.',
      ['Wand Specialization'] = 'Wand pouzivas malo - body jinde (Incineration) daji vic damage.',
    },
    tree = {
      'Arcane - jako Frost odsud nic nepotrebujes.',
      'Ohen - jako Frost odsud jen Incineration (+krit Ice Lance).',
      'Tvoje hlavni vetev, ale tenhle talent ti malo pomuze.',
    },
  },
  frostraid = {
    class = 'MAGE', band = 3, gear = 'frost', alt = true, sim = true,
    label = 'Frost - raid', desc = 'Frost + 15 bodu v Arcane (Arcane Concentration, Missile Barrage). Build hrace Ioi - na wowsims.com/forever (frost rotace) nejvyssi DPS: 822, preset Frost Med 822, Frost Incin 810, questovaci Frost 795. Ma i Ice Block, Cold Snap a Ice Barrier.',
    trees = { 'Arcane', 'Fire', 'Frost' },
    list = {
      { 'Improved Frostbolt', 5, 'Frostbolt se castuje rychleji - tvuj hlavni damage.' },
      { 'Precision', 3, '+6 % zasah - na bossech nejdulezitejsi, dokud nemas hit cap.' },
      { 'Ice Shards', 5, '+100 % damage kritu mrazivych kouzel.' },
      { 'Frost Channeling', 3, 'Mrazova kouzla levnejsi - a hlavne body navic, aby ses dostal na 20 bodu v Frost (dalsi rada).' },
      { 'Improved Blizzard', 1, 'Cesta dal ve stromu (a zpomaleni na AoE).' },
      { 'Ice Lance', 1, 'S Fingers of Frost 4x damage.' },
      { 'Ice Block', 1, 'Nouzove: imunita na 10 s (a cesta k Ice Barrier).' },
      { 'Shatter', 3, '+krit na zmrazene cile (Fingers of Frost).' },
      { 'Improved Cone of Cold', 3, 'Silnejsi Cone of Cold.' },
      { 'Cold Snap', 1, 'Obnovi mrazive cooldowny - cesta k Ice Barrier.' },
      { 'Fingers of Frost', 2, 'Proc: 2 kouzla jako na zmrazeny cil (Ice Lance!).' },
      { "Winter's Chill", 5, 'Stacky zesili dalsi kouzla.' },
      { 'Ice Barrier', 1, 'Stit + az +20 % mrazivy damage - drz ho porad.' },
      { 'Wand Specialization', 2, 'Prvni rada Arcane - vstupenka dal.' },
      { 'Arcane Resilience', 3, 'Prvni rada Arcane - armor a cesta dal.' },
      { 'Arcane Subtlety', 2, '-odolnost cile proti tvym kouzlum.' },
      { 'Arcane Concentration', 5, 'Clearcasting: sance na dalsi kouzlo zdarma - mana na dlouhych bossech.' },
      { 'Missile Barrage', 2, 'Proc: rychle Arcane Missiles zdarma.' },
      { 'Arcane Blast', 1, 'Posledni bod v Arcane.' },
      { 'Incineration', 2, '+krit Ice Lance (z Fire).' },
    },
    no = {
      ['Frostbite'] = 'Raid: bosse zmrazit nejde - body do damage.',
      ['Permafrost'] = 'Raid: zpomalovani bosse nepotrebujes.',
      ['Improved Frost Nova'] = 'Raid: kiting nepotrebujes.',
      ['Arctic Reach'] = 'Raid: dosah navic damage neprida.',
      ['Frost Warding'] = 'Raid: obrana misto damage.',
      ['Improved Channeling'] = 'Simulator: body jinde daji vic.',
      ['Magic Absorption'] = 'Simulator: body jinde daji vic.',
    },
    tree = {
      'Arcane - pro raid odsud Subtlety, Concentration, Missile Barrage a cesta k nim.',
      'Ohen - pro raid odsud jen Incineration.',
      'Tvoje hlavni vetev, ale tenhle talent ti v raidu malo pomuze.',
    },
  },
  frostsim = {
    class = 'MAGE', band = 3, gear = 'frost', alt = true, sim = true,
    label = 'Frost - sim preset', desc = 'Preset "Frost Med" simulatoru wowsims.com/forever (18/0/33): 822 DPS, stejne jako Frost - raid. Misto Missile Barrage ma Arcane Meditation (mana).',
    trees = { 'Arcane', 'Fire', 'Frost' },
    list = {
      { 'Improved Frostbolt', 5, 'Frostbolt se castuje rychleji - tvuj hlavni damage.' },
      { 'Precision', 3, '+zasah kouzel - na bossech nejdulezitejsi.' },
      { 'Ice Shards', 5, '+100 % damage kritu mrazivych kouzel.' },
      { 'Improved Blizzard', 1, 'Cesta dal ve stromu.' },
      { 'Ice Lance', 1, 'S Fingers of Frost 4x damage.' },
      { 'Arctic Reach', 2, 'Delsi dosah.' },
      { 'Ice Block', 1, 'Nouzove: imunita na 10 s.' },
      { 'Shatter', 3, '+krit na zmrazene cile (Fingers of Frost).' },
      { 'Improved Cone of Cold', 3, 'Silnejsi Cone of Cold.' },
      { 'Cold Snap', 1, 'Obnovi mrazive cooldowny.' },
      { 'Fingers of Frost', 2, 'Proc: 2 kouzla jako na zmrazeny cil (Ice Lance!).' },
      { "Winter's Chill", 5, 'Stacky zesili dalsi kouzla.' },
      { 'Ice Barrier', 1, 'Stit + az +20 % mrazivy damage.' },
      { 'Wand Specialization', 2, 'Prvni rada Arcane.' },
      { 'Arcane Resilience', 3, 'Prvni rada Arcane.' },
      { 'Arcane Subtlety', 2, '-odolnost cile proti tvym kouzlum.' },
      { 'Magic Absorption', 2, 'Mana z odolanych kouzel.' },
      { 'Arcane Concentration', 5, 'Clearcasting: dalsi kouzlo zdarma.' },
      { 'Arcane Geometry', 1, 'Cesta k Arcane Meditation.' },
      { 'Arcane Meditation', 3, 'Regenerace many i pri castovani.' },
    },
    no = {
      ['Frostbite'] = 'Bosse zmrazit nejde - body do damage.',
      ['Permafrost'] = 'Zpomalovani bosse nepotrebujes.',
      ['Improved Frost Nova'] = 'Kiting na bossovi nepotrebujes.',
      ['Frost Channeling'] = 'Preset: mana radsi z Arcane Meditation.',
      ['Frost Warding'] = 'Obrana misto damage.',
      ['Improved Channeling'] = 'Plati jen na Arcane kouzla.',
    },
    tree = {
      'Arcane - odsud Subtlety, Concentration a Meditation.',
      'Ohen - v tomhle presetu nic.',
      'Tvoje hlavni vetev, ale tenhle talent ti na bossovi malo pomuze.',
    },
  },
  fire = {
    class = 'MAGE', band = 2, gear = 'fire',
    label = 'Fire', desc = 'Fireball, Pyroblast (Heating Up), Ignite, Fire Power, Combustion. Silny single target, stoji na kritu. Podle talentu Foreveru.',
    trees = { 'Arcane', 'Fire', 'Frost' },
    list = {
      { 'Accelerant', 5, 'Rychlejsi Fireball (i Frostfire Bolt a Arcane Wrath) - zaklad ohne.' },
      { 'Ignite', 5, 'Krit ohnem zapali cil - velka cast damage.' },
      { 'Incineration', 5, 'Vic kritu Scorch a Fire Blast = vic stacku Heating Up.' },
      { 'Improved Fire Blast', 2, 'Fire Blast casteji a na delsi vzdalenost (kazdy zasah = stack Heating Up).' },
      { 'Pyroblast', 1, 'Velky uder - s Heating Up skoro okamzity.' },
      { 'Impact', 3, 'Ohniva kouzla obcas omraci - klid pri questech.' },
      { 'Heating Up', 1, 'Krity zrychli dalsi Pyroblast az o 75 % - hlavni rotace ohne.' },
      { 'Master of Elements', 3, 'Krit vraci manu - vydrzis dele.' },
      { 'Improved Scorch', 3, 'Scorch zvysuje ohnivy damage na cili.' },
      { 'Critical Mass', 3, '+krit ohnivych kouzel.' },
      { 'Blast Wave', 1, 'AoE uder a zpomaleni kolem tebe.' },
      { 'Fire Power', 3, '+3 % ohnivy damage za kazdy tvuj ohnivy efekt na cili (az +12 %).' },
      { 'Combustion', 1, 'Krit na nekolik kouzel za sebou - burst.' },
      { 'Burning Soul', 3, 'Mene zdrzovani pri zasahu a mene threatu.' },
      { 'Flame Throwing', 2, 'Delsi dosah ohnivych kouzel.' },
      { 'Improved Flamestrike', 3, 'Flamestrike casteji kritne (AoE).' },
      { 'Improved Fire Ward', 2, 'Lepsi Fire Ward.' },
      { 'Precision', 3, '+6 % zasah vsech kouzel (z Frost) - mene minuti na bossech.' },
      { 'Frost Warding', 2, 'Vic armoru a odolnosti z Frost / Ice Armor (z Frost).' },
    },
    no = {},
    tree = {
      'Arcane - jako Fire odsud nic nepotrebujes.',
      'Tvoje hlavni vetev, ale tenhle talent ti malo pomuze.',
      'Mraz - jako Fire odsud jen Precision a Frost Warding.',
    },
  },
  fireraid = {
    class = 'MAGE', band = 2, gear = 'fire', alt = true, sim = true,
    label = 'Fire - raid', desc = 'Preset "Fire" simulatoru wowsims Forever (16/32/3): nejvyssi single target DPS maga - 942 DPS proti 868 Frost Med a 850 Frost Incin (180 s boss, preraid gear). Scorch drzi 5 stacku Fire Vulnerability, Fire Blast na CD, Pyroblast s 3 stacky Heating Up, Arcane Blast drzi stack, Missile Barrage. Raid bossove na Foreveru nemaji imunity.',
    trees = { 'Arcane', 'Fire', 'Frost' },
    list = {
      { 'Precision', 3, '+6 % zasah kouzel (z Frost) - bez hit capu na bossech nejvic damage.' },
      { 'Accelerant', 5, 'Fireball o 0.5 s rychleji - tvuj hlavni filler.' },
      { 'Incineration', 5, '+krit Scorch a Fire Blast = vic stacku Heating Up.' },
      { 'Ignite', 5, 'Krit ohnem zapali cil - velka cast damage.' },
      { 'Improved Fire Blast', 2, 'Fire Blast casteji - v raidu ho mackas na cooldown.' },
      { 'Pyroblast', 1, 'Velky uder - s 3 stacky Heating Up skoro okamzity.' },
      { 'Heating Up', 1, 'Krity Fireballu, Scorche a Fire Blastu zrychli dalsi Pyroblast (3 stacky = -75 % castu).' },
      { 'Improved Scorch', 3, 'Scorch da cili Fire Vulnerability: +3 % tvuj ohnivy damage za stack (az 5x).' },
      { 'Master of Elements', 3, 'Krit vraci manu - na dlouhem bossovi nezustanes bez many.' },
      { 'Critical Mass', 3, '+krit ohnivych kouzel.' },
      { 'Fire Power', 3, '+ohnivy damage za kazdy tvuj ohnivy efekt na cili.' },
      { 'Combustion', 1, 'Burst krit - pouzij, az ma cil 5 stacku Fire Vulnerability.' },
      { 'Improved Channeling', 5, 'Prvni rada Arcane (cesta k Arcane Concentration a Missile Barrage).' },
      { 'Arcane Subtlety', 2, 'Cil ma nizsi odolnost proti tvym kouzlum.' },
      { 'Arcane Concentration', 5, 'Clearcasting: dalsi kouzlo zdarma - mana.' },
      { 'Missile Barrage', 2, 'Proc: rychle Arcane Missiles zdarma.' },
      { 'Arcane Blast', 1, 'Drz 1 stack Arcane Blastu (+12 % Intellectu jako spell damage, 18 s).' },
      { 'Arcane Meditation', 1, 'Posledni bod: trochu regenerace many pri castovani.' },
    },
    no = {
      ['Impact'] = 'Raid: omraceni bosse nefunguje - body do damage.',
      ['Blast Wave'] = 'Raid: AoE kolem tebe na bossovi nepotrebujes.',
      ['Burning Soul'] = 'Simulator: body jinde daji vic (tank drzi aggro).',
      ['Flame Throwing'] = 'Simulator: dosah navic damage neprida.',
      ['Improved Flamestrike'] = 'Raid single target: Flamestrike nepouzivas.',
      ['Improved Fire Ward'] = 'Obrana misto damage.',
      ['Arcane Resilience'] = 'Simulator: Improved Channeling je lepsi cesta v Arcane.',
      ['Wand Specialization'] = 'Wand v raidu nepouzivas.',
    },
    tree = {
      'Arcane - pro Fire raid odsud Subtlety, Concentration, Missile Barrage, Arcane Blast a cesta k nim.',
      'Tvoje hlavni vetev, ale tenhle talent ti v raidu malo pomuze.',
      'Mraz - pro Fire raid odsud jen Precision (zasah).',
    },
  },
  arcane = {
    class = 'MAGE', band = 1, gear = 'arcane',
    label = 'Arcane', desc = 'Arcane Blast (stacky = Intellect jako damage), Arcane Wrath, Missile Barrage, Arcane Power. Roste s Intellectem, manou a kritem, arcane skoro nikdo neodola. Podle talentu Foreveru.',
    trees = { 'Arcane', 'Fire', 'Frost' },
    list = {
      { 'Improved Channeling', 5, 'Arcane Missiles, Blast a Wrath se casto nezdrzuji pri zasahu.' },
      { 'Arcane Concentration', 5, 'Clearcasting: dalsi kouzlo zdarma - Arcane Blast zere manu.' },
      { 'Missile Barrage', 2, 'Arcane Blast (40 %), Wrath, Fireball, Frostbolt: rychle Arcane Missiles zdarma.' },
      { 'Arcane Blast', 1, 'Hlavni kouzlo: kazdy stack +12 % Intellectu jako spell damage (az 4x), ale cena roste.' },
      { 'Arcane Impact', 3, '+6 % krit arcane kouzel.' },
      { 'Arcane Meditation', 3, '50 % regenerace many i pri castovani.' },
      { 'Arcane Wrath', 1, 'Strela s bonusem 5 % max. many jako spell damage.' },
      { 'Presence of Mind', 1, 'Pristi kouzlo okamzite.' },
      { 'Arcane Mind', 5, '+10 % Intellectu a +100 % damage kritu arcane kouzel - nejsilnejsi talent stromu.' },
      { 'Arcane Instability', 3, '+3 % damage a +3 % krit vsech kouzel.' },
      { 'Arcane Power', 1, '15 s: +30 % damage (a +30 % cena) - burst s Presence of Mind.' },
      { 'Arcane Subtlety', 2, 'Cil ma o 15 nizsi odolnost a mene threatu.' },
      { 'Precision', 3, '+6 % zasah vsech kouzel (z Frost).' },
      { 'Incineration', 5, '+6 % krit Arcane Blastu (i Fire Blast, Ice Lance, Scorch) (z Fire).' },
      { 'Accelerant', 5, 'Arcane Wrath (i Fireball / Frostbolt) se castuje o 0.5 s rychleji (z Fire).' },
      { 'Arcane Resilience', 3, 'Armor navic = 50 % Intellectu.' },
      { 'Magic Absorption', 2, 'Odolnosti a mana z odolanych kouzel.' },
      { 'Arcane Geometry', 1, 'Jen delsi dosah arcane kouzel.' },
      { 'Arcane Shielding', 2, 'Lepsi Mana Shield.' },
      { 'Improved Counterspell', 2, 'Counterspell i umlci.' },
      { 'Wand Specialization', 2, 'Silnejsi wand.' },
    },
    no = {},
    tree = {
      'Tvoje hlavni vetev, ale tenhle talent ti malo pomuze.',
      'Ohen - jako Arcane odsud jen Incineration (krit Arcane Blastu) a Accelerant (rychlejsi Arcane Wrath).',
      'Mraz - jako Arcane odsud jen Precision.',
    },
  },
  ------------------------------------------------------------------ WARLOCK
  destro = {
    class = 'WARLOCK', band = 3, gear = 'destro', sim = true,
    label = 'Destruction', desc = 'Incinerate, Immolate, Conflagrate, Shadowburn na cooldown (Shadow and Flame). Spocitano z talentu Foreveru.',
    trees = { 'Affliction', 'Demonology', 'Destruction' },
    -- poradi = hodnota pro DPS (spocitano z popisu talentu Foreveru, lvl 46: fire SP 139, krit 8 %);
    -- addon vzdy nabidne prvni, ktery jde koupit, takze nizsi patra se doplni sama
    list = {
      { 'Incinerate', 1, 'Hlavni kouzlo: \226\137\136+40 % damage za sekundu castu proti Searing Pain (+25 % s Immolate). Nejvetsi skok v celem stromu.' },
      { 'Bane', 5, 'Immolate a Incinerate o 0.5 s rychleji.' },
      { 'Ruin', 5, 'Krity Destruction kouzel 2x misto 1.5x.' },
      { 'Agonizing Flames', 3, '+10 % ke vsem Destruction kouzlum.' },
      { 'Shadow and Flame', 5, 'Shadowburn = +10 % ohen na 20 s a shard zpet; Conflagrate nezere Immolate. Az na 5/5 vzdy (mezitim 60-80 %).' },
      { 'Shadowburn', 1, 'Dorazeni + shard. Se Shadow and Flame 5/5 ho addon dava i na cooldown (+10 % ohen).' },
      { 'Conflagrate', 1, 'Instantni uder kazdych 10 s.' },
      { 'Fire and Brimstone', 3, 'Conflagrate +25 % krit (s Ruin = 2x).' },
      { 'Aftermath', 5, 'Uvodni uder Immolate +50 %.' },
      { 'Cataclysm', 3, 'Destruction kouzla o 10 % levnejsi - mene Life Tapu.' },
      { 'Suppression', 5, '+5 % hit (mene minuti, hlavne na vyssi moby) a -20 % threat.' },
      { 'Improved Corruption', 5, 'Corruption bez castu a +10 % - usetreny cas jde do Incinerate.' },
      { 'Improved Life Tap', 2, 'Vic many z Life Tapu.' },
      { 'Intensity', 3, 'Solo: kdyz te mob bije, cast se v 70 % nezdrzi.' },
      { 'Amplify Curse', 1, 'Bane of Agony +50 % (addon ho pouziva). Malo, ale za 1 bod.' },
      { 'Pandemic', 3, 'Krity Corruption a Agony 2x. Jen \226\137\1360.6 % celkoveho damage (DoTy krituji 8 %).' },
      { 'Bane of Havoc', 1, 'Jen na vic mobu: 15 % damage navic na druhy cil.' },
    },
    no = {
      ['Destructive Reach'] = 'Jen +20 % dosahu, damage nezvedne.',
      ['Improved Shadow Bolt'] = 'Shadow Bolt nepouzivas - Incinerate je lepsi.',
      ['Pyroclasm'] = 'Omraceni z Rain of Fire / Hellfire / Soul Fire - pro damage nic.',
      ['Molten Skin'] = 'Jen obrana (-10 % damage do tebe). Dobre, kdyz casto umiras; pro damage nic.',
      ['Improved Drains'] = 'Drain Life / Drain Soul ti damage nedelaji (Drain Life je \226\137\13655 za sekundu proti \226\137\136270 u Incinerate). Jen leceni.',
      ['Soul Siphon'] = 'Jen pro Drain kouzla - ty damage nedelaji.',
      ['Fel Concentration'] = 'Jen pro Drain kouzla.',
      ['Unholy Power'] = 'Pet dela malou cast damage - +2 % za bod je skoro nic.',
    },
    tree = {
      'Affliction - pro destro jen Suppression, Improved Corruption, Improved Life Tap (+ Amplify Curse a Pandemic, az zbydou body).',
      'Demoni - pro destro tu nic, co by zvedlo damage.',
      'Tvoje hlavni vetev, ale tenhle talent damage nezvedne.',
    },
  },
  affli = {
    class = 'WARLOCK', band = 1, gear = 'affli',
    label = 'Affliction', desc = 'DoTy na vice mobu, Drain Life, Nightfall. Malo piti, skvele na questy.',
    trees = { 'Affliction', 'Demonology', 'Destruction' },
    list = {
      { 'Improved Corruption', 5, 'Okamzita Corruption - DoT bez castu.' },
      { 'Suppression', 5, 'Mene minuti DoTu a curse.' },
      { 'Improved Life Tap', 2, 'Vic many z Life Tapu.' },
      { 'Improved Curse of Agony', 3, 'Silnejsi Agony.' },
      { 'Improved Drain Soul', 2, 'Drain Soul vraci manu.' },
      { 'Fel Concentration', 5, 'Drain kouzla se nezdrzuji.' },
      { 'Nightfall', 2, 'Proc: okamzity Shadow Bolt zdarma.' },
      { 'Grim Reach', 2, 'Delsi dosah Affliction kouzel.' },
      { 'Siphon Life', 1, 'DoT, ktery te leci.' },
      { 'Shadow Mastery', 5, '+2 % stinovy damage za bod.' },
      { 'Amplify Curse', 1, 'Silnejsi curse.' },
      { 'Curse of Exhaustion', 1, 'Zpomaleni moba - kiting.' },
      { 'Improved Drain Life', 5, 'Silnejsi Drain Life.' },
      { 'Dark Pact', 1, 'Mana z peta.' },
      { 'Demonic Embrace', 5, 'Vic Stamina (z Demonology).' },
    },
    no = {},
    tree = {
      'Tvoje hlavni vetev, ale tenhle talent ti malo pomuze.',
      'Demoni - jako Affliction odsud jen Demonic Embrace.',
      'Destruction - jako Affliction body tady chybi.',
    },
  },
  demo = {
    class = 'WARLOCK', band = 2, gear = 'demo',
    label = 'Demonology', desc = 'Silny pet (Voidwalker / Felguard), Soul Link. Nejodolnejsi solo.',
    trees = { 'Affliction', 'Demonology', 'Destruction' },
    list = {
      { 'Demonic Embrace', 5, 'Vic Stamina = vic HP pro Life Tap.' },
      { 'Fel Intellect', 5, 'Vic many tobe i petovi.' },
      { 'Improved Voidwalker', 3, 'Voidwalker vydrzi vic.' },
      { 'Fel Domination', 1, 'Rychle privolani peta v boji.' },
      { 'Fel Stamina', 5, 'Vic HP petovi.' },
      { 'Master Summoner', 2, 'Rychlejsi a levnejsi privolani.' },
      { 'Unholy Power', 5, 'Silnejsi utoky peta.' },
      { 'Improved Imp', 3, 'Silnejsi Imp.' },
      { 'Demonic Sacrifice', 1, 'Obetuj peta za silny buff.' },
      { 'Master Demonologist', 5, 'Buff podle peta.' },
      { 'Soul Link', 1, 'Cast damage jde na peta.' },
      { 'Demonic Brand', 3, 'Talent Foreveru z Demonology.' },
      { 'Improved Corruption', 5, 'Okamzita Corruption (z Affliction).' },
      { 'Improved Life Tap', 2, 'Vic many z Life Tapu (z Affliction).' },
    },
    no = {},
    tree = {
      'Affliction - jako Demo odsud jen Improved Corruption a Improved Life Tap.',
      'Tvoje hlavni vetev, ale tenhle talent ti malo pomuze.',
      'Destruction - jako Demo body tady chybi.',
    },
  },
  ------------------------------------------------------------------ SHAMAN
  -- poradi = priorita; talenty Foreveru z dumpu (popisy jen u casti -> pripravene podle klasiky)
  shhybrid = {
    class = 'SHAMAN', band = 2, gear = 'shhybrid', shaman = 'hybrid', sim = true,
    label = 'Leveling: melee + leceni',
    desc = 'Bojujes zbrani a lecis se. Intellect ti dava manu, utok (Mental Dexterity) i leceni (Mental Quickness). Spocitano z talentu Foreveru.',
    trees = { 'Elemental', 'Enhancement', 'Restoration' },
    list = {
      { 'Ancestral Knowledge', 5, '+10 % Intellect = vic many.' },
      { 'Mental Dexterity', 3, 'Attack Power = 100 % Intellectu - Intellect te posili i v boji zbrani.' },
      { 'Thundering Strikes', 5, '+5 % krit ke vsemu (kouzla i zbran).' },
      { 'Shamanistic Focus', 1, 'Shocky a Lightning Shield o 45 % levnejsi - velka uspora many.' },
      { 'Elemental Weapons', 3, 'Silnejsi imbue zbrane (Windfury +13 %, Flametongue +5 %).' },
      { 'Stormstrike', 1, 'Silny uder zbrani + dalsi Lightning Bolt / Earth Shock o 20 % silnejsi.' },
      { 'Flurry', 5, 'Po kritu rychlejsi utoky.' },
      { 'Mental Quickness', 2, 'Leceni a kouzla +30 % Intellectu - silnejsi samoleceni.' },
      { 'Tidal Focus', 5, 'Leceni o 5 % levnejsi a +5 % hit (z Restoration).' },
      { 'Improved Stormstrike', 2, 'Stormstrike obcas zapne 50 % regenerace many pri kouzleni na 15 s.' },
      { 'Spirit Weapons', 1, 'Muzes parirovat; mene threatu bez Rockbiteru.' },
      { 'Anticipation', 3, '+dodge.' },
      { 'Maelstrom Weapon', 5, 'Udery zbrani zrychli a zlevni Lightning Bolt (az 5x).' },
      { 'Rage of the Farseer', 1, '+30 % rychlost utoku na 25 s.' },
      { 'Improved Healing Wave', 5, 'Rychlejsi Healing Wave (z Restoration).' },
      { 'Toughness', 5, '+Stamina.' },
    },
    no = {
      ['Improved Ghost Wolf'] = 'Jen rychlejsi Ghost Wolf - pro boj nic.',
      ['Guardian Totems'] = 'Jen Stoneskin / Windwall totem - malo.',
      ["Earth's Grasp"] = 'Jen Stoneclaw / Earthbind totem - malo.',
    },
    tree = {
      'Elemental - kouzla na dalku; ty bojujes zbrani.',
      'Tvoje hlavni vetev, ale tenhle talent ti malo pomuze.',
      'Restoration - pro leveling odsud jen Tidal Focus a Improved Healing Wave.',
    },
  },
  shresto = {
    class = 'SHAMAN', band = 3, gear = 'shresto', shaman = 'resto', sim = true,
    label = 'Restoration (lecitel)', desc = 'Ciste leceni party (az bude level / dungeony). Spocitano z talentu Foreveru.',
    trees = { 'Elemental', 'Enhancement', 'Restoration' },
    list = {
      { 'Tidal Focus', 5, 'Leceni o 5 % levnejsi, +5 % hit.' },
      { 'Improved Healing Wave', 5, 'Rychlejsi Healing Wave.' },
      { 'Mindfulness', 3, 'Cast regenerace many bezi i pri leceni.' },
      { 'Water Shield', 1, 'Mana pri kazdem zasahu a kritu.' },
      { 'Healing Focus', 3, 'Leceni se pri zasahu v 70 % nezdrzi.' },
      { 'Healing Way', 3, 'Healing Wave leci o 33 % vic.' },
      { "Nature's Swiftness", 1, 'Pristi leceni hned.' },
      { 'Mana Tide Totem', 1, 'Mana pro celou partu.' },
      { 'Purification', 5, '+10 % leceni.' },
      { 'Riptide', 1, 'Instantni leceni + HoT, silnejsi Chain Heal.' },
      { 'Tidal Mastery', 5, '+krit leceni.' },
      { 'Restorative Totems', 5, 'Silnejsi Mana Spring a Healing Stream totem.' },
      { 'Natural Grace', 3, 'O 30 % mene threatu z kouzel - moby nejdou po lecitelovi.' },
      { 'Ancestral Knowledge', 5, '+10 % Intellect (z Enhancement).' },
    },
    no = {},
    tree = {
      'Elemental - jako lecitel tu nic.',
      'Enhancement - jako lecitel odsud jen Ancestral Knowledge.',
      'Tvoje hlavni vetev, ale tenhle talent lecitelovi malo pomuze.',
    },
  },
  shele = {
    class = 'SHAMAN', band = 1, gear = 'shele', shaman = 'ele', sim = true,
    label = 'Elemental (kouzla na dalku)', desc = 'Lightning Bolt, shocky, Chain Lightning. Hodne damage, ale zere manu.',
    trees = { 'Elemental', 'Enhancement', 'Restoration' },
    list = {
      { 'Convection', 5, 'Shocky a blesky o 10 % levnejsi.' },
      { 'Concussion', 5, 'Silnejsi Lightning Bolt, Chain Lightning a Earth Shock.' },
      { 'Elemental Alacrity', 3, 'Lightning Bolt a Chain Lightning o 0.6 s rychleji.' },
      { 'Call of Flame', 3, 'Flame Shock a ohnive totemy +15 %, Flame Shock o 9 s dele.' },
      { 'Elemental Focus', 1, '10 %: pristi kouzlo zdarma.' },
      { 'Eye of the Storm', 3, 'Blesky se pri zasahu v 70 % nezdrzi.' },
      { 'Call of Thunder', 1, '+5 % krit blesku.' },
      { 'Elemental Fury', 5, 'Krity kouzel 2x.' },
      { 'Lightning Overload', 3, '30 %: blesk navic zdarma.' },
      { 'Lightning Mastery', 1, 'Rychly Lightning Bolt a Chain Lightning bez cooldownu na 15 s.' },
      { 'Reverberation', 5, 'Kratsi cooldown shocku.' },
      { 'Elemental Reach', 2, 'Blesky o 6 yd dal.' },
      { 'Tidal Focus', 5, '+5 % hit a levnejsi leceni (z Restoration).' },
      { 'Ancestral Knowledge', 5, '+10 % Intellect (z Enhancement).' },
    },
    no = {},
    tree = {
      'Tvoje hlavni vetev, ale tenhle talent ti malo pomuze.',
      'Enhancement - pro kouzelnika odsud jen Ancestral Knowledge.',
      'Restoration - odsud jen Tidal Focus.',
    },
  },
  shenh = {
    class = 'SHAMAN', band = 2, gear = 'shenh', shaman = 'enh',
    label = 'Enhancement (melee)', desc = 'Bojovnik se zbrani: Windfury, Stormstrike, Flurry. Malo many potrebuje.',
    trees = { 'Elemental', 'Enhancement', 'Restoration' },
    list = {
      { 'Ancestral Knowledge', 5, 'Vic many.' },
      { 'Thundering Strikes', 5, '+1 % krit za bod ke vsemu.' },
      { 'Improved Lightning Shield', 3, 'Silnejsi Lightning Shield.' },
      { 'Elemental Weapons', 3, 'Silnejsi imbue zbrane (Windfury, Flametongue).' },
      { 'Shamanistic Focus', 1, 'Levnejsi shocky po kritu.' },
      { 'Flurry', 5, 'Po kritu rychlejsi utoky.' },
      { 'Anticipation', 3, '+dodge.' },
      { 'Toughness', 5, 'Vic brneni.' },
      { 'Stormstrike', 1, 'Silny uder + vic damage blesku.' },
      { 'Spirit Weapons', 1, 'Mene threatu, parry.' },
      { 'Mental Quickness', 2, 'Talent Foreveru z Enhancement.' },
      { 'Improved Stormstrike', 2, 'Silnejsi Stormstrike.' },
      { 'Maelstrom Weapon', 5, 'Melee udery zrychli a zlevni Lightning Bolt.' },
      { 'Rage of the Farseer', 1, 'Talent Foreveru z Enhancement.' },
      { "Earth's Grasp", 2, 'Silnejsi zemni totemy.' },
      { 'Mental Dexterity', 3, 'Talent Foreveru z Enhancement.' },
      { 'Convection', 5, 'Levnejsi shocky (z Elemental).' },
    },
    no = {},
    tree = {
      'Elemental - pro melee odsud jen Convection.',
      'Tvoje hlavni vetev, ale tenhle talent ti malo pomuze.',
      'Restoration - pro melee tu nic.',
    },
  },
  ------------------------------------------------------------------ HUNTER
  hbm = {
    class = 'HUNTER', band = 1, gear = 'hunter', hunter = 'bm', sim = true,
    label = 'Beast Mastery (silny pet)', desc = 'Pet tankuje a bije, ty strilis z dalky. Poradi podle popisu talentu Foreveru: nejdriv pet, ktery moby udrzi.',
    trees = { 'Beast Mastery', 'Marksmanship', 'Survival' },
    list = {
      { 'Endurance Training', 5, 'Pet +15 % HP a brneni - vydrzi tankovat dele.' },
      { 'Unleashed Fury', 5, 'Pet (i hawk) +20 % damage = vic threatu, moby zustanou na nem.' },
      { 'Bestial Swiftness', 1, 'Pet +30 % rychlost - dobehne moba driv, nez dobehne k tobe.' },
      { 'Intimidation', 1, 'Pet omraci moba na 3 s a ziska hodne threatu - zachrana, kdyz mob bezi k tobe.' },
      { 'Bestial Discipline', 2, 'Pet 2x rychleji regeneruje focus (vic Growlu a utoku) a tobe bezi 50 % regenerace many i pri strelbe.' },
      { 'Focused Fire', 2, '+2 % damage tobe i petovi.' },
      { 'Deadly Aspects', 5, 'S Aspect of the Hawk: Auto Shot obcas +30 % rychlost strelby na 12 s.' },
      { 'Ferocity', 5, 'Pet +16 % krit.' },
      { 'Spirit Bond', 2, 'Ty i pet se lecite 1 % HP kazdych 5 s - mene cekani mezi boji.' },
      { 'Improved Mend Pet', 2, 'Mend Pet o 20 % levnejsi a cisti petovi jedy, nemoci a kletby.' },
      { 'Frenzy', 5, 'Po kritu peta +30 % rychlost utoku na 8 s.' },
      { 'Bestial Wrath', 1, 'Pet +50 % damage na 18 s a nic ho nezastavi.' },
      { 'Improved Revive Pet', 2, 'Oziveni peta o 6 s rychlejsi, levnejsi a s vic HP.' },
      { 'Lethal Attacks', 5, '+5 % krit ke vsemu (z Marksmanship).' },
      { 'Efficiency', 5, 'Strely a stingy o 15 % levnejsi - mene problemu s manou (z Marksmanship).' },
      { 'Hawk Eye', 3, 'Strelba o 6 yd dal (z Marksmanship).' },
    },
    no = {
      ['Improved Aspect of the Monkey'] = 'Plati jen s Aspect of the Monkey - ty strilis s Aspect of the Hawk.',
      ['Pathfinding'] = 'Jen rychlejsi Cheetah / Pack - pro boj nic.',
      ['Summon Hawk'] = 'Sdili cooldown s Arcane Shot - skoro nic navic.',
      ['Lone Wolf'] = 'Jen bez peta - BM hraje s petem.',
    },
    tree = {
      'Tvoje hlavni vetev, ale tenhle talent ti malo pomuze.',
      'Marksmanship - pro BM odsud jen Lethal Attacks, Efficiency a Hawk Eye.',
      'Survival - pro BM tu nic.',
    },
  },
  hmm = {
    class = 'HUNTER', band = 2, gear = 'hunter', hunter = 'mm',
    label = 'Marksmanship (strelba)', desc = 'Silna strelba (Aimed Shot, Trueshot Aura), pet slabsi.',
    trees = { 'Beast Mastery', 'Marksmanship', 'Survival' },
    list = {
      { 'Lethal Attacks', 5, '+krit strelby.' }, { 'Efficiency', 5, 'Levnejsi strely.' }, { 'Hawk Eye', 3, 'Delsi dosah.' },
      { 'Improved Arcane Shot', 5, 'Arcane Shot casteji.' }, { 'Careful Aim', 5, 'Talent Foreveru z Marksmanship.' },
      { 'Improved Stings', 3, 'Silnejsi Serpent Sting.' }, { 'Mortal Shots', 5, 'Silnejsi krity strelby.' },
      { 'Trueshot Aura', 1, 'Attack Power pro celou partu.' }, { 'Rapid Killing', 2, 'Rapid Fire casteji.' },
      { 'Barrage', 3, 'Silnejsi Multi-Shot.' }, { 'Ranged Weapon Specialization', 5, '+damage strelby.' },
      { 'Scatter Shot', 1, 'Omraceni strelou.' }, { 'Sniper Shot', 1, 'Talent Foreveru.' },
      { 'Endurance Training', 5, 'Vic HP petovi (z Beast Mastery).' },
    },
    no = {},
    tree = { 'Beast Mastery - pro MM odsud jen Endurance Training.', 'Tvoje hlavni vetev, ale tenhle talent ti malo pomuze.',
      'Survival - pro MM tu nic.' },
  },
  hsv = {
    class = 'HUNTER', band = 3, gear = 'hunter', hunter = 'sv',
    label = 'Survival (pasti, melee)', desc = 'Pasti, Counterattack, vic HP. Odolny, ale slozitejsi.',
    trees = { 'Beast Mastery', 'Marksmanship', 'Survival' },
    list = {
      { 'Survivalist', 5, '+10 % HP.' }, { 'Savage Strikes', 2, '+krit melee schopnosti.' }, { 'Deflection', 5, '+parry.' },
      { 'Improved Wing Clip', 3, 'Wing Clip muze moba zastavit.' }, { 'Entrapment', 5, 'Pasti mobu znehybni.' },
      { 'Surefooted', 3, '+hit.' }, { 'Deterrence', 1, 'Obrana: +25 % dodge/parry.' }, { 'Counterattack', 1, 'Protiutok.' },
      { "Predator's Edge", 5, 'Silnejsi krity melee.' }, { 'Lightning Reflexes', 5, '+Agility.' },
      { 'Lethal Attacks', 5, '+krit strelby (z Marksmanship).' },
    },
    no = {},
    tree = { 'Beast Mastery - pro Survival tu nic.', 'Marksmanship - pro Survival odsud jen Lethal Attacks.',
      'Tvoje hlavni vetev, ale tenhle talent ti malo pomuze.' },
  },
}
T.BUILDS = BUILDS
local DEFAULT = { MAGE = 'frost', WARLOCK = 'destro', PALADIN = 'ret', DRUID = 'resto', SHAMAN = 'shhybrid', HUNTER = 'hbm' }
local ORDER = { 'frost', 'frostraid', 'frostsim', 'fire', 'fireraid', 'arcane', 'destro', 'affli', 'demo', 'ret', 'prot', 'holy', 'balance', 'feral', 'resto',
  'shhybrid', 'shresto', 'shele', 'shenh', 'hbm', 'hmm', 'hsv' }

-- vlastni build = ulozene talenty postavy (poradi: vetev s nejvic body, pak shora dolu)
function T.custom()
  local c = ns.db and ns.db.customBuild
  if type(c) ~= 'table' or type(c.list) ~= 'table' then return nil end
  local first = BUILDS[DEFAULT[ns.class] or ''] or {}
  c.class, c.no = ns.class, {}
  c.tree = { 'Neni v tvem ulozenem buildu.', 'Neni v tvem ulozenem buildu.', 'Neni v tvem ulozenem buildu.' }
  c.trees = first.trees or { '1', '2', '3' }
  return c
end
-- buildy pro moji classu (+ vlastni ulozeny)
function T.list()
  local out = {}
  for _, k in ipairs(ORDER) do if BUILDS[k].class == ns.class then out[#out + 1] = k end end
  if T.custom() then out[#out + 1] = 'custom' end
  return out
end
function T.get(k)
  if k == 'custom' then return T.custom() end
  return k and BUILDS[k]
end

-- talenty ze skenu (Core.lua): jmeno -> zaznam s nejvyssim rankem
local function byName()
  local t = {}
  for _, e in ipairs(ns.talentList or {}) do
    if e.name and (not t[e.name] or (e.rank or 0) > (t[e.name].rank or 0)) then t[e.name] = e end
  end
  return t
end
-- vetev podle sloupce (Forever: 3 stromy vedle sebe v jednom C_Traits strome)
local function band(x) x = x or 0 return x < 4000 and 1 or (x < 8000 and 2 or 3) end
local function spentIn(b)
  local n, seen = 0, {}
  for _, e in ipairs(ns.talentList or {}) do
    if band(e.x) == b and not seen[e.node] then seen[e.node] = true n = n + (e.rank or 0) end
  end
  return n
end
T.band, T.spentIn = band, spentIn

-- vetev s nejvic body (nil = zadne body)
function T.mainBand()
  local best, bn = nil, 0
  for b = 1, 3 do local n = spentIn(b) if n > bn then best, bn = b, n end end
  return best
end
-- automaticky: druid podle specu rotace, ostatni podle vetve s nejvic body, jinak vychozi
function T.autoKey()
  if ns.class == 'SHAMAN' and ns.Shaman and ns.Shaman.spec then
    local m = { hybrid = 'shhybrid', resto = 'shresto', ele = 'shele', enh = 'shenh' }
    return m[ns.Shaman.spec()] or 'shhybrid'
  end
  if ns.class == 'DRUID' and ns.Druid and ns.Druid.spec then
    local sp = ns.Druid.spec()
    if sp and BUILDS[sp] then return sp end
  end
  local mb = T.mainBand()
  -- mag s hlavne ohnem a 10+ body v Arcane = raid fire build simulatoru (16/32/3)
  if ns.class == 'MAGE' and mb == 2 and spentIn(1) >= 10 and BUILDS.fireraid then return 'fireraid' end
  if mb then
    for k, b in pairs(BUILDS) do if b.class == ns.class and b.band == mb and not b.alt then return k end end
  end
  return DEFAULT[ns.class]
end
function T.buildKey()
  local k = ns.db and ns.db.talentBuild
  if k == 'custom' and T.custom() then return 'custom' end
  if k and BUILDS[k] and BUILDS[k].class == ns.class then return k end
  return T.autoKey()
end
function T.build() return T.get(T.buildKey()) end

-- vybrat build: talenty + vahy gearu + spec druida (nil = automaticky)
function T.select(k)
  local db = ns.db
  if k ~= nil and not T.get(k) then return end
  if k == nil and ns.class == 'DRUID' then db.druidSpec = nil end   -- auto: spec znovu podle talentu
  db.talentBuild = k
  local b = T.get(k or T.autoKey())
  if ns.class == 'DRUID' and k then db.druidSpec = b and b.druid or nil end
  if ns.class == 'SHAMAN' then db.shamanSpec = (k and b and b.shaman) or nil end
  if ns.class == 'HUNTER' then db.hunterSpec = (k and b and b.hunter) or nil end
  if db.gearSpec ~= 'custom' and ns.Gear and ns.Gear.applySpec then pcall(ns.Gear.applySpec, (k and b and b.gear) or 'auto') end
end

-- ulozit soucasne talenty jako vlastni build
function T.saveCustom()
  pcall(ns.scanTalents)
  local seen, list = {}, {}
  for _, e in ipairs(ns.talentList or {}) do
    if (e.rank or 0) > 0 and e.name and not seen[e.name] then
      seen[e.name] = true
      list[#list + 1] = { e.name, e.rank, 'Ulozeno z tveho buildu.', b = band(e.x), y = e.y or 0 }
    end
  end
  if #list == 0 then return false end
  local mb = T.mainBand() or 1
  table.sort(list, function(a, b)
    if (a.b == mb) ~= (b.b == mb) then return a.b == mb end
    if a.b ~= b.b then return a.b < b.b end
    return a.y < b.y
  end)
  local out = {}
  for _, it in ipairs(list) do out[#out + 1] = { it[1], it[2], it[3] } end
  ns.db.customBuild = { label = 'Vlastni (' .. date('%d.%m.') .. ')',
    desc = ('Tvoje talenty ulozene %s (%d talentu). Kdyz prestavis talenty, addon ti je poradi znovu.'):format(date('%d.%m.%Y'), #out),
    band = mb, gear = ns.Gear and ns.Gear.spec and ns.Gear.spec() or nil, list = out }
  return true
end

local function byNameMax()
  local tl = {}
  for _, e in ipairs(ns.talentList or {}) do
    if e.name and (not tl[e.name] or (e.rank or 0) > (tl[e.name].rank or 0)) then tl[e.name] = e end
  end
  return tl
end
-- kolik bodu mam mimo build (= kolik by se predelavalo u trenera)
function T.offBuild(k)
  local b = T.get(k or T.buildKey())
  if not b then return 0 end
  local want = {}
  for _, it in ipairs(b.list) do want[it[1]] = it[2] end
  local n = 0
  for name, e in pairs(byNameMax()) do n = n + math.max(0, (e.rank or 0) - (want[name] or 0)) end
  return n
end
-- kolik bodu build chce celkem (z talentu, ktere ve hre existuji) a kolik uz mam
function T.progress(k)
  local b = T.get(k or T.buildKey())
  if not b then return 0, 0 end
  local tl, have, total = byNameMax(), 0, 0
  for _, it in ipairs(b.list) do
    local e = tl[it[1]]
    if e then
      local tgt = math.min(it[2], e.max or it[2])
      total = total + tgt
      have = have + math.min(tgt, e.rank or 0)
    end
  end
  return have, total
end

function T.freePoints()
  local cfg = ns.talentCfg
  if cfg and C_Traits and C_Traits.GetConfigInfo and C_Traits.GetTreeCurrencyInfo then
    local info = pc(C_Traits.GetConfigInfo, cfg)
    local tree = type(info) == 'table' and type(info.treeIDs) == 'table' and info.treeIDs[1]
    local cur = tree and pc(C_Traits.GetTreeCurrencyInfo, cfg, tree, false)
    if type(cur) == 'table' and type(cur[1]) == 'table' then return safeNum(cur[1].quantity) or 0 end
  end
  if UnitCharacterPoints then return safeNum(pc(UnitCharacterPoints, 'player')) or 0 end
  return 0
end

local function nodeInfo(node)
  if not (node and ns.talentCfg and C_Traits and C_Traits.GetNodeInfo) then return nil end
  local ni = pc(C_Traits.GetNodeInfo, ns.talentCfg, node)
  return type(ni) == 'table' and ni or nil
end

-- muzu ted koupit bod? true / false / nil (nevime)
local function canBuy(e)
  if T.freePoints() <= 0 then return false end   -- bez volneho bodu nic koupit nejde (API obcas tvrdi opak)
  local ni = nodeInfo(e and e.node)
  if not ni then return nil end
  local c = safeBool(ni.canPurchaseRank)
  if c ~= nil then return c end
  if C_Traits.CanPurchaseRank and e.entry then
    c = safeBool(pc(C_Traits.CanPurchaseRank, ns.talentCfg, e.node, e.entry))
    if c ~= nil then return c end
  end
  local a, m = safeBool(ni.isAvailable), safeBool(ni.meetsEdgeRequirements)
  if a == false or m == false then return false end
  return T.freePoints() > 0
end

-- proc je talent zamceny (seznam textu)
function T.lockWhy(e)
  local out = {}
  local ni = nodeInfo(e and e.node)
  if not ni then return out end
  for _, cid in ipairs(type(ni.conditionIDs) == 'table' and ni.conditionIDs or {}) do
    local ci = C_Traits.GetConditionInfo and pc(C_Traits.GetConditionInfo, ns.talentCfg, cid)
    if type(ci) == 'table' and safeBool(ci.isMet) == false then
      local need = safeNum(ci.spentAmountRequired)
      if need and need > 0 then
        out[#out + 1] = ('Potrebujes %d bodu v teto vetvi (mas %d).'):format(need, spentIn(band(e.x)))
      end
    end
  end
  if safeBool(ni.meetsEdgeRequirements) == false then
    -- ktery talent na nej ukazuje sipkou
    local seen = {}
    for _, o in ipairs(ns.talentList or {}) do
      if o.node and not seen[o.node] then
        seen[o.node] = true
        local oi = nodeInfo(o.node)
        for _, ed in ipairs(type(oi) == 'table' and type(oi.visibleEdges) == 'table' and oi.visibleEdges or {}) do
          if safeNum(ed.targetNode) == e.node and (o.rank or 0) < (o.max or 1) then
            out[#out + 1] = ('Nejdriv dej vsechny body do %s (%d/%d).'):format(o.name, o.rank or 0, o.max or 1)
          end
        end
      end
    end
  end
  if #out == 0 and T.freePoints() == 0 and (e.rank or 0) < (e.max or 1) then
    out[#out + 1] = 'Nemas volny bod (dalsi s dalsim levelem).'
  end
  return out
end

-- dalsi doporucene body: { {name, cur, target, why, can} ... }
function T.next(limit)
  local b = T.build()
  if not b then return {} end
  local tl = byName()
  local out, firstCan = {}, nil
  for _, it in ipairs(b.list) do
    local e = tl[it[1]]
    local cur = e and e.rank or 0
    local tgt = e and math.min(it[2], e.max or it[2]) or it[2]
    if e and cur < tgt then
      local can = canBuy(e)
      local r = { name = it[1], cur = cur, target = tgt, why = it[3], can = can, e = e }
      out[#out + 1] = r
      if can and not firstCan then firstCan = r end
    end
  end
  -- prvni, ktery jde koupit hned, dopredu
  if firstCan then
    for i, r in ipairs(out) do if r == firstCan then table.remove(out, i) break end end
    table.insert(out, 1, firstCan)
  end
  if limit then while #out > limit do table.remove(out) end end
  return out
end

------------------------------------------------------------------------------------------
-- Tooltip talentu
------------------------------------------------------------------------------------------
local function ownerIsTalentUI(owner)
  local f = owner
  for _ = 1, 12 do
    if not f then return false end
    local n = safe(pc(f.GetDebugName, f)) or safe(pc(f.GetName, f))
    if type(n) == 'string' and (n:find('Talent') or n:find('ClassTalent')) then return true end
    f = f.GetParent and f:GetParent() or nil
  end
  return false
end
local function nodeOfOwner(owner)
  if not owner then return nil end
  local n = owner.nodeID or (owner.GetNodeID and safeNum(pc(owner.GetNodeID, owner)))
  if not n and owner.GetNodeInfo then
    local ni = pc(owner.GetNodeInfo, owner)
    n = type(ni) == 'table' and safeNum(ni.ID)
  end
  return safeNum(n)
end

local busy = false
local function addAdvice(tt)
  if busy or not tt or tt:IsForbidden() then return end
  local b = T.build()
  if not b then return end
  local owner = tt:GetOwner()
  local node = nodeOfOwner(owner)
  local e
  if node then
    for _, x in ipairs(ns.talentList or {}) do if x.node == node then e = x break end end
  end
  if not e then
    if not ownerIsTalentUI(owner) then return end
    local fs = _G[tt:GetName() .. 'TextLeft1']
    local title = fs and safe(fs:GetText())
    if type(title) ~= 'string' then return end
    e = byName()[title]
  end
  if not e or tt.cmTalent == e.name then return end
  tt.cmTalent = e.name
  busy = true
  local rec
  for _, it in ipairs(b.list) do if it[1] == e.name then rec = it end end
  local nxt = T.next(1)[1]
  local function ic(path, s) return ('|T%s:%d:%d:0:0|t '):format(path, s or 14, s or 14) end
  local OK, NO, WAIT = 'Interface\\RAIDFRAME\\ReadyCheck-Ready', 'Interface\\RAIDFRAME\\ReadyCheck-NotReady',
    'Interface\\RAIDFRAME\\ReadyCheck-Waiting'
  local LOCK = 'Interface\\LFGFrame\\UI-LFG-ICON-LOCK'
  tt:AddLine(' ')
  tt:AddLine('|cff66ccffClaudeMaster|r |cff888888- ' .. b.label .. '|r')
  if rec then
    local cur = e.rank or 0
    local tgt = math.min(rec[2], e.max or rec[2])
    if cur >= tgt then
      tt:AddLine(ic(OK) .. ('|cff00ff00Hotovo|r  %d/%d'):format(cur, tgt))
    elseif nxt and nxt.name == e.name and nxt.can then
      tt:AddLine(ic(OK) .. ('|cff00ff00Ted tohle|r  %d/%d'):format(cur, tgt))
    else
      tt:AddLine(ic(WAIT) .. ('|cffffd200Ber|r  %d/%d'):format(cur, tgt))
    end
    local left = tgt - cur
    tt:AddLine(('|cffffffffPlan buildu: %d %s|r%s'):format(tgt, tgt == 1 and 'bod' or (tgt < 5 and 'body' or 'bodu'),
      left > 0 and ('  |cff80ff80- klikni jeste %dx|r'):format(left) or '  |cff00ff00- hotovo|r'))
    tt:AddLine('     ' .. rec[3], 0.9, 0.9, 0.9, true)
  else
    tt:AddLine('|cffffffffPlan buildu: 0 bodu|r' .. ((e.rank or 0) > 0 and ('  |cffff6060(mas %d navic)|r'):format(e.rank) or ''))
    if b.sim or b.no[e.name] then tt:AddLine(ic(NO) .. '|cffff6060Neber|r')
    else tt:AddLine(ic(WAIT) .. '|cffff9933Mimo build|r') end
    tt:AddLine('     ' .. (b.no[e.name] or b.tree[band(e.x)]), 0.8, 0.8, 0.8, true)
    if nxt then
      local tex = nxt.e and nxt.e.spellId and C_Spell and C_Spell.GetSpellTexture and safe(pc(C_Spell.GetSpellTexture, nxt.e.spellId))
      tt:AddLine(' ')
      tt:AddLine('Lepsi:  ' .. (tex and ic(tex, 16) or '') .. ('|cff80ff80%s|r  %d/%d'):format(nxt.name, nxt.cur, nxt.target))
    end
  end
  -- zamky jen kdyz dava smysl: doporuceny talent, nebo skutecny zamek (vetev / sipka)
  if (e.rank or 0) < (e.max or 1) then
    local locks = T.lockWhy(e)
    local onlyNoPoint = #locks == 1 and locks[1]:find('^Nemas volny')
    if #locks > 0 and (rec or not onlyNoPoint) then
      tt:AddLine(' ')
      for _, w in ipairs(locks) do tt:AddLine(ic(LOCK, 12) .. w, 1, 0.6, 0.3, true) end
    end
  end
  tt:Show()
  busy = false
end

if GameTooltip then
  hooksecurefunc(GameTooltip, 'Show', function(tt) pcall(addAdvice, tt) busy = false end)
  GameTooltip:HookScript('OnTooltipCleared', function(tt) tt.cmTalent = nil end)
  GameTooltip:HookScript('OnHide', function(tt) tt.cmTalent = nil end)
end

------------------------------------------------------------------------------------------
-- Chat: volny bod -> co vzit;  /cm talent
------------------------------------------------------------------------------------------
function T.say(force)
  local b = T.build()
  if not b then
    if force then ns.say('Pro tuhle postavu/spec zatim nemam doporuceny build.') end
    return
  end
  local free = T.freePoints()
  if free <= 0 and not force then return end
  local list = T.next(3)
  if #list == 0 then
    if force then ns.say('Talenty: build ' .. b.label .. ' mas cely.') end
    return
  end
  ns.say(('Talenty (%s)%s:'):format(b.label, free > 0 and (', volne body: ' .. free) or ''))
  for i, r in ipairs(list) do
    ns.say(('  %d. |cffffd200%s|r %d/%d - %s'):format(i, r.name, r.cur, r.target, r.why))
  end
end

local tf = CreateFrame('Frame')
for _, ev in ipairs({ 'PLAYER_LEVEL_UP', 'PLAYER_ENTERING_WORLD' }) do pcall(tf.RegisterEvent, tf, ev) end
local said = false
tf:SetScript('OnEvent', function(_, ev)
  if ev == 'PLAYER_ENTERING_WORLD' and said then return end
  said = true
  if C_Timer then C_Timer.After(ev == 'PLAYER_LEVEL_UP' and 3 or 8, function() pcall(T.say, false) end) end
end)

function T.cmd(arg)
  local b = arg and arg ~= '' and T.get(arg)
  if b and b.class == ns.class then T.select(arg) ns.say('Build: ' .. b.label)
  elseif arg == 'auto' then T.select(nil) ns.say('Build: automaticky (' .. T.get(T.autoKey()).label .. ')')
  elseif arg == 'uloz' or arg == 'save' then
    if T.saveCustom() then T.select('custom') ns.say('Tvoje talenty ulozeny jako vlastni build.')
    else ns.say('Nemas zadne talenty k ulozeni.') end
  elseif arg and arg ~= '' then
    ns.say('Buildy: ' .. table.concat(T.list(), ', ') .. ', auto, uloz   (nebo /cm config -> Build)')
  end
  T.say(true)
end
