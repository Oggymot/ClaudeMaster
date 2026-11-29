-- ClaudeMaster: layer (WoW Forever layering)
--  * layer = cislo serveru v GUID mobu ("Creature-0-SERVER-instance-zona-npc-spawn"); bere se z jmenovek a cile
--  * zmena (5 ruznych mobu) -> notifikace "Layer: 12 -> 31"
--  * v parte se posila partakovi: "Cherri je na jinem layeru"
local ADDON, ns = ...
if not ns.enabled then return end
local pc, safe = ns.pc, ns.safe

local LY = {}
ns.Layer = LY
local cur, cand, candN, candAt = {}, nil, 0, 0   -- cur[instance] = layer
local peers = {}
LY.cur = cur

-- GUID: Creature-0-SERVER-INSTANCE-ZONE-NPC-SPAWN. Cast ZONE se na Foreveru meni skoro s kazdym mobem (neni to layer),
-- layer = SERVER (kazdy layer bezi jako jina kopie mapy)
local samples = {}
local function parse(guid)
  if type(guid) ~= 'string' then return nil end
  local kind, server, inst, zone, npc = guid:match('^(%a+)%-%d+%-(%d+)%-(%d+)%-(%d+)%-(%d+)%-')
  if kind ~= 'Creature' and kind ~= 'Vehicle' then return nil end
  table.insert(samples, 1, ('srv %s / inst %s / zona %s / npc %s'):format(server, inst, zone, npc))
  while #samples > 8 do table.remove(samples) end
  return tonumber(inst), tonumber(server), guid
end
local function myInst()
  local _, itype, _, _, _, _, _, iid = pc(GetInstanceInfo)
  if safe(itype) and safe(itype) ~= 'none' then return nil end   -- v instanci (dungeon) se layer neresi
  return tonumber(safe(iid))
end
local function send()
  local D = ns.Duo
  local inst = myInst()
  if inst and cur[inst] and D and D.rawSend and IsInGroup and IsInGroup() then D.rawSend(('LY^%d:%d'):format(inst, cur[inst])) end
end
local function check(name)
  local inst = myInst()
  local p = peers[name]
  if not (inst and p and cur[inst] and p.inst == inst) then return end
  if p.layer ~= cur[inst] then
    ns.toast(('|cffff9933%s je na jinem layeru|r (%d, ty %d) - pozvete se znovu do party / prelogujte'):format(name, p.layer, cur[inst]), 'Interface\\Icons\\Spell_Arcane_PortalDalaran')
  end
end
function LY.recv(name, msg)
  local inst, layer = msg:match('^LY%^(%d+):(%d+)')
  if not inst then return end
  local old = peers[name]
  peers[name] = { inst = tonumber(inst), layer = tonumber(layer), at = GetTime() }
  if not old or old.layer ~= peers[name].layer then check(name) end
end
local candG = {}
local function sample(inst, zone, guid)
  if not (inst and zone) then return end
  local now = GetTime()
  if cur[inst] == zone then cand, candN, candG = nil, 0, {} return end
  if cur[inst] == nil then
    cur[inst] = zone
    send()
    return
  end
  -- zmena az kdyz ji potvrdi 5 ruznych mobu za sebou (a mezitim neprislo stare cislo)
  if cand == zone and now - candAt < 60 then
    if not candG[guid] then candG[guid] = true candN = candN + 1 end
  else cand, candN, candG = zone, 1, { [guid] = true } end
  candAt = now
  if candN >= 5 then
    local old = cur[inst]
    cur[inst], cand, candN = zone, nil, 0
    if ns.db and ns.db.layerTips ~= false then
      ns.toast(('|cff66ccffLayer zmenen:|r %d -> %d'):format(old, zone), 'Interface\\Icons\\Spell_Arcane_PortalDalaran')
    end
    send()
    for nm in pairs(peers) do check(nm) end
  end
end
local f = CreateFrame('Frame')
for _, e in ipairs({ 'NAME_PLATE_UNIT_ADDED', 'PLAYER_TARGET_CHANGED', 'UPDATE_MOUSEOVER_UNIT', 'GROUP_ROSTER_UPDATE' }) do pcall(f.RegisterEvent, f, e) end
f:SetScript('OnEvent', function(_, e, u)
  if e == 'GROUP_ROSTER_UPDATE' then if C_Timer then C_Timer.After(2, send) end return end
  local unit = (e == 'PLAYER_TARGET_CHANGED' and 'target') or (e == 'UPDATE_MOUSEOVER_UNIT' and 'mouseover') or safe(u)
  if type(unit) ~= 'string' then return end
  local inst, zone, guid = parse(safe(pc(UnitGUID, unit)))
  if inst and inst == myInst() then sample(inst, zone, guid) end
end)
function LY.say()
  local inst = myInst()
  ns.say(inst and cur[inst] and ('Layer: %d (mapa %d)'):format(cur[inst], inst) or 'Layer zatim neznam (zamer nejakeho moba).')
  for nm, p in pairs(peers) do ns.say(('  %s: layer %d'):format(nm, p.layer)) end
  ns.say('Posledni vzorky z GUID mobu (pro ladeni):')
  for _, x in ipairs(samples) do ns.say('  ' .. x) end
end
