# Website login and profile (#64)

The website remains a static GitHub Pages site. Its separate web OAuth client
uses the official `@atproto/oauth-client-browser` SDK for discovery, PKCE, DPoP,
callback verification, IndexedDB session storage and token refresh. Only the
`atproto` identity scope is requested. Profile details come from the public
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
Velodrome player directory. Game profile links, training uploads, a shared ride
timeline and timeline filters from #64 remain separate follow-up work.

New users can follow the linked Dutch `/nl/account-aanmaken/` or English
`/en/create-account/` help page. These explain account creation, handles, other
providers and the return to OAuth sign-in, and link to Bluesky's official FAQ.

## Mock ride timeline

Successful OAuth callbacks now open `/nl/tijdlijn/` or `/en/timeline/`.
The signed-in timeline shows four explicitly fictional sample rides with type
filtering and chronological sorting. It does not fetch, save or publish ride
records, request additional OAuth permissions, or represent samples as the
account holder's activities. Signing out or deleting the session hides the feed.
The profile remains separately accessible, with a link back to the timeline.
Related issues: #64 (website/profile/timeline), #82 (activity storage/uploads),
#63 (static bilingual website). Real AT Protocol integration is deferred.

The mock feed now includes optimized venue thumbnails from the existing Godot
assets (`game/assets/venues/gent-overview.jpg` and `roubaix-overview.png`).
`timeline_content.py` generates the cards and deterministic illustrative power
curves. All curves use the same 0–600 W scale and explicitly say sample data;
they are not derived from real activities. Desktop and mobile card styling uses
the existing theme variables, including dark mode.
