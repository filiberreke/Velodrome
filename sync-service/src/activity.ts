import { constants, lstatSync, openSync, fstatSync, readFileSync, closeSync } from 'node:fs'
import { mkdir, writeFile, rename, rm } from 'node:fs/promises'
import path from 'node:path'
import { randomUUID, createHash } from 'node:crypto'
import { cidForRawHash } from '@atproto/lex'
import { derive, hash, maxBlobSize, op, validTrainerRide, type FileKind } from './model.js'

export const rawBlobCid = (bytes: Uint8Array) => cidForRawHash(createHash('sha256').update(bytes).digest())
export const activityFileId = (id: string, kind: FileKind, bytes: Uint8Array) =>
  derive('file', id, kind, rawBlobCid(bytes).toString())

export const scopedDirectory = (root: string, directory: 'staging' | 'received', did: string) =>
  path.join(root, directory, hash(did))

function stagedFile(directory: string, filename: string, maximum: number): Buffer {
  const name = path.join(directory, filename)
  if (!lstatSync(name).isFile()) throw new Error('InvalidStage')
  const fd = openSync(name, constants.O_RDONLY | (constants.O_NOFOLLOW ?? 0))
  try {
    const stat = fstatSync(fd)
    if (!stat.isFile() || stat.size <= 0 || stat.size > maximum) throw new Error('InvalidStage')
    const result = readFileSync(fd)
    if (result.length !== stat.size) throw new Error('InvalidStage')
    return result
  } finally { closeSync(fd) }
}

function stageDirectory(root: string, did: string, request: string) {
  const base = scopedDirectory(root, 'staging', did)
  const directory = path.join(base, request)
  for (const candidate of [path.dirname(base), base, directory]) {
    if (!lstatSync(candidate).isDirectory()) throw new Error('InvalidStage')
  }
  return directory
}

export function readStagedSprint(root: string, did: string, id: string): ReturnType<typeof op.sprintProgress.$build> {
  const directory = stageDirectory(root, did, id)
  const value = JSON.parse(stagedFile(directory, 'sprint.json', 220000).toString())
  return op.sprintProgress.$build(op.sprintProgress.parse(value))
}

export function readStagedOmnium(root: string, did: string, request: string) {
  const directory = stageDirectory(root, did, request)
  const value = JSON.parse(stagedFile(directory, 'omnium.json', 262144).toString())
  return op.omniumProgress.$build(op.omniumProgress.parse(value))
}

export function readStagedRide(root: string, did: string, request: string, id: string) {
  const directory = stageDirectory(root, did, request)
  const manifest = JSON.parse(stagedFile(directory, 'ride.json', 262144).toString())
  const record = validTrainerRide(manifest.ride, id)
  const fit = stagedFile(directory, 'track.fit', maxBlobSize)
  const samples = stagedFile(directory, 'track.samples', maxBlobSize)
  if (fit.length < 14 || fit.toString('ascii', 8, 12) !== '.FIT' ||
      samples[0] !== 91) throw new Error('InvalidStage')
  let omnium: op.OmniumProgress | undefined
  if (manifest.omnium) {
    omnium = op.omniumProgress.parse(manifest.omnium)
    if (record.omniumId !== omnium.id || !omnium.stages.length) throw new Error('InvalidOmnium')
    for (const stage of omnium.stages) {
      if (stage.rideId === record.id && stage.attemptId !== record.race?.attemptId) throw new Error('InvalidOmnium')
    }
  }
  return { job: { record, fit, samples }, omnium: omnium && op.omniumProgress.$build(omnium), change: op.completedRide.$build({ rideId: id,
    fitId: activityFileId(id, 'fit', fit), samplesId: activityFileId(id, 'samples', samples) }) }
}

export async function publishLocal(directory: string, filename: string, payload: string | Uint8Array) {
  await mkdir(directory, { recursive: true, mode: 0o700 })
  const temporary = path.join(directory, randomUUID() + '.tmp')
  try {
    await writeFile(temporary, payload, { flag: 'wx', mode: 0o600 })
    await rename(temporary, path.join(directory, filename))
  } finally {
    await rm(temporary, { force: true })
  }
}
