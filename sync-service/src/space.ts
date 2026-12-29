import { Client, parseCid, isLegacyBlobRef, lexToJson, type DidString, type LexMap } from '@atproto/lex'
import { lexicons, personalspace, SpaceClient, SpaceManager } from '@atproto/lex-space'
import path from 'node:path'
import { existsSync } from 'node:fs'
import { publishLocal, rawBlobCid, scopedDirectory } from './activity.js'
import { isDeepStrictEqual } from 'node:util'
import { main as definition } from './generated/be/wielerpraat/velodrome/temp/space/personal.js'
import { file, ride, tomb, op, fixtureRide, files, fileKinds, tombstoneId,
  validateOperation, validTrainerRide, maxBlobSize, derive, type Operation, type FileKind } from './model.js'
import type { Store } from './store.js'

const sameRecord = (left: LexMap, right: LexMap) => isDeepStrictEqual(lexToJson(left), lexToJson(right))
export const rpcError = (error: unknown) =>
  typeof error === 'object' && error && 'error' in error ? String(error.error) : ''

export class PersonalSpace {
  private readonly space
  private readonly manager
  readonly did: DidString

  constructor(private readonly client: Client, options: SpaceClient.Options = {}) {
    this.did = client.assertDid
    this.space = SpaceClient.openSpace(definition, { authority: this.did }, { ...options, agent: client.agent })
    this.manager = new SpaceManager(this.space.agent, this.space.ref)
  }

  async ensure(signal: AbortSignal): Promise<void> {
    try {
      await this.checkPolicy(signal)
    } catch (error) {
      if (rpcError(error) !== 'SpaceNotFound') throw error
      try {
        await SpaceClient.createSpace(this.client.agent, definition, {
          policy: personalspace.policy.$build({}),
        }, { signal })
      } catch (creationError) {
        if (rpcError(creationError) !== 'SpaceAlreadyExists') throw creationError
      }
      await this.checkPolicy(signal)
    }
  }

  private async checkPolicy(signal: AbortSignal): Promise<void> {
    const { policy, space } = await this.manager.getSpace({ signal })
    if (space !== this.manager.uri || policy.$type !== personalspace.policy.$type) {
      throw new Error('UnsafeSpace')
    }
    personalspace.policy.$validate(policy)
  }

  async pull(store: Store, signal: AbortSignal): Promise<void> {
    const pulled = await this.space.pullRepo({ repo: this.did, signal, head: store.cursor(this.did),
      lookup: (collection, key) => {
        const cid = store.cid(this.did, collection, key)
        return cid ? parseCid(cid) : null
      } })
    const entries = pulled.type === 'snapshot' ? pulled.records : pulled.type === 'changes' ? pulled.changes : []
    const operations: Operation[] = []
    let deleted = false
    for (const { collection, rkey, record, cid } of entries) {
      if (collection === op.main.$type && cid) operations.push(validateOperation(rkey, record))
      if (collection === tomb.main.$type && cid && rkey === tombstoneId) {
        const deletion = tomb.main.parse(record)
        if (deletion.id !== tombstoneId || deletion.collection !== ride.main.$type ||
            deletion.recordKey !== fixtureRide.id) throw new Error('InvalidTombstone')
        deleted = true
      }
    }
    signal.throwIfAborted()
    store.savePull(this.did, pulled.type !== 'changes', pulled.type === 'empty' ? undefined : pulled.head,
      entries.map(({ collection, rkey, cid }) => ({ collection, rkey, cid: cid?.toString() ?? null })),
      operations, deleted)
  }

  async push(operation: Operation, deleted: boolean, signal: AbortSignal, store?: Store): Promise<void> {
    const { change } = operation
    if (change.$type === op.completedRide.$type) {
      if (change.rideId === fixtureRide.id) {
        if (!deleted) {
          await this.createImmutable(ride.main.$type, fixtureRide, fixtureRide.id, signal)
          for (const kind of fileKinds) await this.ensureFile(kind, signal)
        }
      } else {
        const job = store?.rideUpload(this.did, change.rideId)
        if (!job) throw new Error('MissingFile')
        const record = validTrainerRide(job.record, change.rideId)
        for (const kind of fileKinds) {
          await this.ensureMeasuredFile(kind, change[kind === 'fit' ? 'fitId' : 'samplesId'],
            record, job[kind], signal)
        }
        await this.createImmutable(ride.main.$type, record, record.id, signal)
      }
    }
    if (change.$type === op.deletedRide.$type) {
      const current = await this.read(tomb.main.$type, tombstoneId, signal)
      const marker = tomb.main.$build({ id: tombstoneId, collection: ride.main.$type,
        recordKey: fixtureRide.id, deletedAt: operation.createdAt })
      await this.createImmutable(tomb.main.$type, marker, tombstoneId, signal, (value) => {
        const known = tomb.main.parse(value)
        return known.id === marker.id && known.collection === marker.collection && known.recordKey === marker.recordKey
      }, current)
    }
    await this.createImmutable(op.main.$type, operation, operation.id, signal)
  }

  async receive(store: Store, root: string, signal: AbortSignal): Promise<void> {
    const directory = scopedDirectory(root, 'received', this.did)
    const omniums = new Map<string, op.OmniumProgress[]>()
    const sprints = new Map<string, op.SprintProgress[]>()
    for (const operation of store.published(this.did)) {
      signal.throwIfAborted()
      const change = operation.change
      if (change.$type === op.omniumProgress.$type) {
        const snapshots = omniums.get(change.id) ?? []
        snapshots.push(change)
        omniums.set(change.id, snapshots)
      }
      if (change.$type === op.sprintProgress.$type) {
        const snapshots = sprints.get(change.id) ?? []
        snapshots.push(change)
        sprints.set(change.id, snapshots)
      }
      if (change.$type !== op.completedRide.$type) continue
      const target = path.join(directory, change.rideId)
      if (existsSync(path.join(target, 'ride.json'))) continue
      const record = await this.read(ride.main.$type, change.rideId, signal)
      const metadata = validTrainerRide(record, change.rideId)
      const own = store.rideUpload(this.did, change.rideId)
      for (const kind of fileKinds) {
        const id = change[kind === 'fit' ? 'fitId' : 'samplesId']
        const bytes = own?.[kind] ?? await this.fetchMeasuredFile(kind, id, change.rideId, signal)
        await publishLocal(target, 'track.' + kind, bytes)
      }
      await publishLocal(target, 'ride.json', JSON.stringify(lexToJson(metadata)))
    }
    for (const [id, snapshots] of sprints) {
      const unique = snapshots.filter((value, i) => snapshots.findIndex(other => sameRecord(value, other)) === i)
      await publishLocal(path.join(directory, 'sprint'), id + '.json', JSON.stringify({
        checkpoints: unique.map(snapshot => lexToJson(snapshot)),
      }))
    }
    for (const [id, snapshots] of omniums) {
      snapshots.sort((a, b) => b.stages.length - a.stages.length || Number(b.status !== 'active') - Number(a.status !== 'active'))
      const unique = snapshots.filter((value, i) => snapshots.findIndex(other => sameRecord(value, other)) === i)
      await publishLocal(path.join(directory, 'omnium'), id + '.json', JSON.stringify({
        standings: unique.map(snapshot => lexToJson(snapshot)),
      }))
    }
  }

  private measuredFile(kind: FileKind, id: string, rideId: string, value: LexMap | null) {
    if (!value) throw new Error('MissingFile')
    const record = file.main.parse(value)
    const blob = record.file.blob
    if (record.id !== id || record.rideId !== rideId ||
        record.file.$type !== (kind === 'fit' ? file.fit.$type : file.samples.$type) ||
        isLegacyBlobRef(blob) || blob.size <= 0 || blob.size > maxBlobSize) throw new Error('BlobIntegrity')
    return blob
  }

  private matchBytes(bytes: Uint8Array, blob: ReturnType<PersonalSpace['measuredFile']>,
    kind: FileKind, id: string, rideId: string) {
    if (bytes.length !== blob.size || derive('file', rideId, kind, blob.ref.toString()) !== id ||
        !blob.ref.equals(rawBlobCid(bytes))) {
      throw new Error('BlobIntegrity')
    }
  }

  private async ensureMeasuredFile(kind: FileKind, id: string, metadata: ride.Main,
    bytes: Uint8Array, signal: AbortSignal) {
    const matches = (existing: LexMap) => {
      this.matchBytes(bytes, this.measuredFile(kind, id, metadata.id, existing), kind, id, metadata.id)
      return true
    }
    const existing = await this.read(file.main.$type, id, signal)
    if (existing) { matches(existing); return }
    const { body: { blob } } = await this.client.uploadBlob(bytes, { encoding: 'application/octet-stream', signal })
    const record = file.main.$build({ id, rideId: metadata.id, createdAt: metadata.updatedAt,
      file: kind === 'fit' ? file.fit.$build({ blob }) : file.samples.$build({ blob, formatVersion: 1 }) })
    matches(record)
    await this.createImmutable(file.main.$type, record, id, signal, matches, null)
  }

  private async fetchMeasuredFile(kind: FileKind, id: string, rideId: string, signal: AbortSignal) {
    const fileRecord = await this.read(file.main.$type, id, signal)
    const blob = this.measuredFile(kind, id, rideId, fileRecord)
    await using response = await this.client.xrpcStream(lexicons.com.atproto.space.getBlob.main, {
      params: { space: this.manager.uri, repo: this.did, cid: blob.ref.toString() }, signal,
    })
    const reader = response.body.getReader()
    const bytes = Buffer.alloc(blob.size)
    let offset = 0
    try {
      while (true) {
        const chunk = await reader.read()
        if (chunk.done) break
        if (offset + chunk.value.length > bytes.length) throw new Error('BlobIntegrity')
        bytes.set(chunk.value, offset)
        offset += chunk.value.length
      }
    } finally { await reader.cancel() }
    if (offset !== bytes.length) throw new Error('BlobIntegrity')
    this.matchBytes(bytes, blob, kind, id, rideId)
    return bytes
  }

  async download(store: Store, signal: AbortSignal): Promise<void> {
    const record = await this.read(ride.main.$type, fixtureRide.id, signal)
    if (!record || !sameRecord(fixtureRide, ride.main.parse(record))) throw new Error('InvalidRide')
    for (const kind of fileKinds) {
      const expected = files[kind].record
      const record = await this.read(file.main.$type, expected.id, signal)
      if (!record) throw new Error('MissingFile')
      const meta = this.checkFile(kind, record)
      const cid = meta.ref
      if (store.transfer(this.did, kind)?.cid === cid.toString()) continue
      await using response = await this.client.xrpcStream(lexicons.com.atproto.space.getBlob.main, {
        params: { space: this.manager.uri, repo: this.did, cid: cid.toString() }, signal,
      })
      // Bound the bytes we read to the exact size of the known synthetic fixture.
      const reader = response.body.getReader()
      const bytes = Buffer.alloc(meta.size)
      let offset = 0
      try {
        while (true) {
          const chunk = await reader.read()
          if (chunk.done) break
          offset += chunk.value.length
          if (offset > bytes.length) throw new Error('BlobIntegrity')
          bytes.set(chunk.value, offset - chunk.value.length)
        }
      } finally {
        await reader.cancel()
      }
      if (offset !== bytes.length || !bytes.equals(files[kind].bytes)) throw new Error('BlobIntegrity')
      signal.throwIfAborted()
      store.saveTransfer(this.did, kind, cid.toString(), bytes)
    }
  }

  private checkFile(kind: FileKind, value: LexMap) {
    const actual = file.main.parse(value)
    const expected = files[kind].record
    const blob = actual.file.blob
    const expectedBlob = expected.file.blob
    if (isLegacyBlobRef(blob) || isLegacyBlobRef(expectedBlob)) throw new Error('BlobIntegrity')
    if (actual.id !== expected.id || actual.rideId !== expected.rideId ||
        actual.createdAt !== expected.createdAt || actual.file.$type !== expected.file.$type ||
        blob.ref.toString() !== expectedBlob.ref.toString() ||
        blob.size !== expectedBlob.size) throw new Error('BlobIntegrity')
    return blob
  }

  private async ensureFile(kind: FileKind, signal: AbortSignal): Promise<void> {
    const entry = files[kind]
    const existing = await this.read(file.main.$type, entry.record.id, signal)
    if (existing) { this.checkFile(kind, existing); return }
    const { body: { blob } } = await this.client.uploadBlob(entry.bytes, {
      encoding: 'application/octet-stream', signal,
    })
    const record = file.main.parse({ ...entry.record, file: { ...entry.record.file, blob } })
    this.checkFile(kind, record)
    await this.createImmutable(file.main.$type, record, record.id, signal, value => !!this.checkFile(kind, value), null)
  }

  private async read(collection: Parameters<typeof this.space.getRecord>[0], key: string, signal: AbortSignal) {
    try {
      const { body } = await this.space.getRecord(collection, key, { signal })
      return body.value
    } catch (error) {
      if (['RecordNotFound', 'RepoNotFound'].includes(rpcError(error))) return null
      throw error
    }
  }

  private async createImmutable(collection: Parameters<typeof this.space.getRecord>[0],
    value: Parameters<typeof this.space.createRecord>[0], key: string, signal: AbortSignal,
    matches = (existing: LexMap) => sameRecord(existing, value),
    existing?: LexMap | null): Promise<void> {
    const prior = existing === undefined ? await this.read(collection, key, signal) : existing
    if (prior) {
      if (!matches(prior)) throw new Error('RecordCollision')
      return
    }
    try {
      // The generated Lexicons validate outgoing records locally. Ask the PDS
      // to validate if it can resolve the temporary Lexicon.
      await this.space.createRecord(value, key, { signal })
    } catch (error) {
      signal.throwIfAborted()
      const committed = await this.read(collection, key, signal)
      if (!committed) throw error
      if (!matches(committed)) throw new Error('RecordCollision')
    }
  }
}
