import { fetchPrivateRides } from './ride-data.js';
import { eligibleForPublicRide, hasSharingGrant, listPublicRides, matchingPublicRides,
  newPublicRecordKey, projectPublicRide, publishPublicRide, removePublicRide } from './public-ride.js';

import { attachedRideDetails, hasDetailsGrant, listPublicRideDetails, projectRideDetails, publishRideDetails,
  removeRideDetails, withdrawPublishedRide } from './public-ride-details.js';
import { detailMetrics } from '../../website/assets/ride-detail-labels.js';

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
    position: 'Klassering', participants: 'Deelnemers', finish: 'Finishtijd', share: 'Deel openbaar', shared: 'Openbaar gedeeld',
    permission: 'Sta openbaar delen toe', publicRides: 'Je openbare ritten', remove: 'Verwijder openbare rit',
    shareRace: 'Deel met wedstrijduitslag', shareTrack: 'Deel met baangegevens', editDetails: 'Deel gegevens opnieuw',
    removeDetails: 'Trek extra gegevens in', orphanDetails: 'Extra gegevens van een verwijderde rit',
    revokeDetails: 'Wil je deze extra gegevens openbaar intrekken?',
    publicError: 'De openbare ritten konden niet worden bijgewerkt. Vernieuw de lijst en probeer opnieuw.',
    approve: 'Deze samenvatting verschijnt in de openbare pelotontijdlijn. Iedereen kan de gegevens zien en bewaren. Wil je deze rit delen?',
    revoke: 'Wil je deze openbare rit verwijderen? Kopieën die anderen al bewaarden, blijven bij hen.',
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
    position: 'Placing', participants: 'Participants', finish: 'Finish time', share: 'Share publicly', shared: 'Shared publicly',
    permission: 'Allow public sharing', publicRides: 'Your public rides', remove: 'Remove public ride',
    shareRace: 'Share with race result', shareTrack: 'Share with track details', editDetails: 'Share details again',
    removeDetails: 'Withdraw shared details', orphanDetails: 'Details from a removed ride',
    revokeDetails: 'Withdraw these extra details from the public record?',
    publicError: 'The public rides could not be updated. Refresh the list and try again.',
    approve: 'This summary will appear on the public community timeline. Anyone can see and keep these details. Share this ride?',
    revoke: 'Remove this public ride? Copies already saved by others will stay with them.',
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

export function mountTimeline(root, language, authorize, publicSharing = false, detailsSharing = false) {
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
  const precise = new Intl.NumberFormat(language, {maximumFractionDigits: 3});
  const publicSection = document.createElement('section');
  publicSection.hidden = true;
  root.append(publicSection);
  const publicStatus = document.createElement('p');
  publicStatus.role = 'status';
  root.append(publicStatus);
  const browser = document.defaultView;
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

  function renderRide(ride, exports) {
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
      [t.position, ride.race?.performance?.rank, (v) => integer.format(v), ''],
      [t.participants, ride.race?.category?.participants, (v) => integer.format(v), ''],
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
    if (exports.enabled && eligibleForPublicRide(ride)) {
      const projection = projectPublicRide(ride);
      const matching = matchingPublicRides(exports.shared, projection);
      const exported = matching.length > 0;
      const button = actionButton(exported ? t.shared : t.share, () => share(ride, button));
      button.disabled = exported;
      const actions = document.createElement('div');
      actions.className = 'actions';
      actions.append(button);
      const details = projectRideDetails(ride);
      if (detailsSharing && Object.keys(details).length) {
        const attached = matching.some(core => attachedRideDetails(exports.details?.get(core.key), core));
        const extra = actionButton(attached ? t.editDetails : details.race ? t.shareRace : t.shareTrack, () => {
          if (!exports.canShareDetails) return authorize(active, 'details');
          return share(ride, extra, details);
        });
        actions.append(extra);
      }
      card.append(actions);
    }
    return card;
  }

  function actionButton(label, action) {
    const button = document.createElement('button');
    button.type = 'button';
    button.textContent = label;
    button.addEventListener('click', action);
    return button;
  }

  function preview(record) {
    return [record.title, record.startedAt.slice(0, 10), record.location,
      record.distance && t.distance + ' ' + precise.format(Number(record.distance)) + ' m',
      record.elapsedTime && t.duration + ' ' + duration(record.elapsedTime * 1000),
      record.officialTimeMs && t.finish + ' ' + precise.format(record.officialTimeMs / 1000) + ' s',
      record.metrics?.avgPower && t.power + ' ' + record.metrics.avgPower + ' W'].filter(Boolean).join(' · ');
  }

  function detailsPreview(details) {
    return detailMetrics(details, language).map(([name,value]) => name + ' · ' + value).join('\n');
  }

  async function share(ride, button, details) {
    const session = active;
    const source = controller;
    if (!session || !source) return;
    const projection = projectPublicRide(ride);
    const description = details ? preview(projection) + '\n' + detailsPreview(details) : preview(projection);
    if (!browser.confirm(t.approve + '\n\n' + description)) return;
    button.disabled = true;
    const signal = AbortSignal.any([source.signal, AbortSignal.timeout(15000)]);
    try {
      const current = await listPublicRides(session, signal);
      const matching = matchingPublicRides(current, projection);
      const storageKey = 'velodrome-public-ride/' + session.sub + '/' + ride.id;
      let core = matching[0];
      if (details && matching.length > 1) {
        core = matching.find(item => item.key === browser.localStorage.getItem(storageKey));
        if (!core) throw new Error('public_ride_unavailable');
      }
      if (!core) {
        const key = browser.localStorage.getItem(storageKey) ?? newPublicRecordKey();
        browser.localStorage.setItem(storageKey, key);
        core = await publishPublicRide(session, projection, key, signal);
      }
      if (details) await publishRideDetails(session, core, details, signal);
      if (!source.signal.aborted && active === session) await load(session);
    } catch {
      if (!source.signal.aborted && active === session) {
        publicStatus.textContent = t.publicError;
        button.disabled = false;
      }
    }
  }

  function publicControls(session, {shared, enabled, details, canShareDetails}, hasEligible) {
    publicSection.replaceChildren();
    publicSection.hidden = !enabled && !hasEligible;
    if (!enabled) {
      if (hasEligible) publicSection.append(actionButton(t.permission, () => authorize(session, true)));
      return;
    }
    const orphans = new Map(details ?? []);
    if (!shared.length && !orphans.size) {
      publicSection.hidden = true;
      return;
    }
    const heading = document.createElement('h3');
    heading.textContent = t.publicRides;
    const rows = document.createElement('ul');
    publicSection.append(heading, rows);

    function addRow(core, extra) {
      const row = document.createElement('li');
      const detail = document.createElement('p');
      const record = core ? attachedRideDetails(extra, core) : extra.details;
      const suffix = record ? detailsPreview(record).split('\n').join(' · ') : '';
      detail.textContent = [core ? preview(core.value) : t.orphanDetails, suffix].filter(Boolean).join(' · ');
      row.append(detail);
      function removeButton(label, confirmText, removeCore) {
        return actionButton(label, async (event) => {
          const source = controller;
          if (!source || active !== session) return;
          if (extra && !canShareDetails) {
            await authorize(session, 'details');
            return;
          }
          if (!browser.confirm(confirmText)) return;
          event.currentTarget.disabled = true;
          try {
            const signal = AbortSignal.any([source.signal, AbortSignal.timeout(15000)]);
            if (removeCore) {
              if (detailsSharing) await withdrawPublishedRide(session, core, signal);
              else await removePublicRide(session, core, signal);
              try {
                const storage = browser.localStorage;
                const prefix = 'velodrome-public-ride/' + session.sub + '/';
                for (let i = storage.length - 1; i >= 0; i--) {
                  const key = storage.key(i);
                  if (key?.startsWith(prefix) && storage.getItem(key) === core.key) storage.removeItem(key);
                }
              } catch {}
            } else {
              await removeRideDetails(session, extra, signal);
            }
            if (!source.signal.aborted && active === session) await load(session);
          } catch {
            if (!source.signal.aborted && active === session) await load(session);
            if (active === session) publicStatus.textContent = t.publicError;
          }
        });
      }
      // A failed read of the extension leaves its existence uncertain. Withdraw
      // the extension first so removing a ride cannot strand published details.
      if (core && (!detailsSharing || details)) row.append(removeButton(t.remove, t.revoke, true));
      if (extra) row.append(removeButton(t.removeDetails, t.revokeDetails, false));
      rows.append(row);
    }

    for (const core of shared) {
      addRow(core, orphans.get(core.key));
      orphans.delete(core.key);
    }
    for (const extra of orphans.values()) addRow(null, extra);
  }

  async function load(session, quiet = false) {
    controller?.abort();
    active = session;
    const request = new AbortController();
    controller = request;
    root.hidden = false;
    if (!quiet) {
      list.replaceChildren();
      toolbar.hidden = true;
      sampleNotice.hidden = true;
      access.hidden = true;
      noMatches.hidden = true;
      status.textContent = t.loading;
      publicSection.hidden = true;
      publicSection.replaceChildren();
      publicStatus.textContent = '';
    }
    refresh.disabled = true;
    const privateRides = fetchPrivateRides(session, AbortSignal.any([request.signal, AbortSignal.timeout(15000)]));
    const exports = publicSharing ? (async () => {
      const info = await session.getTokenInfo();
      if (!hasSharingGrant(info.scope)) return {enabled:false, shared:[]};
      const signal = AbortSignal.any([request.signal, AbortSignal.timeout(15000)]);
      const shared = await listPublicRides(session, signal);
      const canShareDetails = detailsSharing && hasDetailsGrant(info.scope);
      const details = detailsSharing ? await listPublicRideDetails(session, signal).catch(() => null) : new Map();
      return {enabled:true, shared, details, canShareDetails};
    })() : Promise.resolve({enabled:false, shared:[]});
    const [privateResult, publicResult] = await Promise.allSettled([privateRides,exports]);
    if (request.signal.aborted) return;
    if (publicSharing && publicResult.status === 'fulfilled') {
      const eligible = privateResult.status === 'fulfilled' && privateResult.value.some(eligibleForPublicRide);
      publicControls(session, publicResult.value, eligible);
      if (detailsSharing && publicResult.value.enabled && !publicResult.value.details) publicStatus.textContent = t.publicError;
    } else if (publicResult.status === 'rejected') {
      publicStatus.textContent = t.publicError;
    }
    if (privateResult.status === 'fulfilled') {
      const rides = privateResult.value;
      const exports = publicResult.value ?? {shared:[], enabled:false};
      if (rides.length) list.replaceChildren(...rides.map((ride) => renderRide(ride, exports)));
      else list.replaceChildren(sample.content.cloneNode(true));
      status.textContent = rides.length ? '' : t.empty;
      sampleNotice.hidden = Boolean(rides.length);
      toolbar.hidden = false;
      update();
    } else {
      const code = privateResult.reason?.message;
      status.textContent = ['ride_permission', 'spaces_unsupported', 'unsafe_space'].includes(code) ? t[code] : t.unavailable;
      access.hidden = code !== 'ride_permission';
    }
    refresh.disabled = false;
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
      publicSection.hidden = true;
      publicSection.replaceChildren();
      publicStatus.textContent = '';
      root.hidden = true;
    },
  };
}
