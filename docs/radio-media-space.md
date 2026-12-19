# Shared private media state – WielerPraat and Vélodrome

## Contract (v0.6)

Both applications should use the same logged-in account DID and the owner-only Space described by the two lexicons in `lexicons/be/wielerpraat/media/`. These are shared, application-independent identifiers, not Vélodrome's temporary training lexicons. The schemas are vendored here; no public lexicon registry/DNS publication is assumed yet.

- Space NSID: `be.wielerpraat.media.space.personal`
- Key: `self`
- Space URI: `at:space/<account DID>/be.wielerpraat.media.space.personal/self`
- Policy: `com.atproto.personalspace.policy`. Verify this policy and the Space identity on every sync; refuse an unexpected policy. Do not fall back to the public repo.
- Collection: `be.wielerpraat.media.playback.event`
- Record key: a random lowercase UUID v4, identical to the record's `id`.

WielerPraat's own OAuth client should request **only** the scopes it needs. Media does not require the Vélodrome training Space or blob access:

```text
atproto space:be.wielerpraat.media.space.personal?authority=self&skey=self&collection=be.wielerpraat.media.playback.event&action=read_self&action=create&manage=create
```

Include the scope in the respective application's public OAuth metadata and authorization request. Vélodrome includes it alongside the existing training scopes. Previously granted training-only sessions continue working; use **ATProto opnieuw machtigen / Renew ATProto permissions** in Account & sync or the player selection screen to authorise media once the metadata is published. This requests browser consent for the same DID and retains local pending changes. A private Space is not end-to-end encryption: the PDS and authorised applications can access these records. Never expose them through a public feed or public record, log sensitive URLs or send arbitrary users' DIDs to the interface.

## Episode identity

The exact same episode in the aggregate feed, a show-specific feed and either player must produce the same `mediaId`. Match `game/radio_feed.gd`:

1. Trim the RSS item's GUID.
2. If the GUID begins with `https://` or `http://`, contains no literal space and is at most 4096 characters, use the GUID itself as the input. Preserve the exact string (no URL canonicalisation or query removal).
3. Otherwise use the item's `<source url="...">` value, falling back to the requested feed URL if absent/empty, then a single newline (U+000A), then the non-empty GUID or the exact enclosure URL.
4. Calculate SHA-256 of the UTF-8 bytes and encode as 64 lowercase hex characters.

For example, use the same permalink GUID in every WielerPraat feed that exposes that episode; do not generate a different GUID per show or change an already published GUID. The browser can calculate the hash with Web Crypto:

```js
async function mediaId(guid, sourceUrl, feedUrl, enclosureUrl) {
  guid = (guid ?? '').trim()
  const global = /^https?:\/\//.test(guid) && !guid.includes(' ') &&
    [...guid].length <= 4096
  const identity = global ? guid :
    (sourceUrl || feedUrl) + '\n' + (guid || enclosureUrl)
  const digest = await crypto.subtle.digest('SHA-256', new TextEncoder().encode(identity))
  return Array.from(new Uint8Array(digest), b => b.toString(16).padStart(2, '0')).join('')
}
```

## Podcast/show favourite identity

Since the redesigned Radio page, Vélodrome follows **shows**, not individual episodes. The existing `#favourite` event accepts the same 64-character `mediaId`, but for show favourites the ID now identifies the show, not an episode. To interoperate with the current Vélodrome implementation, use the title from the RSS item's `<source>` text (the channel title if absent), trimmed and limited to 200 characters, then trimmed and lowercased again. Prefix the resulting title with `show:` (no extra space) and SHA-256 hash its UTF-8 bytes. Do not use the episode GUID, enclosure URL, feed URL or a database ID as the input for a show favourite.

For example, `She Rides` becomes `show:she rides` and hashes to `0eb5117fb475930100ca1c0ef0af845a3ef8b9bbb26dffe1aca6d425ef1f07d6`. Vélodrome uses this ID for both following and unfollowing the show (`enabled: true` and `enabled: false`). Episode progress continues to use the episode identity described above. Existing individual episode favourites are distinct records, not automatically converted to show favourites. A change to show titles or identity rules would require coordinated migration across the players.

## Events

Create records only within the private Space. The change union is defined by the shared lexicon. Example checkpoint:

```json
{
  "$type": "be.wielerpraat.media.playback.event",
  "id": "5b2ab9e2-55f7-4af0-9f35-9b421e47fcf3",
  "changedAtMs": 1797548400000,
  "change": {
    "$type": "be.wielerpraat.media.playback.event#progress",
    "mediaId": "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",
    "positionMs": 420000,
    "durationMs": 3600000,
    "completed": false
  }
}
```

All times and positions are integer milliseconds. Use a valid decoded duration; explicit completion means `completed: true`, positive duration and position equal to duration. On replay or a backward seek write a new checkpoint with `completed: false`, even if the position is lower than a previous checkpoint.

| Change type suffix | Fields | Independent merge key |
| --- | --- | --- |
| `#progress` | `mediaId`, `positionMs`, `durationMs`, `completed` | episode, progress |
| `#favourite` | `mediaId`, `enabled` | show, personal favourite (see show identity above); legacy episode favourites remain distinct |
| `#feed` | `url`, `enabled` | exact RSS URL |
| `#volume` | `permille` (0–1000) | volume |
| `#continuous` | `enabled` | continuous playback |
| `#queue` | `items` (max. 100 `queueItem`) | the single shared playlist |

Resolve conflicts by selecting the event with the greatest tuple **(changedAtMs, id)** per merge key, with lexical UUID comparison. The greatest position is not necessarily the most recent listening position. On an explicit local change use max(current Unix milliseconds, last observed timestamp for the same field + 1). Do not publish a new event merely because a remote event was applied. False is an explicit removal for feeds/favourites, not the absence of a record. Retain the winning removal during future merges.

Use a durable local outbox, coalesce unsent events for each field, and pull before pushing. If an event's record already exists under its key, verify that its contents match and treat it as acknowledged. Use the same key on retry. Do not delete historic records or reuse IDs. The initial prototype uses append-only history; record compaction and coordinated account-wide deletion are future work. Vélodrome saves local playback every 15 seconds and batches automatic checkpoints about once a minute, plus pause, stop, seek and completion.

Vélodrome imports legacy progress using its original last-update time; untimestamped non-default preferences use epoch time so newer remote values win. Only actual changes are emitted afterwards. Local profiles never upload. RSS media contents, artwork, downloaded files and editorial favourites remain outside the media records; the only titles are those in playlist entries for episodes outside WielerPraat (see below). Custom feed URLs, including any query tokens, are readable by authorised applications; URLs with explicit basic-auth credentials are not synced. The default WielerPraat feed (`https://www.wielerpraat.be/feed?type=podcast`) is built in; Vélodrome shows at most 30 custom feeds (newest active subscriptions if there are more). A WielerPraat show feed `https://www.wielerpraat.be/feed?show=<slug>&since=YYYY-MM-DDTHH:MM:SSZ` carries the start date of a favourite show: without own progress, an episode of that show published at or before the start date counts as listened, in both applications. The slug is the show name in lower case with accents removed (Unicode NFD) and every run of other characters replaced by `-`. Such feeds are managed on WielerPraat and are not listed in Vélodrome's feed settings.

## Shared playlist (v0.6)

`#queue` holds the owner's one current playlist in play order; every change replaces the whole list and the newest event wins. Each `queueItem` has the episode `mediaId` and at least one way to play it:

- `guid`: the permalink GUID of a WielerPraat episode (`https://www.wielerpraat.be/artikel/<id>`). A player that does not have the episode in its library fetches `https://www.wielerpraat.be/feed?ids=<id>,<id>` (at most 100 ids, public data, same RSS item format and GUIDs as the other WielerPraat feeds).
- `audioUrl`, optional `title` (max. 500 characters) and `show` (max. 200): for episodes from other feeds, so a player that does not know the feed can still play them and records progress under the same `mediaId`.

Each `mediaId` appears once. A player removes an episode from the playlist when it completes it (and hides entries that are already completed). A record with a change type or field a player does not understand is skipped during pull instead of stopping the sync; it is not retried after a later upgrade without a full pull.

## Implementation and integration check

Vélodrome uses the existing OAuth session and official Space SDK (`sync-service/src/auth.ts`, `sync-service/src/media.ts`) to ensure the owner-only Space, verify/pull its repository and publish records by their immutable key. It uses authenticated loopback IPC and a separately scoped local store. The Godot player reads only the snapshot for the active DID. WielerPraat may implement the same contract with its own authenticated ATProto client; it should not call Vélodrome's local sidecar.

Before the first cross-app test:

1. Publish Vélodrome's updated native-client metadata and use **Renew ATProto permissions** (or sign in with a new account) on a PDS supporting private Spaces.
2. Implement the shared Media Space and media identity in the WielerPraat web player and grant its own media scope.
3. Listen to an episode on Vélodrome, pause, let sync finish and confirm that WielerPraat resumes there. Seek backward on the website, then confirm Vélodrome resumes at that position (rather than the highest previously played position).
4. Finish the episode, check the listened status in both; replay and check the reset. Test favourite/feed removals and preferences both ways, offline replay/retry, and separate accounts.
5. Check that the public repo has no media listening records. With a training-only grant, verify that training still syncs and radio stays local.

The current automated tests validate the SDK calls against a simulated PDS, two simulated shared media stores, actual loopback sidecar authorization, and Godot local state/merge. Live PDS and browser-player interoperability are not yet verified by those tests.
