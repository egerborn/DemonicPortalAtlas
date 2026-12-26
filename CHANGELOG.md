# Changelog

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
