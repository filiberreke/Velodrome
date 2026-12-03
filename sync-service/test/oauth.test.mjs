import assert from 'node:assert/strict'
import { createHash } from 'node:crypto'
import { readFile } from 'node:fs/promises'
import { test } from 'node:test'
import { NodeOAuthClient, requestLocalLock } from '@atproto/oauth-client-node'

const clientMetadata = JSON.parse(await readFile(new URL('../oauth-client-metadata.json', import.meta.url), 'utf8'))
const did = 'did:plc:aaaaaaaaaaaaaaaaaaaaaaaa'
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
        return Response.json({sub: did, scope: clientMetadata.scope, token_type: 'DPoP',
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
  assert.equal((await restored.getTokenInfo(false)).sub, did)
  assert.ok(saved.get(did).dpopJwk)
  assert.equal(exchanges, 1)
})
