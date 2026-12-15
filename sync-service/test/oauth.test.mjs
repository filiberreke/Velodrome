import assert from 'node:assert/strict'
import { createHash } from 'node:crypto'
import { once } from 'node:events'
import { mkdtemp, readFile, rm, writeFile } from 'node:fs/promises'
import { tmpdir } from 'node:os'
import path from 'node:path'
import { test } from 'node:test'
import { NodeOAuthClient, requestLocalLock } from '@atproto/oauth-client-node'
import { forwardCallback, hasSyncPermissions } from '../dist/auth.js'
import { localServer } from '../dist/ipc.js'

const clientMetadata = JSON.parse(await readFile(new URL('../oauth-client-metadata.json', import.meta.url), 'utf8'))
const did = 'did:plc:aaaaaaaaaaaaaaaaaaaaaaaa'
// The reference OAuth provider resolves authority=self and sorts the collections.
const issuedScope = 'atproto space:be.wielerpraat.velodrome.temp.space.personal?' +
  'authority=' + did + '&skey=self&collection=be.wielerpraat.velodrome.temp.activity.file' +
  '&collection=be.wielerpraat.velodrome.temp.activity.ride&collection=be.wielerpraat.velodrome.temp.sync.operation' +
  '&collection=be.wielerpraat.velodrome.temp.sync.tombstone&action=read_self&action=create&manage=create blob:application/octet-stream'
const service = 'https://oauth.test.invalid'
const provider = {
  issuer: service, authorization_endpoint: service + '/authorize', token_endpoint: service + '/token',
  pushed_authorization_request_endpoint: service + '/par', require_pushed_authorization_requests: true,
  authorization_response_iss_parameter_supported: true,
  token_endpoint_auth_methods_supported: ['none'], dpop_signing_alg_values_supported: ['ES256'],
}
const asStore = (map = new Map()) => ({
  get: async key => map.get(key), set: async (key, value) => { map.set(key, value) },
  del: async key => { map.delete(key) },
})
const jwtPart = (jwt, index) => JSON.parse(Buffer.from(jwt.split('.')[index], 'base64url'))

test('official OAuth SDK uses native public metadata, PKCE S256, PAR and bound DPoP; restores a session', async () => {
  const saved = new Map()
  let par
  let dpop
  let exchanges = 0
  function oauth() {
    const client = new NodeOAuthClient({
      clientMetadata, stateStore: asStore(), sessionStore: asStore(saved), requestLock: requestLocalLock,
      fetch: async (target, init) => {
        const request = new Request(target, init)
        const form = await request.formData()
        const proof = request.headers.get('DPoP')
        assert.ok(proof)
        assert.equal(jwtPart(proof, 1).htu, request.url)
        assert.equal(jwtPart(proof, 1).htm, 'POST')
        assert.equal(jwtPart(proof, 0).alg, 'ES256')
        if (request.url === provider.pushed_authorization_request_endpoint) {
          par = form
          dpop = jwtPart(proof, 0).jwk
          return Response.json({request_uri: 'urn:ietf:params:oauth:request_uri:velodrome-test', expires_in: 60})
        }
        assert.equal(request.url, provider.token_endpoint)
        assert.deepEqual(jwtPart(proof, 0).jwk, dpop)
        const verifier = form.get('code_verifier')
        assert.equal(createHash('sha256').update(verifier).digest('base64url'), par.get('code_challenge'))
        assert.equal(form.get('code'), 'synthetic-code')
        exchanges++
        return Response.json({sub: did, scope: issuedScope, token_type: 'DPoP',
          access_token: 'synthetic-access', refresh_token: 'synthetic-refresh', expires_in: 600})
      },
    })
    client.oauthResolver.resolve = async () => ({
      metadata: provider, identityInfo: {did, handle: 'velodrome.test.invalid'},
    })
    client.oauthResolver.getAuthorizationServerMetadata = async () => provider
    client.oauthResolver.resolveFromIdentity = async () => ({metadata: provider, pds: new URL(service)})
    return client
  }
  const client = oauth()
  const authorization = await client.authorize('velodrome.test.invalid')
  assert.deepEqual([...authorization.searchParams.keys()].sort(), ['client_id','request_uri'])
  assert.equal(par.get('redirect_uri'), 'be.wielerpraat.velodrome:/callback')
  assert.equal(par.get('code_challenge_method'), 'S256')
  assert.equal(par.get('scope'), clientMetadata.scope)
  const callback = new URLSearchParams({iss: service, state: par.get('state'), code: 'synthetic-code'})
  assert.equal((await client.callback(callback)).session.did, did)
  await assert.rejects(client.callback(callback), /Unknown authorization session/)
  const restored = await oauth().restore(did, false)
  const token = await restored.getTokenInfo(false)
  assert.equal(token.sub, did)
  assert.equal(hasSyncPermissions(token.scope, token.sub), true)
  assert.ok(saved.get(did).dpopJwk)
  assert.equal(exchanges, 1)
})

test('granted permissions must cover the correct Space, account, collections and actions', () => {
  assert.equal(hasSyncPermissions(clientMetadata.scope, did), true)
  assert.equal(hasSyncPermissions(issuedScope, did), true)
  assert.equal(hasSyncPermissions(issuedScope.replace(did, encodeURIComponent(did)), did), true)
  for (const insufficient of [
    issuedScope.replace(did, 'did:plc:bbbbbbbbbbbbbbbbbbbbbbbb'),
    issuedScope.replace('&action=create', ''),
    issuedScope.replace('&manage=create', ''),
    issuedScope.replace('&skey=self', '&skey=other'),
    issuedScope.replace('&collection=be.wielerpraat.velodrome.temp.activity.file', ''),
    issuedScope.replace(' blob:application/octet-stream', ''),
  ]) {
    assert.equal(hasSyncPermissions(insufficient, did), false)
  }
})

test('native callback forwards to the waiting sidecar and reports a rejected or expired callback', async t => {
  const directory = await mkdtemp(path.join(tmpdir(), 'velodrome-oauth-callback-'))
  const state = 'synthetic-state-for-a-single-sign-in'
  const raw = 'be.wielerpraat.velodrome:/callback?' + new URLSearchParams({
    iss: service, state, code: 'synthetic-code',
  })
  let accepted = true
  const server = localServer('test-token', async () => ({}), async value => {
    assert.equal(value, raw)
    return accepted
  })
  server.listen(0, '127.0.0.1')
  await once(server, 'listening')
  t.after(async () => {
    server.close()
    await rm(directory, { recursive: true, force: true })
  })
  await writeFile(path.join(directory, state), String(server.address().port))
  await forwardCallback(raw, directory)
  accepted = false
  await assert.rejects(forwardCallback(raw, directory), /CallbackRejected/)
  await rm(path.join(directory, state))
  await assert.rejects(forwardCallback(raw, directory), /CallbackExpired/)
  await assert.rejects(forwardCallback(service + '/invalid', directory), /CallbackInvalid/)
})
