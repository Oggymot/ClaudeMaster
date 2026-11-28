-- ClaudeMaster: respawn mobu
--  * kde a kdy mob umrel (cast mapy po ~60 yd) -> kdyz se tam stejny druh znovu objevi, zapamatuje si dobu respawnu
--  * pri cisteni tabora: "Respawn: Defias Bandit asi za 15 s"
--  * tooltip moba: "Respawn ~5 min" (naucene)
local ADDON, ns = ...
if not ns.enabled then return end
local pc, safe, safeNum, safeBool = ns.pc, ns.safe, ns.safeNum, ns.safeBool

local RS = {}
ns.Respawn = RS
local deaths = {}   -- [npc@cell] = { t1, t2, ... } (jen tato session)
local warned = {}

local function npcOf(guid)
  if type(guid) ~= 'string' then return nil end
  local kind, id = guid:match('^(%a+)%-%d+%-%d+%-%d+%-%d+%-(%d+)%-')
  if kind ~= 'Creature' then return nil end
  return tonumber(id)
end
local function cellOf(w, dx, dy)
  if not w then return nil end
  return ('%d:%d:%d'):format(w.c or 0, math.floor(w.x / 60) + (dx or 0), math.floor(w.y / 60) + (dy or 0))
end
local function myPos() return ns.Route and ns.Route.playerPos and ns.Route.playerPos() end
local function store() ns.db.respawn = ns.db.respawn or {} return ns.db.respawn end
-- naucena doba respawnu (median), s
function RS.time(npc)
  local l = ns.db and ns.db.respawn and ns.db.respawn[npc]
  if type(l) ~= 'table' or not l[1] then return nil end
  local t = {} for i, v in ipairs(l) do t[i] = v end
  table.sort(t)
  return t[math.ceil(#t / 2)], #t
end
local function died(npc)
  local w = myPos()
  local c = cellOf(w)
  if not (npc and c) then return end
  local k = npc .. '@' .. c
  local l = deaths[k] or {}
  table.insert(l, GetTime())
  while #l > 8 do table.remove(l, 1) end
  deaths[k] = l
end
local function appeared(npc)
  local w = myPos()
  if not (npc and w) then return end
  local now = GetTime()
  for dx = -1, 1 do for dy = -1, 1 do
    local k = npc .. '@' .. cellOf(w, dx, dy)
    local l = deaths[k]
    if l then
      -- nejstarsi smrt starsi nez 60 s (a mladsi nez 40 min) = tenhle se respawnul
      for i, t in ipairs(l) do
        local dt = now - t
        if dt > 60 and dt < 2400 then
          local s = store()
          s[npc] = s[npc] or {}
          table.insert(s[npc], math.floor(dt + 0.5))
          while #s[npc] > 7 do table.remove(s[npc], 1) end
          table.remove(l, i)
          return
        end
      end
    end
  end end
end
local f = CreateFrame('Frame')
pcall(f.RegisterEvent, f, 'NAME_PLATE_UNIT_ADDED')
pcall(f.RegisterEvent, f, 'NAME_PLATE_UNIT_REMOVED')
pcall(f.RegisterEvent, f, 'COMBAT_LOG_EVENT_UNFILTERED')
local seenDead = {}
f:SetScript('OnEvent', function(_, e, u)
  if not ns.db or ns.db.respawnOn == false then return end
  if e == 'COMBAT_LOG_EVENT_UNFILTERED' then
    if not CombatLogGetCurrentEventInfo then return end
    local ok, _, sub, _, _, _, _, _, dg = pcall(CombatLogGetCurrentEventInfo)
    if ok and safe(sub) == 'UNIT_DIED' then
      local g = safe(dg)
      if type(g) == 'string' and not seenDead[g] then seenDead[g] = true died(npcOf(g)) end
    end
    return
  end
  u = safe(u)
  if type(u) ~= 'string' then return end
  local g = safe(pc(UnitGUID, u))
  local npc = npcOf(g)
  if not npc or safeBool(pc(UnitIsFriend, 'player', u)) == true then return end
  if e == 'NAME_PLATE_UNIT_REMOVED' then
    if safeBool(pc(UnitIsDead, u)) == true and g and not seenDead[g] then seenDead[g] = true died(npc) end
  elseif safeBool(pc(UnitIsDead, u)) ~= true then
    appeared(npc)
  end
end)
-- varovani: v okoli (3x3 bunky) se brzy objevi mob, kteremu znam respawn
local acc = 0
f:SetScript('OnUpdate', function(_, el)
  acc = acc + el
  if acc < 2 then return end
  acc = 0
  if not ns.db or ns.db.respawnOn == false then return end
  local w = myPos()
  if not w then return end
  local now = GetTime()
  for dx = -1, 1 do for dy = -1, 1 do
    local cell = cellOf(w, dx, dy)
    for k, l in pairs(deaths) do
      local npc, c = k:match('^(%d+)@(.+)$')
      if c == cell then
        local rt = RS.time(tonumber(npc))
        if rt then
          for _, t in ipairs(l) do
            local left = t + rt - now
            local wk = k .. t
            if left > 0 and left <= 20 and not warned[wk] then
              warned[wk] = true
              local D = ns.Route and ns.Route.DB and ns.Route.DB()
              local nm = (D and D.npc[tonumber(npc)] and D.npc[tonumber(npc)][1]) or ('mob ' .. npc)
              ns.say(('|cffff9933Respawn:|r %s asi za %d s'):format(nm, math.floor(left + 0.5)))
            end
          end
        end
      end
    end
  end end
end)
-- tooltip moba
local function onUnit(tt, data)
  if not (ns.db and ns.db.respawnOn ~= false) then return end
  local npc = npcOf(type(data) == 'table' and safe(data.guid))
  local rt, n = npc and RS.time(npc)
  if rt then tt:AddLine(('Respawn ~%s |cff888888(%dx videno)|r'):format(rt >= 90 and (math.floor(rt / 60 + 0.5) .. ' min') or (rt .. ' s'), n), 0.8, 0.6, 1) end
end
if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
  pcall(TooltipDataProcessor.AddTooltipPostCall, Enum.TooltipDataType.Unit, function(tt, data) pcall(onUnit, tt, data) end)
end
