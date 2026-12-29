import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import test from 'node:test';
import { JSDOM } from 'jsdom';
import { normalizeHandle, profilePath, safeImageUrl, loopbackClientId } from './account-helpers.js';
import { mountAccount } from './account-view.js';
import { fetchPrivateRides, readableSpaces } from './ride-data.js';
import { eligibleForPublicRide, hasSharingGrant, listPublicRides, matchingPublicRides, newPublicRecordKey,
  projectPublicRide, publishPublicRide, removePublicRide, sharingGrant } from './public-ride.js';
import { detailsCollection, detailsGrant, hasDetailsGrant, projectRideDetails, publishRideDetails,
  publicDetailsEntry, attachedRideDetails, removeRideDetails, withdrawPublishedRide } from './public-ride-details.js';

const webMetadata = JSON.parse(readFileSync(new URL('../../website/oauth-web-client-metadata.json', import.meta.url)));
const publicScope = webMetadata.scope.split(' ').filter((scope) => scope !== detailsGrant).join(' ');
const privateScope = publicScope.split(' ').filter((scope) => scope !== sharingGrant).join(' ');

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

test('private profile consent returns to the selected language profile', async () => {
  for (const [locale, route] of [['nl', '/nl/profiel/'], ['en', '/en/profile/']]) {
    const app = fixture({result:{session:{sub:did}, state:locale + ':profile'}, callback:true});
    await app.start();
    assert.equal(app.calls.redirect, route);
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

test('website declares private read scopes plus a separate public ride grant', () => {
  const web = webMetadata;
  const game = JSON.parse(readFileSync(new URL('../../website/oauth-client-metadata.json', import.meta.url)));
  assert.equal(web.application_type, 'web');
  const [identity, ...grants] = web.scope.split(' ');
  const scopes = grants.filter((scope) => scope !== sharingGrant && scope !== detailsGrant);
  assert.ok(hasSharingGrant(web.scope));
  assert.ok(hasDetailsGrant(web.scope));
  assert.equal(grants.length - scopes.length, 2);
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
    assert.deepEqual(params.getAll('collection'), ['activity.ride', 'sync.tombstone', 'sync.operation'].map(name => ns + '.' + name));
  }
  assert.equal(web.token_endpoint_auth_method, 'none');
  assert.equal(web.dpop_bound_access_tokens, true);
  assert.deepEqual(web.redirect_uris, ['https://velodrome.wielerpraat.be/auth/callback/']);
  assert.notEqual(web.client_id, game.client_id);
  assert.equal(game.application_type, 'native');
});

const did = 'did:plc:aaaaaaaaaaaaaaaaaaaaaaaa';
const tick = () => new Promise((resolve) => setImmediate(resolve));

function fixture({ result, profile = { did, handle: 'rider.bsky.social', displayName: 'Track Rider', description: 'On the track' }, fetchProfile, initError, createError, revokeError, callback = false, timeline = false, publicSharing = false, detailsSharing = false } = {}) {
  const html = readFileSync(new URL(timeline ? '../../website/en/timeline/index.html' : '../../website/en/profile/index.html', import.meta.url), 'utf8');
  const dom = new JSDOM(html, { url: 'https://velodrome.wielerpraat.be/en/profile/' });
  const document = dom.window.document;
  const events = new Map();
  const timers = new Map();
  const window = {
    location: {
      href: 'https://velodrome.wielerpraat.be/en/profile/',
      pathname: callback ? '/auth/callback/' : '/en/profile/',
      replace(value) { calls.redirect = value; },
    },
    localStorage: dom.window.localStorage,
    addEventListener(name, callback) { events.set(name, callback); },
    setInterval(callback, delay) { timers.set(1, {callback, delay}); return 1; },
    clearInterval(id) { timers.delete(id); },
  };
  window.localStorage.setItem('velodrome-lang', 'en');
  const calls = { init: 0, signin: [], revoke: [] };
  const client = {
    async init() { calls.init++; if (initError) throw initError; return result; },
    async signInRedirect(handle, options) { calls.signin.push({ handle, options }); throw new Error('cancelled'); },
    async revoke(sub) { calls.revoke.push(sub); if (revokeError) throw revokeError; },
  };
  const start = () => mountAccount({
    document, window,
    rideScope: privateScope,
    publicScope: publicSharing ? publicScope : undefined,
    detailsScope: detailsSharing ? webMetadata.scope : undefined,
    async createClient(hooks) { calls.hooks = hooks; if (createError) throw createError; return client; },
    fetchProfile: fetchProfile || (async () => ({ ok: true, json: async () => profile })),
  });
  const el = (name) => document.querySelector(`[data-${name}]`);
  const submit = (handle) => {
    document.querySelector('#account-handle').value = handle;
    el('login-form').dispatchEvent(new dom.window.Event('submit', { bubbles: true, cancelable: true }));
  };
  return { calls, document, el, start, submit, window, events, timers };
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
  assert.deepEqual(app.calls.signin[0].options, { scope: privateScope, state: 'en:profile', ui_locales: 'en' });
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

test('private data refreshes automatically after reconnecting and stops on sign-out', async () => {
  let name = 'Before reconnect';
  const ns = 'be.wielerpraat.velodrome.temp';
  const collection = ns + '.sync.operation';
  const active = {sub:did, async getTokenInfo() { return {scope:privateScope}; },
    async fetchHandler(target) {
      const url = new URL(target, 'https://pds.example');
      const space = url.searchParams.get('space');
      if (!space.includes('.temp.')) return Response.json({error:'SpaceNotFound'},{status:404});
      if (url.pathname.endsWith('.getSpace')) return Response.json({space,policy:{$type:'com.atproto.personalspace.policy'}});
      const id = '00000000-0000-4000-8000-000000000001';
      const value = {id,$type:collection,parents:[],change:{$type:collection+'#configuration',
        value:{$type:collection+'#riderProfile',displayName:name}}};
      return Response.json({records:[{collection,rkey:id,value}]});
    }};
  const app = fixture({result:{session:active}});
  await app.start();
  assert.match(app.el('settings-content').textContent,/Before reconnect/);
  assert.equal(app.timers.get(1).delay,10000);
  name = 'After reconnect';
  app.events.get('online')();
  await tick(); await tick();
  assert.match(app.el('settings-content').textContent,/After reconnect/);
  name = 'From another laptop';
  app.timers.get(1).callback();
  await tick(); await tick();
  assert.match(app.el('settings-content').textContent,/From another laptop/);
  app.el('signout').click();
  await tick();
  assert.equal(app.timers.size,0);
  app.events.get('focus')();
  await tick();
  assert.equal(app.el('settings-content').childElementCount,0);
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
        stats: { averagePowerMilliwatts: 237000, averageHeartRateMilliBpm: 142000 },
        race: {category:{participants:8},performance:{rank:1}} }),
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
  assert.match(list.textContent, /Placing1Participants8/);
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
  assert.deepEqual(app.calls.signin, [{ handle: did, options: { scope: privateScope, state: 'en', ui_locales: 'en' } }]);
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

test('public projection publishes a measured ride summary without private fields', () => {
  const ride = {$type:'be.wielerpraat.velodrome.temp.activity.ride', id:'v-' + 'a'.repeat(64), final:true,
    powerSource:'physical', powerProvenance:'measured', startedAt:'2026-12-14T23:59:59Z',
    startedLocal:'2026-12-15 00:59:59', durationMs:33123, distanceMm:432599, kind:'race',
    title:'Private notes', description:'private description', playerName:'private rider',
    omniumId:'private omnium', venue:{venueId:'gent'}, stats:{averagePowerMilliwatts:204700, averageHeartRateMilliBpm:145000},
    analysisReferences:{weightGrams:78000}, race:{performance:{finishMs:32110, rank:2}}};
  const projected = projectPublicRide(ride, new Date('2026-12-15T12:06:52Z'));
  assert.deepEqual(projected, {$type:'space.for-my.activity', sport:'ride', discipline:'track', environment:'virtual',
    startedAt:'2026-12-15T12:00:00.000Z', startedAtPrecision:'day', createdAt:'2026-12-15T12:06:52.000Z',
    createdWith:{clientId:webMetadata.client_id}, title:'Vélodrome · Track race', location:'Gent',
    distance:'432.599', elapsedTime:33, officialTimeMs:32110, metrics:{avgPower:205}});
  assert.equal(eligibleForPublicRide({...ride, trainerVirtual:true}), false);
  assert.throws(() => projectPublicRide({...ride, powerProvenance:'simulated'}), /ineligible_ride/);
  assert.throws(() => projectPublicRide({...ride, demo:true}), /ineligible_ride/);
  assert.throws(() => projectPublicRide({...ride, powerSource:'mixed'}), /ineligible_ride/);
  assert.equal(hasSharingGrant('atproto repo:space.for-my.activity?action=create'), false);
  assert.equal(hasSharingGrant('atproto repo:space.for-my.activity?action=delete&action=create'), true);
});

test('public export recovers a lost write response and conditionally deletes only its record', async () => {
  const signal = AbortSignal.timeout(1000);
  const key = newPublicRecordKey(Date.parse('2026-12-15'), 123);
  const record = projectPublicRide({final:true, powerSource:'physical', powerProvenance:'measured',
    startedAt:'2026-12-15T10:01:00Z', kind:'race'});
  const calls = [];
  let value;
  const session = { sub: did, fetchHandler: async (target, options) => {
    const url = new URL(target, 'https://pds.example');
    const endpoint = url.pathname.split('.').at(-1);
    calls.push(endpoint);
    if (endpoint === 'getRecord') return value ? Response.json(value) : Response.json({error:'RecordNotFound'}, {status:400});
    if (endpoint === 'listRecords') return Response.json({records:value ? [value] : []});
    const body = JSON.parse(options.body);
    assert.deepEqual([body.repo, body.collection, body.rkey], [did, 'space.for-my.activity', key]);
    if (endpoint === 'createRecord') {
      assert.equal(body.validate, true);
      value = {uri:'at://' + did + '/space.for-my.activity/' + key, cid:'test-cid', value:body.record};
      throw new Error('lost response');
    }
    assert.equal(endpoint, 'deleteRecord');
    assert.equal(body.swapRecord, value.cid);
    value = undefined;
    return Response.json({});
  }};
  const first = await publishPublicRide(session, record, key, signal);
  assert.equal(first.cid, 'test-cid');
  await publishPublicRide(session, record, key, signal);
  assert.equal(calls.filter((name) => name === 'createRecord').length, 1);
  const records = matchingPublicRides(await listPublicRides(session, signal), record);
  assert.equal(records.length, 1);
  await assert.rejects(removePublicRide(session, {...records[0], uri:'at://did:plc:other/space.for-my.activity/' + key}, signal));
  await removePublicRide(session, records[0], signal);
  assert.deepEqual(await listPublicRides(session, signal), []);
});

test('website requests the public grant only from the public sharing button', async () => {
  const signedOut = fixture({ timeline:true, publicSharing:true });
  await signedOut.start();
  signedOut.submit('rider.bsky.social');
  await tick();
  assert.equal(signedOut.calls.signin[0].options.scope, privateScope);
  const measured = makeRide('a', {powerSource:'physical', powerProvenance:'measured', startedAt:'2026-12-15T10:00:00Z'});
  const session = spaceSession({rides:[measured]});
  session.getTokenInfo = async () => ({scope:privateScope});
  const signedIn = fixture({timeline:true, publicSharing:true, result:{session}});
  await signedIn.start();
  const buttons = [...signedIn.el('timeline').querySelectorAll('button')];
  const allow = buttons.find((button) => button.textContent === 'Allow public sharing');
  assert.ok(allow);
  assert.ok(!buttons.some((button) => button.textContent === 'Share publicly'));
  allow.click();
  await tick();
  assert.equal(signedIn.calls.signin[0].options.scope, publicScope);
});

test('public consent is per ride and cancellation performs no public write', async () => {
  const measured = makeRide('a', {powerSource:'physical', powerProvenance:'measured', startedAt:'2026-12-15T10:00:00Z'});
  const manual = makeRide('b', {powerSource:'manual', powerProvenance:'simulated', startedAt:'2026-12-15T11:00:00Z'});
  const session = spaceSession({rides:[measured,manual]});
  const privateFetch = session.fetchHandler;
  const responses = [];
  session.fetchHandler = async (target, options) => {
    if (target.startsWith('/xrpc/com.atproto.space.')) return privateFetch(target, options);
    responses.push(target);
    assert.match(target, /^\/xrpc\/com\.atproto\.repo\.listRecords\?/);
    return Response.json({records:[]});
  };
  const signedIn = fixture({timeline:true, publicSharing:true, result:{session}});
  await signedIn.start();
  const publish = [...signedIn.el('timeline').querySelectorAll('button')].filter((button) => button.textContent === 'Share publicly');
  assert.equal(publish.length,1);
  signedIn.document.defaultView.confirm = (message) => {
    assert.match(message, /Anyone can see and keep/);
    assert.match(message, /2026-12-15/);
    return false;
  };
  publish[0].click();
  await tick();
  assert.equal(responses.length,1);
});

const resultRide = () => makeRide('a', {kind:'race', powerSource:'physical', powerProvenance:'measured',
  startedAt:'2026-12-15T10:00:00Z', venue:{venueId:'gent',lapLengthMm:166667,latitude:42},
  omniumId:'private omnium', race:{
    category:{discipline:'points',participants:16,omniumStage:true,difficultyPermille:400},
    performance:{rank:3,points:18,splitsMs:[1,2]}, attemptId:'private attempt',
    omniumStanding:{rank:2,participants:16,points:86,completedEvents:4,opponents:['private']},
  },
});

test('public race details allow only the track length and selected rider’s result', () => {
  const ride = resultRide().value;
  const details = projectRideDetails(ride);
  assert.deepEqual(details, {track:{venueId:'gent',lapLengthMm:166667},
    race:{discipline:'points',rank:3,participants:16,points:18,
      omnium:{rank:2,participants:16,points:86,completedEvents:4}}});
  assert.deepEqual(projectRideDetails({...ride,kind:'freeRide'}), {track:{venueId:'gent',lapLengthMm:166667}});
  assert.deepEqual(projectRideDetails({...ride, powerSource:'manual'}), {});
  assert.equal(projectRideDetails({...ride,race:{...ride.race,omniumStanding:undefined}}).race.omnium,undefined);
});

test('sprint details keep their own discipline and the two-rider result', () => {
  const ride = resultRide().value;
  ride.race = {category:{discipline:'h2hSprint',participants:2},performance:{rank:1}};
  assert.deepEqual(projectRideDetails(ride).race, {discipline:'h2hSprint',rank:1,participants:2});
  ride.race = {category:{discipline:'flying200',participants:1},performance:{finishMs:12000}};
  assert.deepEqual(projectRideDetails(ride).race, {discipline:'flying200',participants:1});
});

test('race details use a separate grant and a per-ride preview', async () => {
  const session = spaceSession({rides:[resultRide()]});
  const privateFetch = session.fetchHandler;
  session.getTokenInfo = async () => ({scope:publicScope});
  session.fetchHandler = async (target, options) => {
    if (target.startsWith('/xrpc/com.atproto.space.')) return privateFetch(target, options);
    assert.match(target, /listRecords/);
    return Response.json({records:[]});
  };
  const website = fixture({timeline:true, publicSharing:true, detailsSharing:true, result:{session}});
  await website.start();
  const extra = () => [...website.el('timeline').querySelectorAll('button')]
    .find(button => button.textContent === 'Share with race result');
  extra().click();
  await tick();
  assert.equal(website.calls.signin[0].options.scope,webMetadata.scope);
  session.getTokenInfo = async () => ({scope:webMetadata.scope});
  website.el('ride-refresh').click();
  await tick();
  let asked = false;
  website.document.defaultView.confirm = (message) => {
    asked = true;
    assert.match(message,/Gent/);
    assert.match(message,/Lap length · 166\.667 m/);
    assert.match(message,/Placing · 3/);
    assert.match(message,/Race points · 18/);
    assert.match(message,/Omnium standing · 2\/16 · 86 points · 4\/4 events/);
    assert.doesNotMatch(message,/private/);
    return false;
  };
  extra().click();
  await tick();
  assert.equal(asked,true);
});

test('publishes, updates and withdraws a companion record with the core TID and CID', async () => {
  const key = newPublicRecordKey();
  const core = {uri:`at://${did}/space.for-my.activity/${key}`, cid:'core-cid', value:projectPublicRide(resultRide().value)};
  let detailsRow;
  const writes = [];
  const session = {sub:did, fetchHandler:async (target, options) => {
    const url = new URL(target,'https://pds.example');
    const endpoint = url.pathname.split('.').at(-1);
    if (endpoint === 'getLatestCommit') return Response.json({cid:'head-cid'});
    if (endpoint === 'getRecord') {
      return (url.searchParams.get('collection') === detailsCollection
        ? detailsRow && Response.json(detailsRow) : Response.json(core)) ?? returnError('RecordNotFound');
    }
    const body = JSON.parse(options.body);
    assert.equal(body.repo,did);
    assert.equal(body.collection,detailsCollection);
    assert.equal(body.rkey,key);
    writes.push(endpoint);
    if (endpoint === 'deleteRecord') {
      assert.equal(body.swapRecord,detailsRow.cid);
      detailsRow = undefined;
    } else {
      assert.deepEqual(body.record.subject,{uri:core.uri,cid:core.cid});
      assert.equal(body.swapCommit,'head-cid');
      if (endpoint === 'putRecord') assert.equal(body.swapRecord,detailsRow.cid);
      detailsRow = {uri:`at://${did}/${detailsCollection}/${key}`, cid:'detail-' + writes.length, value:body.record};
      if (endpoint === 'createRecord') throw new Error('lost response');
    }
    return Response.json({});
  }};
  const details = projectRideDetails(resultRide().value);
  const signal = AbortSignal.timeout(1000);
  await publishRideDetails(session, core, details, signal);
  await publishRideDetails(session, core, details, signal);
  assert.deepEqual(writes,['createRecord']);
  const next = {...details,race:{...details.race,points:19}};
  await publishRideDetails(session, core, next, signal);
  const entry = publicDetailsEntry(did,detailsRow);
  assert.deepEqual(attachedRideDetails(entry,core),next);
  assert.equal(attachedRideDetails(entry,{...core,cid:'changed'}),undefined);
  await removeRideDetails(session,entry,signal);
  assert.deepEqual(writes,['createRecord','putRecord','deleteRecord']);
  assert.ok(core.value);
});

test('withdrawing the ride removes the core and its details in one conditional write', async () => {
  const key = newPublicRecordKey();
  const core = {key,uri:`at://${did}/space.for-my.activity/${key}`, cid:'core-cid', value:projectPublicRide(resultRide().value)};
  const companion = {uri:`at://${did}/${detailsCollection}/${key}`,cid:'detail-cid',
    value:{$type:detailsCollection,subject:{uri:core.uri,cid:core.cid},...projectRideDetails(resultRide().value)}};
  let removed = false;
  const session = {sub:did, fetchHandler:async (target, options) => {
    const url = new URL(target,'https://pds.example');
    const endpoint = url.pathname.split('.').at(-1);
    if (endpoint === 'getLatestCommit') return Response.json({cid:'head-cid'});
    if (endpoint === 'getRecord') {
      if (removed) return returnError('RecordNotFound');
      return Response.json(url.searchParams.get('collection') === detailsCollection ? companion : core);
    }
    assert.equal(endpoint,'applyWrites');
    assert.deepEqual(JSON.parse(options.body),{repo:did,swapCommit:'head-cid',
      writes:[detailsCollection,'space.for-my.activity'].map(collection => ({
        $type:'com.atproto.repo.applyWrites#delete',collection,rkey:key,
      }))});
    removed = true;
    throw new Error('lost response');
  }};
  await withdrawPublishedRide(session,core,AbortSignal.timeout(1000));
  assert.equal(removed,true);
});
