-- ClaudeMaster: data pres vsechny postavy na uctu (ClaudeMasterAccount)
--  * sklad: co ma kazda postava v batozich a v bance -> tooltip itemu "mas i: Oggy 20 (banka 5)"
--  * profily nastaveni: /cm profil ulozit|nacist|smazat <jmeno>, /cm profil (seznam)
local ADDON, ns = ...
-- sklad (batohy / banka) se uklada u kazde postavy, i u tridy, pro kterou addon jinak nic nedela
local pc, safe, safeNum = ns.pc, ns.safe, ns.safeNum

local A = {}
ns.Account = A

local function acc()
  ClaudeMasterAccount = ClaudeMasterAccount or {}
  local a = ClaudeMasterAccount
  a.chars = a.chars or {}
  a.profiles = a.profiles or {}
  return a
end
-- klic postavy = GUID (jedinecny i pro dve postavy se stejnym jmenem); stary klic Jmeno-Realm jen pro prevod
local function me()
  local n, r = safe(pc(UnitName, 'player')), safe(pc(GetRealmName))
  if type(n) ~= 'string' then return nil end
  local legacy = n .. '-' .. (type(r) == 'string' and r or '?')
  local g = safe(pc(UnitGUID, 'player'))
  return type(g) == 'string' and g ~= '' and g or legacy, n, legacy
end

------------------------------------------------------------------------------------------
-- Sklad postav
------------------------------------------------------------------------------------------
local BANK = { -1, -3, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16 }
local function scanBags(list)
  local out = {}
  local getNum = (C_Container and C_Container.GetContainerNumSlots) or GetContainerNumSlots
  local getInfo = C_Container and C_Container.GetContainerItemInfo
  if not (getNum and getInfo) then return out end
  for _, bag in ipairs(list) do
    for slot = 1, safeNum(pc(getNum, bag)) or 0 do
      local info = pc(getInfo, bag, slot)
      local id = type(info) == 'table' and safeNum(info.itemID)
      if id then out[id] = (out[id] or 0) + (safeNum(info.stackCount) or 1) end
    end
  end
  return out
end
-- cele jmeno i s prijmenim (Forever): radek 1 tooltipu postavy nebo UnitPVPName; musi obsahovat jmeno
local function clean(t)
  if type(t) ~= 'string' then return nil end
  t = t:gsub('|c%x%x%x%x%x%x%x%x', ''):gsub('|r', ''):gsub('^%s+', ''):gsub('%s+$', '')
  return t ~= '' and t or nil
end
function A.fullName(name)
  if type(name) ~= 'string' then return nil end
  local best
  local function try(t)
    t = clean(safe(t))
    if t and t ~= name and t:find(name, 1, true) and #t <= #name + 30 and (not best or #t > #best) then best = t end
  end
  if C_TooltipInfo and C_TooltipInfo.GetUnit then
    local d = pc(C_TooltipInfo.GetUnit, 'player')
    local l = type(d) == 'table' and type(d.lines) == 'table' and d.lines[1]
    if type(l) == 'table' then try(l.leftText) end
  end
  try(pc(UnitPVPName, 'player'))
  -- bez jmena realmu ("Oggy Doom-Realm")
  if best then best = best:gsub('%-[^%s]+$', '') end
  return best
end
-- jak postavu ukazat: ikona tridy + "Oggy Doom" (bez ikony textury: "Oggy Doom (Mage)")
function A.label(c, size)
  if type(c) ~= 'table' then return '?' end
  local nm = c.full or c.name or '?'
  local t = c.class and CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[c.class]
  if t then
    size = size or 14
    return ('|TInterface\\Glues\\CharacterCreate\\UI-CharacterCreate-Classes:%d:%d:0:0:256:256:%d:%d:%d:%d|t '):format(size, size,
      math.floor(t[1] * 256 + 0.5), math.floor(t[2] * 256 + 0.5), math.floor(t[3] * 256 + 0.5), math.floor(t[4] * 256 + 0.5)) .. nm
  end
  local cls = c.class and ((LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[c.class]) or c.class)
  return nm .. (cls and (' (' .. cls .. ')') or '')
end
local bankOpen = false
function A.scan(withBank)
  local key, name, legacy = me()
  if not key then return end
  local a = acc()
  local cls = select(2, pc(UnitClass, 'player'))
  local c = a.chars[key]
  -- prevod ze stareho klice (jmeno): jen kdyz sedi trida - jinak jsou to data druhe postavy se stejnym jmenem
  local old = legacy ~= key and a.chars[legacy]
  if old then
    if not c and old.class == cls then c = old end
    if old.class == cls then a.chars[legacy] = nil end
  end
  c = c or {}
  c.name, c.class, c.at = name, cls, time and time() or 0
  c.realm = safe(pc(GetRealmName))
  c.full = A.fullName(name) or c.full
  -- pro hodnoceni itemu z jinych postav: level, spec a nasazene vybaveni
  c.level = ns.safeNum(pc(UnitLevel, 'player')) or c.level
  if ns.Gear and ns.Gear.spec then c.spec = pc(ns.Gear.spec) or c.spec end
  -- profese (kdo na uctu umi rozlozit / vyrobit)
  local pr = ns.Gear and ns.Gear.myProfs and pc(ns.Gear.myProfs)
  if type(pr) == 'table' and next(pr) then
    local t = {}
    for k, v in pairs(pr) do if type(v) == 'number' then t[k] = v end end
    c.profs = t
  end
  local eq = {}
  for slot = 1, 18 do
    local l = safe(pc(GetInventoryItemLink, 'player', slot))
    if type(l) == 'string' then eq[slot] = l end
  end
  c.eq = eq
  c.bags = scanBags({ 0, 1, 2, 3, 4, 5 })
  pcall(A.scanSaved, c)
  if withBank then c.bank = scanBags(BANK) c.bankAt = time and time() or 0 end
  a.chars[key] = c
end
-- raid lockouty postavy: c.saved = { [jmeno instance] = { reset = epoch, killed = {boss = true}, n, total } }
function A.scanSaved(c)
  local num = safeNum(pc(GetNumSavedInstances))
  if not num then return end
  local now = time and time() or 0
  local saved = {}
  for i = 1, num do
    local name, _, reset, _, locked, _, _, isRaid, _, _, nEnc, prog = pc(GetSavedInstanceInfo, i)
    name, reset = safe(name), safeNum(reset)
    if type(name) == 'string' and reset and reset > 0 and safe(locked) ~= false then
      local e = { reset = now + reset, killed = {}, n = safeNum(prog) or 0, total = safeNum(nEnc) or 0, raid = safe(isRaid) and true or nil }
      for j = 1, e.total do
        local bn, _, dead = pc(GetSavedInstanceEncounterInfo, i, j)
        bn = safe(bn)
        if type(bn) == 'string' and safe(dead) then e.killed[bn] = true end
      end
      saved[name] = e
    end
  end
  c.saved = saved
end
-- je postava tento tyden ulozena v instanci (raid)? vraci zaznam nebo nil (prosle se neberou)
function A.savedIn(c, inst)
  local s = type(c) == 'table' and type(c.saved) == 'table' and c.saved[inst]
  if type(s) ~= 'table' then return nil end
  if time and s.reset and s.reset < time() then return nil end
  return s
end
-- postavy na uctu s profesi a skillem aspon min: { {label, skill, mine} } (nejvyssi skill prvni)
function A.withProf(prof, min)
  local key = me()
  local out = {}
  for k, c in pairs(acc().chars) do
    local sk = type(c.profs) == 'table' and c.profs[prof]
    if type(sk) == 'number' and sk >= (min or 0) then out[#out + 1] = { label = c.full or c.name or k, skill = sk, mine = k == key } end
  end
  table.sort(out, function(a, b) if a.mine ~= b.mine then return a.mine end return a.skill > b.skill end)
  return out
end
-- moje postava (zaznam z ClaudeMasterAccount) a jeji klic
function A.mine()
  local key = me()
  return key and acc().chars[key], key
end
-- ostatni postavy na uctu (pro hodnoceni itemu): { {key, c} }
function A.alts()
  local key = me()
  local out = {}
  for k, c in pairs(acc().chars) do if k ~= key and type(c) == 'table' then out[#out + 1] = { key = k, c = c } end end
  return out
end
-- postavy na uctu s ulozenou bankou / batohy: { {key, name, class, bank, bankAt, mine} } (moje prvni)
function A.bankChars()
  local key = me()
  local out = {}
  for k, c in pairs(acc().chars) do
    if type(c.bank) == 'table' or type(c.bags) == 'table' then
      out[#out + 1] = { key = k, name = c.name or k, full = c.full, class = c.class, bank = c.bank, bags = c.bags, bankAt = c.bankAt, mine = k == key }
    end
  end
  table.sort(out, function(x, y)
    if x.mine ~= y.mine then return x.mine end
    return tostring(x.name) < tostring(y.name)
  end)
  return out
end
-- kolik toho maji ostatni postavy (a moje banka): { {who, bags, bank} }, soucet
function A.elsewhere(id)
  local key, myName = me()
  local out, sum = {}, 0
  for k, c in pairs(acc().chars) do
    local b = (c.bags and c.bags[id]) or 0
    local bk = (c.bank and c.bank[id]) or 0
    if k == key then b = 0 end   -- vlastni batoh vidis
    if b + bk > 0 then
      local nm = (c.name == myName) and A.label(c) or (c.full or c.name or k)
      out[#out + 1] = { who = (k == key) and 'banka' or nm, bags = b, bank = bk, mine = k == key }
      sum = sum + b + bk
    end
  end
  table.sort(out, function(x, y) return (x.bags + x.bank) > (y.bags + y.bank) end)
  return out, sum
end
local f = CreateFrame('Frame')
for _, e in ipairs({ 'PLAYER_ENTERING_WORLD', 'BAG_UPDATE_DELAYED', 'BANKFRAME_OPENED', 'BANKFRAME_CLOSED', 'PLAYERBANKSLOTS_CHANGED',
  'PLAYER_EQUIPMENT_CHANGED', 'PLAYER_LEVEL_UP', 'PLAYER_TALENT_UPDATE', 'UPDATE_INSTANCE_INFO', 'BOSS_KILL', 'ENCOUNTER_END' }) do
  pcall(f.RegisterEvent, f, e)
end
local pend = false
f:SetScript('OnEvent', function(_, e)
  if e == 'PLAYER_ENTERING_WORLD' or e == 'BOSS_KILL' or e == 'ENCOUNTER_END' then
    -- lockouty: hra je posle az po RequestRaidInfo (UPDATE_INSTANCE_INFO)
    if C_Timer then C_Timer.After(e == 'PLAYER_ENTERING_WORLD' and 5 or 3, function() pcall(RequestRaidInfo) end) end
  end
  if e == 'BANKFRAME_OPENED' then bankOpen = true elseif e == 'BANKFRAME_CLOSED' then pcall(A.scan, true) bankOpen = false return end
  if pend or not C_Timer then return end
  pend = true
  C_Timer.After(1, function() pend = false pcall(A.scan, bankOpen) end)
end)
-- /cm postavy: co je ulozene ve spolecnem souboru uctu (ladeni)
function A.listChars()
  local say = ns.say or print
  local key = me()
  local n = 0
  for k, c in pairs(acc().chars) do
    n = n + 1
    local nb, nk = 0, 0
    for _ in pairs(c.bags or {}) do nb = nb + 1 end
    for _ in pairs(c.bank or {}) do nk = nk + 1 end
    say(('  %s%s: batohy %d druhu, banka %s, naposledy %s'):format(A.label(c), k == key and ' - ty' or '', nb,
      c.bank and (nk .. ' druhu') or 'neulozena', (c.at and date) and date('%d.%m. %H:%M', c.at) or '?'))
  end
  say(('Ulozenych postav: %d. Soubor: WTF\\Account\\<UCET>\\SavedVariables\\ClaudeMaster.lua (spolecny pro ucet, zapisuje se pri odhlaseni).'):format(n))
end
if not ns.enabled then return end
-- tooltip itemu: kde dalsi kusy jsou
local function onItem(tt, data)
  if not (ns.db and ns.db.altTips ~= false) then return end
  local id = type(data) == 'table' and safeNum(data.id)
  if not id then return end
  local l, sum = A.elsewhere(id)
  if sum <= 0 then return end
  local parts = {}
  for i, e in ipairs(l) do
    if i > 4 then break end
    if e.mine then parts[#parts + 1] = ('banka %d'):format(e.bank)
    else parts[#parts + 1] = e.who .. ' ' .. (e.bags + e.bank) .. (e.bank > 0 and (' (banka ' .. e.bank .. ')') or '') end
  end
  tt:AddLine('|cff66ccffMas i:|r ' .. table.concat(parts, ', '), 0.8, 0.8, 0.8, true)
end
if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
  pcall(TooltipDataProcessor.AddTooltipPostCall, Enum.TooltipDataType.Item, function(tt, data) pcall(onItem, tt, data) end)
end

------------------------------------------------------------------------------------------
-- Profily nastaveni
------------------------------------------------------------------------------------------
-- co neni nastaveni (data, pozice, mereni): neprenaset
local SKIP = { bugs = true, spellDump = true, hpScale = true, craftOffV = true, peerProfs = true, trainSpells = true,
  taxiKnown = true, taxiSwap = true, ahPrice = true, craftShop = true, craftPlanMats = true, craftSel = true,
  routeOpen = true, routeMin = true, lastBook = true, mobs = true, memory = true }
local function copySettings(src)
  local t = {}
  for k, v in pairs(src or {}) do
    if not SKIP[k] then
      local ty = type(v)
      if ty == 'boolean' or ty == 'number' or ty == 'string' then t[k] = v
      elseif ty == 'table' and (k == 'gearWeights' or k:find('Point$')) then
        local c = {} for a, b in pairs(v) do if type(b) ~= 'table' then c[a] = b end end t[k] = c
      end
    end
  end
  return t
end
function A.profile(cmd, name)
  local a = acc()
  cmd = (cmd or ''):lower()
  if cmd == 'ulozit' or cmd == 'save' then
    if not name or name == '' then ns.say('Pouziti: /cm profil ulozit <jmeno>') return end
    a.profiles[name] = { at = date and date('%Y-%m-%d') or '?', from = select(2, me()), set = copySettings(ns.db) }
    ns.say(('Profil "%s" ulozen (%d nastaveni).'):format(name, (function() local n = 0 for _ in pairs(a.profiles[name].set) do n = n + 1 end return n end)()))
  elseif cmd == 'nacist' or cmd == 'load' then
    local p = name and a.profiles[name]
    if not p then ns.say('Profil "' .. tostring(name) .. '" neexistuje. /cm profil = seznam') return end
    for k, v in pairs(p.set) do
      if type(v) == 'table' then local c = {} for x, y in pairs(v) do c[x] = y end ns.db[k] = c else ns.db[k] = v end
    end
    ns.say(('Profil "%s" nacten. Pro jistotu dej /reload.'):format(name))
  elseif cmd == 'smazat' or cmd == 'delete' then
    if name and a.profiles[name] then a.profiles[name] = nil ns.say('Profil "' .. name .. '" smazan.') end
  else
    local any = false
    for n, p in pairs(a.profiles) do any = true ns.say(('  %s - z %s, %s'):format(n, p.from or '?', p.at or '?')) end
    if not any then ns.say('Zadne profily. /cm profil ulozit <jmeno> ulozi nastaveni teto postavy.') end
    ns.say('/cm profil ulozit|nacist|smazat <jmeno>')
  end
end
