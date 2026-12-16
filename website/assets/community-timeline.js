import { detailMetrics } from './ride-detail-labels.js';

const labels = {
  nl: {
    loading:'De openbare ritten worden opgehaald…', empty:'Er zijn nog geen openbare ritten gedeeld.',
    partial:'Sommige providers konden niet worden bereikt. Er kunnen ritten ontbreken.',
    unavailable:'De openbare ritten zijn tijdelijk niet beschikbaar.',
    race:'Wedstrijd', training:'Training', distance:'Afstand', duration:'Duur',
    watts:'Gem. vermogen', finish:'Finishtijd',
  },
  en: {
    loading:'Loading public rides…', empty:'No public rides have been shared yet.',
    partial:'Some providers could not be reached. Some rides may be missing.',
    unavailable:'Public rides are temporarily unavailable.',
    race:'Race', training:'Training', distance:'Distance', duration:'Duration',
    watts:'Avg. power', finish:'Finish time',
  },
};
const venues = new Map([['gent','Gent'], ['roubaix','Roubaix'], ['velodrome','Vélodrome']]);
const pageSize = 24;
const maxAge = 2 * 60 * 60 * 1000;

function duration(seconds) {
  const hours = Math.floor(seconds / 3600);
  const minutes = Math.floor(seconds / 60) % 60;
  const remainder = String(seconds % 60).padStart(2, '0');
  return hours ? `${hours}:${String(minutes).padStart(2, '0')}:${remainder}` : `${minutes}:${remainder}`;
}

export function mountCommunityTimeline(root, { fetchIndex = globalThis.fetch, now = Date.now } = {}) {
  const document = root.ownerDocument;
  const language = document.documentElement.lang === 'nl' ? 'nl' : 'en';
  const t = labels[language];
  const date = new Intl.DateTimeFormat(language, {dateStyle:'long', timeZone:'UTC'});
  const decimal = new Intl.NumberFormat(language, {maximumFractionDigits:2});
  const precision = new Intl.NumberFormat(language, {maximumFractionDigits:3});
  const list = root.querySelector('[data-community-rides]');
  const status = root.querySelector('[data-community-status]');
  const refresh = root.querySelector('[data-community-refresh]');
  const template = root.querySelector('[data-community-card]');
  const more = root.querySelector('[data-community-more]');
  let expiry;
  let rides = [];
  let offset = 0;

  function cardFor(ride) {
    if (!ride || !['race','training'].includes(ride.kind) ||
        typeof ride.date !== 'string' || !/^\d{4}-\d{2}-\d{2}$/.test(ride.date) ||
        !Number.isFinite(Date.parse(ride.date)) || typeof ride.did !== 'string' || !ride.did.startsWith('did:')) return null;
    const card = template.content.firstElementChild.cloneNode(true);
    card.dataset.kind = ride.kind;
    card.querySelector('.ride-kind').textContent = t[ride.kind];
    card.querySelector('h3').textContent = t[ride.kind] + ' · Vélodrome';
    const time = card.querySelector('time');
    time.dateTime = ride.date;
    time.textContent = date.format(new Date(ride.date));
    const venue = venues.get(ride.venue);
    if (venue) {
      const location = card.querySelector('.ride-location');
      location.hidden = false;
      location.textContent = venue;
    }
    const rider = card.querySelector('.community-rider');
    if (typeof ride.handle === 'string' && /^[a-z0-9][a-z0-9.-]{1,252}$/i.test(ride.handle)) {
      const link = document.createElement('a');
      link.href = 'https://bsky.app/profile/' + encodeURIComponent(ride.did);
      link.rel = 'noreferrer';
      link.textContent = '@' + ride.handle;
      rider.append(link);
    } else {
      rider.textContent = ride.did;
    }
    const metrics = card.querySelector('dl');
    for (const [label, value, format, unit] of [
      [t.distance,ride.distanceMm, v => decimal.format(v / 1_000_000),'km'],
      [t.duration,ride.durationSeconds, duration,''],
      [t.watts,ride.averageWatts, v => decimal.format(v),'W'],
      [t.finish,ride.finishMs, v => precision.format(v / 1000),'s'],
    ]) {
      if (!Number.isSafeInteger(value) || value < 0) continue;
      const item = document.createElement('div');
      const name = document.createElement('dt');
      const amount = document.createElement('dd');
      name.textContent = label;
      amount.textContent = format(value) + (unit ? ' ' + unit : '');
      item.append(name, amount);
      metrics.append(item);
    }
    if (ride.details) {
      for (const [label,value] of detailMetrics(ride.details, language)) {
        const item = document.createElement('div');
        const name = document.createElement('dt');
        const amount = document.createElement('dd');
        name.textContent = label;
        amount.textContent = value;
        item.append(name, amount);
        metrics.append(item);
      }
    }
    metrics.hidden = !metrics.children.length;
    return card;
  }

  function appendPage() {
    list.append(...rides.slice(offset, offset + pageSize).map(cardFor).filter(Boolean));
    offset += pageSize;
    more.hidden = offset >= rides.length;
  }

  function clearRides() {
    rides = [];
    offset = 0;
    more.hidden = true;
    list.replaceChildren();
  }

  async function load() {
    clearTimeout(expiry);
    refresh.disabled = true;
    clearRides();
    status.textContent = t.loading;
    try {
      const response = await fetchIndex('/assets/community-rides.json', {
        cache:'no-store', credentials:'omit', mode:'same-origin', signal:AbortSignal.timeout(10_000),
      });
      if (!response.ok) throw new Error('Public ride index unavailable');
      const index = await response.json();
      const age = now() - Date.parse(index.indexedAt);
      if (index.version !== 1 || !['complete','partial'].includes(index.status) || !Array.isArray(index.rides) ||
          !Number.isFinite(age) || age < -60_000 || age >= maxAge) throw new Error('Invalid public ride index');
      rides = index.rides;
      appendPage();
      status.textContent = index.status === 'partial' ? t.partial : list.childElementCount ? '' : t.empty;
      expiry = setTimeout(() => {
        clearRides();
        status.textContent = t.unavailable;
      }, maxAge - age);
      expiry.unref?.();
    } catch {
      status.textContent = t.unavailable;
    } finally { refresh.disabled = false; }
  }

  more.addEventListener('click', appendPage);
  refresh.hidden = false;
  refresh.addEventListener('click', load);
  return load();
}

if (typeof document !== 'undefined') {
  const page = document.querySelector('[data-community]');
  if (page) void mountCommunityTimeline(page);
}
