# Forever Boss Stats

Boss-only filters and party/raid reports for Blizzard's combat meter in World
of Warcraft Forever.

Add a skull button beside the built-in combat meter's session selector to view:

- Individual boss attempts, marked Kill or Wipe.
- Successful Boss Fights: combined stats for kills.
- All Boss Fights: combined stats for kills and wipes.

The boss rows use Blizzard's bar styles, class colors, icons, text size, spacing,
and number settings. The normal live meter remains available from its original
selector or the Normal Combat Stats option.

## Share results

Click the chat button to announce the current view's top five to your party or
raid. Right-click to select Party, Raid, or Instance Group and the top five or
ten entries. Reports are available after combat and respect chat pacing.

## Compatibility

Built for WoW Forever, Interface 16001. Dungeon and raid bosses are recorded
when the client sends encounter-start/end events. Only fights observed while
the addon is enabled can be classified; old fights are not backfilled.

Boss totals use completed encounters retained by Blizzard's meter. They refresh
after combat and remain cached during combat. Combined DPS/HPS excludes trash
and idle time between boss attempts. Resetting Blizzard's meter clears boss
history too.

## Install and use

Install through CurseForge or extract the ForeverBossStats folder into your
game's Interface/AddOns directory. Enable Blizzard's combat meter, then use the
skull button. Run `/reload` after updating. `/bossstats` prints recording status.

## Developers and support

Other addons can query boss classifications, individual stats, combined totals,
spell data, and change callbacks through ForeverBossStatsAPI version 1.

Source, API documentation, and issue reports:
https://github.com/ok-oldking/ForeverBossStats
