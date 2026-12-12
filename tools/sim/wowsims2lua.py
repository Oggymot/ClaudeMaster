#!/usr/bin/env python3
"""Stahne databazi itemu wowsims/classic (staty Classic itemu) a prevede ji na Lua tabulku pro tools/sim.lua.

Pouziti: python3 tools/sim/wowsims2lua.py <vystup.lua> [db.json]
Bez db.json se stahne z https://raw.githubusercontent.com/wowsims/classic/master/assets/database/db.json

Je to jen NAHRADNI zdroj statu (~65 % itemu ForeverDB, bez Forever vlastnich itemu jako T1 Demonheart).
Presny zdroj = tooltipy primo ze hry (/cm tipy -> SavedVariables ClaudeMaster.lua).
"""
import json, sys, urllib.request

URL = 'https://raw.githubusercontent.com/wowsims/classic/master/assets/database/db.json'
out = sys.argv[1]
if len(sys.argv) > 2:
    data = json.load(open(sys.argv[2]))
else:
    data = json.load(urllib.request.urlopen(URL, timeout=120))

def lstr(s):
    return '"' + s.replace('\\', '\\\\').replace('"', '\\"') + '"'

with open(out, 'w') as f:
    f.write('-- generovano tools/sim/wowsims2lua.py z wowsims/classic db.json (MIT) - neupravovat\n')
    f.write('-- [id] = { s = {[stat index]=hodnota}, mn, mx, sp = weapon min/max/speed, u = unique, set = jmeno setu }\n')
    f.write('return {\n')
    n = 0
    for it in data['items']:
        st = ','.join('[%d]=%s' % (k, (int(v) if float(v).is_integer() else v)) for k, v in enumerate(it.get('stats', [])) if v)
        parts = ['s={%s}' % st]
        if it.get('weaponDamageMin'):
            parts.append('mn=%s,mx=%s,sp=%s' % (it['weaponDamageMin'], it.get('weaponDamageMax', 0), it.get('weaponSpeed', 0)))
        if it.get('unique'):
            parts.append('u=1')
        if it.get('setName'):
            parts.append('set=' + lstr(it['setName']))
        f.write('[%d]={%s},\n' % (it['id'], ','.join(parts)))
        n += 1
    f.write('}\n')
print('%d itemu -> %s' % (n, out))
