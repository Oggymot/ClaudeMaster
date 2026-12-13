-- ClaudeMaster: prodat, nebo rozlozit? (tooltip vybavy, ktera nikomu na uctu nepomuze)
--  * cena u obchodnika (hra), co da disenchant (ForeverDB: idis / dloot, skill podle item levelu) a kolik to vynese
--    podle cen z aukce, ktere addon videl, a cena itemu na aukci (jen BoE)
--  * kdo na uctu umi rozlozit (Enchanting se skillem), a doporuceni: prodat / rozlozit / aukce
local ADDON, ns = ...
if not ns.enabled then return end
local pc, safe, safeNum = ns.pc, ns.safe, ns.safeNum

local SV = {}
ns.Salvage = SV

local function coin(c) return ns.MobDB and ns.MobDB.coin and ns.MobDB.coin(c) or (math.floor(c / 100) .. 's') end
local function ahPrice(id) return ns.Craft and ns.Craft.ahPrice and ns.Craft.ahPrice(id) end
local function nameOf(id)
  local f = (C_Item and C_Item.GetItemNameByID) or GetItemInfo
  local n = f and safe(pc(f, id))
  if type(n) == 'string' then return n end
  local D = ns.Route and ns.Route.DB and ns.Route.DB()
  local it = D and D.item and D.item[id]
  return it and it[1] or ('#' .. id)
end

-- { sell, de = {list, skill, value (nil = neznama cena), text}, ah, bound, who (kdo rozlozi), best = 'sell'/'de'/'ah' }
function SV.info(id, link, data)
  local MD = ns.MobDB
  local _, _, q, ilvl, _, _, _, _, _, _, sell = pc(GetItemInfo, link or id)
  q, ilvl, sell = safeNum(q), safeNum(ilvl), safeNum(sell) or 0
  if not q or q < 2 or q > 4 then return nil end
  local r = { sell = sell }
  local bound = false
  for _, l in ipairs(type(data) == 'table' and type(data.lines) == 'table' and data.lines or {}) do
    local t = safe(l.leftText)
    if t == (ITEM_SOULBOUND or 'Soulbound') or t == 'Soulbound' then bound = true break end
  end
  r.bound = bound
  local de = MD and MD.disenchant and MD.disenchant(id, ilvl)
  if de and #de.list > 0 then
    local val, unknown, parts = 0, false, {}
    table.sort(de.list, function(a, b) return a.chance > b.chance end)
    for _, e in ipairs(de.list) do
      local avg = (e.min + e.max) / 2
      local p = ahPrice(e.id)
      if p then val = val + e.chance * avg * p elseif e.chance >= 0.2 then unknown = true end
      if #parts < 2 then
        parts[#parts + 1] = ('%s%s %s'):format(e.min == e.max and e.min or (e.min .. '-' .. e.max), 'x', nameOf(e.id))
          .. (e.chance < 0.99 and (' (%d %%)'):format(math.floor(e.chance * 100 + 0.5)) or '')
      end
    end
    de.value = not unknown and val > 0 and math.floor(val) or nil
    de.text = table.concat(parts, ', ')
    r.de = de
    local A = ns.Account
    local who = A and A.withProf and A.withProf('Enchanting', de.skill or 0) or {}
    r.who = who[1]
  end
  if not bound then r.ah = ahPrice(id) end
  -- doporuceni: co vynese nejvic (rozlozit jen kdyz to nekdo na uctu umi)
  local best, bv = 'sell', sell
  if r.de and r.de.value and r.who and r.de.value > bv * 1.15 then best, bv = 'de', r.de.value end
  if r.ah and r.ah > bv * 1.3 then best, bv = 'ah', r.ah end
  r.best = best
  return r
end

-- je item pro nekoho na uctu vylepseni? (pak tooltip nic nenabizi)
local function wanted(link, data)
  local G = ns.Gear
  if not (G and G.parse) then return false end
  local st, blocked, req, fl = G.parse(data)
  if not st then return false end
  if not blocked then
    local ok, pct = pcall(G.compare, link, st)
    if ok and safeNum(pct) and pct > 0.02 then return true end
    if G.offspecs then local ok2, off = pcall(G.offspecs, link, st) if ok2 and type(off) == 'table' and #off > 0 then return true end end
  end
  if G.altUps then local ok3, a = pcall(G.altUps, link, st, req, fl or {}) if ok3 and type(a) == 'table' and #a > 0 then return true end end
  return false
end

local function onItem(tt, data)
  if not (ns.db and ns.db.salvageTips ~= false) then return end
  if tt ~= GameTooltip and tt ~= ItemRefTooltip then return end
  local id = type(data) == 'table' and safeNum(data.id)
  if not id then return end
  local okL, _, link = pcall(tt.GetItem, tt)
  link = okL and safe(link) or nil
  if type(link) ~= 'string' then return end
  local f = C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant
  local _, _, _, _, _, cls = pc(f, link)
  cls = safeNum(cls)
  if cls ~= 2 and cls ~= 4 then return end
  if wanted(link, data) then return end
  local r = SV.info(id, link, data)
  if not (r and (r.de or r.ah)) then return end
  local parts = {}
  if r.sell > 0 then parts[#parts + 1] = 'vendor ' .. coin(r.sell) end
  if r.de then
    local t = 'rozlozit: ' .. r.de.text
    if r.de.value then t = t .. ' ~' .. coin(r.de.value) end
    if r.de.skill and not r.who then t = t .. (' |cffff8855(Enchanting %d)|r'):format(r.de.skill) end
    parts[#parts + 1] = t
  end
  if r.ah then parts[#parts + 1] = 'AH ' .. coin(r.ah) end
  local verdict = ''
  if r.best == 'de' then verdict = ' |cff40ff60> rozlozit|r' .. (r.who and not r.who.mine and (' |cff9aa6b8(' .. r.who.label .. ')|r') or '')
  elseif r.best == 'ah' then verdict = ' |cff40ff60> aukce|r' end
  tt:AddLine('|cff9aa6b8' .. table.concat(parts, ' | ') .. '|r' .. verdict, 1, 1, 1, true)
end
if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
  pcall(TooltipDataProcessor.AddTooltipPostCall, Enum.TooltipDataType.Item, function(tt, data) pcall(onItem, tt, data) end)
end
