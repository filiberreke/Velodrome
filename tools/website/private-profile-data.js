import { personalSpace, readableSpaces, records } from './ride-data.js';

const operationId = /^[a-f0-9-]{36}$/;
export const groups = ['riderProfile', 'riderPhysiology', 'riderAppearance', 'presentation',
  'racePreferences', 'pursuitPreferences', 'madisonProgress', 'language'];
const recognizedGroups = new Set([...groups, 'riderPowerRecords']);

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
      if (change?.$type === prefix + 'omniumProgress' && typeof change.id === 'string'
          && /^v-[a-f0-9]{64}$/.test(change.id) && typeof change.originId === 'string'
          && ['active', 'completed', 'stopped', 'expired'].includes(change.status)
          && Array.isArray(change.stages) && change.stages.length <= 4
          && Array.isArray(change.riders) && Array.isArray(change.overall)) {
        edits.set(id, {group:'omnium:' + change.id, parents, value:change});
        continue;
      }
      const language = change?.$type === prefix + 'language' && ['nl', 'en'].includes(change.locale);
      const value = language ? { locale: change.locale } : change?.value;
      const type = value?.$type;
      const group = language ? 'language' : typeof type === 'string' && type.startsWith(prefix) ? type.slice(prefix.length) : '';
      if (recognizedGroups.has(group) && (language || change.$type === prefix + 'configuration')) {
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
