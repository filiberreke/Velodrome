import { NodeOAuthClient, requestLocalLock, type NodeSavedSessionStore, type NodeSavedState } from '@atproto/oauth-client-node'
import { Client } from '@atproto/lex'
import { mkdir, writeFile, readFile, rm } from 'node:fs/promises'
import { execFile } from 'node:child_process'
import { promisify } from 'node:util'
import { homedir } from 'node:os'
import path from 'node:path'
import type { Store } from './store.js'
import { readFileSync } from 'node:fs'
import { PersonalSpace } from './space.js'
import { MediaSpace } from './media.js'

const exec = promisify(execFile)
const metadata = JSON.parse(readFileSync(new URL('../oauth-client-metadata.json', import.meta.url), 'utf8'))
const nativeScheme = 'be.wielerpraat.velodrome'
const validState = /^[A-Za-z0-9_-]{20,128}$/

function callbackDirectory() {
  const parent = process.platform === 'win32' ? process.env.LOCALAPPDATA : path.join(homedir(), 'Library/Application Support')
  if (!parent) throw new Error('CallbackUnavailable')
  return path.join(parent, 'Velodrome OAuth')
}

export async function forwardCallback(raw: string, directory = callbackDirectory()) {
  const url = URL.parse(raw)
  const state = url?.searchParams.get('state')
  if (!url || url.protocol !== nativeScheme + ':' || url.host || url.pathname !== '/callback' ||
      url.hash || !state || !validState.test(state)) throw new Error('CallbackInvalid')
  const endpoint = await readFile(path.join(directory, state), 'utf8').catch(error => {
    throw new Error(error.code === 'ENOENT' ? 'CallbackExpired' : 'CallbackUnavailable')
  })
  const port = Number(endpoint)
  if (!Number.isInteger(port) || port < 1 || port > 65535) throw new Error('CallbackUnavailable')
  const response = await fetch('http://127.0.0.1:' + port + '/oauth/callback', {
    method: 'POST', headers: { 'Content-Type': 'text/plain' }, body: raw,
    signal: AbortSignal.timeout(15_000),
  }).catch(() => { throw new Error('CallbackUnavailable') })
  await response.body?.cancel()
  if (!response.ok) throw new Error('CallbackRejected')
}

const mediaScope = 'space:be.wielerpraat.media.space.personal?'
const scopeTokens = (metadata.scope as string).split(/\s+/)
const trainingScopes = scopeTokens.filter(scope => !scope.startsWith(mediaScope))
const mediaScopes = scopeTokens.filter(scope => scope.startsWith(mediaScope))
function hasPermissions(grantedScope: string, did: string, required: string[]): boolean {
  function canonical(scope: string): string {
    if (!scope.startsWith('space:')) return scope
    const [type, query] = scope.split('?', 2)
    const params = new URLSearchParams(query)
    if ((params.get('authority') ?? 'self') === 'self') params.set('authority', did)
    // The provider can resolve self to the DID and reorder repeated parameters.
    const entries = [...params].sort(([keyA, valueA], [keyB, valueB]) =>
      keyA.localeCompare(keyB) || valueA.localeCompare(valueB))
    return type + '?' + new URLSearchParams(entries)
  }
  const granted = new Set(grantedScope.split(/\s+/).map(canonical))
  return required.every(scope => granted.has(canonical(scope)))
}

// Existing sessions with the original training scopes continue to work.
export const hasSyncPermissions = (scope: string,did: string) => hasPermissions(scope,did,trainingScopes)
export const hasMediaPermissions = (scope: string,did: string) => mediaScopes.length > 0 && hasPermissions(scope,did,mediaScopes)

export type AuthorizationPhase = 'Prepare' | 'RegisterCallback' | 'ResolveAccount' | 'RequestConsent' | 'ValidateRedirect' | 'FinishConsent'
export type AuthorizationDiagnostic = {phase: AuthorizationPhase, reason: string, httpStatus?: number}

// Return only recognised error identifiers, never token, request URL, state,
// provider descriptions or other secrets from the OAuth exception.
export function authorizationDiagnostic(phase: AuthorizationPhase, error: unknown): AuthorizationDiagnostic {
  const known = new Set([
    'invalid_request','invalid_client','unauthorized_client','invalid_grant','invalid_scope','scope_not_allowed',
    'unsupported_scope','unsupported_response_type','unsupported_grant_type','access_denied','consent_required',
    'login_required','interaction_required','temporarily_unavailable','server_error','invalid_dpop_proof','use_dpop_nonce',
    'WrongAccount','SignOutFirst','SignInAgain','ProviderUnsupported','MissingPermission','InvalidHandle',
    'CallbackUnavailable','CredentialStoreUnavailable','TimeoutError','AbortError','FetchError','TypeError',
    'ENOENT','EACCES','EPERM','ECONNREFUSED','ENOTFOUND','ETIMEDOUT'
  ])
  let item = error
  let reason = 'UnknownError'
  let httpStatus: number|undefined
  for (let depth=0; depth<5 && item && typeof item === 'object'; depth++) {
    const candidate = item as {error?:unknown; code?:unknown; name?:unknown; message?:unknown; status?:unknown; response?:{status?:unknown}; cause?:unknown}
    const status = candidate.status ?? candidate.response?.status
    if (typeof status === 'number' && Number.isInteger(status) && status >= 100 && status <= 599) httpStatus ??= status
    for (const value of [candidate.error,candidate.code,candidate.message,candidate.name]) {
      if (typeof value === 'string' && known.has(value)) {reason=value;break}
    }
    if (reason !== 'UnknownError' && reason !== 'TypeError') break
    item=candidate.cause
  }
  return {phase,reason,...(httpStatus ? {httpStatus}: {})}
}

export class Auth {
  private oauth: NodeOAuthClient
  private state = new Map<string, {value: NodeSavedState, until: number}>()
  private expected?: {handle: string, did: string, reauthorizing: boolean}
  private completing = false
  private starting = false
  private port = 0
  private authorizationPhase: AuthorizationPhase = 'Prepare'

  constructor(private store: Store, private vault: NodeSavedSessionStore) {
    this.oauth = new NodeOAuthClient({
      clientMetadata: metadata, responseMode: 'query',
      requestLock: requestLocalLock,
      fetch: (input, init) => {
        const request = new Request(input, init)
        return fetch(request, { signal: AbortSignal.any([request.signal, AbortSignal.timeout(12_000)]) })
      },
      stateStore: {
        get: async state => {
          const entry = this.state.get(state)
          return entry && entry.until > Date.now() ? entry.value : undefined
        },
        set: async (state, value) => {
          if (!validState.test(state)) throw new Error('InvalidState')
          const directory = callbackDirectory()
          await mkdir(directory, { recursive: true, mode: 0o700 })
          await writeFile(path.join(directory, state), String(this.port), { flag: 'wx', mode: 0o600 })
          this.state.set(state, { value, until: Date.now() + 300_000 })
          setTimeout(() => { void this.drop(state).catch(() => {}) }, 300_000).unref()
        },
        del: state => this.drop(state),
      },
      sessionStore: vault,
    })
  }

  private async drop(state: string) {
    if (this.state.delete(state)) await rm(path.join(callbackDirectory(), state), { force: true })
  }

  diagnostic(error: unknown) { return authorizationDiagnostic(this.authorizationPhase, error) }

  get authorizationBusy() { return this.starting || this.completing }
  get reauthorizing() {
    return !!this.expected?.reauthorizing && (this.authorizationBusy ||
      [...this.state.values()].some(entry => entry.until > Date.now()))
  }

  get reauthorizationDid() { return this.reauthorizing ? this.expected?.did : undefined }

  async cancelAuthorization() {
    if (this.authorizationBusy) throw new Error('SyncBusy')
    this.expected = undefined
    for (const state of this.state.keys()) await this.drop(state)
  }

  private async registerCallback() {
    if (process.platform === 'win32') {
      const reg = path.join(process.env.SystemRoot ?? 'C:/Windows', 'System32/reg.exe')
      const root = 'HKCU\\Software\\Classes\\' + nativeScheme
      const entry = path.resolve(process.argv[1])
      await exec(reg, ['add', root, '/v', 'URL Protocol', '/d', '', '/f'], { windowsHide: true })
      await exec(reg, ['add', root + '\\shell\\open\\command', '/ve', '/d',
        '"' + process.execPath + '" "' + entry + '" --callback "%1"', '/f'], { windowsHide: true })
    }
    if (process.platform === 'darwin') {
      const executable = path.resolve(import.meta.dirname, '../native/Velodrome OAuth.app/Contents/MacOS/VelodromeOAuth')
      await exec(executable, ['--register'])
    }
  }

  async signIn(handle: string, port: number, reauthorizeDid?: string): Promise<string> {
    const current = this.store.account()
    if (this.authorizationBusy || (current && current.did !== reauthorizeDid)) throw new Error('SignOutFirst')
    if (reauthorizeDid && !this.store.knownAccount(reauthorizeDid)) throw new Error('WrongAccount')
    this.starting = true
    try {
      this.authorizationPhase = 'RegisterCallback'
      await this.registerCallback()
      for (const state of this.state.keys()) await this.drop(state)
      this.port = port
      this.authorizationPhase = 'ResolveAccount'
      const identity = reauthorizeDid ?? handle
      const { identityInfo, metadata: server } = await this.oauth.oauthResolver.resolve(identity, {
        signal: AbortSignal.timeout(15_000),
      })
      if (!identityInfo || !server.pushed_authorization_request_endpoint) throw new Error('ProviderUnsupported')
      if (reauthorizeDid && identityInfo.did !== reauthorizeDid) throw new Error('WrongAccount')
      this.expected = { handle: identityInfo.handle, did: identityInfo.did, reauthorizing: !!reauthorizeDid }
      this.authorizationPhase = 'RequestConsent'
      let url: URL
      try {
        url = await this.oauth.authorize(identity, { signal: AbortSignal.timeout(15_000), ...(reauthorizeDid ? {prompt: 'consent', scope: metadata.scope} : {}) })
      } catch (error) {
        // A provider with an old hosted metadata document may reject the additional
        // media scope. Retain the original login, never silently write public data.
        if (reauthorizeDid) throw error
        if (!/invalid_scope|scope_not_allowed|unsupported_scope/i.test(String(error) + ' ' + String((error as {error?:string})?.error))) throw error
        url = await this.oauth.authorize(handle, { scope: trainingScopes.join(' '), signal: AbortSignal.timeout(15_000) })
      }
      this.authorizationPhase = 'ValidateRedirect'
      if (url.protocol !== 'https:' || !url.searchParams.has('request_uri')) throw new Error('ProviderUnsupported')
      return url.toString()
    } catch (error) {
      this.expected = undefined
      for (const state of this.state.keys()) await this.drop(state).catch(() => {})
      throw error
    } finally { this.starting = false }
  }

  async callback(raw: string): Promise<false | {mediaAuthorized: boolean}> {
    const url = new URL(raw)
    const state = url.searchParams.get('state')
    const expected = this.expected
    if (!expected || !state || !validState.test(state) || this.completing || this.starting ||
        url.protocol !== nativeScheme + ':' || url.host || url.pathname !== '/callback' || url.hash ||
        !url.searchParams.get('iss') || (this.state.get(state)?.until ?? 0) <= Date.now()) return false
    this.completing = true
    this.authorizationPhase = 'FinishConsent'
    try {
      const { session } = await this.oauth.callback(url.searchParams)
      if (session.did !== expected.did) {
        await session.signOut().catch(() => this.vault.del(session.did))
        throw new Error('WrongAccount')
      }
      const scope = await this.requireScope(session)
      this.store.activate(session.did, expected.handle)
      return {mediaAuthorized: hasMediaPermissions(scope,session.did)}
    } finally {
      this.expected = undefined
      this.completing = false
    }
  }

  private async requireScope(session: Awaited<ReturnType<NodeOAuthClient['restore']>>) {
    const { scope } = await session.getTokenInfo(false)
    if (!hasSyncPermissions(scope, session.did)) {
      await session.signOut().catch(() => this.vault.del(session.did))
      throw new Error('MissingPermission')
    }
    return scope
  }

  async spaces(did: string, signal: AbortSignal) {
    if (!await this.vault.get(did)) throw new Error('SignInAgain')
    signal.throwIfAborted()
    const session = await this.oauth.restore(did, false)
    signal.throwIfAborted()
    const scope = await this.requireScope(session)
    const client = new Client(session)
    return { personal: new PersonalSpace(client), media: hasMediaPermissions(scope,session.did) ? new MediaSpace(client) : undefined }
  }

  // False once the player has to authorize again. Throws when that is not certain, for example offline.
  async authorized(did: string, signal: AbortSignal): Promise<boolean> {
    try {
      await this.spaces(did, signal)
      return true
    } catch (error) {
      // The SDK removes an expired or revoked session; without one, only a new consent helps.
      if (!await this.vault.get(did)) return false
      throw error
    }
  }

  async signOut(did: string): Promise<void> {
    // Drop the local session even when the provider is offline.
    try { await this.oauth.revoke(did).catch(() => {}) }
    finally { await this.vault.del(did) }
  }
}
