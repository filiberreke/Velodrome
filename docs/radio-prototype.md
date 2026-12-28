# Vélodrome Radio – phases 1 and 2 (v0.5)

A standalone Radio menu page, powered by WielerPraat. The main menu tile opens the page. The first time, the loading track covers it until the page, its covers and the feeds (or their error) are ready; worker threads decode the covers. This prototype does not play audio during races or training: leaving the Radio page stops playback and saves the position. The compact ride HUD and training notification behaviour are later phases.

## Listening

- The default RSS source is `https://wielerpraat.be/feed?type=podcast`.
- Search and filter episodes by show, language, or personal favourites. Settings let the player add or remove custom HTTP(S) podcast RSS feeds (up to 12 including WielerPraat).
- Select an episode to download and listen, or choose continuous playback / Play channel. A channel progresses through its displayed episodes and skips already completed episodes.
- `Vélodrome’s Favourites` is the editorial channel, currently filtering for She Rides, La Koers, In de waaier and De Rode Lantaarn. It is separate from personal favourites and updates with the available RSS episodes.
- This prototype supports MP3 RSS enclosures only. It downloads the entire file before playing; it does not redistribute or proxy content, and no external codec or FFmpeg is needed at runtime.
- Cached MP3 files support offline playback. Each profile has a 500 MiB automatic disk cache, with a 200 MiB maximum per episode. Older downloads may be evicted; progress and favourites are retained. The currently downloaded/playing file is protected.

## Storage and private sharing

`radio_feed.gd` handles RSS parsing and stable IDs, `radio_manager.gd` owns the download/cache/playback state, and `radio_page.gd` provides the menu UI. The manager is created inside the active player's menu, uses a dedicated audio bus and captures the absolute profile-specific `user://radio` path once.

Local `state.cfg` stores feed preferences, volume, continuous playback, favourites, episode metadata and listening progress (position/duration, completed status and update timestamp). The identifier is a SHA-256 of a URL GUID, otherwise the original source/feed URL plus GUID (or enclosure URL if no GUID). The original GUID remains in episode metadata. WielerPraat aggregate/show feeds with identical URL GUIDs deduplicate.

Phase 2 adds an owner-only ATProto Media Space, independent of the existing training Space. ATProto profiles sync progress/completed status, personal favourites, custom RSS feeds, volume and continuous playback; local profiles stay local. Editorial favourites, downloaded audio, episode metadata and the live player queue are not synced. The existing account auto-sync and pause behaviour apply to media too (no synchronising while riding). Local changes survive offline use and restarts. Explicit pause/stop/seek/completion checkpoints queue immediately; while listening, the local state saves every 15 seconds and the sidecar receives a checkpoint about once a minute.

The sync service stages media events in a separate DID-scoped SQLite outbox, verifies the private Space policy, pulls and merges records, uploads immutable events, and writes an atomic DID-scoped snapshot for the game. Existing accounts without the new permission retain training sync and local radio playback. Publishing the updated OAuth client metadata and granting the new permission via **Renew ATProto permissions** are required for existing accounts to sync media. See [shared Media Space contract](radio-media-space.md) for the WielerPraat implementation and verification steps.

## Tests

Use Godot 4.7.2, matching CI. Import game assets first (exclude Blender source files from the headless import as the existing CI workflow does).

```sh
# Python 3 + ffmpeg are only needed to generate the synthetic test media.
GODOT=/path/to/godot python game/tests/run_radio_tests.py
/path/to/godot --headless --path game --script res://tests/test_radio_navigation.gd
/path/to/godot --headless --path game --script res://tests/test_radio_private.gd
(cd sync-service && npm ci && npm test)
```

The first suite starts a local HTTP server and checks RSS, fully-downloaded MP3 playback, seeking/pausing, persistence, offline resume, profile separation, continuous playback and invalid downloads. Optionally pass a downloaded WielerPraat RSS XML and MP3 to exercise real publisher media; these fixtures are not committed. The second test exercises the real menu, both entry points, controller back, layout bounds and hiding the player on exiting setup.

The private-state test exercises migration, account isolation, remote removals and durable retry; the sidecar tests cover the shared Space contract, OAuth permissions, IPC and convergence of two simulated clients. Real account authorization and the future WielerPraat player still require end-to-end testing.
