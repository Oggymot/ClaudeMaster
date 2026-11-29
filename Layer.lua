-- ClaudeMaster: layer (WoW Forever layering)
--  * GUID mobu: Creature-0-server-instance-ZONEUID-npc-spawn. ZONEUID = layer, ale JEN v ramci jedne zony
--    (kazda zona ma na stejnem layeru jine cislo) -> sleduje se pro aktualni zonu, pri zmene zony se zacina znovu
--    (stejne jako Forever addony Capa / MMT)
--  * zmena layeru v te same zone: potvrdi ji 5 ruznych mobu za sebou -> notifikace
--  * partak na jinem layeru: hra to rekne sama (UnitPhaseReason = Sharding)
local ADDON, ns = ...
if not ns.enabled then return end
local pc, safe, safeNum = ns.pc, ns.safe, ns.safeNum

local LY = {}
ns.Layer = LY
local zoneKey, cur = nil, nil
local cand, candN, candG, candAt = nil, 0, {}, 0
local samples = {}

local function myZone()
  local m = C_Map and safeNum(pc(C_Map.GetBestMapForUnit, 'player'))
  -- podzona / mesto -> zona (at prechod do vesnice neni "jina zona")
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
local function parse(guid)
  if type(guid) ~= 'string' then return nil end
  local kind, server, inst, zone, npc = guid:match('^(%a+)%-%d+%-(%d+)%-(%d+)%-(%d+)%-(%d+)%-')
  if kind ~= 'Creature' and kind ~= 'Vehicle' then return nil end
  table.insert(samples, 1, ('srv %s / inst %s / zoneUID %s / npc %s'):format(server, inst, zone, npc))
  while #samples > 8 do table.remove(samples) end
  zone = tonumber(zone)
  if not zone or zone == 0 then return nil end
  return zone
end
-- WoW Forever cisla v GUID kazdemu mobovi micha (kazdy mob jiny srv / zoneUID) -> layer z nich poznat nejde.
-- Vzorky se jen sbiraji pro /cm layer; hlaseni zmeny je vypnute. Partak na jinem layeru: UnitPhaseReason (hra).
local GUESS = false
local function sample(zone, guid)
  if not GUESS or not zone or inInstance() then return end
  local zk = myZone()
  if zk ~= zoneKey then zoneKey, cur, cand, candN, candG = zk, nil, nil, 0, {} end   -- nova zona: znovu
  if cur == zone then cand, candN, candG = nil, 0, {} return end
  if cur == nil then cur = zone return end
  local now = GetTime()
  if cand == zone and now - candAt < 60 then
    if not candG[guid] then candG[guid] = true candN = candN + 1 end
  else cand, candN, candG = zone, 1, { [guid] = true } end
  candAt = now
  if candN >= 5 then
    cur, cand, candN, candG = zone, nil, 0, {}
    if ns.db and ns.db.layerTips ~= false then
      ns.toast('|cff66ccffZmena layeru|r v teto zone', 'Interface\\Icons\\Spell_Arcane_PortalDalaran')
    end
  end
end
local f = CreateFrame('Frame')
for _, e in ipairs({ 'PLAYER_TARGET_CHANGED', 'UPDATE_MOUSEOVER_UNIT', 'NAME_PLATE_UNIT_ADDED', 'ZONE_CHANGED_NEW_AREA', 'PLAYER_ENTERING_WORLD', 'UNIT_PHASE' }) do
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
  if e == 'ZONE_CHANGED_NEW_AREA' or e == 'PLAYER_ENTERING_WORLD' then zoneKey, cur = nil, nil return end
  if e == 'UNIT_PHASE' then if C_Timer then C_Timer.After(1, checkParty) end return end
  local unit = (e == 'PLAYER_TARGET_CHANGED' and 'target') or (e == 'UPDATE_MOUSEOVER_UNIT' and 'mouseover') or safe(u)
  if type(unit) ~= 'string' then return end
  local g = safe(pc(UnitGUID, unit))
  sample(parse(g), g)
end)
function LY.recv() end   -- starsi verze posilaly LY^ (uz se nepouziva)
function LY.say()
  ns.say('Vlastni layer addon nezna: WoW Forever cisla v GUID mobu micha (kazdy mob jine). Spolehlive je jen, jestli je partak na stejnem layeru:')
  if UnitPhaseReason then
    for i = 1, 4 do
      local nm = safe(pc(UnitName, 'party' .. i))
      if type(nm) == 'string' then
        local r = safeNum(pc(UnitPhaseReason, 'party' .. i))
        ns.say(('  %s: %s'):format(nm, r and ('jina faze / layer (duvod %d)'):format(r) or 'stejny layer'))
      end
    end
  end
  ns.say('Posledni vzorky z GUID mobu:')
  for _, x in ipairs(samples) do ns.say('  ' .. x) end
end
