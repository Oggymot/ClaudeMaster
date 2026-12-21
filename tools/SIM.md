# Simulator doporuceni gearu (bez WoW)

`tools/sim.lua` spusti **skutecny kod addonu** (Gear.lua, Route.lua, Explore.lua) v lua5.1 nad skutecnymi daty
ForeverDB a Dungeon Journalu a vypise, co by addon doporucil kazde tride / specu / levelu / slotu (Seznam prani,
Dropy, Craft). Postava "jde podle addonu": na kazdem levelu si nasadi nejlepsi dostupny kus z predchozich doporuceni,
takze procenta odpovidaji hre. Kazdy doporuceny item projde nezavislou kontrolou dostupnosti na WoW Forever
(`tools/sim/oracle.lua`: zavrene raidy MC/BWL/ZG/AQ/Naxx, Classic T1-T3 sety, world bossove, eventy).

Cely beh (6 trid, 17 specu, 8 levelu) trva ~1 minutu.

## Priprava (jednou)

```sh
sudo apt-get install -y lua5.1
git clone --depth 1 https://github.com/foreverfraddons/forever-db ../forever-db     # ForeverDB (aktualizuje se nekolikrat denne)
python3 tools/sim/wowsims2lua.py /mnt/project-files/fixtures/sim/wowsims_items.lua  # nahradni staty itemu (Classic)
```

Dungeon Journal: kopie nainstalovaneho addonu `ForeverDungeonJournal` (Core/, Data/, Localization/Content_NewDungeons.lua,
Systems/Raids.lua) - v projektu lezi v `/mnt/project-files/fixtures/ForeverDungeonJournal` (vychozi cesta).

## Staty itemu: tooltipy ze hry

Addon hodnoti itemy podle textu tooltipu. Mimo hru jsou dva zdroje:

1. **ze hry (presne)**: ve hre `/cm tipy` (par minut), pak `/reload`. Tooltipy vsech zbrani a zbroje z ForeverDB
   + lootu z Dungeon Journalu (Forever T1) se ulozi do `WTF/Account/<ucet>/SavedVariables/ClaudeMaster.lua`
   (`ClaudeMasterAccount.tipDump`). Ten soubor dej simulatoru pres `--tips` (nebo do
   `/mnt/project-files/fixtures/sim/ClaudeMaster.lua`, pouzije se sam). `/cm tipy` priste doplni jen chybejici,
   `/cm tipy reset` cte vse znovu.
2. **wowsims (nahrada)**: staty Classic itemu z wowsims/classic, prevedene na radky tooltipu jako anglicky Classic
   klient. Pokryje ~65 % itemu; chybi Forever vlastni itemy (T1 Demonheart, ...) a itemy s nahodnou priponou.

Report u kazdeho itemu pise, odkud ma staty: `[hra]`, `[sims]`, `[BEZ STATU]`.

## Spousteni

```sh
lua5.1 tools/sim.lua --fdb ../forever-db/ForeverDB                       # vse, vypis doporuceni
lua5.1 tools/sim.lua --fdb ../forever-db/ForeverDB --quiet               # jen FAIL / VAROVANI + souhrn
lua5.1 tools/sim.lua --fdb ../forever-db/ForeverDB --views --full ../forever-db/ForeverDB_Full   # smoke test Pruzkumniku (detaily bez chyb)
lua5.1 tools/sim.lua --fdb ../forever-db/ForeverDB --class WARLOCK --spec destro --levels 40,60 --gear
lua5.1 tools/sim.lua --fdb ../forever-db/ForeverDB --class MAGE --levels 60 --slot Hlava --top 15
lua5.1 tools/sim.lua --fdb ../forever-db/ForeverDB --item 22267            # rozbor itemu: tooltip, staty, skore u vsech specu
lua5.1 tools/sim.lua --fdb ../forever-db/ForeverDB --faction Horde --quiet
lua5.1 tools/sim.lua --fdb ../forever-db/ForeverDB --raid --full ../forever-db/ForeverDB_Full   # Pruzkumnik > Raid nad postavami z --tips
lua5.1 tools/sim.lua --fdb ../forever-db/ForeverDB --levely --full ../forever-db/ForeverDB_Full --class DRUID --levels 30 --verbose 1   # Dalsi levely (LevelUp.lua)
RANK=1 ITEM=13512 lua5.1 tools/sim.lua --fdb ../forever-db/ForeverDB --raid --full ../forever-db/ForeverDB_Full  # + poradi spotrebnich veci, detail itemu
```

Vystup:

- `FAIL ...` = addon doporucil item, ktery na Foreveru nejde ziskat (exit kod 1).
- `VAROVANI ... nerozumi radku` = Equip: radek, ktery Gear.parse nezapocita (chybi vaha).
- `VAROVANI ... bez zdroje ("?")` = item v Seznamu prani bez pouzitelneho zdroje.
- `VAROVANI ... nema staty` = hodnoceni jen odhad (chybi tooltip ze hry).

Po kazde zmene v Gear.lua / Explore.lua / Route.lua spust i `lua5.1 tools/test_gear.lua .` a
`SLOTS=1 lua5.1 tools/test_sources.lua . ../forever-db/ForeverDB /mnt/project-files/fixtures/ForeverDungeonJournal`.
Novy spatny item / mob pridej do orakula (`tools/sim/oracle.lua` i `tools/test_sources.lua`).
