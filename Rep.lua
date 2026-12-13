-- ClaudeMaster: reputace (Pruzkumnik > Svet > Reputace), data z ForeverDB:
--  * rfac / rfaci (frakce a strana), repitem (odmeny podle stupne), repnpc (quartermasteri), rprice (cena podle stupne)
--  * qrep (kolik repu da quest), krep (kolik repu da zabiti moba a do jakeho stupne)
-- U kazde frakce: tvuj stupen, kolik odmen je vylepseni pro tve postavy (vahy gearu) nebo recept pro tvou profesi
-- a nejrychlejsi cesta dal: questy, ktere muzes vzit, a mobove, kteri jeste rep davaji.
local ADDON, ns = ...
if not ns.enabled then return end
local pc, safe, safeNum = ns.pc, ns.safe, ns.safeNum

local RE = {}
ns.Rep = RE

local function R() return ns.Route end
local function DB() return R() and R().DB and R().DB() end
local QCOL = { [0] = 'ff9d9d9d', 'ffffffff', 'ff1eff00', 'ff0070dd', 'ffa335ee', 'ffff8000' }
-- stupne v ForeverDB: 0 Hated .. 7 Exalted (hra: standingID 1..8)
local STAND = { [0] = 'Hated', 'Hostile', 'Unfriendly', 'Neutral', 'Friendly', 'Honored', 'Revered', 'Exalted' }
local SCOL = { [0] = 'ffcc2222', 'ffff0000', 'ffee6622', 'ffffff00', 'ff00ff00', 'ff00ff88', 'ff00ffcc', 'ff00ffff' }
RE.STAND = STAND
-- frakce, ktere nejsou "reputace k farmeni" (profesni vetve, systemove, testovaci)
local SKIP = { [46] = true, [83] = true, [86] = true, [289] = true, [549] = true, [550] = true, [551] = true, [569] = true,
  [570] = true, [571] = true, [574] = true, [709] = true, [891] = true, [892] = true, [2800] = true, [2801] = true,
  [2802] = true, [2807] = true, [2719] = true }
-- recepty (item class 9): podtrida -> profese
local RECIPE = { [1] = 'Leatherworking', [2] = 'Tailoring', [3] = 'Engineering', [4] = 'Blacksmithing', [5] = 'Cooking',
  [6] = 'Alchemy', [7] = 'First Aid', [8] = 'Enchanting', [9] = 'Fishing' }

local function standLabel(s)
  local g = _G['FACTION_STANDING_LABEL' .. ((s or 3) + 1)]
  return type(g) == 'string' and g or STAND[s or 3] or '?'
end
local function stText(s) return ('|c%s%s|r'):format(SCOL[s or 3] or 'ffffffff', standLabel(s)) end
local function itemIcon(id)
  local f = (C_Item and C_Item.GetItemIconByID) or GetItemIcon
  return (f and pc(f, id)) or 'Interface\\Icons\\INV_Misc_QuestionMark'
end
local function itemName(id)
  local it = DB().item[id]
  return ('|c%s%s|r'):format(QCOL[it and it[2] or 1] or 'ffffffff', it and it[1] or ('#' .. id))
end
local function myFaction() return safe(pc(UnitFactionGroup, 'player')) end

-- muj stav u frakce: stupen (0..7), hodnota v ramci stupne, max stupne; nil = frakci jeste neznas
function RE.mine(fid)
  if C_Reputation and C_Reputation.GetFactionDataByID then
    local d = pc(C_Reputation.GetFactionDataByID, fid)
    if type(d) == 'table' and safe(d.name) then
      local r = safeNum(d.reaction)
      local lo, hi, cur = safeNum(d.currentReactionThreshold), safeNum(d.nextReactionThreshold), safeNum(d.currentStanding)
      if r then return r - 1, (cur and lo) and cur - lo or nil, (hi and lo) and hi - lo or nil end
    end
  end
  if GetFactionInfoByID then
    local name, _, st, lo, hi, val = pc(GetFactionInfoByID, fid)
    st = safeNum(st)
    if safe(name) and st and st > 0 then
      lo, hi, val = safeNum(lo), safeNum(hi), safeNum(val)
      return st - 1, (val and lo) and val - lo or nil, (hi and lo) and hi - lo or nil
    end
  end
  return nil
end

-- frakce pro tebe: tvoje strana nebo obe, ne zavreny obsah (AQ / ZG / MC)
local function factions()
  local D = DB()
  local out = {}
  local side = myFaction() == 'Horde' and 'h' or 'a'
  local closed = R().CONTENT and R().CONTENT.closedRep or {}
  for fid, name in pairs(D.rfac or {}) do
    local inf = D.rfaci and D.rfaci[fid]
    local s = type(inf) == 'table' and inf[1] or 'b'
    if not SKIP[fid] and not closed[fid] and fid ~= 749 and (s == 'b' or s == side) and type(name) == 'string' then
      out[#out + 1] = { id = fid, name = name, desc = type(inf) == 'table' and inf[3] or nil }
    end
  end
  return out
end

-- odmeny frakce: { {id, need (stupen), kind = 'gear'/'recipe'/'other', prof, best, who} }
local function rewards(fid, chars)
  local D = DB()
  local out, seen = {}, {}
  local profs = ns.Gear and ns.Gear.myProfs and ns.Gear.myProfs() or {}
  for need, list in pairs(D.repitem and D.repitem[fid] or {}) do
    for _, id in ipairs(type(list) == 'table' and list or {}) do
      local it = D.item[id]
      local nm = it and it[1] or ''
      if it and not seen[id] and not nm:find('^Test ') and not nm:find('^UNUSED') and not nm:find('^%[')
        and not (D.nyi and D.nyi['i' .. id]) then
        seen[id] = true
        local e = { id = id, need = tonumber(need) or 4 }
        if it[5] == 2 or it[5] == 4 then
          e.kind = 'gear'
          if ns.Raid and ns.Raid.evalDrop then
            local res = ns.Raid.evalDrop(id, chars)
            e.best, e.who = res.best, res.list
          end
        elseif it[5] == 9 then
          e.kind = 'recipe'
          e.prof = RECIPE[it[6] or -1]
          e.mine = e.prof and profs[e.prof] ~= nil
        else
          e.kind = 'other'
        end
        out[#out + 1] = e
      end
    end
  end
  return out
end
-- questy k zavrenemu obsahu (Naxx / AQ / ZG sety), ktere ForeverDB jako zavrene nepozna
local CLOSEDQ = { 'Naxxramas', 'Cryptstalker', 'Bonescythe', 'Dreadnaught', 'Plagueheart', 'Frostfire', 'Earthshatter', 'Dreamwalker',
  'Redemption Armor', 'Vestments of Faith', 'Colossus', "C'Thun", 'Ossirian', 'Hakkar' }
local function closedTitle(t)
  for _, w in ipairs(CLOSEDQ) do if type(t) == 'string' and t:find(w, 1, true) then return true end end
end
-- questy, ktere rep davaji a muzes je vzit: { {q, v} } serazene
local qIdx
local function questsFor(fid)
  local D = DB()
  if not qIdx then
    qIdx = {}
    for q, t in pairs(D.qrep or {}) do
      for f, v in pairs(t) do
        if v > 0 then qIdx[f] = qIdx[f] or {} qIdx[f][#qIdx[f] + 1] = { q = q, v = v } end
      end
    end
  end
  local out = {}
  local inLog = R().inLogSet and R().inLogSet() or {}
  for _, e in ipairs(qIdx[fid] or {}) do
    if D.quest[e.q] and not R().done(e.q) and not (R().questGone and R().questGone(e.q))
      and not (R().questObtainable and R().questObtainable(e.q) == false) and not closedTitle(D.quest[e.q][1]) then
      local giverOk = false
      for _, g in ipairs(D.qg[e.q] or {}) do if R().factionOk(g) then giverOk = true break end end
      if giverOk and (inLog[e.q] or R().canTake(e.q, inLog) ~= false) and not (R().isRepeatable and R().isRepeatable(e.q) and false) then
        out[#out + 1] = { q = e.q, v = e.v, log = inLog[e.q] and true or nil, lvl = D.quest[e.q][2] or 0, min = D.quest[e.q][3] or 1 }
      end
    end
  end
  table.sort(out, function(a, b) if a.v ~= b.v then return a.v > b.v end return a.lvl < b.lvl end)
  return out
end
-- mobove, kteri rep davaji (krep), jen do stupne, ktery jeste nemas
local kIdx
local function killsFor(fid, st)
  local D = DB()
  if not kIdx then
    kIdx = {}
    for npc, l in pairs(D.krep or {}) do
      for _, e in ipairs(l) do
        if (e[2] or 0) > 0 then kIdx[e[1]] = kIdx[e[1]] or {} kIdx[e[1]][#kIdx[e[1]] + 1] = { npc = npc, v = e[2], upto = e[3] or 7 } end
      end
    end
  end
  local out = {}
  for _, e in ipairs(kIdx[fid] or {}) do
    local n = D.npc[e.npc]
    if n and (st == nil or e.upto > st or (e.upto == 7)) and (not R().srcOpen or R().srcOpen(e.npc) ~= false) then
      out[#out + 1] = { npc = e.npc, v = e.v, upto = e.upto, name = n[1], lmin = tonumber(n[3]) or 0, lmax = tonumber(n[4]) or 0 }
    end
  end
  table.sort(out, function(a, b) if a.v ~= b.v then return a.v > b.v end return a.lmin < b.lmin end)
  return out
end

local function short(label) return (tostring(label or '?'):gsub('|T.-|t%s*', '')) end
local function pctText(p)
  if not p then return '' end
  return ('|cff40ff60+%d %%|r'):format(math.floor(p * 100 + 0.5))
end

-- Prehled frakci
function RE.list(done, again)
  local D = DB()
  local miss0 = ns.Raid and ns.Raid.nMissing or 0
  if not (D and D.rfac) then return { { text = '|cff9aa6b8Reputace potrebuji novejsi ForeverDB.|r' } } end
  local chars = ns.Raid and ns.Raid.chars and ns.Raid.chars() or {}
  local rows = {}
  for _, f in ipairs(factions()) do
    local st, val, max = RE.mine(f.id)
    local rw = rewards(f.id, chars)
    local nUp, nNow, best, nRec = 0, 0, nil, 0
    for _, e in ipairs(rw) do
      if e.best and e.best > 0.02 then
        nUp = nUp + 1
        if st and st >= e.need then nNow = nNow + 1 end
        if not best or e.best > best then best = e.best end
      end
      if e.kind == 'recipe' and e.mine then nRec = nRec + 1 end
    end
    local qs = questsFor(f.id)
    local ks = killsFor(f.id, st)
    local qsum = 0
    for _, q in ipairs(qs) do qsum = qsum + q.v end
    if #rw > 0 or #qs > 0 or #ks > 0 or st then
      local parts = {}
      if nUp > 0 then parts[#parts + 1] = ('|cff40ff60%d vylepseni|r%s'):format(nUp, nNow > 0 and (' (%d uz muzes koupit)'):format(nNow) or '') end
      if nRec > 0 then parts[#parts + 1] = ('|cff66ccff%d receptu pro tvou profesi|r'):format(nRec) end
      if #qs > 0 then parts[#parts + 1] = ('%d questu (+%d)'):format(#qs, qsum) end
      if #ks > 0 then parts[#parts + 1] = ('mobove (+%d za kill)'):format(ks[1].v) end
      if #parts == 0 then parts[1] = '|cff9aa6b8nic dalsiho|r' end
      local prog = (st and val and max and max > 0 and st < 7) and (' %d/%d'):format(val, max) or ''
      rows[#rows + 1] = { st = st, score = (best or 0) * 10 + nRec + (st and 0.5 or 0), row = {
        icon = 'Interface\\Icons\\INV_Misc_Note_02',
        title = f.name .. ' ' .. (st and (stText(st) .. '|cff9aa6b8' .. prog .. '|r') or '|cff808080(jeste neznas)|r'),
        sub = table.concat(parts, ', '), right = best and pctText(best) or '', tip = f.desc,
        open = function() return RE.faction(f.id) end } }
    end
  end
  table.sort(rows, function(a, b)
    if (a.st ~= nil) ~= (b.st ~= nil) then return a.st ~= nil end
    if a.score ~= b.score then return a.score > b.score end
    return a.row.title < b.row.title
  end)
  local out = { { text = '|cff9aa6b8Frakce podle toho, kolik ti (a tvym altum) daji: vylepseni gearu, recepty, questy a mobove na rep. Klik = detail.|r' } }
  local head
  for _, r in ipairs(rows) do
    local h = r.st and 'Tvoje frakce' or 'Frakce, ktere jeste neznas'
    if h ~= head then out[#out + 1] = { head = h } head = h end
    out[#out + 1] = r.row
  end
  if ns.Raid and ns.Raid.RETRY then ns.Raid.RETRY(RE.list, done, miss0, again) end
  return out
end

-- Detail frakce
function RE.faction(fid)
  local D = DB()
  local name = D.rfac[fid] or ('#' .. fid)
  local inf = D.rfaci and D.rfaci[fid]
  local st, val, max = RE.mine(fid)
  local chars = ns.Raid and ns.Raid.chars and ns.Raid.chars() or {}
  local out = { { hero = true, icon = 'Interface\\Icons\\INV_Misc_Note_02', title = '|cffffd200' .. name .. '|r',
    sub = st and (stText(st) .. ((val and max and st < 7) and (' %d / %d'):format(val, max) or '')) or 'jeste neznas',
    tip = type(inf) == 'table' and inf[3] or nil } }
  -- odmeny: vylepseni nahore, pak recepty pro tvou profesi, pak zbytek podle stupne
  local rw = rewards(fid, chars)
  table.sort(rw, function(a, b)
    local sa = (a.best or 0) + (a.mine and 0.01 or 0)
    local sb = (b.best or 0) + (b.mine and 0.01 or 0)
    if sa ~= sb then return sa > sb end
    if a.need ~= b.need then return a.need < b.need end
    return a.id < b.id
  end)
  -- recepty pro profese, ktere nemas: jen souhrn (ACA jich ma stovky)
  local other, keep = {}, {}
  for _, e in ipairs(rw) do
    if e.kind == 'recipe' and not e.mine then other[e.prof or '?'] = (other[e.prof or '?'] or 0) + 1 else keep[#keep + 1] = e end
  end
  rw = keep
  if #rw > 0 then
    out[#out + 1] = { head = ('Odmeny (%d)'):format(#rw), style = 'loot' }
    for i, e in ipairs(rw) do
      if i > 80 then break end
      local who = {}
      for _, x in ipairs(e.who or {}) do who[#who + 1] = short(x.ch.label) .. ' ' .. pctText(x.pct) end
      local pr = D.rprice and D.rprice[e.id]
      local price = pr and (pr[math.max(1, math.min(5, (st or 4) - 2))] or pr[1])
      local coin = price and price > 0 and ns.MobDB and ns.MobDB.coin and ns.MobDB.coin(price) or nil
      local sub = (st and st >= e.need) and ('|cff40ff60' .. standLabel(e.need) .. '|r') or ('|cffff8855od ' .. standLabel(e.need) .. '|r')
      if e.kind == 'recipe' then sub = sub .. ' - recept ' .. (e.prof or '?') .. (e.mine and ' |cff66ccff(tvoje profese)|r' or '') end
      if #who > 0 then sub = sub .. ' - ' .. table.concat(who, ', ') end
      if coin then sub = sub .. ' - ' .. coin end
      out[#out + 1] = { icon = itemIcon(e.id), title = itemName(e.id), sub = sub, right = e.best and pctText(e.best) or '',
        link = 'item:' .. e.id, open = ns.Explore and function() return ns.Explore.item(e.id) end or nil }
    end
  end
  local ot = {}
  for p, n in pairs(other) do ot[#ot + 1] = ('%s %d'):format(p, n) end
  table.sort(ot)
  if #ot > 0 then
    out[#out + 1] = { icon = 'Interface\\Icons\\INV_Scroll_03', title = '|cff9aa6b8Recepty pro jine profese|r', sub = table.concat(ot, ', ') }
  end
  -- kde koupit
  local rn = D.repnpc and D.repnpc[fid]
  if type(rn) == 'table' and type(rn.q) == 'table' and #rn.q > 0 then
    out[#out + 1] = { head = 'Prodava (quartermaster)' }
    local me = R().playerPos()
    for _, npc in ipairs(rn.q) do
      local key = 'c' .. npc
      if R().factionOk(key) ~= false then
        local best, bd
        for _, s in ipairs(R().spots(key)) do local d = me and R().dist(me, s.w) if not bd or (d and d < bd) then best, bd = s, d end end
        out[#out + 1] = { icon = 'Interface\\Icons\\INV_Misc_Coin_01', title = R().npcName(key) or ('#' .. npc),
          sub = best and best.map and R().mapName(best.map) or '?', right2 = bd and (math.floor(bd + 0.5) .. ' yd') or '', p = best,
          open = ns.Explore and function() return ns.Explore.npc(npc) end or nil }
      end
    end
  end
  -- jak ziskat rep
  local qs = questsFor(fid)
  if #qs > 0 then
    local sum = 0 for _, q in ipairs(qs) do sum = sum + q.v end
    out[#out + 1] = { head = ('Questy (%d, celkem +%d)'):format(#qs, sum) }
    for i, q in ipairs(qs) do
      if i > 25 then break end
      out[#out + 1] = { icon = 'Interface\\GossipFrame\\AvailableQuestIcon',
        title = ('|cff9aa6b8[%d]|r %s%s'):format(q.lvl, D.quest[q.q][1] or ('#' .. q.q), q.log and ' |cff66ccff(v logu)|r' or ''),
        sub = q.min > (safeNum(pc(UnitLevel, 'player')) or 60) and ('|cffff8855od lvl %d|r'):format(q.min) or '',
        right = ('|cff40ff60+%d|r'):format(q.v), link = 'quest:' .. q.q,
        open = ns.Explore and function() return ns.Explore.quest(q.q) end or nil }
    end
  end
  local ks = killsFor(fid, st)
  if #ks > 0 then
    out[#out + 1] = { head = 'Mobove' }
    for i, k in ipairs(ks) do
      if i > 15 then break end
      out[#out + 1] = { icon = 'Interface\\Icons\\INV_Misc_Bone_HumanSkull_01',
        title = ('%s |cff9aa6b8[%d-%d]|r'):format(k.name, k.lmin, k.lmax),
        sub = k.upto < 7 and ('do ' .. standLabel(k.upto)) or 'az do Exalted', right = ('|cff40ff60+%d|r'):format(k.v),
        open = ns.Explore and function() return ns.Explore.npc(k.npc) end or nil }
    end
  end
  return out, name
end
