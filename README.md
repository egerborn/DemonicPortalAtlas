![Demonic Portal Atlas — a brass compass, an ancient map and a traveler facing a green portal](docs/banner.png)

<div align="center">

**Project Ebonhold · World of Warcraft 3.3.5a · v0.3.2 development build**

**[Download v0.3.2 source ZIP](https://github.com/egerborn/DemonicPortalAtlas/archive/refs/heads/main.zip)** · [Previous release (0.1.0)](https://github.com/egerborn/DemonicPortalAtlas/releases/tag/v0.1.0) · [Report a problem](https://github.com/egerborn/DemonicPortalAtlas/issues/new)

</div>

Demonic Portal Atlas remembers where you found a portal so you can return on another character or show a friend. When Ebonhold reports a discovery or use, Atlas saves the location and adds a pin to your zone map. You can also pick up locations from other players while you play.

> [!IMPORTANT]
> This first build has passed simulated Lua tests. We're still checking detection and sharing on the live realm. **A pin marks a location.** The portal may have closed since the last report.

## Install and find your first portal

1. Open the source ZIP above and extract only the inner `DemonicAtlas` folder (including `Portal.tga`) into your Ebonhold installation's `Interface\AddOns` folder. You should see `Interface\AddOns\DemonicAtlas\DemonicAtlas.toc`.
2. Restart WoW and enable **Demonic Portal Atlas** on the character selection screen.
3. Type `/da status` to check that Atlas loaded the portal locations. The definition count tells you how many possible sites the client knows about.
4. Open a zone map. By default you'll see your discoveries and community reports. **Type `/da all` to scout possible sites** before your first discovery. Repeat to return to the default view.

## Around the minimap

Look for the **green portal button** near the upper left rim. Left-click for settings, right-click to toggle nearby pins, or drag the button around the rim. Atlas remembers its position. Hover over the button for zone progress and the nearest visible known site's coordinates and approximate distance in yards. That site may be on cooldown.

Nearby discoveries and community reports appear automatically. Visible pins track movement and rotation each frame while the nearby site list refreshes separately. Enable **Minimap possible sites** separately to scout unconfirmed locations. Portal markers stay inside the minimap on a separate layer. Only the settings button sits on the rim. Distances are straight-line estimates within the current zone map. Pins can pause while browsing another zone or when coordinates are unavailable.

## Customize your map

Type **`/da`** to open the movable settings panel. Adjust the portal size and set separate opacity levels for reported and possible sites. The six samples update as you change the settings. **Reset appearance** restores the 18 px size and 100% reported / 45% possible opacity without clearing your discoveries.

![Portal symbols in the order shown below, enlarged on a parchment background](docs/portal-colors.png)

## Read the map

Hover over a pin for its portal ID, coordinates and status. **Left-click** to print the coordinates in chat. **Right-click** and confirm to hide the pin on your account. Restore it with `/da restore 123`, replacing 123 with its ID.

| Portal color | Meaning |
| --- | --- |
| 🟢 Green | Last reported available |
| 🔴 Red | Reported cooldown. Hover for remaining time |
| 🟠 Orange | Previously used this session |
| 🟣 Purple | You discovered this location |
| 🔵 Blue | Another player shared this location |
| ⚪ Gray | Possible site from the client data |

Your atlas survives logout and is shared across characters on the same account. Availability reports last for the current session. Using a portal leaves its pin in place.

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
| `/da status` | Check site counts, channel connection and recent peers |
| `/da all` | Toggle possible sites |
| `/da add ID` | Record a valid ID as a personal discovery and share it if sync is on |
| `/da remove ID` · `/da restore ID` | Hide or restore a pin |
| `/da sync` · `/da request` | Toggle sharing or request a fresh exchange |
| `/da notify` | Toggle discovery messages |
| `/da diag` · `/da debug` | Show diagnostics or toggle portal event logging |
| `/da reindex` | Reload portal definitions from the client |

</details>

## Help test the preview

**Missing a pin?** Turn on `/da debug` before approaching a portal. When the game alerts you, run `/da diag`, then repeat `/da debug` to stop logging. [Open an issue](https://github.com/egerborn/DemonicPortalAtlas/issues/new) with the zone, coordinates and diagnostic output. Crop out unrelated chat.

**Testing with a friend?** Check `/da status` on both clients. Have one player discover a portal and the other open the same zone map. If the pin is missing, try `/da request` and include both status readouts in your report.

---

Atlas uses Project Ebonhold's built-in portal definitions and map bounds. The [EbonAPI portal decoder](https://github.com/Siphelis/EbonAPI/blob/main/EbonAPI/Server/Decoders/Portals.lua) served as a protocol reference.
