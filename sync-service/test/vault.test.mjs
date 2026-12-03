import assert from 'node:assert/strict'
import { mkdtemp, readdir, readFile, rm } from 'node:fs/promises'
import path from 'node:path'
import { tmpdir } from 'node:os'
import { test } from 'node:test'
import { desktopVault } from '../dist/vault.js'

test('Windows DPAPI saves and restores synthetic session data as ciphertext', {
  skip: process.platform !== 'win32',
}, async () => {
  const root = await mkdtemp(path.join(tmpdir(), 'velodrome-dpapi-'))
  const assets = path.resolve(import.meta.dirname, '../native')
  const did = 'did:plc:aaaaaaaaaaaaaaaaaaaaaaaa'
  const value = { test: 'synthetic-session-only', dpopJwk: { test: 'synthetic-jwk-only' } }
  try {
    const vault = desktopVault(root, assets)
    assert.equal(await vault.get(did), undefined)
    await vault.set(did, value)
    const [file] = await readdir(root)
    assert.ok(file.endsWith('.dpapi'))
    const cipher = await readFile(path.join(root, file), 'utf8')
    assert.notEqual(cipher, Buffer.from(JSON.stringify(value)).toString('base64'))
    assert.deepEqual(await desktopVault(root, assets).get(did), value)
    await vault.del(did)
    assert.equal(await vault.get(did), undefined)
  } finally { await rm(root, {recursive: true, force: true}) }
})
