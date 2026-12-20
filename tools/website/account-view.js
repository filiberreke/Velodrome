import { normalizeHandle, profilePath, timelinePath, safeImageUrl } from './account-helpers.js';
import { mountTimeline } from './ride-timeline.js';
import { mountPrivateProfile } from './private-profile.js';
import { hasSharingGrant } from './public-ride.js';
import { hasDetailsGrant } from './public-ride-details.js';

const messages = {
  nl: {
    ready: 'Meld je aan om je profiel te bekijken.',
    redirect: 'Je wordt doorgestuurd naar je provider…',
    invalid: 'Vul een geldige handle in, bijvoorbeeld renner.bsky.social.',
    login: 'Aanmelden is niet gelukt of werd geannuleerd. Probeer opnieuw.',
    init: 'Je sessie kon niet worden hersteld. Je kunt je opnieuw aanmelden.',
    unavailable: 'Aanmelden is nu niet beschikbaar. Vernieuw de pagina en probeer opnieuw.',
    unsupported: 'Open deze pagina op velodrome.wielerpraat.be om je aan te melden.',
    signedOut: 'Je bent afgemeld.',
    expired: 'Je sessie is verlopen of werd beëindigd. Meld je opnieuw aan.',
    revoke: 'Afmelden kon niet volledig worden bevestigd. Vernieuw de pagina en controleer je sessie.',
    loading: 'Je profiel wordt geladen…',
    profileError: 'Je bent aangemeld, maar je openbare profiel kon niet worden geladen. Probeer opnieuw.',
    noProfile: 'Er is geen openbaar Bluesky-profiel gevonden voor dit account.',
  },
  en: {
    ready: 'Sign in to view your profile.',
    redirect: 'Redirecting you to your provider…',
    invalid: 'Enter a valid handle, for example rider.bsky.social.',
    login: 'Sign-in failed or was cancelled. Please try again.',
    init: 'Your session could not be restored. You can sign in again.',
    unavailable: 'Sign-in is currently unavailable. Reload the page and try again.',
    unsupported: 'Open this page at velodrome.wielerpraat.be to sign in.',
    signedOut: 'You have signed out.',
    expired: 'Your session expired or was ended. Please sign in again.',
    revoke: 'Sign-out could not be fully confirmed. Reload the page and check your session.',
    loading: 'Loading your profile…',
    profileError: 'You are signed in, but your public profile could not be loaded. Please try again.',
    noProfile: 'No public Bluesky profile was found for this account.',
  },
};

// The OAuth SDK owns identity verification, PKCE, DPoP, token storage and refresh.
// Public profile fields never determine whether a visitor is signed in.
export async function mountAccount({ createClient, document, window, rideScope = 'atproto', publicScope, detailsScope, fetchProfile = window.fetch.bind(window) }) {
  const root = document.querySelector('[data-account]');
  if (!root) return;
  const callback = window.location.pathname === '/auth/callback/';
  let language = document.documentElement.lang === 'en' ? 'en' : 'nl';
  if (callback) {
    try { language = window.localStorage.getItem('velodrome-lang') === 'en' ? 'en' : 'nl'; } catch {}
  }
  const t = messages[language];
  const el = (name) => root.querySelector(`[data-${name}]`);
  const status = (value) => { el('status').textContent = value; };
  const error = (value = '') => { el('error').textContent = value; el('error').hidden = !value; };
  let client;
  let session;
  let generation = 0;
  let refreshTimer;
  let refreshing = false;
  const timeline = el('timeline') && mountTimeline(el('timeline'), language, async (active, sharing) => {
    const scope = sharing === 'details' ? detailsScope : sharing ? publicScope : rideScope;
    try { await authorize(active.sub, scope ?? rideScope); }
    catch { if (session === active) error(t.login); }
  }, Boolean(publicScope), Boolean(detailsScope));
  const privateProfile = el('private-profile') && mountPrivateProfile(el('private-profile'), language, async (active) => {
    try {
      const { scope } = await active.getTokenInfo();
      if (session !== active) return;
      const nextScope = hasDetailsGrant(scope) ? detailsScope : hasSharingGrant(scope) ? publicScope : rideScope;
      await authorize(active.sub, nextScope ?? rideScope, language + ':profile');
    } catch { if (session === active) error(t.login); }
  });

  async function authorize(handle, scope, state = language) {
    try { window.localStorage.setItem('velodrome-lang', language); } catch {}
    await client.signInRedirect(handle, { scope, state, ui_locales: language });
  }

  function busy(value) {
    root.querySelector('#account-handle').disabled = value || !client;
    el('signin').disabled = value || !client;
    el('signout').disabled = value;
    el('retry').disabled = value;
  }

  function loggedOut(message = t.ready) {
    window.clearInterval?.(refreshTimer);
    timeline?.clear();
    privateProfile?.clear();
    session = undefined;
    generation++;
    el('login').hidden = false;
    el('profile').hidden = true;
    // Remove personal display data when ending a session, including in other tabs.
    for (const name of ['name', 'handle', 'description', 'did', 'profile-note']) el(name).textContent = '';
    el('avatar').removeAttribute('src');
    el('avatar').hidden = true;
    el('bluesky').removeAttribute('href');
    el('bluesky').hidden = true;
    error();
    status(message);
    busy(false);
  }

  async function refreshPrivate() {
    if (!session || refreshing || document.visibilityState === 'hidden') return;
    refreshing = true;
    try {
      // Do not replace timeline controls while the visitor is using them.
      if (timeline && !el('timeline').contains(document.activeElement)) await timeline.load(session, true);
      await privateProfile?.load(session, true);
    }
    finally { refreshing = false; }
  }
  window.addEventListener?.('online', () => { void refreshPrivate(); });
  window.addEventListener?.('focus', () => { void refreshPrivate(); });
  window.addEventListener?.('pagehide', () => { window.clearInterval?.(refreshTimer); });

  async function showProfile() {
    if (!session) return;
    const active = session;
    const version = ++generation;
    const did = active.sub;
    error();
    el('login').hidden = true;
    el('profile').hidden = false;
    el('name').textContent = did;
    el('did').textContent = did;
    el('handle').textContent = '';
    el('description').textContent = '';
    el('profile-note').textContent = '';
    el('avatar').hidden = true;
    el('avatar-placeholder').hidden = false;
    el('avatar').removeAttribute('src');
    el('bluesky').hidden = true;
    el('retry').hidden = true;
    status(t.loading);
    try {
      const url = new URL('https://public.api.bsky.app/xrpc/app.bsky.actor.getProfile');
      url.searchParams.set('actor', did);
      const response = await fetchProfile(url, { credentials: 'omit', referrerPolicy: 'no-referrer', signal: AbortSignal.timeout(15000) });
      if (version !== generation) return;
      if (!response.ok) {
        const body = await response.json().catch(() => ({}));
        if (version !== generation) return;
        // A missing Bluesky profile is valid for other AT Protocol applications.
        if (response.status === 400 && body.error === 'ProfileNotFound') {
          el('profile-note').textContent = t.noProfile;
          status('');
          return;
        }
        throw new Error('profile_fetch_failed');
      }
      const profile = await response.json();
      if (version !== generation) return;
      if (profile.did !== did) throw new Error('profile_identity_mismatch');
      const text = (value) => typeof value === 'string' ? value : '';
      el('name').textContent = text(profile.displayName) || text(profile.handle) || did;
      el('handle').textContent = profile.handle ? `@${text(profile.handle)}` : '';
      el('description').textContent = text(profile.description);
      const avatar = safeImageUrl(profile.avatar);
      if (avatar) {
        el('avatar').onerror = () => {
          el('avatar').hidden = true;
          el('avatar-placeholder').hidden = false;
        };
        el('avatar').src = avatar;
        el('avatar').hidden = false;
        el('avatar-placeholder').hidden = true;
      }
      el('bluesky').href = `https://bsky.app/profile/${encodeURIComponent(did)}`;
      el('bluesky').hidden = false;
      status('');
    } catch {
      if (version !== generation) return;
      el('profile-note').textContent = t.profileError;
      el('retry').hidden = false;
      status('');
    }
  }

  el('login-form').addEventListener('submit', async (event) => {
    event.preventDefault();
    if (!client || el('signin').disabled) return;
    let handle;
    try { handle = normalizeHandle(root.querySelector('#account-handle').value); }
    catch { error(t.invalid); root.querySelector('#account-handle').focus(); return; }
    error();
    busy(true);
    status(t.redirect);
    try {
      await authorize(handle, rideScope, timeline ? language : language + ':profile');
    } catch {
      busy(false);
      status(t.ready);
      error(t.login);
    }
  });

  el('signout').addEventListener('click', async () => {
    if (!session) return;
    const did = session.sub;
    loggedOut(t.signedOut);
    busy(true);
    try { await client.revoke(did); }
    catch { error(t.revoke); }
    finally { busy(false); }
  });
  el('retry').addEventListener('click', showProfile);

  try {
    client = await createClient({
      onSessionDeleted(sub) {
        if (session?.sub === sub) loggedOut(t.expired);
      },
    });
  } catch (reason) {
    loggedOut();
    error(reason.message === 'unsupported_origin' ? t.unsupported : t.unavailable);
    return;
  }
  try {
    // Exactly one initialization per page load; callbacks are verified by the SDK.
    const result = await client.init();
    if (callback) {
      const returnedState = result?.state;
      const destination = returnedState === 'en:profile' || returnedState === 'nl:profile'
        ? profilePath(returnedState.slice(0, 2))
        : timelinePath(returnedState === 'en' || returnedState === 'nl' ? returnedState : language);
      window.location.replace(destination + (result?.session ? '' : '?login=failed'));
      return;
    }
    if (result?.session) {
      session = result.session;
      busy(false);
      await Promise.all([showProfile(), timeline?.load(session), privateProfile?.load(session)]);
      if (session && (privateProfile || timeline)) refreshTimer = window.setInterval?.(() => { void refreshPrivate(); }, 10000);
    } else {
      loggedOut();
      if (new URL(window.location.href).searchParams.get('login') === 'failed') error(t.login);
    }
  } catch {
    if (callback) {
      window.location.replace(profilePath(language) + '?login=failed');
      return;
    }
    loggedOut();
    error(t.init);
  }
}
