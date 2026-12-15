import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import test from 'node:test';
import { JSDOM } from 'jsdom';
import { normalizeHandle, profilePath, safeImageUrl, loopbackClientId } from './account-helpers.js';
import { mountAccount } from './account-view.js';
import { fetchPrivateRides, readableSpaces } from './ride-data.js';

const webMetadata = JSON.parse(readFileSync(new URL('../../website/oauth-web-client-metadata.json', import.meta.url)));

test('accepts custom handles and normalizes pasted @handles', () => {
  assert.equal(normalizeHandle(' @Rider.Bsky.Social '), 'rider.bsky.social');
  assert.equal(normalizeHandle('track.rider.example'), 'track.rider.example');
  for (const value of ['rider', 'https://bsky.social', 'a..social', '-a.social', 'a-.social', 'x.123', 'x.social/path', `${'a'.repeat(64)}.social`]) {
    assert.throws(() => normalizeHandle(value), value);
  }
});

test('OAuth return state can only select one of our two profile pages', () => {
  assert.equal(profilePath('en'), '/en/profile/');
  for (const value of ['nl', undefined, 'https://evil.example', '//evil.example', '/admin']) {
    assert.equal(profilePath(value), '/nl/profiel/');
  }
});

test('untrusted profile images cannot use script, insecure or credential URLs', () => {
  assert.equal(safeImageUrl('https://cdn.bsky.app/avatar.jpg'), 'https://cdn.bsky.app/avatar.jpg');
  for (const value of ['javascript:alert(1)', 'http://example.com/a', 'data:image/svg+xml,test', 'https://a:b@example.com/a', undefined]) {
    assert.equal(safeImageUrl(value), null);
  }
});

test('development clients use the AT Protocol loopback convention', () => {
  const id = new URL(loopbackClientId(new URL('http://localhost:8000/en/profile/')));
  assert.equal(id.origin, 'http://localhost');
  assert.equal(id.searchParams.get('redirect_uri'), 'http://127.0.0.1:8000/auth/callback/');
  assert.equal(id.searchParams.get('scope'), 'atproto');
  const ridesClient = new URL(loopbackClientId(new URL('http://127.0.0.1:8000/en/timeline/'), webMetadata.scope));
  assert.equal(ridesClient.searchParams.get('scope'), webMetadata.scope);
  assert.equal(loopbackClientId(new URL('https://preview.example')), null);
});

test('website OAuth client grants only reads of the account owner’s Velodrome Spaces', () => {
  const web = webMetadata;
  const game = JSON.parse(readFileSync(new URL('../../website/oauth-client-metadata.json', import.meta.url)));
  assert.equal(web.application_type, 'web');
  const [identity, ...scopes] = web.scope.split(' ');
  assert.equal(identity, 'atproto');
  assert.deepEqual(scopes.map((value) => value.split('?')[0]), [
    'space:be.wielerpraat.velodrome.space.personal',
    'space:be.wielerpraat.velodrome.temp.space.personal',
  ]);
  for (const scope of scopes) {
    const [spaceType, query] = scope.split('?');
    const params = new URLSearchParams(query);
    assert.deepEqual(params.getAll('action'), ['read_self']);
    assert.equal(params.get('authority'), 'self');
    assert.equal(params.get('skey'), 'self');
    assert.equal(params.has('manage'), false);
    const ns = spaceType.slice('space:'.length, -'.space.personal'.length);
    assert.deepEqual(params.getAll('collection'), [ns + '.activity.ride', ns + '.sync.tombstone']);
  }
  assert.equal(web.token_endpoint_auth_method, 'none');
  assert.equal(web.dpop_bound_access_tokens, true);
  assert.deepEqual(web.redirect_uris, ['https://velodrome.wielerpraat.be/auth/callback/']);
  assert.notEqual(web.client_id, game.client_id);
  assert.equal(game.application_type, 'native');
});

const did = 'did:plc:aaaaaaaaaaaaaaaaaaaaaaaa';
const tick = () => new Promise((resolve) => setImmediate(resolve));

function fixture({ result, profile = { did, handle: 'rider.bsky.social', displayName: 'Track Rider', description: 'On the track' }, fetchProfile, initError, createError, revokeError, callback = false, timeline = false } = {}) {
  const html = readFileSync(new URL(timeline ? '../../website/en/timeline/index.html' : '../../website/en/profile/index.html', import.meta.url), 'utf8');
  const dom = new JSDOM(html, { url: 'https://velodrome.wielerpraat.be/en/profile/' });
  const document = dom.window.document;
  const window = {
    location: {
      href: 'https://velodrome.wielerpraat.be/en/profile/',
      pathname: callback ? '/auth/callback/' : '/en/profile/',
      replace(value) { calls.redirect = value; },
    },
    localStorage: dom.window.localStorage,
  };
  window.localStorage.setItem('velodrome-lang', 'en');
  const calls = { init: 0, signin: [], revoke: [] };
  const client = {
    async init() { calls.init++; if (initError) throw initError; return result; },
    async signInRedirect(handle, options) { calls.signin.push({ handle, options }); throw new Error('cancelled'); },
    async revoke(sub) { calls.revoke.push(sub); if (revokeError) throw revokeError; },
  };
  const start = () => mountAccount({
    document, window, rideScope: webMetadata.scope,
    async createClient(hooks) { calls.hooks = hooks; if (createError) throw createError; return client; },
    fetchProfile: fetchProfile || (async () => ({ ok: true, json: async () => profile })),
  });
  const el = (name) => document.querySelector(`[data-${name}]`);
  const submit = (handle) => {
    document.querySelector('#account-handle').value = handle;
    el('login-form').dispatchEvent(new dom.window.Event('submit', { bubbles: true, cancelable: true }));
  };
  return { calls, document, el, start, submit, window };
}

test('signed-out visitor signs in through provider redirect and can retry cancellation', async () => {
  const app = fixture();
  await app.start();
  assert.equal(app.calls.init, 1);
  assert.equal(app.el('login').hidden, false);
  assert.equal(app.el('profile').hidden, true);
  assert.equal(app.el('signin').disabled, false);
  app.submit('invalid');
  assert.equal(app.calls.signin.length, 0);
  assert.match(app.el('error').textContent, /valid handle/);
  app.submit(' @RIDER.bsky.social ');
  await tick();
  assert.equal(app.calls.signin[0].handle, 'rider.bsky.social');
  assert.deepEqual(app.calls.signin[0].options, { scope: 'atproto', state: 'en', ui_locales: 'en' });
  assert.equal(app.el('signin').disabled, false);
  assert.match(app.el('error').textContent, /cancelled/);
});

test('restored identity shows safe text and signs out through the SDK', async () => {
  const app = fixture({ result: { session: { sub: did } }, profile: {
    did, handle: 'rider.bsky.social', displayName: '<img src=x onerror=alert(1)>', description: '<script>bad()</script>', avatar: 'javascript:alert(1)',
  } });
  await app.start();
  assert.equal(app.el('login').hidden, true);
  assert.equal(app.el('profile').hidden, false);
  assert.equal(app.el('name').textContent, '<img src=x onerror=alert(1)>');
  assert.equal(app.el('name').children.length, 0);
  assert.equal(app.el('description').children.length, 0);
  assert.equal(app.el('avatar').hasAttribute('src'), false);
  assert.equal(app.el('did').textContent, did);
  assert.equal(app.el('bluesky').href, `https://bsky.app/profile/${encodeURIComponent(did)}`);
  app.el('signout').click();
  await tick();
  assert.deepEqual(app.calls.revoke, [did]);
  assert.equal(app.el('profile').hidden, true);
  assert.equal(app.el('did').textContent, '');
  assert.equal(app.el('bluesky').hasAttribute('href'), false);
  assert.equal(app.el('signin').disabled, false);
});

test('missing Bluesky profile preserves the authenticated AT Protocol identity', async () => {
  const app = fixture({ result: { session: { sub: did } }, fetchProfile: async () => ({ ok: false, status: 400, json: async () => ({ error: 'ProfileNotFound' }) }) });
  await app.start();
  assert.equal(app.el('profile').hidden, false);
  assert.equal(app.el('did').textContent, did);
  assert.match(app.el('profile-note').textContent, /No public Bluesky profile/);
  assert.equal(app.el('retry').hidden, true);
});

test('profile outages and identity mismatches offer retry without ending the session', async () => {
  for (const fetchProfile of [async () => { throw new Error('offline'); }, async () => ({ ok: true, json: async () => ({ did: 'did:plc:other', displayName: 'Wrong account' }) })]) {
    const app = fixture({ result: { session: { sub: did } }, fetchProfile });
    await app.start();
    assert.equal(app.el('profile').hidden, false);
    assert.equal(app.el('name').textContent, did);
    assert.equal(app.el('retry').hidden, false);
  }
});

test('session deletion from another tab clears displayed personal data', async () => {
  const app = fixture({ result: { session: { sub: did } } });
  await app.start();
  app.calls.hooks.onSessionDeleted('did:plc:other');
  assert.equal(app.el('profile').hidden, false);
  app.calls.hooks.onSessionDeleted(did);
  assert.equal(app.el('profile').hidden, true);
  assert.equal(app.el('name').textContent, '');
  assert.match(app.el('status').textContent, /expired/);
});

test('a late profile response cannot repopulate the screen after sign-out', async () => {
  let resolve;
  const app = fixture({ result: { session: { sub: did } }, fetchProfile: () => new Promise((done) => { resolve = done; }) });
  const started = app.start();
  await tick();
  app.el('signout').click();
  resolve({ ok: true, json: async () => ({ did, displayName: 'Late profile' }) });
  await started;
  assert.equal(app.el('name').textContent, '');
  assert.equal(app.el('profile').hidden, true);
});

test('initialization failures allow sign-in retry; unavailable clients remain disabled', async () => {
  const app = fixture({ initError: new Error('expired') });
  await app.start();
  assert.match(app.el('error').textContent, /could not be restored/);
  assert.equal(app.el('signin').disabled, false);
  const unavailable = fixture({ createError: new Error('unavailable') });
  await unavailable.start();
  assert.match(unavailable.el('error').textContent, /currently unavailable/);
  assert.equal(unavailable.el('signin').disabled, true);
});

test('callbacks are consumed once and return to a fixed localized profile route', async () => {
  for (const state of ['en', 'nl', 'https://evil.example']) {
    const app = fixture({ callback: true, result: { session: { sub: did }, state } });
    await app.start();
    assert.equal(app.calls.init, 1);
    assert.equal(app.calls.redirect, state === 'nl' ? '/nl/tijdlijn/' : '/en/timeline/');
  }
  const failed = fixture({ callback: true, initError: new Error('invalid state') });
  await failed.start();
  assert.equal(failed.calls.redirect, '/en/profile/?login=failed');
});

test('sign-out failures leave the login form usable and report the incomplete revocation', async () => {
  const app = fixture({ result: { session: { sub: did } }, revokeError: new Error('offline') });
  await app.start();
  app.el('signout').click();
  await tick();
  assert.equal(app.el('signin').disabled, false);
  assert.equal(app.el('profile').hidden, true);
  assert.match(app.el('error').textContent, /could not be fully confirmed/);
});


test('timeline displays labeled mock rides after confirming the Personal Space has no rides', async () => {
  const signedOut = fixture({ timeline: true });
  await signedOut.start();
  assert.equal(signedOut.el('timeline').hidden, true);
  const app = fixture({ timeline: true, result: { session: spaceSession() } });
  await app.start();
  assert.equal(app.el('timeline').hidden, false);
  assert.equal(app.document.querySelectorAll('[data-ride]').length, 4);
  assert.match(app.el('timeline').textContent, /fictional and do not belong to your account/);
  app.el('ride-filter').value = 'race';
  app.el('ride-filter').dispatchEvent(new app.document.defaultView.Event('change'));
  assert.equal(app.document.querySelectorAll('[data-ride]:not([hidden])').length, 2);
  app.el('ride-sort').value = 'oldest';
  app.el('ride-sort').dispatchEvent(new app.document.defaultView.Event('change'));
  assert.equal(app.el('ride-list').firstElementChild.dataset.started, '2026-12-07T10:00:00+01:00');
  app.calls.hooks.onSessionDeleted(did);
  assert.equal(app.el('timeline').hidden, true);
});

const ns = 'be.wielerpraat.velodrome.temp';
const rideType = ns + '.activity.ride';
const tombType = ns + '.sync.tombstone';
const id = (character) => 'v-' + character.repeat(64);
const makeRide = (key, fields) => ({
  collection: rideType, rkey: id(key),
  value: { $type: rideType, id: id(key), kind: 'freeRide', final: true, ...fields },
});
const returnError = (error, status = 400) => Response.json({ error }, { status });
const makeTombstone = (key) => ({
  collection: tombType, rkey: id('f'),
  value: { $type: tombType, id: id('f'), collection: rideType, recordKey: id(key) },
});

function spaceSession({ rides = [], nextPage = [], tombstones = [], response, observe = () => {} } = {}) {
  return {
    sub: did,
    async getTokenInfo() { return { scope: webMetadata.scope }; },
    async fetchHandler(path, options) {
      observe(path, options);
      assert.match(path, /^\/xrpc\/com\.atproto\.space\.(getSpace|listRecords)\?/);
      assert.equal(options.cache, 'no-store');
      const { pathname, searchParams } = new URL(path, 'https://pds.example');
      const space = searchParams.get('space');
      if (space !== `at:space/${did}/${ns}.space.personal/self`) {
        assert.equal(space, `at:space/${did}/be.wielerpraat.velodrome.space.personal/self`);
        return returnError('SpaceNotFound');
      }
      if (response) return response(pathname);
      if (pathname.endsWith('.getSpace')) return Response.json({ space, policy: { $type: 'com.atproto.personalspace.policy' } });
      assert.equal(searchParams.get('repo'), did);
      if (searchParams.get('collection') === tombType) return Response.json({ records: tombstones });
      assert.equal(searchParams.get('collection'), rideType);
      if (searchParams.has('cursor')) {
        assert.equal(searchParams.get('cursor'), 'page-two');
        return Response.json({ records: nextPage });
      }
      return Response.json({ records: rides, ...(nextPage.length ? { cursor: 'page-two' } : {}) });
    },
  };
}

test('real private rides replace sample cards and charts, including rides from a later page', async () => {
  const session = spaceSession({
    rides: [
      makeRide('a', { title: '<img src=x onerror=alert(1)>', startedAt: '2026-12-03T10:00:00Z', powerProvenance: 'measured',
        kind: 'race', distanceMm: 12500000, durationMs: 125000, venue: { venueId: 'gent' },
        stats: { averagePowerMilliwatts: 237000, averageHeartRateMilliBpm: 142000 } }),
      makeRide('b', { title: 'Deleted ride' }),
      makeRide('c', { title: 'Unfinished ride', final: false }),
    ],
    nextPage: [makeRide('d', { title: 'Second page', startedAt: '2026-12-04T10:00:00Z' })],
    tombstones: [makeTombstone('b')],
  });
  const app = fixture({ timeline: true, result: { session } });
  await app.start();
  const list = app.el('ride-list');
  assert.deepEqual([...list.querySelectorAll('h3')].map((title) => title.textContent), [
    'Second page', '<img src=x onerror=alert(1)>',
  ]);
  assert.equal(list.querySelectorAll('img').length, 2);
  assert.equal(list.querySelectorAll('h3 img, .ride-chart').length, 0);
  assert.match(list.textContent, /12\.5 km/);
  assert.match(list.textContent, /2:05/);
  assert.match(list.textContent, /237 W/);
  assert.match(list.textContent, /142 bpm/);
  assert.equal(app.el('ride-sample-notice').hidden, true);
  app.el('ride-filter').value = 'race';
  app.el('ride-filter').dispatchEvent(new app.document.defaultView.Event('change'));
  assert.equal(list.querySelectorAll('[data-ride]:not([hidden])').length, 1);
  app.el('signout').click();
  await tick();
  assert.equal(list.children.length, 0);
});

test('identity-only sessions can grant ride access without signing out, and errors do not show samples', async () => {
  const app = fixture({ timeline: true, result: { session: {
    sub: did,
    async getTokenInfo() { return { scope: 'atproto' }; },
    async fetchHandler() { assert.fail('requested private data without permission'); },
  } } });
  await app.start();
  assert.equal(app.el('ride-list').children.length, 0);
  assert.equal(app.el('ride-access').hidden, false);
  app.el('ride-access').click();
  await tick();
  assert.deepEqual(app.calls.signin, [{ handle: did, options: { scope: webMetadata.scope, state: 'en', ui_locales: 'en' } }]);
  assert.deepEqual(app.calls.revoke, []);
  const unsupported = fixture({ timeline: true, result: { session: spaceSession({ response: () => returnError('MethodNotFound', 404) }) } });
  await unsupported.start();
  assert.match(unsupported.el('ride-status').textContent, /does not yet support/);
  assert.equal(unsupported.el('ride-list').children.length, 0);
  const unverified = fixture({ timeline: true, result: { session: spaceSession({ response: () =>
    Response.json({ space: `at:space/${did}/${ns}.space.personal/self`, policy: { $type: 'com.atproto.memberspace.policy' } }),
  }) } });
  await unverified.start();
  assert.match(unverified.el('ride-status').textContent, /access policy/);
  assert.equal(unverified.el('ride-list').children.length, 0);
});

test('refresh replaces the sample timeline after a game sync and hides tombstoned rides', async () => {
  const rides = [];
  const tombstones = [];
  const app = fixture({ timeline: true, result: { session: spaceSession({ rides, tombstones }) } });
  await app.start();
  assert.equal(app.el('ride-list').children.length, 4);
  rides.push(makeRide('a', { title: 'Synced from the game' }));
  app.el('ride-refresh').click();
  await tick();
  assert.equal(app.el('ride-list').children.length, 1);
  assert.match(app.el('ride-list').textContent, /Synced from the game/);
  tombstones.push(makeTombstone('a'));
  app.el('ride-refresh').click();
  await tick();
  assert.equal(app.el('ride-list').children.length, 4);
  assert.doesNotMatch(app.el('ride-list').textContent, /Synced from the game/);
});

test('session revocation clears the feed and prevents late ride responses from restoring it', async () => {
  let release;
  const session = spaceSession({
    response: () => new Promise((resolve) => { release = resolve; }),
  });
  const app = fixture({ timeline: true, result: { session } });
  const started = app.start();
  await tick();
  app.calls.hooks.onSessionDeleted(did);
  release(returnError('SpaceNotFound'));
  await started;
  assert.equal(app.el('timeline').hidden, true);
  assert.equal(app.el('ride-list').children.length, 0);
});

test('ride access grants are matched by the account and do not depend on parameter order', async () => {
  const scope = `atproto space:${ns}.space.personal?action=read_self&skey=self&authority=${did}`;
  assert.deepEqual(readableSpaces(scope, did), [ns]);
  assert.deepEqual(readableSpaces(scope, 'did:plc:other'), []);
  assert.deepEqual(readableSpaces(scope.replace('read_self', 'create'), did), []);
  let found = false;
  const session = spaceSession({ observe(path) {
    if (path.includes('listRecords')) found = true;
  } });
  session.getTokenInfo = async () => ({ scope });
  assert.deepEqual(await fetchPrivateRides(session, AbortSignal.timeout(1000)), []);
  assert.equal(found, true);
});
