import assert from 'node:assert/strict'
import { test } from 'node:test'
import { randomUUID } from 'node:crypto'
import { mkdtemp, rm } from 'node:fs/promises'
import os from 'node:os'
import path from 'node:path'
import { Store } from '../dist/store.js'
import { sync } from '../dist/sync.js'
import { op, files, fileKinds, completedRide, deletedRide, fixtureRide, derive, validateOperation } from '../dist/model.js'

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

test('legacy per-DID restrictions still apply when explicitly set by an older client', async t => {
  const directory = await mkdtemp(path.join(os.tmpdir(), 'velodrome-ride-consent-'))
  const database = path.join(directory, 'db.sqlite')
  let store = new Store(database)
  t.after(async () => { store.db.close(); await rm(directory, {recursive:true, force:true}) })
  const space = new TestSpace()
  const specimen = name => {
    const id = derive('consent-test', name)
    return {
      job:{record:{...fixtureRide,id},fit:files.fit.bytes,samples:files.samples.bytes},
      change:op.completedRide.$build({rideId:id, fitId:derive('fit',id), samplesId:derive('samples',id)}),
    }
  }
  const stage = ({job,change}, proof) => store.stageRide(did,job,change,randomUUID(),undefined,true,proof)
  const old = specimen('historic')
  const fresh = specimen('after-choice')
  store.set('autoRides:' + did, '1')
  store.setRideConsent(did,'manual')
  store.setRideConsent(other,'manual')
  assert.throws(() => stage(old), /RideConsentRequired/)
  // Simulate an automatic job left in SQLite by the former default-on app.
  store.stageRide(did,old.job,old.change,randomUUID())
  store.db.prepare('UPDATE ride_jobs SET automatic=1 WHERE did=?').run(did)
  store.db.exec('ALTER TABLE ride_jobs DROP COLUMN consent')
  store.db.close()
  store = new Store(database)
  await sync(store,space,deadline)
  assert.equal(space.operations.size,0)
  const {token} = store.setRideConsent(did,'new')
  assert.equal(store.setRideConsent(did,'new').token,token)
  assert.throws(() => stage(old), /RideConsentRequired/)
  assert.throws(() => store.stageRide(other,fresh.job,fresh.change,randomUUID(),undefined,true,token), /RideConsentRequired/)
  stage(fresh,token)
  store.db.close()
  store = new Store(database)
  assert.deepEqual(store.rideConsent(did), {mode:'new',token})
  assert.equal(store.rideMayPush(did,old.job.record.id),false)
  await sync(store,space,deadline)
  assert.deepEqual([...space.operations.values()].map(row => row.change.rideId), [fresh.job.record.id])
  store.setRideConsent(did,'manual')
  assert.throws(() => stage(specimen('manual-mode'),token), /RideConsentRequired/)
  assert.equal(store.retryRide(did,old.job.record.id),true)
  await sync(store,space,deadline)
  assert.equal(space.operations.size,2)
  store.setRideConsent(did,'all')
  stage(specimen('all-mode'))
  store.setRideConsent(did,'new')
  assert.notEqual(store.rideConsent(did).token,token)
  await sync(store,space,deadline)
  assert.equal(space.operations.size,2,'A previous all-rides job is held after switching to new-only')
  store.setRideConsent(did,'all')
  await sync(store,space,deadline)
  assert.equal(space.operations.size,3)
})

test('sign-in defaults to automatic rides and upgrades former opt-in settings once', async t => {
  const directory = await mkdtemp(path.join(os.tmpdir(), 'velodrome-default-sync-'))
  const database = path.join(directory, 'db.sqlite')
  let store = new Store(database)
  t.after(async () => { store.db.close(); await rm(directory, {recursive:true, force:true}) })
  store.activate(did, 'rider.example')
  assert.equal(store.account().auto, 1)
  assert.deepEqual(store.rideConsent(did), {mode:'all'})
  const job = {record:fixtureRide, fit:files.fit.bytes, samples:files.samples.bytes}
  store.stageRide(did, job, completedRide, randomUUID(), undefined, true)
  assert.equal(store.rideMayPush(did, fixtureRide.id), true)
  // Recreate a database from the release that exposed opt-in controls.
  store.db.prepare("DELETE FROM local WHERE key='automaticPersonalSync'").run()
  store.auto(did, false)
  store.setRideConsent(did, 'manual')
  store.db.close()
  store = new Store(database)
  assert.equal(store.account().auto, 1)
  assert.deepEqual(store.rideConsent(did), {mode:'all'})
  assert.equal(store.rideMayPush(did, fixtureRide.id), true)
  store.db.close()
  store = new Store(database)
  assert.equal(store.account().auto, 1)
  assert.deepEqual(store.rideConsent(did), {mode:'all'})
  store.activate(other, 'second.example')
  assert.equal(store.account().auto, 1)
  assert.deepEqual(store.rideConsent(other), {mode:'all'})
  assert.equal(store.pending(other).length, 0, 'Another account has its own queue')
})

test('power snapshots combine saved durations across installations and honor the latest reset', async t => {
  const first = new Store(':memory:')
  const second = new Store(':memory:')
  t.after(() => { first.db.close(); second.db.close() })
  const space = new TestSpace()
  const field = 'settings:riderPowerRecords'
  const effort = (durationSeconds, averagePowerMilliwatts, recordedAtMs = 100) => ({
    durationSeconds, averagePowerMilliwatts, recordedAtMs, rideId:derive('power-record', String(averagePowerMilliwatts)),
  })
  const save = (store, efforts, resetAtMs = 0) => store.stageConfiguration(did,
    op.riderPowerRecords.$build({efforts, resetAtMs}), randomUUID())
  save(first,[effort(5,400125)])
  save(second,[effort(5,350000),effort(30,300000)])
  await sync(first,space,deadline)
  await sync(second,space,deadline)
  await sync(first,space,deadline)
  assert.deepEqual(first.configuration(did,field).value.efforts.map(row => row.averagePowerMilliwatts), [400125,300000])
  assert.equal(first.configuration(other,field).value,null)
  assert.equal(first.configuration(did,field).basis.length,2)
  save(first,first.configuration(did,field).value.efforts)
  await sync(first,space,deadline)
  assert.equal(first.configuration(did,field).basis.length,1, 'The merged snapshot is available as one head for the website')
  save(second,[],200)
  await sync(second,space,deadline)
  save(first,[effort(5,900000,150)])
  await sync(first,space,deadline)
  assert.deepEqual(first.configuration(did,field).value.efforts,[])
  save(first,[effort(5,320000,300)],200)
  await sync(first,space,deadline)
  assert.equal(first.configuration(did,field).value.efforts[0].averagePowerMilliwatts,320000)
})

test('segment times of every computer are kept, fastest first, with the splits of the very best', async t => {
  const first = new Store(':memory:')
  const second = new Store(':memory:')
  t.after(() => { first.db.close(); second.db.close() })
  const space = new TestSpace()
  const field = 'settings:riderSegmentTimes:stockeu'
  const time = (durationMs, recordedAtMs) => ({durationMs, recordedAtMs, averagePowerMilliwatts:300000, averageSpeedMmPerSecond:4000, bidon:false, wet:false})
  const save = (store, times, bestSplitsMs = [], segmentId = 'stockeu') => store.stageConfiguration(did,
    op.riderSegmentTimes.$build({segmentId, times, bestSplitsMs}), randomUUID())
  const seconds = store => store.configuration(did, field).value.times.map(row => row.durationMs)
  save(first, [time(150000, 1), time(160000, 2)], [0, 3000, 6000])
  save(first, [time(90000, 3)], [], 'redoute')
  save(second, [time(140000, 4)], [0, 2500, 5200])
  await sync(first, space, deadline)
  await sync(second, space, deadline)
  await sync(first, space, deadline)
  for (const store of [first, second]) {
    assert.deepEqual(seconds(store), [140000, 150000, 160000])
    assert.deepEqual(store.configuration(did, field).value.bestSplitsMs, [0, 2500, 5200])
    assert.equal(store.conflicts(did), 0)
  }
  assert.deepEqual(second.configuration(did, 'settings:riderSegmentTimes:redoute').value.times, [time(90000, 3)], 'Each segment is a group of its own')
  assert.equal(first.configuration(other, field).value, null)
  save(first, first.configuration(did, field).value.times, [0, 2500, 5200])
  await sync(first, space, deadline)
  assert.equal(first.configuration(did, field).basis.length, 1, 'The merged list becomes one head')
  save(second, Array.from({length:10}, (_, i) => time(130000 + i, 10 + i)), [0, 2000])
  await sync(second, space, deadline)
  await sync(first, space, deadline)
  assert.equal(seconds(first).length, 10)
  assert.equal(seconds(first).at(-1), 130009, 'Only the ten fastest remain')
  save(first, [time(150000, 1)])
  assert.equal(seconds(first).at(-1), 130009, 'An older list drops nothing')
  await sync(first, space, deadline)
  const count = space.operations.size
  save(first, [time(150000, 1)])
  await sync(first, space, deadline)
  assert.equal(space.operations.size, count, 'An older list on another computer changes nothing')
  for (const wrong of [{segmentId:'../x', times:[time(1, 1)], bestSplitsMs:[]}, {segmentId:'stockeu', times:[], bestSplitsMs:[]},
    {segmentId:'stockeu', times:[time(2, 1), time(1, 1)], bestSplitsMs:[]}, {segmentId:'stockeu', times:[time(2, 1)], bestSplitsMs:[5, 4]}]) {
    assert.throws(() => first.stageConfiguration(did, op.riderSegmentTimes.$build(wrong), randomUUID()), /InvalidConfiguration/)
  }
})

const raceField = 'settings:racePreferences'
const preferences = (venueId, aiDifficultyPermille = 700, keirinDernyPermille = 800) =>
  op.racePreferences.$build({venueId, aiDifficultyPermille, keirinDernyPermille})

test('track and difficulty choices replace observed cloud values without a conflict', async t => {
  const first = new Store(':memory:')
  const second = new Store(':memory:')
  t.after(() => { first.db.close(); second.db.close() })
  const space = new TestSpace()
  first.stageConfiguration(did, preferences('velodrome'), randomUUID())
  await sync(first, space, deadline)
  await sync(second, space, deadline)
  first.stageConfiguration(did, preferences('gent', 850, 900), randomUUID())
  await sync(first, space, deadline)
  await sync(second, space, deadline)
  const chosen = preferences('roubaix', 750, 950)
  second.stageConfiguration(did, chosen, randomUUID())
  assert.equal(second.heads(did, raceField).length, 1)
  await sync(second, space, deadline)
  await sync(first, space, deadline)
  for (const store of [first, second]) {
    assert.deepEqual(store.configuration(did, raceField).value, chosen)
    assert.equal(store.conflicts(did), 0)
    assert.equal(store.pending(did).length, 0)
    assert.equal(store.configuration(other, raceField).value, null)
  }
  const count = space.operations.size
  second.stageConfiguration(did, chosen, randomUUID())
  await sync(second, space, deadline)
  assert.equal(space.operations.size, count, 'Unchanged menu choices do not create repeated writes')
})

test('existing offline preference conflicts converge to the latest save after restart and retry', async t => {
  const directory = await mkdtemp(path.join(os.tmpdir(), 'velodrome-preferences-'))
  const database = path.join(directory, 'db.sqlite')
  let first = new Store(database)
  const second = new Store(':memory:')
  t.after(async () => { first.db.close(); second.db.close(); await rm(directory, {recursive:true, force:true}) })
  const space = new TestSpace()
  const record = (store, value, createdAt, lamport) => op.main.$build({
    id:randomUUID(), installation:store.installation, sequence:1, lamport, parents:[], createdAt,
    change:op.configuration.$build({value}),
  })
  // The older save can have a higher logical clock after unrelated account edits.
  const older = record(first, preferences('velodrome'), '2026-01-01T10:00:00Z', 20)
  const chosen = preferences('roubaix', 900, 1000)
  const newer = record(second, chosen, '2026-01-01T11:00:00Z', 2)
  first.ingest(did, [older], true)
  second.ingest(did, [newer], true)
  // A former "keep locally" choice must no longer disable preference sharing.
  first.set(did + ':' + raceField + ':local', JSON.stringify(preferences('gent')))
  first.db.prepare('INSERT INTO conflicts VALUES (?,?,?)').run(did, raceField, JSON.stringify([older, newer]))
  first.db.close()
  first = new Store(database)
  assert.equal(first.conflicts(did), 0, 'Legacy conflict counters are cleared on opening the database')
  space.lostResponse = true
  await assert.rejects(sync(first, space, deadline), /crash after remote write/)
  await sync(second, space, deadline)
  await sync(first, space, deadline)
  for (const store of [first, second]) {
    assert.deepEqual(store.configuration(did, raceField).value, chosen)
    assert.equal(store.conflicts(did), 0)
    assert.equal(store.pending(did).length, 0)
  }
  assert.equal(space.operations.size, 2, 'An ambiguous upload is not duplicated')
  const next = preferences('gent', 650, 850)
  first.stageConfiguration(did, next, randomUUID())
  assert.deepEqual(first.heads(did, raceField)[0].parents.sort(), [older.id, newer.id].sort())
  await sync(first, space, deadline)
  await sync(second, space, deadline)
  assert.deepEqual(second.configuration(did, raceField).value, next)
})

test('simultaneous preference saves have the same automatic winner on every installation', async t => {
  const first = new Store(':memory:')
  const second = new Store(':memory:')
  t.after(() => { first.db.close(); second.db.close() })
  const space = new TestSpace()
  const records = [first, second].map((store, i) => op.main.$build({
    id:randomUUID(), installation:store.installation, sequence:1, lamport:1, parents:[],
    createdAt:'2026-01-01T10:00:00Z',
    change:op.configuration.$build({value:preferences(i ? 'roubaix' : 'gent')}),
  }))
  first.ingest(did, [records[0]], true)
  second.ingest(did, [records[1]], true)
  await sync(first, space, deadline)
  await sync(second, space, deadline)
  await sync(first, space, deadline)
  const winner = first.configuration(did, raceField).value
  assert.deepEqual(second.configuration(did, raceField).value, winner)
  first.stageConfiguration(did, winner, randomUUID())
  assert.equal(first.configuration(did, raceField).basis.length, 1, 'A save consolidates all competing versions')
  await sync(first, space, deadline)
  await sync(second, space, deadline)
  assert.deepEqual(second.configuration(did, raceField).value, winner)
  assert.equal(second.conflicts(did), 0)
})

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

test('an offline omnium survives restart and reaches another laptop without manual sync', async t => {
  const directory = await mkdtemp(path.join(os.tmpdir(), 'velodrome-offline-omnium-'))
  const database = path.join(directory, 'db.sqlite')
  let first = new Store(database)
  const second = new Store(':memory:')
  t.after(async () => { first.db.close(); second.db.close(); await rm(directory, {recursive:true, force:true}) })
  first.activate(did, 'rider.example')
  const originId = 'omnium_offline'
  const id = derive('legacy', 'race.omnium', originId)
  const riders = ['belgium','france','italy','spain','germany','netherlands','denmark','portugal'].map((country, index) => ({
    id:derive('participant',id,'rider_'+index), legacyRiderId:'rider_'+index,
    isPlayer:index === 0, displayName:'Rider '+index, country, appearance:{},
  }))
  const checkpoint = op.omniumProgress.$build({id, originId, status:'active', format:'short', strengthPermille:850,
    riders, stages:[], energy:[], overall:riders.map(rider => ({riderId:rider.id,rank:1,points:0})),
    lastSeenAt:'2026-12-20T14:00:00Z'})
  const requestId = randomUUID()
  first.stageOmnium(did, checkpoint, requestId)
  const space = new TestSpace()
  space.offline = true
  await assert.rejects(sync(first,space,deadline), /offline/)
  first.db.close()
  first = new Store(database)
  assert.equal(first.pending(did).length,1)
  space.offline = false
  await sync(first,space,deadline)
  await sync(second,space,deadline)
  assert.equal(first.pending(did).length,0)
  assert.deepEqual(second.heads(did,'omnium:'+id).map(row => row.change),[checkpoint])
  await sync(first,space,deadline)
  assert.equal(space.operations.size,1,'Retries do not duplicate the original checkpoint')
})

const saved = (store, change, createdAt, lamport = 1) => op.main.$build({
  id:randomUUID(), installation:store.installation, sequence:1, lamport, parents:[], createdAt, change,
})

test('the last saved language wins on every installation without a decision', async t => {
  const directory = await mkdtemp(path.join(os.tmpdir(), 'velodrome-language-'))
  const database = path.join(directory, 'db.sqlite')
  let a = new Store(database)
  const b = new Store(':memory:')
  t.after(async () => { a.db.close(); b.db.close(); await rm(directory, {recursive:true, force:true}) })
  const space = new TestSpace()
  // The older save can have a higher logical clock after unrelated account edits.
  a.ingest(did, [saved(a, locale('en'), '2026-01-01T10:00:00Z', 20)], true)
  b.ingest(did, [saved(b, locale('nl'), '2026-01-01T11:00:00Z')], true)
  // A former "keep on this device" choice no longer keeps the language back.
  a.set('language:local:' + did, 'en')
  a.db.prepare('INSERT INTO conflicts VALUES (?,?,?)').run(did, 'language', '[]')
  a.db.close()
  a = new Store(database)
  assert.equal(a.conflicts(did), 0, 'Old conflict counters are cleared on opening the database')
  add(b, completedRide)
  await sync(a, space, deadline)
  await sync(b, space, deadline)
  await sync(a, space, deadline)
  for (const store of [a, b]) {
    assert.equal(store.language(did), 'nl')
    assert.equal(store.conflicts(did), 0)
    assert.equal(store.pending(did).length, 0)
    assert.equal(store.projection(did).ride.length, 1)
  }
  for (const kind of fileKinds) assert.deepEqual(Buffer.from(a.transfer(did, kind).bytes), files[kind].bytes)
  a.stageLanguage(did, 'en', randomUUID())
  assert.equal(a.pending(did).at(-1).parents.length, 2, 'A new choice replaces every version received so far')
  await sync(a, space, deadline)
  await sync(b, space, deadline)
  assert.equal(b.language(did), 'en')
  const count = space.operations.size
  b.stageLanguage(did, 'en', randomUUID())
  await sync(b, space, deadline)
  assert.equal(space.operations.size, count, 'The same language is not written again')
  assert.equal(b.language(other), undefined)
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

test('concurrent edits of any setting converge to the last save', async t => {
  const local = new Store(':memory:')
  const remote = new Store(':memory:')
  t.after(() => { local.db.close(); remote.db.close() })
  const space = new TestSpace()
  const setting = value => op.configuration.$build({value})
  const side = (aiRiderId, strength) => ({opponent:'ai', aiRiderId, aiStrengthPermille:strength, replayStrengthPermille:800})
  const pursuit = rider => op.pursuitPreferences.$build({individual:side(rider,1000), teamThree:side('belgium',800),
    teamFour:side('',800), teamSize:3, individualDistanceMm:4000000, teamDistanceMm:1000000})
  const madison = (advancedUnlocked, lastAttempts) =>
    op.madisonProgress.$build({progress:{advancedUnlocked, lastAttempts, lastSuccesses:1}})
  let sequence = 0
  const record = (store, value, createdAt, lamport) => ({...saved(store, setting(value), createdAt, lamport), sequence:++sequence})
  local.ingest(did, [record(local, pursuit('rider_07'), '2026-01-02T10:00:00Z', 1),
    record(local, madison(false, 5), '2026-01-02T10:00:00Z', 2)], true)
  remote.ingest(did, [record(remote, pursuit('demo_rider_01'), '2026-01-01T10:00:00Z', 8),
    record(remote, madison(true, 3), '2026-01-01T10:00:00Z', 9)], true)
  // Former choices for one device must not disable sharing.
  local.set(did + ':settings:pursuitPreferences:local', JSON.stringify(pursuit('old')))
  await sync(local, space, deadline)
  await sync(remote, space, deadline)
  await sync(local, space, deadline)
  for (const store of [local, remote]) {
    assert.deepEqual(store.configuration(did, 'settings:pursuitPreferences').value, pursuit('rider_07'))
    assert.deepEqual(store.configuration(did, 'settings:madisonProgress').value, madison(true, 5), 'An unlock is never lost')
    assert.equal(store.pending(did).length, 0)
    assert.equal(store.conflicts(did), 0)
  }
  remote.stageConfiguration(did, pursuit('rider_09'), randomUUID())
  assert.equal(remote.configuration(did, 'settings:pursuitPreferences').basis.length, 1)
  await sync(remote, space, deadline)
  await sync(local, space, deadline)
  assert.deepEqual(local.configuration(did, 'settings:pursuitPreferences').value, pursuit('rider_09'))
  assert.equal(local.configuration(other, 'settings:pursuitPreferences').value, null)
})

test('catalogue deltas sync per rider, retry offline and preserve deletion/reset without uploading defaults', async t => {
  const directory = await mkdtemp(path.join(os.tmpdir(), 'velodrome-catalogue-'))
  const filename = path.join(directory, 'first.sqlite')
  let first = new Store(filename)
  const second = new Store(':memory:')
  t.after(async () => { first.db.close(); second.db.close(); await rm(directory, {recursive:true,force:true}) })
  const space = new TestSpace()
  const delta = (riderId, values = [], kind = 'standard') => op.catalogRiderDelta.$build({riderId,kind,values,cleared:[]})
  const field = id => 'settings:catalogRiderDelta:' + id
  assert.equal(first.pending(did).length, 0, 'No operation for an unchanged catalogue')
  const change = delta('rider_01', [{key:'name',text:'Renamed rider'}])
  const request = randomUUID()
  first.stageConfiguration(did, change, request)
  first.db.close(); first = new Store(filename)
  space.offline = true
  await assert.rejects(sync(first, space, deadline), /offline/)
  assert.equal(first.pending(did)[0].id, request)
  space.offline = false; space.lostResponse = true
  await assert.rejects(sync(first, space, deadline), /crash after remote write/)
  await sync(first, space, deadline)
  await sync(second, space, deadline)
  assert.equal(space.operations.size, 1, 'An uncertain write is not duplicated')
  assert.deepEqual(second.configuration(did,field('rider_01')).value,change)
  assert.equal(second.configuration(other,field('rider_01')).value,null)
  assert.equal(JSON.stringify([...space.operations.values()]).includes('rider_02'),false,'Unchanged riders absent')
  first.stageConfiguration(did,delta('rider_01',[{key:'name',text:'First device'}]), randomUUID())
  second.stageConfiguration(did,delta('rider_02',[{key:'cp_factor',number:1100000}]), randomUUID())
  await sync(second,space,deadline); await sync(first,space,deadline); await sync(second,space,deadline)
  assert.equal(first.configuration(did,field('rider_02')).value.values[0].number,1100000)
  first.stageConfiguration(did,delta('rider_01',[{key:'name',text:'Concurrent A'}]), randomUUID())
  second.stageConfiguration(did,delta('rider_01',[{key:'name',text:'Concurrent B'}]), randomUUID())
  await sync(second,space,deadline); await sync(first,space,deadline)
  await sync(second,space,deadline)
  assert.deepEqual(first.configuration(did,field('rider_01')).value,second.configuration(did,field('rider_01')).value)
  assert.equal(first.pending(did).length + second.pending(did).length,0,'Concurrent rider edits do not hold back any upload')
  first.stageConfiguration(did,delta('rider_01'), randomUUID())
  first.stageConfiguration(did,delta('rider_02',[],'deleted'), randomUUID())
  const custom = delta('ai_201_abc',[{key:'name',text:'Custom rider'},{key:'profile',text:'tt'},{key:'country',text:'belgium'}],'custom')
  first.stageConfiguration(did,custom, randomUUID())
  await sync(first,space,deadline); await sync(second,space,deadline)
  assert.deepEqual(second.configuration(did,field('rider_01')).value.values,[])
  assert.equal(second.configuration(did,field('rider_02')).value.kind,'deleted')
  assert.deepEqual(second.configuration(did,field('ai_201_abc')).value,custom)
  for (const invalid of [
    delta('player'), delta('../../local'),
    delta('rider_01',[{key:'skinsuit_png',text:'/private/secret.png'}]),
    delta('rider_01',[{key:'name',number:123}]),
    delta('rider_01',[{key:'cp_factor',number:1000000000}]),
    delta('rider_01',[{key:'name',text:'A'},{key:'name',text:'B'}]),
    delta('ai_incomplete',[],'custom'),
  ]) assert.throws(() => first.stageConfiguration(did,invalid, randomUUID()), /InvalidConfiguration/)
})


test('private sprint checkpoints retain divergent offline results and isolate accounts', async t => {
  const first = new Store(':memory:')
  const second = new Store(':memory:')
  t.after(() => { first.db.close(); second.db.close() })
  const space = new TestSpace()
  const origin = '0fc64b496f028018f56ef2413ea8f541'
  const id = derive('legacy', 'race.sprintTournament', origin)
  const field = 'sprint:' + id
  const hashEvent = n => n.toString(16).padStart(64, '0')
  const state = (events, clock, status = 'active') => {
    const journal = events.map(hashEvent)
    const entrants = Object.fromEntries(Array.from({length: 8}, (_, i) => ['r' + i, {name: 'Rider ' + i}]))
    return op.sprintProgress.$build({ id, version: 1, journal, stateJson: JSON.stringify({
      id: origin, clock, journal, entrants, player: 'r0', status, phase: 'knockout'
    }) })
  }
  first.stageSprint(did, state([1, 2], 0), randomUUID())
  await sync(first, space, deadline)
  await sync(second, space, deadline)
  first.stageSprint(did, state([1, 2, 3], 90, 'paused'), randomUUID())
  second.stageSprint(did, state([1, 2, 4], 85), randomUUID())
  await sync(first, space, deadline)
  await sync(second, space, deadline)
  await sync(first, space, deadline)
  first.stageSprint(did, state([1, 2, 3, 5], 165), randomUUID())
  await sync(first, space, deadline)
  await sync(second, space, deadline)
  for (const store of [first, second]) {
    const heads = store.heads(did, field)
    assert.equal(heads.length, 2)
    assert.deepEqual(new Set(heads.map(row => row.change.journal.at(-1))), new Set([hashEvent(4), hashEvent(5)]))
    assert.equal(store.heads(other, field).length, 0)
    assert.equal(store.published(other).length, 0)
    assert.equal(store.published(did).filter(row => row.change.id === id).length, 2)
    assert.throws(() => store.stageSprint(did, {...state([1, 2], 0), stateJson: '{}'}, randomUUID()), /InvalidSprint/)
  }
})
