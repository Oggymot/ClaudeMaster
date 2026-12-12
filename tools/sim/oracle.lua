-- Nezavisla kontrola dostupnosti itemu na WoW Forever (orakulum) pro tools/sim.lua.
-- Neopisuje logiku addonu, jen tvrda fakta o WoW Forever (zavrene raidy MC/BWL/ZG/AQ/Naxx, T1-T3 Classic sety,
-- world bossove). Kopie z tools/test_sources.lua - novy spatny item pridej do obou (CLOSEDQUEST / CLOSEDNPC).
local M = {}
local CBIT = { WARRIOR = 1, PALADIN = 2, HUNTER = 4, ROGUE = 8, PRIEST = 16, SHAMAN = 64, MAGE = 128, WARLOCK = 256, DRUID = 1024 }
function M.init(D, R, X)
  -- instance, ktere na Foreveru nejsou (map id ze spw)
  local CLOSED = { [409] = 'Molten Core', [469] = 'Blackwing Lair', [309] = "Zul'Gurub", [509] = 'AQ20', [531] = 'AQ40', [533] = 'Naxxramas' }
  -- sety, ktere na Foreveru nejsou (T1 z MC, T2, T2.5, T3, ZG a AQ sety; Forever ma vlastni T1 z tokenu)
  local CLOSEDSET = {}
  local SETWORDS = { 'Cenarion', 'Lawbringer', 'Giantstalker', 'Nightslayer', 'Prophecy', 'Earthfury', 'Arcanist', 'Felheart', 'Might',
    'Stormrage', 'Judgement', 'Dragonstalker', 'Bloodfang', 'Transcendence', 'Ten Storms', 'Netherwind', 'Nemesis', 'Wrath',
    'Genesis', 'Avenger', 'Striker', 'Deathdealer', 'Oracle', 'Stormcaller', 'Enigma', 'Doomcaller', 'Conqueror',
    'Dreamwalker', 'Redemption', 'Cryptstalker', 'Bonescythe', 'Faith', 'Earthshatter', 'Frostfire', 'Plagueheart', 'Dreadnaught',
    "Haruspex", "Freethinker", "Predator", "Madcap", "Confessor", "Augur", "Illusionist", "Demoniac", "Vindicator",
    'Symbols of Unending Life', 'Battlegear of Unyielding Strength', 'Emblems of Veiled Shadows', 'Gift of the Gathering Storm',
    'Trappings of the Unseen Path', 'Trappings of Vaulted Secrets', 'Implements of Unspoken Names', 'Finery of Infinite Wisdom',
    'Battlegear of Eternal Justice' }
  for sid, s in pairs(type(D.iset) == 'table' and D.iset or {}) do
    local n = type(s) == 'table' and s.n
    if type(n) == 'string' then
      for _, w in ipairs(SETWORDS) do
        -- PvP sety (Field Marshal's Redemption...) ano, ty na Foreveru jsou
        local pvp = n:find("Marshal's") or n:find("Commander's") or n:find("Warlord's") or n:find("General's") or n:find("Champion's") or n:find("Lieutenant") or n:find("Legionnaire") or n:find('Blood Guard')
        if n:find(w, 1, true) and not pvp and not n:find('Glory') and not n:find('Justice Batt') then
          for _, iid in ipairs(type(s.items) == 'table' and s.items or {}) do CLOSEDSET[iid] = n end
        end
      end
    end
  end
  local function spawnsOnlyClosed(npc)
    local l = D.spw and D.spw['c' .. npc]
    if type(l) ~= 'table' or #l == 0 then return nil end
    for _, e in ipairs(l) do if not CLOSED[e[1]] then return false end end
    return CLOSED[l[1][1]]
  end
  -- bossove, kteri na Foreveru nejsou (raidy MC/BWL/ZG/AQ/Naxx + world bossove, k 6. 12. 2026 zadni)
  local CLOSEDNPC = {}
  for _, n in ipairs({ 'Lucifron', 'Magmadar', 'Gehennas', 'Garr', 'Baron Geddon', 'Shazzrah', 'Sulfuron Harbinger',
    'Golemagg the Incinerator', 'Majordomo Executus', 'Ragnaros', 'Razorgore the Untamed', 'Vaelastrasz the Corrupt',
    'Broodlord Lashlayer', 'Firemaw', 'Ebonroc', 'Flamegor', 'Chromaggus', 'Nefarian', 'Hakkar', 'Bloodlord Mandokir',
    'Ossirian the Unscarred', "C'Thun", 'Ouro', "Kel'Thuzad", 'Sapphiron', 'Lord Kazzak', 'Azuregos', 'Emeriss', 'Lethon',
    'Taerar', 'Ysondre' }) do CLOSEDNPC[n] = true end
  -- questy z zavreneho obsahu (AQ, Naxx, BWL, MC)
  local CLOSEDQUEST = { ['The Fall of Ossirian'] = 1, ['The Savior of Kalimdor'] = 1, ['The Lord of Blackrock'] = 1,
    ['Rise, Thunderfury!'] = 1, ['The Path of the Conqueror'] = 1, ['The Path of the Protector'] = 1, ['The Path of the Invoker'] = 1,
    ['The Balance of Light and Shadow'] = 1, ['Glacial Wrists'] = 1, ['Glacial Vest'] = 1, ['Glacial Gloves'] = 1, ['Glacial Cloak'] = 1,
    ['Polar Tunic'] = 1, ['Polar Gloves'] = 1, ['Polar Bracers'] = 1, ['Icy Scale Gauntlets'] = 1, ['Icy Scale Breastplate'] = 1,
    ['Icy Scale Bracers'] = 1, ['Icebane Gauntlets'] = 1, ['Icebane Bracers'] = 1, ['Icebane Breastplate'] = 1,
    ['The Nightmare Manifests'] = 1, ['The Wrath of Neptulon'] = 1, ['The Only Prescription'] = 1,
    ['Signet of the Dukes'] = 1, ['Scepter of the Council'] = 1, ['Abyssal Contacts'] = 1 }
  local AVNPC = { ['Ivus the Forest Lord'] = 1, ['Lokholar the Ice Lord'] = 1 }
  for _, n in ipairs({ 'Lumbering Horror', 'Spirit of the Damned', 'Bone Witch', 'Scorn', 'Qiraji Captain', "Qiraji Captain Ka'ark",
    'Qiraji Lieutenant', 'Qiraji Lieutenant Jo-rel', 'Qiraji Lieutenant General', 'Qiraji Officer', 'Qiraji Officer Zod',
    'Eroded Anubisath Warbringer' }) do CLOSEDNPC[n] = true end
  -- aspon jeden zdroj, o kterem nezavisle vime, ze na Foreveru je
  local function evidence(id)
    if D.vend and D.vend[id] then return 'vendor' end
    if R.fdjLoot()[id] then return 'DJ' end
    if X.craftIndex()[id] then return 'craft' end
    local dl = D.drop[id]
    local nospawn = 0
    for j = 1, #(dl or {}) - 1, 2 do
      local n = D.npc[dl[j]]
      if n and AVNPC[n[1]] then return 'drop (Alterac Valley)' end
      -- world drop: aspon 3 mobove, kteri nejsou v zavrenem obsahu (sance 0 = neznama)
      if spawnsOnlyClosed(dl[j]) ~= false or (D.spm and D.spm['c' .. dl[j]]) then if not (n and CLOSEDNPC[n[1]]) then nospawn = nospawn + 1 end end
    end
    if nospawn >= 3 then return 'drop (world drop)' end
    for j = 1, #(dl or {}) - 1, 2 do
      local n = D.npc[dl[j]]
      if (dl[j + 1] or 0) > 0 and not (n and CLOSEDNPC[n[1]]) and spawnsOnlyClosed(dl[j]) == false then return 'drop' end
      if (dl[j + 1] or 0) > 0 and not (n and CLOSEDNPC[n[1]]) and D.spm and D.spm['c' .. dl[j]] then return 'drop' end
    end
    local ol = D.odrop and D.odrop[id]
    for j = 1, #(ol or {}) - 1, 2 do
      local l = D.spw and D.spw['o' .. ol[j]]
      if type(l) == 'table' then for _, e in ipairs(l) do if not CLOSED[e[1]] then return 'objekt' end end end
    end
    for _, q in ipairs(D.rew and D.rew[id] or {}) do
      local qi = D.quest[q]
      if qi and not CLOSEDQUEST[qi[1]] and not (D.qgone and D.qgone[q]) and not (D.qnoclient and D.qnoclient[q]) then return 'quest' end
    end
    return nil
  end
  -- proc item NEJDE ziskat (nil = v poradku / nevime)
  local function whyNot(id, cls)
    if CLOSEDSET[id] then return 'set ' .. CLOSEDSET[id] .. ' (na Foreveru neni)' end
    local it = D.item[id]
    local m = it and tonumber(it[9])
    if m and m > 0 and m ~= 32767 and math.floor(m / CBIT[cls]) % 2 == 0 then return 'jina trida (allowableClass ' .. m .. ')' end
    if D.nyi and D.nyi['i' .. id] then return 'nyi: nikdy implementovano na Foreveru' end
    if not evidence(id) then return 'zadny overitelne dostupny zdroj' end
    return nil
  end
  -- popis zdroju itemu (pro rucni kontrolu)
  local function sources(id)
    local p = {}
    local dl = D.drop[id]
    if dl then
      local s = {}
      for j = 1, math.min(#dl - 1, 6), 2 do
        local n = D.npc[dl[j]]
        local cl = spawnsOnlyClosed(dl[j])
        s[#s + 1] = ('%s%s %.1f%%'):format(n and n[1] or ('npc ' .. dl[j]), cl and (' [' .. cl .. ']') or '', (dl[j + 1] or 0) / 100)
      end
      p[#p + 1] = 'drop: ' .. table.concat(s, ', ') .. (#dl > 6 and ' ...' or '')
    end
    if D.rew and D.rew[id] then
      local s = {}
      for _, q in ipairs(D.rew[id]) do
        local qi = D.quest[q]
        s[#s + 1] = (qi and qi[1] or ('q' .. q)) .. ((D.qgone and D.qgone[q]) and ' [qgone]' or '') .. ((D.qnoclient and D.qnoclient[q]) and ' [qnoclient]' or '')
      end
      p[#p + 1] = 'quest: ' .. table.concat(s, ', ')
    end
    if D.vend and D.vend[id] then p[#p + 1] = 'vendor' end
    if D.odrop and D.odrop[id] then p[#p + 1] = 'objekt' end
    local fe = R.fdjLoot()[id]
    if fe then p[#p + 1] = 'DJ: ' .. (fe.boss or '?') .. ' / ' .. (fe.dungeon or '?') .. (fe.token and (' token ' .. fe.token) or '') end
    local c = X.craftIndex()[id]
    if c then p[#p + 1] = 'craft ' .. c.prof .. ' recept ' .. (c.pat and (c.pat .. ' ' .. c.psrc) or 'trener') end
    return table.concat(p, ' | ')
  end
  M.whyNot, M.sources, M.evidence, M.CLOSEDSET = whyNot, sources, evidence, CLOSEDSET
end
return M
