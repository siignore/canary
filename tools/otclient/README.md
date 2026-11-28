# OTClient modules

Client-side modules for features of this server that the official Tibia client cannot display.
They need [OTClient Redemption](https://github.com/mehah/otclient) (or another OTClient fork that supports extended opcodes).

## game_stats — character attributes in the Skills window

Adds the six attributes (strength, dexterity, constitution, intelligence, wisdom, charisma) and the
unspent points to the **Skills** window, right below Fishing and separated by a divider. Each attribute
has a **+** button to spend a point; hovering a row shows its effect.

Server side: `data/scripts/creaturescripts/player/stats_panel.lua` and `data/libs/functions/player_stats.lua`.
They talk over extended opcode `200`:

| Direction | Message |
|---|---|
| server → client | `points=<n>;<stat>=<n>;...;fx_<stat>=<effect text>;...` |
| client → server | `get` (refresh) or `add:<stat>:<amount>` (spend points, max 100 per request) |

The server pushes an update on login, on level-up, after `/addstat`, `!stats`, and after every spend.
Players on the official client are unaffected: the server only sends these messages to OTClient.

### Install

1. Copy the `game_stats` folder into your OTClient `mods/` folder (`<otclient>/mods/game_stats/`).
2. Start OTClient and log in. The attributes appear in the Skills window (Alt+S) below Fishing.

## game_jobs — jobs and crafting windows

Shows the 14 jobs (level, progress, perks) and a crafting window with every recipe, its materials,
success chance and station. Open the jobs window with **Ctrl+J** or the Jobs button in the main panel;
**Crafting** (or `!craft`) scans for stations within 1 square and opens the crafting window.

Server side: `data/libs/systems/jobs/` (engine and all tuning tables) and `data/scripts/systems/jobs.lua`.
They talk over extended opcode `201`:

| Direction | Message |
|---|---|
| client → server | `sync`, `craft:open`, `craft:<recipeId>:<amount>` (plain text) |
| server → client | JSON `{ action = "jobs" \| "crafting" \| "result", ... }`, split into `S`/`P`/`E` chunks when large |

### Install

Copy the `game_jobs` folder into your OTClient `mods/` folder and restart OTClient.

## Patches for stock OTClient modules

Some stock OTClient modules assume the classic vocations. Apply these from the OTClient folder
(`git apply <path-to-canary>/tools/otclient/patches/<file>`) after cloning or updating OTClient:

| Patch | Fixes |
|---|---|
| `game_proficiency-classless.patch` | Weapon Proficiency showed "Perks are inactive because you don't meet the requirements to use this weapon" for the classless Adventurer (client vocation 0). Perks were always active on the server; only the client's vocation check was wrong. |

## game_mapmarkers — full world map, place markers and search

- Loads a fully revealed minimap generated from the server map, so every area shows on the minimap and
  the Cyclopedia/fullscreen map from the start, and click-to-walk works anywhere within 250 squares.
- Marks temples, depots, banks, boats, shops and crafting stations (toggle each category in the window).
- **Find places** (Ctrl+Shift+M or its main panel button): search by name, then **Show on map**
  (fullscreen map centred there) or **Walk there**.
- The HUD minimap can be made taller by dragging the strip at its bottom edge, and zooms further out.

### Generate the map data

Run after every map change, from the server repository root (takes about a minute):

```
python tools/minimap/generate_minimap.py --out-dir <otclient>/data
```

It writes `minimap.otmm` (OTMM v1, ~4 MB) and `map_markers.json` from `data-otservbr-global/world/otservbr.otbm`,
`data/items/appearances.dat` (automap colours, ground speed, blocking flags), the NPC spawn file and the NPC
scripts (`profession = "banker" | "trader" | "sailor"`). Ship both files in the client's `data/` folder.

### Install

Copy the `game_mapmarkers` folder into OTClient's `mods/` folder and restart OTClient.
