-- ClaudeMaster: layer (WoW Forever layering)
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
local function newRec(z)
  local r = { letter = LETTERS:sub(#z.recs + 1, #z.recs + 1), guids = {}, npc = {}, n = 0 }
  if r.letter == '' then r.letter = '?' end
  z.recs[#z.recs + 1] = r
  return r
end
local function add(r, guid, npc, friendlyUnique)
  if not r.guids[guid] then r.guids[guid] = true r.n = r.n + 1 end
  if friendlyUnique then r.npc[npc] = guid end
end
local function announce(z, old, new, fresh)
  if not (ns.db and ns.db.layerTips ~= false) then return end
  ns.toast(('|cff66ccffZmena layeru:|r %s -> %s%s'):format(old and old.letter or '?', new.letter, fresh and ' (novy)' or ''),
    'Interface\\Icons\\Spell_Arcane_PortalDalaran')
end
local function seen(unit)
  if inInstance() then return end
  local guid = safe(pc(UnitGUID, unit))
  if type(guid) ~= 'string' then return end
  local kind, server, inst, zuid, npc = guid:match('^(%a+)%-%d+%-(%d+)%-(%d+)%-(%d+)%-(%d+)%-')
  if kind ~= 'Creature' then return end
  npc = tonumber(npc)
  table.insert(samples, 1, ('npc %s  GUID ...%s'):format(npc, guid:sub(-12)))
  while #samples > 8 do table.remove(samples) end
  local zk = myZone()
  if not zk then return end
  local z = zones[zk]
  if not z then z = { recs = {} } zones[zk] = z end
  local friendly = safeBool(pc(UnitCanAttack, 'player', unit)) == false and safeBool(pc(UnitIsDead, unit)) ~= true
  local fu = friendly and unique(npc)
  -- 1) GUID uz zname z nektereho layeru
  for _, r in ipairs(z.recs) do
    if r.guids[guid] then
      if z.cur ~= r then local old = z.cur z.cur = r announce(z, old, r, false) end
      if fu then r.npc[npc] = guid end
      return
    end
  end
  if not z.cur then z.cur = newRec(z) end
  -- 2) jedinecny pratelsky NPC ma jine GUID nez na aktualnim layeru -> jiny layer
  if fu and z.cur.npc[npc] and z.cur.npc[npc] ~= guid then
    local target
    for _, r in ipairs(z.recs) do if r.npc[npc] == guid then target = r end end
    local old = z.cur
    local fresh = not target
    z.cur = target or newRec(z)
    announce(z, old, z.cur, fresh)
  end
  add(z.cur, guid, npc, fu)
end
local f = CreateFrame('Frame')
for _, e in ipairs({ 'PLAYER_TARGET_CHANGED', 'UPDATE_MOUSEOVER_UNIT', 'NAME_PLATE_UNIT_ADDED', 'UNIT_PHASE', 'PLAYER_SOFT_INTERACT_CHANGED' }) do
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
f:SetScript('OnEvent', function(_, e, u)
  if e == 'UNIT_PHASE' then if C_Timer then C_Timer.After(1, checkParty) end return end
  local unit = (e == 'PLAYER_TARGET_CHANGED' and 'target') or (e == 'UPDATE_MOUSEOVER_UNIT' and 'mouseover')
    or (e == 'PLAYER_SOFT_INTERACT_CHANGED' and 'softinteract') or safe(u)
  if type(unit) == 'string' then pcall(seen, unit) end
end)
function LY.recv() end   -- starsi verze posilaly LY^
LY._seen = seen
function LY.current()
  local z = zones[myZone() or 0]
  return z and z.cur and z.cur.letter, z and #z.recs or 0
end
function LY.say()
  local l, n = LY.current()
  ns.say(l and ('Layer v teto zone: %s (znamych layeru tu: %d)'):format(l, n) or 'Layer zatim neznam - najed mysi na par NPC (questgivery, obchodniky).')
  ns.say('(pismena plati od prihlaseni a jen pro tuhle zonu; zmenu pozna podle questgiveru / obchodniku)')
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
