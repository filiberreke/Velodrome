import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import test from 'node:test';
import { JSDOM } from 'jsdom';
import { normalizeHandle, profilePath, safeImageUrl, loopbackClientId } from './account-helpers.js';
import { mountAccount } from './account-view.js';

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
  assert.equal(loopbackClientId(new URL('https://preview.example')), null);
});

test('website identity-only OAuth client remains separate from the native game', () => {
  const web = JSON.parse(readFileSync(new URL('../../website/oauth-web-client-metadata.json', import.meta.url)));
  const game = JSON.parse(readFileSync(new URL('../../website/oauth-client-metadata.json', import.meta.url)));
  assert.equal(web.application_type, 'web');
  assert.equal(web.scope, 'atproto');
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
    document, window,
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


test('timeline displays labeled mock rides only after restoring a session', async () => {
  const signedOut = fixture({ timeline: true });
  await signedOut.start();
  assert.equal(signedOut.el('timeline').hidden, true);
  const app = fixture({ timeline: true, result: { session: { sub: did } } });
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
