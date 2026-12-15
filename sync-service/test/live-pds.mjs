import assert from 'node:assert/strict'
import { randomUUID } from 'node:crypto'
import path from 'node:path'
import { createRequire } from 'node:module'
import { pathToFileURL } from 'node:url'
import { Client } from '@atproto/lex'
import { PersonalSpace } from '../dist/space.js'
import { sync } from '../dist/sync.js'
import { Store } from '../dist/store.js'
import { completedRide, deletedRide, files, fileKinds, fixtureRide, ride } from '../dist/model.js'

const devEnvRoot = process.argv[2]
assert.ok(devEnvRoot, 'Pass the directory where @atproto/dev-env was installed')
const resolve = createRequire(path.join(path.resolve(devEnvRoot), 'package.json')).resolve
const { TestNetworkNoAppView } = await import(pathToFileURL(resolve('@atproto/dev-env')))
await using net = await TestNetworkNoAppView.create()
const signal = AbortSignal.timeout(20000)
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
} finally {
  secondInstallation.db.close()
  store.db.close()
}
