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

test('independent groups merge, concurrent languages survive and can be resolved', async () => {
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
    assert.equal(a.conflicts(did), 1)
    assert.deepEqual(a.projection(did).language.map(row => row.change.locale).sort(), ['en', 'nl'])
    assert.equal(a.projection(did).ride.length, 1)
    for (const kind of fileKinds) assert.deepEqual(Buffer.from(a.transfer(did, kind).bytes), files[kind].bytes)
    add(a, locale('en'))
    assert.equal(a.pending(did)[0].parents.length, 2)
    await sync(a, space, deadline)
    await sync(b, space, deadline)
    assert.equal(b.conflicts(did), 0)
    assert.equal(b.projection(did).language[0].change.locale, 'en')
  } finally { a.db.close(); b.db.close() }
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
