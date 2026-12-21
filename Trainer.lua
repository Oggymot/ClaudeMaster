-- ClaudeMaster: pripominka trenera tridy
--  * u trenera si zapamatuje seznam kouzel (level, cena), ktera jeste nemas
--  * po novem levelu napise, co uz se muzes naucit a za kolik (bez zaznamu: kazdy sudy level = nova kouzla)
local ADDON, ns = ...
if not ns.enabled then return end
local pc, safe, safeNum = ns.pc, ns.safe, ns.safeNum

local T = {}
ns.Trainer = T

local function lvl() return safeNum(pc(UnitLevel, 'player')) or 1 end
local function cls() return select(2, pc(UnitClass, 'player')) end
local function money(c) return ns.coin and ns.coin(c) or (tostring(c) .. 'c') end

-- je otevreny trener tridy (ne profese)?
local function classTrainer()
  if IsTradeskillTrainer and pc(IsTradeskillTrainer) then return false end
  return GetNumTrainerServices ~= nil
end

local CAT = { available = true, unavailable = true, used = true, header = true }

-- GetTrainerServiceInfo vraci podle klienta (name, rank, typ) nebo (name, typ, ...): typ najdi podle slova
local function serviceInfo(i)
  local r = { pc(GetTrainerServiceInfo, i) }
  local name, rank, typ = safe(r[1]), nil, nil
  for k = 2, 4 do
    local v = safe(r[k])
    if type(v) == 'string' and v ~= '' then
      if CAT[v] then typ = typ or v elseif k == 2 then rank = v end
    end
  end
  return name, rank, typ
end

-- chybi kouzlu predpoklad mimo trenera (talent, napr. Pyroblast / Blast Wave bez fire talentu)?
local function missingAbility(i, sold)
  if not (GetTrainerServiceNumAbilityReq and GetTrainerServiceAbilityReq) then return false end
  local n = safeNum(pc(GetTrainerServiceNumAbilityReq, i)) or 0
  for j = 1, n do
    local ab, has = pc(GetTrainerServiceAbilityReq, i, j)
    ab = safe(ab)
    -- predchozi rank, ktery trener taky prodava, neva (naucis se ho cestou)
    if not has and not (type(ab) == 'string' and sold[ab]) then return true end
  end
  return false
end

function T.record()
  if not (ns.db and classTrainer()) then return end
  local n = safeNum(pc(GetNumTrainerServices)) or 0
  if n == 0 then return end
  local L = lvl()
  local rows, sold = {}, {}
  for i = 1, n do
    local name, rank, typ = serviceInfo(i)
    if type(name) == 'string' and typ ~= 'header' and typ ~= 'used' then
      rows[#rows + 1] = { i = i, name = name, rank = rank, typ = typ }
      sold[name] = true
      if rank then sold[name .. ' (' .. rank .. ')'] = true sold[name .. '(' .. rank .. ')'] = true end
    end
  end
  local list, seen = {}, {}
  for _, e in ipairs(rows) do
    local req = GetTrainerServiceLevelReq and safeNum(pc(GetTrainerServiceLevelReq, e.i)) or 0
    local cost = GetTrainerServiceCost and safeNum(pc(GetTrainerServiceCost, e.i)) or 0
    -- "unavailable" pri splnenem levelu = chybi talent / predpoklad -> to se u trenera nekoupi
    local blocked = e.typ == 'unavailable' and (req <= L or missingAbility(e.i, sold))
    local key = e.name .. '|' .. (e.rank or '') .. '|' .. req
    if not blocked and not seen[key] then
      seen[key] = true
      -- id a ikona: pro tooltip v prehledu dalsich levelu (LevelUp.lua)
      local tt = C_TooltipInfo and C_TooltipInfo.GetTrainerService and pc(C_TooltipInfo.GetTrainerService, e.i)
      local id = type(tt) == 'table' and safeNum(tt.id) or nil
      local icon = GetTrainerServiceIcon and safe(pc(GetTrainerServiceIcon, e.i)) or nil
      list[#list + 1] = { name = e.name, rank = e.rank, lvl = req, cost = cost, id = id, icon = icon }
    end
  end
  ns.db.trainSpells = { class = cls(), at = L, list = list, v = 2 }
end

-- co se uz muzes naucit: { {name, rank, lvl, cost} }, celkova cena, zaznam existuje?
function T.pending()
  local rec = ns.db and ns.db.trainSpells
  local L = lvl()
  if not (rec and rec.class == cls() and type(rec.list) == 'table') then return nil end
  local out, sum = {}, 0
  local seen = {}
  for _, e in ipairs(rec.list) do
    -- stary zaznam (pred v2): "unavailable" se ukladalo jako rank -> u splneneho levelu je to talent / predpoklad
    local stale = not rec.v and e.rank == 'unavailable' and (e.lvl or 0) <= (rec.at or 0)
    local key = tostring(e.name) .. '|' .. tostring(e.rank) .. '|' .. tostring(e.lvl)
    if not stale and not seen[key] and (e.lvl or 0) <= L then
      seen[key] = true
      out[#out + 1] = e sum = sum + (e.cost or 0)
    end
  end
  table.sort(out, function(a, b) return (a.lvl or 0) > (b.lvl or 0) end)
  return out, sum
end

function T.say(levelUp)
  if ns.db and ns.db.trainerTip == false then return end
  local list, sum = T.pending()
  local L = lvl()
  if L >= 60 and not (list and list[1]) then return end
  if list then
    if not list[1] then return end
    local names = {}
    for i, e in ipairs(list) do
      if i > 6 then names[#names + 1] = ('a dalsi %d'):format(#list - 6) break end
      names[#names + 1] = e.name .. (e.rank and (' (' .. e.rank .. ')') or '')
    end
    ns.toast(('|cffffd200Trener tridy:|r muzes se naucit %d %s za %s - %s'):format(#list, #list == 1 and 'kouzlo' or (#list < 5 and 'kouzla' or 'kouzel'),
      money(sum), table.concat(names, ', ')))
  elseif levelUp and L % 2 == 0 then
    -- bez zaznamu z trenera: v Classicu ma kazda trida nova kouzla / ranky na kazdem sudem levelu
    ns.toast('|cffffd200Trener tridy:|r novy level ' .. L .. ' - u trenera nejspis cekaji nova kouzla.', 'Interface\\Icons\\INV_Misc_Book_09')
  end
end

local f = CreateFrame('Frame')
for _, e in ipairs({ 'TRAINER_SHOW', 'TRAINER_UPDATE', 'TRAINER_CLOSED', 'PLAYER_LEVEL_UP', 'PLAYER_ENTERING_WORLD' }) do pcall(f.RegisterEvent, f, e) end
local greeted = false
f:SetScript('OnEvent', function(_, e)
  if e == 'TRAINER_SHOW' or e == 'TRAINER_UPDATE' or e == 'TRAINER_CLOSED' then
    if e ~= 'TRAINER_CLOSED' then pcall(T.record) end
  elseif e == 'PLAYER_LEVEL_UP' then
    if C_Timer then C_Timer.After(4, function() pcall(T.say, true) end) end
  elseif e == 'PLAYER_ENTERING_WORLD' and not greeted then
    greeted = true
    if C_Timer then C_Timer.After(12, function() pcall(T.say, false) end) end
  end
end)
