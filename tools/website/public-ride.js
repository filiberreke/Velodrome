export const collection = 'space.for-my.activity';
export const sharingGrant = 'repo:space.for-my.activity?action=create&action=delete';
export const creator = 'https://velodrome.wielerpraat.be/oauth-web-client-metadata.json';
const alphabet = '234567abcdefghijklmnopqrstuvwxyz';
const recordKey = /^[234567a-j][234567a-z]{12}$/;
const missing = new Set(['RecordNotFound', 'RepoNotFound']);
export const publicRideTitles = {race:'Vélodrome · Track race', training:'Vélodrome · Track training'};
export const publicRideVenues = new Map([['gent','Gent'],['roubaix','Roubaix'],['velodrome','Vélodrome']]);

export const eligibleForPublicRide = (ride) => ride.final === true && !ride.demo && !ride.partial &&
  !ride.trainerVirtual && ride.powerSource === 'physical' && ride.powerProvenance === 'measured' &&
  typeof ride.startedAt === 'string' && Number.isFinite(Date.parse(ride.startedAt));

export function hasSharingGrant(scope) {
  const actions = new Set(scope.split(' ').flatMap((token) => {
    const [label, query] = token.split('?');
    return label === 'repo:' + collection ? new URLSearchParams(query).getAll('action') : [];
  }));
  return actions.has('create') && actions.has('delete');
}

export function projectPublicRide(ride, newDate = new Date()) {
  if (!eligibleForPublicRide(ride)) throw new Error('ineligible_ride');
  const publicDate = /^\d{4}-\d{2}-\d{2}/.exec(ride.startedLocal ?? '')?.[0] ??
    new Date(ride.startedAt).toISOString().slice(0, 10);
  const knownDate = Number.isFinite(Date.parse(publicDate)) ? publicDate : new Date(ride.startedAt).toISOString().slice(0, 10);
  const title = publicRideTitles[ride.kind === 'race' ? 'race' : 'training'];
  const record = {
    $type: collection, sport: 'ride', discipline: 'track', environment: 'virtual',
    startedAt: knownDate + 'T12:00:00.000Z', startedAtPrecision: 'day', createdAt: newDate.toISOString(),
    createdWith: {clientId: creator}, title,
  };
  const location = publicRideVenues.get(ride.venue?.venueId);
  if (location) record.location = location;
  if (Number.isSafeInteger(ride.distanceMm) && ride.distanceMm > 0) record.distance = (ride.distanceMm / 1000).toString();
  if (Number.isSafeInteger(ride.durationMs) && ride.durationMs > 0) record.elapsedTime = Math.round(ride.durationMs / 1000);
  const finish = ride.race?.performance?.finishMs;
  if (ride.kind === 'race' && Number.isSafeInteger(finish) && finish > 0) record.officialTimeMs = finish;
  const power = ride.stats?.averagePowerMilliwatts;
  if (Number.isSafeInteger(power) && power > 0) record.metrics = {avgPower: Math.round(power / 1000)};
  return record;
}

export function newPublicRecordKey(now = Date.now(), random = crypto.getRandomValues(new Uint16Array(1))[0]) {
  let bits = BigInt(now) * 1000n << 10n | BigInt(random & 1023);
  let key = '';
  for (let i = 0; i < 13; i++) {
    key = alphabet[Number(bits & 31n)] + key;
    bits >>= 5n;
  }
  return key;
}

function signature(record) {
  return JSON.stringify([record.sport, record.discipline, record.environment, record.startedAt,
    record.startedAtPrecision, record.title, record.location, record.distance, record.elapsedTime,
    record.officialTimeMs, record.metrics?.avgPower]);
}

export function ownKey(did, uri, recordCollection = collection) {
  const prefix = 'at://' + did + '/' + recordCollection + '/';
  const key = typeof uri === 'string' && uri.startsWith(prefix) ? uri.slice(prefix.length) : '';
  return recordKey.test(key) ? key : null;
}

export function ownedExport(record) {
  return record?.$type === collection && record?.createdWith?.clientId === creator &&
    record.sport === 'ride' && record.discipline === 'track' && record.environment === 'virtual';
}

export async function request(session, endpoint, payload, signal, safeMissing = false) {
  const mutation = ['createRecord','putRecord','deleteRecord','applyWrites'].includes(endpoint);
  const service = endpoint === 'getLatestCommit' ? 'sync' : 'repo';
  const url = '/xrpc/com.atproto.' + service + '.' + endpoint + (mutation ? '' : '?' + new URLSearchParams(payload));
  const result = await session.fetchHandler(url, {
    signal, cache: 'no-store', credentials: 'omit', referrerPolicy: 'no-referrer', redirect: 'error',
    ...(mutation && {method:'POST', headers:{'content-type':'application/json'}, body:JSON.stringify(payload)}),
  });
  const reply = await result.json().catch(() => null);
  if (!result.ok) {
    if (safeMissing && missing.has(reply?.error)) return null;
    throw new Error('public_ride_unavailable');
  }
  if (!reply || typeof reply !== 'object') throw new Error('public_ride_unavailable');
  return reply;
}

export async function listPublicRides(session, signal) {
  const seen = new Set();
  const values = [];
  let cursor;
  do {
    const page = await request(session, 'listRecords', {repo:session.sub, collection, limit:100,
      ...(cursor && {cursor})}, signal, true);
    if (!page) break;
    if (!Array.isArray(page.records)) throw new Error('public_ride_unavailable');
    for (const {uri, cid, value} of page.records) {
      const key = ownKey(session.sub, uri);
      if (key && typeof cid === 'string' && ownedExport(value)) values.push({key, uri, cid, value});
    }
    cursor = page.cursor;
    if (cursor && (typeof cursor !== 'string' || seen.has(cursor))) throw new Error('public_ride_unavailable');
    if (cursor) seen.add(cursor);
  } while (cursor);
  return values;
}

export function matchingPublicRides(records, projection) {
  return records.filter(({value}) => signature(value) === signature(projection));
}

export async function publishPublicRide(session, record, key, signal) {
  if (!recordKey.test(key) || !ownedExport(record)) throw new Error('public_ride_unavailable');
  const params = {repo:session.sub, collection, rkey:key};
  const get = () => request(session, 'getRecord', params, signal, true);
  let existing = await get();
  if (!existing) {
    try {
      const created = await request(session, 'createRecord', {...params, record, validate:true}, signal);
      if (ownKey(session.sub, created.uri) === key) return created;
    } catch (error) {
      signal.throwIfAborted();
      existing = await get();
      if (!existing) throw error;
    }
  }
  if (ownKey(session.sub, existing?.uri) !== key || !ownedExport(existing.value) ||
      signature(existing.value) !== signature(record)) throw new Error('public_ride_unavailable');
  return existing;
}

export async function removePublicRide(session, entry, signal, swapCommit) {
  const key = ownKey(session.sub, entry.uri);
  if (key !== entry.key || typeof entry.cid !== 'string' || !ownedExport(entry.value)) {
    throw new Error('public_ride_unavailable');
  }
  const params = {repo:session.sub, collection, rkey:key};
  try {
    await request(session, 'deleteRecord', {...params, swapRecord:entry.cid, ...(swapCommit && {swapCommit})}, signal);
  } catch (error) {
    signal.throwIfAborted();
    if (await request(session, 'getRecord', params, signal, true)) throw error;
  }
}
