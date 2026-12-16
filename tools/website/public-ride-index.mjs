import { mkdir, rename, rm, writeFile } from 'node:fs/promises';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { randomUUID } from 'node:crypto';
import { collection, ownKey, ownedExport, publicRideTitles, publicRideVenues } from './public-ride.js';
import { attachedRideDetails, detailsCollection, publicDetailsEntry } from './public-ride-details.js';
import { getPublicJson, publicHostname } from './public-index-http.mjs';

const relay = 'https://relay1.us-east.bsky.network';
const publicAppView = 'https://public.api.bsky.app';
const scans = 8;
const pageWidths = { repositories:1000, records:40 };

export function didDocumentUrl(did) {
  if (typeof did !== 'string' || did.length > 512) return null;
  if (/^did:plc:[2-7a-z]{24}$/.test(did)) return new URL('https://plc.directory/' + did);
  if (!did.startsWith('did:web:')) return null;
  const [host, ...segments] = did.slice(8).split(':');
  if (!publicHostname(host) || segments.some(segment => !/^(?!\.{1,2}$)[a-zA-Z0-9._~-]+$/.test(segment))) {
    return null;
  }
  return new URL('https://' + host + (segments.length ? '/' + segments.join('/') : '/.well-known') + '/did.json');
}

function pdsOrigin(did, document) {
  if (document?.id !== did || !Array.isArray(document.service)) throw new Error('Unexpected DID document');
  const services = document.service.filter((entry) => entry?.id === '#atproto_pds' || entry?.id === did + '#atproto_pds');
  if (services.length !== 1 || services[0].type !== 'AtprotoPersonalDataServer' ||
      typeof services[0].serviceEndpoint !== 'string') throw new Error('Missing PDS');
  const url = new URL(services[0].serviceEndpoint);
  if (url.protocol !== 'https:' || !publicHostname(url.hostname) || url.username || url.password ||
      url.port || url.pathname !== '/' || url.search || url.hash) throw new Error('Invalid PDS origin');
  return url.origin;
}

function xrpc(origin, endpoint, parameters) {
  const url = new URL('/xrpc/' + endpoint, origin);
  url.search = new URLSearchParams(parameters);
  return url;
}

function parsed({ status, body }, notFound = []) {
  if (status === 200 && body && typeof body === 'object') return body;
  if ([400, 404].includes(status) && notFound.includes(body?.error)) return null;
  throw new Error('Public API unavailable');
}

async function* pages(fetchPage, key, max) {
  const seen = new Set();
  let cursor;
  for (let pageIndex = 0; pageIndex < max; pageIndex++) {
    const page = await fetchPage(cursor);
    if (!page) return;
    if (!Array.isArray(page[key])) throw new Error('Invalid public page');
    yield page[key];
    cursor = page.cursor;
    if (cursor === undefined) return;
    if (typeof cursor !== 'string' || !cursor || cursor.length > 4096 || seen.has(cursor)) {
      throw new Error('Invalid pagination cursor');
    }
    seen.add(cursor);
  }
  throw new Error('Public pagination limit exceeded');
}

function integer(value, maximum) {
  return Number.isSafeInteger(value) && value >= 0 && value <= maximum ? value : undefined;
}

function day(value) {
  if (typeof value !== 'string' || !/^\d{4}-\d{2}-\d{2}T12:00:00(?:\.000)?Z$/.test(value) ||
      !Number.isFinite(Date.parse(value)) || new Date(value).toISOString().slice(0, 10) !== value.slice(0, 10)) {
    return undefined;
  }
  return value.slice(0, 10);
}

function rideSummary(row, did, latestDay) {
  const key = ownKey(did, row?.uri);
  const record = row?.value;
  if (!key || !ownedExport(record) || record.startedAtPrecision !== 'day') return;
  const kind = Object.keys(publicRideTitles).find((type) => publicRideTitles[type] === record.title);
  const date = day(record.startedAt);
  if (!kind || !date || date > latestDay) return;
  const venue = [...publicRideVenues].find(([, name]) => name === record.location)?.[0];
  const distance = typeof record.distance === 'string' && /^\d{1,7}(?:\.\d{1,3})?$/.test(record.distance)
    ? integer(Math.round(Number(record.distance) * 1000), 2_000_000_000) : undefined;
  return { uri:row.uri, did, date, kind, venue, distanceMm:distance,
    durationSeconds:integer(record.elapsedTime, 604_800),
    finishMs:kind === 'race' ? integer(record.officialTimeMs, 604_800_000) : undefined,
    averageWatts:integer(record.metrics?.avgPower, 20_000),
  };
}

function compareRides(a, b) {
  const aKey = a.uri.slice(-13);
  const bKey = b.uri.slice(-13);
  return b.date.localeCompare(a.date) || (aKey < bKey ? 1 : aKey > bKey ? -1 : a.uri.localeCompare(b.uri));
}

async function indexRepository(did, latestDay, get, signal) {
  const identity = await get(didDocumentUrl(did), signal);
  if (identity.status === 404 || identity.status === 410) return {rides:[], detailsComplete:true};
  const origin = pdsOrigin(did, parsed(identity));
  const records = pages(async (cursor) => parsed(await get(xrpc(origin, 'com.atproto.repo.listRecords', {
    repo:did, collection, limit:pageWidths.records, ...(cursor && {cursor}),
  }), signal), ['RepoNotFound', 'RepoDeactivated', 'RepoTakendown']), 'records', 250);
  const rides = new Map();
  for await (const batch of records) {
    for (const row of batch) {
      const summary = rideSummary(row, did, latestDay);
      if (summary) rides.set(summary.uri, {summary, cid:row.cid});
    }
  }
  let detailsComplete = true;
  if (rides.size) {
    try {
      const extraPages = pages(async (cursor) => parsed(await get(xrpc(origin, 'com.atproto.repo.listRecords', {
        repo:did, collection:detailsCollection, limit:pageWidths.records, ...(cursor && {cursor}),
      }), signal), ['RepoNotFound', 'RecordNotFound']), 'records', 250);
      const confirmed = new Map();
      for await (const batch of extraPages) {
        for (const row of batch) {
          const entry = publicDetailsEntry(did, row);
          const core = entry && rides.get(entry.subject.uri);
          const details = core && attachedRideDetails(entry, {uri:core.summary.uri, cid:core.cid});
          if (!details) continue;
          const {track, race} = details;
          const projected = {
            ...(track && track.venueId === core.summary.venue && {track}),
            ...(race && core.summary.kind === 'race' && {race}),
          };
          if (Object.keys(projected).length) confirmed.set(core.summary.uri,projected);
        }
      }
      for (const [uri, details] of confirmed) rides.get(uri).summary.details = details;
    } catch {
      detailsComplete = false;
    }
  }
  return {rides:[...rides.values()].map(({summary}) => summary), detailsComplete};
}

async function addPublicHandles(rides, get, signal) {
  const ids = [...new Set(rides.map(({ did }) => did))];
  const handles = new Map();
  for (let i = 0; i < ids.length; i += 25) {
    const batch = ids.slice(i, i + 25);
    try {
      const url = xrpc(publicAppView, 'app.bsky.actor.getProfiles', batch.map(did => ['actors',did]));
      const profile = parsed(await get(url, signal));
      for (const item of profile.profiles ?? []) {
        if (batch.includes(item?.did) && publicHostname(item.handle) && item.handle !== 'handle.invalid') {
          handles.set(item.did, item.handle);
        }
      }
    } catch (error) {
      signal.throwIfAborted();
      // Profiles are optional. A DID attributes rides from any provider.
    }
  }
  return rides.map((ride) => ({...ride, handle:handles.get(ride.did)}));
}

export async function buildPublicRideIndex({ get = getPublicJson, now = new Date(), signal = AbortSignal.timeout(180_000) } = {}) {
  const indexedAt = now.toISOString();
  const repositories = new Set();
  let discoveryIncomplete = false;
  try {
    const repoPages = pages(async (cursor) => parsed(await get(xrpc(relay, 'com.atproto.sync.listReposByCollection', {
      collection, limit:pageWidths.repositories, ...(cursor && {cursor}),
    }), signal)), 'repos', 20);
    for await (const batch of repoPages) {
      for (const row of batch) if (didDocumentUrl(row?.did)) repositories.add(row.did);
    }
  } catch {
    discoveryIncomplete = true;
  }
  if (discoveryIncomplete && repositories.size === 0) return { version:1, indexedAt, status:'unavailable', rides:[] };

  const upcoming = repositories.values();
  const summaries = new Map();
  const latestDay = new Date(now.getTime() + 86_400_000).toISOString().slice(0, 10);
  let completed = 0;
  let detailsIncomplete = false;
  async function scan() {
    for (const did of upcoming) {
      if (signal.aborted) break;
      try {
        const indexed = await indexRepository(did, latestDay, get, signal);
        for (const ride of indexed.rides) summaries.set(ride.uri, ride);
        detailsIncomplete ||= !indexed.detailsComplete;
        completed++;
      } catch {
        // Publish only summaries from repositories we could reconcile this run.
      }
    }
  }
  await Promise.all(Array.from({ length:scans }, scan));
  let rides = [...summaries.values()].sort(compareRides);
  if (!signal.aborted && rides.length) {
    try { rides = await addPublicHandles(rides, get, signal); }
    catch (error) { if (!signal.aborted) throw error; }
  }
  const status = repositories.size > 0 && completed === 0 ? 'unavailable'
    : discoveryIncomplete || detailsIncomplete || completed < repositories.size ? 'partial' : 'complete';
  return { version:1, indexedAt, status, rides };
}

async function writeIndex(output) {
  const result = await buildPublicRideIndex();
  await mkdir(path.dirname(output), { recursive:true });
  const temporary = output + '.' + randomUUID() + '.tmp';
  try {
    await writeFile(temporary, JSON.stringify(result) + '\n', { flag:'wx' });
    await rename(temporary, output);
  } finally { await rm(temporary, { force:true }); }
  console.log(`Public ride index ${result.status}, ${result.rides.length} rides`);
  if (result.status !== 'complete') console.warn('::warning::Public ride index could not confirm all participating repositories.');
}

if (process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  const output = process.argv[2] ?? fileURLToPath(new URL('../../website/assets/community-rides.json', import.meta.url));
  await writeIndex(output);
}
