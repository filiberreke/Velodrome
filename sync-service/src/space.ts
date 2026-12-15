import { Client, parseCid, isLegacyBlobRef, lexToJson, type DidString, type LexMap } from '@atproto/lex'
import { lexicons, personalspace, SpaceClient, SpaceManager } from '@atproto/lex-space'
import { isDeepStrictEqual } from 'node:util'
import { main as definition } from './generated/be/wielerpraat/velodrome/temp/space/personal.js'
import { file, ride, tomb, op, fixtureRide, files, fileKinds, tombstoneId,
  validateOperation, type Operation, type FileKind } from './model.js'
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

  async push(operation: Operation, deleted: boolean, signal: AbortSignal): Promise<void> {
    const { change } = operation
    if (change.$type === op.completedRide.$type && !deleted) {
      await this.createImmutable(ride.main.$type, fixtureRide, fixtureRide.id, signal)
      for (const kind of fileKinds) await this.ensureFile(kind, signal)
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
