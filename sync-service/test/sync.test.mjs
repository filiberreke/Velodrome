import assert from 'node:assert/strict'
import { test } from 'node:test'
import { randomUUID } from 'node:crypto'
import { mkdtemp, rm } from 'node:fs/promises'
import os from 'node:os'
import path from 'node:path'
import { Store } from '../dist/store.js'
import { sync } from '../dist/sync.js'
import { op, files, fileKinds, completedRide, deletedRide, validateOperation } from '../dist/model.js'

const did = 'did:plc:aaaaaaaaaaaaaaaaaaaaaaaa'
const other = 'did:plc:bbbbbbbbbbbbbbbbbbbbbbbb'
const deadline = AbortSignal.timeout(20_000)
const locale = value => op.language.$build({ locale: value })
const add = (store, change, account = did, id = randomUUID()) => store.append(account, change, id)

class TestSpace {
  did = did
  operations = new Map()
  files = new Map()
  offline = false
  lostResponse = false
  async ensure(signal) {
    signal.throwIfAborted()
    if (this.offline) throw new Error('offline')
  }
  async pull(store, signal) {
    signal.throwIfAborted()
    store.savePull(this.did, true, { rev: String(this.operations.size), state: new Uint8Array([0]) }, [],
      [...this.operations.values()])
  }
  async push(operation, deleted, signal) {
    signal.throwIfAborted()
    if (operation.change.$type === completedRide.$type && !deleted) {
      for (const kind of fileKinds) this.files.set(kind, Buffer.from(files[kind].bytes))
    }
    const existing = this.operations.get(operation.id)
    if (existing) assert.deepEqual(existing, operation)
    this.operations.set(operation.id, operation)
    if (this.lostResponse) {
      this.lostResponse = false
      throw new Error('crash after remote write')
    }
  }
  async download(store, signal) {
    signal.throwIfAborted()
    for (const kind of fileKinds) {
      const expected = files[kind]
      const bytes = this.files.get(kind)
      assert.deepEqual(bytes, expected.bytes)
      store.saveTransfer(this.did, kind, expected.record.file.blob.ref.toString(), bytes)
    }
  }
}

test('offline changes survive restart and an ambiguous write without duplication', async t => {
  const temp = await mkdtemp(path.join(os.tmpdir(), 'velodrome-sync-'))
  const database = path.join(temp, 'db.sqlite')
  const space = new TestSpace()
  space.offline = true
  let store = new Store(database)
  const installation = store.installation
  const id = randomUUID()
  add(store, locale('nl'), did, id)
  await assert.rejects(sync(store, space, deadline), /offline/)
  store.db.close()
  store = new Store(database)
  t.after(async () => {
    store.db.close()
    await rm(temp, { recursive: true, force: true })
  })
  assert.equal(store.installation, installation)
  assert.equal(store.pending(did).length, 1)
  add(store, locale('nl'), did, id)
  assert.equal(store.pending(did).length, 1)
  space.offline = false
  space.lostResponse = true
  await assert.rejects(sync(store, space, deadline), /crash/)
  assert.equal(store.pending(did).length, 1)
  await sync(store, space, deadline)
  assert.equal(store.pending(did).length, 0)
  assert.equal(space.operations.size, 1)
  assert.equal(store.cursor(did).rev, '1')
})

test('independent groups sync while a conflicting language waits for a decision', async () => {
  // Use two separate stores as the two installations.
  const a = new Store(':memory:')
  const b = new Store(':memory:')
  try {
    const space = new TestSpace()
    add(a, locale('en'))
    add(b, locale('nl'))
    add(b, completedRide)
    await sync(a, space, deadline)
    await sync(b, space, deadline)
    await sync(a, space, deadline)
    const { conflict } = b.language(did)
    assert.deepEqual([conflict.local, conflict.space], ['nl', 'en'])
    assert.equal(b.pending(did).length, 1)
    assert.equal(space.operations.size, 2)
    assert.equal(a.projection(did).ride.length, 1)
    for (const kind of fileKinds) assert.deepEqual(Buffer.from(a.transfer(did, kind).bytes), files[kind].bytes)
    assert.equal(b.resolveLanguage(did, 'outdated-version', 'share', randomUUID()), false)
    assert.equal(b.resolveLanguage(did, conflict.version, 'share', randomUUID()), true)
    assert.equal(b.pending(did).at(-1).parents.length, 2)
    await sync(b, space, deadline)
    await sync(a, space, deadline)
    assert.equal(b.conflicts(did), 0)
    assert.equal(a.language(did).locale, 'nl')
  } finally { a.db.close(); b.db.close() }
})

test('keep on this device survives restart and can later be shared explicitly', async (t) => {
  const temp = await mkdtemp(path.join(os.tmpdir(), 'velodrome-language-'))
  const database = path.join(temp, 'db.sqlite')
  const remote = new Store(':memory:')
  const space = new TestSpace()
  let local = new Store(database)
  t.after(async () => {
    local.db.close()
    remote.db.close()
    await rm(temp, { recursive: true, force: true })
  })
  local.stageLanguage(did, 'nl', randomUUID())
  remote.stageLanguage(did, 'en', randomUUID())
  await sync(remote, space, deadline)
  await sync(local, space, deadline)
  assert.equal(local.resolveLanguage(did, local.language(did).conflict.version, 'local', randomUUID()), true)
  local.db.close()
  local = new Store(database)
  assert.deepEqual(local.language(did), { locale: 'nl', localOnly: true })
  assert.equal(local.pending(did).length, 0)
  local.stageLanguage(did, 'nl', randomUUID())
  await sync(local, space, deadline)
  assert.equal(space.operations.size, 1)
  assert.equal(local.language(other).locale, undefined)
  local.stageLanguage(did, 'nl', randomUUID(), true)
  await sync(local, space, deadline)
  await sync(remote, space, deadline)
  assert.equal(remote.language(did).locale, 'nl')
  assert.equal(space.operations.size, 2)
})

test('use the Space version keeps a local recovery copy and cancels upload', async () => {
  const local = new Store(':memory:')
  const remote = new Store(':memory:')
  const space = new TestSpace()
  try {
    local.stageLanguage(did, 'nl', randomUUID())
    remote.stageLanguage(did, 'en', randomUUID())
    await sync(remote, space, deadline)
    await sync(local, space, deadline)
    assert.equal(local.resolveLanguage(did, local.language(did).conflict.version, 'space', randomUUID()), true)
    assert.equal(local.setting('language:backup:' + did), 'nl')
    assert.equal(local.language(did).locale, 'en')
    assert.equal(local.language(did).conflict, undefined)
    await sync(local, space, deadline)
    assert.equal(space.operations.size, 1)
    assert.equal(local.pending(did).length, 0)
  } finally { local.db.close(); remote.db.close() }
})

test('tombstones win over offline creation, survive cursor reset and stay in the original DID', async () => {
  const a = new Store(':memory:')
  const b = new Store(':memory:')
  try {
    const space = new TestSpace()
    add(a, deletedRide)
    add(b, completedRide)
    add(b, locale('nl'), other)
    await sync(a, space, deadline)
    await sync(b, space, deadline)
    assert.equal(space.files.size, 0)
    assert.equal(b.projection(did).deleted, true)
    assert.equal(b.projection(other).deleted, false)
    assert.equal(b.pending(other).length, 1)
    assert.equal(b.transfer(other, 'fit'), undefined)
    b.savePull(did, true, undefined, [], [])
    assert.equal(b.projection(did).deleted, true)
    add(b, completedRide)
    assert.equal(b.pending(did).length, 0)
  } finally { a.db.close(); b.db.close() }
})

test('missing ancestors, illegal causality and reused identities are handled transactionally', () => {
  const store = new Store(':memory:')
  const author = new Store(':memory:')
  try {
    add(author, locale('en'))
    add(author, locale('nl'))
    const [parent, child] = author.pending(did)
    const head = {rev: '1', state: new Uint8Array([0])}
    store.savePull(did, true, head, [], [child])
    assert.equal(store.projection(did).language.length, 0)
    store.savePull(did, false, head, [], [parent])
    assert.equal(store.projection(did).language[0].id, child.id)
    assert.throws(() => store.savePull(did, false, {...head, rev: '2'}, [], [
      {...parent, id: randomUUID()},
    ]), /OperationCollision/)
    assert.equal(store.cursor(did).rev, '1')
    assert.throws(() => validateOperation(child.id, {...child, parents: [child.id]}), /InvalidOperation/)
    assert.throws(() => store.savePull(did, false, {...head, rev: '2'}, [], [
      {...child, id: randomUUID(), sequence: 3, lamport: 1},
    ]), /InvalidCausality/)
    assert.equal(store.cursor(did).rev, '1')
  } finally { store.db.close(); author.db.close() }
})

test('portable settings detect concurrent edits from the last observed version', async () => {
  const local = new Store(':memory:')
  const remote = new Store(':memory:')
  try {
    const field = 'settings:riderPhysiology'
    const space = new TestSpace()
    const physiology = watts => op.riderPhysiology.$build({
      weightGrams: 75500, ftpMilliwatts: watts * 1000, maxHeartRateBpm: 191, ftpSource: 'manual',
    })
    local.stageConfiguration(did, physiology(200), [], randomUUID())
    await sync(local, space, deadline)
    await sync(remote, space, deadline)
    const basis = local.configuration(did, field).basis
    local.stageConfiguration(did, physiology(210), basis, randomUUID())
    remote.stageConfiguration(did, physiology(220), basis, randomUUID())
    remote.stageConfiguration(did, op.presentation.$build({ alwaysShowIntro: true }), [], randomUUID())
    await sync(remote, space, deadline)
    await sync(local, space, deadline)
    const conflict = local.configuration(did, field).conflict
    assert.deepEqual([conflict.local.ftpMilliwatts, conflict.space.ftpMilliwatts], [210000, 220000])
    assert.equal(local.configuration(did, 'settings:presentation').value.alwaysShowIntro, true)
    assert.equal(local.pending(did).length, 1)
    assert.equal(local.resolveConfiguration(did, field, 'stale', 'space', randomUUID()), false)
    assert.equal(local.resolveConfiguration(did, field, conflict.version, 'space', randomUUID()), true)
    assert.equal(local.configuration(did, field).value.ftpMilliwatts, 220000)
    assert.equal(local.pending(did).length, 0)
    assert.equal(local.configuration(other, field).value, null)
  } finally { local.db.close(); remote.db.close() }
})
