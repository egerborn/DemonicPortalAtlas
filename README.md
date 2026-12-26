# Demonic Portal Atlas

A World of Warcraft 3.3.5a addon for Project Ebonhold. Version 0.1.0 is ready for in-game testing.

## Install

Download the repository ZIP from GitHub and extract the inner DemonicAtlas folder into Interface/AddOns. Check that Interface/AddOns/DemonicAtlas/DemonicAtlas.toc exists. Fully restart the game and enable Demonic Portal Atlas in the character selection screen.

## First test

1. Run `/da status`. Definitions are possible locations from ProjectEbonhold.PortalData. The count does not indicate how many portals are currently open.
2. Run `/da debug` and approach a portal until the game displays its own alert. Check `/da diag` and the zone map. Run `/da debug` again to stop logging.
3. Have another player with the addon check `/da status` and the same map. Use `/da request` to ask online peers for updates.
4. Reload the UI to check that the location persists.

The addon listens for Ebonhold discovery and use reports and projects portal coordinates using ProjectEbonhold.WorldMapBounds. Availability and cooldowns reflect the latest session reports. Discoveries persist across characters on the account. A pin does not guarantee a live portal.

## Sharing

Sync defaults to on. The addon joins the DemonicAtlasEH in-game channel. Other channel members can see your character name and shared portal IDs. Reports from other players are unverified. Use `/da sync` to toggle sharing. No external service is required.

## Commands

| Command | Action |
| --- | --- |
| `/da all` | Toggle the display of unconfirmed locations |
| `/da remove ID` | Hide one marker locally |
| `/da restore ID` | Undo a local hide |
| `/da add ID` | Record a known portal ID as a personal discovery and share if enabled |
| `/da notify` | Toggle discovery messages |
| `/da reindex` | Rebuild the list of definitions from the Ebonhold client |

Protocol reference for developers is the [EbonAPI portal decoder](https://github.com/Siphelis/EbonAPI/blob/main/EbonAPI/Server/Decoders/Portals.lua). Simulated Lua tests covered discovery, map projection, peer reports and marker visibility. Live client behavior remains to be verified.
