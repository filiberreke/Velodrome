import assert from 'node:assert/strict'
import { randomBytes } from 'node:crypto'
import { spawn } from 'node:child_process'
import { once } from 'node:events'
import { mkdtemp, readFile, rm } from 'node:fs/promises'
import { tmpdir } from 'node:os'
import path from 'node:path'
import { setTimeout } from 'node:timers/promises'
import { test } from 'node:test'
import { Store } from '../dist/store.js'
import { MediaStore } from '../dist/media.js'

test('real sidecar starts locally, enforces IPC token and ignores stale pause updates', async t => {
  const root = await mkdtemp(path.join(tmpdir(), 'velodrome-ipc-'))
  const rendezvous = path.join(root, 'port')
  const token = randomBytes(32).toString('hex')
  const did = 'did:plc:aaaaaaaaaaaaaaaaaaaaaaaa'
  const store = new Store(path.join(root, 'sync.sqlite'))
  store.activate(did,'rider.example')
  store.auto(did,false)
  store.set('autoRides:' + did, '1')
  store.db.close()
  const child = spawn(process.execPath, ['dist/server.js', '--serve', root, rendezvous], {
    cwd: path.resolve(import.meta.dirname, '..'), stdio: ['pipe', 'ignore', 'pipe'], windowsHide: true,
  })
  let stderr = ''
  child.stderr.setEncoding('utf8').on('data', chunk => { stderr += chunk })
  const closed = once(child, 'close')
  t.after(async () => {
    child.stdin.end()
    const timer = setTimeout(3000, undefined, {ref: false}).then(() => {
      if (child.exitCode === null) child.kill()
    })
    await Promise.race([closed, timer])
    await closed
    await rm(root, {recursive: true, force: true})
  })
  child.stdin.write(token + '\n')
  let port = ''
  // Match Godot's ten-second startup budget, including cold imports on slow disks.
  for (let attempt = 0; attempt < 300 && child.exitCode === null; attempt++) {
    port = await readFile(rendezvous, 'utf8').catch(() => '')
    if (port) break
    await setTimeout(30)
  }
  assert.match(port, /^\d+$/, stderr)
  const url = 'http://127.0.0.1:' + port
  const headers = {authorization: 'Bearer ' + token, 'content-type': 'application/json'}
  const call = (route, options) => fetch(url + route, {signal: AbortSignal.timeout(4000), ...options})
  assert.equal((await call('/status')).status, 401)
  assert.equal((await call('/status', {headers: {...headers, origin: 'https://other.example'}})).status, 403)
  assert.equal((await call('/oauth/callback', {
    method: 'POST', headers: {'content-type': 'text/plain'},
    body: 'be.wielerpraat.velodrome:/callback?code=fake',
  })).status, 403)
  async function pause(paused, revision) {
    const result = await call('/pause', {
      method: 'POST', headers, body: JSON.stringify({paused, revision}),
    })
    assert.deepEqual(await result.json(), {accepted: true})
  }
  assert.equal((await call('/status', {headers}).then(response => response.json())).paused, true)
  await pause(false, 1)
  assert.equal((await call('/status', {headers}).then(response => response.json())).paused, false)
  await pause(true, 3)
  await pause(false, 2)
  const status = () => call('/status', {headers}).then(response => response.json())
  const change = (route, data) => call(route, { method:'POST', headers, body:JSON.stringify(data) })
  assert.equal((await status()).paused, true)
  assert.deepEqual((await status()).rideConsent, {mode:'all'})
  assert.equal((await change('/auto-rides', {did, enabled:true})).status, 400)
  assert.equal((await change('/ride-consent', {did:'did:plc:bbbbbbbbbbbbbbbbbbbbbbbb', mode:'all'})).status, 409)
  assert.deepEqual((await status()).rideConsent, {mode:'all'})
  assert.equal((await change('/ride-consent', {did, mode:'new'})).status, 200)
  const saved = (await status()).rideConsent
  assert.deepEqual(saved, {mode:'all'})
  assert.equal((await change('/ride-consent', {did, mode:'manual'})).status, 200)
  assert.deepEqual((await status()).rideConsent, {mode:'all'})
  await change('/auto', {did, enabled:false})
  assert.equal((await status()).account.auto, 1, 'Legacy controls cannot disable online player sync')
  const event = {$type:'be.wielerpraat.media.playback.event',id:'11111111-1111-4111-8111-111111111111',
    changedAtMs:1000,change:{$type:'be.wielerpraat.media.playback.event#volume',permille:700}}
  assert.equal((await change('/media-event',{did,event})).status,409)
  assert.equal((await call('/reauthorize',{method:'POST',body:JSON.stringify({did})})).status,401)
  assert.equal((await change('/reauthorize',{did:'did:plc:bbbbbbbbbbbbbbbbbbbbbbbb'})).status,409)
  assert.equal((await status()).account.did,did)
  assert.equal((await status()).reauthorizing,false)
  assert.equal((await status()).reauthorizeSupported,true)
  const wrong = await change('/reauthorize',{did:'did:plc:bbbbbbbbbbbbbbbbbbbbbbbb'})
  assert.equal(wrong.status,409)
  assert.deepEqual(await wrong.json(),{error:'SignInAgain',diagnostic:{phase:'Prepare',reason:'WrongAccount'}})
  assert.equal((await change('/cancel-reauthorize',{did})).status,409)
  // The login screen can ask while sync stays paused; without a saved session only a new consent helps.
  assert.equal((await change('/authorization',{did:'did:plc:bbbbbbbbbbbbbbbbbbbbbbbb'})).status,409)
  // Linux has no credential store to look in, so nothing is certain there.
  assert.deepEqual(await change('/authorization',{did}).then(r=>r.json()),
    {authorization:process.platform === 'win32' ? 'needed' : 'unknown'})
  assert.equal((await status()).paused,true)
  assert.equal((await status()).syncing,false)
  await pause(false,4)
  assert.equal((await call('/media-event',{method:'POST',body:JSON.stringify({did,event})})).status,401)
  assert.equal((await change('/media-event',{did:'did:plc:bbbbbbbbbbbbbbbbbbbbbbbb',event})).status,409)
  assert.equal((await change('/media-event',{did,event:{...event,changedAtMs:-1}})).status,400)
  // Staging is durable even with auto sync disabled / no active OAuth session.
  assert.deepEqual(await change('/media-event',{did,event}).then(r=>r.json()),{accepted:true})
  const media = new MediaStore(path.join(root,'media.sqlite'))
  assert.deepEqual(media.latest(did),[event])
  assert.equal(media.count(did),1)
  media.db.close()
})
