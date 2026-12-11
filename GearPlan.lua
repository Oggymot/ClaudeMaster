-- ClaudeMaster: planovani vybavy (Pruzkumnik > Vybava).
--  * Porovnat: prozkoumat jineho hrace (inspect) a porovnat jeho vybavu s tvou - kazdy slot: o kolik by ti jeho item
--    pomohl a kde ho ziskat (quest, drop, boss, vendor, craft, aukce u BoE).
--  * Sety: sety, ktere muzes nosit (z ForeverDB + co mas u sebe), kolik kusu mas, bonusy, odkud chybejici kusy,
--    a nejlepsi kombinace (napr. 4 kusy jednoho + 2 kusy druheho setu) podle vah gearu.
local ADDON, ns = ...
if not ns.enabled then return end
local pc, safe, safeNum, safeBool = ns.pc, ns.safe, ns.safeNum, ns.safeBool

local GP = {}
ns.GearPlan = GP

local function X() return ns.Explore end
local function R() return ns.Route end
local function D() return R() and R().DB() end
local function lvl() return safeNum(pc(UnitLevel, 'player')) or 1 end
local function coin(c) return (ns.coin and ns.coin(c)) or (math.floor(c / 10000) .. 'g') end
local function pctText(p)
  if not p then return '|cff9aa6b8?|r' end
  local v = math.floor(p * 100 + 0.5)
  if v > 0 then return ('|cff40ff60+%d %%|r'):format(v) end
  if v < 0 then return ('|cffff6060%d %%|r'):format(v) end
  return '|cff9aa6b8= 0 %|r'
end

local SLOTCZ = { [1] = 'Hlava', [2] = 'Krk', [3] = 'Ramena', [15] = 'Plast', [5] = 'Hrud', [9] = 'Zapesti', [10] = 'Ruce',
  [6] = 'Pas', [7] = 'Nohy', [8] = 'Boty', [11] = 'Prsten 1', [12] = 'Prsten 2', [13] = 'Trinket 1', [14] = 'Trinket 2',
  [16] = 'Zbran', [17] = 'Offhand', [18] = 'Dalkova' }
local SLOTS = { 1, 2, 3, 15, 5, 9, 10, 6, 7, 8, 11, 12, 13, 14, 16, 17, 18 }
GP.SLOTCZ = SLOTCZ

local function idOf(link) return type(link) == 'string' and tonumber(link:match('item:(%d+)')) or nil end
local function nameOf(link)
  local col, nm = link:match('|c(%x%x%x%x%x%x%x%x).-%[(.-)%]')
  if nm then return ('|c%s%s|r'):format(col, nm) end
  return link
end
local function tip(id, link)
  if link then return pc(C_TooltipInfo.GetHyperlink, link) end
  return pc(C_TooltipInfo.GetItemByID, id)
end
local function request(id)
  if id and C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
end

------------------------------------------------------------------------------------------
-- Zdroj itemu: text (+ aukce u BoE), druh a pozice pro sipku
------------------------------------------------------------------------------------------
function GP.source(id, fl)
  local src, kind, who
  if D() and X() and X().srcOf and D().item then
    local ok, a, b, c = pcall(X().srcOf, id)
    if ok then src, kind, who = a, b, c end
  end
  local boe = fl and fl.boe
  if boe == nil then boe = safeNum(select(14, pc(GetItemInfo, id))) == 2 end
  local parts = {}
  if boe then
    local ah = ns.Craft and ns.Craft.ahPrice and ns.Craft.ahPrice(id)
    parts[#parts + 1] = ah and ('|cff66ccffaukce ~%s|r'):format(coin(ah)) or '|cff66ccffaukce (BoE)|r'
  end
  if src then parts[#parts + 1] = src end
  if #parts == 0 then
    parts[1] = D() and '|cff9aa6b8zdroj neznamy (novy obsah / raid?)|r' or '|cff9aa6b8zdroj: potrebuje ForeverDB|r'
  end
  return table.concat(parts, ' / '), kind, who
end
-- pozice zdroje pro sipku (stejne jako Seznam prani)
function GP.spot(kind, who, id)
  local Dx, Xx = D(), X()
  if not (Dx and Xx and kind) then return nil end
  local me = R().playerPos()
  if kind == 'q' then
    local qg = Dx.qg[who] and Dx.qg[who][1]
    if qg then return Xx.firstSpot(qg, me) end
  elseif kind == 'f' then
    local _, ep = Xx.fdjSrc(id)
    return ep, ep and me and R().dist(me, ep.w)
  elseif kind == 'v' or kind == 'd' then
    return Xx.firstSpot('c' .. who, me)
  end
end
local function openItem(id)
  local Dx = D()
  if Dx and Dx.item and Dx.item[id] and X() and X().item then return function() return X().item(id) end end
end

------------------------------------------------------------------------------------------
-- Inspect jineho hrace: odkladam si jeho vybavu (db.inspected), porovnani kdykoli pozdeji
------------------------------------------------------------------------------------------
local pending
local ev = CreateFrame('Frame')
ev:RegisterEvent('INSPECT_READY')
local function finish(tries)
  local p = pending
  if not p then return end
  local eq, missing = {}, 0
  for _, s in ipairs(SLOTS) do
    local link = safe(pc(GetInventoryItemLink, p.unit, s))
    if type(link) == 'string' then eq[s] = link request(idOf(link))
    elseif safeNum(pc(GetInventoryItemID, p.unit, s)) then missing = missing + 1 end
  end
  if missing > 0 and tries < 4 then C_Timer.After(0.5, function() finish(tries + 1) end) return end
  pending = nil
  local db = ns.db
  db.inspected = db.inspected or {}
  db.inspected[p.name] = { name = p.name, class = p.class, level = p.level, at = time(), eq = eq }
  -- nejvys 15 hracu (nejstarsi pryc)
  local keys = {}
  for k in pairs(db.inspected) do keys[#keys + 1] = k end
  if #keys > 15 then
    table.sort(keys, function(a, b) return (db.inspected[a].at or 0) > (db.inspected[b].at or 0) end)
    for i = 16, #keys do db.inspected[keys[i]] = nil end
  end
  if not (InspectFrame and InspectFrame:IsShown()) and ClearInspectPlayer then pcall(ClearInspectPlayer) end
  ns.say(('Vybava %s ulozena - porovnani v Pruzkumniku (Vybava > Porovnat).'):format(p.name))
  C_Timer.After(0.6, function()
    if ns.Options and ns.Options.toggle and ns.Options.exploreShow then
      ns.Options.toggle('explore')
      ns.Options.exploreShow(GP.compareList(p.name), 'Porovnani: ' .. p.name)
    end
  end)
end
ev:SetScript('OnEvent', function(_, _, guid)
  if pending and (not guid or safe(guid) == pending.guid) then C_Timer.After(0.3, function() finish(0) end) end
end)

function GP.busy() return pending ~= nil end
function GP.inspect(unit)
  unit = unit or 'target'
  if safeBool(pc(UnitIsPlayer, unit)) ~= true then ns.say('Zamer hrace, jehoz vybavu chces porovnat.') return end
  if safeBool(pc(UnitIsUnit, unit, 'player')) == true then ns.say('To jsi ty :)') return end
  if InCombatLockdown() then ns.say('V boji inspect nejde.') return end
  if CanInspect and safeBool(pc(CanInspect, unit)) == false then ns.say('Tohoto hrace nejde prozkoumat.') return end
  if CheckInteractDistance and safeBool(pc(CheckInteractDistance, unit, 1)) == false then
    ns.say('Hrac je moc daleko - jdi bliz (inspect funguje asi do 28 yd).') return
  end
  local _, cls = pc(UnitClass, unit)
  pending = { unit = unit, guid = safe(pc(UnitGUID, unit)), name = safe(pc(GetUnitName, unit, true)) or '?',
    class = safe(cls), level = safeNum(pc(UnitLevel, unit)) }
  pc(NotifyInspect, unit)
  ns.say('Prozkoumavam ' .. pending.name .. '...')
  C_Timer.After(3, function() if pending and pending.name then finish(4) end end)
end

local CLASSCOL = { MAGE = '3fc7eb', WARLOCK = '8788ee', PALADIN = 'f48cba', DRUID = 'ff7c0a', SHAMAN = '0070dd',
  HUNTER = 'aad372', WARRIOR = 'c69b6d', ROGUE = 'fff468', PRIEST = 'ffffff' }
local CLASSICON = { MAGE = 'Interface\\Icons\\Spell_Frost_FrostBolt02', WARLOCK = 'Interface\\Icons\\Spell_Shadow_DeathCoil',
  PALADIN = 'Interface\\Icons\\Spell_Holy_HolyBolt', DRUID = 'Interface\\Icons\\Ability_Druid_Maul',
  SHAMAN = 'Interface\\Icons\\Spell_Nature_BloodLust', HUNTER = 'Interface\\Icons\\INV_Weapon_Bow_07',
  WARRIOR = 'Interface\\Icons\\INV_Sword_27', ROGUE = 'Interface\\Icons\\INV_ThrowingKnife_04', PRIEST = 'Interface\\Icons\\INV_Staff_30' }
local function ago(t)
  local s = time() - (t or 0)
  if s < 3600 then return math.floor(s / 60) .. ' min' end
  if s < 86400 then return math.floor(s / 3600) .. ' h' end
  return math.floor(s / 86400) .. ' d'
end

-- porovnani ulozeneho hrace se mnou
function GP.compareList(name)
  local rec = ns.db.inspected and ns.db.inspected[name]
  if not rec then return { { text = '|cff9aa6b8Tohoto hrace nemam ulozeneho.|r' } } end
  local G = ns.Gear
  local out = {}
  out[1] = { hero = true, icon = CLASSICON[rec.class or ''] or 'Interface\\Icons\\INV_Misc_QuestionMark',
    title = ('|cff%s%s|r'):format(CLASSCOL[rec.class or ''] or 'ffffff', rec.name),
    sub = ('Level %s, prozkoumano pred %s. Procenta = o kolik by ti jeho item zlepsil tvuj slot (podle tvych vah gearu).')
      :format(rec.level or '?', ago(rec.at)) }
  if not (G and G.parse and G.compare and C_TooltipInfo) then
    out[2] = { text = '|cff9aa6b8Hodnoceni gearu neni k dispozici.|r' } return out
  end
  local myEq = G.equipped()
  local ups, rest, same = {}, {}, 0
  local L = lvl()
  for _, s in ipairs(SLOTS) do
    local link = rec.eq and rec.eq[s]
    if link then
      local id = idOf(link)
      local st, blocked, req, fl = G.parse(tip(id, link))
      local mine = myEq[s]
      local isSame = mine and idOf(mine.link) == id
      local pct
      if st and not blocked and not isSame then pct = safeNum(pc(G.compare, link, st)) end
      local src, kind, who = GP.source(id, fl)
      local p, d = GP.spot(kind, who, id)
      local note = ''
      if blocked then note = ' |cffff5555(neumis nosit)|r' elseif req and req > L then note = (' |cffff8855od lvl %d|r'):format(req) end
      local row = { icon = (X() and X().itemIcon(id)), title = SLOTCZ[s] .. ': ' .. nameOf(link) .. note,
        sub = isSame and '|cff9aa6b8mate stejny item|r' or src,
        right = isSame and '|cff9aa6b8stejne|r' or (blocked and '|cff9aa6b8-|r' or pctText(pct)),
        right2 = d and (math.floor(d + 0.5) .. ' yd') or '',
        tip = 'Ty: ' .. (mine and nameOf(mine.link) or '|cff9aa6b8nic|r') .. '\nZdroj: ' .. src,
        link = link, p = p, open = openItem(id), pct = pct }
      if isSame then same = same + 1 rest[#rest + 1] = row
      elseif pct and pct > 0.005 and not blocked then ups[#ups + 1] = row
      else rest[#rest + 1] = row end
    end
  end
  table.sort(ups, function(a, b) return a.pct > b.pct end)
  if #ups > 0 then
    out[#out + 1] = { head = ('Vylepseni pro tebe (%d)'):format(#ups) }
    for _, r in ipairs(ups) do out[#out + 1] = r end
  else
    out[#out + 1] = { text = '|cff40ff60Nic z jeho vybavy by ti nepomohlo - mas lepsi nebo stejne.|r' }
  end
  if #rest > 0 then
    out[#out + 1] = { head = 'Ostatni sloty' .. (same > 0 and (' (%d stejnych)'):format(same) or '') }
    for _, r in ipairs(rest) do out[#out + 1] = r end
  end
  return out
end

-- Vybava > Porovnat: prozkoumat cil + ulozeni hraci
function GP.compareView()
  local out = {}
  local tn = safeBool(pc(UnitIsPlayer, 'target')) == true and safe(pc(GetUnitName, 'target', true))
  out[#out + 1] = { hero = true, icon = 'Interface\\Icons\\INV_Misc_Spyglass_02',
    title = tn and ('Prozkoumat: ' .. tn) or 'Prozkoumat hrace',
    sub = tn and 'Klik = nacist jeho vybavu a porovnat s tvou (musis byt do ~28 yd).'
      or 'Zamer hrace (do ~28 yd) a klikni sem - nebo /cm porovnej.',
    run = function() GP.inspect('target') end }
  local list = {}
  for _, r in pairs(ns.db.inspected or {}) do list[#list + 1] = r end
  table.sort(list, function(a, b) return (a.at or 0) > (b.at or 0) end)
  if #list > 0 then
    out[#out + 1] = { head = 'Ulozeni hraci' }
    for _, r in ipairs(list) do
      local n = 0
      for _ in pairs(r.eq or {}) do n = n + 1 end
      out[#out + 1] = { icon = CLASSICON[r.class or ''] or 'Interface\\Icons\\INV_Misc_QuestionMark',
        title = ('|cff%s%s|r'):format(CLASSCOL[r.class or ''] or 'ffffff', r.name),
        sub = ('level %s, %d itemu'):format(r.level or '?', n), right2 = 'pred ' .. ago(r.at),
        open = function() return GP.compareList(r.name), 'Porovnani: ' .. r.name end }
    end
  end
  return out
end

------------------------------------------------------------------------------------------
-- Sety
------------------------------------------------------------------------------------------
-- jmena kusu setu z tooltipu (radky odsazene pod "Jmeno setu (k/n)")
local function setPieces(data)
  local names, inSet, sname, n = {}, false, nil, 0
  for _, l in ipairs(type(data) == 'table' and data.lines or {}) do
    local t = safe(l.leftText)
    if type(t) == 'string' then
      if not inSet then
        local a, _, c = t:match('^(.-) %((%d+)/(%d+)%)$')
        if a and tonumber(c) and tonumber(c) >= 2 then inSet, sname, n = true, a, tonumber(c) end
      elseif #names < n and t:match('^%s+%S') then
        names[#names + 1] = (t:gsub('^%s+', ''))
      else break end
    end
  end
  return sname, names
end
local setJob
-- dungeonove tier sety: T0 (Dungeon Set 1, dropy ve Scholo / Strat / UBRS) a T0.5 (Dungeon Set 2, retez questu od
-- Deliany (Ironforge) / Mokvara (Orgrimmar); ve Foreveru si u kazdeho kusu vybiras verzi podle specu)
local TIER = {
  MAGE = { "Magister's", "Sorcerer's" }, WARLOCK = { 'Dreadmist', 'Deathmist' }, PALADIN = { 'Lightforge', 'Soulforge' },
  DRUID = { 'Wildheart', 'Feralheart' }, SHAMAN = { 'of Elements', 'of The Five Thunders' }, HUNTER = { "Beaststalker's", "Beastmaster's" },
  PRIEST = { 'Devout', 'Virtuous' }, ROGUE = { 'Shadowcraft', 'Darkmantle' }, WARRIOR = { 'of Valor', 'of Heroism' },
}
GP.TIER = TIER
local function tierOf(name)
  local t = TIER[ns.class or ''] or {}
  if type(name) ~= 'string' then return nil end
  for i, pre in ipairs(t) do
    if name:sub(1, #pre + 1) == pre .. ' ' or (pre:sub(1, 3) == 'of ' and name:sub(-#pre) == pre) then return i end
  end
end
-- prvni quest retezu T0.5 (An Earnest Proposition) pro moji classu
local function t05Quest()
  local Dx = D()
  if not (Dx and Dx.quest) then return nil end
  local best
  for qid, q in pairs(Dx.quest) do
    if q[1] == 'An Earnest Proposition' and (not R().classOk or R().classOk(qid)) then
      if not best or (R().questClass and R().questClass(qid)) then best = qid end
    end
  end
  return best
end
-- vysledek: { name = { name, n, b (bonusy), pieces = { {id, name, slot, delta, pct, src, own} } } }
function GP.sets(done)
  local G = ns.Gear
  if not (G and G.parse and G.compare and G.equipped and C_TooltipInfo) then
    return { { text = '|cff9aa6b8Hodnoceni gearu neni k dispozici.|r' } }
  end
  local L = lvl()
  local cands, seen = {}, {}
  local function add(id) if id and not seen[id] then seen[id] = true cands[#cands + 1] = id request(id) end end
  -- co mam na sobe a v batozich
  for s = 1, 18 do add(safeNum(pc(GetInventoryItemID, 'player', s))) end
  local nb = (C_Container and C_Container.GetContainerNumSlots) or GetContainerNumSlots
  local gid = (C_Container and C_Container.GetContainerItemID) or GetContainerItemID
  for b = 0, 4 do
    for sl = 1, safeNum(pc(nb, b)) or 0 do add(safeNum(pc(gid, b, sl))) end
  end
  -- ForeverDB: modre a fialove kusy brneni / zbrani pro tvuj level (sety jsou hlavne 50+)
  local Dx = D()
  if Dx and Dx.item then
    for id, it in pairs(Dx.item) do
      local q, req, cls = it[2], it[3], it[5]
      if (q or 0) >= 3 and (q or 0) <= 5 and (cls == 4 or cls == 2) and req and req >= math.min(L - 15, 45) and req <= L + 8 then add(id)
      elseif (q or 0) >= 3 and cls == 4 and tierOf(it[1]) then add(id) end   -- T0 / T0.5 (T0.5 ma req 0)
    end
  end
  if setJob then setJob.cancel = true end
  local job = { cancel = false }
  setJob = job
  local sets, i = {}, 0
  local miss, retried = {}, false
  local step2
  -- 1) setID z GetItemInfo (rychle), tooltip jen u kusu ze setu
  local function step()
    if job.cancel then return end
    local n = 0
    while i < #cands and n < 60 do
      i, n = i + 1, n + 1
      local id = cands[i]
      local nm0, _, _, _, _, _, _, _, _, _, _, _, _, _, _, setID = pc(GetItemInfo, id)
      setID = safeNum(setID)
      if not nm0 and not retried then miss[#miss + 1] = id end
      if setID and setID > 0 then
        local s = sets[setID] or { id = setID, ids = {} }
        sets[setID] = s
        s.ids[#s.ids + 1] = id
      end
    end
    if i < #cands then C_Timer.After(0.05, step) return end
    -- itemy, ktere hra jeste nemela nactene: jednou znovu za 2 s
    if #miss > 0 and not retried then
      retried, cands, i = true, miss, 0
      C_Timer.After(2, step)
      return
    end
    step2()
  end
  -- 2) tooltipy kusu: jmeno setu, bonusy, hodnoceni
  function step2()
    if job.cancel then return end
    local myEq = G.equipped()
    local total = 0
    for _, e in pairs(myEq) do total = total + (e.score or 0) end
    if total <= 0 then total = 1 end
    local res = {}
    for _, s in pairs(sets) do
      local ok = true
      local pieces, byName = {}, {}
      for _, id in ipairs(s.ids) do
        local data = tip(id)
        local st, blocked, req, fl = G.parse(data)
        if blocked then ok = false break end
        if st and fl and fl.set then
          s.name, s.n, s.b = fl.set.name, fl.set.n, fl.set.b
          if not s.names then local _, nm = setPieces(data) s.names = nm end
          local link = 'item:' .. id
          local pct, _, slot, new, old = pc(G.compare, link, st)
          pct, new, old = safeNum(pct), safeNum(new), safeNum(old)
          local nm = safe(pc(GetItemInfo, id)) or (Dx and Dx.item[id] and Dx.item[id][1]) or ('item ' .. id)
          local src, kind, who = GP.source(id, fl)
          local own = (safeNum(pc(GetItemCount, id, true)) or 0) > 0
          local eqd = false
          for _, e in pairs(myEq) do if idOf(e.link) == id then eqd = true end end
          local pc0 = { id = id, name = nm, slot = safeNum(slot), req = req, pct = pct, src = src, kind = kind, who = who,
            delta = eqd and 0 or ((new and old) and (new - old) or 0), own = own, eq = eqd }
          if not byName[nm] then byName[nm] = pc0 pieces[#pieces + 1] = pc0 end
        end
      end
      if ok and s.name and #pieces > 0 then
        -- kusy, ktere v databazi nejsou (novy obsah): jen jmeno z tooltipu
        for _, nm in ipairs(s.names or {}) do
          if not byName[nm] then pieces[#pieces + 1] = { name = nm, delta = 0, src = '|cff9aa6b8zdroj neznamy (novy obsah?)|r', unknown = true } byName[nm] = true end
        end
        s.pieces = pieces
        -- hodnota pri k kusech: nejlepsi kusy (ruzne sloty) + bonusy do k
        local sorted = {}
        for _, pz in ipairs(pieces) do if not pz.unknown then sorted[#sorted + 1] = pz end end
        table.sort(sorted, function(a, b) return a.delta > b.delta end)
        s.opts = {}
        local ths = {}
        for _, b in ipairs(s.b or {}) do if b.th then ths[b.th] = true end end
        ths[#sorted] = true
        for th in pairs(ths) do
          if th <= #sorted then
            local v, used, slots = 0, {}, {}
            for k = 1, th do v = v + sorted[k].delta used[#used + 1] = sorted[k] slots[sorted[k].slot or (-k)] = true end
            local bon = 0
            for _, b in ipairs(s.b or {}) do if b.th and b.th <= th then bon = bon + G.score(b.st) end end
            s.opts[#s.opts + 1] = { set = s, k = th, v = v + bon, bon = bon, used = used, slots = slots }
          end
        end
        table.sort(s.opts, function(a, b) return a.v > b.v end)
        s.best = s.opts[1]
        s.have = 0
        for _, pz in ipairs(pieces) do if pz.own then s.have = s.have + 1 end end
        res[#res + 1] = s
      end
    end
    -- nejlepsi kombinace: jeden set, nebo dva sety bez spolecneho slotu
    local combos = {}
    for _, s in ipairs(res) do for _, o in ipairs(s.opts) do if o.v > 0 then combos[#combos + 1] = { o } end end end
    for a = 1, #res do
      for b = a + 1, #res do
        for _, oa in ipairs(res[a].opts) do
          for _, ob in ipairs(res[b].opts) do
            local clash = false
            for sl in pairs(oa.slots) do if sl > 0 and ob.slots[sl] then clash = true break end end
            if not clash and oa.v > 0 and ob.v > 0 and oa.bon + ob.bon > 0 then combos[#combos + 1] = { oa, ob } end
          end
        end
      end
    end
    local function cv(c) local v = 0 for _, o in ipairs(c) do v = v + o.v end return v end
    table.sort(combos, function(x, y) return cv(x) > cv(y) end)
    table.sort(res, function(x, y) return (x.best and x.best.v or 0) > (y.best and y.best.v or 0) end)
    GP.lastSets = res
    local out = {}
    out[#out + 1] = { hero = true, icon = 'Interface\\Icons\\INV_Chest_Cloth_25',
      title = 'Sety pro tebe', sub = 'Procenta = zlepseni cele tve vybavy (kusy + setove bonusy) podle vah gearu. Klik na set = kusy a odkud je ziskat.' }
    -- T0 / T0.5 tve classy
    local tiers = {}
    for _, s in ipairs(res) do
      local t = tierOf(s.pieces[1] and s.pieces[1].name)
      if t then tiers[#tiers + 1] = { t = t, s = s } end
    end
    table.sort(tiers, function(a, b) return a.t < b.t end)
    if #tiers > 0 or TIER[ns.class or ''] then
      out[#out + 1] = { head = 'Dungeonove tier sety (T0 / T0.5)' }
      local seenT = {}
      for _, e in ipairs(tiers) do
        local s = e.s
        seenT[e.t] = true
        local how = e.t == 1 and 'kusy padaji z bossu ve Scholomance, Stratholme a Blackrock Spire - klik = ktery kus kde'
          or 'retez questu (Deliana / Mokvar): vymena T0 kusu + zlato, verze podle specu - klik = kusy'
        out[#out + 1] = { icon = X() and s.pieces[1].id and X().itemIcon(s.pieces[1].id) or nil,
          title = ('T%s: %s  |cff9aa6b8(%d/%d mas)|r'):format(e.t == 1 and '0' or '0.5', s.name, s.have, s.n or #s.pieces),
          sub = how, right = pctText(s.best and s.best.v / total or 0),
          open = function() return GP.setDetail(s), s.name end }
      end
      local q = t05Quest()
      if q and X() and X().quest then
        out[#out + 1] = { icon = 'Interface\\GossipFrame\\AvailableQuestIcon', title = 'T0.5: retez questu - An Earnest Proposition',
          sub = 'Potrebujes cely T0, Honored u Argent Dawn, level 58 a dost zlata (~220g). Klik = postup a kroky retezu.',
          open = function() return X().quest(q) end }
      elseif not seenT[2] then
        out[#out + 1] = { text = '|cff9aa6b8T0.5: retez questu od Deliany (Ironforge) / Mokvara (Orgrimmar) - nejdriv cely T0 a Honored u Argent Dawn.|r' }
      end
    end
    if #combos > 0 then
      out[#out + 1] = { head = 'Nejlepsi kombinace' }
      local shown, sig = 0, {}
      for _, c in ipairs(combos) do
        local parts, key = {}, {}
        for _, o in ipairs(c) do parts[#parts + 1] = ('%s %d ks'):format(o.set.name, o.k) key[#key + 1] = o.set.id .. ':' .. o.k end
        local k = table.concat(key, '+')
        if not sig[k] then
          sig[k] = true
          local bon = {}
          for _, o in ipairs(c) do
            for _, b in ipairs(o.set.b or {}) do if b.th and b.th <= o.k and b.text then bon[#bon + 1] = '(' .. b.th .. ') ' .. b.text end end
          end
          local first = c[1].set
          out[#out + 1] = { icon = X() and first.pieces[1].id and X().itemIcon(first.pieces[1].id) or nil,
            title = table.concat(parts, ' + '),
            sub = #bon > 0 and table.concat(bon, '; ') or 'bez setoveho bonusu - jen staty kusu',
            right = pctText(cv(c) / total), tip = table.concat(bon, '\n'),
            open = function() return GP.setDetail(first), first.name end }
          shown = shown + 1
          if shown >= 5 then break end
        end
      end
    end
    out[#out + 1] = { head = ('Sety, ktere muzes nosit (%d)'):format(#res) }
    for _, s in ipairs(res) do
      local reqMin
      for _, pz in ipairs(s.pieces) do if pz.req and (not reqMin or pz.req < reqMin) then reqMin = pz.req end end
      out[#out + 1] = { icon = X() and s.pieces[1].id and X().itemIcon(s.pieces[1].id) or nil,
        title = ('%s  |cff9aa6b8(%d/%d mas)|r'):format(s.name, s.have, s.n or #s.pieces),
        sub = s.best and ('nejlepe %d ks%s'):format(s.best.k, s.best.bon > 0 and ' + bonus' or '') or 'nic by ti nepomohlo',
        right = pctText(s.best and s.best.v / total or 0), right2 = reqMin and reqMin > L and ('od lvl ' .. reqMin) or '',
        open = function() return GP.setDetail(s), s.name end }
    end
    if #res == 0 then out[#out + 1] = { text = '|cff9aa6b8Zadny set pro tvuj level nenasel - nebo se itemy jeste nenacetly, zkus to znovu.|r' } end
    done(out)
  end
  C_Timer.After(1.5, step)
  return { { text = ('|cff9aa6b8Hledam sety mezi %d itemy...|r'):format(#cands) } }
end

-- detail setu: kusy (mas / zdroj / prinos) a bonusy
function GP.setDetail(s)
  local out = {}
  out[1] = { hero = true, icon = X() and s.pieces[1].id and X().itemIcon(s.pieces[1].id) or nil, title = s.name,
    sub = ('Mas %d z %d kusu. Procenta = o kolik by kus zlepsil tvuj slot.'):format(s.have or 0, s.n or #s.pieces) }
  out[#out + 1] = { head = 'Kusy' }
  local L = lvl()
  for _, pz in ipairs(s.pieces) do
    local p, d
    if pz.kind then p, d = GP.spot(pz.kind, pz.who, pz.id) end
    local state = pz.eq and '|cff40ff60nosis|r' or (pz.own and '|cff40ff60mas|r' or nil)
    out[#out + 1] = { icon = pz.id and X() and X().itemIcon(pz.id) or 'Interface\\Icons\\INV_Misc_QuestionMark',
      title = pz.name .. (pz.req and pz.req > L and (' |cffff8855od lvl %d|r'):format(pz.req) or ''),
      sub = state and (state .. ' / ' .. (pz.src or '')) or (pz.src or ''),
      right = pz.unknown and '' or pctText(pz.pct), right2 = d and (math.floor(d + 0.5) .. ' yd') or '',
      link = pz.id and ('item:' .. pz.id) or nil, p = p, open = pz.id and openItem(pz.id) or nil }
  end
  if s.b and #s.b > 0 then
    out[#out + 1] = { head = 'Setove bonusy' }
    for _, b in ipairs(s.b) do
      out[#out + 1] = { text = ('%s(%s) %s|r'):format((b.th and (s.have or 0) >= b.th) and '|cff40ff60' or '|cffc8ccd6',
        b.th or '?', b.text or '?') }
    end
  end
  return out
end
