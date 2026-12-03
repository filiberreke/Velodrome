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
const derive = (kind: string, ...parts: string[]) =>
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
export const group = (change: Change) => change.$type === op.language.$type ? 'language' : 'ride'

export function validateOperation(key: string, value: unknown): Operation {
  const operation = op.main.parse(value)
  if (key !== operation.id || !uuid.test(key) || !uuid.test(operation.installation) ||
      !Number.isSafeInteger(operation.sequence) || !Number.isSafeInteger(operation.lamport) ||
      new Set(operation.parents).size !== operation.parents.length ||
      operation.parents.some(parent => !uuid.test(parent) || parent === key)) {
    throw new Error('InvalidOperation')
  }
  const { change } = operation
  if (change.$type === op.completedRide.$type && !isDeepStrictEqual(lexToJson(change), lexToJson(completedRide)) ||
      change.$type === op.deletedRide.$type && change.tombstoneId !== tombstoneId) {
    throw new Error('InvalidOperation')
  }
  return operation
}
