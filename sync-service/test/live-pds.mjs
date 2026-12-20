import assert from 'node:assert/strict'
import { randomUUID } from 'node:crypto'
import path from 'node:path'
import { mkdir, mkdtemp, readFile, rm, writeFile } from 'node:fs/promises'
import os from 'node:os'
import { createRequire } from 'node:module'
import { pathToFileURL } from 'node:url'
import { Client } from '@atproto/lex'
import { PersonalSpace } from '../dist/space.js'
import { sync } from '../dist/sync.js'
import { Store } from '../dist/store.js'
import { readStagedRide, scopedDirectory } from '../dist/activity.js'
import { completedRide, deletedRide, files, fileKinds, fixtureRide, ride, op, derive, validTrainerRide } from '../dist/model.js'

const devEnvRoot = process.argv[2]
assert.ok(devEnvRoot, 'Pass the directory where @atproto/dev-env was installed')
const resolve = createRequire(path.join(path.resolve(devEnvRoot), 'package.json')).resolve
const { TestNetworkNoAppView } = await import(pathToFileURL(resolve('@atproto/dev-env')))
await using net = await TestNetworkNoAppView.create()
const signal = AbortSignal.timeout(45000)
const call = async (endpoint, { account, params, body } = {}) => {
  const url = new URL('/xrpc/' + endpoint, net.pds.url)
  url.search = new URLSearchParams(params ?? {})
  return await fetch(url, {
    method: body ? 'POST' : 'GET',
    headers: {
      ...(account && {authorization: 'Bearer ' + account.accessJwt}),
      ...(body && {'content-type': 'application/json'}),
    },
    body: body && JSON.stringify(body), signal,
  })
}
async function actor(name) {
  const response = await call('com.atproto.server.createAccount', {
    body: {handle: name + '.test', email: name + '@test.com', password: randomUUID()},
  })
  const body = await response.json()
  assert.equal(response.status, 200, JSON.stringify(body))
  return body
}
const owner = await actor('velodrome-owner')
const second = await actor('velodrome-second')
const space = new PersonalSpace(new Client({ did: owner.did, fetchHandler: (target, options) => {
  const headers = new Headers(options.headers)
  headers.set('authorization', 'Bearer ' + owner.accessJwt)
  return fetch(new URL(target, net.pds.url), {...options, headers})
}}), { fetch: (target, options) => {
  const request = new Request(target, options)
  const url = new URL(request.url)
  if (url.hostname === 'plc.directory') return fetch(new Request(new URL(url.pathname + url.search, net.plc.url), request))
  assert.equal(url.origin, new URL(net.pds.url).origin)
  return fetch(request)
}})
const store = new Store(':memory:')
const secondInstallation = new Store(':memory:')
try {
  store.append(owner.did, completedRide, randomUUID())
  await sync(store, space, signal)
  assert.equal(store.pending(owner.did).length, 0)
  await sync(store, space, signal)
  await sync(secondInstallation, space, signal)
  const spaceRef = 'at:space/' + owner.did + '/be.wielerpraat.velodrome.temp.space.personal/self'
  const publicRecord = await call('com.atproto.repo.getRecord', { params: {
    repo: owner.did, collection: ride.main.$type, rkey: fixtureRide.id,
  }})
  assert.ok(!publicRecord.ok)
  assert.equal((await publicRecord.json()).error, 'RecordNotFound')
  for (const kind of fileKinds) {
    const cid = files[kind].record.file.blob.ref.toString()
    assert.deepEqual(Buffer.from(secondInstallation.transfer(owner.did, kind).bytes), files[kind].bytes)
    for (const account of [undefined, second]) {
      const record = await call('com.atproto.space.getRecord', {account, params: {
        space: spaceRef, repo: owner.did, collection: ride.main.$type, rkey: fixtureRide.id,
      }})
      const blob = await call('com.atproto.space.getBlob', {account, params: {space: spaceRef, repo: owner.did, cid}})
      for (const response of [record, blob]) {
        assert.ok(!response.ok, 'private data was readable without owner credentials')
        const { error } = await response.json()
        assert.ok(['AuthMissing', 'AuthRequired', 'Forbidden', 'RepoNotFound'].includes(error), error)
        console.log(kind, account ? 'second account' : 'anonymous', response.status, error)
      }
    }
    const publicBlob = await call('com.atproto.sync.getBlob', {params: {did: owner.did, cid}})
    assert.ok(!publicBlob.ok)
    assert.equal((await publicBlob.json()).error, 'BlobNotFound')
    console.log(kind, 'private bytes match, public blob HTTP', publicBlob.status)
  }
  store.stageLanguage(owner.did, 'en', randomUUID())
  secondInstallation.stageLanguage(owner.did, 'nl', randomUUID())
  await sync(store, space, signal)
  await sync(secondInstallation, space, signal)
  const { conflict } = secondInstallation.language(owner.did)
  assert.deepEqual([conflict?.local, conflict?.space], ['nl', 'en'])
  assert.equal(secondInstallation.pending(owner.did).length, 1)
  assert.equal(secondInstallation.resolveLanguage(owner.did, conflict.version, 'share', randomUUID()), true)
  await sync(secondInstallation, space, signal)
  await sync(store, space, signal)
  assert.equal(store.language(owner.did).locale, 'nl')
  assert.equal(store.language(owner.did).conflict, undefined)
  console.log('The explicit language choice converged across both installations')
  store.append(owner.did, deletedRide, randomUUID())
  await sync(store, space, signal)
  await sync(secondInstallation, space, signal)
  assert.ok(secondInstallation.projection(owner.did).deleted)
  for (const kind of fileKinds) assert.equal(secondInstallation.transfer(owner.did, kind), undefined)
  console.log('The deletion marker cleared both downloaded files on the second installation')

  if (process.argv[3]) {
    const manifest = JSON.parse(await readFile(process.argv[3], 'utf8'))
    const root = await mkdtemp(path.join(os.tmpdir(), 'velodrome-measured-pds-'))
    const replicaRoot = await mkdtemp(path.join(os.tmpdir(), 'velodrome-replica-pds-'))
    try {
      const job = randomUUID()
      const stagedPath = path.join(scopedDirectory(root, 'staging', owner.did), job)
      await mkdir(stagedPath, {recursive:true})
      await writeFile(path.join(stagedPath, 'ride.json'), JSON.stringify(manifest))
      for (const kind of fileKinds) await writeFile(path.join(stagedPath, 'track.' + kind), files[kind].bytes)
      const staged = readStagedRide(root, owner.did, job, manifest.ride.id)
      store.stageRide(owner.did, staged.job, staged.change, job, staged.omnium)
      for (const value of Object.values(manifest.configuration)) {
        const input = op.configuration.parse({ $type:op.configuration.$type, value })
        store.stageConfiguration(owner.did, input.value, [], randomUUID())
      }
      await sync(store, space, signal, undefined, root)
      await sync(secondInstallation, space, signal, undefined, replicaRoot)
      const scoped = scopedDirectory(replicaRoot, 'received', owner.did)
      const copy = JSON.parse(await readFile(path.join(scoped, manifest.ride.id, 'ride.json')))
      assert.equal(copy.venue.venueId, 'gent')
      assert.equal(copy.race.performance.rank, 1)
      assert.equal(copy.race.category.participants, 8)
      assert.deepEqual(copy.race.omniumStanding, {rank:1, points:40, participants:8, completedEvents:1})
      for (const kind of fileKinds) assert.deepEqual(await readFile(path.join(scoped, manifest.ride.id, 'track.' + kind)), files[kind].bytes)
      const snapshotFilename = path.join(scoped, 'omnium', manifest.omnium.id + '.json')
      const first = JSON.parse(await readFile(snapshotFilename))
      assert.deepEqual(first.standings, [manifest.omnium])
      assert.equal(first.standings[0].stages[0].rideId, copy.id)
      assert.equal(Object.keys(secondInstallation.configurationFields(owner.did)).length, 7)
      assert.deepEqual(secondInstallation.configurationFields(owner.did)['settings:riderPhysiology'].value,
        manifest.configuration['settings:riderPhysiology'])
      const power = op.riderPowerRecords.$build({resetAtMs:0, efforts:[
        {durationSeconds:5, averagePowerMilliwatts:351875, recordedAtMs:Date.parse(copy.endedAt), rideId:copy.id},
      ]})
      store.stageConfiguration(owner.did, power, [], randomUUID())
      const powerOperation = store.pending(owner.did).find(row =>
        row.change.$type === op.configuration.$type && row.change.value.$type === op.riderPowerRecords.$type)
      assert.ok(powerOperation)
      await sync(store, space, signal, undefined, root)
      await sync(secondInstallation, space, signal, undefined, replicaRoot)
      assert.deepEqual(secondInstallation.configurationFields(owner.did)['settings:riderPowerRecords'].value, power)
      assert.equal(secondInstallation.configurationFields(second.did)['settings:riderPowerRecords'], undefined)
      const publicPower = await call('com.atproto.repo.getRecord', {params:{
        repo:owner.did, collection:op.main.$type, rkey:powerOperation.id,
      }})
      assert.equal((await publicPower.json()).error, 'RecordNotFound')
      const anonymous = await call('com.atproto.repo.getRecord',{params:{ repo: owner.did, collection: ride.main.$type, rkey:copy.id }})
      assert.equal((await anonymous.json()).error, 'RecordNotFound')

      const virtual = { ...manifest.ride, id:derive('test', 'virtual-trainer'), kind:'freeRide',
        powerSource:'manual', powerProvenance:'simulated', trainerVirtual:true, controlMode:'trainer', partial:true }
      delete virtual.race
      delete virtual.omniumId
      assert.throws(() => validTrainerRide({ ...virtual, trainerVirtual:false }, virtual.id))
      assert.throws(() => validTrainerRide({ ...virtual, controlMode:'keyboard' }, virtual.id))
      const virtualJob = randomUUID()
      const virtualPath = path.join(scopedDirectory(root, 'staging', owner.did), virtualJob)
      await mkdir(virtualPath, {recursive:true})
      await writeFile(path.join(virtualPath, 'ride.json'), JSON.stringify({ride:virtual}))
      for (const kind of fileKinds) await writeFile(path.join(virtualPath, 'track.' + kind), files[kind].bytes)
      const stagedVirtual = readStagedRide(root, owner.did, virtualJob, virtual.id)
      assert.deepEqual(store.rideConsent(owner.did), {mode:'all'})
      store.setRideConsent(owner.did, 'all')
      store.stageRide(owner.did, stagedVirtual.job, stagedVirtual.change, virtualJob, undefined, true)
      store.setRideConsent(owner.did, 'manual')
      await sync(store, space, signal, undefined, root)
      assert.equal(store.pending(owner.did).length, 1, 'Autosync off holds the ride in SQLite')
      assert.deepEqual(store.rideConsent(second.did), {mode:'all'}, 'Each signed-in account defaults to automatic sync')
      store.setRideConsent(owner.did, 'all')
      const failedUpload = {
        did:space.did, ensure:space.ensure.bind(space), pull:space.pull.bind(space),
        download:space.download.bind(space), receive:space.receive.bind(space),
        async push(operation, ...args) {
          if (operation.change.rideId === virtual.id) throw new Error('simulated upload failure')
          return space.push(operation, ...args)
        },
      }
      store.stageLanguage(owner.did, 'en', randomUUID())
      await sync(store, failedUpload, signal, undefined, root)
      assert.deepEqual(store.failedRides(owner.did), [virtual.id])
      assert.equal(store.pending(owner.did).length, 1, 'A failed ride does not block other writes')
      store.setRideConsent(owner.did, 'manual')
      assert.equal(store.retryRide(owner.did, virtual.id), true)
      await sync(store, space, signal, undefined, root)
      await sync(secondInstallation, space, signal, undefined, replicaRoot)
      assert.equal(store.pending(owner.did).length, 0)
      assert.deepEqual(store.failedRides(owner.did), [])
      const virtualCopy = JSON.parse(await readFile(path.join(scoped, virtual.id, 'ride.json')))
      assert.equal(virtualCopy.trainerVirtual, true)
      assert.equal(virtualCopy.powerProvenance, 'simulated')
      assert.equal(virtualCopy.partial, true)
      for (const kind of fileKinds) assert.deepEqual(await readFile(path.join(scoped, virtual.id, 'track.' + kind)), files[kind].bytes)
      const publicVirtual = await call('com.atproto.repo.getRecord', {params:{repo:owner.did, collection:ride.main.$type, rkey:virtual.id}})
      assert.equal((await publicVirtual.json()).error, 'RecordNotFound')
      console.log('Virtual trainer ride, automatic preference, manual retry and private files verified')

      const next = structuredClone(first.standings[0])
      next.stages.push({ ...next.stages[0], discipline:'tempo', attemptId:derive('test','tempo'), rideId:undefined })
      delete next.stages[1].rideId
      next.lastSeenAt = new Date(Date.parse(next.lastSeenAt) + 60_000).toISOString()
      const operation = randomUUID()
      secondInstallation.stageOmnium(owner.did, op.omniumProgress.$build(next), operation)
      await sync(secondInstallation, space, signal, undefined, replicaRoot)
      await sync(store, space, signal, undefined, root)
      const inFirst = JSON.parse(await readFile(path.join(scopedDirectory(root, 'received', owner.did), 'omnium', manifest.omnium.id + '.json')))
      assert.equal(inFirst.standings.length, 1)
      assert.equal(inFirst.standings[0].stages.length, 2)
      store.stageRide(owner.did, staged.job, staged.change, job, staged.omnium)
      assert.equal(store.pending(owner.did).length, 0, 'Replaying a submitted ride must not roll back omnium progress')
      console.log('Measured race in Gent, original files, configuration, private power records and Omnium progress round-trip')
    } finally { await rm(root,{force:true,recursive:true}); await rm(replicaRoot,{force:true,recursive:true}) }
  }
} finally {
  secondInstallation.db.close()
  store.db.close()
}
