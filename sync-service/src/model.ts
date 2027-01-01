import { createHash } from 'node:crypto'
import { readFileSync } from 'node:fs'
import { isDeepStrictEqual } from 'node:util'
import { lexToJson, jsonToLex } from '@atproto/lex'
import * as op from './generated/be/wielerpraat/velodrome/temp/sync/operation.js'
import * as ride from './generated/be/wielerpraat/velodrome/temp/activity/ride.js'
import * as file from './generated/be/wielerpraat/velodrome/temp/activity/file.js'
import * as tomb from './generated/be/wielerpraat/velodrome/temp/sync/tombstone.js'

export { op, ride, file, tomb }
export type Operation = op.Main
export type Change = Operation['change']
export type FileKind = 'fit' | 'samples'
export const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/
export const hash = (bytes: Uint8Array | string) => createHash('sha256').update(bytes).digest('hex')
export const derive = (kind: string, ...parts: string[]) =>
  'v-' + hash(JSON.stringify(['velodrome:v1', kind, ...parts]))

const fixtures = JSON.parse(readFileSync(new URL('./fixture/activity.json', import.meta.url), 'utf8'))
export const fixtureRide = ride.main.parse(jsonToLex(fixtures.ride.record))
export const files = Object.fromEntries(fixtures.files.map(({ record }: {record: Parameters<typeof jsonToLex>[0]}) => {
  const validated = file.main.parse(jsonToLex(record))
  const kind = validated.file.$type.split('#')[1] as FileKind
  return [kind, { record: validated, bytes: readFileSync(new URL('./fixture/track.' + kind, import.meta.url)) }]
})) as Record<FileKind, { record: file.Main, bytes: Buffer }>
export const fileKinds = ['fit', 'samples'] as const
const tombType = 'activity.ride'
export const tombstoneId = derive('delete', tombType, fixtureRide.id)
export const completedRide: Change = op.completedRide.$build({
  rideId: fixtureRide.id, fitId: files.fit.record.id, samplesId: files.samples.record.id,
})
export const deletedRide: Change = op.deletedRide.$build({ tombstoneId })
export const recordId = /^v-[a-f0-9]{64}$/
export const maxBlobSize = 50 * 1024 * 1024
export const group = (change: Change): string => {
  if (change.$type === op.language.$type) return 'language'
  if (change.$type === op.configuration.$type) return 'settings:' + change.value.$type.split('#')[1] +
    (change.value.$type === op.catalogRiderDelta.$type ? ':' + change.value.riderId :
      change.value.$type === op.riderSegmentTimes.$type ? ':' + change.value.segmentId : '')
  if (change.$type === op.omniumProgress.$type) return 'omnium:' + change.id
  if (change.$type === op.sprintProgress.$type) return 'sprint:' + change.id
  if (change.$type === op.completedRide.$type && change.rideId !== fixtureRide.id) return 'ride:' + change.rideId
  return 'ride'
}

export function validTrainerRide(value: unknown, key: string): ride.Main {
  const record = ride.main.parse(value)
  const measured = record.powerSource === 'physical' && record.powerProvenance === 'measured' && !record.trainerVirtual
  const simulatedTrainer = record.powerSource === 'manual' && record.powerProvenance === 'simulated' &&
    record.trainerVirtual === true
  const interruptedTrainer = record.controlMode === 'trainer' && record.powerSource === 'mixed' &&
    record.powerProvenance === 'mixed'
  if (record.id !== key || !recordId.test(key) || key === fixtureRide.id ||
      (record.controlMode && record.controlMode !== 'trainer') || !(measured || simulatedTrainer || interruptedTrainer) ||
      !record.final || record.demo ||
      !record.startedAt || !record.endedAt || Date.parse(record.endedAt) < Date.parse(record.startedAt) ||
      record.durationMs === undefined || record.distanceMm === undefined ||
      (record.kind === 'race' && (record.partial || !record.race || record.race.category.powerSource !== record.powerSource)) ||
      (record.kind !== 'race' && record.race) ||
      (record.race?.performance.rank !== undefined && record.race.category.participants !== undefined &&
        record.race.performance.rank > record.race.category.participants) ||
      (record.omniumId && !recordId.test(record.omniumId)) ||
      (record.sprintTournamentId && !recordId.test(record.sprintTournamentId)) ||
      (record.race?.omniumStanding && (!record.omniumId || !record.race.attemptId || !record.race.category.omniumStage ||
        record.race.omniumStanding.rank > record.race.omniumStanding.participants))) throw new Error('InvalidRide')
  return record
}

export function validateOperation(key: string, value: unknown): Operation {
  const operation = op.main.parse(value)
  if (key !== operation.id || !uuid.test(key) || !uuid.test(operation.installation) ||
      !Number.isSafeInteger(operation.sequence) || !Number.isSafeInteger(operation.lamport) ||
      new Set(operation.parents).size !== operation.parents.length ||
      operation.parents.some(parent => !uuid.test(parent) || parent === key)) {
    throw new Error('InvalidOperation')
  }
  const { change } = operation
  if (change.$type === op.configuration.$type && change.value.$type === op.catalogRiderDelta.$type) validateCatalogDelta(change.value)
  if (change.$type === op.configuration.$type && change.value.$type === op.riderSegmentTimes.$type) validateSegmentTimes(change.value)
  if (change.$type === op.completedRide.$type && (
        ![change.rideId, change.fitId, change.samplesId].every(id => recordId.test(id)) ||
        new Set([change.rideId, change.fitId, change.samplesId]).size !== 3 ||
        change.rideId === fixtureRide.id && !isDeepStrictEqual(lexToJson(change), lexToJson(completedRide))) ||
      change.$type === op.deletedRide.$type && change.tombstoneId !== tombstoneId) {
    throw new Error('InvalidOperation')
  }
  if (change.$type === op.omniumProgress.$type) {
    const ids = new Set(change.riders.map(rider => rider.id))
    const coversRoster = (riders: string[]) => ids.size === riders.length &&
      new Set(riders).size === riders.length && riders.every(id => ids.has(id))
    if (change.id !== derive('legacy', 'race.omnium', change.originId) ||
        !/^[a-zA-Z0-9_-]+$/.test(change.originId) ||
        new Set(change.riders.map(rider => rider.country)).size !== ids.size ||
        !change.riders[0]?.isPlayer ||
        change.riders.some(rider => !recordId.test(rider.id) || !rider.legacyRiderId ||
          (rider.id !== derive('participant', change.id, rider.legacyRiderId) &&
            rider.id !== derive('participant', change.originId, rider.legacyRiderId))) ||
        ids.size !== change.riders.length ||
        change.riders.filter(rider => rider.isPlayer).length !== 1 ||
        change.stages.some((stage, index) => stage.discipline !== ['scratch', 'tempo', 'elimination', 'points'][index] ||
          !stage.attemptId || !recordId.test(stage.attemptId) ||
          (stage.rideId && !recordId.test(stage.rideId)) ||
          !coversRoster(stage.standings.map(row => row.riderId)) ||
          [...(stage.finalSprint ?? []), ...(stage.sprints ?? []).flatMap(sprint => sprint.crossings)]
            .some(row => !ids.has(row.riderId)) ||
          stage.eliminationOrder?.some(id => !ids.has(id))) ||
        !coversRoster(change.overall.map(row => row.riderId)) ||
        change.energy.some(row => !ids.has(row.riderId)) ||
        (change.status === 'completed') !== (change.stages.length === 4)) throw new Error('InvalidOmnium')
  }
  if (change.$type === op.sprintProgress.$type) sprintState(change)
  return operation
}

export function sprintState(change: op.SprintProgress): { status: string, clock: number } {
  if (Buffer.byteLength(change.stateJson) > 160000) throw new Error('InvalidSprint')
  const state = JSON.parse(change.stateJson)
  if (!state || typeof state !== 'object' ||
      typeof state.id !== 'string' || !/^[0-9a-f]{32}$/.test(state.id) ||
      change.id !== derive('legacy', 'race.sprintTournament', state.id) ||
      !['active', 'paused', 'stopped', 'completed'].includes(state.status) ||
      !['qualification', 'knockout', 'cooldown'].includes(state.phase) ||
      (state.status === 'completed') !== (state.phase === 'cooldown') ||
      !Number.isFinite(state.clock) || state.clock < 0 ||
      !state.entrants || ![8, 16, 28].includes(Object.keys(state.entrants).length) ||
      !Object.hasOwn(state.entrants, state.player) ||
      !isDeepStrictEqual(state.journal, change.journal) ||
      !change.journal.every(event => /^[a-f0-9]{64}$/.test(event))) throw new Error('InvalidSprint')
  return { status: state.status, clock: state.clock }
}

export function validateSegmentTimes(value: op.RiderSegmentTimes): void {
  if (!/^[a-z][a-z0-9_]{0,31}$/.test(value.segmentId) || !value.times.length ||
      value.times.some((time, index) => index > 0 && time.durationMs < value.times[index - 1].durationMs) ||
      value.bestSplitsMs.some((split, index) => index > 0 && split < value.bestSplitsMs[index - 1])) {
    throw new Error('InvalidConfiguration')
  }
}

export const catalogText = new Set(['name','profile','category','country','country_kit','jersey_color','jersey_secondary',
  'shorts_color','helmet_color','jersey_design','visor','hair_style','hair_color','skin_color','bike_frame_color',
  'bike_accent_color','bike_disc_color','skinsuit_png','helmet_png'])
export const catalogNumbers = new Set(['number','cp_factor','max_power_factor','w_prime_factor','shoulder_width','torso_mass',
  'hip_width','thigh_mass','calf_mass','arm_mass','record_250m_s','record_1000m_s','record_4000m_s','best_5s_w','best_15s_w','best_60s_w'])
export function validateCatalogDelta(value: op.CatalogRiderDelta): void {
  if (Object.keys(value).some(key => !['$type','riderId','kind','values','cleared'].includes(key)) ||
      !/^[a-zA-Z_][a-zA-Z0-9_-]{0,127}$/.test(value.riderId) || value.riderId === 'player' ||
      (value.kind === 'deleted' && (value.values.length || value.cleared.length))) throw new Error('InvalidConfiguration')
  const seen = new Set<string>()
  for (const key of value.cleared) {
    if (seen.has(key)) throw new Error('InvalidConfiguration')
    seen.add(key)
  }
  for (const field of value.values) {
    const key = field.key
    if (seen.has(key) || Object.keys(field).filter(k => k !== '$type').length !== 2 ||
        (catalogText.has(key) ? typeof field.text !== 'string' : catalogNumbers.has(key) ?
          !Number.isSafeInteger(field.number) : typeof field.flag !== 'boolean') ||
        (['skinsuit_png','helmet_png','country_kit'].includes(key) && field.text !== '' && !/^[a-zA-Z_][a-zA-Z0-9_]*$/.test(field.text!))) {
      throw new Error('InvalidConfiguration')
    }
    if ((key === 'profile' && !['tt','sprinter','attacker'].includes(field.text!)) ||
        (key === 'category' && !['men','women'].includes(field.text!)) ||
        (key === 'country' && field.text !== '' && !/^[a-zA-Z_]+$/.test(field.text!)) ||
        (['jersey_color','jersey_secondary','shorts_color','helmet_color','hair_color','skin_color',
          'bike_frame_color','bike_accent_color','bike_disc_color'].includes(key) && field.text !== '' &&
          !/^#?(?:[a-fA-F0-9]{3}|[a-fA-F0-9]{4}|[a-fA-F0-9]{6}|[a-fA-F0-9]{8})$/.test(field.text!)) ||
        (['cp_factor','max_power_factor','w_prime_factor'].includes(key) && (field.number! < 100000 || field.number! > 3000000)) ||
        (['shoulder_width','torso_mass','hip_width','thigh_mass','calf_mass','arm_mass'].includes(key) && Math.abs(field.number!) > 1000000) ||
        (['number','record_250m_s','record_1000m_s','record_4000m_s','best_5s_w','best_15s_w','best_60s_w'].includes(key) && field.number! < 0)) {
      throw new Error('InvalidConfiguration')
    }
    seen.add(key)
  }
  if (value.kind === 'custom') {
    const fields = Object.fromEntries(value.values.map(field => [field.key, field.text]))
    if (!fields.name?.trim() || !['tt','sprinter','attacker'].includes(fields.profile!) || !fields.country?.trim()) throw new Error('InvalidConfiguration')
  }
}
