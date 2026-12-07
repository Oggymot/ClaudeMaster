-- ClaudeMaster: rudy a byliny na svetove mape (i OpenMap) podle tve profese (Mining / Herbalism)
--  * polohy z ForeverDB (spw = svetove souradnice, spm = body na mape)
--  * barva okraje = jestli to vubec utrhnes / vytezis: cervena = maly skill, oranzova / zluta / zelena = sance
--    na skill-up jako ve hre, seda = uz nic neda
--  * najeti = jmeno, potrebny skill a tvuj skill; klik = sipka
--  * neznamy skill (vlastni uzly Foreveru) si addon zapamatuje z tooltipu uzlu ve hre ("Requires Mining 150")
local ADDON, ns = ...
if not ns.enabled then return end
local pc, safe, safeNum = ns.pc, ns.safe, ns.safeNum

local GA = {}
ns.Gather = GA

-- [jmeno uzlu] = { profese, potrebny skill (nil = nezname) }
local H, M = 'Herbalism', 'Mining'
local NODES = {
  ['Peacebloom'] = { H, 1 }, ['Silverleaf'] = { H, 1 }, ['Stunted Silverleaf'] = { H, 1 }, ['Earthroot'] = { H, 15 },
  ['Mageroyal'] = { H, 50 }, ['Briarthorn'] = { H, 70 }, ['Stranglekelp'] = { H, 85 }, ['Bruiseweed'] = { H, 100 },
  ['Wild Steelbloom'] = { H, 115 }, ['Grave Moss'] = { H, 120 }, ['Kingsblood'] = { H, 125 }, ['Liferoot'] = { H, 150 },
  ['Fadeleaf'] = { H, 160 }, ['Goldthorn'] = { H, 170 }, ["Khadgar's Whisker"] = { H, 185 }, ['Wintersbite'] = { H, 195 },
  ['Firebloom'] = { H, 205 }, ['Purple Lotus'] = { H, 210 }, ["Arthas' Tears"] = { H, 220 }, ['Sungrass'] = { H, 230 },
  ['Blindweed'] = { H, 235 }, ['Ghost Mushroom'] = { H, 245 }, ['Gromsblood'] = { H, 250 }, ['Golden Sansam'] = { H, 260 },
  ['Dreamfoil'] = { H, 270 }, ['Mountain Silversage'] = { H, 280 }, ['Plaguebloom'] = { H, 285 }, ['Icecap'] = { H, 290 },
  ['Black Lotus'] = { H, 300 },
  -- vlastni byliny Foreveru (skill se doucuje z tooltipu)
  ['Moonroot'] = { H }, ['Star Lotus'] = { H }, ['Dreamroot'] = { H }, ['Nightmare Moss'] = { H }, ['Riverweed'] = { H },
  ['Mirkweed'] = { H }, ['Satyrweed Bramble'] = { H }, ['Blooming Satyrweed'] = { H }, ['Moonveil Moss'] = { H },
  ["Lady's Tear Moss"] = { H }, ['Overgrown Duskweed'] = { H }, ['Blisterweed'] = { H }, ['Fern Crimsonleaf'] = { H },
  ['Copper Vein'] = { M, 1 }, ['Poor Copper Vein'] = { M, 1 }, ['Tin Vein'] = { M, 65 }, ['Incendicite Mineral Vein'] = { M, 65 },
  ['Silver Vein'] = { M, 75 }, ['Ooze Covered Silver Vein'] = { M, 75 }, ['Lesser Bloodstone Deposit'] = { M, 75 },
  ['Iron Deposit'] = { M, 125 }, ['Ooze Covered Iron Deposit'] = { M, 125 }, ['Indurium Mineral Vein'] = { M, 150 },
  ['Gold Vein'] = { M, 155 }, ['Ooze Covered Gold Vein'] = { M, 155 }, ['Mithril Deposit'] = { M, 175 },
  ['Ooze Covered Mithril Deposit'] = { M, 175 }, ['Truesilver Deposit'] = { M, 230 }, ['Ooze Covered Truesilver Deposit'] = { M, 230 },
  ['Dark Iron Deposit'] = { M, 230 }, ['Small Thorium Vein'] = { M, 245 }, ['Ooze Covered Thorium Vein'] = { M, 245 },
  ['Hakkari Thorium Vein'] = { M, 250 }, ['Rich Thorium Vein'] = { M, 275 }, ['Ooze Covered Rich Thorium Vein'] = { M, 275 },
  ['Small Obsidian Chunk'] = { M, 305 }, ['Large Obsidian Chunk'] = { M, 305 },
  -- vlastni rudy Foreveru
  ['Cold Iron Deposit'] = { M }, ['Heavy Thorium Vein'] = { M }, ['Starsilver Vein'] = { M }, ['Spectral Iron Deposit'] = { M },
  ['Chunk of Amber'] = { M }, ['Large Chunk of Amber'] = { M },
}
GA.NODES = NODES
local ICON = { [H] = 'Interface\\Icons\\INV_Misc_Flower_02', [M] = 'Interface\\Icons\\INV_Ore_Copper_01' }

local function R() return ns.Route end
function GA.req(name)
  local n = NODES[name]
  if not n then return nil end
  return n[2] or (ns.db and ns.db.gatherReq and ns.db.gatherReq[name])
end
-- muj skill v profesi (nil = profesi nemam)
local function mySkill(prof)
  local G = ns.Gear
  local p = G and G.myProfs and G.myProfs()
  local v = p and p[prof]
  if v == true then return 1 end
  return tonumber(v)
end
GA.mySkill = mySkill
-- barva podle sance (jako ve hre u sberu): r, g, b, popis
function GA.color(req, skill)
  if not req then return 0.75, 0.55, 1, 'potrebny skill neznam' end
  if skill < req then return 1, 0.15, 0.15, 'nejde - maly skill' end
  if skill < req + 25 then return 1, 0.5, 0.15, 'vzdy skill-up' end
  if skill < req + 50 then return 1, 1, 0.1, 'casto skill-up' end
  if skill < req + 100 then return 0.25, 0.85, 0.25, 'obcas skill-up' end
  return 0.55, 0.55, 0.55, 'skill-up uz ne'
end

------------------------------------------------------------------------------------------
-- Body z ForeverDB: { {c, x, y, name, zone, zx, zy} } pro profesi
------------------------------------------------------------------------------------------
local pts = {}   -- [profese] = seznam
local function zoneOf(c, wx, wy)
  if not (C_Map and C_Map.GetMapPosFromWorldPos and CreateVector2D) then return nil end
  local vec = CreateVector2D(wx, wy)
  local um, v = pc(C_Map.GetMapPosFromWorldPos, c, vec)
  um = safeNum(um)
  if not (um and v and v.x) then return nil end
  local zid = um
  local mi = pc(C_Map.GetMapInfo, um)
  if type(mi) == 'table' and (safeNum(mi.mapType) or 9) < 3 and C_Map.GetMapInfoAtPosition then
    local z = pc(C_Map.GetMapInfoAtPosition, um, v.x, v.y)
    zid = type(z) == 'table' and safeNum(z.mapID) or nil
  end
  -- podzona / jeskyne -> nadrazena zona
  for _ = 1, 3 do
    local zi = zid and pc(C_Map.GetMapInfo, zid)
    if type(zi) ~= 'table' then return nil end
    if safeNum(zi.mapType) == 3 then break end
    if (safeNum(zi.mapType) or 0) < 3 then return nil end
    zid = safeNum(zi.parentMapID)
  end
  if not zid then return nil end
  local _, zv = pc(C_Map.GetMapPosFromWorldPos, c, vec, zid)
  if not (zv and zv.x) then return nil end
  return zid, safeNum(zv.x), safeNum(zv.y)
end
local function build(prof)
  if pts[prof] then return pts[prof] end
  local D = R() and R().DB and R().DB()
  if not (D and D.obj) then return nil end
  local out, seen = {}, {}
  local function add(c, x, y, name)
    local k = c .. ':' .. math.floor(x / 4) .. ':' .. math.floor(y / 4) .. ':' .. name
    if seen[k] then return end
    seen[k] = true
    local z, zx, zy = zoneOf(c, x, y)
    out[#out + 1] = { c = c, x = x, y = y, name = name, zone = z, zx = zx, zy = zy }
  end
  for id, o in pairs(D.obj) do
    local nm = type(o) == 'table' and o[1] or o
    local n = type(nm) == 'string' and NODES[nm]
    if n and n[1] == prof then
      local key = 'o' .. id
      local sw = D.spw and D.spw[key]
      if type(sw) == 'table' then
        for _, e in ipairs(sw) do
          local c = e[1]
          for i = 2, #e - 1, 2 do add(c, e[i], e[i + 1], nm) end
        end
      end
      local sm = D.spm and D.spm[key]
      if type(sm) == 'table' and R().world then
        for map, xy in pairs(sm) do
          for i = 1, #xy - 1, 2 do
            local w = R().world(map, xy[i], xy[i + 1])
            if w then add(w.c, w.x, w.y, nm) end
          end
        end
      end
    end
  end
  pts[prof] = out
  return out
end
GA.points = build

------------------------------------------------------------------------------------------
-- Piny na svetove mape
------------------------------------------------------------------------------------------
local pins = {}
local function pinTip(self)
  local p = self.p
  if not p then return end
  local prof = NODES[p.name] and NODES[p.name][1]
  local req, sk = GA.req(p.name), mySkill(prof) or 0
  local r, g, b, why = GA.color(req, sk)
  GameTooltip:SetOwner(self, 'ANCHOR_RIGHT')
  GameTooltip:AddLine(p.name, 1, 0.82, 0)
  GameTooltip:AddLine(('%s %s - mas %d'):format(prof, req and tostring(req) or '?', sk), r, g, b)
  GameTooltip:AddLine(why, r, g, b)
  GameTooltip:AddLine('Klik = sipka', 0.55, 0.85, 1)
  GameTooltip:Show()
end
local function pin(i, canvas)
  local b = pins[i]
  if not b then
    b = CreateFrame('Button', nil, canvas)
    b.bg = b:CreateTexture(nil, 'BACKGROUND') b.bg:SetAllPoints() b.bg:SetColorTexture(1, 1, 1)
    b.ic = b:CreateTexture(nil, 'ARTWORK') b.ic:SetPoint('TOPLEFT', 2, -2) b.ic:SetPoint('BOTTOMRIGHT', -2, 2)
    b.ic:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    b:SetScript('OnEnter', pinTip)
    b:SetScript('OnLeave', function() GameTooltip:Hide() end)
    b:SetScript('OnClick', function(self)
      local p = self.p
      if p and p.zone and R() and R().waypoint then
        R().waypoint({ map = p.zone, x = math.floor(p.zx * 1000), y = math.floor(p.zy * 1000), w = { c = p.c, x = p.x, y = p.y } }, p.name)
      end
    end)
    pins[i] = b
  end
  if b:GetParent() ~= canvas then b:SetParent(canvas) end
  return b
end
local function hideAll() for _, b in ipairs(pins) do b:Hide() end end
local tried = false
local lastState
local function doRefresh()
  local WM = WorldMapFrame
  if not (WM and WM:IsShown() and WM.GetCanvas and WM.GetMapID) or not ns.db or ns.db.gatherPins == false then hideAll() lastState = nil return end
  local profs = {}
  for _, p in ipairs({ H, M }) do if mySkill(p) then profs[#profs + 1] = p end end
  if #profs == 0 then hideAll() lastState = nil return end
  -- ForeverDB: nacist (jednou, mimo boj)
  if not (R() and R().DB and R().DB()) then
    if tried or InCombatLockdown() or not (R() and R().load) then return end
    tried = true
    if not pc(R().load) then return end
  end
  local canvas = WM:GetCanvas()
  local mapID = safeNum(WM:GetMapID())
  if not (canvas and mapID) then return end
  -- zony v pohledu: bezna mapa = zobrazena zona; OpenMap = zona pod stredem (+ sousedi pri priblizeni)
  local OM = _G.OpenMapAPI
  local om = OM and OM.major == 1 and (OM.version or 0) >= 2 and OM.IsStitched and OM.IsStitched()
  local zones, view, viewKey = {}, nil, ''
  if om and OM.GetView and OM.MapAt then
    local u, v, zoom = pc(OM.GetView)
    u, v, zoom = safeNum(u), safeNum(v), safeNum(zoom)
    if not (u and v) then return end
    -- mesto / podzona -> i jeji zona (body maji zonu)
    local function addZ(m)
      m = safeNum(m)
      for _ = 1, 3 do
        if not m or zones[m] then return end
        zones[m] = true
        local mi = pc(C_Map.GetMapInfo, m)
        if type(mi) ~= 'table' or (safeNum(mi.mapType) or 0) <= 3 then return end
        m = safeNum(mi.parentMapID)
      end
    end
    -- zony v cele viditelne casti: mrizka 5x5 bodu pres pohled (zoom 1 = cely svet)
    local half = 0.5 / math.max(1, zoom or 1)
    for i = -2, 2 do
      for j = -2, 2 do addZ(pc(OM.MapAt, u + i * half / 2, v + j * half / 2)) end
    end
    -- viditelny obdelnik v souradnicich mapy pod pohledem (s rezervou): body mimo nekreslit
    if OM.MapFromWorld then
      local m = half * 1.4
      local x0, y0 = pc(OM.MapFromWorld, mapID, u - m, v - m)
      local x1, y1 = pc(OM.MapFromWorld, mapID, u + m, v + m)
      x0, y0, x1, y1 = safeNum(x0), safeNum(y0), safeNum(x1), safeNum(y1)
      if x0 and y0 and x1 and y1 then
        view = { math.min(x0, x1), math.min(y0, y1), math.max(x0, x1), math.max(y0, y1) }
        viewKey = math.floor(u / half * 4) .. ':' .. math.floor(v / half * 4)
      end
    end
  else
    local mi = pc(C_Map.GetMapInfo, mapID)
    if type(mi) ~= 'table' or safeNum(mi.mapType) ~= 3 then return end   -- jen mapa zony (kontinent = moc bodu)
    zones[mapID] = true
  end
  local W, Hh = canvas:GetWidth(), canvas:GetHeight()
  local sc = WM.ScrollContainer and WM.ScrollContainer.GetCanvasScale and WM.ScrollContainer:GetCanvasScale() or 1
  local scl = 1 / math.max(0.3, sc)
  local lvl = canvas:GetFrameLevel() + 1900
  if om and OM.ArtTopLevel then local a = safeNum(pc(OM.ArtTopLevel)) if a then lvl = math.max(lvl, a + 5) end end
  local showGrey = ns.db.gatherGrey ~= false
  -- stejny stav (posun mapy uvnitr tychz zon, stejny zoom a skill) -> piny uz stoji, nic neprepocitavat
  local zk = {}
  for z in pairs(zones) do zk[#zk + 1] = z end
  table.sort(zk)
  local state = table.concat(zk, ',') .. '|' .. math.floor(sc * 20) .. '|' .. tostring(om) .. '|' .. mapID .. '|' .. tostring(showGrey) .. '|' .. viewKey
  for _, pr in ipairs(profs) do state = state .. '|' .. (mySkill(pr) or 0) end
  if state == lastState then return end
  lastState = state
  hideAll()
  local n, placed = 0, {}
  for _, prof in ipairs(profs) do
    local sk = mySkill(prof) or 0
    for _, p in ipairs(build(prof) or {}) do
      if n >= 300 then break end
      if p.zone and zones[p.zone] then
        local req = GA.req(p.name)
        if showGrey or not req or sk < req + 100 then
          local x, y
          if om then
            -- poloha je vuci mape pod pohledem (meni se se zoomem) -> pamatovat jen pro tuhle mapu
            if p.cm ~= mapID then
              local cx, cy = pc(OM.CanvasFromWorldPos, p.c, p.x, p.y)
              p.cx, p.cy, p.cm = safeNum(cx) or false, safeNum(cy) or false, mapID
            end
            x, y = p.cx or nil, p.cy or nil
          else
            x, y = p.zx, p.zy
          end
          if x and y and view and (x < view[1] or x > view[3] or y < view[2] or y > view[4]) then x, y = nil, nil end
          local key = x and y and (math.floor(x * W * sc / 14) .. ':' .. math.floor(y * Hh * sc / 14))
          if key and not placed[key] then
            placed[key] = true
            n = n + 1
            local b = pin(n, canvas)
            b.p = p
            local r, g, bb = GA.color(req, sk)
            b.bg:SetColorTexture(r, g, bb, 0.95)
            b.ic:SetTexture(ICON[prof])
            b:SetAlpha((req and sk >= req + 100) and 0.6 or 1)
            b:SetScale(scl) b:SetSize(14, 14) b:SetFrameLevel(lvl)
            b:ClearAllPoints() b:SetPoint('CENTER', canvas, 'TOPLEFT', x * W / scl, -y * Hh / scl)
            b:Show()
          end
        end
      end
    end
  end
end

-- prekresleni nejvys 4x za sekundu (posun / zoom mapy posila udalosti porad dokola)
local pend = false
function GA.refresh(force)
  if force then lastState = nil end
  if pend then return end
  pend = true
  local function run() pend = false pcall(doRefresh) end
  if C_Timer then C_Timer.After(0.25, run) else run() end
end

------------------------------------------------------------------------------------------
-- Minimapa: uzly v dosahu (zoom, interier, rotace), stejne barvy jako na mape
------------------------------------------------------------------------------------------
do
  local mpins = {}
  local OUT = { [0] = 233.33, 200, 166.67, 133.33, 100, 66.67 }
  local IN = { [0] = 150, 120, 90, 60, 40, 25 }
  local lastKey, zoneList, zoneFor, zoneAt = nil, nil, nil, 0
  local function hideMini() for _, b in ipairs(mpins) do b:Hide() end lastKey = nil end
  function GA.minimap()
    local MM = Minimap
    if not (MM and MM:IsShown()) or not ns.db or ns.db.gatherMini == false or ns.db.gatherPins == false then
      if lastKey then hideMini() end
      return
    end
    if not (R() and R().DB and R().DB()) then
      -- ForeverDB jednou nacist (mimo boj), jen kdyz mam sberaci profesi
      if tried or InCombatLockdown() or not (R() and R().load) or not (mySkill(H) or mySkill(M)) then return end
      tried = true
      if not pc(R().load) then return end
    end
    local pmap = C_Map and safeNum(pc(C_Map.GetBestMapForUnit, 'player'))
    local pp = pmap and pc(C_Map.GetPlayerMapPosition, pmap, 'player')
    if not pp then if lastKey then hideMini() end return end
    local px, py = pp.x, pp.y
    if pp.GetXY then px, py = pp:GetXY() end
    px, py = safeNum(px), safeNum(py)
    local mw, mh = pc(C_Map.GetMapWorldSize, pmap)
    mw, mh = safeNum(mw), safeNum(mh)
    if not (px and py and mw and mh and mw > 0) then return end
    -- body zony hrace (prepocet seznamu po 5 s / pri zmene zony nebo skillu)
    if zoneFor ~= pmap or GetTime() - zoneAt > 5 then
      zoneList, zoneFor, zoneAt = {}, pmap, GetTime()
      for _, prof in ipairs({ H, M }) do
        local sk = mySkill(prof)
        if sk then
          for _, p in ipairs(build(prof) or {}) do
            local req = GA.req(p.name)
            if p.zone == pmap and (ns.db.gatherGrey ~= false or not req or sk < req + 100) then
              local r, g, b = GA.color(req, sk)
              zoneList[#zoneList + 1] = { p = p, prof = prof, r = r, g = g, b = b, grey = req and sk >= req + 100 }
            end
          end
        end
      end
      lastKey = nil
    end
    local zoom = safeNum(pc(MM.GetZoom, MM)) or 0
    local indoor = IsIndoors and ns.safeBool(pc(IsIndoors)) == true
    local radius = (indoor and IN or OUT)[zoom] or 233
    local half = (MM:GetWidth() or 140) / 2
    local rot = GetCVar and GetCVar('rotateMinimap') == '1'
    local facing = rot and safeNum(pc(GetPlayerFacing)) or 0
    local key = ('%.4f:%.4f:%.2f:%d:%s:%d'):format(px, py, facing, zoom, tostring(indoor), math.floor(zoneAt))
    if key == lastKey then return end
    lastKey = key
    for _, b in ipairs(mpins) do b:Hide() end
    local sn, cs = math.sin(facing), math.cos(facing)
    local n = 0
    for _, e in ipairs(zoneList) do
      local dx, dy = (e.p.zx - px) * mw, (e.p.zy - py) * mh
      if dx * dx + dy * dy < (radius * 0.95) ^ 2 then
        if rot then dx, dy = dx * cs - dy * sn, dx * sn + dy * cs end
        n = n + 1
        if n > 80 then break end
        local b = mpins[n]
        if not b then
          b = CreateFrame('Button', nil, MM)
          b.bg = b:CreateTexture(nil, 'BACKGROUND') b.bg:SetAllPoints()
          b.ic = b:CreateTexture(nil, 'ARTWORK') b.ic:SetPoint('TOPLEFT', 1.5, -1.5) b.ic:SetPoint('BOTTOMRIGHT', -1.5, 1.5)
          b.ic:SetTexCoord(0.08, 0.92, 0.08, 0.92)
          b:SetScript('OnEnter', pinTip)
          b:SetScript('OnLeave', function() GameTooltip:Hide() end)
          mpins[n] = b
        end
        b.p = e.p
        b.bg:SetColorTexture(e.r, e.g, e.b, 0.95)
        b.ic:SetTexture(ICON[e.prof])
        b:SetAlpha(e.grey and 0.6 or 1)
        b:SetSize(11, 11) b:SetFrameLevel(MM:GetFrameLevel() + 4)
        b:ClearAllPoints() b:SetPoint('CENTER', MM, 'CENTER', dx / radius * half, -dy / radius * half)
        b:Show()
      end
    end
  end
  function GA.resetMini() zoneFor = nil end
  local mf, acc = CreateFrame('Frame'), 0
  mf:SetScript('OnUpdate', function(_, el)
    acc = acc + el
    if acc < 0.2 then return end
    acc = 0
    pcall(GA.minimap)
  end)
end

do
  local hooked, omHooked = false, false
  local function hook()
    local WM = WorldMapFrame
    if hooked or not WM then return end
    hooked = true
    WM:HookScript('OnShow', function() GA.refresh(true) end)
    WM:HookScript('OnHide', function() hideAll() lastState = nil end)
    if WM.OnMapChanged then hooksecurefunc(WM, 'OnMapChanged', function() pcall(GA.refresh) end) end
    local acc, lastSc = 0, nil
    WM:HookScript('OnUpdate', function(_, el)
      acc = acc + el
      if acc < 0.25 then return end
      acc = 0
      local sc = WM.ScrollContainer and WM.ScrollContainer.GetCanvasScale and WM.ScrollContainer:GetCanvasScale()
      if sc and sc ~= lastSc then lastSc = sc pcall(GA.refresh) end
    end)
  end
  local function hookOM()
    local OM = _G.OpenMapAPI
    if omHooked or not (OM and OM.RegisterCallback) then return end
    omHooked = true
    local owner = {}
    pcall(OM.RegisterCallback, owner, 'OpenMap_ViewChanged', function() pcall(GA.refresh) end)
    pcall(OM.RegisterCallback, owner, 'OpenMap_StitchedChanged', function()
      for _, l in pairs(pts) do for _, p in ipairs(l) do p.cm = nil end end
      GA.refresh(true)
    end)
  end
  local f = CreateFrame('Frame')
  pcall(f.RegisterEvent, f, 'PLAYER_ENTERING_WORLD')
  pcall(f.RegisterEvent, f, 'ADDON_LOADED')
  pcall(f.RegisterEvent, f, 'SKILL_LINES_CHANGED')
  f:SetScript('OnEvent', function(_, ev)
    if WorldMapFrame then hook() end
    hookOM()
    if ev == 'SKILL_LINES_CHANGED' and GA.resetMini then GA.resetMini() end
    if ev == 'SKILL_LINES_CHANGED' and WorldMapFrame and WorldMapFrame:IsShown() then GA.refresh(true) end
  end)
end

------------------------------------------------------------------------------------------
-- Tooltip uzlu ve hre: doplnit potrebny / tvuj skill; neznamy skill si zapamatovat
------------------------------------------------------------------------------------------
local function onTip(tt)
  if not (tt and tt.GetName and tt:NumLines() and tt:NumLines() > 0) then return end
  local nm = tt:GetName()
  local l1 = _G[nm .. 'TextLeft1']
  local name = l1 and safe(l1:GetText())
  local n = type(name) == 'string' and NODES[name]
  if not n or tt.cmGather == name then return end
  local learned
  for i = 2, tt:NumLines() do
    local fs = _G[nm .. 'TextLeft' .. i]
    local t = fs and safe(fs:GetText())
    if type(t) == 'string' then
      local v = t:match('Requires ' .. n[1] .. ' %(?(%d+)%)?') or t:match(n[1] .. ' %((%d+)%)')
      if v then learned = tonumber(v) end
    end
  end
  if learned and not n[2] and ns.db then
    ns.db.gatherReq = ns.db.gatherReq or {}
    ns.db.gatherReq[name] = learned
  end
  local sk = mySkill(n[1])
  if not sk then return end
  local req = GA.req(name)
  local r, g, b, why = GA.color(req, sk)
  tt.cmGather = name
  tt:AddLine(('%s %s - mas %d: %s'):format(n[1], req and tostring(req) or '?', sk, why), r, g, b)
  tt:Show()
end
if GameTooltip then
  GameTooltip:HookScript('OnShow', function(tt) pcall(onTip, tt) end)
  GameTooltip:HookScript('OnHide', function(tt) tt.cmGather = nil end)
end
