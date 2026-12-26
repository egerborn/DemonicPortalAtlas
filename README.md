![Demonic Portal Atlas — a brass compass, an ancient map and a traveler facing a green portal](docs/banner.png)

<div align="center">

**Project Ebonhold · World of Warcraft 3.3.5a · v0.5.1 development build**

**[Download v0.5.1 source ZIP](https://github.com/egerborn/DemonicPortalAtlas/archive/refs/heads/main.zip)** · [Previous release (0.1.0)](https://github.com/egerborn/DemonicPortalAtlas/releases/tag/v0.1.0) · [Report a problem](https://github.com/egerborn/DemonicPortalAtlas/issues/new)

</div>

Demonic Portal Atlas remembers where you found a portal so you can return on another character or show a friend. When Ebonhold reports a discovery or use, Atlas saves the location and adds a pin to your zone map. You can also pick up locations from other players while you play.

> [!IMPORTANT]
> Up to four portals can be open at once in a zone. Player-to-player sharing is still being tested. **A pin marks a location.** The portal may have closed since the last report.

## Install and find your first portal

1. Open the source ZIP above and extract only the inner `DemonicAtlas` folder (including `Portal.tga`) into your Ebonhold installation's `Interface\AddOns` folder. You should see `Interface\AddOns\DemonicAtlas\DemonicAtlas.toc`.
2. Restart WoW and enable **Demonic Portal Atlas** on the character selection screen.
3. Type `/da status` to check that Atlas loaded the portal locations. The definition count tells you how many possible sites the client knows about.
4. Open a zone map. Check `/da diag` after changing continents to see the list age, reported open count, matched coordinates and fragment totals.

## Refreshing the server list

Atlas requests a new list for the current continent after 60 seconds without a full update. If no list arrives on login, the first check runs after 15 seconds. Use **Refresh server list** in settings or `/da refresh` for a manual check. Requests are spaced at least 30 seconds apart. Atlas keeps the last list and slows down retries if the realm doesn't answer. Check list age with `/da diag`.

Use `/da auto` to toggle automatic requests. Player sync remains separate. These requests use [Ebonhold's portal request](https://github.com/Siphelis/EbonAPI/blob/main/Documentation/reference/actions-world.md#requestportals). Live realm response testing is in progress.

## Server lists

Atlas now joins split Ebonhold messages, even when a portal ID spans two fragments. The **Server list filter** starts enabled. When a complete open list arrives for a continent, its maps show open portals and estimated encounters. Without a list, regular discovery settings apply. Lists last for the current UI session and can become stale. A change of continent has triggered fresh lists in testing. A full list also arrived after a UI reload in testing.

- Use **`/da live`** to toggle the filter. Turning on possible sites with `/da all` or `/da scout` also disables the filter.
- **Green** follows the latest list and subsequent state reports. Without a list, a sighting stays green for 60 seconds. A missing ID alone cannot establish a cooldown.
- **Yellow** indicates an estimated 75-second encounter after a use or a 600-second reservation report. Hover for remaining time. Atlas waits for an explicit availability update before marking that location open again.
- **Player sync** still exchanges saved sites only. Neither server lists nor cooldowns are sent to other players. Server listings do not count as your personal discoveries.

## Discovery alerts and statistics

- **Discovery alerts** fade out after a few seconds. Local discoveries include zone coordinates when the current zone map is available. Remote updates identify the sender and group multiple sites in a single message. Use **Preview alert** to test without recording or sharing anything.
- **Portal statistics** show unique saved locations, personal discoveries, community-only sites and use reports since v0.4.0. A community site moves to personal when you discover it. The server reports portal use without identifying the player, so this figure cannot confirm personal completions.


## Around the minimap

Look for the **green portal button** near the upper left rim. Left-click for settings, right-click to toggle nearby pins, or drag the button around the rim. Atlas remembers its position. Hover over the button for reported open locations in the map area and the nearest visible known site's coordinates and approximate distance in yards. That site may be on cooldown.

Disable the server list filter to see saved discoveries and community reports alongside open portals. Visible pins track movement and rotation each frame while the nearby site list refreshes separately. Enable **Minimap possible sites** separately to scout unconfirmed locations. Portal markers stay inside the minimap on a separate layer. Only the settings button sits on the rim. Distances are straight-line estimates within the current zone map. Pins can pause while browsing another zone or when coordinates are unavailable.

## Customize your map

Type **`/da`** to open the movable settings panel. Adjust the portal size and set separate opacity levels for reported and possible sites. Use **Edit** beside a category to choose its color. The + and − buttons override group opacity for that category on both maps. The switches on the right filter minimap markers by their current status. **Reset categories** restores default colors, opacity and filters. **Reset appearance** restores the 18 px size and 100% reported / 45% possible opacity without clearing your discoveries.



## Read the map

Hover over a pin for its portal ID, coordinates and status. **Left-click** to print the coordinates in chat. **Right-click** and confirm to hide the pin on your account. Restore it with `/da restore 123`, replacing 123 with its ID.

| Portal color | Meaning |
| --- | --- |
| 🟢 Green | Last reported open |
| 🔴 Red | Reported cooldown. Hover for remaining time |
| 🟡 Yellow | Estimated encounter in progress |
| 🟣 Purple | You discovered this location |
| 🔵 Blue | Another player shared this location |
| ⚪ Gray | Possible site from the client data |

Your atlas survives logout and is shared across characters on the same account. Availability reports last for the current session. Using a portal keeps its location in your atlas even when the filter hides it.

## Share discoveries

Sync starts automatically. Atlas joins the **DemonicAtlasEH** channel, asks online players for missing locations and shares discoveries by portal ID. Channel members can see your character name. Players can pass along reports they received from others, so treat unfamiliar sites as leads.

Use `/da sync` to turn sharing off or back on. Hiding a pin only affects your account. Other players keep their pins.

<details>
<summary><strong>All slash commands</strong></summary>

| Command | Action |
| --- | --- |
| `/da` | Open or close settings |
| `/da mini` | Toggle nearby minimap markers |
| `/da scout` | Toggle possible sites on the minimap only |
| `/da button` | Return the settings button to its starting position |
| `/da refresh` | Request the current continent’s server list |
| `/da auto` | Toggle automatic server refresh |
| `/da live` | Toggle the server list filter on both maps |
| `/da stats` | Print location totals, use reports and recent sightings |
| `/da status` | Check site counts, channel connection and recent peers |
| `/da all` | Toggle possible sites |
| `/da add ID` | Record a valid ID as a personal discovery and share it if sync is on |
| `/da remove ID` · `/da restore ID` | Hide or restore a pin |
| `/da sync` · `/da request` | Toggle sharing or request a fresh exchange |
| `/da notify` | Toggle discovery messages |
| `/da diag` · `/da debug` | Show diagnostics or toggle portal event logging |
| `/da reindex` | Reload portal definitions from the client |

</details>

## Optional cooldown log

1. Before approaching a portal, run `/da log start`. This replaces any previous stopped capture.
2. Run `/da log mark` when you finish. Leave the capture running for follow-up messages. Use `/da log` to check the message count.
3. Run `/reload` to stop and save. Look for `DemonicAtlasDB.capture` in the account's SavedVariables file for DemonicAtlas.

Only Ebonhold portal messages 1294–1297 and local markers are recorded, with receipt time, elapsed milliseconds, zone and map context. The capture stays local. It stops on logout, after 30 minutes, at 2,000 entries or with `/da log stop`. Use `/da log clear` to remove it. Reload to flush changes to disk.

## Help test the preview

**Missing a pin?** Turn on `/da debug` before approaching a portal. When the game alerts you, run `/da diag`, then repeat `/da debug` to stop logging. [Open an issue](https://github.com/egerborn/DemonicPortalAtlas/issues/new) with the zone, coordinates and diagnostic output. Crop out unrelated chat.

**Testing with a friend?** Check `/da status` on both clients. Turn off the server list filter to see community pins. Have one player discover a location the other has never saved. Compare `/da stats` before and after on the receiving client. The community count should increase and a pin should appear on the same zone map. Sync shares locations only, so the receiving client may show a blue pin while the discovering player sees green. If the pin is missing, try `/da request` and include both status readouts in your report.

---

Atlas uses Project Ebonhold's built-in portal definitions and map bounds. The [EbonAPI portal decoder](https://github.com/Siphelis/EbonAPI/blob/main/EbonAPI/Server/Decoders/Portals.lua) served as a protocol reference.
