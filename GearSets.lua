-- ClaudeMaster: gear podle specializace (dual spec). Addon pozna spec podle talentu, ke kazdemu si
-- pamatuje, co mas na sobe, a po prepnuti specu nabidne jednim klikem prehodit gear z batohu:
--  * spec uz ma ulozenou sadu -> nasadi presne ji (co je v batohu)
--  * jinak spocita nejlepsi kusy z batohu podle vah noveho specu (destro = ohen, affli = stin, tank / heal / dps...)
-- /cm sada = prehodit hned (podle aktualniho specu)
local ADDON, ns = ...
local pc, safe, safeNum, safeBool = ns.pc, ns.safe, ns.safeNum, ns.safeBool
local G = ns.Gear
if not G then return end
local GS = {}
ns.GearSets = GS

------------------------------------------------------------------------------------------
-- Spec podle talentu: vetev stromu ve hre s nejvic body (zalozne podle jmen talentu Foreveru)
------------------------------------------------------------------------------------------
-- Forever talenty po vetvich (z dumpu hry); zalozne, kdyz nejde precist strom ve hre
local TREES = {
  WARLOCK = {
    affli = { 'Wrack', 'Shadow Mastery', 'Soul Siphon', 'Siphon Life', 'Curse of Exhaustion', 'Nightfall', 'Amplify Curse', 'Pandemic', 'Fel Concentration', 'Improved Bane of Agony', 'Improved Drains', 'Improved Life Tap', 'Soul Harvest', 'Grim Reach', 'Improved Corruption', 'Suppression', 'Malevolence' },
    demo = { 'Demonic Pact', 'Master Demonologist', 'Soul Link', 'Demonic Knowledge', 'Improved Felhunter', 'Fel Domination', 'Demonic Brand', 'Decimation', 'Master Summoner', 'Demonic Energies', 'Demonic Sacrifice', 'Improved Sayaad', 'Demonic Aegis', 'Fel Vitality', 'Improved Voidwalker', 'Improved Health Funnel', 'Unholy Power', 'Demonic Embrace', 'Improved Imp' },
    destro = { 'Incinerate', 'Shadow and Flame', 'Bane of Havoc', 'Fire and Brimstone', 'Pyroclasm', 'Agonizing Flames', 'Conflagrate', 'Destructive Reach', 'Intensity', 'Ruin', 'Shadowburn', 'Molten Skin', 'Aftermath', 'Cataclysm', 'Bane', 'Improved Shadow Bolt' },
  },
  MAGE = {
    arcane = { 'Arcane Power', 'Arcane Instability', 'Arcane Mind', 'Presence of Mind', 'Arcane Resilience', 'Arcane Meditation', 'Improved Counterspell', 'Arcane Shielding', 'Arcane Blast', 'Arcane Impact', 'Arcane Geometry', 'Missile Barrage', 'Arcane Concentration', 'Magic Absorption', 'Arcane Subtlety', 'Improved Channeling', 'Wand Specialization', 'Arcane Wrath' },
    fire = { 'Combustion', 'Fire Power', 'Blast Wave', 'Critical Mass', 'Master of Elements', 'Heating Up', 'Improved Fire Ward', 'Improved Scorch', 'Burning Soul', 'Pyroblast', 'Improved Flamestrike', 'Impact', 'Flame Throwing', 'Ignite', 'Accelerant', 'Incineration', 'Improved Fire Blast' },
    frost = { 'Ice Barrier', "Winter's Chill", 'Fingers of Frost', 'Improved Cone of Cold', 'Cold Snap', 'Ice Lance', 'Shatter', 'Ice Block', 'Arctic Reach', 'Improved Blizzard', 'Frost Channeling', 'Frostbite', 'Improved Frost Nova', 'Permafrost', 'Ice Shards', 'Precision', 'Improved Frostbolt', 'Frost Warding' },
  },
  PALADIN = {
    holy = { "Light's Vigil", 'Holy Power', 'Holy Shock', 'Divine Precision', 'Divine Favor', 'Purifying Power', 'Illumination', 'Oath of Light', 'Healing Light', 'Improved Seals', 'Spiritual Focus', 'Holy Conduit', 'Reverence', 'Consecrated Ground', 'Infusion of Light', 'Divine Strength', 'Boundless Light' },
    prot = { 'Divine Intellect', "Templar's Bulwark", 'Redoubt', 'Reckoning', 'Holy Shield', 'Toughness', 'Sacred Duty', 'Improved Hammer of Justice', 'Improved Righteous Fury', 'Anticipation', "Guardian's Favor", 'Precision', 'Stoicism', 'Shield Specialization', 'Shieldsworn', 'Swift Judgement', 'Iron Creed' },
    ret = { 'Unyielding Faith', 'Unsealed Wrath', 'Vengeance', 'Repentance', 'Seal of Command', 'Two-Handed Weapon Specialization', 'Eye for an Eye', 'Pursuit of Justice', 'Sacred Arbiter', 'Sanctified Judgement', 'Vindication', 'Conviction', 'Improved Judgement', 'Benediction', 'Deflection', 'Champion of the Light', 'Turn Evil' },
  },
}
function G.treeSpec()
  local cls = ns.class
  if cls == 'SHAMAN' and ns.Shaman and ns.Shaman.spec then
    local m = { resto = 'shresto', ele = 'shele', enh = 'shenh', hybrid = 'shhybrid' }
    return ns.talentsRead and m[ns.Shaman.spec()] or nil
  end
  if cls == 'DRUID' and ns.Druid and ns.Druid.spec then
    local d = ns.Druid.spec()
    return d and ({ resto = 'resto', feral = 'feral', balance = 'balance' })[d] or nil
  end
  -- Forever: strom talentu ve hre (3 vetve vedle sebe) -> vetev s nejvic body; stejne jako radce talentu
  local BAND = { WARLOCK = { 'affli', 'demo', 'destro' }, MAGE = { 'arcane', 'fire', 'frost' }, PALADIN = { 'holy', 'prot', 'ret' } }
  if BAND[cls] and ns.talentList and ns.Talents and ns.Talents.mainBand then
    local mb = ns.Talents.mainBand()
    if mb then return BAND[cls][mb] end
  end
  -- zalozne (stare API talentu): podle jmen talentu z Classicu
  local tr = TREES[cls]
  if not (tr and ns.talentsRead and ns.talent) then return nil end
  local best, bn = nil, 0
  for k, list in pairs(tr) do
    local n = 0
    for _, t in ipairs(list) do n = n + (ns.talent(t) or 0) end
    if n > bn then best, bn = k, n end
  end
  return best
end

------------------------------------------------------------------------------------------
-- Co mam: vybaveni + batoh (vybavitelne, umis nosit, level staci)
------------------------------------------------------------------------------------------
local SLOTS = { INVTYPE_HEAD = { 1 }, INVTYPE_NECK = { 2 }, INVTYPE_SHOULDER = { 3 }, INVTYPE_BODY = { 4 }, INVTYPE_CHEST = { 5 },
  INVTYPE_ROBE = { 5 }, INVTYPE_WAIST = { 6 }, INVTYPE_LEGS = { 7 }, INVTYPE_FEET = { 8 }, INVTYPE_WRIST = { 9 },
  INVTYPE_HAND = { 10 }, INVTYPE_FINGER = { 11, 12 }, INVTYPE_TRINKET = { 13, 14 }, INVTYPE_CLOAK = { 15 },
  INVTYPE_RANGED = { 18 }, INVTYPE_RANGEDRIGHT = { 18 }, INVTYPE_THROWN = { 18 }, INVTYPE_RELIC = { 18 } }
local MH = { INVTYPE_WEAPON = true, INVTYPE_WEAPONMAINHAND = true }
local OH = { INVTYPE_WEAPONOFFHAND = true, INVTYPE_SHIELD = true, INVTYPE_HOLDABLE = true }
local function inventory()
  local items = {}
  local lvl = safeNum(UnitLevel('player')) or 60
  for slot = 1, 18 do
    local link = safe(pc(GetInventoryItemLink, 'player', slot))
    if link then
      local st = G.parse(G.tipData('inv', slot, nil, link))
      items[#items + 1] = { link = link, loc = G.equipLocOf(link), st = st, eq = slot }
    end
  end
  local getNum = (C_Container and C_Container.GetContainerNumSlots) or GetContainerNumSlots
  local getInfo = C_Container and C_Container.GetContainerItemInfo
  if getNum and getInfo then
    for bag = 0, 4 do
      for s = 1, safeNum(pc(getNum, bag)) or 0 do
        local info = pc(getInfo, bag, s)
        local link = type(info) == 'table' and safe(info.hyperlink)
        local loc = type(link) == 'string' and G.equipLocOf(link)
        if loc and loc ~= '' and loc ~= 'INVTYPE_NON_EQUIP_IGNORE' and loc ~= 'INVTYPE_BAG' and loc ~= 'INVTYPE_TABARD' then
          local st, blocked, req = G.parse(G.tipData('bag', bag, s, link))
          if st and not blocked and not (req and req > lvl) then
            items[#items + 1] = { link = link, loc = loc, st = st, bag = bag, slot = s }
          end
        end
      end
    end
  end
  return items
end
local function idOf(link) return link and tonumber(link:match('item:(%d+)')) end

-- nejlepsi sada pro vahy w: { [slot] = item }
local function bestSet(items, w)
  local out, used = {}, {}
  local function sc(it) return G.score(it.st, w) end
  local function scOH(it) return sc(it) + (G.ohAdj and G.ohAdj(it.st, w) or 0) end
  local dual = G.canDual and G.canDual() or false
  -- obycejne sloty (prsteny / trinkety: dva nejlepsi ruzne kusy)
  local by = {}
  for _, it in ipairs(items) do
    local sl = SLOTS[it.loc]
    if sl then local k = sl[1] by[k] = by[k] or {} table.insert(by[k], it) end
  end
  for k, list in pairs(by) do
    table.sort(list, function(a, b) return sc(a) > sc(b) end)
    local sl = SLOTS[list[1].loc]
    for i, s in ipairs(sl) do
      local it = list[i]
      if it and sc(it) > 0 then out[s] = it used[it] = true end
    end
    -- prsten / trinket: ponechat na svem slotu, kdyz uz tam je (zbytecne neprehazovat)
    if #sl == 2 and ((out[sl[1]] and out[sl[1]].eq == sl[2]) or (out[sl[2]] and out[sl[2]].eq == sl[1])) then
      out[sl[1]], out[sl[2]] = out[sl[2]], out[sl[1]]
    end
  end
  -- zbrane: obouruc vs. hlavni + vedlejsi ruka
  local best2h, bestMH, bestOH, bestMH2
  for _, it in ipairs(items) do
    if it.loc == 'INVTYPE_2HWEAPON' then if not best2h or sc(it) > sc(best2h) then best2h = it end
    elseif MH[it.loc] then
      if not bestMH or sc(it) > sc(bestMH) then bestMH2 = bestMH bestMH = it
      elseif not bestMH2 or sc(it) > sc(bestMH2) then bestMH2 = it end
    end
    -- offhand zbran jen s dual wieldem; DPS zbrane v offhandu se pocita napul
    if OH[it.loc] and (it.loc ~= 'INVTYPE_WEAPONOFFHAND' or dual) then
      if not bestOH or scOH(it) > scOH(bestOH) then bestOH = it end
    end
  end
  if dual and bestMH2 and bestMH2.loc == 'INVTYPE_WEAPON' and (not bestOH or scOH(bestMH2) > scOH(bestOH)) then bestOH = bestMH2 end
  local pair = (bestMH and sc(bestMH) or 0) + (bestOH and scOH(bestOH) or 0)
  if best2h and sc(best2h) >= pair then out[16] = best2h
  else out[16], out[17] = bestMH, bestOH end
  return out
end

------------------------------------------------------------------------------------------
-- Ulozene sady: db.gearSets[spec] = { [slot] = itemID }
------------------------------------------------------------------------------------------
local busy = 0   -- behem nasazovani neukladat
function GS.save(spec)
  spec = spec or G.spec()
  if not (spec and ns.db) then return end
  ns.db.gearSets = ns.db.gearSets or {}
  local set = {}
  for slot = 1, 18 do
    local link = safe(pc(GetInventoryItemLink, 'player', slot))
    set[slot] = idOf(link) or false
  end
  ns.db.gearSets[spec] = set
end
-- plan prehozeni pro spec: { {slot, link, from}, ... }
function GS.plan(spec)
  spec = spec or G.spec()
  local items = inventory()
  local w = G.weightsFor(spec, safeNum(UnitLevel('player')) or 60)
  local target = bestSet(items, w)
  local saved = ns.db and ns.db.gearSets and ns.db.gearSets[spec]
  if saved then
    -- ulozena sada ma prednost: co z ni mas (na sobe / v batohu), to se nasadi
    local taken = {}
    for slot = 1, 18 do
      local id = saved[slot]
      if id then
        local pick
        for _, it in ipairs(items) do
          if not taken[it] and idOf(it.link) == id and (it.eq == slot or not pick) then pick = it end
        end
        if pick then target[slot] = pick taken[pick] = true end
      end
    end
    -- obouruc v ulozene sade = vedlejsi ruka prazdna
    if target[16] and target[16].loc == 'INVTYPE_2HWEAPON' then target[17] = nil end
  end
  local plan = {}
  for slot = 1, 18 do
    local it = target[slot]
    if it and it.eq ~= slot then
      local cur = safe(pc(GetInventoryItemLink, 'player', slot))
      -- bez ulozene sady: jen kdyz je to opravdu lepsi (>1 %)
      local ok = true
      if not saved and cur then
        local ce
        for _, x in ipairs(items) do if x.eq == slot then ce = x end end
        if ce and G.score(it.st, w) <= G.score(ce.st, w) * 1.01 then ok = false end
      end
      if ok then plan[#plan + 1] = { slot = slot, link = it.link, old = cur } end
    end
  end
  return plan, saved ~= nil
end
local function canEquip()
  if InCombatLockdown() or (ns.inCombat and ns.inCombat()) then return false end
  if safeBool(pc(UnitIsDeadOrGhost, 'player')) then return false end
  if CursorHasItem and CursorHasItem() then return false end
  return true
end
function GS.apply(spec)
  if not canEquip() then ns.say('Gear ted prehodit nejde (boj / mrtvy / predmet na kurzoru).') return end
  spec = spec or G.spec()
  local plan = GS.plan(spec)
  if #plan == 0 then ns.toast('Gear uz odpovida specu ' .. ((G.SPECS[spec] or {}).label or spec)) return end
  busy = GetTime() + 2 + #plan * 0.4
  -- postupne (hra potrebuje chvili na kazde nasazeni); obouruc pred vedlejsi rukou
  table.sort(plan, function(a, b) return a.slot < b.slot end)
  local i = 0
  local function step()
    i = i + 1
    local p = plan[i]
    if not p then
      ns.toast(('Gear prehozen na %s (%d kusu)'):format((G.SPECS[spec] or {}).label or spec, #plan))
      if C_Timer then C_Timer.After(1, function() busy = 0 GS.save(spec) end) end
      return
    end
    if canEquip() then pcall(EquipItemByName, p.link, p.slot) end
    if C_Timer then C_Timer.After(0.35, step) else step() end
  end
  step()
end

------------------------------------------------------------------------------------------
-- Zmena specu -> nabidka (okno s tlacitkem); zmena vybaveni -> ulozit sadu specu
------------------------------------------------------------------------------------------
local lastSpec
local function offer(spec)
  if ns.db and ns.db.specGear == false then return end
  local plan, fromSaved = GS.plan(spec)
  if #plan == 0 then return end
  local label = (G.SPECS[spec] or {}).label or spec
  local names = {}
  for k, p in ipairs(plan) do if k <= 6 then names[#names + 1] = p.link end end
  if not StaticPopupDialogs then return end
  StaticPopupDialogs.CLAUDEMASTER_SPECGEAR = StaticPopupDialogs.CLAUDEMASTER_SPECGEAR or {
    text = '%s', button1 = 'Prehodit', button2 = 'Ted ne', timeout = 60, whileDead = false, hideOnEscape = true,
    OnAccept = function(self) GS.apply(self.data) end,
  }
  local txt = ('Spec: %s\nPrehodit gear z batohu (%d kusu, %s)?\n\n%s%s'):format(label, #plan,
    fromSaved and 'tvoje ulozena sada' or 'nejlepsi podle statu', table.concat(names, '\n'), #plan > 6 and '\n...' or '')
  local dlg = StaticPopup_Show and StaticPopup_Show('CLAUDEMASTER_SPECGEAR', txt)
  if dlg then dlg.data = spec end
end
local pendingSpec
local function check()
  if not ns.db then return end
  local s = G.spec()
  if not s or s == 'custom' then return end
  if lastSpec == nil then
    lastSpec = s
    -- prvni sada pro aktualni spec (kdyz jeste neni)
    if not (ns.db.gearSets and ns.db.gearSets[s]) then GS.save(s) end
    return
  end
  if s ~= lastSpec then
    lastSpec = s
    G.invalidate()
    if canEquip() then offer(s) else pendingSpec = s end
  end
end
local ev = CreateFrame('Frame')
for _, e in ipairs({ 'PLAYER_ENTERING_WORLD', 'PLAYER_TALENT_UPDATE', 'TRAIT_CONFIG_UPDATED', 'CHARACTER_POINTS_CHANGED',
  'ACTIVE_TALENT_GROUP_CHANGED', 'ACTIVE_PLAYER_SPECIALIZATION_CHANGED', 'PLAYER_EQUIPMENT_CHANGED', 'PLAYER_REGEN_ENABLED' }) do
  pcall(ev.RegisterEvent, ev, e)
end
local saveQueued = false
ev:SetScript('OnEvent', function(_, e)
  if not C_Timer then return end
  if e == 'PLAYER_EQUIPMENT_CHANGED' then
    -- rucni zmena vybaveni = nova sada pro aktualni spec (ne behem naseho prehazovani)
    if saveQueued then return end
    saveQueued = true
    C_Timer.After(2, function()
      saveQueued = false
      if GetTime() > busy and lastSpec and G.spec() == lastSpec and not InCombatLockdown() then GS.save(lastSpec) end
    end)
  elseif e == 'PLAYER_REGEN_ENABLED' then
    if pendingSpec then local s = pendingSpec pendingSpec = nil C_Timer.After(1, function() if G.spec() == s then offer(s) end end) end
  else
    -- talenty se prectou az chvili po udalosti (Core scanSoon)
    C_Timer.After(e == 'PLAYER_ENTERING_WORLD' and 6 or 2, function() pcall(check) end)
  end
end)
