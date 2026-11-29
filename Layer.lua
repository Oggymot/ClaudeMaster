-- ClaudeMaster: layer (WoW Forever layering)
-- HLAVNI ZDROJ: hra sama - Forever ma system presunu mezi layery (podle addonu LayerSwap):
--   SHARD_TRANSFER_IMMINENT (+ GetEvictionTimeRemaining = odpocet), SHARD_TRANSFER (presunuto), SHARD_TRANSFER_CANCELLED
-- Otisky GUID nize jen pojmenovavaji layery (A, B...) a poznaji navrat; hlaseni zmeny dela udalost hry.
-- Forever cisla v GUID micha (zadne "cislo layeru"), ale kazdy konkretni NPC ma na kazdem layeru JINE GUID
-- (stejny princip jako addon LayerAnarchy):
--  * v kazde zone si addon pamatuje layery A, B, C... = sady GUID, ktere na nich videl
--  * jedinecny pratelsky NPC (questgiver, obchodnik: jeden spawn v ForeverDB, neumira) s jinym GUID nez na
--    aktualnim layeru -> jsi na jinem layeru (novy, nebo uz znamy podle GUID)
--  * jakykoli mob s GUID znamym z jineho layeru -> prepnuti na ten layer
--  * partak na jinem layeru: hra to rekne sama (UnitPhaseReason)
local ADDON, ns = ...
if not ns.enabled then return end
local pc, safe, safeNum, safeBool = ns.pc, ns.safe, ns.safeNum, ns.safeBool

local LY = {}
ns.Layer = LY
local LETTERS = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ'
local zones = {}   -- [zona] = { recs = { {letter, guids = {}, npc = {[npcID] = guid}} }, cur = rec }
local samples = {}

local function myZone()
  local m = C_Map and safeNum(pc(C_Map.GetBestMapForUnit, 'player'))
  local guard = 0
  while m and guard < 5 do
    local i = C_Map.GetMapInfo and pc(C_Map.GetMapInfo, m)
    local t = type(i) == 'table' and safeNum(i.mapType)
    if not t or t <= 3 then break end
    m = safeNum(i.parentMapID) guard = guard + 1
  end
  return m
end
local function inInstance()
  local _, itype = pc(GetInstanceInfo)
  itype = safe(itype)
  return itype and itype ~= 'none'
end
-- jedinecny NPC: v ForeverDB prave jedno misto spawnu (kdyz databaze neni nactena: nevime -> nepouzit)
local uniq = {}
local function unique(npc)
  if uniq[npc] ~= nil then return uniq[npc] end
  local R = ns.Route
  local D = R and R.DB and R.DB()
  if not (D and R.spots) then return false end
  local ok, sp = pcall(R.spots, 'c' .. npc)
  local n = ok and type(sp) == 'table' and #sp or 0
  uniq[npc] = n == 1
  return uniq[npc]
end
local function newRec(z, provisional)
  local r = { guids = {}, npc = {}, n = 0, provisional = provisional }
  if not provisional then
    r.letter = LETTERS:sub(#z.recs + 1, #z.recs + 1)
    if r.letter == '' then r.letter = '?' end
    z.recs[#z.recs + 1] = r
  end
  return r
end
local function settle(z, r)
  r.provisional = nil
  r.letter = LETTERS:sub(#z.recs + 1, #z.recs + 1)
  if r.letter == '' then r.letter = '?' end
  z.recs[#z.recs + 1] = r
end
local function add(r, guid, npc, friendlyUnique)
  if not r.guids[guid] then r.guids[guid] = true r.n = r.n + 1 end
  if friendlyUnique then r.npc[npc] = guid end
end
local lastTransfer = -99
local function announce(old, new, fresh)
  if not (ns.db and ns.db.layerTips ~= false) or not old or old == new then return end
  -- Forever hlasi presun sam (SHARD_TRANSFER) -> odhady z GUID uz nehlasit (jen pojmenovavaji layery pro /cm layer)
  if type(GetEvictionTimeRemaining) == 'function' or GetTime() - lastTransfer < 30 then return end
  ns.toast(('|cff66ccffZmena layeru:|r %s -> %s%s'):format(old.letter or '?', new.letter or '?', fresh and ' (novy)' or ''),
    'Interface\\Icons\\Spell_Arcane_PortalDalaran')
end
-- novy zacatek mereni (prichod do zony, prihlaseni, party): mozna jiny layer -> docasny zaznam,
-- ktery se bud spoji se znamym layerem (najde se zname GUID), nebo po 12 neznamych GUID je to novy layer
local SETTLE = 12
local function restart(zk, hop)
  local z = zk and zones[zk]
  if not z then return end
  if z.cur and not z.cur.provisional then z.prev = z.cur end
  z.cur = newRec(z, true)
  -- "novy layer" hlasit jen po pripojeni do party (hop); po prichodu do zony muzou byt nezname GUID jen jina cast zony
  z.hop = hop
end
local function seen(unit)
  if inInstance() then return end
  local guid = safe(pc(UnitGUID, unit))
  if type(guid) ~= 'string' then return end
  local kind, server, inst, zuid, npc = guid:match('^(%a+)%-%d+%-(%d+)%-(%d+)%-(%d+)%-(%d+)%-')
  if kind ~= 'Creature' and kind ~= 'Vehicle' then return end
  npc = tonumber(npc)
  table.insert(samples, 1, ('npc %s  GUID ...%s'):format(npc, guid:sub(-12)))
  while #samples > 8 do table.remove(samples) end
  local zk = myZone()
  if not zk then return end
  local z = zones[zk]
  if not z then z = { recs = {} } zones[zk] = z z.cur = newRec(z, true) end
  local friendly = safeBool(pc(UnitCanAttack, 'player', unit)) == false and safeBool(pc(UnitIsDead, unit)) ~= true
  local fu = friendly and unique(npc)
  -- 1) GUID (i nepratelskeho moba) uz zname z nektereho layeru
  for _, r in ipairs(z.recs) do
    if r.guids[guid] then
      if z.cur ~= r then
        local cur = z.cur
        if cur.provisional then
          -- docasny zaznam patri k tomuhle layeru: spojit
          for g in pairs(cur.guids) do add(r, g) end
          for nn, g in pairs(cur.npc) do r.npc[nn] = g end
          z.cur = r
          announce(z.prev, r, false)
          z.prev = nil
        else
          z.cur = r
          announce(cur, r, false)
        end
      end
      if fu then r.npc[npc] = guid end
      return
    end
  end
  -- 2) jedinecny pratelsky NPC ma jine GUID nez na aktualnim (potvrzenem) layeru -> jiny layer hned
  if fu and not z.cur.provisional and z.cur.npc[npc] and z.cur.npc[npc] ~= guid then
    local target
    for _, r in ipairs(z.recs) do if r.npc[npc] == guid then target = r end end
    local old = z.cur
    z.cur = target or newRec(z)
    announce(old, z.cur, not target)
  end
  add(z.cur, guid, npc, fu)
  -- 3) docasny zaznam: 12 neznamych GUID = novy layer
  if z.cur.provisional and z.cur.n >= SETTLE then
    settle(z, z.cur)
    if z.hop then announce(z.prev, z.cur, true) end
    z.prev, z.hop = nil, nil
  end
end
local f = CreateFrame('Frame')
for _, e in ipairs({ 'PLAYER_TARGET_CHANGED', 'UPDATE_MOUSEOVER_UNIT', 'NAME_PLATE_UNIT_ADDED', 'UNIT_PHASE', 'PLAYER_SOFT_INTERACT_CHANGED',
  'ZONE_CHANGED_NEW_AREA', 'PLAYER_ENTERING_WORLD', 'GROUP_ROSTER_UPDATE',
  'SHARD_TRANSFER_IMMINENT', 'SHARD_TRANSFER', 'SHARD_TRANSFER_CANCELLED', 'NAME_PLATE_UNIT_REMOVED' }) do
  pcall(f.RegisterEvent, f, e)
end
-- partak v jinem shardu / layeru: UnitPhaseReason (hra)
local phaseWarned = {}
local function checkParty()
  if not (UnitPhaseReason and ns.db and ns.db.layerTips ~= false) then return end
  local shard = Enum and Enum.PhaseReason and Enum.PhaseReason.Sharding or 1
  for i = 1, 4 do
    local u = 'party' .. i
    local nm = safe(pc(UnitName, u))
    if type(nm) == 'string' then
      local r = safeNum(pc(UnitPhaseReason, u))
      if r == shard and not phaseWarned[nm] then
        phaseWarned[nm] = true
        ns.toast(('|cffff9933%s je na jinem layeru|r - pozvete se znovu do party'):format(nm), 'Interface\\Icons\\Spell_Arcane_PortalDalaran')
      elseif r ~= shard then phaseWarned[nm] = nil end
    end
  end
end
local ICON = 'Interface\\Icons\\Spell_Arcane_PortalDalaran'
local loginAt = GetTime()
-- TICHA zmena layeru (hra nic neposle, treba i v boji): "svet se obnovi" = vetsina jmenovek naraz zmizi
-- a objevi se nove. Podminky: aspon 70 % jmenovek (min. 2) do 0.7 s, hrac se skoro nehnul, neleti, ne hned po nacteni;
-- nahlasi se hned, jak se objevi 3 nove, jinak po 4 s i bez nich.
local plates, plateN, gone, quietAt, lastQuiet = {}, 0, {}, nil, -99
local function myPos() return ns.Route and ns.Route.playerPos and ns.Route.playerPos() end
local function quietFire()
  local q = quietAt
  if not q then return end
  quietAt = nil
  local now = GetTime()
  if now - lastQuiet > 60 and now - lastTransfer > 15 and now - loginAt > 15 and ns.db and ns.db.layerTips ~= false then
    lastQuiet = now
    ns.toast('|cff66ccffNejspis zmena layeru|r - svet kolem tebe se obnovil (zmizelo ' .. q.n .. ' jmenovek naraz'
      .. (q.added >= 3 and (', ' .. q.added .. ' novych') or '') .. ')', ICON)
    restart(myZone(), false)
  end
end
local function plateAdded(u)
  if not plates[u] then plates[u] = true plateN = plateN + 1 end
  -- po hromadnem zmizeni prichazi nove: potvrzeni hned
  if quietAt and GetTime() - quietAt.t < 4 then
    quietAt.added = quietAt.added + 1
    if quietAt.added >= 3 then quietFire() end
  end
end
local function plateRemoved(u)
  if not plates[u] then return end
  local dead = safeBool(pc(UnitIsDead, u)) == true
  plates[u] = nil plateN = plateN - 1
  if dead then return end
  local now = GetTime()
  gone[#gone + 1] = now
  while gone[1] and now - gone[1] > 0.7 do table.remove(gone, 1) end
  if #gone == 1 then gone.before = plateN + 1 gone.pos = myPos() end
  if #gone >= 2 and #gone >= 0.7 * (gone.before or 99) and not quietAt then
    local onTaxi = UnitOnTaxi and safeBool(pc(UnitOnTaxi, 'player')) == true
    local p0, p1 = gone.pos, myPos()
    local moved = (p0 and p1 and p0.c == p1.c) and math.sqrt((p0.x - p1.x) ^ 2 + (p0.y - p1.y) ^ 2) or 999
    if not onTaxi and moved < 20 and not inInstance() then
      quietAt = { t = now, n = #gone, added = 0 }
      -- bez novych jmenovek nahlasit po 4 s
      local mine = quietAt
      if C_Timer then C_Timer.After(4, function() if quietAt == mine then quietFire() end end) end
    end
    gone = {}
  end
end
local groupN = 0
local function evictLeft()
  if type(GetEvictionTimeRemaining) ~= 'function' then return nil end
  local left = safeNum(pc(GetEvictionTimeRemaining))
  return (left and left > 0) and left or nil
end
f:SetScript('OnEvent', function(_, e, u)
  local tips = ns.db and ns.db.layerTips ~= false
  if e == 'NAME_PLATE_UNIT_REMOVED' then local uu = safe(u) if type(uu) == 'string' then pcall(plateRemoved, uu) end return end
  if e == 'NAME_PLATE_UNIT_ADDED' then local uu = safe(u) if type(uu) == 'string' then pcall(plateAdded, uu) end end
  if e == 'SHARD_TRANSFER_IMMINENT' then
    local left = evictLeft()
    if tips then ns.toast(left and ('|cffffd200Hra te za %d s presune na jiny layer|r (svet se obnovi)'):format(math.floor(left + 0.5))
      or '|cffffd200Hra te za chvili presune na jiny layer|r', ICON) end
    return
  elseif e == 'SHARD_TRANSFER_CANCELLED' then
    if tips then ns.toast('Presun na jiny layer zrusen', ICON) end
    return
  elseif e == 'SHARD_TRANSFER' then
    -- presun do 10 s po prihlaseni patri k prihlaseni (neni to zmena)
    if GetTime() - loginAt > 10 then
      lastTransfer = GetTime()
      if tips then ns.toast('|cff66ccffZmena layeru|r - hra te presunula na jiny layer', ICON) end
    end
    if C_Timer then C_Timer.After(1, function() restart(myZone(), false) end) end
    return
  end
  if e == 'UNIT_PHASE' then if C_Timer then C_Timer.After(1, checkParty) end return end
  -- mozna zmena layeru: prichod do zony / nacitaci obrazovka / pripojeni do party (hop)
  if e == 'ZONE_CHANGED_NEW_AREA' or e == 'PLAYER_ENTERING_WORLD' then
    if e == 'PLAYER_ENTERING_WORLD' then loginAt = GetTime() end
    if C_Timer then C_Timer.After(1, function() restart(myZone()) end) end
    return
  end
  if e == 'GROUP_ROSTER_UPDATE' then
    local n = safeNum(pc(GetNumGroupMembers)) or 0
    if n > groupN then restart(myZone(), true) end
    groupN = n
    return
  end
  local unit = (e == 'PLAYER_TARGET_CHANGED' and 'target') or (e == 'UPDATE_MOUSEOVER_UNIT' and 'mouseover')
    or (e == 'PLAYER_SOFT_INTERACT_CHANGED' and 'softinteract') or safe(u)
  if type(unit) == 'string' then pcall(seen, unit) end
end)
function LY.recv() end   -- starsi verze posilaly LY^
LY._seen = seen
LY._plate = function(add, u) if add then plateAdded(u) else plateRemoved(u) end end
LY._restart = function(hop) restart(myZone(), hop) end
function LY.current()
  local z = zones[myZone() or 0]
  return z and z.cur and z.cur.letter, z and #z.recs or 0
end
function LY.say()
  local l, n = LY.current()
  local zc = zones[myZone() or 0]
  if zc and zc.cur and zc.cur.provisional then ns.say(('Overuji layer v teto zone (%d / %d GUID)...'):format(zc.cur.n, SETTLE)) end
  ns.say(l and ('Layer v teto zone: %s (znamych layeru tu: %d)'):format(l, n) or 'Layer zatim neznam - najed mysi na par NPC (questgivery, obchodniky).')
  ns.say('(pismena plati od prihlaseni a jen pro tuhle zonu; zmenu hlasi hra sama - presun mezi layery)')
  local left = evictLeft()
  if left then ns.say(('Hra te za %d s presune na jiny layer.'):format(math.floor(left + 0.5))) end
  if UnitPhaseReason then
    for i = 1, 4 do
      local nm = safe(pc(UnitName, 'party' .. i))
      if type(nm) == 'string' then
        local r = safeNum(pc(UnitPhaseReason, 'party' .. i))
        ns.say(('  %s: %s'):format(nm, r and ('jina faze / layer (duvod %d)'):format(r) or 'stejny layer'))
      end
    end
  end
  ns.say('Posledni videna NPC:')
  for _, x in ipairs(samples) do ns.say('  ' .. x) end
end
