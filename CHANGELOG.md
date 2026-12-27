# Changelog

## [1.0.1](https://github.com/egerborn/DemonicPortalAtlas/releases/tag/v1.0.1) · Zone counts and update notices

- Corrected zone counts and alerts where adjacent maps overlap. Verified in Icecrown and Dragonblight. Border pins remain visible, and Atlas falls back to map bounds if it cannot confirm the zone ID.
- Fixed hexadecimal fragment numbers so large server lists assemble completely, including lists with 10 or more parts.
- Added EbonAPI update notices and a guild or group fallback. Use `/da updates` to toggle notices and reload the UI to apply the change to EbonAPI.
- Added `/da zone` for zone diagnostics and `/da version` for the running version, notification status and a copyable release link. The version label now stays accurate after a UI reload.
- Added an optional browser check in `Check-for-updates.html` for direct comparison with GitHub.

**Upgrading from 1.0.0** · Replace the DemonicAtlas folder and restart WoW. Settings and saved locations carry over. Players on 1.0.0 need to install this update manually to receive future notices.

## 1.0.0 · First stable release

- Track server-reported Demonic Portals on zone maps and the minimap.
- Check nearby and continent-wide counts, nearest portal distance and list age from the minimap button.
- Customize colors, opacity, filters and local alerts with `/da`.
- Refresh automatically every 30–300 seconds or use `/da refresh`.

The addon code is unchanged from 0.6.0 apart from the version labels. Existing settings and saved locations carry over.

### Known limitations

- The server can close a portal while you travel. The list age shows how recently Atlas received a full update.
- Zone boundaries can overlap. Treat the local count as a map-area estimate.
- The 75-second encounter timer is an estimate. A cooldown ending does not guarantee a respawn.

## 0.6.0 · Preview

Replaced player sync with server reports and added the three-tab settings panel, zone alerts and optional sound. Earlier shared sites remain available as archived locations.
