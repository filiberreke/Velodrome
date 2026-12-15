import { fetchPrivateRides } from './ride-data.js';

const labels = {
  nl: {
    loading: 'Je ritten worden opgehaald…', empty: 'Er staan nog geen ritten in je privéruimte.',
    filtered: 'Er zijn geen ritten voor dit filter.',
    ride_permission: 'Geef de website leestoegang tot je Vélodrome-privéruimte om je ritten te bekijken.',
    spaces_unsupported: 'Je accountprovider ondersteunt deze privéruimte nog niet.',
    unsafe_space: 'Het persoonlijke toegangsbeleid van je privéruimte kon niet worden bevestigd.',
    unavailable: 'Je ritten konden niet worden opgehaald. Probeer opnieuw.',
    race: 'Wedstrijd', training: 'Training', distance: 'Afstand', duration: 'Duur',
    power: 'Gem. vermogen', heart: 'Gem. hartslag', unknownDate: 'Datum onbekend',
    simulated: 'Gem. gesimuleerd vermogen', mixed: 'Gem. gemengd vermogen', unknown: 'Gem. vermogen (bron onbekend)',
  },
  en: {
    loading: 'Loading your rides…', empty: 'There are no rides in your Personal Space yet.',
    filtered: 'There are no rides matching this filter.',
    ride_permission: 'Grant the website read access to your Vélodrome Personal Space to view your rides.',
    spaces_unsupported: 'Your account provider does not yet support this Personal Space.',
    unsafe_space: 'The personal access policy of your Space could not be verified.',
    unavailable: 'Your rides could not be loaded. Try again.',
    race: 'Race', training: 'Training', distance: 'Distance', duration: 'Duration',
    power: 'Avg. power', heart: 'Avg. heart rate', unknownDate: 'Unknown date',
    simulated: 'Avg. simulated power', mixed: 'Avg. mixed power', unknown: 'Avg. power (source unknown)',
  },
};

const venues = {
  gent: { name: 'Gent', image: 'gent' },
  roubaix: { name: 'Roubaix', image: 'roubaix' },
  velodrome: { name: 'Vélodrome' },
};

function duration(milliseconds) {
  const total = Math.round(milliseconds / 1000);
  const hours = Math.floor(total / 3600);
  const minutes = Math.floor(total / 60) % 60;
  const seconds = String(total % 60).padStart(2, '0');
  return hours ? `${hours}:${String(minutes).padStart(2, '0')}:${seconds}` : `${minutes}:${seconds}`;
}

export function mountTimeline(root, language, authorize) {
  const document = root.ownerDocument;
  const el = (name) => root.querySelector(`[data-${name}]`);
  const list = el('ride-list');
  const template = el('ride-template');
  const sample = el('ride-samples');
  const sampleNotice = el('ride-sample-notice');
  const toolbar = el('ride-toolbar');
  const filter = el('ride-filter');
  const sort = el('ride-sort');
  const status = el('ride-status');
  const refresh = el('ride-refresh');
  const access = el('ride-access');
  const noMatches = el('ride-filter-empty');
  const t = labels[language];
  const date = new Intl.DateTimeFormat(language, { dateStyle: 'medium', timeStyle: 'short' });
  const decimal = new Intl.NumberFormat(language, { maximumFractionDigits: 2 });
  const integer = new Intl.NumberFormat(language, { maximumFractionDigits: 0 });
  let active;
  let controller;

  function update() {
    const cards = [...list.children];
    cards.sort((a, b) => {
      const first = Date.parse(a.dataset.started);
      const second = Date.parse(b.dataset.started);
      if (Number.isNaN(first)) return Number.isNaN(second) ? 0 : 1;
      if (Number.isNaN(second)) return -1;
      return sort.value === 'oldest' ? first - second : second - first;
    });
    let count = 0;
    for (const card of cards) {
      card.hidden = filter.value !== 'all' && card.dataset.kind !== filter.value;
      if (!card.hidden) count++;
      list.append(card);
    }
    noMatches.hidden = cards.length === 0 || count > 0;
    noMatches.textContent = t.filtered;
  }

  function renderRide(ride) {
    const card = template.content.firstElementChild.cloneNode(true);
    const category = ride.kind === 'race' ? 'race' : 'training';
    const started = [ride.startedAt, ride.endedAt].find((value) => typeof value === 'string' && Number.isFinite(Date.parse(value)));
    card.dataset.kind = category;
    card.dataset.started = started ?? '';
    card.querySelector('[data-card-kind]').textContent = t[category];
    card.querySelector('h3').textContent = typeof ride.title === 'string' && ride.title.trim() ? ride.title : t[category];
    const time = card.querySelector('time');
    if (started) {
      time.dateTime = started;
      time.textContent = date.format(new Date(started));
    } else {
      time.replaceWith(t.unknownDate);
    }
    const venue = Object.hasOwn(venues, ride.venue?.venueId) && venues[ride.venue.venueId];
    if (venue) {
      const location = card.querySelector('.ride-location');
      location.hidden = false;
      location.textContent = venue.name;
      if (venue.image) {
        const image = card.querySelector('.ride-venue');
        image.src = `/assets/img/venues/${venue.image}.jpg`;
        image.alt = venue.name;
        image.hidden = false;
      }
    }
    const metrics = card.querySelector('dl');
    const stats = ride.stats;
    const powerLabel = ride.powerProvenance === 'measured' ? t.power
      : ['simulated', 'mixed'].includes(ride.powerProvenance) ? t[ride.powerProvenance] : t.unknown;
    for (const [label, value, format, unit] of [
      [t.distance, ride.distanceMm, (v) => decimal.format(v / 1_000_000), 'km'],
      [t.duration, ride.durationMs, duration, ''],
      [powerLabel, stats?.averagePowerMilliwatts, (v) => integer.format(v / 1000), 'W'],
      [t.heart, stats?.averageHeartRateMilliBpm, (v) => integer.format(v / 1000), 'bpm'],
    ]) {
      if (!Number.isSafeInteger(value) || value < 0) continue;
      const row = document.createElement('div');
      const name = document.createElement('dt');
      const amount = document.createElement('dd');
      const suffix = document.createElement('span');
      name.textContent = label;
      amount.textContent = format(value);
      suffix.textContent = unit;
      if (unit) amount.append(' ', suffix);
      row.append(name, amount);
      metrics.append(row);
    }
    metrics.hidden = !metrics.children.length;
    return card;
  }

  async function load(session) {
    controller?.abort();
    active = session;
    const request = new AbortController();
    controller = request;
    root.hidden = false;
    list.replaceChildren();
    toolbar.hidden = true;
    sampleNotice.hidden = true;
    access.hidden = true;
    refresh.disabled = true;
    noMatches.hidden = true;
    status.textContent = t.loading;
    try {
      const rides = await fetchPrivateRides(session, AbortSignal.any([request.signal, AbortSignal.timeout(15000)]));
      if (request.signal.aborted) return;
      if (rides.length) list.replaceChildren(...rides.map(renderRide));
      else list.replaceChildren(sample.content.cloneNode(true));
      status.textContent = rides.length ? '' : t.empty;
      sampleNotice.hidden = Boolean(rides.length);
      toolbar.hidden = false;
      update();
    } catch (error) {
      if (request.signal.aborted) return;
      const code = error?.message;
      status.textContent = ['ride_permission', 'spaces_unsupported', 'unsafe_space'].includes(code) ? t[code] : t.unavailable;
      access.hidden = error?.message !== 'ride_permission';
    } finally {
      if (!request.signal.aborted) refresh.disabled = false;
    }
  }

  filter.addEventListener('change', update);
  sort.addEventListener('change', update);
  refresh.addEventListener('click', () => { if (active) void load(active); });
  access.addEventListener('click', () => { if (active) void authorize(active); });

  return {
    load,
    clear() {
      controller?.abort();
      active = undefined;
      list.replaceChildren();
      root.hidden = true;
    },
  };
}
