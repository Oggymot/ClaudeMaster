-- ClaudeMaster: /cm tipy - ulozi tooltipy vsech itemu vybaveni z ForeverDB (+ loot z Dungeon Journalu) do
-- ClaudeMasterAccount.tipDump. Slouzi jen lokalnimu simulatoru (tools/sim.lua), aby hodnotil podle PRESNYCH statu
-- ze serveru WoW Forever (vlastni itemy jako T1 Demonheart, zmenene staty). Trva par minut, pak /reload.
-- Soubor: WTF\Account\<ucet>\SavedVariables\ClaudeMaster.lua
local ADDON, ns = ...
if not ns.enabled then return end
local pc, safe, safeNum, safeBool = ns.pc, ns.safe, ns.safeNum, ns.safeBool

local TD = {}
ns.TipDump = TD
local job

local function str(v) v = safe(v) if type(v) == 'string' then return (v:gsub('[\r\n\t]+', ' ')) end end
local function tipText(data)
  if type(data) ~= 'table' or type(data.lines) ~= 'table' or #data.lines < 2 then return nil end
  local out = {}
  for _, l in ipairs(data.lines) do
    local a, b = str(l.leftText), str(l.rightText)
    if a and a:find('Retrieving item information', 1, true) then return nil end
    if a and a ~= '' then out[#out + 1] = (b and b ~= '') and (a .. '\t' .. b) or a end
  end
  return #out >= 2 and table.concat(out, '\n') or nil
end

function TD.run(arg)
  local R = ns.Route
  if not (R and R.load) then ns.say('tipy: modul trasy neni') return end
  local ok, why = R.load()
  if not ok then ns.say('tipy: ForeverDB se nenacetla (' .. tostring(why) .. ')') return end
  if job then job.cancel = true end
  ClaudeMasterAccount = ClaudeMasterAccount or {}
  local acc = ClaudeMasterAccount
  if arg == 'reset' or type(acc.tipDump) ~= 'table' then acc.tipDump = { items = {}, miss = {} } end
  local T = acc.tipDump
  T.items, T.miss = T.items or {}, {}
  T.at = time and time() or nil
  T.build = safe(pc(function() return (select(4, GetBuildInfo())) end))
  T.fdb = ForeverDB and ForeverDB.meta and ForeverDB.meta.build
  -- kandidati: zelene+ zbrane a zbroj z ForeverDB + loot z DJ (Forever T1 kusy)
  local D = R.DB()
  local list, seen = {}, {}
  for id, it in pairs(D.item) do
    if (it[2] or 0) >= 2 and (it[5] == 2 or it[5] == 4) and not T.items[id] then list[#list + 1] = id seen[id] = true end
  end
  for id in pairs(R.fdjLoot and R.fdjLoot() or {}) do
    if not seen[id] and not T.items[id] then list[#list + 1] = id end
  end
  table.sort(list)
  local me = { cancel = false }
  job = me
  local total, i, got = #list, 0, 0
  ns.say(('tipy: ctu %d itemu (uz ulozeno %d), trva par minut...'):format(total, (function() local n = 0 for _ in pairs(T.items) do n = n + 1 end return n end)()))
  local BATCH, WAIT = 100, 4
  local function batch()
    if me.cancel then return end
    if i >= total then
      ns.say(('tipy: hotovo, %d novych tooltipu, %d bez dat. Dej /reload (zapise SavedVariables ClaudeMaster.lua).'):format(got, (function() local n = 0 for _ in pairs(T.miss) do n = n + 1 end return n end)()))
      job = nil
      return
    end
    local cur = {}
    for k = i + 1, math.min(total, i + BATCH) do
      cur[#cur + 1] = list[k]
      if C_Item and C_Item.RequestLoadItemDataByID then pc(C_Item.RequestLoadItemDataByID, list[k]) end
    end
    i = i + #cur
    local t0 = GetTime()
    local function poll()
      if me.cancel then return end
      local rest = {}
      for _, id in ipairs(cur) do
        local cached = not (C_Item and C_Item.IsItemDataCachedByID) or safeBool(pc(C_Item.IsItemDataCachedByID, id)) ~= false
        local txt = cached and tipText(pc(C_TooltipInfo.GetItemByID, id))
        if txt then T.items[id] = txt got = got + 1 else rest[#rest + 1] = id end
      end
      cur = rest
      if #cur > 0 and GetTime() - t0 < WAIT then C_Timer.After(0.3, poll) return end
      for _, id in ipairs(cur) do
        -- server nic neposlal: vezmi aspon lokalni tooltip, kdyz je kompletni
        local txt = tipText(pc(C_TooltipInfo.GetItemByID, id))
        if txt then T.items[id] = txt got = got + 1 else T.miss[id] = true end
      end
      if math.floor(i / 1000) ~= math.floor((i - BATCH) / 1000) then ns.say(('tipy: %d / %d'):format(i, total)) end
      C_Timer.After(0.1, batch)
    end
    C_Timer.After(0.3, poll)
  end
  batch()
end
