-- ClaudeMaster: pomocnik pro levelovani profesi (okno profese / TradeSkill)
--  * tlacitko "Vyrob": vybere recept, ktery ted nejlip zvedne skill (oranzovy > zluty > zeleny), a jednim klikem
--    vyrobi davku; kdyz recept behem vyroby zezelena a je jiny lepsi, davku zastavi
--  * dalsi kroky: co vyrabet pak
--  * nakupni seznam: co chybi na nejlepsi recepty (klik = kde to sehnat v Pruzkumnikovi)
--  * trener: kdyz jsi u stropu ranku
-- Kazdou vyrobu spousti klik hrace (Blizzard nedovoli vyrabet bez kliknuti).
local ADDON, ns = ...
if not ns.enabled then return end
local pc, safe, safeNum, safeBool = ns.pc, ns.safe, ns.safeNum, ns.safeBool

local C = {}
ns.Craft = C

local RANK = { optimal = 4, medium = 3, easy = 2, trivial = 1 }
local COLOR = { optimal = 'ffff8040', medium = 'ffffff00', easy = 'ff40c040', trivial = 'ff808080' }
local LABEL = { optimal = 'oranzovy - jisty bod', medium = 'zluty - casto bod', easy = 'zeleny - obcas bod', trivial = 'sedy - uz nic' }
local BATCH = { optimal = 10, medium = 5, easy = 3 }   -- kolik naraz (pak se znovu prehodnoti)

local function api(n) return _G[n] end
local function itemId(link) return type(link) == 'string' and tonumber(link:match('item:(%d+)')) or nil end

-- precte okno profese: { name, rank, max, list = { {i, name, kind, avail, reag = { {name, need, have, link} }, link} } }
local function scanOld()
  local GL, GN, GI = api('GetTradeSkillLine'), api('GetNumTradeSkills'), api('GetTradeSkillInfo')
  if not (GL and GN and GI) then return nil end
  local name, rank, max = pc(GL)
  name, rank, max = safe(name), safeNum(rank), safeNum(max)
  if not name or name == 'UNKNOWN' then return nil end
  local out = { name = name, rank = rank or 0, max = max or 0, list = {} }
  local NR, RI, RL, IL = api('GetTradeSkillNumReagents'), api('GetTradeSkillReagentInfo'), api('GetTradeSkillReagentItemLink'), api('GetTradeSkillItemLink')
  for i = 1, safeNum(pc(GN)) or 0 do
    local rn, kind, avail = pc(GI, i)
    rn, kind = safe(rn), safe(kind)
    if rn and kind and kind ~= 'header' and kind ~= 'subheader' then
      local r = { i = i, name = rn, kind = kind, avail = safeNum(avail) or 0, reag = {}, link = IL and safe(pc(IL, i)) }
      for j = 1, (NR and safeNum(pc(NR, i))) or 0 do
        local an, _, need, have = pc(RI, i, j)
        r.reag[#r.reag + 1] = { name = safe(an) or '?', need = safeNum(need) or 1, have = safeNum(have) or 0, link = RL and safe(pc(RL, i, j)) }
      end
      out.list[#out.list + 1] = r
    end
  end
  return out
end

-- novejsi rozhrani (Forever): C_TradeSkillUI, recepty podle ID
local DIFF = { [0] = 'optimal', [1] = 'medium', [2] = 'easy', [3] = 'trivial' }
local function itemCount(id)
  local f = (C_Item and C_Item.GetItemCount) or GetItemCount
  return f and safeNum(pc(f, id)) or 0
end
-- v bance (hra si to pamatuje i po zavreni banky - staci ji jednou otevrit)
local function bankCount(id)
  local f = (C_Item and C_Item.GetItemCount) or GetItemCount
  if not (f and id) then return 0 end
  local all = safeNum(pc(f, id, true)) or 0
  return math.max(0, all - itemCount(id))
end
C.bankCount = bankCount
-- cena z aukce (nejnizsi za kus, posledni videna); stara > 3 dny se nebere
function C.ahPrice(id)
  local t = id and ns.db and ns.db.ahPrice and ns.db.ahPrice[id]
  if not t then return nil end
  if time and t.at and time() - t.at > 3 * 86400 then return nil end
  return t.p
end
local function itemName(id)
  local f = (C_Item and C_Item.GetItemNameByID) or (C_Item and C_Item.GetItemInfo) or GetItemInfo
  return f and safe(pc(f, id)) or ('item ' .. id)
end
local function diffOf(info)
  local d = info.difficulty
  if type(d) == 'string' and RANK[d] then return d end
  if type(d) == 'number' and DIFF[d] then return DIFF[d] end
  local r = safeNum(info.relativeDifficulty)
  if r and DIFF[r] then return DIFF[r] end
  return nil
end
local function scanModern()
  local T = C_TradeSkillUI
  if not T then return nil end
  local name, rank, max
  if T.GetTradeSkillLine then
    local _, n, r, m = pc(T.GetTradeSkillLine)
    name, rank, max = safe(n), safeNum(r), safeNum(m)
  end
  if (not name or name == '') then
    for _, fn in ipairs({ 'GetChildProfessionInfo', 'GetBaseProfessionInfo' }) do
      local i = T[fn] and pc(T[fn])
      if type(i) == 'table' and safe(i.professionName) and safe(i.professionName) ~= '' then
        name, rank, max = safe(i.professionName), safeNum(i.skillLevel), safeNum(i.maxSkillLevel)
        break
      end
    end
  end
  if not name or name == '' or name == 'UNKNOWN' then return nil end
  local ids = (T.GetAllRecipeIDs and pc(T.GetAllRecipeIDs)) or (T.GetFilteredRecipeIDs and pc(T.GetFilteredRecipeIDs))
  if type(ids) ~= 'table' then return nil end
  local out = { name = name, rank = rank or 0, max = max or 0, list = {}, modern = true }
  for _, id in ipairs(ids) do
    local info = T.GetRecipeInfo and pc(T.GetRecipeInfo, id)
    if type(info) == 'table' and info.learned == false and safe(info.name) then
      -- neznamy recept (trener / recept z dropu): jen pro radu, co se naucit
      local kind = diffOf(info)
      -- odkud se uci (trener / vendor / drop) a zda splnujes pozadavky (skill)
      local src = T.GetRecipeSourceText and safe(pc(T.GetRecipeSourceText, id))
      src = type(src) == 'string' and src:gsub('|c%x%x%x%x%x%x%x%x', ''):gsub('|r', ''):gsub('|n', ' ') or nil
      local reqOk, reqSkill = true, nil
      local req = T.GetRecipeRequirements and pc(T.GetRecipeRequirements, id)
      for _, q in ipairs(type(req) == 'table' and req or {}) do
        if type(q) == 'table' then
          if q.met == false then reqOk = false end
          local nm = safe(q.name)
          local sk = type(nm) == 'string' and tonumber(nm:match('%((%d+)%)'))
          if sk then reqSkill = sk end
        end
      end
      if not reqSkill and src then reqSkill = tonumber(src:match('%((%d+)%)')) end
      out.unlearned = out.unlearned or {}
      out.unlearned[#out.unlearned + 1] = { i = id, name = safe(info.name), kind = kind or '?', icon = safe(info.icon), src = src,
        reqOk = reqOk, reqSkill = reqSkill, trainer = src and (src:find('[Tt]rainer') or src:find('[Tt]rener')) and true or false,
        link = T.GetRecipeItemLink and safe(pc(T.GetRecipeItemLink, id)) }
    elseif type(info) == 'table' and info.learned ~= false and safe(info.name) then
      local kind = diffOf(info)
      local r = { i = id, name = safe(info.name), kind = kind or 'trivial', avail = safeNum(info.numAvailable), reag = {},
        ups = safeNum(info.numSkillUps),
        icon = safe(info.icon), link = (T.GetRecipeItemLink and safe(pc(T.GetRecipeItemLink, id))) or safe(info.hyperlink) }
      if T.GetRecipeNumReagents and T.GetRecipeReagentInfo then
        for j = 1, safeNum(pc(T.GetRecipeNumReagents, id)) or 0 do
          local an, _, need, have = pc(T.GetRecipeReagentInfo, id, j)
          r.reag[#r.reag + 1] = { name = safe(an) or '?', need = safeNum(need) or 1, have = safeNum(have) or 0,
            link = T.GetRecipeReagentItemLink and safe(pc(T.GetRecipeReagentItemLink, id, j)) }
        end
      elseif T.GetRecipeSchematic then
        local sch = pc(T.GetRecipeSchematic, id, false)
        for _, slot in ipairs(type(sch) == 'table' and type(sch.reagentSlotSchematics) == 'table' and sch.reagentSlotSchematics or {}) do
          local rg = type(slot.reagents) == 'table' and slot.reagents[1]
          local iid = rg and safeNum(rg.itemID)
          if iid and (slot.reagentType == nil or slot.reagentType == 1 or (Enum and Enum.CraftingReagentType and slot.reagentType == Enum.CraftingReagentType.Basic)) then
            r.reag[#r.reag + 1] = { name = itemName(iid), need = safeNum(slot.quantityRequired) or 1, have = itemCount(iid), link = 'item:' .. iid }
          end
        end
      end
      -- kolik kusu vyrobis: hra (GetCraftableCount), jinak z materialu v taskach
      if not r.avail and T.GetCraftableCount then r.avail = safeNum(pc(T.GetCraftableCount, id)) end
      if not r.avail then
        local m
        for _, a in ipairs(r.reag) do local k = math.floor(a.have / math.max(1, a.need)) m = m and math.min(m, k) or k end
        r.avail = m or 0
      end
      out.list[#out.list + 1] = r
    end
  end
  return out
end
function C.scan()
  local s = scanOld()
  if s and #s.list > 0 then return s end
  return scanModern() or s
end
-- okno profese (stare TradeSkillFrame / nove ProfessionsFrame)
local function host()
  for _, n in ipairs({ 'TradeSkillFrame', 'ProfessionsFrame' }) do
    local fr = _G[n]
    if fr and fr.IsShown and fr:IsShown() then return fr end
  end
end

-- kolik materialu chybi na n kusu receptu
local function missing(r, n)
  local miss, total = {}, 0
  for _, a in ipairs(r.reag) do
    local m = a.need * n - a.have
    if m > 0 then
      local id = itemId(a.link)
      local v = id and ns.MobDB and ns.MobDB.isVendor and ns.MobDB.isVendor(id)
      miss[#miss + 1] = { name = a.name, n = m, have = a.have, link = a.link, vendor = v }
      -- material od vendora je snadny (jen koupit), ostatni (farmit / AH) tezky
      total = total + (v and m * 0.1 or m * 10)
    end
  end
  return miss, total
end
-- vyber: nejvyssi barva, ktera jde vyrobit; v ramci barvy nejmin materialu na kus (levnejsi)
local function cost(r) local c = 0 for _, a in ipairs(r.reag) do c = c + a.need end return c end
-- cena za bod skillu: material (vendor = nakupni cena, jinak co by dal vendor za prodej, vlastni polotovar = jeho material)
-- / ocekavany pocet bodu (oranzovy 1, zluty ~0.6, zeleny ~0.25) * body za kus
local CHANCE = { optimal = 1, medium = 0.6, easy = 0.25, trivial = 0 }
local priceCache = {}
local function sellPrice(id)
  local gi = (C_Item and C_Item.GetItemInfo) or GetItemInfo
  if not gi then return nil end
  return safeNum(select(11, pc(gi, id)))
end
local function unitCost(a, byName, depth)
  local id = itemId(a.link)
  local key = id or a.name
  if priceCache[key] then return priceCache[key] end
  local MD = ns.MobDB
  local v = id and MD and MD.vendorPrice and MD.vendorPrice(id)
  local own = byName[a.name]
  local ah = id and C.ahPrice(id)
  local c
  if v then c = ah and math.min(v, ah) or v
  elseif own and depth < 2 then
    c = 0
    for _, x in ipairs(own.reag) do c = c + x.need * (unitCost(x, byName, depth + 1) or 0) end
    if ah and ah < c then c = ah end   -- polotovar je v aukci levnejsi nez z vlastni suroviny
  elseif ah then c = ah
  else c = id and sellPrice(id) or nil end
  priceCache[key] = c or 0
  return c or 0
end
function C.pointCost(r, byName)
  local c = 0
  for _, a in ipairs(r.reag) do c = c + a.need * unitCost(a, byName, 0) end
  -- vyrobek jde prodat vendorovi: odecist (muze vyjit i zisk)
  local out = itemId(r.link)
  r.mat, r.sell = c, (out and sellPrice(out)) or 0
  r.ahSell = out and C.ahPrice(out) and math.floor(C.ahPrice(out) * 0.95) or nil   -- aukce si bere 5 %
  -- polotovary (Bolt...) se neprodavaji, pouziji se dal
  if byName and r.link and r.sell > 0 then
    for _, x in ipairs(byName.__reagNames or {}) do if x == r.name then r.sell = 0 break end end
  end
  c = c - r.sell
  r.cc = c
  local exp = (CHANCE[r.kind] or 0) * (r.ups or 1)
  if exp <= 0 then return nil end
  return c / exp
end
function C.plan(s)
  priceCache = {}
  local byNameP = {}
  for _, r in ipairs(s.list) do byNameP[r.name] = r end
  local used = {}
  for _, r in ipairs(s.list) do for _, a in ipairs(r.reag) do if byNameP[a.name] then used[a.name] = true end end end
  byNameP.__reagNames = {}
  for nm in pairs(used) do table.insert(byNameP.__reagNames, nm) end
  for _, r in ipairs(s.list) do r.ppt = C.pointCost(r, byNameP) end
  if ns.db then
    ns.db.craftOut = ns.db.craftOut or {}
    for _, r in ipairs(s.list) do
      local out = itemId(r.link)
      if out and r.kind ~= 'trivial' then ns.db.craftOut[out] = { n = r.name, m = math.floor(r.mat or 0), v = r.sell or 0 } end
    end
  end
  local can, cant = {}, {}
  for _, r in ipairs(s.list) do
    if (RANK[r.kind] or 0) >= 2 then table.insert(r.avail > 0 and can or cant, r) end
  end
  local function better(a, b)
    -- nejlevnejsi bod skillu (cena materialu / sance na bod); zeleny jen kdyz nic jineho
    if (a.kind == 'easy') ~= (b.kind == 'easy') then return b.kind == 'easy' end
    local pa, pb = math.floor(math.max(0, a.ppt or 1e9)), math.floor(math.max(0, b.ppt or 1e9))
    if pa ~= pb then return pa < pb end
    if RANK[a.kind] ~= RANK[b.kind] then return RANK[a.kind] > RANK[b.kind] end
    local ca, cb = cost(a), cost(b)
    if ca ~= cb then return ca < cb end
    return a.name < b.name
  end
  table.sort(can, better)
  -- co nejde: nejlepsi barva a nejmin chybejiciho materialu na par kusu (vendor / vlastni polotovar = skoro nic)
  local byName0 = {}
  for _, r in ipairs(s.list) do byName0[r.name] = r end
  for _, r in ipairs(cant) do
    local miss, t = missing(r, 5)
    r.vendorOnly = #miss > 0
    for _, m in ipairs(miss) do
      local own = byName0[m.name]
      if own and own.avail > 0 and not m.vendor then t = t - m.n * 9.5 m.own = true end
      if not m.vendor and not m.own then r.vendorOnly = false end
    end
    r.missTotal = t
  end
  table.sort(cant, function(a, b)
    if (RANK[a.kind] >= 3) ~= (RANK[b.kind] >= 3) then return RANK[a.kind] >= 3 end
    if a.vendorOnly ~= b.vendorOnly then return a.vendorOnly end
    if a.vendorOnly then
      local pa, pb = math.floor(math.max(0, a.ppt or 1e9)), math.floor(math.max(0, b.ppt or 1e9))
      if pa ~= pb then return pa < pb end
    end
    if RANK[a.kind] ~= RANK[b.kind] then return RANK[a.kind] > RANK[b.kind] end
    return a.missTotal < b.missTotal
  end)
  local best = can[1]
  -- zeleny recept nema smysl, kdyz chybi jen par veci na oranzovy / zluty
  if best and best.kind == 'easy' and cant[1] and RANK[cant[1].kind] > 2 and (cant[1].missTotal <= 6 or cant[1].vendorOnly) then best = nil end
  -- lepsi recept blokuje jen polotovar, ktery umis vyrobit (napr. Bolt of Linen Cloth): nejdriv polotovar
  local byName = {}
  for _, r in ipairs(s.list) do byName[r.name] = r end
  local prep
  for _, r in ipairs(cant) do
    if RANK[r.kind] < 3 or (best and RANK[r.kind] <= RANK[best.kind]) then break end
    -- kolik kusu dovoli material, ktery vyrobit nejde (napr. nit od vendora); max davka
    local cap = BATCH[r.kind] or 3
    for _, a in ipairs(r.reag) do
      if not byName[a.name] then cap = math.min(cap, math.floor(a.have / a.need)) end
    end
    local miss = cap > 0 and missing(r, cap) or {}
    local ok, first = #miss > 0, nil
    for _, m in ipairs(miss) do
      local src = byName[m.name]
      if not (src and src.avail > 0) then ok = false break end
      first = first or { recipe = src, n = math.min(m.n, src.avail), target = r }
    end
    if ok and first then prep = first break end
  end
  s.prep = prep
  return best, can, cant
end

------------------------------------------------------------------------------------------
-- Plan levelovani: sance na bod podle hranic barev (ForeverDB) a simulace po bodech skillu
------------------------------------------------------------------------------------------
-- sance na bod pri skillu sk: oranzovy 1, pak (seda - sk) / (seda - zluta), sedy 0
local function chanceAt(r, sk, rank)
  local MD = ns.MobDB
  local y, g
  if MD and MD.skillRange and type(r.i) == 'number' and r.i > 1000 then y, g = MD.skillRange(r.i) end
  if y and g and g > 0 then
    if sk >= g then return 0 end
    if sk < y or g <= y then return 1 end
    return (g - sk) / (g - y)
  end
  -- hranice nezname: jen podle dnesni barvy, max par bodu
  if sk > rank + 5 then return 0 end
  return CHANCE[r.kind] or 0
end
C.chanceAt = chanceAt
-- kolik kusu jeste (prumerne) da skill, nez recept zesedne
function C.remaining(r, rank)
  local n = 0
  for sk = rank, rank + 150 do
    local p = chanceAt(r, sk, rank)
    if p <= 0 then break end
    n = n + 1 / (p * math.max(1, r.ups or 1))
  end
  return n
end
-- barvy pro plan: 'all' = vse, 'oy' = oranzove + zlute, 'o' = jen oranzove (jisty bod)
function C.mode(s) return (ns.db and ns.db.craftMode and ns.db.craftMode[s.name]) or 'all' end
function C.setMode(s, m)
  ns.db.craftMode = ns.db.craftMode or {}
  ns.db.craftMode[s.name] = (m ~= 'all') and m or nil
end
-- sance s ohledem na zvolene barvy (zluta = do pulky mezi zlutou a sedou)
local function chanceMode(r, sk, rank, mode)
  local p = chanceAt(r, sk, rank)
  if mode == 'all' then return p end
  -- na dnesnim skillu plati barva ze hry (hranice z databaze se muzou o par bodu lisit)
  if sk == rank then
    if mode == 'o' then return r.kind == 'optimal' and math.max(p, 1) or 0 end
    return (r.kind == 'optimal' or r.kind == 'medium') and math.max(p, CHANCE[r.kind] or 0.6) or 0
  end
  if p <= 0 then return p end
  local MD = ns.MobDB
  local y, g
  if MD and MD.skillRange and type(r.i) == 'number' and r.i > 1000 then y, g = MD.skillRange(r.i) end
  if not (y and g) then
    -- hranice nezname: jen dnesni barva
    if mode == 'o' then return r.kind == 'optimal' and p or 0 end
    return (r.kind == 'optimal' or r.kind == 'medium') and p or 0
  end
  if sk < y then return p end                          -- oranzovy
  if mode == 'o' then return 0 end
  return (sk < math.floor((y + g) / 2)) and p or 0     -- zluty (zelena zacina v pulce)
end
-- kolik kusu jeste da skill v ramci zvolenych barev
function C.remaining(r, rank, mode)
  local n = 0
  for sk = rank, rank + 150 do
    local p = chanceMode(r, sk, rank, mode or 'all')
    if p <= 0 then break end
    n = n + 1 / (p * math.max(1, r.ups or 1))
  end
  return n
end
-- recept se smi v planu ukazat / pouzit podle zvolenych barev (dnesni barva)
function C.allowed(r, mode)
  if r.kind == 'trivial' then return false end
  if mode == 'o' then return r.kind == 'optimal' end
  if mode == 'oy' then return r.kind == 'optimal' or r.kind == 'medium' end
  return true
end
-- cilovy skill planu (nil = strop ranku)
function C.target(s)
  local t = ns.db and ns.db.craftTarget and ns.db.craftTarget[s.name]
  if t and t <= s.rank then return nil end
  return t
end
function C.setTarget(s, v)
  ns.db.craftTarget = ns.db.craftTarget or {}
  local top = (s.max and s.max > s.rank) and s.max or (s.rank + 75)
  if v and (v <= s.rank or v >= top) then v = nil end
  ns.db.craftTarget[s.name] = v
end
-- vybrane recepty (zaskrtnute); bez volby = oranzove a zlute
function C.selected(s, r)
  local t = ns.db and ns.db.craftSel and ns.db.craftSel[s.name]
  if t and t[r.name] ~= nil then return t[r.name] end
  return r.kind == 'optimal' or r.kind == 'medium'
end
function C.toggle(s, r)
  ns.db.craftSel = ns.db.craftSel or {}
  local t = ns.db.craftSel[s.name] or {}
  ns.db.craftSel[s.name] = t
  t[r.name] = not C.selected(s, r)
end
-- simulace: na kazdy bod skillu nejlevnejsi vybrany recept (cena kusu / sance); usek po useku
function C.simulate(s)
  local mode = C.mode(s)
  local sel = {}
  for _, r in ipairs(s.list) do if C.allowed(r, mode) and C.selected(s, r) then sel[#sel + 1] = r end end
  local segs, per, mats = {}, {}, {}
  local top = (s.max and s.max > s.rank) and s.max or (s.rank + 75)
  local tg = C.target(s)
  if tg and tg > s.rank and tg < top then top = tg end
  for sk = s.rank, top - 1 do
    local best, bc, bp
    for _, r in ipairs(sel) do
      local p = chanceMode(r, sk, s.rank, mode) * math.max(1, r.ups or 1)
      if p > 0 then
        -- zisk = cena 0 (jinak by vyhravaly zelene recepty jen kvuli vic kusum); pri shode vyssi sance
        -- + "cena za cas" na kazdy kus (5s + 20 % materialu), at plan nejede zelene recepty jen proto, ze na nich vydelas
        local c = (math.max(0, r.cc or 0) + 500 + 0.2 * (r.mat or 0)) / p
        if not bc or c < bc - 0.01 or (math.abs(c - bc) <= 0.01 and p > bp) then best, bc, bp = r, c, p end
      end
    end
    if not best then break end
    local seg = segs[#segs]
    if seg and seg.r == best then seg.to = sk + 1 seg.n = seg.n + 1 / bp
    else segs[#segs + 1] = { r = best, from = sk, to = sk + 1, n = 1 / bp } end
    per[best] = (per[best] or 0) + 1 / bp
  end
  -- material: soucet za vsechny kusy (cele kusy nahoru)
  local total, matT, sellT, crafts = 0, 0, 0, 0
  for r, n in pairs(per) do
    local k = math.ceil(n)
    crafts = crafts + k
    matT, sellT = matT + k * (r.mat or 0), sellT + k * (r.sell or 0)
    for _, a in ipairs(r.reag) do
      local key = a.name
      local e = mats[key] or { name = a.name, need = 0, have = a.have, link = a.link }
      e.need = e.need + a.need * k
      mats[key] = e
    end
    total = total + k * (r.cc or 0)
  end
  -- chybejici polotovar, ktery si vyrobis (Bolt of Mageweave z Mageweave Cloth): rozepsat na surovinu
  local byName = {}
  for _, r in ipairs(s.list) do byName[r.name] = r end
  for _, m in pairs(mats) do
    local miss = m.need - m.have
    local own = byName[m.name]
    if miss > 0 and own and #own.reag > 0 then
      m.craft = miss
      m.sub = {}
      for _, a in ipairs(own.reag) do
        m.sub[#m.sub + 1] = { name = a.name, need = a.need * miss, have = a.have, link = a.link }
      end
    end
  end
  return segs, mats, total, matT, sellT, crafts
end

------------------------------------------------------------------------------------------
-- Upgrady z vyroby (pro me i partaky s addonem) a ziskove recepty
------------------------------------------------------------------------------------------
local upCache = {}
local MANA = { WARRIOR = false, ROGUE = false }
local ENCH_SLOT = { cloak = 15, back = 15, chest = 5, boots = 8, feet = 8, bracer = 9, bracers = 9, wrist = 9, gloves = 10, hands = 10,
  shield = 17, weapon = 16, ['2h weapon'] = 16, ['two-handed weapon'] = 16, ['2-handed weapon'] = 16, head = 1, legs = 7, shoulder = 3 }
local SLOT_CZ = { [15] = 'plast', [5] = 'hrud', [8] = 'boty', [9] = 'naramky', [10] = 'rukavice', [17] = 'stit', [16] = 'zbran', [1] = 'hlava', [7] = 'nohy', [3] = 'ramena' }
-- text receptu / vyrobku: popis receptu (enchant) nebo radky tooltipu vyrobku (Use:)
local function recipeText(r)
  local T = C_TradeSkillUI
  local parts = {}
  local d = T and T.GetRecipeDescription and safe(pc(T.GetRecipeDescription, r.i))
  if type(d) == 'string' then parts[#parts + 1] = d end
  if r.link and C_TooltipInfo and C_TooltipInfo.GetHyperlink then
    local data = pc(C_TooltipInfo.GetHyperlink, r.link)
    for _, l in ipairs(type(data) == 'table' and type(data.lines) == 'table' and data.lines or {}) do
      local t = safe(l.leftText)
      if type(t) == 'string' and (t:find('^Use:') or t:find('^Equip:') or t:find('[Rr]estores')) then parts[#parts + 1] = t end
    end
  end
  return table.concat(parts, ' ')
end
-- enchant / lektvar / jidlo / obvaz: komu se hodi (staty podle vah, leceni kazdemu, mana kdo ji pouziva)
local function consumeInfo(r)
  local G = ns.Gear
  local text = recipeText(r)
  if text == '' then return nil end
  local lo = text:lower()
  local heal = lo:find('restores %d+ to %d+ health') or lo:find('heals %d+') or lo:find('restores %d+ health')
  local mana = lo:find('restores %d+ to %d+ mana') or lo:find('restores %d+ mana')
  local st = G and G.statsFromText and G.statsFromText(text) or {}
  local function useful(cls, w)
    if heal then return 1 end
    if mana then return (MANA[cls or ''] == false) and 0 or 1 end
    return (G and G.score) and G.score(st, w) or 0
  end
  local _, myCls = pc(UnitClass, 'player')
  local e = { r = r, kind = 'use' }
  -- enchant: slot a zda tam uz enchant je
  local slotWord = lo:match('enchant an? ([%a%- ]-) to') or lo:match('enchant an? ([%a%- ]-) so') or lo:match('enchant ([%a%- ]-) to')
  local slot = slotWord and ENCH_SLOT[slotWord:gsub('^%s+', ''):gsub('%s+$', '')]
  if slot then
    e.kind = 'ench'
    e.slot = slot
    local link = safe(pc(GetInventoryItemLink, 'player', slot))
    local en = type(link) == 'string' and link:match('item:%d+:(%d*)')
    e.free = type(link) == 'string' and (en == nil or en == '' or en == '0')
    e.noItem = type(link) ~= 'string'
  end
  local my = useful(safe(myCls), G and G.weights and G.weights())
  if my > 0.3 and not e.noItem then e.me = (e.kind == 'ench' and not e.free) and 0.01 or 0.05 e.meTag = true end
  local peers = {}
  for name, p in pairs((G and G.peers) or {}) do
    if GetTime() - (p.at or 0) < 900 then
      local v = useful(p.cls, G.weightsFor and G.weightsFor(p.spec, p.lvl))
      if v > 0.3 then peers[#peers + 1] = { name = name, pct = 0.05, tag = true } end
    end
  end
  if peers[1] then e.peers = peers end
  if not (e.meTag or e.peers) then return nil end
  e.score = (e.meTag and (e.kind == 'ench' and e.free and 2 or 1) or 0) + #peers * 0.5
  e.heal, e.mana = heal and true, mana and true
  return e
end
local function upInfo(r)
  local out = itemId(r.link)
  local key = out or ('r' .. tostring(r.i))
  local c = upCache[key]
  if c ~= nil then return c or nil end
  upCache[key] = false
  local G = ns.Gear
  if not (G and G.parse and G.compare) then return nil end
  local inst = C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant
  local loc = out and inst and select(4, pc(inst, out))
  if type(loc) ~= 'string' or loc == '' or loc == 'INVTYPE_BAG' or loc == 'INVTYPE_NON_EQUIP_IGNORE' then
    -- neni vybaveni: enchant / lektvar / jidlo / obvaz
    local e = consumeInfo(r)
    upCache[key] = e or false
    return e
  end
  local data = (C_TooltipInfo and C_TooltipInfo.GetHyperlink and pc(C_TooltipInfo.GetHyperlink, r.link))
    or (C_TooltipInfo and C_TooltipInfo.GetItemByID and pc(C_TooltipInfo.GetItemByID, out))
  local st, blocked, req, fl = G.parse(data)
  if not st then return nil end
  local e = { r = r, req = req, kind = 'gear' }
  if not blocked then
    local pct = safeNum(pc(G.compare, r.link, st))
    if pct and pct > 0.03 then e.me = pct end
  end
  if G.peerUps then
    local ok, l = pcall(G.peerUps, r.link, st, req, fl or {})
    if ok and type(l) == 'table' and l[1] then e.peers = l end
  end
  if not (e.me or e.peers) then return nil end
  e.score = (e.me or 0) + ((e.peers and e.peers[1] and (e.peers[1].pct or 0.3)) or 0) * 0.8
  upCache[key] = e
  return e
end
function C.upgrades(s)
  local out = {}
  for _, r in ipairs(s.list) do
    local ok, e = pcall(upInfo, r)
    if ok and e then e.r = r out[#out + 1] = e end
  end
  table.sort(out, function(a, b)
    if (a.r.avail > 0) ~= (b.r.avail > 0) then return a.r.avail > 0 end
    return a.score > b.score
  end)
  return out
end
function C.profits(s)
  local out = {}
  local used = {}
  for _, r in ipairs(s.list) do for _, a in ipairs(r.reag) do used[a.name] = true end end
  for _, r in ipairs(s.list) do
    if not used[r.name] and (r.mat or 0) > 0 then
      local price = r.ahSell or r.sell or 0
      local profit = price - r.mat
      if profit > 0 then out[#out + 1] = { r = r, profit = profit, price = price, ah = r.ahSell ~= nil } end
    end
  end
  table.sort(out, function(a, b)
    if (a.r.avail > 0) ~= (b.r.avail > 0) then return a.r.avail > 0 end
    return a.profit > b.profit
  end)
  return out
end
local upEv = CreateFrame('Frame')
pcall(upEv.RegisterEvent, upEv, 'PLAYER_EQUIPMENT_CHANGED')
upEv:SetScript('OnEvent', function() upCache = {} end)
function C.resetUps() upCache = {} end

-- pozadovany skill patternu z tooltipu hry ("Requires Tailoring (215)"); hra ho musi znat (jinak nil a zkusi se priste)
local preq = {}
function C.patternReq(pid)
  if preq[pid] ~= nil then return preq[pid] or nil end
  local data = C_TooltipInfo and C_TooltipInfo.GetItemByID and pc(C_TooltipInfo.GetItemByID, pid)
  local lines = type(data) == 'table' and data.lines
  if type(lines) ~= 'table' or not lines[2] then return nil end
  for _, l in ipairs(lines) do
    local t = safe(l.leftText)
    local v = type(t) == 'string' and t:match('^Requires [%a ]+ %((%d+)%)$')
    if v then preq[pid] = tonumber(v) return preq[pid] end
  end
  preq[pid] = false
  return nil
end

------------------------------------------------------------------------------------------
-- Okno vedle profese
------------------------------------------------------------------------------------------
local f, state
local place, offOf
local WHITE = 'Interface\\Buttons\\WHITE8X8'
-- chytre umisteni panelu vedle okna: vpravo / vlevo / pod / nad - prvni misto, ktere je na obrazovce
-- a neprekryva jine otevrene okno (profese, aukce, vendor, tasky, nase panely)
local AVOID = { 'ProfessionsFrame', 'TradeSkillFrame', 'AuctionHouseFrame', 'AuctionFrame', 'MerchantFrame', 'BankFrame',
  'ContainerFrameCombinedBags', 'ContainerFrame1', 'ContainerFrame2', 'ContainerFrame3', 'ContainerFrame4', 'ContainerFrame5',
  'ClaudeMasterCraft', 'ClaudeMasterCraftAH', 'ClaudeMasterCraftShop', 'ClaudeMasterRoute', 'CharacterFrame', 'WorldMapFrame' }
local function rectOf(fr)
  if not (fr and fr.IsShown and fr:IsShown() and fr.GetLeft and fr:GetLeft()) then return nil end
  local sc = (fr:GetEffectiveScale() or 1) / (UIParent:GetEffectiveScale() or 1)
  return { l = fr:GetLeft() * sc, r = fr:GetRight() * sc, t = fr:GetTop() * sc, b = fr:GetBottom() * sc }
end
local function overlap(a, b) return a.l < b.r - 2 and a.r > b.l + 2 and a.b < b.t - 2 and a.t > b.b + 2 end
function C.placeSmart(fr, hostFr, gap, rightOff)
  gap = gap or 4
  local h = rectOf(hostFr)
  fr:ClearAllPoints()
  if not h then fr:SetPoint('CENTER', UIParent, 'CENTER', 300, 0) return end
  local w, ht = fr:GetWidth(), fr:GetHeight()
  local W, H = UIParent:GetWidth(), UIParent:GetHeight()
  local cands = {
    { 'TOPLEFT', 'TOPRIGHT', (rightOff or 0) + gap, 0, h.r + (rightOff or 0) + gap, h.t },
    { 'TOPRIGHT', 'TOPLEFT', -gap, 0, h.l - gap - w, h.t },
    { 'TOPLEFT', 'BOTTOMLEFT', 0, -gap, h.l, h.b - gap },
    { 'BOTTOMLEFT', 'TOPLEFT', 0, gap, h.l, h.t + gap + ht },
  }
  local others = {}
  for _, n in ipairs(AVOID) do
    local o = _G[n]
    if o and o ~= fr and o ~= hostFr then local r = rectOf(o) if r then others[#others + 1] = r end end
  end
  local fallback
  for _, c in ipairs(cands) do
    local r = { l = c[5], r = c[5] + w, t = c[6], b = c[6] - ht }
    if r.l >= 0 and r.r <= W and r.b >= 0 and r.t <= H then
      fallback = fallback or c
      local ok = true
      for _, o in ipairs(others) do if overlap(r, o) then ok = false break end end
      if ok then fr:SetPoint(c[1], hostFr, c[2], c[3], c[4]) return end
    end
  end
  local c = fallback or cands[1]
  fr:SetPoint(c[1], hostFr, c[2], c[3], c[4])
end
local function accent2(a) local c = ns.THEME and ns.THEME.ui or { 0.3, 0.7, 1 } return c[1], c[2], c[3], a or 1 end
local function build()
  local T = ns.THEME
  f = CreateFrame('Frame', 'ClaudeMasterCraft', UIParent, 'BackdropTemplate')
  f:SetSize(300, 120)
  f:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
  f:SetBackdropColor(T.bg[1], T.bg[2], T.bg[3], 0.94) f:SetBackdropBorderColor(unpack(T.border))
  f:SetFrameStrata('HIGH') f:SetClampedToScreen(true)
  -- presouvani (tahem za okraj / nadpis) a zmena velikosti (roh); poloha se pamatuje relativne k oknu profese
  f:SetMovable(true) f:SetResizable(true) f:EnableMouse(true) f:RegisterForDrag('LeftButton')
  if f.SetResizeBounds then f:SetResizeBounds(240, 100, 700, 900) elseif f.SetMinResize then f:SetMinResize(240, 100) end
  f:SetScript('OnDragStart', f.StartMoving)
  f:SetScript('OnDragStop', function(self)
    self:StopMovingOrSizing()
    local h = host()
    if h and ns.db then ns.db.craftOff = offOf(self, h) end
    place()
  end)
  local grip = CreateFrame('Button', nil, f)
  grip:SetSize(14, 14) grip:SetPoint('BOTTOMRIGHT', -1, 1) grip:SetFrameLevel(f:GetFrameLevel() + 10)
  grip:SetNormalTexture('Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up')
  grip:SetHighlightTexture('Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight')
  grip:SetPushedTexture('Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down')
  grip:SetScript('OnMouseDown', function() f.sizing = true f:StartSizing('BOTTOMRIGHT') end)
  grip:SetScript('OnMouseUp', function()
    f:StopMovingOrSizing() f.sizing = false
    if ns.db then ns.db.craftW, ns.db.craftH = math.floor(f:GetWidth() + 0.5), math.floor(f:GetHeight() + 0.5) end
    local h = host()
    if h and ns.db then ns.db.craftOff = offOf(f, h) end
    C.refresh()
  end)
  grip:SetScript('OnDoubleClick', function()
    if ns.db then ns.db.craftW, ns.db.craftH, ns.db.craftOff = nil, nil, nil end
    C.refresh()
  end)
  grip:SetScript('OnEnter', function(self)
    GameTooltip:SetOwner(self, 'ANCHOR_TOP') GameTooltip:AddLine('Velikost panelu', 1, 1, 1)
    GameTooltip:AddLine('Tahni za roh. Panel presunes tahem za nadpis. Dvojklik = puvodni velikost i misto.', 0.8, 0.8, 0.8, true) GameTooltip:Show()
  end)
  grip:SetScript('OnLeave', function() GameTooltip:Hide() end)
  f.sizing = false
  f.title = f:CreateFontString(nil, 'OVERLAY', 'GameFontNormal') f.title:SetPoint('TOPLEFT', 10, -8)
  f.title:SetTextColor(unpack(T.title))
  f.skill = f:CreateFontString(nil, 'OVERLAY', 'GameFontHighlightSmall') f.skill:SetPoint('TOPRIGHT', -10, -10)
  -- zalozky: prehled / plan levelovani / upgrady / profit / nove recepty
  f.tabs = {}
  local TABS = { { 'over', 'Prehled', 'To nejdulezitejsi ze vsech kategorii.' },
    { 'plan', 'Plan', 'Plan levelovani: zaskrtnute recepty, barvy, cil, postup a material.' },
    { 'up', 'Hodi se', 'Co se hodi tobe nebo parte: lepsi vybaveni, enchanty, lektvary, jidlo, obvazy (partaci s addonem).' },
    { 'profit', 'Profit', 'Recepty, na kterych vydelas (aukce, kdyz cenu addon zna, jinak vendor) minus cena materialu.' },
    { 'new', 'Recepty', 'Nove recepty pro tvuj skill (trener / recept).' } }
  for i, d in ipairs(TABS) do
    local tb = CreateFrame('Button', nil, f, 'BackdropTemplate')
    tb:SetHeight(18)
    tb:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
    tb.t = tb:CreateFontString(nil, 'OVERLAY', 'GameFontHighlightSmall') tb.t:SetPoint('CENTER') tb.t:SetText(d[2])
    tb.key = d[1]
    tb:SetScript('OnClick', function(self) C.tab = self.key C.refresh() end)
    tb:SetScript('OnEnter', function(self)
      GameTooltip:SetOwner(self, 'ANCHOR_TOP') GameTooltip:AddLine(d[2], 1, 1, 1) GameTooltip:AddLine(d[3], 0.8, 0.8, 0.8, true) GameTooltip:Show()
    end)
    tb:SetScript('OnLeave', function() GameTooltip:Hide() end)
    f.tabs[i] = tb
  end
  f.layoutTabs = function()
    local w = (f:GetWidth() - 16 - 4 * 3) / #f.tabs
    for i, tb in ipairs(f.tabs) do
      tb:ClearAllPoints() tb:SetWidth(w) tb:SetPoint('TOPLEFT', 8 + (i - 1) * (w + 3), -26)
      local on = (C.tab or 'over') == tb.key
      tb:SetBackdropColor(accent2(on and 0.45 or 0.1)) tb:SetBackdropBorderColor(accent2(on and 1 or 0.45))
      tb.t:SetTextColor(on and 1 or 0.75, on and 1 or 0.78, on and 1 or 0.85)
    end
  end
  -- tlacitka barev planu (radek "Barvy")
  f.md = {}
  for i, d in ipairs({ { 'all', 'vse' }, { 'oy', 'O+Z' }, { 'o', 'O' } }) do
    local tb = CreateFrame('Button', nil, f, 'BackdropTemplate')
    tb:SetSize(34, 14)
    tb:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
    tb:SetFrameLevel(f:GetFrameLevel() + 20)   -- nad radky panelu (jinak klik chyti radek)
    tb.t = tb:CreateFontString(nil, 'OVERLAY', 'GameFontHighlightSmall') tb.t:SetPoint('CENTER') tb.t:SetText(d[2])
    tb.key = d[1]
    tb:SetScript('OnClick', function(self) if f.mdFn then f.mdFn(self.key) end end)
    tb:SetScript('OnEnter', function(self)
      GameTooltip:SetOwner(self, 'ANCHOR_TOP')
      GameTooltip:AddLine(({ all = 'Vsechny barvy (i zelene - vic kusu, levnejsi)', oy = 'Jen oranzove a zlute', o = 'Jen oranzove - kazdy kus = jisty bod' })[self.key], 1, 1, 1)
      GameTooltip:Show()
    end)
    tb:SetScript('OnLeave', function() GameTooltip:Hide() end)
    tb:Hide()
    f.md[i] = tb
  end
  -- tlacitka cile skillu (ukazi se na radku "Cil skillu")
  f.tg = {}
  local defs = { { 'm5', '-5' }, { 'm1', '-1' }, { 'p1', '+1' }, { 'p5', '+5' }, { 'max', 'max' } }
  for i, d in ipairs(defs) do
    local tb = CreateFrame('Button', nil, f, 'BackdropTemplate')
    tb:SetSize(d[1] == 'max' and 32 or 24, 14)
    tb:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
    tb:SetFrameLevel(f:GetFrameLevel() + 20)   -- nad radky panelu (jinak klik chyti radek)
    tb.t = tb:CreateFontString(nil, 'OVERLAY', 'GameFontHighlightSmall') tb.t:SetPoint('CENTER') tb.t:SetText(d[2])
    tb.key = d[1]
    tb:SetScript('OnClick', function(self) if f.tgFn then f.tgFn(self.key) end end)
    tb:Hide()
    f.tg[i] = tb
  end
  -- velke tlacitko "Vyrob"
  local b = CreateFrame('Button', nil, f, 'BackdropTemplate')
  b:SetPoint('TOPLEFT', 8, -50) b:SetPoint('TOPRIGHT', -8, -50) b:SetHeight(40)
  b:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
  b:SetBackdropColor(0.2, 0.45, 0.2, 0.55) b:SetBackdropBorderColor(0.35, 0.8, 0.35, 0.9)
  b.icon = b:CreateTexture(nil, 'ARTWORK') b.icon:SetSize(32, 32) b.icon:SetPoint('LEFT', 4, 0) b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  b.text = b:CreateFontString(nil, 'OVERLAY', 'GameFontHighlight') b.text:SetPoint('TOPLEFT', 42, -5) b.text:SetPoint('RIGHT', -6, 0)
  b.text:SetJustifyH('LEFT') b.text:SetWordWrap(false)
  b.sub = b:CreateFontString(nil, 'OVERLAY', 'GameFontHighlightSmall') b.sub:SetPoint('BOTTOMLEFT', 42, 5) b.sub:SetPoint('RIGHT', -6, 0)
  b.sub:SetJustifyH('LEFT') b.sub:SetWordWrap(false)
  b:SetHighlightTexture(WHITE, 'ADD') b:GetHighlightTexture():SetVertexColor(1, 1, 1, 0.08)
  b:SetScript('OnClick', function()
    if state and state.best and state.best.link and ns.isLinkClick() and ns.chatLink(state.best.link) then return end
    C.craft()
  end)
  b:SetScript('OnEnter', function(self)
    if not (state and state.best) then return end
    GameTooltip:SetOwner(self, 'ANCHOR_RIGHT')
    if state.best.link then pcall(GameTooltip.SetHyperlink, GameTooltip, state.best.link) else GameTooltip:AddLine(state.best.name) end
    GameTooltip:AddLine(' ')
    GameTooltip:AddLine('Klik = vyrobit davku. Kdyz recept zezelena a mas lepsi, vyroba se sama zastavi.', 0.55, 0.85, 1, true)
    GameTooltip:Show()
  end)
  b:SetScript('OnLeave', function() GameTooltip:Hide() end)
  f.btn = b
  -- radky: dalsi kroky, nakupni seznam, trener
  f.lines = {}
  for i = 1, 40 do
    local l = CreateFrame('Button', nil, f)
    l:SetHeight(16) l:SetPoint('LEFT', 10, 0) l:SetPoint('RIGHT', -10, 0)
    l.bg = l:CreateTexture(nil, 'BACKGROUND') l.bg:SetAllPoints() l.bg:SetColorTexture(1, 1, 1, 0)
    l.hl = l:CreateTexture(nil, 'HIGHLIGHT') l.hl:SetAllPoints() l.hl:SetColorTexture(1, 1, 1, 0.07)
    l.icon = l:CreateTexture(nil, 'ARTWORK') l.icon:SetSize(14, 14) l.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    l.text = l:CreateFontString(nil, 'OVERLAY', 'GameFontHighlightSmall') l.text:SetJustifyH('LEFT') l.text:SetWordWrap(false)
    l.right = l:CreateFontString(nil, 'OVERLAY', 'GameFontHighlightSmall') l.right:SetPoint('RIGHT', -2, 0) l.right:SetJustifyH('RIGHT')
    l.hline = l:CreateTexture(nil, 'ARTWORK') l.hline:SetTexture(WHITE) l.hline:SetHeight(1)
    l.hline:SetPoint('BOTTOMLEFT', 0, 1) l.hline:SetPoint('BOTTOMRIGHT', 0, 1)
    l:RegisterForClicks('LeftButtonUp', 'RightButtonUp')
    l:SetScript('OnClick', function(self, btn)
      if btn ~= 'RightButton' and self.link and ns.isLinkClick() and ns.chatLink(self.link) then return end
      if self.onClick then self.onClick(self, btn) end end)
    l:SetScript('OnEnter', function(self)
      if not (self.link or self.tip) then return end
      GameTooltip:SetOwner(self, 'ANCHOR_RIGHT')
      if self.link then pcall(GameTooltip.SetHyperlink, GameTooltip, self.link) end
      if self.tip then GameTooltip:AddLine(self.tip, 0.55, 0.85, 1, true) end
      GameTooltip:Show()
    end)
    l:SetScript('OnLeave', function() GameTooltip:Hide() end)
    f.lines[i] = l
  end
  f:Hide()
end

-- posun panelu vuci oknu profese (GW2_UI apod. okno profese zmensuje: prepocet meritek)
function offOf(fr, h)
  local fs, hs = fr:GetEffectiveScale() or 1, h:GetEffectiveScale() or 1
  local l, t, hr, ht = fr:GetLeft(), fr:GetTop(), h:GetRight(), h:GetTop()
  if not (l and t and hr and ht) then return nil end
  return { (l * fs - hr * hs) / fs, (t * fs - ht * hs) / fs }
end
local STRATA = { BACKGROUND = 1, LOW = 2, MEDIUM = 3, HIGH = 4, DIALOG = 5, FULLSCREEN = 6, FULLSCREEN_DIALOG = 7, TOOLTIP = 8 }
-- panel vzdy nad oknem profese (jinak po presunu zapadne za nej a nejde chytit)
local function raise(h)
  local hs = h and h.GetFrameStrata and h:GetFrameStrata()
  if hs and (STRATA[hs] or 0) >= STRATA.HIGH then
    f:SetFrameStrata(hs == 'TOOLTIP' and 'FULLSCREEN_DIALOG' or hs)
    f:SetFrameLevel(math.min(9000, (h:GetFrameLevel() or 1) + 30))
  else
    f:SetFrameStrata('HIGH')
  end
  if f.SetToplevel then f:SetToplevel(true) end
end
function place()
  local h = host()
  if h then raise(h) end
  -- stara ulozena poloha (bez prepoctu meritka) mohla byt mimo: zahodit jednou
  if ns.db and ns.db.craftOffV ~= 2 then ns.db.craftOff, ns.db.craftOffV = nil, 2 end
  local off = ns.db and ns.db.craftOff
  f:SetWidth((ns.db and ns.db.craftW) or 300)
  -- hrac si panel posunul: drzet jeho misto; jinak chytre (vpravo za svislymi tlacitky profesi, nebo jinde)
  if h and off then f:ClearAllPoints() f:SetPoint('TOPLEFT', h, 'TOPRIGHT', off[1], off[2])
  elseif h then C.placeSmart(f, h, 4, 52)
  else f:ClearAllPoints() f:SetPoint('RIGHT', UIParent, 'RIGHT', -300, 100) end
end

-- kde sehnat material: Pruzkumnik (ForeverDB) - detail itemu
-- kratka cena: nad 1g "1g 20s", nad 1s jen stribro, jinak copper (s ikonami minci)
local function shortCoin(c)
  c = math.floor(c + 0.5)
  if not ns.coin then return c .. 'c' end
  if c >= 10000 then return ns.coin(math.floor(c / 100) * 100) end
  if c >= 100 then return ns.coin(math.floor(c / 100 + 0.5) * 100) end
  return ns.coin(c)
end
local function ppt(r, plain)
  if not (r and r.ppt) then return '' end
  local t
  if r.ppt <= -1 then t = '|cff40ff60zisk \226\137\136' .. shortCoin(-r.ppt) .. '|r'
  elseif r.ppt < 1 then t = 'zdarma'
  else t = '\226\137\136' .. shortCoin(r.ppt) end
  return plain and (t .. '/bod') or (' |cff9aa6b8' .. t .. '|cff9aa6b8/bod|r')
end
local function findItem(link, name)
  local id = itemId(link)
  if not (id and ns.Explore and ns.Options and ns.Options.toggle) then ns.say('Material: ' .. tostring(name)) return end
  if ns.Route and not ns.Route.DB() then
    if not (ns.Route.available and ns.Route.available()) then ns.say('Kde sehnat ' .. tostring(name) .. ': potrebuje addon ForeverDB.') return end
    ns.Route.load()
  end
  ns.Options.toggle('explore')
  if ns.Options.exploreShow then ns.Options.exploreShow(ns.Explore.item(id)) end
end

function C.refresh()
  if not f then build() end
  if f.sizing then return end
  local s = C.scan()
  if not s or not (C.open or host()) then f:Hide() return end
  local best, can, cant = C.plan(s)
  state = { s = s, best = best }
  local prep = s.prep
  -- tlacitko dela prvni krok planu (stejne barvy, cil a zaskrtnute recepty jako plan)
  local planBuy, planN
  local segs = C.simulate(s)
  local first = segs[1]
  if first then
    local pr = first.r
    planN = math.max(1, math.ceil(first.n))
    if pr.avail > 0 then
      best, prep = pr, nil
    else
      best, prep = nil, nil
      local byName = {}
      for _, r in ipairs(s.list) do byName[r.name] = r end
      local miss = missing(pr, planN)
      local allOwnOrVendor, ownFirst = true, nil
      for _, m in ipairs(miss) do
        local own = byName[m.name]
        if own and own.avail > 0 then ownFirst = ownFirst or { recipe = own, n = math.min(m.n, own.avail), target = pr }
        elseif not m.vendor then allOwnOrVendor = false end
      end
      if ownFirst then prep = ownFirst
      elseif allOwnOrVendor and #miss > 0 then planBuy = pr end
      if not prep and not planBuy then planBuy = nil end
    end
    state.best = best
  end
  f.title:SetText('Levelovani: ' .. s.name)
  f.skill:SetText(('|cffffd200%d|r / %d'):format(s.rank, s.max))
  local b = f.btn
  if prep then
    state.best, state.n = prep.recipe, prep.n
    local tex = prep.recipe.icon or (api('GetTradeSkillIcon') and safe(pc(api('GetTradeSkillIcon'), prep.recipe.i)))
    b.icon:SetTexture(tex or 'Interface\\Icons\\INV_Misc_QuestionMark')
    b.text:SetText(('Vyrob %dx |cffffffff%s|r'):format(prep.n, prep.recipe.name))
    b.sub:SetText(('|cff9aa6b8polotovar na |c%s%s|r|cff9aa6b8 (%s)|r'):format(COLOR[prep.target.kind] or 'ffffffff', prep.target.name, LABEL[prep.target.kind] or ''))
    b:Enable() b:SetAlpha(1)
  elseif best then
    local n = math.min(best.avail, planN or BATCH[best.kind] or 1)
    state.n = n
    local tex = best.icon or (api('GetTradeSkillIcon') and safe(pc(api('GetTradeSkillIcon'), best.i)))
    b.icon:SetTexture(tex or 'Interface\\Icons\\INV_Misc_QuestionMark')
    b.text:SetText(('Vyrob %dx |c%s%s|r'):format(n, COLOR[best.kind] or 'ffffffff', best.name))
    b.sub:SetText(('|cff9aa6b8%s, mas na %d%s  -  %s|r'):format(best.kind == 'optimal' and 'oranzovy' or (best.kind == 'medium' and 'zluty' or 'zeleny'),
      best.avail, (best.ups and best.ups > 1) and (', +%d/kus'):format(best.ups) or '', ppt(best, true)))
    b:Enable() b:SetAlpha(1)
  else
    b.icon:SetTexture('Interface\\Icons\\INV_Misc_Bag_10')
    local useful = 0
    for _, r in ipairs(s.list) do if RANK[r.kind] >= 3 then useful = useful + 1 end end
    local buy = planBuy or (not first and cant[1] and RANK[cant[1].kind] >= 3 and cant[1].vendorOnly and cant[1])
    local buyN = planBuy and planN or 5
    if s.rank >= s.max and s.max > 0 then
      b.text:SetText('|cffffcc00Strop ranku - jdi k trenerovi|r') b.sub:SetText('')
    elseif buy then
      local m = missing(buy, buyN)
      local parts = {}
      for _, x in ipairs(m) do if x.vendor then parts[#parts + 1] = x.n .. 'x ' .. x.name end end
      for _, x in ipairs(m) do if not x.vendor then parts[#parts + 1] = '|cff40c040vyrob ' .. x.n .. 'x ' .. x.name .. '|r' end end
      b.text:SetText(('%dx |c%s%s|r'):format(buyN, COLOR[buy.kind] or 'ffffffff', buy.name))
      b.sub:SetText('|cffffd200kup u vendora:|r |cff9aa6b8' .. table.concat(parts, ', ') .. '  -  ' .. ppt(buy, true) .. '|r')
    elseif useful == 0 then
      b.text:SetText('|cffffcc00Zadny oranzovy / zluty recept|r') b.sub:SetText('|cff9aa6b8nove recepty u trenera|r')
    elseif first then
      b.text:SetText(('|cffff8855Chybi material na %dx|r |c%s%s|r'):format(planN, COLOR[first.r.kind] or 'ffffffff', first.r.name))
      b.sub:SetText('|cff9aa6b8co sehnat - viz nize (v planu)|r')
    else
      b.text:SetText('|cffff8855Chybi material|r') b.sub:SetText('|cff9aa6b8co sehnat - viz nize|r')
    end
    b:Disable() b:SetAlpha(0.7)
  end
  -- radky
  local rows = {}
  local function row(text, extra) extra = extra or {} extra.text = text rows[#rows + 1] = extra end
  local function head(t, tip, tab) rows[#rows + 1] = { head = t, text = '', tip = tip, right = tab and '|cff9aa6b8vice >|r' or nil,
    onClick = tab and function() C.tab = tab C.refresh() end or nil } end
  local function icn(link) local id = itemId(link) local f2 = (C_Item and C_Item.GetItemIconByID) or GetItemIcon return id and f2 and safe(pc(f2, id)) or nil end
  local function col(r, t) return ('|c%s%s|r'):format(COLOR[r.kind] or 'ffffffff', t or r.name) end
  local G = '|cff9aa6b8'
  local TRAIN = 'Interface\\GossipFrame\\TrainerGossipIcon'
  local tab = C.tab or 'over'
  C.planMode = tab == 'plan'
  f.layoutTabs()
  local top = (s.max and s.max > s.rank) and s.max or (s.rank + 75)
  local md = C.mode(s)
  local segs, mats, total, matT, sellT, crafts = C.simulate(s)

  -- nove recepty pro tvuj skill (neumis, byly by oranzove)
  local un = {}
  local MD = ns.MobDB
  for _, r in ipairs(s.unlearned or {}) do
    local y, g
    if MD and MD.skillRange and type(r.i) == 'number' then y, g = MD.skillRange(r.i) end
    if y and g and y > s.rank and y <= s.rank + 30 and g > s.rank then r.yellowAt = y un[#un + 1] = r end
  end
  table.sort(un, function(a, b) if a.yellowAt ~= b.yellowAt then return a.yellowAt > b.yellowAt end return a.name < b.name end)
  -- upgrady (pro me + partaky s addonem) a profit
  local ups = C.upgrades(s)
  local profits = C.profits(s)

  -- dalsi rank (Journeyman / Expert / Artisan): od kdy a u koho (Expert / Artisan trener z ForeverDB)
  local PWORD = { Tailoring = 'Tailor', Blacksmithing = 'Blacksmith', Leatherworking = 'Leatherworker', Alchemy = 'Alchemist',
    Enchanting = 'Enchanter', Engineering = 'Engineer', Cooking = 'Cook', ['First Aid'] = 'First Aid', Fishing = 'Fisherman',
    Herbalism = 'Herbalist', Mining = 'Miner', Skinning = 'Skinner', Jewelcrafting = 'Jewelcrafter' }
  -- Forever: dalsi rank az na stropu (overeno u Artisanu - Georgio Bolero ho na 205/225 nenabidl); level jako v classicu
  local RANKS = { [75] = { 'Journeyman', 75, 10 }, [150] = { 'Expert', 150, 20 }, [225] = { 'Artisan', 225, 35 } }
  local rankShown = false
  local function rankRows()
    local rk = RANKS[s.max]
    if rankShown or not rk then return end
    rankShown = true
    local lvl = safeNum(pc(UnitLevel, 'player')) or 1
    if s.rank < rk[2] then
      -- jeste ne: rict od kdy (at hrac nehleda trenera zbytecne)
      row(('%s %saz na %d (strop)|r'):format(rk[1], G, rk[2]), { icon = TRAIN,
        tip = ('Na Foreveru se %s uci az na stropu ranku (%d). Do te doby zlute recepty a patterny.'):format(rk[1], rk[2]) })
      return
    end
    row(('|cff40ff60Muzes se naucit %s|r %s(strop %d)|r'):format(rk[1], G, s.max + 75), { icon = TRAIN,
      right = lvl >= rk[3] and '' or ('|cffff8855od lvl %d|r'):format(rk[3]),
      tip = ('%s: na stropu ranku (%d) a od levelu %d. Novy rank zvedne strop skillu a trener pak nabidne nove recepty.'):format(rk[1], rk[2], rk[3]) })
    if rk[1] == 'Journeyman' then return end
    local word = PWORD[s.name]
    local myF = safe(pc(UnitFactionGroup, 'player')) == 'Horde' and 'H' or 'A'
    local n = 0
    for _, t in ipairs((MD and MD.trainers and word) and MD.trainers(word) or {}) do
      if t.sub:find(rk[1]) and (t.fac:find(myF) or t.fac == 'AH') then
        n = n + 1
        if n > 3 then break end
        local zone = t.map and t.map > 0 and C_Map and C_Map.GetMapInfo and pc(C_Map.GetMapInfo, t.map)
        zone = type(zone) == 'table' and safe(zone.name) or nil
        row(('%s %s<%s>|r'):format(t.name, G, t.sub), { indent = 14, icon = 'Interface\\Icons\\INV_Misc_Head_Human_01', right = zone and (G .. zone .. '|r') or '',
          tip = 'Klik = detail trenera a sipka na mape (Pruzkumnik).',
          onClick = function()
            if ns.Route and not ns.Route.DB() and ns.Route.available and ns.Route.available() then ns.Route.load() end
            if ns.Explore and ns.Options and ns.Options.toggle then
              ns.Options.toggle('explore')
              if ns.Options.exploreShow then ns.Options.exploreShow(ns.Explore.npc(t.id)) end
            end
          end })
      end
    end
  end
  local function planSummary()
    if segs[1] then
      row(('|cffffffff%d -> %d|r  %s%d vyrob|r'):format(segs[1].from, segs[#segs].to, G, crafts), {
        right = total < 0 and ('|cff40ff60zisk \226\137\136' .. shortCoin(-total) .. '|r') or ('|cffffd200\226\137\136' .. shortCoin(total) .. '|r'),
        tip = ('Material \226\137\136%s, prodej vyrobku vendorovi \226\137\136%s. Barvy: %s.'):format(shortCoin(matT), shortCoin(sellT),
          md == 'o' and 'jen oranzove' or (md == 'oy' and 'oranzove + zlute' or 'vse')) })
    else
      row(G .. 'Zadny vybrany recept uz nedava skill.|r', { icon = TRAIN })
      -- co dal: zlute recepty / nove recepty (trener vs pattern) / dalsi rank
      if md ~= 'all' then
        local yel, rem = 0, 0
        for _, r in ipairs(s.list) do
          if (md == 'o' and r.kind == 'medium') or (md == 'oy' and r.kind == 'easy') then yel = yel + 1 rem = rem + C.remaining(r, s.rank, md == 'o' and 'oy' or 'all') end
        end
        if yel > 0 then
          row(('Prepnout na %s: %d receptu (%s%d ks)'):format(md == 'o' and '|cffffff00O+Z|r' or 'vse', yel, '\226\137\136', math.floor(rem + 0.5)),
            { icon = 'Interface\\Buttons\\UI-GuildButton-PublicNote-Up', tip = 'Klik = zmenit barvy planu.',
              onClick = function() C.setMode(s, md == 'o' and 'oy' or 'all') C.refresh() end })
        end
      end
      local tr, pt = 0, 0
      for _, r in ipairs(un) do if not r.later then if r.pid then pt = pt + 1 else tr = tr + 1 end end end
      if tr + pt > 0 then
        row(('Nove oranzove recepty: %d %s(trener %d, pattern %d)|r'):format(tr + pt, G, tr, pt),
          { icon = TRAIN, tip = 'Klik = zalozka Recepty (u kazdeho, odkud se uci).', onClick = function() C.tab = 'new' C.refresh() end })
      end
      rankRows()
    end
  end
  -- upozorneni, kde zvolene barvy dojdou (az za krokem planu)
  local function planWarn()
    if segs[1] and segs[#segs].to < (C.target(s) or top) then
      row(('|cffffcc00Od %d uz %s|r'):format(segs[#segs].to, md == 'o' and 'neni oranzovy recept' or (md == 'oy' and 'neni oranz. ani zluty' or 'nic nedava skill')),
        { icon = TRAIN, tip = 'Nove recepty u trenera nebo z receptu (zalozka Recepty).' })
    end
  end
  local function upRows(lim)
    for i, u in ipairs(ups) do
      if lim and i > lim then break end
      local who = {}
      if u.kind == 'gear' then
        if u.me then who[#who + 1] = ('|cff40ff60ty +%d %%|r'):format(math.floor(u.me * 100 + 0.5)) end
        for k, p2 in ipairs(u.peers or {}) do
          if k > 2 then break end
          who[#who + 1] = ('|cff66ccff%s|r %s'):format(p2.name, p2.empty and '|cff40ff60novy slot|r' or ('|cff40ff60+%d %%|r'):format(math.floor(p2.pct * 100 + 0.5)))
        end
      else
        if u.meTag then who[#who + 1] = '|cff40ff60ty|r' .. ((u.kind == 'ench' and u.free) and ' |cffffd200(volny slot)|r' or '') end
        for k, p2 in ipairs(u.peers or {}) do if k <= 3 then who[#who + 1] = '|cff66ccff' .. p2.name .. '|r' end end
      end
      local what = u.kind == 'ench' and ('Enchant: %s%s.'):format(SLOT_CZ[u.slot] or '?', u.free and ' - mas ho bez enchantu' or ' - uz tam nejaky enchant mas')
        or (u.kind == 'use' and (u.heal and 'Leceni - hodi se kazdemu.' or (u.mana and 'Mana - pro classy s manou.' or 'Staty, ktere tvuj / jejich build vyuzije.')) or nil)
      row(col(u.r), { icon = u.r.icon or icn(u.r.link), right = table.concat(who, '  '), link = u.r.link,
        tip = (what and (what .. '\n') or '') .. (u.r.avail > 0 and ('Material mas na %d ks.'):format(u.r.avail) or 'Material zatim nemas.') .. (u.req and (' Od levelu %d.'):format(u.req) or '') })
    end
    if not ups[1] then row(G .. 'Nic, co by se hodilo tobe nebo parte.|r') end
    -- parta: maji partaci data addonu? (bez nich nejde porovnat)
    local ps = ns.Gear and ns.Gear.partyStatus and ns.Gear.partyStatus() or {}
    if ps[1] then
      local found = {}
      for _, u in ipairs(ups) do for _, p2 in ipairs(u.peers or {}) do found[p2.name] = true end end
      local parts = {}
      for _, p2 in ipairs(ps) do
        parts[#parts + 1] = '|cff66ccff' .. p2.name .. '|r ' .. (not p2.data and '|cffff8855bez dat addonu|r'
          or (found[p2.name] and '|cff40ff60ma upgrady|r' or G .. 'nic lepsiho|r'))
      end
      local D = ns.Duo or {}
      row(G .. 'Parta:|r ' .. table.concat(parts, ', '), { tip = 'Porovnani pro partaky jde jen s jejich ClaudeMasterem (posila vybaveni kazdych 5 min, '
        .. 'chybejici data si addon od partaka sam vyzada). "nic lepsiho" = zadny vyrobek neni lepsi nez to, co ma na sobe, nebo ho jeho trida nemuze nosit.'
        .. ('\nTvoje odeslani: %d ok, %d chyb%s.'):format(D.sent or 0, D.fail or 0, D.failWhy and (' (' .. D.failWhy .. ')') or '')
        .. (ns.Gear.shareOk and (' Vybaveni naposledy odeslano pred %d s.'):format(GetTime() - ns.Gear.shareOk) or ' Vybaveni zatim neodeslano.')
        .. '\nKdyz "bez dat" nezmizi, at partak napise /cm duo (ukaze chyby odesilani).' })
    end
  end
  local function profitRows(lim)
    for i, p2 in ipairs(profits) do
      if lim and i > lim then break end
      row(col(p2.r), { icon = p2.r.icon or icn(p2.r.link), link = p2.r.link,
        right = ('|cff40ff60+%s|r %s/ks %s|r'):format(shortCoin(p2.profit), G, p2.ah and '|cffffd200aukce' or 'vendor'),
        tip = ('Prodej \226\137\136%s (%s), material \226\137\136%s. Material mas na %d ks.%s'):format(shortCoin(p2.price), p2.ah and 'aukce po 5% poplatku' or 'vendor',
          shortCoin(p2.r.mat or 0), p2.r.avail, p2.ah and '' or ' Cenu v aukci addon nezna - vyhledej vyrobek v aukci.') })
    end
    if not profits[1] then row(G .. 'Zadny recept neni ziskovy (podle znamych cen). Vyhledej vyrobky v aukci.|r') end
  end
  -- zdroj noveho receptu + nejblizsi misto (vendor / drop) od hrace
  local R = ns.Route
  local me = R and R.playerPos and R.playerPos()
  for _, r in ipairs(un) do
    local pid, src, pts, req
    if MD and MD.patternFor then pid, src, pts, req = MD.patternFor(r.name) end
    -- pozadovany skill: databaze nema -> tooltip patternu ("Requires Tailoring (215)"), jinak odhad (zluta - 15)
    if not req and pid then req = C.patternReq(pid) end
    r.reqEst = false
    if not req and r.yellowAt then req = r.yellowAt - 15 r.reqEst = true end
    r.pid, r.src, r.near, r.nearD, r.req = pid, src or '', nil, nil, req
    r.later = req and req > s.rank or false
    for _, p in ipairs(pts or {}) do
      local w = R and R.world and R.world(p.map, p.x, p.y)
      local d = (w and me and R.dist) and R.dist(me, w) or nil
      if w and (not r.nearD or (d or 99999) < r.nearD) then r.near, r.nearD = { map = p.map, x = p.x, y = p.y, w = w, kind = p.kind, npc = p.npc }, d or 99999 end
    end
  end
  -- serazeni: nejblizsi zdroj nahore (stejny kontinent), pak ostatni patterny, pak trener
  table.sort(un, function(a, b)
    -- na ktere jeste nemas skill (pattern od 215 apod.) az na konec
    if a.later ~= b.later then return not a.later end
    if a.later then if a.req ~= b.req then return a.req < b.req end return a.name < b.name end
    local da, db = a.nearD or (a.pid and 1e6 or 2e6), b.nearD or (b.pid and 1e6 or 2e6)
    if da ~= db then return da < db end
    return a.yellowAt > b.yellowAt
  end)
  local function srcOf(r)
    if not r.pid then return '|cff66ccfftrener|r' end
    if r.near then
      local zone = R.mapName and R.mapName(r.near.map) or '?'
      local dist = (r.nearD and r.nearD < 99999) and (math.floor(r.nearD + 0.5) .. ' yd') or zone
      return ('|cffffd200%s|r %s%s|r'):format(r.near.kind == 'v' and 'vendor' or 'drop', G, dist)
    end
    local w = {}
    if r.src:find('v') then w[#w + 1] = 'vendor' end
    if r.src:find('d') then w[#w + 1] = 'drop' end
    if r.src:find('q') then w[#w + 1] = 'quest' end
    return '|cffffd200pattern|r ' .. G .. (w[1] and table.concat(w, '/') or '?') .. '|r'
  end
  local function newRows(lim)
    for i, r in ipairs(un) do
      if lim and i > lim then break end
      local nm = '?'
      if r.near and R and R.DB and R.DB() and R.npcName then local ok, x = pcall(R.npcName, 'c' .. r.near.npc) if ok and x then nm = x end end
      local who = r.near and ((r.near.kind == 'v' and 'Prodava ' or 'Pada z ') .. nm .. ', ' .. (R.mapName and R.mapName(r.near.map) or '?')) or nil
      if r.later and not (un[i - 1] and un[i - 1].later) then
        rows[#rows + 1] = { head = 'Pozdeji (az budes mit skill)', text = '', tip = 'Pattern jde naucit az od urciteho skillu (u obchodnika je cerveny).' }
      end
      local name = r.later and ('|cff808080%s|r'):format(r.name) or ('|cffff8040%s|r'):format(r.name)
      local rt = r.later and ('|cffff8855%sod %d|r'):format(r.reqEst and 'asi ' or '', r.req) or (srcOf(r) .. '  ' .. G .. ('do %d|r'):format(r.yellowAt))
      row(name, { icon = r.icon, right = rt, link = r.link,
        tip = r.pid and ((who and (who .. '.\n') or '') .. 'Klik = sipka k nejblizsimu zdroji, pravy klik = pattern v Pruzkumniku (vsichni vendori / dropy).')
          or 'Uci se u trenera (nebo ho tvuj trener nema - pak pattern / vyssi rank).',
        onClick = r.pid and function(_, btn)
          if btn ~= 'RightButton' and r.near and R and R.waypoint then R.waypoint(r.near, 'Pattern: ' .. r.name)
          else findItem('item:' .. r.pid, r.name) end
        end or nil })
    end
    if not un[1] then row(G .. 'Zadne nove recepty pro tvuj skill (nebo je ForeverDB nezna).|r') end
  end


  if tab == 'over' then
    head('Levelovani', 'Plan levelovani - podrobnosti v zalozce Plan.', 'plan')
    rankRows()
    planSummary()
    -- dalsi krok + co na nej chybi
    if segs[1] then
      local g = segs[1]
      row(('Dalsi: |cffffffff%dx|r %s'):format(math.ceil(g.n), col(g.r)), { icon = g.r.icon, right = G .. ('%d-%d|r'):format(g.from, g.to), link = g.r.link })
      local miss = missing(g.r, math.ceil(g.n))
      for _, m in ipairs(miss) do
        local own
        for _, x in ipairs(s.list) do if x.name == m.name then own = x end end
        row(('%dx %s'):format(m.n, m.name), { indent = 14, icon = icn(m.link),
          right = own and '|cff40c040vyrobis|r' or (m.vendor and '|cffffd200vendor|r' or '|cffff8855chybi|r'),
          link = m.link, tip = 'Klik = kde sehnat', onClick = function() findItem(m.link, m.name) end })
      end
    end
    planWarn()
    head('Hodi se', 'Vybaveni lepsi nez mas, enchanty, lektvary, jidlo... pro tebe i partaky s addonem.', 'up')
    upRows(3)
    head('Profit', 'Recepty, na kterych vydelas.', 'profit')
    profitRows(3)
    local nowN = 0 for _, r in ipairs(un) do if not r.later then nowN = nowN + 1 end end
    head(('Nove recepty (%d)'):format(nowN), 'Recepty, ktere neumis, muzes se je ted naucit a byly by pro tebe oranzove.', 'new')
    newRows(3)
  elseif tab == 'up' then
    head('Hodi se tobe / parte', 'Vybaveni: porovnani podle vah gearu buildu. Enchanty, lektvary, jidlo: staty podle vah, leceni kazdemu, mana classam s manou. Partaci podle dat jejich addonu.')
    upRows(nil)
  elseif tab == 'profit' then
    head('Ziskove recepty', 'Prodej (aukce po 5% poplatku, kdyz addon cenu videl, jinak vendor) minus cena materialu.')
    profitRows(nil)
  elseif tab == 'new' then
    local nowN = 0 for _, r in ipairs(un) do if not r.later then nowN = nowN + 1 end end
    head(('Nove recepty pro tvuj skill (%d)'):format(nowN), 'Recepty, ktere neumis a byly by pro tebe oranzove. Uci se u trenera, nebo z receptu (vendor / drop).')
    newRows(nil)
  elseif tab == 'plan' then
    head('Nastaveni')
    local tg = C.target(s) or top
    row(('Barvy  %s'):format(md == 'o' and '|cffff8040oranzove|r' or (md == 'oy' and '|cffff8040oranz.|r + |cffffff00zlute|r' or G .. 'vse|r')),
      { modes = function(m) C.setMode(s, m) C.refresh() end })
    row(('Cil  |cffffffff%d|r %s(+%d)|r'):format(tg, G, tg - s.rank),
      { controls = function(btn)
          local cur = C.target(s) or top
          if btn == 'm5' then C.setTarget(s, math.max(s.rank + 1, cur - 5))
          elseif btn == 'p5' then C.setTarget(s, math.min(top, cur + 5))
          elseif btn == 'm1' then C.setTarget(s, math.max(s.rank + 1, cur - 1))
          elseif btn == 'p1' then C.setTarget(s, math.min(top, cur + 1))
          else C.setTarget(s, nil) end
          C.refresh()
        end })
    -- seznam receptu se zaskrtnutim
    local list = {}
    for _, r in ipairs(s.list) do if C.allowed(r, md) then list[#list + 1] = r end end
    table.sort(list, function(a, b) if RANK[a.kind] ~= RANK[b.kind] then return RANK[a.kind] > RANK[b.kind] end return a.name < b.name end)
    head('Recepty v planu', 'Klik na recept = pridat / odebrat z planu. Recepty mimo zvolene barvy jsou schovane.')
    for _, r in ipairs(list) do
      local on = C.selected(s, r)
      local rem = C.remaining(r, s.rank, md)
      row(on and col(r) or ('|cff808080' .. r.name .. '|r'), { icon = on and 'Interface\\Buttons\\UI-CheckBox-Check' or 'Interface\\Buttons\\UI-CheckBox-Up',
        right = G .. ('\226\137\136%d ks|r'):format(math.floor(rem + 0.5)) .. ppt(r),
        link = r.link, tip = 'Klik = pridat / odebrat z planu', onClick = function() C.toggle(s, r) C.refresh() end })
    end
    head(segs[1] and ('Plan  %d -> %d'):format(segs[1].from, segs[#segs].to) or 'Plan')
    planSummary()
    if segs[1] then
      for _, g in ipairs(segs) do
        row(('|cffffffff%dx|r %s'):format(math.ceil(g.n), col(g.r)), { icon = g.r.icon, right = G .. ('%d-%d|r'):format(g.from, g.to), link = g.r.link })
      end
      planWarn()
      head('Material')
      local ml = {}
      for _, m in pairs(mats) do ml[#ml + 1] = m end
      table.sort(ml, function(a, b) return a.name < b.name end)
      local planMats = {}
      for _, m in ipairs(ml) do
        local mid = itemId(m.link)
        m.bank = bankCount(mid)
        local miss = m.need - m.have - m.bank
        if mid then planMats[mid] = { name = m.name, need = m.need } end
        for _, sb in ipairs(m.sub or {}) do local sid = itemId(sb.link) if sid then planMats[sid] = { name = sb.name, need = sb.need } end end
        local vend = mid and ns.MobDB and ns.MobDB.isVendor and ns.MobDB.isVendor(mid)
        local st
        if miss > 0 then st = ('|cffff8855chybi %d|r'):format(miss) .. (vend and ' |cffffd200vendor|r' or '')
        else st = '|cff40c040mas|r' end
        if m.bank > 0 then st = ('|cff66ccff%d v bance|r  '):format(m.bank) .. st end
        -- dalsi postavy na uctu (Account.lua)
        if miss > 0 and mid and ns.Account then
          local l2 = ns.Account.elsewhere(mid)
          local alt = 0
          for _, e in ipairs(l2) do if not e.mine then alt = alt + e.bags + e.bank end end
          if alt > 0 then st = ('|cffb48cff%d u altu|r  '):format(alt) .. st end
        end
        row(('%dx %s'):format(m.need, m.name), { icon = icn(m.link), right = st,
          link = m.link, tip = 'Klik = kde sehnat', onClick = function() findItem(m.link, m.name) end })
        -- aukce: koupit polotovar hotovy, nebo vyrobit ze surovin? (ceny z posledni navstevy AH)
        if m.sub and m.sub[1] and miss > 0 and mid then
          local pI, raw, ok = C.ahPrice(mid), 0, true
          for _, sb in ipairs(m.sub) do
            local pr = C.ahPrice(itemId(sb.link))
            if pr then raw = raw + pr * sb.need / math.max(1, m.craft or 1) else ok = false end
          end
          if pI and ok and raw > 0 then
            local better = pI < raw * 0.95
            row(better and ('|cffffd200AH: koupit %s hotove je levnejsi|r'):format(m.name) or '|cff40c040AH: vyrobit ze surovin je levnejsi|r',
              { indent = 14, right = ('%s vs %s'):format(shortCoin(pI), shortCoin(raw)),
                tip = ('Za kus: hotovy %s z aukce, suroviny %s.'):format(shortCoin(pI), shortCoin(raw)) })
          end
        end
        for _, sb in ipairs(m.sub or {}) do
          local sbank = bankCount(itemId(sb.link))
          local sm = sb.need - sb.have - sbank
          row(('|cff40c040vyrob %dx|r z %dx %s'):format(m.craft, sb.need, sb.name), { indent = 14, icon = icn(sb.link),
            right = (sbank > 0 and ('|cff66ccff%d v bance|r  '):format(sbank) or '') .. (sm > 0 and ('|cffff8855chybi %d|r'):format(sm) or '|cff40c040mas|r'),
            link = sb.link, tip = 'Klik = kde sehnat', onClick = function() findItem(sb.link, sb.name) end })
        end
      end
      C.planShop = mats
      if ns.db then ns.db.craftPlanMats = planMats end
    else
      C.planShop = nil
    end
  end
  if #rows == 0 and best then row('|cff9aa6b8Vse potrebne mas - klikej na tlacitko.|r') end
  local y = -96
  local tgShown, mdShown = false, false
  local stripe = 0
  local maxH = ns.db and ns.db.craftH
  for i, l in ipairs(f.lines) do
    local r = rows[i]
    local hgt = r and (r.head and 22 or (r.text == ' ' and 6 or 16)) or 16
    if r and maxH and -y + hgt + 8 > maxH then r = nil end
    if r then
      l:SetHeight(hgt)
      l:ClearAllPoints() l:SetPoint('TOPLEFT', 8, y) l:SetPoint('TOPRIGHT', -8, y) y = y - hgt
      local ind = r.indent or 0
      l.icon:ClearAllPoints()
      if r.icon then l.icon:SetTexture(r.icon) l.icon:SetPoint('LEFT', 2 + ind, 0) l.icon:Show() else l.icon:Hide() end
      l.text:ClearAllPoints()
      l.text:SetPoint('LEFT', (r.icon and 20 or 2) + ind, r.head and -2 or 0)
      l.right:SetText(r.right or '')
      l.text:SetPoint('RIGHT', l.right, 'LEFT', -6, 0)
      if r.head then
        l.text:SetText(r.head) l.text:SetTextColor(accent2()) l.text:SetFontObject('GameFontNormalSmall')
        l.hline:SetVertexColor(accent2(0.3)) l.hline:Show() l.bg:SetColorTexture(1, 1, 1, 0) stripe = 0
      else
        l.text:SetText(r.text) l.text:SetTextColor(1, 1, 1) l.text:SetFontObject('GameFontHighlightSmall')
        l.hline:Hide()
        stripe = stripe + 1
        l.bg:SetColorTexture(1, 1, 1, (r.text ~= ' ' and stripe % 2 == 0) and 0.03 or 0)
      end
      if r.text == ' ' then l.hl:Hide() else l.hl:Show() end
      l.link, l.tip, l.onClick = r.link, r.tip, r.onClick
      l:Show()
      if r.modes then
        f.mdFn = r.modes
        local prev
        local cur = state and state.s and C.mode(state.s) or 'all'
        for k = #f.md, 1, -1 do
          local tb = f.md[k]
          tb:ClearAllPoints()
          if prev then tb:SetPoint('RIGHT', prev, 'LEFT', -3, 0) else tb:SetPoint('RIGHT', l, 'RIGHT', 0, 0) end
          local on = tb.key == cur
          tb:SetBackdropColor(accent2(on and 0.5 or 0.15)) tb:SetBackdropBorderColor(accent2(on and 1 or 0.6))
          tb:Show()
          prev = tb
        end
        mdShown = true
      end
      if r.controls then
        f.tgFn = r.controls
        local prev
        for k = #f.tg, 1, -1 do
          local tb = f.tg[k]
          tb:ClearAllPoints()
          if prev then tb:SetPoint('RIGHT', prev, 'LEFT', -3, 0) else tb:SetPoint('RIGHT', l, 'RIGHT', 0, 0) end
          tb:SetBackdropColor(accent2(0.15)) tb:SetBackdropBorderColor(accent2(0.6))
          tb:Show()
          prev = tb
        end
        tgShown = true
      end
    else l:Hide() end
  end
  if not tgShown then for _, tb in ipairs(f.tg) do tb:Hide() end end
  if not mdShown then for _, tb in ipairs(f.md) do tb:Hide() end end
  f:SetHeight(maxH or (-y + 8))
  f:Show()
  place()
  C.saveShop(s, cant)
end

------------------------------------------------------------------------------------------
-- Nakupni seznam (material od vendora) a nakup jednim klikem u obchodnika
------------------------------------------------------------------------------------------
-- ulozi: co koupit na 5x nejlepsich receptu, na ktere chybi jen vendor material
function C.saveShop(s, cant)
  if not ns.db then return end
  local items, n = {}, 0
  if C.planMode and C.planShop then
    for _, m in pairs(C.planShop) do
      local id = itemId(m.link)
      if id and m.need > m.have and ns.MobDB and ns.MobDB.isVendor and ns.MobDB.isVendor(id) then
        items[id] = { name = m.name, want = m.need, for_ = 'plan levelovani' }
      end
    end
    ns.db.craftShop = next(items) and { prof = s.name, items = items } or nil
    return
  end
  for _, r in ipairs(cant or {}) do
    if n >= 3 or RANK[r.kind] < 3 then break end
    if r.vendorOnly then
      n = n + 1
      for _, a in ipairs(r.reag) do
        local id = itemId(a.link)
        if id and ns.MobDB and ns.MobDB.isVendor and ns.MobDB.isVendor(id) then
          local want = a.need * 5
          local e = items[id]
          if not e then items[id] = { name = a.name, want = want, for_ = r.name } else e.want = e.want + want end
        end
      end
    end
  end
  ns.db.craftShop = next(items) and { prof = s.name, items = items } or nil
end

local mf
local function moneyStr(c) return ns.coin and ns.coin(c) or tostring(c) end
-- zasoby u obchodnika: jidlo / piti pro tvuj level, reagencie tridy, munice lovce
-- kategorie = stupne { id, level }; vezme se nejlepsi stupen <= tvuj level, ktery obchodnik prodava
local FOODS = {
  { 4540, 1 }, { 4541, 5 }, { 4542, 15 }, { 4544, 25 }, { 4601, 35 }, { 8950, 45 },        -- chleba
  { 117, 1 }, { 2287, 5 }, { 3770, 15 }, { 3771, 25 }, { 4599, 35 }, { 8952, 45 },        -- maso
  { 4536, 1 }, { 4537, 5 }, { 4538, 15 }, { 4539, 25 }, { 4602, 35 }, { 8953, 45 },       -- ovoce
  { 2070, 1 }, { 414, 5 }, { 422, 15 }, { 1707, 25 }, { 3927, 35 }, { 8932, 45 },         -- syr
  { 787, 1 }, { 4592, 5 }, { 4593, 15 }, { 4594, 25 }, { 21552, 35 }, { 8957, 45 },       -- ryby
  { 4604, 1 }, { 4605, 5 }, { 4606, 15 }, { 4607, 25 }, { 4608, 35 }, { 8948, 45 },       -- houby
}
local SUPPLY = {
  water = { label = 'piti', want = 20, mana = true, tiers = { { 159, 1 }, { 1179, 5 }, { 1205, 15 }, { 1708, 25 }, { 1645, 35 }, { 8766, 45 } } },
  food = { label = 'jidlo', want = 20, tiers = FOODS },
  arrow = { label = 'sipy', want = 1000, ammo = 'arrow', tiers = { { 2512, 1 }, { 2515, 10 }, { 3030, 25 }, { 11285, 40 } } },
  bullet = { label = 'naboje', want = 1000, ammo = 'bullet', tiers = { { 2516, 1 }, { 2519, 10 }, { 3033, 25 }, { 11284, 40 } } },
}
local REAG = {
  MAGE = { { 17056, 12, 10 }, { 17031, 20, 5 }, { 17032, 40, 5 }, { 17020, 56, 20 } },
  PRIEST = { { 17028, 48, 10 }, { 17029, 56, 10 } },
  PALADIN = { { 17033, 30, 5 }, { 21177, 52, 40 } },
  SHAMAN = { { 17030, 30, 5 } },
  DRUID = { { 17034, 20, 2, 'seed' }, { 17035, 30, 2, 'seed' }, { 17036, 40, 2, 'seed' }, { 17037, 50, 2, 'seed' }, { 17038, 60, 2, 'seed' },
    { 17021, 50, 10 }, { 17026, 60, 10 } },
  ROGUE = { { 5140, 22, 10 } },
  WARLOCK = { { 5565, 50, 2 }, { 16583, 60, 2 } },
}
local function ammoKind()
  local link = GetInventoryItemLink and safe(pc(GetInventoryItemLink, 'player', 18))
  if type(link) ~= 'string' then return nil end
  local sub = select(7, pc(GetItemInfoInstant or function() end, link))
  sub = safeNum(sub)
  if sub == 3 then return 'bullet' elseif sub == 2 or sub == 18 then return 'arrow' end
  return nil
end
-- co koupit u tohoto obchodnika: { [id] = { name, want, for_, have } }
function C.supplyWants(sold)
  local out = {}
  if ns.db and ns.db.supplies == false then return out end
  local L = safeNum(pc(UnitLevel, 'player')) or 1
  local mana = safeNum(pc(UnitPowerType, 'player')) == 0
  local _, cls = pc(UnitClass, 'player')
  local ak = select(2, pc(UnitClass, 'player')) == 'HUNTER' and ammoKind()
  local function pick(tiers)
    local best, bl
    for _, t in ipairs(tiers) do
      if sold[t[1]] and t[2] <= L and (not bl or t[2] > bl) then best, bl = t[1], t[2] end
    end
    return best, bl
  end
  for key, c in pairs(SUPPLY) do
    if (not c.mana or mana) and (not c.ammo or c.ammo == ak) then
      local id, bl = pick(c.tiers)
      if id then
        -- uz mas: vsechno ze stejne kategorie o max. 1 stupen horsi
        local have = 0
        for _, t in ipairs(c.tiers) do if t[2] >= bl - 10 then have = have + itemCount(t[1]) end end
        local want = (ns.db and ns.db['supply_' .. key]) or c.want
        out[id] = { name = itemName(id), want = want, have = have, for_ = 'zasoby (' .. c.label .. ')' }
      end
    end
  end
  local seed
  for _, r in ipairs(REAG[cls] or {}) do
    if r[2] <= L and sold[r[1]] then
      if r[4] == 'seed' then if not seed or r[2] > seed[2] then seed = r end
      else out[r[1]] = { name = itemName(r[1]), want = r[3], for_ = 'reagencie' } end
    end
  end
  if seed then out[seed[1]] = { name = itemName(seed[1]), want = seed[3], for_ = 'reagencie' } end
  return out
end
local function merchantList()
  local shop = ns.db and ns.db.craftShop
  local out = {}
  local NI, IL, II = api('GetMerchantNumItems'), api('GetMerchantItemLink'), api('GetMerchantItemInfo')
  if not (NI and IL) then return out end
  local items = {}
  for id, e in pairs(shop and shop.items or {}) do items[id] = e end
  local sold = {}
  for i = 1, safeNum(pc(NI)) or 0 do local id = itemId(safe(pc(IL, i))) if id then sold[id] = true end end
  for id, e in pairs(C.supplyWants(sold)) do if not items[id] then items[id] = e end end
  for i = 1, safeNum(pc(NI)) or 0 do
    local id = itemId(safe(pc(IL, i)))
    local e = id and items[id]
    if e then
      local have = e.have or itemCount(id)
      local need = e.want - have
      if need > 0 then
        local price, bundle = 0, 1
        if II then
          local _, _, p, q = pc(II, i)
          price, bundle = safeNum(p) or 0, math.max(1, safeNum(q) or 1)
        elseif C_MerchantFrame and C_MerchantFrame.GetItemInfo then
          local t = pc(C_MerchantFrame.GetItemInfo, i)
          if type(t) == 'table' then price, bundle = safeNum(t.price) or 0, math.max(1, safeNum(t.stackCount) or 1) end
        end
        local buys = math.ceil(need / bundle)
        out[#out + 1] = { i = i, id = id, name = e.name, need = need, bundle = bundle, buys = buys, cost = buys * price, for_ = e.for_ }
      end
    end
  end
  return out
end
local function buildMerchant()
  local T = ns.THEME
  mf = CreateFrame('Frame', 'ClaudeMasterCraftShop', UIParent, 'BackdropTemplate')
  mf:SetSize(260, 80)
  mf:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
  mf:SetBackdropColor(T.bg[1], T.bg[2], T.bg[3], 0.94) mf:SetBackdropBorderColor(unpack(T.border))
  mf:SetFrameStrata('HIGH')
  mf.title = mf:CreateFontString(nil, 'OVERLAY', 'GameFontNormal') mf.title:SetPoint('TOPLEFT', 10, -8)
  mf.title:SetTextColor(unpack(T.title))
  mf.text = mf:CreateFontString(nil, 'OVERLAY', 'GameFontHighlightSmall') mf.text:SetPoint('TOPLEFT', 10, -26) mf.text:SetPoint('RIGHT', -10, 0)
  mf.text:SetJustifyH('LEFT')
  local b = CreateFrame('Button', nil, mf, 'BackdropTemplate')
  b:SetHeight(24) b:SetPoint('BOTTOMLEFT', 8, 8) b:SetPoint('BOTTOMRIGHT', -8, 8)
  b:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
  b:SetBackdropColor(0.2, 0.45, 0.2, 0.55) b:SetBackdropBorderColor(0.35, 0.8, 0.35, 0.9)
  b.t = b:CreateFontString(nil, 'OVERLAY', 'GameFontHighlight') b.t:SetPoint('CENTER')
  b:SetHighlightTexture(WHITE, 'ADD') b:GetHighlightTexture():SetVertexColor(1, 1, 1, 0.08)
  b:SetScript('OnClick', function() C.buyAll() end)
  mf.btn = b
  mf:Hide()
end
function C.merchant()
  if not (_G.MerchantFrame and _G.MerchantFrame:IsShown()) then if mf then mf:Hide() end return end
  local list = merchantList()
  if not list[1] then if mf then mf:Hide() end return end
  if not mf then buildMerchant() end
  local lines, total = {}, 0
  for _, e in ipairs(list) do
    lines[#lines + 1] = ('%dx %s |cff9aa6b8(%s)|r  %s'):format(e.buys * e.bundle, e.name, e.for_ or 'profese', moneyStr(e.cost))
    total = total + e.cost
  end
  mf.title:SetText('Nakup: zasoby a material')
  mf.text:SetText(table.concat(lines, '\n'))
  mf.btn.t:SetText('Koupit vse  ' .. moneyStr(total))
  local money = safeNum(pc(GetMoney)) or 0
  mf.btn:SetAlpha(money >= total and 1 or 0.5)
  mf:SetHeight(26 + mf.text:GetStringHeight() + 42)
  mf:Show()
  C.placeSmart(mf, _G.MerchantFrame)
end
-- nakup (klik hrace): po davkach podle velikosti stacku
function C.buyAll()
  local BUY = api('BuyMerchantItem')
  if not BUY then return end
  local money = safeNum(pc(GetMoney)) or 0
  for _, e in ipairs(merchantList()) do
    if e.cost <= money then
      if e.bundle > 1 then
        for _ = 1, e.buys do pcall(BUY, e.i) end
      else
        local max = api('GetMerchantItemMaxStack') and safeNum(pc(api('GetMerchantItemMaxStack'), e.i)) or 20
        local left = e.need
        while left > 0 do
          local q = math.min(left, math.max(1, max))
          pcall(BUY, e.i, q)
          left = left - q
        end
      end
      money = money - e.cost
      ns.say(('Koupeno %dx %s (na %s)'):format(e.buys * e.bundle, e.name, e.for_ or 'profese'))
    else
      ns.say(('Na %s nemas dost penez.'):format(e.name))
    end
  end
  if C_Timer then C_Timer.After(0.6, function() pcall(C.merchant) end) end
end
local mev = CreateFrame('Frame')
for _, e in ipairs({ 'MERCHANT_SHOW', 'MERCHANT_UPDATE', 'MERCHANT_CLOSED', 'BAG_UPDATE_DELAYED' }) do pcall(mev.RegisterEvent, mev, e) end
mev:SetScript('OnEvent', function(_, e)
  if e == 'MERCHANT_CLOSED' then if mf then mf:Hide() end return end
  if ns.db and ns.db.craftHelp == false and ns.db.supplies == false then return end
  if e == 'BAG_UPDATE_DELAYED' and not (mf and mf:IsShown()) then return end
  if C_Timer then C_Timer.After(0.15, function() pcall(C.merchant) end) else pcall(C.merchant) end
end)

-- vyroba davky (klik hrace = hardware udalost)
function C.craft()
  if not (state and state.best and state.n and state.n > 0) then return end
  if InCombatLockdown() then ns.say('V boji vyrabet nejde.') return end
  local r = state.best
  local T = C_TradeSkillUI
  local DT
  if state.s and state.s.modern and T and T.CraftRecipe then DT = T.CraftRecipe else DT = api('DoTradeSkill') end
  if not DT then ns.say('Hra nema funkci na vyrobu.') return end
  C.active = { name = r.name, kind = r.kind, at = GetTime() }
  local ok, err = pcall(DT, r.i, state.n)
  if not ok then ns.say('Vyroba se nepodarila: ' .. tostring(err)) C.active = nil end
end

-- behem davky: recept zezelenal a jiny je lepsi -> zastavit (at nepalis material)
local function check()
  local a = C.active
  if not a then return end
  local T = C_TradeSkillUI
  if T and T.IsRecipeRepeating and GetTime() - (a.at or 0) > 2 and safeBool(pc(T.IsRecipeRepeating)) == false then C.active = nil return end
  local s = C.scan()
  if not s then return end
  local cur, best
  for _, r in ipairs(s.list) do if r.name == a.name then cur = r end end
  best = C.plan(s)
  if cur and RANK[cur.kind] < RANK[a.kind] and best and best.name ~= cur.name and RANK[best.kind] > RANK[cur.kind] then
    local stop = api('StopTradeSkillRepeat') or (C_TradeSkillUI and C_TradeSkillUI.StopRecipeRepeat)
    if stop then pcall(stop) end
    ns.say(('|cffffd200%s|r uz je %s - prepinam na |cffffd200%s|r (klikni znovu).'):format(cur.name, cur.kind == 'easy' and 'zeleny' or 'sedy', best.name))
    C.active = nil
  end
end

local ev = CreateFrame('Frame')
for _, e in ipairs({ 'TRADE_SKILL_SHOW', 'TRADE_SKILL_UPDATE', 'TRADE_SKILL_LIST_UPDATE', 'TRADE_SKILL_DATA_SOURCE_CHANGED', 'TRADE_SKILL_CLOSE',
  'BAG_UPDATE_DELAYED', 'CHAT_MSG_SKILL', 'SKILL_LINES_CHANGED' }) do
  pcall(ev.RegisterEvent, ev, e)
end
local pending
ev:SetScript('OnEvent', function(_, e)
  if ns.db and ns.db.craftHelp == false then if f then f:Hide() end return end
  if e == 'TRADE_SKILL_CLOSE' then if f then f:Hide() end C.active, C.open = nil, false return end
  if e == 'TRADE_SKILL_SHOW' then C.open = true end
  if pending then return end
  pending = true
  C_Timer.After(0.15, function()
    pending = false
    if C.open or host() then
      if e == 'TRADE_SKILL_UPDATE' or e == 'TRADE_SKILL_LIST_UPDATE' or e == 'SKILL_LINES_CHANGED' then pcall(check) end
      pcall(C.refresh)
    end
  end)
end)

-- /cm profese: vypis, co hra v okne profese vraci (ladeni na Foreveru)
function C.dump()
  local s = C.scan()
  if not s then
    local T = C_TradeSkillUI
    local fns = {}
    if T then for k, v in pairs(T) do if type(v) == 'function' and (k:find('Recipe') or k:find('Profession') or k:find('Line') or k:find('Craft')) then fns[#fns + 1] = k end end end
    table.sort(fns)
    ns.say(('Okno profese nenacteno. Ramce: TradeSkillFrame %s, ProfessionsFrame %s. Stare API: GetTradeSkillLine %s, GetNumTradeSkills %s.'):format(
      tostring(_G.TradeSkillFrame ~= nil), tostring(_G.ProfessionsFrame ~= nil), tostring(api('GetTradeSkillLine') ~= nil), tostring(api('GetNumTradeSkills') ~= nil)))
    ns.say('C_TradeSkillUI: ' .. (T and table.concat(fns, ', ') or 'NEEXISTUJE'))
    if T and T.GetTradeSkillLine then ns.say('GetTradeSkillLine: ' .. tostring(select(2, pc(T.GetTradeSkillLine)))) end
    if T and T.GetAllRecipeIDs then local ids = pc(T.GetAllRecipeIDs) ns.say('GetAllRecipeIDs: ' .. (type(ids) == 'table' and #ids or tostring(ids))) end
    return
  end
  local T = C_TradeSkillUI
  ns.say(('Profese: %s %d/%d, receptu: %d, rozhrani: %s, vyroba: %s, stop: %s'):format(s.name, s.rank, s.max, #s.list,
    s.modern and 'nove (C_TradeSkillUI)' or 'stare',
    (s.modern and T and T.CraftRecipe or api('DoTradeSkill')) and 'ano' or 'NE',
    (api('StopTradeSkillRepeat') or (T and T.StopRecipeRepeat)) and 'ano' or 'ne'))
  -- surova data prvnich receptu (ladeni barev)
  local T2 = C_TradeSkillUI
  local ids = T2 and T2.GetAllRecipeIDs and pc(T2.GetAllRecipeIDs)
  for k = 1, 3 do
    local id = type(ids) == 'table' and ids[k]
    local info = id and T2.GetRecipeInfo and pc(T2.GetRecipeInfo, id)
    if type(info) == 'table' then
      ns.say(('  [raw] %s: difficulty=%s relativeDifficulty=%s numSkillUps=%s learned=%s numAvailable=%s'):format(tostring(info.name),
        tostring(info.difficulty), tostring(info.relativeDifficulty), tostring(info.numSkillUps), tostring(info.learned), tostring(info.numAvailable)))
    end
  end
  -- surova data receptu, ktere neumis (zdroj a pozadavky) - pro sekci "U trenera"
  local shownU = 0
  for _, r in ipairs(s.unlearned or {}) do
    if shownU >= 3 then break end
    shownU = shownU + 1
    local req = T2 and T2.GetRecipeRequirements and pc(T2.GetRecipeRequirements, r.i)
    local rq = {}
    for _, q in ipairs(type(req) == 'table' and req or {}) do
      if type(q) == 'table' then rq[#rq + 1] = ('%s/%s'):format(tostring(q.name), tostring(q.met)) else rq[#rq + 1] = tostring(q) end
    end
    ns.say(('  [neumis] %s: zdroj="%s" pozadavky={%s} -> trener=%s skill=%s'):format(r.name, tostring(r.src), table.concat(rq, '; '),
      tostring(r.trainer), tostring(r.reqSkill)))
  end
  local best = C.plan(s)
  local cnt = { optimal = 0, medium = 0, easy = 0, trivial = 0 }
  for _, r in ipairs(s.list) do cnt[r.kind] = (cnt[r.kind] or 0) + 1 end
  local ucnt = { optimal = 0, medium = 0, easy = 0, trivial = 0 }
  for _, r in ipairs(s.unlearned or {}) do ucnt[r.kind] = (ucnt[r.kind] or 0) + 1 end
  ns.say(('Umis: oranzovych %d, zlutych %d, zelenych %d, sedych %d. Neumis (hra zna): %d (oranz. %d, zlut. %d, zel. %d).'):format(
    cnt.optimal, cnt.medium, cnt.easy, cnt.trivial, #(s.unlearned or {}), ucnt.optimal, ucnt.medium, ucnt.easy))
  -- jen uzitecne (ne sede), od nejlepsich
  local list = {}
  for _, r in ipairs(s.list) do if r.kind ~= 'trivial' then list[#list + 1] = r end end
  table.sort(list, function(a, b) if RANK[a.kind] ~= RANK[b.kind] then return (RANK[a.kind] or 0) > (RANK[b.kind] or 0) end return a.name < b.name end)
  for i, r in ipairs(list) do
    if i > 25 then ns.say(('  ... a dalsich %d'):format(#list - 25)) break end
    local mats = {}
    for _, a in ipairs(r.reag) do mats[#mats + 1] = ('%dx %s (%d)'):format(a.need, a.name, a.have) end
    ns.say(('  %s|c%s%s|r [%s] mas na %d%s: %s'):format(r == best and '>> ' or '', COLOR[r.kind] or 'ffffffff', r.name, r.kind, r.avail, ppt(r), table.concat(mats, ', ')))
  end
  if #list == 0 then ns.say('  (zadny recept, ktery by dal skill)') end
end

------------------------------------------------------------------------------------------
-- Aukce: precte nabidky hledaneho itemu, zapamatuje nejnizsi cenu za kus; u materialu z planu spocita,
-- kolik bude stat potrebne mnozstvi, u vyrobku porovna aukci s vendorem
------------------------------------------------------------------------------------------
local af
local function remember(id, list)
  if not (id and list[1] and ns.db) then return end
  table.sort(list, function(a, b) return a.u < b.u end)
  ns.db.ahPrice = ns.db.ahPrice or {}
  ns.db.ahPrice[id] = { p = math.floor(list[1].u), at = time and time() or 0 }
  C.ahList = { id = id, list = list }
end
local function buildAH()
  local T = ns.THEME
  af = CreateFrame('Frame', 'ClaudeMasterCraftAH', UIParent, 'BackdropTemplate')
  af:SetSize(280, 80)
  af:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
  af:SetBackdropColor(T.bg[1], T.bg[2], T.bg[3], 0.94) af:SetBackdropBorderColor(unpack(T.border))
  af:SetFrameStrata('HIGH')
  af.title = af:CreateFontString(nil, 'OVERLAY', 'GameFontNormal') af.title:SetPoint('TOPLEFT', 10, -8) af.title:SetTextColor(unpack(T.title))
  af.text = af:CreateFontString(nil, 'OVERLAY', 'GameFontHighlightSmall') af.text:SetPoint('TOPLEFT', 10, -26) af.text:SetPoint('RIGHT', -10, 0)
  af.text:SetJustifyH('LEFT')
  af:Hide()
end
function C.ahShow()
  local cur = C.ahList
  local host = _G.AuctionHouseFrame or _G.AuctionFrame
  if not (cur and host and host:IsShown()) then if af then af:Hide() end return end
  local id, list = cur.id, cur.list
  local lines = {}
  local name = (ns.db.craftPlanMats and ns.db.craftPlanMats[id] and ns.db.craftPlanMats[id].name) or itemName(id)
  local low = list[1].u
  lines[#lines + 1] = ('Nejlevneji: %s/ks  (%d nabidek)'):format(shortCoin(low), #list)
  -- material z planu: kolik chybi a za kolik ho koupis z nejlevnejsich nabidek
  local pm = ns.db.craftPlanMats and ns.db.craftPlanMats[id]
  if pm then
    local have = itemCount(id) + bankCount(id)
    local need = pm.need - have
    if need > 0 then
      local left, cost = need, 0
      for _, e in ipairs(list) do
        if left <= 0 then break end
        local q = math.min(left, e.q)
        cost, left = cost + q * e.u, left - q
      end
      lines[#lines + 1] = ('|cffffd200Plan potrebuje %d|r (mas %d): koupit %d ks za \226\137\136%s%s'):format(pm.need, have, need - math.max(0, left),
        shortCoin(cost), left > 0 and (' |cffff8855(v aukci chybi %d)|r'):format(left) or '')
      local vp = ns.MobDB and ns.MobDB.vendorPrice and ns.MobDB.vendorPrice(id)
      if vp then
        lines[#lines + 1] = vp < low and ('|cffff8855U vendora levneji: %s/ks|r'):format(shortCoin(vp)) or ('U vendora: %s/ks'):format(shortCoin(vp))
      end
    else
      lines[#lines + 1] = ('|cff40c040Na plan mas dost (%d / %d)|r'):format(have, pm.need)
    end
  end
  -- vyrobek: aukce vs vendor vs cena materialu
  local co = ns.db.craftOut and ns.db.craftOut[id]
  if co then
    local net = math.floor(low * 0.95)
    lines[#lines + 1] = ('Vyrobek: aukce \226\137\136%s (po poplatku), vendor %s, material %s'):format(shortCoin(net), shortCoin(co.v or 0), shortCoin(co.m or 0))
    lines[#lines + 1] = net > (co.v or 0) and '|cff40c040Vyplati se prodat v aukci.|r' or '|cffffd200Vyplati se spis vendor.|r'
  end
  if not (pm or co) then lines[#lines + 1] = '|cff9aa6b8Cena ulozena - plan profesi ji pouzije.|r' end
  if not af then buildAH() end
  af.title:SetText(name or '?')
  af.text:SetText(table.concat(lines, '\n'))
  af:SetHeight(32 + af.text:GetStringHeight() + 8)
  af:Show()
  C.placeSmart(af, host)
end
-- stare rozhrani aukce (QueryAuctionItems)
local function oldList()
  local N, IL, II = api('GetNumAuctionItems'), api('GetAuctionItemLink'), api('GetAuctionItemInfo')
  if not (N and IL and II) then return end
  local by, rawBy = {}, {}
  for i = 1, safeNum(pc(N, 'list')) or 0 do
    local id = itemId(safe(pc(IL, 'list', i)))
    local r = { pc(II, 'list', i) }
    local count, buyout = safeNum(r[3]), safeNum(r[10])
    if id and count and count > 0 and buyout and buyout > 0 then
      by[id] = by[id] or {}
      table.insert(by[id], { u = buyout / count, q = count })
      rawBy[id] = rawBy[id] or {}
      table.insert(rawBy[id], { idx = i, q = count, b = buyout, own = safe(r[14]) == safe(pc(UnitName, 'player')) })
    end
  end
  local best, bn
  for id, l in pairs(by) do remember(id, l) if not bn or #l > bn then best, bn = id, #l end end
  if best then C.ahList = { id = best, list = by[best] } C.ahRaw = { mode = 'old', id = best, rows = rawBy[best] } end
end
-- nove rozhrani (C_AuctionHouse): komodity a itemy
local function commodity(id)
  local A = C_AuctionHouse
  if not (A and A.GetNumCommoditySearchResults and id) then return end
  local l = {}
  for i = 1, safeNum(pc(A.GetNumCommoditySearchResults, id)) or 0 do
    local r = pc(A.GetCommoditySearchResultInfo, id, i)
    if type(r) == 'table' and safeNum(r.unitPrice) and safeNum(r.quantity) then l[#l + 1] = { u = r.unitPrice, q = r.quantity } end
  end
  local rows = {}
  for i, e in ipairs(l) do rows[i] = { b = e.u, q = e.q } end
  C.ahRaw = { mode = 'com', id = id, rows = rows }
  remember(id, l)
end
local function itemSearch(key)
  local A = C_AuctionHouse
  if not (A and A.GetNumItemSearchResults and type(key) == 'table') then return end
  local id = safeNum(key.itemID)
  local l, raw = {}, {}
  for i = 1, safeNum(pc(A.GetNumItemSearchResults, key)) or 0 do
    local r = pc(A.GetItemSearchResultInfo, key, i)
    local q = type(r) == 'table' and safeNum(r.quantity) or 1
    local b = type(r) == 'table' and safeNum(r.buyoutAmount)
    -- Forever: radek = q stejnych aukci za stejnou cenu, buyout je cena jedne aukce (1 ks)
    if b and b > 0 then
      l[#l + 1] = { u = b, q = q }
      local aid = safeNum(r.auctionID)
      if aid then raw[#raw + 1] = { aid = aid, q = q, b = b, bid = safeNum(r.bidAmount), min = safeNum(r.minBid), own = safeBool(r.containsOwnerItem) == true } end
    end
  end
  C.ahRaw = { mode = 'new', key = key, id = id, rows = raw }
  remember(id, l)
end
local aev = CreateFrame('Frame')
for _, e in ipairs({ 'AUCTION_ITEM_LIST_UPDATE', 'COMMODITY_SEARCH_RESULTS_UPDATED', 'ITEM_SEARCH_RESULTS_UPDATED',
  'AUCTION_HOUSE_CLOSED', 'AUCTION_HOUSE_SHOW' }) do pcall(aev.RegisterEvent, aev, e) end
aev:SetScript('OnEvent', function(_, e, arg)
  if e == 'AUCTION_HOUSE_CLOSED' then if af then af:Hide() end C.ahList, C.ahRaw = nil, nil if C.buyHide then C.buyHide() end return end
  if ns.db and ns.db.craftHelp == false then return end
  if e == 'AUCTION_ITEM_LIST_UPDATE' then pcall(oldList)
  elseif e == 'COMMODITY_SEARCH_RESULTS_UPDATED' then pcall(commodity, safeNum(arg))
  elseif e == 'ITEM_SEARCH_RESULTS_UPDATED' then pcall(itemSearch, arg) end
  pcall(C.ahShow)
  if C.buyUpdate then pcall(C.buyUpdate, e) end
end)

------------------------------------------------------------------------------------------
-- Rychly nakup v aukci: kazdy klik (nebo klavesa s /click ClaudeMasterAHBuy) koupi nejlevnejsi nabidku
-- bez potvrzovaciho okna - do limitu ceny za kus a do zadaneho poctu kusu.
-- Blizzard dovoli jen jeden nakup na jeden skutecny klik / stisk klavesy, vic automatizovat nejde.
------------------------------------------------------------------------------------------
local bf
local bought, dead, pending, boughtQ = {}, {}, nil, 0
local function exactCoin(c) c = math.floor(c + 0.5) return ns.coin and ns.coin(c) or shortCoin(c) end
local buyItem
-- "1g 20s 5c", "75" (= medaky), "1.5s"
local function parseCoin(t)
  t = (t or ''):lower():gsub(',', '.')
  if t:match('^%s*$') then return nil end
  local sum, any = 0, false
  for n, u in t:gmatch('([%d%.]+)%s*([gsc]?)') do
    local v = tonumber(n)
    if v then any = true sum = sum + v * ((u == 'g' and 10000) or (u == 's' and 100) or 1) end
  end
  return any and math.floor(sum + 0.5) or nil
end
local function rowKey(r) return r.aid or r.idx end
local function want() local n = bf and tonumber(bf.want:GetText()) return (n and n > 0) and n or nil end
-- nejvyhodnejsi nabidka: cena za kus, ktery jeste potrebujes (velky stack navic se nepocita jako levny)
local function nextRow()
  local raw = C.ahRaw
  if not (raw and raw.rows) then return nil end
  local lim = bf and parseCoin(bf.max:GetText())
  local w = want()
  local need = w and math.max(1, w - boughtQ) or nil
  local best, bestC
  for _, r in ipairs(raw.rows) do
    local k = rowKey(r)
    if not r.own and not bought[k] and not dead[k] and r.b > 0 and r.q > 0 then
      local q = raw.mode == 'new' and 1 or math.max(1, r.q)   -- nove rozhrani: jeden nakup = 1 ks
      local c = r.b / (need and math.min(q, need) or q)
      if (not lim or r.b / q <= lim + 0.01) and (not bestC or c < bestC or (c == bestC and q < best.q)) then best, bestC = r, c end
    end
  end
  return best
end
local function money() return safeNum(pc(GetMoney)) or 0 end
local comRefresh, comBuy, comReset
local function refresh()
  if not bf then return end
  local raw = C.ahRaw
  if not (raw and raw.id) then bf:Hide() return end
  if raw.id ~= buyItem then buyItem, bought, dead, boughtQ = raw.id, {}, {}, 0 bf.max:SetText('') comReset() end
  if raw.mode == 'com' then return comRefresh() end
  local r = nextRow()
  local w = want()
  bf.title:SetText('Rychly nakup: ' .. (itemName(raw.id) or '?'))
  local status = ('Koupeno: %d ks%s'):format(boughtQ, w and (' z ' .. w) or '')
  if w and boughtQ >= w then
    bf.btn:SetText('Hotovo - klik = kupovat znovu') bf.btn:Enable()
    bf.text:SetText(status .. '  |cff40ff60- hotovo|r')
  elseif pending then
    bf.btn:SetText('Kupuji...') bf.btn:Disable()
  elseif r then
    local newM = raw.mode == 'new'
    bf.btn:SetText(('Koupit %d ks za %s'):format(newM and 1 or r.q, exactCoin(r.b)))
    if r.b > money() then bf.btn:Disable() bf.text:SetText(status .. '  |cffff5555nemas dost penez|r')
    elseif newM then bf.btn:Enable() bf.text:SetText(status .. ('  |cff9aa6b8(za tuhle cenu jeste %d)|r'):format(r.q))
    else bf.btn:Enable() bf.text:SetText(status .. ('  |cff9aa6b8(%s/ks)|r'):format(exactCoin(r.b / math.max(1, r.q)))) end
  else
    bf.btn:SetText('Nic pod limitem') bf.btn:Disable()
    bf.text:SetText(status .. '  |cff9aa6b8zvys limit nebo hledej znovu|r')
  end
  local host = _G.AuctionHouseFrame or _G.AuctionFrame
  if host and host:IsShown() and not (ns.db and ns.db.craftHelp == false) then bf:Show() else bf:Hide() end
end
local function finish(ok)
  if not pending then return end
  local r = pending
  pending = nil
  local newM = C.ahRaw and C.ahRaw.mode == 'new'
  if ok then
    -- nove rozhrani: koupena 1 aukce ze skupiny; radek zustava, dokud v nem neco je
    if newM then r.q = r.q - 1 boughtQ = boughtQ + 1 if r.q <= 0 then bought[rowKey(r)] = true end
    else bought[rowKey(r)] = true boughtQ = boughtQ + r.q end
    local paid = r.m0 and (r.m0 - money()) or nil
    ns.say(('Aukce: koupeno za %s (celkem %d ks)'):format(paid and exactCoin(paid) or exactCoin(r.b), boughtQ))
  else
    dead[rowKey(r)] = true
    -- nabidka uz neni (nekdo byl rychlejsi): nacist vysledky znovu
    local A, key = C_AuctionHouse, C.ahRaw and C.ahRaw.key
    if newM and A and key then
      if A.RefreshItemSearchResults then pcall(A.RefreshItemSearchResults, key)
      elseif A.SendSearchQuery then pcall(A.SendSearchQuery, key, {}, true) end
    end
  end
  -- stare rozhrani: po nakupu se indexy posunou -> prohledat znovu je jistejsi; tady jen zahodime radky
  if C.ahRaw and C.ahRaw.mode == 'old' and ok then dead = {} bought = {} C.ahRaw.rows = {} end
  refresh()
end
local function buy()
  if C.ahRaw and C.ahRaw.mode == 'com' then return comBuy() end
  if pending then return end
  local w = want()
  if w and boughtQ >= w then boughtQ = 0 refresh() return end
  local r = nextRow()
  if not r then refresh() return end
  r.m0 = money()
  local raw = C.ahRaw
  local A = C_AuctionHouse
  pending = r
  local ok
  if raw.mode == 'new' and A and A.PlaceBid then ok = pcall(A.PlaceBid, r.aid, r.b)
  elseif raw.mode == 'old' and PlaceAuctionBid then ok = pcall(PlaceAuctionBid, 'list', r.idx, r.b) end
  if not ok then pending = nil dead[rowKey(r)] = true refresh() return end
  -- stare rozhrani nema udalost "koupeno": po chvili to bereme jako hotove
  local mine = r
  C_Timer.After(raw.mode == 'old' and 0.6 or 2.5, function() if pending == mine then finish(raw.mode == 'old') end end)
  refresh()
end
-- Suroviny (commodities): hra nejdriv rekne cenu (Start), pak se potvrzuje (Confirm, jen na klik).
-- Forever dovoli obe jen na klik: 1. klik zjisti cenu, 2. klik koupi. Kdyz boti mezitim vykoupi
-- nejlevnejsi kusy, potvrzeni selze a dalsi klik zjisti novou cenu (bez okna a bez Buy).
local quote, qWait, fails, comPend = nil, nil, 0, nil
function comReset() quote, qWait, fails, comPend = nil, nil, 0, nil end
local function comNeed() local w = want() if w then return math.max(0, w - boughtQ) end return 1 end
local function requote()
  local raw, A = C.ahRaw, C_AuctionHouse
  if not (raw and raw.mode == 'com' and A and A.StartCommoditiesPurchase) or comPend then return end
  local n = comNeed()
  if n <= 0 then quote, qWait = nil, nil return end
  local w0 = { id = raw.id, qty = n, at = GetTime() }
  qWait = w0
  if not pcall(A.StartCommoditiesPurchase, raw.id, n) then qWait = nil return end
  -- odpoved neprisla (chyba serveru) -> po 3 s tlacitko zase pusti
  C_Timer.After(3, function() if qWait == w0 then qWait = nil fails = fails + 1 refresh() end end)
end
local function comDone(ok)
  if not comPend then return end
  local p = comPend
  comPend = nil
  if ok then
    boughtQ = boughtQ + p.qty
    local paid = p.m0 - money()
    ns.say(('Aukce: koupeno %d ks za %s (celkem %d ks)'):format(p.qty, exactCoin(paid > 0 and paid or p.total), boughtQ))
  else
    fails = fails + 1
  end
  quote = nil
  refresh()
end
function comRefresh()
  local raw = C.ahRaw
  -- zmenil se pocet kusu -> cena neplati, dalsi klik zjisti novou
  if quote and quote.qty ~= comNeed() and not comPend then quote = nil end
  local w = want()
  local lim = parseCoin(bf.max:GetText())
  bf.title:SetText('Rychly nakup: ' .. (itemName(raw.id) or '?'))
  local status = ('Koupeno: %d ks%s'):format(boughtQ, w and (' z ' .. w) or '')
  if fails > 0 then status = status .. ('  |cffff8855boti rychlejsi %dx - mackej dal|r'):format(fails) end
  if w and boughtQ >= w then
    bf.btn:SetText('Hotovo - klik = kupovat znovu') bf.btn:Enable()
    bf.text:SetText(status .. '  |cff40ff60- hotovo|r')
  elseif comPend then
    bf.btn:SetText('Kupuji...') bf.btn:Disable() bf.text:SetText(status)
  elseif quote then
    local unit = quote.total / math.max(1, quote.qty)
    if lim and unit > lim + 0.01 then
      bf.btn:SetText(('Cena %s/ks je nad limitem'):format(exactCoin(unit))) bf.btn:Enable()
      bf.text:SetText(status .. '  |cff9aa6b8klik = zjistit znovu|r')
    elseif quote.total > money() then
      bf.btn:SetText('Nemas dost penez') bf.btn:Disable() bf.text:SetText(status)
    else
      bf.btn:SetText(('Koupit %d ks za %s'):format(quote.qty, exactCoin(quote.total))) bf.btn:Enable()
      bf.text:SetText(status .. ('  |cff9aa6b8(%s/ks)|r'):format(exactCoin(unit)))
    end
  elseif qWait then
    bf.btn:SetText('Zjistuji cenu...') bf.btn:Disable() bf.text:SetText(status)
  else
    bf.btn:SetText(fails > 0 and 'Zjistit novou cenu' or 'Zjistit cenu') bf.btn:Enable()
    bf.text:SetText(status .. (w and '' or '  |cff9aa6b8(vypln Kusu, jinak 1 ks na klik)|r'))
  end
  local host = _G.AuctionHouseFrame or _G.AuctionFrame
  if host and host:IsShown() and not (ns.db and ns.db.craftHelp == false) then bf:Show() else bf:Hide() end
end
local lastCall = 0
function comBuy()
  if comPend then return end
  -- moc rychle klikani: server pak vraci "Internal auction error" -> mezi pozadavky aspon 0.5 s
  if GetTime() - lastCall < 0.5 then return end
  -- cena se zrovna zjistuje: pockat na odpoved (max 3 s)
  if qWait and GetTime() - qWait.at < 3 then return end
  qWait = nil
  lastCall = GetTime()
  local w = want()
  if w and boughtQ >= w then boughtQ, fails = 0, 0 refresh() return end
  local A = C_AuctionHouse
  local lim = parseCoin(bf.max:GetText())
  -- kusu se mezitim zmenilo -> nova cena
  if quote and (quote.qty ~= comNeed() or GetTime() - quote.at > 15) then quote = nil end
  if not quote or (lim and quote.total / math.max(1, quote.qty) > lim + 0.01) or not (A and A.ConfirmCommoditiesPurchase) then
    quote = nil requote() refresh() return
  end
  comPend = { qty = quote.qty, total = quote.total, m0 = money() }
  local q = quote
  quote = nil
  if not pcall(A.ConfirmCommoditiesPurchase, q.id, q.qty) then comPend = nil requote() refresh() return end
  local mine = comPend
  C_Timer.After(4, function() if comPend == mine then comDone(false) end end)
  refresh()
end
local function build()
  local T = ns.THEME
  bf = CreateFrame('Frame', 'ClaudeMasterAHBuyFrame', UIParent, 'BackdropTemplate')
  bf:SetSize(280, 104)
  bf:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
  bf:SetBackdropColor(T.bg[1], T.bg[2], T.bg[3], 0.94) bf:SetBackdropBorderColor(unpack(T.border))
  bf:SetFrameStrata('HIGH')
  bf.title = bf:CreateFontString(nil, 'OVERLAY', 'GameFontNormal') bf.title:SetPoint('TOPLEFT', 10, -8) bf.title:SetPoint('RIGHT', -10, 0)
  bf.title:SetJustifyH('LEFT') bf.title:SetTextColor(unpack(T.title))
  local function box(label, x, w, tip)
    local l = bf:CreateFontString(nil, 'OVERLAY', 'GameFontHighlightSmall') l:SetPoint('TOPLEFT', x, -30) l:SetText(label)
    local e = CreateFrame('EditBox', nil, bf, 'InputBoxTemplate')
    e:SetSize(w, 18) e:SetPoint('LEFT', l, 'RIGHT', 8, 0) e:SetAutoFocus(false)
    e:SetScript('OnEnterPressed', e.ClearFocus) e:SetScript('OnEscapePressed', e.ClearFocus)
    e:SetScript('OnTextChanged', function() refresh() end)
    e:SetScript('OnEnter', function(self) GameTooltip:SetOwner(self, 'ANCHOR_TOP') GameTooltip:AddLine(tip, 1, 1, 1, true) GameTooltip:Show() end)
    e:SetScript('OnLeave', GameTooltip_Hide)
    return e
  end
  bf.max = box('Max/ks', 10, 70, 'Nejvyssi cena za kus, napr. "60c", "1s 20c" nebo "2g". Prazdne = bez limitu.')
  bf.want = box('Kusu', 150, 50, 'Kolik kusu chces koupit celkem (prazdne = bez limitu). Pak se tlacitko zastavi.')
  bf.btn = CreateFrame('Button', 'ClaudeMasterAHBuy', bf, 'UIPanelButtonTemplate')
  bf.btn:SetSize(260, 26) bf.btn:SetPoint('TOPLEFT', 10, -54)
  bf.btn:SetScript('OnClick', buy)
  bf.btn:SetScript('OnEnter', function(self)
    GameTooltip:SetOwner(self, 'ANCHOR_TOP')
    GameTooltip:AddLine('Kazdy klik koupi nejlevnejsi nabidku (bez potvrzovaciho okna).', 1, 1, 1, true)
    GameTooltip:AddLine('Blizzard dovoli jen jeden nakup na jeden klik. Tip: makro "/click ClaudeMasterAHBuy" na klavesu a mackat ji.', 0.7, 0.7, 0.7, true)
    GameTooltip:Show()
  end)
  bf.btn:SetScript('OnLeave', GameTooltip_Hide)
  bf.text = bf:CreateFontString(nil, 'OVERLAY', 'GameFontHighlightSmall') bf.text:SetPoint('TOPLEFT', 10, -86) bf.text:SetPoint('RIGHT', -10, 0)
  bf.text:SetJustifyH('LEFT')
  bf:Hide()
end
function C.buyHide()
  if bf then bf:Hide() end
  pending = nil
  if quote or qWait then pcall(C_AuctionHouse.CancelCommoditiesPurchase) end
  comReset()
end
function C.buyUpdate(e)
  if not C.ahRaw then return end
  if not bf then build() end
  -- pod info okno aukce (cena / plan), jinak k aukci
  bf:ClearAllPoints()
  if af and af:IsShown() then bf:SetPoint('TOPLEFT', af, 'BOTTOMLEFT', 0, -4)
  else local host = _G.AuctionHouseFrame or _G.AuctionFrame if host then bf:SetPoint('TOPLEFT', host, 'TOPRIGHT', 8, -40) end end
  refresh()
end
local bev = CreateFrame('Frame')
for _, e in ipairs({ 'AUCTION_HOUSE_PURCHASE_COMPLETED', 'AUCTION_HOUSE_SHOW_ERROR', 'UI_ERROR_MESSAGE', 'PLAYER_MONEY' }) do
  pcall(bev.RegisterEvent, bev, e)
end
for _, e in ipairs({ 'COMMODITY_PRICE_UPDATED', 'COMMODITY_PRICE_UNAVAILABLE', 'COMMODITY_PURCHASE_SUCCEEDED', 'COMMODITY_PURCHASE_FAILED' }) do
  pcall(bev.RegisterEvent, bev, e)
end
bev:SetScript('OnEvent', function(_, e, a1, a2)
  -- suroviny
  if e == 'COMMODITY_PRICE_UPDATED' then
    if qWait then
      quote = { id = qWait.id, qty = qWait.qty, total = safeNum(a2) or ((safeNum(a1) or 0) * qWait.qty), at = GetTime() }
      qWait = nil
      refresh()
    end
    return
  elseif e == 'COMMODITY_PRICE_UNAVAILABLE' then
    if qWait then qWait, quote = nil, nil if bf then bf.text:SetText('|cffff8855V aukci ted neni dost kusu.|r') end end
    return
  elseif e == 'COMMODITY_PURCHASE_SUCCEEDED' then comDone(true) return
  elseif e == 'COMMODITY_PURCHASE_FAILED' then comDone(false) return
  end
  if comPend then
    if e == 'PLAYER_MONEY' then if comPend.m0 - money() >= comPend.total - 1 then comDone(true) end
    elseif e == 'AUCTION_HOUSE_SHOW_ERROR' or e == 'UI_ERROR_MESSAGE' then comDone(false) end
    return
  end
  -- chyba pri zjistovani ceny: necekat, dalsi klik to zkusi znovu
  if qWait and e == 'AUCTION_HOUSE_SHOW_ERROR' then qWait = nil fails = fails + 1 refresh() return end
  if not pending then return end
  -- penize ubyly / nakup potvrzen = koupeno; chyba (uz prodano, malo penez) = nabidku preskocit
  if e == 'AUCTION_HOUSE_PURCHASE_COMPLETED' then finish(true)
  elseif e == 'PLAYER_MONEY' then
    -- jen kdyz ubylo aspon tolik, kolik stala nabidka (ne jiny pohyb penez)
    if pending.m0 and pending.m0 - money() >= pending.b - 1 then finish(true) end
  else finish(false) end
end)

-- /cm aukce: vypis prvnich radku vysledku tak, jak je posila server (na ladeni rychleho nakupu)
function C.ahDump()
  local raw = C.ahRaw
  if not (raw and raw.rows and raw.rows[1]) then ns.say('Aukce: nejdriv vyhledej item v aukci.') return end
  ns.say(('Aukce: %s, %d nabidek (%s rozhrani):'):format(itemName(raw.id) or '?', #raw.rows, raw.mode))
  local l = {}
  for i, r in ipairs(raw.rows) do l[i] = r end
  table.sort(l, function(a, b) return a.b < b.b end)
  for i = 1, math.min(8, #l) do
    local r = l[i]
    ns.say(('  %d) buyout %s, mnozstvi %s, bid %s, minBid %s%s'):format(i, exactCoin(r.b), tostring(r.q), tostring(r.bid), tostring(r.min), r.own and ' (tvoje)' or ''))
  end
end
