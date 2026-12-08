# Forever Boss Meter

A World of Warcraft Forever addon that adds boss-fight views to Blizzard's
built-in combat meter. Supports the Forever client with Interface **16001**.

The skull button beside the existing session filter offers:

- Individual boss attempts, newest first, marked **Kill** or **Wipe**.
- **Successful Boss Fights**: combined stats for boss kills.
- **All Boss Fights**: combined stats for kills and wipes.
- **Normal Combat Stats**: return to Blizzard's live meter.

Boss views use Blizzard's row templates and follow the meter's Edit Mode bar
style, colors, icons, height, spacing, text size, and number format. Native data
getters and refresh functions are preserved. Other addons can query recorded
boss data through the versioned [public API](API.md).

Boss rows have a minimum height of 24 UI pixels and grow to fit larger text.
Icons fit inside the rows, and bar widths follow meter resizing.

## Install

1. Download or clone this repository.
2. Put its contents in `Interface/AddOns/ForeverBossStats` inside your Forever
   game directory. The folder must contain `ForeverBossStats.toc` directly;
   rename a downloaded `ForeverBossStats-main` folder to `ForeverBossStats`.
3. Enable **Forever Boss Meter** in the AddOns list and enable Blizzard's combat
   meter in the game settings. Reload the UI; restart the game if the new addon
   has not been discovered.

To clone directly into your game directory, run this there:

```sh
git clone https://github.com/ok-oldking/ForeverBossStats.git Interface/AddOns/ForeverBossStats
```

## Use

Click the skull button beside the meter's session filter. Select an individual
boss or a combined boss view. Click a player row for spell details and the
heading to return. Use the mouse wheel to scroll longer lists.

Choose **Normal Combat Stats**, choose an entry in the original session filter,
or use the X when shown on the boss panel to return to the normal meter.

The chat button beside the skull announces the selected fight and stat category
to your group. Left-click reports the top five to party, raid, or instance chat
automatically. Right-click selects a channel and the top five or ten entries.
Announcements run after combat, with paced lines and a short repeat cooldown.

`/bossstats` reports the tracked attempt count, kill count, and attached meter
windows. After updating the addon, run `/reload`.

## Recording and combat restrictions

- Bosses are classified from `ENCOUNTER_START` and `ENCOUNTER_END`. Dungeon or
  raid bosses must emit these events to be included.
- Only encounters observed while the addon is running can be classified. Old
  meter history cannot be backfilled reliably. Reloading during an encounter
  interrupts tracking.
- History follows the fights Blizzard still retains. Native Reset clears boss
  history too. Classifications survive reloads while native sessions survive.
- Boss stats are snapshots of completed encounters. They refresh after combat
  and remain frozen during combat. Blizzard's normal meter continues updating.
- Combined DPS/HPS is total amount divided by total included fight duration;
  trash and idle time between attempts are excluded.
- Spell details are retrieved outside combat and cached. Details first opened
  in combat may be unavailable until combat ends. Deaths retain individual
  death-recap entries.
- Restricted specialization icons fall back to native class icons.

## API for other addons

Use `## OptionalDeps: ForeverBossStats` in your addon's `.toc`, then access
`ForeverBossStatsAPI` with dot syntax:

```lua
local api = _G.ForeverBossStatsAPI
if api and api.API_VERSION == 1 and api.IsReady() then
    local totals = api.GetTotals("kills", Enum.DamageMeterType.DamageDone)
    if totals and totals.complete then
        -- totals.combatSources contains combined player stats.
    end
end
```

The API exposes fight summaries, individual stats, combined totals, spell
details, and update callbacks. Returned tables are independent copies and omit
restricted values. See [API.md](API.md) for fields, errors, and examples.

## Development and tests

The addon itself has no Python dependency. Its Lua 5.1 behavior tests run through
Python's `lupa` package:

```sh
python -m pip install -r requirements-test.txt
python tests/test_addon.py
```

To exercise the actual Blizzard row implementation in the mocked UI, provide
the client source file:

```sh
python tests/test_addon.py --blizzard-entry /path/to/DamageMeterEntry.lua
```

Tests cover encounter association, totals, combat restrictions, native-method
preservation, styling, API copies, missing data, callbacks, eviction, and Reset.
An in-game check is still needed for client-specific encounter events and skins.

Build a clean addon ZIP with `python scripts/package.py`. The archive is written
to `dist/` with the required `ForeverBossStats` root folder. To regenerate the
original project icon, install Pillow and run `python scripts/make_icon.py`.
