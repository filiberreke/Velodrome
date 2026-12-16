const namespace = 'be.wielerpraat.velodrome';
const spaces = [namespace, namespace + '.temp'];
const rideId = /^v-[a-f0-9]{64}$/;
const rideKinds = new Set(['race', 'derny', 'madison', 'freeRide', 'takeLap', 'flyingStart', 'ftpTest', 'ergWorkout']);
const personalPolicy = 'com.atproto.personalspace.policy';

export function readableSpaces(scope, did, collections = []) {
  const grants = scope.split(' ');
  return spaces.filter((ns) => grants.some((grant) => {
    const [type, query] = grant.split('?');
    if (type !== `space:${ns}.space.personal`) return false;
    const params = new URLSearchParams(query);
    const authority = params.get('authority') ?? 'self';
    const granted = params.getAll('collection');
    return (authority === 'self' || authority === did) && params.get('skey') === 'self'
      && (!granted.length || collections.every((name) => granted.includes(ns + '.' + name)))
      && params.getAll('action').some((action) => action === 'read_self' || action === 'read');
  }));
}

export function spaceRequest(session, method, params, signal) {
  return session.fetchHandler(`/xrpc/com.atproto.space.${method}?${new URLSearchParams(params)}`, {
    signal, cache: 'no-store', credentials: 'omit', referrerPolicy: 'no-referrer', redirect: 'error',
  });
}

export async function request(session, method, params, signal, missing = []) {
  const response = await spaceRequest(session, method, params, signal);
  const result = await response.json().catch(() => null);
  if (!response.ok) {
    if (missing.includes(result?.error) && (response.status === 400 || response.status === 404)) return null;
    if (response.status === 401 || response.status === 403 || result?.error === 'InsufficientScope') {
      throw new Error('ride_permission');
    }
    if (response.status === 404 || response.status === 501 || result?.error === 'MethodNotFound') {
      throw new Error('spaces_unsupported');
    }
    throw new Error('rides_unavailable');
  }
  if (!result || typeof result !== 'object') throw new Error('rides_unavailable');
  return result;
}

export async function* records(session, space, collection, signal, missing, keyPattern = rideId) {
  const seen = new Set();
  let cursor;
  do {
    const page = await request(session, 'listRecords', {
      space, repo: session.sub, collection, limit: 100, ...(cursor && { cursor }),
    }, signal, missing);
    if (!page) return;
    if (!Array.isArray(page.records)) throw new Error('rides_unavailable');
    for (const row of page.records) {
      if (row?.collection === collection && row.rkey === row.value?.id && keyPattern.test(row.rkey)
          && row.value.$type === collection) yield row.value;
    }
    cursor = page.cursor;
    if (cursor !== undefined && (typeof cursor !== 'string' || seen.has(cursor))) throw new Error('rides_unavailable');
    if (cursor) seen.add(cursor);
  } while (cursor);
}

export async function personalSpace(session, ns, signal) {
  const type = ns + '.space.personal';
  const space = `at:space/${session.sub}/${type}/self`;
  const result = await request(session, 'getSpace', { space }, signal, ['SpaceNotFound']);
  if (!result) return null;
  if (result.space !== space || result.policy?.$type !== personalPolicy) throw new Error('unsafe_space');
  return space;
}

async function fromSpace(session, ns, signal) {
  const space = await personalSpace(session, ns, signal);
  if (!space) return { rides: [], deleted: new Set() };

  const collection = ns + '.activity.ride';
  const rides = [];
  for await (const ride of records(session, space, collection, signal, ['RepoNotFound'])) {
    if (ride.final === true && ride.demo !== true && rideKinds.has(ride.kind)) rides.push(ride);
  }
  const deleted = new Set();
  for await (const marker of records(session, space, ns + '.sync.tombstone', signal, rides.length ? [] : ['RepoNotFound'])) {
    if (marker.collection === collection && rideId.test(marker.recordKey)) deleted.add(marker.recordKey);
  }
  return { rides, deleted };
}

export async function fetchPrivateRides(session, signal) {
  const { scope } = await session.getTokenInfo();
  signal.throwIfAborted();
  const allowed = readableSpaces(scope, session.sub);
  if (!allowed.length) throw new Error('ride_permission');

  const results = await Promise.all(allowed.map((ns) => fromSpace(session, ns, signal)));
  const deleted = new Set(results.flatMap((result) => [...result.deleted]));
  const byId = new Map();
  for (const { rides } of results) {
    for (const ride of rides) {
      if (!deleted.has(ride.id) && !byId.has(ride.id)) byId.set(ride.id, ride);
    }
  }
  return [...byId.values()];
}
