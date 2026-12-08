# Forever Boss Meter API, version 1

Available as `_G.ForeverBossStatsAPI` after the addon loads. Functions use **dot
syntax**, for example `ForeverBossStatsAPI.GetFights("kills")`.

Add this to the consuming addon's `.toc` to load after Forever Boss Stats:

```toc
## OptionalDeps: ForeverBossStats
```

Use `## Dependencies: ForeverBossStats` instead if your addon requires it.
Check that the global exists, `API_VERSION == 1`, and `IsReady()` before reading.
`ADDON_VERSION` identifies the installed addon release; `API_VERSION` identifies
this interface contract.

## Functions

| Function | Returns |
| --- | --- |
| `IsReady()` | Boolean: saved classifications have been initialized. This does not guarantee every stat snapshot is ready. |
| `GetRevision()` | Current data revision, starting at 0. |
| `GetFights(filter)` | Boss summaries, newest session first. |
| `GetFight(sessionID, meterType)` | One boss session's stats and its summary. |
| `GetTotals(filter, meterType)` | Combined stats for matching boss sessions. |
| `GetFightSpells(sessionID, meterType, sourceGUID, sourceCreatureID)` | Spell stats for one source in one boss session. |
| `GetTotalSpells(filter, meterType, sourceGUID, sourceCreatureID)` | Combined spell stats for one source across matching bosses. |
| `RegisterCallback(owner, callback)` | `true` on success. One callback per owner; registering again replaces it. |
| `UnregisterCallback(owner)` | Whether a callback was removed. |

`filter` is `"all"` (kills and wipes, also the default) or `"kills"` (successful
attempts). `meterType` is an `Enum.DamageMeterType` value, defaulting to
`Enum.DamageMeterType.DamageDone`. `sessionID` is Blizzard's session ID, not an
encounter ID. Only retained, classified boss sessions can be queried.

For spells, provide a public `sourceGUID` from a combat source. For a source
identified by creature ID, pass `nil` as `sourceGUID` and provide its positive
`sourceCreatureID`.

## Data

Every fight summary contains:

```lua
{
    sessionID = 42,
    encounterID = 1234,
    name = "Boss name",
    sessionName = "Blizzard segment name",
    success = true,
    outcome = "kill", -- or "wipe"
    durationSeconds = 120,
}
```

`GetFight` returns `combatSources`, `totalAmount`, `maxAmount`, `durationSeconds`,
`sessionID`, and `fight` (the summary). A combat source can contain `sourceGUID`,
`sourceCreatureID`, `name`, `classFilename`, `totalAmount`, `amountPerSecond`, and
other public Blizzard fields. Source rows are in the native snapshot's order.

`GetTotals` returns `combatSources`, `totalAmount`, `maxAmount`, `durationSeconds`,
`filter`, `fightCount`, `includedFightCount`, `sessionIDs`, `missingSessionIDs`,
and `complete`. Source rows are ranked by total amount. DPS/HPS uses total amount
divided by total included fight duration. Deaths retain individual recap rows.

Spell results contain `combatSpells`, `totalAmount`, and `maxAmount`.
`GetFightSpells` also includes `sessionID` and `fight`; `GetTotalSpells` includes
the same filter, session-list, count, and completeness fields as `GetTotals`.
Spell rows include public Blizzard fields such as `spellID`, `totalAmount`,
`amountPerSecond`, `overkillAmount`, and `combatSpellDetails` where available.

All stat results include `meterType`, `revision`, `fromCache = true`, and
`inCombat`. A successful single-fight result has `complete = true`.

`sessionIDs` lists sessions included in the totals. `missingSessionIDs` lists
matching sessions without the requested cached stats. `fightCount` counts all
matching sessions; `includedFightCount` counts those included. `complete` means
every matching session has a snapshot, not that every optional field is present.
With no matching bosses, totals are zero, lists are empty, and `complete` is true.

## Combat and ownership

- Main stats are snapshots of completed bosses. Queries do not force a capture
  or change the meter. In combat they return the last available snapshots.
- Spell queries can populate the spell cache outside combat. In combat they
  use only existing cached spell data.
- When `complete` is false, totals include only available sessions. Check
  `missingSessionIDs` before using them for rankings or comparisons.
- Every returned table, including nested spell details and summaries, is a
  separate copy. Modifying it does not change the meter or future API results.
- Secret values, functions, and metatables are omitted. In particular,
  `specIconID` may be absent even when other source data is available.
- Only encounters observed while the addon was running are classified. Native
  history eviction and Reset remove the corresponding public boss data.

## Errors

Invalid or unavailable data queries return `nil, errorCode`. Query errors are:
`not_ready`, `invalid_filter`, `invalid_meter_type`, `invalid_session_id`,
`invalid_source`, `not_found`, and `data_not_ready`.

`not_found` means there is no retained, classified boss with that session ID.
`data_not_ready` means its requested stats are not cached yet; retry after an
update or after combat. Aggregate queries instead use `complete` and
`missingSessionIDs` to describe unavailable snapshots.

Callback registration errors are `invalid_owner` and `invalid_callback`.
The owner must be a string or table; the callback must be a function.

## Update subscriptions

Callbacks run as `callback(owner, revision)` on the next frame after changes.
Changes in the same frame are coalesced. Registering when ready also schedules
an initial notification. Metadata may arrive before its stats; subsequent
notifications announce captured stats. History eviction and Reset also notify.
Unregister when your addon no longer needs updates.

Callbacks can query the API. One listener's error does not stop other listeners;
errors are forwarded to WoW's error handler. A callback reports a data change,
not necessarily a new boss kill, so compare session IDs if that distinction matters.

```lua
local api = _G.ForeverBossStatsAPI
if not api or api.API_VERSION ~= 1 then return end

local owner = {}
local function Update(_, revision)
    local totals, err = api.GetTotals("kills", Enum.DamageMeterType.DamageDone)
    if not totals or not totals.complete then return end

    -- Replace with your addon's own display or processing.
    for _, source in ipairs(totals.combatSources) do
        print(source.name, source.totalAmount, source.amountPerSecond)
    end
end

api.RegisterCallback(owner, Update)
-- Later: api.UnregisterCallback(owner)
```

To inspect one fight and a participant's spells:

```lua
local fights = api.GetFights("all")
if fights and fights[1] then
    local stats, err = api.GetFight(fights[1].sessionID, Enum.DamageMeterType.DamageDone)
    if stats and stats.combatSources[1] then
        local source = stats.combatSources[1]
        local spells, spellError = api.GetFightSpells(
            stats.sessionID, stats.meterType, source.sourceGUID, source.sourceCreatureID
        )
        -- Use spells.combatSpells when spells is non-nil.
    end
end
```
