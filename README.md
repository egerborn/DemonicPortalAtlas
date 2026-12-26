![Demonic Portal Atlas — a brass compass, an ancient map and a traveler facing a green portal](docs/banner.png)

<div align="center">

**Project Ebonhold · World of Warcraft 3.3.5a · v1.0.0**

**[Download DemonicAtlas-1.0.0.zip](https://github.com/egerborn/DemonicPortalAtlas/releases/download/v1.0.0/DemonicAtlas-1.0.0.zip)** · [Release notes](https://github.com/egerborn/DemonicPortalAtlas/releases/tag/v1.0.0) · [Report a problem](https://github.com/egerborn/DemonicPortalAtlas/issues/new)

</div>

Find open Demonic Portals before you start flying. Atlas reads the current continent’s portal list directly from Project Ebonhold, marks the sites on your zone maps and follows nearby portals on the minimap. It works solo, without a shared chat channel or companion app.

## In game

[![Icecrown with green open portals, a purple discovery and gray possible sites](docs/icecrown.png)](docs/icecrown.png)

*Icecrown with possible sites enabled. Turn on the server list filter to focus on open and engaged portals.*

## Start here

1. Extract the **DemonicAtlas** folder from the download into `Interface\AddOns`. Check that `Interface\AddOns\DemonicAtlas\DemonicAtlas.toc` exists.
2. Restart WoW for a new installation. Upgrading from 0.6.0? Replace the addon files and type `/reload`. Your saved sites and marker preferences carry over.
3. Click the **green portal on the minimap rim** or type **`/da`**. Check **Overview** for the latest list, then open a zone map and look for green portals.

> [!TIP]
> Right-click the minimap button to toggle nearby pins. Drag it to move it. Hover to check the nearest location, portal counts and the age of the last list.

## Read the map

| Default marker | What it means |
| --- | --- |
| 🟢 Open | The server last reported this portal open. It may close before you arrive. |
| 🟡 Engaged | An encounter appears to be underway. Hover for an estimated 75-second countdown. |
| 🔴 Cooldown | The server sent a cooldown. Hover for the remaining reported time. |
| 🟣 Personal | A location you discovered or saved manually. |
| 🔵 Archived | A location saved by an earlier version through player sharing. |
| ⚪ Possible | A potential spawn location in the client data. |

**The server list filter** shows open and engaged portals when a full list is available. While Atlas waits for a list, it uses your regular map preferences and highlights recent sightings for 60 seconds. Turning on possible sites disables the filter. Re-enable it with `/da live`.

Hover over a pin for its coordinates and ID. Left-click to print them in chat. Right-click and confirm to hide a pin locally. Use `/da restore 123` to bring it back, replacing 123 with its ID.

## Inside the atlas

| Overview | Markers | Alerts |
|:---:|:---:|:---:|
| [![Portal counts and refresh controls](docs/overview.png)](docs/overview.png) | [![Marker colors and opacity](docs/markers.png)](docs/markers.png) | [![Zone notifications and sound settings](docs/alerts.png)](docs/alerts.png) |

*Select a screenshot to enlarge it. These panels show the 0.6.0 preview. The controls are unchanged in 1.0.0.*

| Tab | Controls |
| --- | --- |
| **Overview** | Zone and continent counts, nearest portal, list age, refresh interval and map filters |
| **Markers** | Portal size, individual colors, opacity, minimap visibility and possible sites |
| **Alerts** | New openings in your zone, personal discoveries, an optional sound and a preview |

### When a portal opens

The first full list establishes a baseline. Later updates can trigger a fading alert with the zone and coordinates when a new portal opens nearby. Hidden sites stay quiet. Opening alerts start enabled and sound starts off. Use **Alerts → Preview alert** to try the effect without saving a location.

### How fresh is the map?

Atlas applies incoming changes as they arrive and requests another list after **60 seconds** by default. Choose an interval from 30 to 300 seconds. **Refresh now** checks manually, with a minimum 30-second gap between requests. A missed response leaves the last list visible and slows retries.

Counts reflect the last server information, including sites you have hidden. The zone count uses map bounds and available area information. Adjacent zones can overlap. An expired encounter timer does not guarantee a respawn.

## First stable release

Version 1.0.0 packages the tested 0.6.0 build with the same controls and saved data format. [Read the changelog](CHANGELOG.md) for upgrade notes and known limitations.

<details>
<summary><strong>Commands and troubleshooting</strong></summary>

| Command | Action |
| --- | --- |
| `/da` | Toggle the settings window |
| `/da refresh` · `/da auto` | Request a list or toggle automatic refresh |
| `/da interval 90` | Set the refresh interval in seconds |
| `/da live` · `/da mini` | Toggle server filtering or minimap pins |
| `/da all` · `/da scout` | Toggle possible sites on the world map or minimap |
| `/da alerts` · `/da notify` · `/da sound` | Toggle opening alerts, discoveries or the ping |
| `/da add ID` · `/da remove ID` · `/da restore ID` | Save, hide or restore a location |
| `/da button` | Reset minimap button position |
| `/da stats` · `/da status` | Show saved locations and use reports or server list details |
| `/da diag` · `/da debug` · `/da reindex` | Inspect messages, toggle debug output or rebuild the index |

If a pin looks wrong, run `/da refresh`, then `/da diag`. Include the zone, coordinates and list age in an [issue](https://github.com/egerborn/DemonicPortalAtlas/issues/new). Crop unrelated chat from screenshots.

For an optional local capture, use `/da log start`, `/da log mark` at completion and `/reload` to save. A new capture replaces the previous stopped log. Only portal messages, timing and map context are recorded. Clear it with `/da log clear`.

</details>

---

Built for Project Ebonhold using its portal definitions and map bounds. Developer references include the [portal decoder](https://github.com/Siphelis/EbonAPI/blob/main/EbonAPI/Server/Decoders/Portals.lua) and [list request](https://github.com/Siphelis/EbonAPI/blob/main/Documentation/reference/actions-world.md#requestportals) in EbonAPI.
