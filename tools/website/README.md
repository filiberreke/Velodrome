# Website login and profile (#64)

The website remains a static GitHub Pages site. Its separate web OAuth client
uses the official `@atproto/oauth-client-browser` SDK for discovery, PKCE, DPoP,
callback verification, IndexedDB session storage and token refresh. The
profile sign-in requests `atproto` for identity. The timeline additionally
requests read access to the rider’s own Vélodrome Spaces. Profile details come from the public
Bluesky AppView; a missing profile does not prevent an AT Protocol account from
signing in. Names and bios are rendered as text, never HTML.

The game's `website/oauth-client-metadata.json` is unchanged. The website uses
`website/oauth-web-client-metadata.json`, with the callback at
`https://velodrome.wielerpraat.be/auth/callback/`. This is a real directory, so
GitHub Pages does not need a fallback router. The SDK receives OAuth responses
in the URL fragment. Return state only selects Dutch or English; it cannot
redirect to arbitrary URLs. Other preview hosts cannot initiate production login.

## Updating

From the repository root, with Node 24, Python 3.12+ and Pillow installed:

```sh
npm ci --prefix tools/website
npm test --prefix tools/website
npm run build --prefix tools/website
python tools/website/build.py --account-only
```

Commit the generated JavaScript and HTML as well as their sources. The existing
Pages workflow deploys `website/` directly when merged into `main`; no server,
client secret, database or extra hosting service is required. The check workflow
verifies that generated account files are current.

The privacy statement (`/nl/privacy/`, `/en/privacy/`) comes from
`privacy_content.py` and is built by the same command. Update its text and date
whenever the game, the website or `strava-proxy/` handles data differently.

Use `--account-only` for this feature: existing published pages contain editorial
changes beyond the older `content.py` generator. This mode adds profile navigation
without replacing those page bodies. `--in-place` rebuilds all older page content.

For local development, serve `website/` at `http://127.0.0.1:8000` and open
`/nl/profiel/` or `/en/profile/`. The SDK uses the AT Protocol loopback client
convention with `/auth/callback/` as redirect URI. Development refresh tokens are
short-lived. The production metadata and callback must be publicly reachable
over HTTPS before a real production login can be tested.

## Validation and remaining scope

Automated tests cover input, callback destinations, profile rendering, missing or
unavailable profiles, session restoration/deletion, sign-out and late profile
responses after sign-out. OAuth server discovery and the authenticated callback
are implemented by the SDK, not simulated as a successful real account login.
Before merging/releasing, verify a complete provider login, reload, language
switch and sign-out using an account in a browser.

The profile displays the signed-in user's public Bluesky identity, with the DID
as fallback for accounts without a Bluesky profile. It does not expose a public
Velodrome player directory. Game profile links, real training uploads and a
public ride timeline remain separate follow-up work.

New users can follow the linked Dutch `/nl/account-aanmaken/` or English
`/en/create-account/` help page. These explain account creation, handles, other
providers and the return to OAuth sign-in, and link to Bluesky's official FAQ.

## Private ride timeline

Successful OAuth callbacks open `/nl/tijdlijn/` or `/en/timeline/`. On the
timeline, grant read access if the website session predates this feature. The
website checks the personal policy and reads completed `activity.ride` records
and their `sync.tombstone` markers from the signed-in DID’s own PDS. It supports
the temporary namespace used by the game’s sync prototype and the definitive
namespace. A verified empty timeline shows labeled examples. Missing consent or
a provider error has its own message. Sign-out removes ride data from the DOM.

The browser renders summary metrics without downloading the original ride
files. Illustrative power curves are only present on the fictional sample
cards. The website requests the `read_self` Space permission and only accesses
the ride and tombstone collections. ATProto applies `read_self` to the
account’s repo within the specified Space. Public sharing uses the separate
grant below.

To test together with the desktop game, run the game from
`feature/atproto-sync`, sync a synthetic test ride, and sign in to the website
with the same test account. Open the timeline and select **Refresh rides**
after writing or deleting the test ride in the game. The ride should replace
the examples and disappear again after its tombstone has synced. Use a provider
that supports ATProto Spaces. The production web metadata must be deployed
alongside the website, or use the loopback client for local development.


## Voluntary public sharing

On the timeline, **Allow public sharing** requests create and delete access
for the standard `space.for-my.activity` collection. An ordinary sign-in
requests the identity and private ride read scopes. After the optional consent
round-trip, **Share publicly** shows the projection for a final ride recorded
using measured watts. Cancelling leaves the public repo unchanged. The owner
can delete a public export from the same timeline independently of the original
private record. The delete is conditional on the last read CID.

The browser publishes a day-precision projection in the player's public repo.
It sends the virtual track discipline, a generic title, known venue, distance,
duration, recorded average power and any official finish time. It omits the
private ID, exact starting time, heart-rate data, private files and their CIDs,
profiles, and tournament IDs. The browser checks the owner’s public records
for an equivalent projection before creating a record, and reserves a TID
locally so a retry can recover a lost response. Identical public projections
are treated as one share. Managed exports carry `createdWith.clientId` set to
the website's metadata URL. The community timeline uses that self-declared
marker to locate Vélodrome exports and uses the AT-URI to identify each ride.

The website deployment must serve the updated web OAuth metadata. The desktop
metadata and private Space policies stay unchanged. Local browser tests
simulate the extra permission round-trip and public write recovery. Live
publication requires a provider that resolves `space.for-my.activity` and
supports collection-scoped OAuth. [Shared Lexicon](https://www.for-my.space/docs/lexicon)

## Community timeline index

The public community timeline is available at `/nl/peloton/` and
`/en/community/`. It reads `/assets/community-rides.json` from the site
without signing in.

The Pages workflow rebuilds the index on a deployment and every half hour at
minute 13 and 43 UTC. The job discovers repositories at the public AT Protocol
Relay, resolves each DID to its PDS, and pages through its publicly readable
`space.for-my.activity` records. It groups by the public AT-URI and publishes
the confirmed summaries newest first with calendar-day precision. The page
shows 24 at a time. Only the Vélodrome
website's export format qualifies. The app ID and training metrics come from
the author's public record. The index attributes authors by DID and adds a
Bluesky handle when the public AppView can resolve it.

A new index starts from the records currently on the PDSes. Taking down a
public export removes it on the next successful refresh. Unreachable
repositories are omitted and the page marks the result as partial. The
browser expires index data after two hours, including when a Pages deployment
or scheduled job is delayed. Discovery covers the repositories advertised
by the selected Relay. HTTPS is required for identity and PDS requests, with
direct access to public IP addresses and the origin's TLS certificate.
[Public Relay endpoint](https://github.com/bluesky-social/atproto/blob/main/lexicons/com/atproto/sync/listReposByCollection.json)

Run the test suite in `tools/website` with `npm test`. To generate and inspect
an index locally, use Node.js 24 and run these commands from the repository root.

```sh
node tools/website/public-ride-index.mjs
python -m http.server 3000 --directory website
```

The generated JSON is ignored by Git and included in the Pages artifact.
The exporter and index require no new DNS records. The website workflow runs
on `main` when the website change is merged.

### Optional race result and lap length

The additional share action shows a preview of the known track and lap
length and, for races, the discipline, placing, number of participants,
race points and the rider's omnium standings after that event. A private ride
may lack some of these fields. The omnium snapshot is available for rides
first synced with the updated desktop sync client. It contains only the
player's rank, points, participant count and number of completed events.

The separate public record uses
`be.wielerpraat.velodrome.public.rideDetails`, the shared activity's TID
and a strong reference to its public URI and CID. An additional collection
grant is requested only when the rider chooses to publish or manage those
details. The public index accepts the details when their reference matches
the current ride and copies only the declared fields. It reads no private
configuration, roster, samples or blob links. The details can be withdrawn
independently, and withdrawing both records uses a single conditional repo
write. No existing public ride gets details automatically.

The JSON Lexicon is versioned in the source repository. Use a provider that
accepts unresolved Lexicons for testing before formal Lexicon publication.
[for-my.space extensions](https://www.for-my.space/docs/extending)

## Private rider profile

The signed-in profile reads the owner's `sync.operation` records in their
Personal Space. It follows the parent links and shows a conflict when different
current values remain. Sync the rider and game settings from **Account & sync**
in Godot first. The web client can request expanded read access on the profile
while preserving existing public-sharing permissions.

The profile displays synced physiology, gameplay preferences and appearance.
Built-in skinsuits and helmets use swatches from the game assets, bundled in
one image shared by all profiles. The `configured` selection refers to a local
game configuration. The site cannot reproduce that local avatar or custom art.

Power records are read from the same private configuration stream. The game
stores the all-time best average power for each duration and synchronizes the
result for the active account. The profile does not request or read ride files.
