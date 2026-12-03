import assert from 'node:assert/strict'
import { randomBytes } from 'node:crypto'
import { spawn } from 'node:child_process'
import { once } from 'node:events'
import { mkdtemp, readFile, rm } from 'node:fs/promises'
import { tmpdir } from 'node:os'
import path from 'node:path'
import { setTimeout } from 'node:timers/promises'
import { test } from 'node:test'

test('real sidecar starts locally, enforces IPC token and ignores stale pause updates', async t => {
  const root = await mkdtemp(path.join(tmpdir(), 'velodrome-ipc-'))
  const rendezvous = path.join(root, 'port')
  const token = randomBytes(32).toString('hex')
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
  for (let attempt = 0; attempt < 100 && child.exitCode === null; attempt++) {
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
  assert.equal((await call('/status', {headers}).then(response => response.json())).paused, true)
})
