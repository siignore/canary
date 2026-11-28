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
