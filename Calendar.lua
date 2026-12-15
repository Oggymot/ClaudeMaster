-- ClaudeMaster: svatky a eventy (Pruzkumnik > Svet > Svatky) a doba letu (okno letu)
--  * svatky z ForeverDB (hol: jmeno, delka, data ve formatu hry; rok 31 = kazdy rok, smycka = Call to Arms rotace)
--  * v okne letu: u kazdeho cile tooltip "let ~2:15" (ForeverDB ftime: namereno ve WoW Forever, jinak odhad),
--    po odletu oznameni, kdy priletis
local ADDON, ns = ...
if not ns.enabled then return end
local pc, safe, safeNum = ns.pc, ns.safe, ns.safeNum

local CA = {}
ns.Calendar = CA

local function DB() return ns.Route and ns.Route.DB and ns.Route.DB() end
local function now() return (GetServerTime and safeNum(pc(GetServerTime))) or (time and time()) or 0 end

-- datum hry (bity: minuta 6, hodina 5, den v tydnu 3, den 6, mesic 4, rok 5 od 2000) -> { y, m, d, h, mi } (y = nil: kazdy rok)
function CA.decode(v)
  v = tonumber(v)
  if not v then return nil end
  local mi = v % 64 v = math.floor(v / 64)
  local h = v % 32 v = math.floor(v / 32)
  v = math.floor(v / 8)
  local d = v % 64 v = math.floor(v / 64)
  local mo = v % 16 v = math.floor(v / 16)
  local y = v % 32
  if mo > 11 or d > 30 then return nil end
  return { y = y ~= 31 and (2000 + y) or nil, m = mo + 1, d = d + 1, h = h, mi = mi }
end
local function stamp(t, year)
  return time({ year = t.y or year, month = t.m, day = t.d, hour = t.h, min = t.mi, sec = 0 })
end
-- dalsi / probihajici vyskyt svatku: start, konec (epoch) nebo nil
function CA.next(h, at)
  at = at or now()
  local dates = type(h[8]) == 'table' and h[8] or {}
  local dur = type(h[7]) == 'table' and h[7] or {}
  local on = (tonumber(dur[1]) or 24) * 3600
  local best
  local function try(s)
    if s and s + on >= at and (not best or s < best) then best = s end
  end
  local y0 = tonumber(date('%Y', at))
  for _, v in ipairs(dates) do
    local t = CA.decode(v)
    if t then
      if (tonumber(h[2]) or 0) == 1 and tonumber(dur[2]) then
        -- smycka: on hodin zapnuto, pak off hodin vypnuto
        local cyc = on + tonumber(dur[2]) * 3600
        local s = stamp(t, y0)
        if s < at then s = s + math.floor((at - s) / cyc) * cyc end
        if s + on < at then s = s + cyc end
        try(s)
      elseif not t.y then
        try(stamp(t, y0)) try(stamp(t, y0 + 1))
      else
        try(stamp(t))
      end
    end
  end
  return best, best and best + on
end
local function when(s, e, at)
  if s <= at then
    local left = e - at
    return ('|cff40ff60probiha|r, jeste %s (do %s)'):format(left > 86400 and (math.floor(left / 86400) .. ' d') or (math.floor(left / 3600) .. ' h'),
      date('%d.%m. %H:%M', e))
  end
  local d = s - at
  return ('za %s (%s - %s)'):format(d > 86400 and (math.floor(d / 86400) .. ' d') or (math.floor(d / 3600) .. ' h'),
    date('%d.%m. %H:%M', s), date('%d.%m.', e))
end
-- Pruzkumnik: svatky v pristich 120 dnech
function CA.view()
  local D = DB()
  if not (D and D.hol) then return { { text = '|cff9aa6b8Svatky potrebuji novejsi ForeverDB.|r' } } end
  local at = now()
  local list = {}
  local seen = {}
  for id, h in pairs(D.hol) do
    local name = type(h) == 'table' and h[1]
    if type(name) == 'string' and name ~= '' then
      local ok, s, e = pcall(CA.next, h, at)
      if ok and s and s - at < 120 * 86400 then
        local k = name .. ':' .. s
        if not seen[k] then seen[k] = true list[#list + 1] = { id = id, name = name, s = s, e = e, pvp = name:find('Call to Arms') ~= nil } end
      end
    end
  end
  table.sort(list, function(a, b) if (a.s <= at) ~= (b.s <= at) then return a.s <= at end return a.s < b.s end)
  local out = { { text = '|cff9aa6b8Svatky a eventy podle kalendare hry (ForeverDB). Cas muze byt posunuty o par hodin (casova zona serveru) a WoW Forever muze data zmenit. Klik na svatek = co ziskat, questy a obchod.|r' } }
  local head
  for _, e in ipairs(list) do
    local h = e.s <= at and 'Prave probiha' or 'Brzy'
    if h ~= head then out[#out + 1] = { head = h } head = h end
    e.icon = e.pvp and 'Interface\\Icons\\INV_BannerPVP_02' or 'Interface\\Icons\\INV_Misc_Gift_02'
    local sub = when(e.s, e.e, at)
    out[#out + 1] = { icon = e.icon, title = e.name, sub = sub,
      open = ns.Holidays and function() return ns.Holidays.detail(e, sub) end }
  end
  if #list == 0 then out[#out + 1] = { text = '|cff9aa6b8Zadne svatky v pristich 120 dnech.|r' } end
  return out
end

------------------------------------------------------------------------------------------
-- Doba letu
------------------------------------------------------------------------------------------
local function mmss(sec) return ('%d:%02d'):format(math.floor(sec / 60), sec % 60) end
local function currentNode()
  local n = safeNum(pc(NumTaxiNodes)) or 0
  for i = 1, n do if safe(pc(TaxiNodeGetType, i)) == 'CURRENT' then return safe(pc(TaxiNodeName, i)) end end
end
function CA.flight(i)
  local MD = ns.MobDB
  if not (MD and MD.flightTime) then return nil end
  local from, to = currentNode(), safe(pc(TaxiNodeName, i))
  if type(from) ~= 'string' or type(to) ~= 'string' then return nil end
  return MD.flightTime(from, to), to
end
if hooksecurefunc then
  if TaxiNodeOnButtonEnter then
    pcall(hooksecurefunc, 'TaxiNodeOnButtonEnter', function(btn)
      if ns.db and ns.db.flightTimes == false then return end
      local ok, sec = pcall(CA.flight, btn and btn.GetID and btn:GetID())
      if ok and sec and GameTooltip and GameTooltip:IsShown() then
        GameTooltip:AddLine(('|cff9aa6b8Let ~%s|r'):format(mmss(sec)))
        GameTooltip:Show()
      end
    end)
  end
  if TakeTaxiNode then
    pcall(hooksecurefunc, 'TakeTaxiNode', function(i)
      if ns.db and ns.db.flightTimes == false then return end
      local ok, sec, to = pcall(CA.flight, i)
      if ok and sec then
        local msg = ('Let do %s: ~%s, prilet v %s'):format(to, mmss(sec), date('%H:%M', (time and time() or 0) + sec))
        if ns.toast then ns.toast(msg, 'Interface\\Icons\\Ability_Mount_Wyvern_01') elseif ns.say then ns.say(msg) end
      end
    end)
  end
end
