-- Offline test kruhu spawnu (Route.lua clusters) nad skutecnymi daty ForeverDB (spw = svetove souradnice).
--   lua5.1 tools/test_spawns.lua <ClaudeMaster> <ForeverDB addon dir> [jmeno moba ...]
local CM, FDBDIR = arg[1], arg[2]
assert(CM and FDBDIR, 'pouziti: lua5.1 tools/test_spawns.lua <ClaudeMaster> <ForeverDB> [moby]')
do
  local toc = assert(io.open(FDBDIR .. '/ForeverDB.toc')):read('*a')
  for f in toc:gmatch('[^\r\n]+') do
    if f:match('%.lua$') and not f:find('API') then
      local fn = loadfile(FDBDIR .. '/' .. f)
      if fn then pcall(fn) end
    end
  end
end
local D = assert(ForeverDB, 'ForeverDB nenacteno')
-- clusters() vytahnout ze zdrojaku Route.lua
local src = assert(io.open(CM .. '/Route.lua')):read('*a')
local body = assert(src:match('(  local function clusters%(list%).-\n  end\n  R%.spawnClusters)'), 'clusters nenalezeno')
body = body:gsub('R%.spawnClusters$', 'return clusters')
local clusters = assert(loadstring(body))()

local function spotsOf(key)
  local out = {}
  for _, e in ipairs(D.spw[key] or {}) do
    for i = 2, #e - 1, 2 do out[#out + 1] = { w = { c = e[1], x = e[i], y = e[i + 1] } } end
  end
  return out
end
local names = {}
for i = 3, #arg do names[arg[i]] = true end
if not next(names) then
  for _, n in ipairs({ 'Defias Bandit', 'Kobold Vermin', 'Murloc Raider', 'Gnoll Brute', 'Blackrock Champion',
    'Felpaw Ravager', 'Deadwood Den Watcher', 'Hakkari Oracle', 'Ironspine' }) do names[n] = true end
end
local fails = 0
for id, n in pairs(D.npc) do
  if type(n) == 'table' and names[n[1]] then
    local l = spotsOf('c' .. id)
    if #l > 0 then
      local cl = clusters(l)
      local tot, maxr, minr = 0, 0, 1e9
      for _, c in ipairs(cl) do
        tot = tot + #c.pts
        maxr, minr = math.max(maxr, c.r), math.min(minr, c.r)
        -- kazdy spawn uvnitr sveho kruhu
        for _, p in ipairs(c.pts) do
          if math.sqrt((p.x - c.x) ^ 2 + (p.y - c.y) ^ 2) > c.r then fails = fails + 1 end
        end
      end
      if tot ~= #l then fails = fails + 1 end
      print(('%-24s id %-6d spawnu %4d  kruhu %3d  polomer %d-%d yd'):format(n[1], id, #l, #cl, minr, maxr))
    end
  end
end
print(fails == 0 and 'OK' or ('CHYB: ' .. fails))
os.exit(fails == 0 and 0 or 1)
