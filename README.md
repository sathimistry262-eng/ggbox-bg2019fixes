# Blockman Forge API (clean build)

Games included (everything else was removed):

| # | Game          | Game ID  | Port  | Map     |
|---|---------------|----------|-------|---------|
| 0 | Jail Break    | g1014    | 19130 | m1014   |
| 1 | Bed Wars (4)  | g1008_4  | 19131 | m1008_4 |
| 2 | Bed Wars      | g1008    | 19132 | m1008_3 |
| 3 | Survival Game | g1001    | 19133 | m1001   |

## Layout
- `source/` - the API (`node src/app.js`, port 7999) + `server/` (GameServer, game scripts, maps, `inner.py` on 7980, `localdb.py` on 8079)
- `setup.sh` - one-time install on Termux (packages, npm, MariaDB tables, host IP)
- `run.sh` - MariaDB + Redis + API · `rungame.sh` - backends + game servers · `runall.sh` - both · `stop.sh` - stop everything
- `source/games.sh` - start/stop single game servers (`bash games.sh list`)
- `reset-data.sh` - wipes every account and all player data (asks for confirmation)
- `source/accounts.js` - `node accounts.js` lists accounts, `node accounts.js <userId> <newPass>` resets a password

## Adding / removing a game
1. `source/src/config/gameservers.json` - port + map archive
2. `source/server/runserverN.sh` - GameServer launcher (and the matching script in `server/Script`, map in `server/map`)
3. `static/files/games/map/<map>.zip` - map archive for clients
4. `source/src/services/gamelist/data/*.json` + `source/src/config/details/<LANG>/<gameId>.json` - lists and game page

## Security notes
- Change `tokenSecretKey` / `gameSecretKey` in `source/src/config/auth.json` and the DB / Redis password (`123456`) in `database.json` before exposing the server to a network.
- `source/src/config/discord.json` still holds the Discord OAuth client secret. Rotate it if it was ever shared.
# bg2019fixes
