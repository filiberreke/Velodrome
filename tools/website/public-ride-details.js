import { collection, eligibleForPublicRide, ownKey, ownedExport, publicRideTitles, publicRideVenues, removePublicRide, request } from './public-ride.js';

export const detailsCollection = 'be.wielerpraat.velodrome.public.rideDetails';
export const detailsGrant = 'repo:' + detailsCollection + '?action=create&action=update&action=delete';

const disciplines = new Set(['scratch','points','elimination','keirin','individualPursuit',
  'teamPursuit','madison','timeTrial','tempo','flyingLap','h2hSprint','flying200']);

export function hasDetailsGrant(scope) {
  const actions = new Set(scope.split(' ').flatMap((token) => {
    const [label, query] = token.split('?');
    return label === 'repo:' + detailsCollection ? new URLSearchParams(query).getAll('action') : [];
  }));
  return ['create','update','delete'].every(action => actions.has(action));
}

function integer(value, low, high) {
  return Number.isSafeInteger(value) && value >= low && value <= high ? value : undefined;
}

// This allowlist is used both when publishing and when reading someone else's public data.
export function readRideDetails(details, includeRace = true) {
  const value = {};
  const venueId = details?.track?.venueId;
  const lapLengthMm = integer(details?.track?.lapLengthMm, 1, 10_000_000);
  if (publicRideVenues.has(venueId) && lapLengthMm !== undefined) value.track = { venueId, lapLengthMm };

  const race = details?.race;
  if (includeRace && disciplines.has(race?.discipline)) {
    const participants = integer(race.participants, 1, 128);
    const rank = integer(race.rank, 1, participants ?? 128);
    const points = integer(race.points, -100_000, 100_000);
    value.race = { discipline:race.discipline, ...(rank !== undefined && {rank}),
      ...(participants !== undefined && {participants}), ...(points !== undefined && {points}) };
    const omnium = race.omnium;
    const omniumParticipants = integer(omnium?.participants, 8, 24);
    const omniumRank = integer(omnium?.rank, 1, omniumParticipants ?? 24);
    const omniumPoints = integer(omnium?.points, -100_000, 100_000);
    const completedEvents = integer(omnium?.completedEvents, 1, 4);
    if ([omniumParticipants,omniumRank,omniumPoints,completedEvents].every(entry => entry !== undefined)) {
      value.race.omnium = {rank:omniumRank, participants:omniumParticipants, points:omniumPoints, completedEvents};
    }
  }
  return value;
}

export function projectRideDetails(ride) {
  if (!eligibleForPublicRide(ride)) return {};
  const category = ride.race?.category;
  const performance = ride.race?.performance;
  return readRideDetails({
    track:ride.venue,
    race:ride.kind === 'race' && {
      discipline:category?.discipline, participants:category?.participants,
      rank:performance?.rank, points:performance?.points,
      omnium:category?.omniumStage === true ? ride.race.omniumStanding : undefined,
    },
  });
}

export function publicDetailsEntry(did, entry) {
  const key = ownKey(did, entry?.uri, detailsCollection);
  if (!key || typeof entry.cid !== 'string' || entry.value?.$type !== detailsCollection ||
      entry.value.subject?.uri !== `at://${did}/${collection}/${key}` ||
      typeof entry.value.subject.cid !== 'string') return null;
  return {key, uri:entry.uri, cid:entry.cid, subject:entry.value.subject, details:readRideDetails(entry.value)};
}

export function attachedRideDetails(entry, core) {
  return entry && entry.subject.uri === core.uri && entry.subject.cid === core.cid ? entry.details : undefined;
}

export async function listPublicRideDetails(session, signal) {
  const values = new Map();
  const seen = new Set();
  let cursor;
  do {
    const page = await request(session, 'listRecords', {repo:session.sub, collection:detailsCollection,
      limit:100, ...(cursor && {cursor})}, signal, true);
    if (!page) break;
    if (!Array.isArray(page.records)) throw new Error('public_ride_unavailable');
    for (const row of page.records) {
      const entry = publicDetailsEntry(session.sub, row);
      if (entry) values.set(entry.key, entry);
    }
    cursor = page.cursor;
    if (cursor && (typeof cursor !== 'string' || seen.has(cursor))) throw new Error('public_ride_unavailable');
    if (cursor) seen.add(cursor);
  } while (cursor);
  return values;
}

async function latestCommit(session, signal) {
  const {cid} = await request(session, 'getLatestCommit', {did:session.sub}, signal);
  if (typeof cid !== 'string' || !cid) throw new Error('public_ride_unavailable');
  return cid;
}

export async function publishRideDetails(session, core, details, signal) {
  const key = ownKey(session.sub, core?.uri);
  if (!key || typeof core.cid !== 'string') throw new Error('public_ride_unavailable');
  const swapCommit = await latestCommit(session, signal);
  const currentCore = await request(session, 'getRecord', {repo:session.sub, collection, rkey:key}, signal);
  if (currentCore.uri !== core.uri || currentCore.cid !== core.cid || !ownedExport(currentCore.value)) {
    throw new Error('public_ride_unavailable');
  }
  const selection = readRideDetails(details, currentCore.value.title === publicRideTitles.race);
  if (!Object.keys(selection).length) throw new Error('public_ride_unavailable');
  const params = {repo:session.sub, collection:detailsCollection, rkey:key};
  const get = () => request(session, 'getRecord', params, signal, true);
  const existing = await get();
  const previous = publicDetailsEntry(session.sub, existing);
  if (existing && !previous) throw new Error('public_ride_unavailable');

  const matches = (entry) => JSON.stringify(attachedRideDetails(entry, core)) === JSON.stringify(selection);
  if (previous && matches(previous)) return;
  const record = {$type:detailsCollection, subject:{uri:core.uri, cid:core.cid}, ...selection};
  try {
    // When the provider can resolve this Lexicon it validates the record. The
    // client uses a fixed allowlist while the new schema is still unpublished.
    await request(session, previous ? 'putRecord' : 'createRecord', {
      ...params, record, swapCommit, ...(previous && {swapRecord:previous.cid}),
    }, signal);
  } catch (error) {
    signal.throwIfAborted();
    if (!matches(publicDetailsEntry(session.sub, await get()))) throw error;
  }
}

export async function removeRideDetails(session, entry, signal) {
  const key = ownKey(session.sub, entry?.uri, detailsCollection);
  if (!key || key !== entry.key || typeof entry.cid !== 'string') throw new Error('public_ride_unavailable');
  const params = {repo:session.sub, collection:detailsCollection, rkey:key};
  try {
    await request(session, 'deleteRecord', {...params, swapRecord:entry.cid}, signal);
  } catch (error) {
    signal.throwIfAborted();
    if (await request(session, 'getRecord', params, signal, true)) throw error;
  }
}


export async function withdrawPublishedRide(session, core, signal) {
  const key = ownKey(session.sub, core?.uri);
  if (!key || key !== core.key || !ownedExport(core.value)) throw new Error('public_ride_unavailable');
  const swapCommit = await latestCommit(session, signal);
  const pair = {repo:session.sub, collection:detailsCollection, rkey:key};
  const rawDetails = await request(session, 'getRecord', pair, signal, true);
  if (!rawDetails) return removePublicRide(session, core, signal, swapCommit);
  if (!publicDetailsEntry(session.sub, rawDetails)) throw new Error('public_ride_unavailable');

  const source = {...pair, collection};
  const current = await request(session, 'getRecord', source, signal, true);
  if (current && (current.uri !== core.uri || current.cid !== core.cid)) throw new Error('public_ride_unavailable');
  const writes = (current ? [detailsCollection, collection] : [detailsCollection]).map(recordCollection => ({
    $type:'com.atproto.repo.applyWrites#delete', collection:recordCollection, rkey:key,
  }));
  try {
    await request(session, 'applyWrites', {repo:session.sub, swapCommit, writes}, signal);
  } catch (error) {
    signal.throwIfAborted();
    if (await request(session, 'getRecord', source, signal, true) ||
        await request(session, 'getRecord', pair, signal, true)) throw error;
  }
}
