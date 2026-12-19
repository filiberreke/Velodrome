import assert from 'node:assert/strict'
import { randomUUID } from 'node:crypto'
import { test } from 'node:test'
import { Client, lexToJson } from '@atproto/lex'
import { PersonalSpace } from '../dist/space.js'
import { Store } from '../dist/store.js'
import { completedRide, files, fileKinds, op } from '../dist/model.js'

const owner = 'did:plc:aaaaaaaaaaaaaaaaaaaaaaaa'
const second = 'did:plc:bbbbbbbbbbbbbbbbbbbbbbbb'
const type = 'be.wielerpraat.velodrome.temp.space.personal'
const spaceRef = 'at:space/' + owner + '/' + type + '/self'
const cid = files.fit.record.file.blob.ref.toString()
const signal = AbortSignal.timeout(10_000)

function fakePds() {
  const calls = []
  const records = new Map()
  const blobs = new Map()
  const json = (body, status = 200) => Response.json(body, {status})
  let policy
  let limit = Infinity
  let supported = true
  let corrupt = false
  let dropCreateResponse = false
  function agent(did) {
    return {did, fetchHandler: async (target, init) => {
      const url = new URL(target, 'https://test.invalid')
      const method = url.pathname.split('/').pop()
      calls.push(method)
      if (!supported) return json({error: 'XRPCNotSupported'}, 404)
      if (did !== owner || method === 'com.atproto.sync.getBlob') return json({error: 'Forbidden'}, 403)
      if (method === 'com.atproto.space.getSpace') {
        return policy ? json({space: spaceRef, policy}) : json({error:'SpaceNotFound'}, 404)
      }
      if (method === 'com.atproto.repo.uploadBlob') {
        const bytes = Buffer.from(await new Response(init.body).arrayBuffer())
        if (bytes.length > limit) return json({error:'PayloadTooLarge'}, 413)
        const entry = Object.values(files).find(row => row.bytes.equals(bytes))
        assert.ok(entry)
        const blob = lexToJson(entry.record.file.blob)
        blobs.set(blob.ref.$link, bytes)
        return json({blob})
      }
      if (method === 'com.atproto.space.getBlob') {
        assert.equal(url.searchParams.get('space'), spaceRef)
        assert.equal(url.searchParams.get('repo'), owner)
        const bytes = blobs.get(url.searchParams.get('cid'))
        return bytes ? new Response(corrupt ? bytes.map(value => value ^ 1) : bytes, {
          headers: {'content-type': 'application/octet-stream'},
        }) : json({error:'BlobNotFound'}, 404)
      }
      if (method === 'com.atproto.space.createSpace') {
        const input = JSON.parse(init.body)
        assert.equal(input.spaceType, type)
        assert.equal(input.skey, 'self')
        policy = input.policy
        return json({space: spaceRef})
      }
      if (method === 'com.atproto.space.createRecord') {
        const input = JSON.parse(init.body)
        assert.equal(input.space, spaceRef)
        assert.equal(input.repo, owner)
        const key = input.collection + '/' + input.rkey
        if (records.has(key)) return json({error: 'RecordAlreadyExists'}, 400)
        records.set(key, input.record)
        if (dropCreateResponse) {
          dropCreateResponse = false
          return json({error: 'InternalServerError'}, 500)
        }
        return json({uri:'at://' + owner + '/' + key, cid})
      }
      if (method === 'com.atproto.space.getRecord') {
        assert.equal(url.searchParams.get('space'), spaceRef)
        if (!records.size) return json({error:'RepoNotFound'}, 404)
        const key = url.searchParams.get('collection') + '/' + url.searchParams.get('rkey')
        const value = records.get(key)
        return value ? json({uri:'at://' + owner + '/' + key, cid, value}) : json({error:'RecordNotFound'}, 400)
      }
      throw new Error('Unexpected XRPC route: ' + method)
    }}
  }
  return {agent, calls, records, policy: value => {policy = value}, limit: value => {limit = value},
    supported: value => {supported = value}, corrupt: () => {corrupt = true},
    loseCreateResponse: () => {dropCreateResponse = true}}
}

test('official Spaces SDK addresses only the personal Space, writes immutable records and downloads exact bytes', async () => {
  const pds = fakePds()
  const space = new PersonalSpace(new Client(pds.agent(owner)))
  const store = new Store(':memory:')
  try {
    await space.ensure(signal)
    await space.ensure(signal)
    assert.equal(pds.calls.filter(method => method === 'com.atproto.space.createSpace').length, 1)
    store.append(owner, completedRide, randomUUID())
    const [operation] = store.pending(owner)
    pds.loseCreateResponse()
    await space.push(operation, false, signal)
    await space.push(operation, false, signal)
    assert.equal(pds.calls.filter(method => method === 'com.atproto.repo.uploadBlob').length, 2)
    assert.equal(pds.records.size, 4)
    for (const kind of fileKinds) {
      const path = '/xrpc/com.atproto.space.getBlob?space=' + spaceRef +
        '&repo=' + owner + '&cid=' + files[kind].record.file.blob.ref.toString()
      for (const did of [undefined, second]) assert.equal((await pds.agent(did).fetchHandler(path)).status, 403)
    }
    assert.equal((await pds.agent(owner).fetchHandler('/xrpc/com.atproto.sync.getBlob?did=' + owner)).status, 403)
    await space.download(store, signal)
    for (const kind of fileKinds) assert.deepEqual(Buffer.from(store.transfer(owner,kind).bytes), files[kind].bytes)
    store.clearTransfers(owner)
    pds.corrupt()
    await assert.rejects(space.download(store, signal), /BlobIntegrity/)
    assert.equal(store.transfer(owner,'fit'), undefined)
  } finally { store.db.close() }
})

test('unsupported provider, nonpersonal policy and low blob limit fail closed', async () => {
  const pds = fakePds()
  const space = new PersonalSpace(new Client(pds.agent(owner)))
  pds.supported(false)
  await assert.rejects(space.ensure(signal), {error: 'XRPCNotSupported'})
  pds.supported(true)
  pds.policy({$type: 'com.atproto.memberspace.policy'})
  await assert.rejects(space.ensure(signal), /UnsafeSpace/)
  pds.policy({$type: 'com.atproto.personalspace.policy'})
  await space.ensure(signal)
  pds.limit(10)
  const store = new Store(':memory:')
  try {
    store.append(owner, completedRide, randomUUID())
    await assert.rejects(space.push(store.pending(owner)[0], false, signal), {error: 'PayloadTooLarge'})
    assert.equal(pds.records.size, 1)
    assert.equal(store.pending(owner).length, 1)
    assert.equal(pds.calls.includes('com.atproto.repo.createRecord'), false)
  } finally { store.db.close() }
})
