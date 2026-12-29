import assert from 'node:assert/strict'
import { createHash } from 'node:crypto'
import { once } from 'node:events'
import { mkdtemp, readFile, rm, writeFile } from 'node:fs/promises'
import { tmpdir } from 'node:os'
import path from 'node:path'
import { test } from 'node:test'
import { NodeOAuthClient, requestLocalLock } from '@atproto/oauth-client-node'
import { Auth, authorizationDiagnostic, forwardCallback, hasSyncPermissions, hasMediaPermissions } from '../dist/auth.js'
import { Store } from '../dist/store.js'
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
  const authorization = await client.authorize('velodrome.test.invalid', {prompt:'consent',scope:clientMetadata.scope})
  assert.deepEqual([...authorization.searchParams.keys()].sort(), ['client_id','request_uri'])
  assert.equal(par.get('redirect_uri'), 'be.wielerpraat.velodrome:/callback')
  assert.equal(par.get('code_challenge_method'), 'S256')
  assert.equal(par.get('scope'), clientMetadata.scope)
  assert.equal(par.get('prompt'), 'consent')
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

test('the permission check tells an expired session from an unreachable provider', async t => {
  const store = new Store(':memory:')
  t.after(() => store.db.close())
  const session = new Map([[did, {saved:true}]])
  const auth = new Auth(store, asStore(session))
  const signal = AbortSignal.timeout(1000)
  let scope = issuedScope
  auth.oauth.restore = async () => ({did, getTokenInfo:async () => ({scope}), signOut:async () => { session.delete(did) }, fetchHandler:fetch})
  assert.equal(await auth.authorized(did, signal), true)
  auth.oauth.restore = async () => { throw new TypeError('fetch failed') }
  await assert.rejects(auth.authorized(did, signal), /fetch failed/)
  assert.ok(session.has(did), 'Being offline does not end the session')
  // The SDK removes a session the provider no longer accepts.
  auth.oauth.restore = async () => { session.delete(did); throw new Error('The session was revoked') }
  assert.equal(await auth.authorized(did, signal), false)
  assert.equal(await auth.authorized(did, signal), false)
  session.set(did, {saved:true})
  scope = 'atproto'
  auth.oauth.restore = async () => ({did, getTokenInfo:async () => ({scope}), signOut:async () => { session.delete(did) }, fetchHandler:fetch})
  assert.equal(await auth.authorized(did, signal), false, 'A session without the required permissions has to be renewed')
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

test('same-account renewal forces full consent and preserves the account on refusal, cancellation or a wrong DID', async t => {
  const store = new Store(':memory:')
  t.after(() => store.db.close())
  const other = 'did:plc:bbbbbbbbbbbbbbbbbbbbbbbb'
  store.activate(did, 'velodrome.test.invalid')
  store.auto(did, false)
  store.setRideConsent(did, 'manual')
  const saved = new Map([[did, {old: true}]])
  const auth = new Auth(store, asStore(saved))
  // Exercise the real renewal state machine without registering OS callback handlers
  // or using real credentials/network.
  auth.registerCallback = async () => {}
  auth.drop = async key => {auth.state.delete(key)}
  let prompted, resultDid = did, grant = clientMetadata.scope, denied = false
  let state = 0
  auth.oauth = {
    oauthResolver: {resolve: async input => {
      assert.equal(input, did)
      return {identityInfo:{did,handle:'velodrome.test.invalid'}, metadata:provider}
    }},
    authorize: async (input, options) => {
      assert.equal(input, did)
      prompted = options
      const key = 'synthetic-state-for-renewal-' + (++state)
      auth.state.set(key, {value:{},until:Date.now()+10000})
      return new URL(service + '/authorize?request_uri=synthetic-' + state)
    },
    callback: async params => {
      auth.state.delete(params.get('state'))
      if (denied) throw Error('ConsentDenied')
      return {session:{did:resultDid,getTokenInfo:async()=>({scope:grant}),signOut:async()=>{}}}
    }
  }
  const callback = () => 'be.wielerpraat.velodrome:/callback?' + new URLSearchParams({
    iss:service,state:[...auth.state.keys()][0],code:'synthetic'})
  await assert.rejects(auth.signIn('velodrome.test.invalid',1234),/SignOutFirst/)
  await assert.rejects(auth.signIn('',1234,other),/SignOutFirst/)
  await auth.signIn('',1234,did)
  assert.equal(prompted.prompt,'consent')
  assert.equal(prompted.scope,clientMetadata.scope)
  assert.equal(auth.reauthorizing,true)
  const stale = callback()
  await auth.cancelAuthorization()
  assert.equal(await auth.callback(stale),false)
  assert.equal(auth.reauthorizing,false)
  assert.equal(store.account().did,did)
  assert.deepEqual(saved.get(did),{old:true})
  await auth.signIn('',1234,did)
  denied=true
  await assert.rejects(auth.callback(callback()),/ConsentDenied/)
  assert.equal(auth.reauthorizing,false)
  assert.equal(store.account().did,did)
  denied=false
  await auth.signIn('',1234,did)
  resultDid=other
  await assert.rejects(auth.callback(callback()),/WrongAccount/)
  assert.equal(store.account().did,did)
  resultDid=did
  await auth.signIn('',1234,did)
  grant=issuedScope
  assert.deepEqual(await auth.callback(callback()),{mediaAuthorized:false})
  await auth.signIn('',1234,did)
  grant=clientMetadata.scope
  assert.deepEqual(await auth.callback(callback()),{mediaAuthorized:true})
  assert.equal(hasMediaPermissions(grant,did),true)
  assert.equal(store.account().did,did)
  assert.equal(store.account().auto,1)
  assert.deepEqual(store.rideConsent(did),{mode:'all'})
  // Recover the same known player after an earlier sign-out without clearing data.
  store.set('active','')
  await auth.signIn('',1234,did)
  assert.deepEqual(await auth.callback(callback()),{mediaAuthorized:true})
  assert.equal(store.account().did,did)
})

test('authorization diagnostics disclose only phase and recognised error codes, never raw provider messages', () => {
  const secret = 'https://oauth.test.invalid/?state=TEST_SECRET&request_uri=TEST_TOKEN'
  assert.deepEqual(authorizationDiagnostic('RequestConsent',{cause:{error:'invalid_scope',error_description:secret,status:400}}),
    {phase:'RequestConsent',reason:'invalid_scope',httpStatus:400})
  assert.deepEqual(authorizationDiagnostic('RegisterCallback',new Error(secret)),{phase:'RegisterCallback',reason:'UnknownError'})
  assert.equal(authorizationDiagnostic('ResolveAccount',{name:'TypeError',cause:{code:'ENOTFOUND'}}).reason,'ENOTFOUND')
  assert.ok(!JSON.stringify(authorizationDiagnostic('RequestConsent',{error:secret,message:secret})).includes('TEST_SECRET'))
})
