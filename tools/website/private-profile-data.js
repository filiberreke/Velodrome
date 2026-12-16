import { fetchPrivateRides, personalSpace, readableSpaces, records, request, spaceRequest } from './ride-data.js';

const operationId = /^[a-f0-9-]{36}$/;
const rideKey = /^v-[a-f0-9]{64}$/;
export const groups = ['riderProfile', 'riderPhysiology', 'riderAppearance', 'presentation',
  'racePreferences', 'pursuitPreferences', 'madisonProgress', 'language'];
export const windows = [1, 3, 5, 10, 15, 20, 30, 45, 60, 90, 120, 150, 180, 240, 300, 480, 600, 900, 1200, 1800, 2700, 3600, 5400, 7200];
const epsilon = 0.000001;

async function* operations(session, ns, space, signal) {
  yield* records(session, space, ns + '.sync.operation', signal, ['RepoNotFound'], operationId);
}

export async function fetchPrivateSettings(session, signal) {
  const { scope } = await session.getTokenInfo();
  const namespaces = readableSpaces(scope, session.sub, ['sync.operation']);
  if (!namespaces.length) throw new Error('ride_permission');
  const results = new Map();
  for (const ns of namespaces) {
    const space = await personalSpace(session, ns, signal);
    if (!space) continue;
    const prefix = ns + '.sync.operation#';
    const edits = new Map();
    for await (const { id, change, parents } of operations(session, ns, space, signal)) {
      if (!Array.isArray(parents)) continue;
      const language = change?.$type === prefix + 'language' && ['nl', 'en'].includes(change.locale);
      const value = language ? { locale: change.locale } : change?.value;
      const type = value?.$type;
      const group = language ? 'language' : typeof type === 'string' && type.startsWith(prefix) ? type.slice(prefix.length) : '';
      if (groups.includes(group) && (language || change.$type === prefix + 'configuration')) {
        edits.set(id, {group, parents, value});
      }
    }
    const ancestors = new Set();
    for (const { group, parents } of edits.values()) {
      for (const parent of parents) if (edits.get(parent)?.group === group) ancestors.add(parent);
    }
    for (const [id, {group, value}] of edits) {
      if (ancestors.has(id)) continue;
      const { $type, ...fields } = value;
      const heads = results.get(group) ?? [];
      heads.push(fields);
      results.set(group, heads);
    }
  }
  return results;
}

// As in Godot, hold the last sample until the next sample. A gap or a held
// reading breaks the effort. A maximum can occur at either edge of a window.
export function bestPower(samples) {
  const best = new Map();
  let times = [];
  let energy = [];
  const valid = (row) => Number.isFinite(row?.time_s) && Number.isFinite(row?.power_w)
    && row.time_s >= 0 && row.power_w >= 0 && !row.power_held;
  function measure() {
    if (times.length < 2) return;
    const last = times.at(-1);
    const at = (i, time) => energy[i] + (energy[i + 1] - energy[i]) *
      ((time - times[i]) / (times[i + 1] - times[i]));
    for (const duration of windows) {
      if (last - times[0] + epsilon < duration) break;
      let left = 0;
      let right = 0;
      let peak = 0;
      for (let i = 0; i < times.length; i++) {
        const start = times[i] - duration;
        const end = times[i] + duration;
        if (start >= times[0] - epsilon) {
          while (left + 1 < i && times[left + 1] < start) left++;
          peak = Math.max(peak, energy[i] - at(left, Math.max(start, times[0])));
        }
        if (end <= last + epsilon) {
          while (right + 1 < times.length - 1 && times[right + 1] < end) right++;
          peak = Math.max(peak, at(right, Math.min(end, last)) - energy[i]);
        }
      }
      best.set(duration, Math.max(best.get(duration) ?? 0, peak / duration));
    }
  }
  for (let i = 1; i < samples.length; i++) {
    const before = samples[i - 1];
    const after = samples[i];
    const dt = after?.time_s - before?.time_s;
    if (dt === 0) continue;
    if (!valid(before) || !valid(after) || dt < 0 || dt > 2 + epsilon) {
      measure();
      times = [];
      energy = [];
      continue;
    }
    if (!times.length) {
      times.push(before.time_s);
      energy.push(0);
    }
    times.push(after.time_s);
    energy.push(energy.at(-1) + before.power_w * dt);
  }
  measure();
  return best;
}

async function downloadSamples(session, ns, space, rideId, key, signal) {
  const collection = ns + '.activity.file';
  const record = await request(session, 'getRecord', {space, repo:session.sub, collection, rkey:key}, signal);
  const file = record.value?.file;
  const blob = file?.blob;
  const cid = blob?.ref?.$link;
  if (record.value?.$type !== collection || record.value.id !== key || record.value.rideId !== rideId ||
      file?.$type !== collection + '#samples' || file.formatVersion !== 1 || blob?.$type !== 'blob' ||
      !/^b[a-z2-7]{58}$/.test(cid) || !Number.isInteger(blob.size) || blob.size < 2 || blob.size > 50 * 1024 * 1024) {
    throw new Error('invalid_samples');
  }
  const response = await spaceRequest(session, 'getBlob', {space, repo:session.sub, cid}, signal);
  if (!response.ok || !response.body) throw new Error('samples_unavailable');
  const bytes = new Uint8Array(blob.size);
  const reader = response.body.getReader();
  let length = 0;
  try {
    while (true) {
      signal.throwIfAborted();
      const chunk = await reader.read();
      if (chunk.done) break;
      if (length + chunk.value.length > bytes.length) throw new Error('invalid_samples');
      bytes.set(chunk.value, length);
      length += chunk.value.length;
    }
  } finally { await reader.cancel().catch(() => {}); }
  if (length !== bytes.length) throw new Error('invalid_samples');
  const samples = JSON.parse(new TextDecoder().decode(bytes));
  if (!Array.isArray(samples)) throw new Error('invalid_samples');
  return samples;
}

function trainer(ride) {
  if (ride.controlMode && ride.controlMode !== 'trainer') return false;
  return (ride.powerSource === 'physical' && ride.powerProvenance === 'measured') ||
    (ride.powerSource === 'manual' && ride.trainerVirtual === true) ||
    (ride.powerSource === 'mixed' && ride.controlMode === 'trainer');
}

export async function fetchPowerRecords(session, signal) {
  const { scope } = await session.getTokenInfo();
  const allowed = readableSpaces(scope, session.sub, ['activity.ride', 'sync.tombstone', 'sync.operation', 'activity.file']);
  if (!allowed.length) throw new Error('ride_permission');
  const rides = new Map((await fetchPrivateRides(session, signal)).filter(trainer).map((ride) => [ride.id, ride]));
  const done = new Set();
  const periods = [Infinity, 365, 30].map((days) => ({days, best:new Map()}));
  const now = Date.now();
  for (const ns of allowed) {
    const space = await personalSpace(session, ns, signal);
    if (!space) continue;
    for await (const { change } of operations(session, ns, space, signal)) {
      const id = change?.rideId;
      if (change?.$type !== ns + '.sync.operation#completedRide' ||
          !rides.has(id) || done.has(id) || !rideKey.test(change.samplesId)) continue;
      // Validate correspondence with a ride record from this same Space.
      const ride = rides.get(id);
      if (ride.$type !== ns + '.activity.ride') continue;
      signal.throwIfAborted();
      const sampleSignal = AbortSignal.any([signal, AbortSignal.timeout(20000)]);
      let powers;
      try { powers = bestPower(await downloadSamples(session, ns, space, id, change.samplesId, sampleSignal)); }
      catch { signal.throwIfAborted(); continue; }
      done.add(id);
      const date = ride.endedAt ?? ride.startedAt;
      const time = Date.parse(date);
      if (!Number.isFinite(time) || time > now) continue;
      for (const period of periods) {
        if (now - time >= period.days * 86400000) continue;
        for (const [seconds, watts] of powers) {
          const previous = period.best.get(seconds);
          if (!previous || watts > previous.watts || (watts === previous.watts && time < previous.time)) {
            period.best.set(seconds, {watts, date, time});
          }
        }
      }
    }
  }
  return {periods, unavailable: rides.size - done.size};
}
