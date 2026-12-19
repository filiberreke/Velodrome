export function normalizeHandle(value) {
  const handle = value.trim().replace(/^@/, '').toLowerCase();
  if (handle.length > 253 || !/^(?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z](?:[a-z0-9-]{0,61}[a-z0-9])?$/.test(handle)) {
    throw new Error('invalid_handle');
  }
  return handle;
}

export function profilePath(language) {
  return language === 'en' ? '/en/profile/' : '/nl/profiel/';
}

export function safeImageUrl(value) {
  try {
    const url = new URL(value);
    return url.protocol === 'https:' && !url.username && !url.password ? url.href : null;
  } catch {
    return null;
  }
}

export function loopbackClientId(location, scope = 'atproto') {
  if (!['localhost', '127.0.0.1', '[::1]'].includes(location.hostname)) return null;
  const origin = location.origin.replace('://localhost', '://127.0.0.1');
  const params = new URLSearchParams({ redirect_uri: `${origin}/auth/callback/`, scope });
  return `http://localhost?${params}`;
}

export function timelinePath(language) {
  return language === "en" ? "/en/timeline/" : "/nl/tijdlijn/";
}
