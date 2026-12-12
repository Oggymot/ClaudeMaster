-- Zdroj tooltipu pro simulator (tools/sim.lua): co by hra vratila z C_TooltipInfo.GetItemByID(id).
-- Poradi:
--  1. "hra"  - skutecne tooltipy ze hry: /cm tipy ulozi ClaudeMasterAccount.tipDump (SavedVariables ClaudeMaster.lua)
--  2. "sims" - syntetizovane z databaze wowsims/classic (tools/sim/wowsims2lua.py), format jako anglicky Classic klient
--  3. nil    - item bez statu (ve hre "nema data ze serveru")
-- Barvy radku se nesimuluji: Gear.parse je potrebuje jen u "Requires Level" (cervene = vyssi level) - to dopocitame.
local M = {}

local D, DUMP, SIMS = nil, nil, nil
M.counts = { hra = 0, sims = 0, nic = 0 }

local INVTEXT = { INVTYPE_HEAD = 'Head', INVTYPE_NECK = 'Neck', INVTYPE_SHOULDER = 'Shoulder', INVTYPE_CLOAK = 'Back',
  INVTYPE_CHEST = 'Chest', INVTYPE_ROBE = 'Chest', INVTYPE_WRIST = 'Wrist', INVTYPE_HAND = 'Hands', INVTYPE_WAIST = 'Waist',
  INVTYPE_LEGS = 'Legs', INVTYPE_FEET = 'Feet', INVTYPE_FINGER = 'Finger', INVTYPE_TRINKET = 'Trinket',
  INVTYPE_WEAPON = 'One-Hand', INVTYPE_2HWEAPON = 'Two-Hand', INVTYPE_WEAPONMAINHAND = 'Main Hand',
  INVTYPE_WEAPONOFFHAND = 'Off Hand', INVTYPE_SHIELD = 'Off Hand', INVTYPE_HOLDABLE = 'Held In Off-hand',
  INVTYPE_RANGED = 'Ranged', INVTYPE_RANGEDRIGHT = 'Ranged', INVTYPE_THROWN = 'Thrown', INVTYPE_RELIC = 'Relic' }
local ARMORSUB = { [1] = 'Cloth', [2] = 'Leather', [3] = 'Mail', [4] = 'Plate', [6] = 'Shield' }
local WEAPSUB = { [0] = 'Axe', [1] = 'Axe', [2] = 'Bow', [3] = 'Gun', [4] = 'Mace', [5] = 'Mace', [6] = 'Polearm', [7] = 'Sword',
  [8] = 'Sword', [10] = 'Staff', [13] = 'Fist Weapon', [15] = 'Dagger', [16] = 'Thrown', [18] = 'Crossbow', [19] = 'Wand',
  [20] = 'Fishing Pole' }
local CBIT = { WARRIOR = 1, PALADIN = 2, HUNTER = 4, ROGUE = 8, PRIEST = 16, SHAMAN = 64, MAGE = 128, WARLOCK = 256, DRUID = 1024 }
local CORDER = { 'WARRIOR', 'PALADIN', 'HUNTER', 'ROGUE', 'PRIEST', 'SHAMAN', 'MAGE', 'WARLOCK', 'DRUID' }
local CNAME = { WARRIOR = 'Warrior', PALADIN = 'Paladin', HUNTER = 'Hunter', ROGUE = 'Rogue', PRIEST = 'Priest',
  SHAMAN = 'Shaman', MAGE = 'Mage', WARLOCK = 'Warlock', DRUID = 'Druid' }
M.INVT = { 'INVTYPE_HEAD', 'INVTYPE_NECK', 'INVTYPE_SHOULDER', 'INVTYPE_BODY', 'INVTYPE_CHEST', 'INVTYPE_WAIST', 'INVTYPE_LEGS',
  'INVTYPE_FEET', 'INVTYPE_WRIST', 'INVTYPE_HAND', 'INVTYPE_FINGER', 'INVTYPE_TRINKET', 'INVTYPE_WEAPON', 'INVTYPE_SHIELD',
  'INVTYPE_RANGED', 'INVTYPE_CLOAK', 'INVTYPE_2HWEAPON', 'INVTYPE_BAG', 'INVTYPE_TABARD', 'INVTYPE_ROBE', 'INVTYPE_WEAPONMAINHAND',
  'INVTYPE_WEAPONOFFHAND', 'INVTYPE_HOLDABLE', 'INVTYPE_AMMO', 'INVTYPE_THROWN', 'INVTYPE_RANGEDRIGHT', 'INVTYPE_QUIVER', 'INVTYPE_RELIC' }

function M.classesLine(id)
  local it = D.item[id]
  local m = it and tonumber(it[9])
  if not m or m <= 0 or m == 32767 or m == 1535 or m == 1503 then return nil end
  local l = {}
  for _, c in ipairs(CORDER) do if math.floor(m / CBIT[c]) % 2 == 1 then l[#l + 1] = CNAME[c] end end
  if #l == 0 or #l == #CORDER then return nil end
  return 'Classes: ' .. table.concat(l, ', ')
end

-- staty wowsims (index z proto/common.proto enum Stat) -> radky anglickeho Classic tooltipu
local BASE = { [0] = 'Strength', [1] = 'Agility', [2] = 'Stamina', [3] = 'Intellect', [4] = 'Spirit' }
local RES = { [35] = 'Arcane', [36] = 'Fire', [37] = 'Frost', [38] = 'Nature', [39] = 'Shadow' }
local SCH = { [6] = 'Arcane', [7] = 'Fire', [8] = 'Frost', [9] = 'Holy', [10] = 'Nature', [11] = 'Shadow' }
local function simsLines(id, e)
  local s = e.s or {}
  local L = {}
  local function add(l, r) L[#L + 1] = { leftText = l, rightText = r } end
  local it = D.item[id]
  add(it and it[1] or ('item ' .. id))
  if e.u then add('Unique') end
  local loc = it and M.INVT[it[7] or 0]
  local sub = it and ((it[5] == 4 and ARMORSUB[it[6]]) or (it[5] == 2 and WEAPSUB[it[6]])) or nil
  if loc and INVTEXT[loc] then add(INVTEXT[loc], sub) end
  if e.mn and e.sp and e.sp > 0 then
    add(('%d - %d Damage'):format(e.mn, e.mx), ('Speed %.2f'):format(e.sp))
    add(('(%.1f damage per second)'):format((e.mn + e.mx) / 2 / e.sp))
  end
  if (s[26] or 0) > 0 then add(('%d Armor'):format(s[26])) end
  if (s[30] or 0) > 0 and loc == 'INVTYPE_SHIELD' then add(('%d Block'):format(s[30])) end
  for k = 0, 4 do if s[k] then add(('%s%d %s'):format(s[k] > 0 and '+' or '', s[k], BASE[k])) end end
  for k = 35, 39 do if s[k] then add(('+%d %s Resistance'):format(s[k], RES[k])) end end
  local cl = M.classesLine(id)
  if cl then add(cl) end
  if it and (it[3] or 0) > 1 then add('Requires Level ' .. it[3]) end
  -- Equip: radky (formulace jako Classic Era klient 1.15)
  local sp, heal = s[5] or 0, s[41] or 0
  if heal > 0 and sp > 0 and heal ~= sp then
    add(('Equip: Increases healing done by up to %d and damage done by up to %d for all magical spells and effects.'):format(heal, sp))
  elseif sp > 0 then add(('Equip: Increases damage and healing done by magical spells and effects by up to %d.'):format(sp))
  elseif heal > 0 then add(('Equip: Increases healing done by spells and effects by up to %d.'):format(heal)) end
  for k = 6, 11 do if s[k] then add(('Equip: Increases damage done by %s spells and effects by up to %d.'):format(SCH[k], s[k])) end end
  if s[14] then add(('Equip: Improves your chance to get a critical strike with spells by %d%%.'):format(s[14])) end
  if s[13] then add(('Equip: Improves your chance to hit with spells by %d%%.'):format(s[13])) end
  if s[19] then add(('Equip: Improves your chance to get a critical strike by %d%%.'):format(s[19])) end
  if s[18] then add(('Equip: Improves your chance to hit by %d%%.'):format(s[18])) end
  if s[17] then add(('Equip: +%d Attack Power.'):format(s[17]))
  elseif s[27] then add(('Equip: +%d ranged Attack Power.'):format(s[27])) end
  if s[43] then add(('Equip: +%d Attack Power in Cat, Bear, and Dire Bear forms only.'):format(s[43])) end
  if s[12] then add(('Equip: Restores %d mana per 5 sec.'):format(s[12])) end
  if s[16] then add(('Equip: Decreases the magical resistances of your spell targets by %d.'):format(s[16])) end
  if s[28] then add(('Equip: Increased Defense +%d.'):format(s[28])) end
  if s[31] then add(('Equip: Increases your chance to dodge an attack by %d%%.'):format(s[31])) end
  if s[32] then add(('Equip: Increases your chance to parry an attack by %d%%.'):format(s[32])) end
  if s[29] then add(('Equip: Increases your chance to block attacks with a shield by %d%%.'):format(s[29])) end
  if (s[30] or 0) > 0 and loc ~= 'INVTYPE_SHIELD' then add(('Equip: Increases the block value of your shield by %d.'):format(s[30])) end
  if e.set then add(e.set .. ' (0/8)') end
  return L
end

-- radky z dumpu ze hry: "levy\tpravy\n..." (viz TipDump.lua)
local function dumpLines(s)
  local L = {}
  for line in (s .. '\n'):gmatch('([^\n]*)\n') do
    if line ~= '' then
      local l, r = line:match('^(.-)\t(.*)$')
      L[#L + 1] = { leftText = l or line, rightText = (r ~= '' and r) or nil }
    end
  end
  return L
end

-- db = ForeverDB, dumpFile = SavedVariables ClaudeMaster.lua (nebo nil), simsFile = wowsims_items.lua (nebo nil)
function M.init(db, dumpFile, simsFile)
  D = db
  if dumpFile then
    local env = {}
    local f = assert(loadfile(dumpFile), 'nejde nacist ' .. dumpFile)
    setfenv(f, env)
    f()
    local a = env.ClaudeMasterAccount
    DUMP = a and a.tipDump and a.tipDump.items
    if not DUMP then print('POZOR: ' .. dumpFile .. ' nema ClaudeMasterAccount.tipDump (spust ve hre /cm tipy a pak /reload)') end
    M.dumpInfo = a and a.tipDump
  end
  if simsFile then
    local ok, t = pcall(dofile, simsFile)
    if ok then SIMS = t else print('POZOR: wowsims data se nenacetla: ' .. tostring(t)) end
  end
end

-- odkud jsou staty itemu: 'hra' / 'sims' / nil
function M.source(id)
  if DUMP and type(DUMP[id]) == 'string' then return 'hra' end
  if SIMS and SIMS[id] then return 'sims' end
  return nil
end

-- tooltip data jako C_TooltipInfo.GetItemByID; lvl = level simulovane postavy (cerveny "Requires Level")
local cache = {}
function M.get(id, lvl)
  id = tonumber(id)
  if not id then return nil end
  local L = cache[id]
  if L == nil then
    local src = M.source(id)
    if src == 'hra' then L = dumpLines(DUMP[id])
    elseif src == 'sims' then L = simsLines(id, SIMS[id])
    else L = false end
    cache[id] = L
    M.counts[src or 'nic'] = M.counts[src or 'nic'] + 1
  end
  if not L then return nil end
  local out = {}
  for i, l in ipairs(L) do
    local rq = l.leftText:match('^Requires Level (%d+)')
    out[i] = { leftText = l.leftText, rightText = l.rightText,
      leftColor = (rq and lvl and tonumber(rq) > lvl) and { r = 1, g = 0.1, b = 0.1 } or nil }
  end
  return { id = id, lines = out }
end

-- jmeno z prvniho radku tooltipu (itemy, ktere ForeverDB nezna)
function M.name(id)
  local d = M.get(id, 60)
  return d and d.lines[1] and d.lines[1].leftText or nil
end

-- Equip:/Use: radky, kterym Gear.parse nerozumi (fl.unk) - pro report
function M.unknownLines(id, G)
  local d = M.get(id, 60)
  if not d then return {} end
  local r = {}
  for _, l in ipairs(d.lines) do
    local t = l.leftText
    if t:find('^Equip:') then
      local st = G.parse({ lines = { { leftText = 'x' }, { leftText = t } } })
      local n = 0 for _ in pairs(st or {}) do n = n + 1 end
      if n == 0 then r[#r + 1] = t end
    end
  end
  return r
end

return M
