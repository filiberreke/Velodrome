import { once } from 'node:events'
import { mkdir, writeFile, rm } from 'node:fs/promises'
import path from 'node:path'
import { createInterface } from 'node:readline'
import type { AddressInfo } from 'node:net'
import { DatabaseSync } from 'node:sqlite'
import { Store } from './store.js'
import { Auth, forwardCallback, type AuthorizationDiagnostic } from './auth.js'
import { desktopVault } from './vault.js'
import { localServer, body, RequestError } from './ipc.js'
import { completedRide, deletedRide, fileKinds, fixtureRide, uuid, recordId, op } from './model.js'
import { rpcError } from './space.js'
import { readStagedRide, readStagedOmnium, readStagedSprint } from './activity.js'
import { sync } from './sync.js'
import { MediaStore, syncMedia } from './media.js'

const [command, root, rendezvous] = process.argv.slice(2)
if (command === '--callback') {
  await forwardCallback(root).catch(error => {
    const code = error instanceof Error ? error.message : ''
    const known = ['CallbackInvalid', 'CallbackExpired', 'CallbackUnavailable', 'CallbackRejected']
    console.error('Velodrome OAuth: ' + (known.includes(code) ? code : 'CallbackUnavailable'))
    process.exitCode = 1
  })
} else if (command === '--serve' && root && rendezvous) {
  await serve(root, rendezvous)
} else {
  process.exitCode = 2
}

async function serve(root: string, rendezvous: string) {
  const input = createInterface({ input: process.stdin, crlfDelay: Infinity })
  const [bootstrap] = await once(input, 'line')
  if (typeof bootstrap !== 'string' || !/^[0-9a-f]{64}$/.test(bootstrap)) process.exit(2)
  await mkdir(root, { recursive: true, mode: 0o700 })
  // OS releases the lock on exit or crash, preventing dual refresh on one install.
  const instance = new DatabaseSync(path.join(root, 'instance.sqlite'))
  instance.exec('BEGIN EXCLUSIVE')
  const store = new Store(path.join(root, 'sync.sqlite'))
  const mediaStore = new MediaStore(path.join(root, 'media.sqlite'))
  const assets = path.resolve(import.meta.dirname, '../native')
  const auth = new Auth(store, desktopVault(root, assets))
  let progress: Promise<void> | undefined
  let controller: AbortController | undefined
  let paused = true
  let pauseRevision = -1
  let spaceReady = false
  let mediaReady = false
  let mediaAuthorized = false
  let mediaError = ''
  let accountError = ''
  let switching = false
  let renewalFailure: {did:string,error:string,diagnostic:AuthorizationDiagnostic}|undefined

  const run = (manual = false) => {
    const account = store.account()
    if (paused || !account || switching || auth.reauthorizing || progress || (!manual && !account.auto)) return
    controller = new AbortController()
    const signal = AbortSignal.any([controller.signal, AbortSignal.timeout(45_000)])
    accountError = ''
    progress = (async () => {
      const spaces = await auth.spaces(account.did, signal)
      mediaAuthorized = !!spaces.media
      if (!spaces.media) { mediaReady = false; mediaError = 'MissingPermission' }
      // Neither media nor training sync may block/fail the other.
      const tasks = [sync(store, spaces.personal, signal, () => { spaceReady = true }, root).catch(error => {
        if (!signal.aborted) { accountError = classify(error); if (accountError !== 'Offline') spaceReady = false }
      })]
      if (spaces.media) tasks.push(syncMedia(mediaStore, spaces.media, root, signal).then(() => {
        mediaReady = true; mediaError = ''
      }).catch(error => {
        if (!signal.aborted) { mediaError = classify(error); mediaReady = false }
      }))
      await Promise.all(tasks)
    })().catch(error => {
      if (controller?.signal.aborted) return
      accountError = classify(error)
      if (accountError !== 'Offline') spaceReady = false
      mediaReady = false; mediaAuthorized = false; mediaError = accountError
    }).finally(() => { progress = undefined; controller = undefined })
  }
  const server = localServer(bootstrap, async (request) => {
    let account = store.account()
    if (request.method === 'GET' && request.url === '/status') {
      const did = account?.did
      const current = account ? store.projection(account.did) : undefined
      const language = did ? store.language(did) : undefined
      return {
        account, paused, syncing: !!progress, spaceReady, error: accountError,
        mediaReady, mediaAuthorized, mediaError, reauthorizeSupported: true, reauthorizing: auth.reauthorizing,
        renewalFailure: renewalFailure && (!did || renewalFailure.did === did) ? renewalFailure : null, mediaPending: did ? mediaStore.count(did) : 0,
        rideConsent: did ? store.rideConsent(did) : {mode:'unset'},
        rideFailures: did ? store.failedRides(did) : [],
        pending: account ? store.pending(account.did).length : 0,
        conflicts: account ? store.conflicts(account.did) : 0,
        configuration: did ? store.configurationFields(did) : {},
        language: language?.locale ?? null, languageConflict: language?.conflict ?? null,
        localLanguageOnly: language?.localOnly ?? false,
        activity: current?.deleted ? 'deleted' : did && fileKinds.every(kind => store.transfer(did,kind)) ? 'ready' : '',
      }
    }
    if (request.method === 'GET' && request.url === '/activity' && account && !paused) {
      if (store.projection(account.did).deleted) throw new RequestError(404, 'Deleted')
      const fit = store.transfer(account.did, 'fit')
      const samples = store.transfer(account.did, 'samples')
      if (!fit || !samples) throw new RequestError(404, 'MissingFile')
      return { did: account.did, ride: fixtureRide, fit: Buffer.from(fit.bytes).toString('base64'),
        samples: Buffer.from(samples.bytes).toString('base64') }
    }
    if (request.method !== 'POST') throw new RequestError(404, 'InvalidRequest')
    const data = await body(request).then(value => {
      try { return value ? JSON.parse(value) : {} }
      catch { throw new RequestError(400, 'InvalidRequest') }
    })
    if (!data || typeof data !== 'object' || Array.isArray(data)) throw new RequestError(400, 'InvalidRequest')
    account = store.account()
    if (request.url === '/pause') {
      if (typeof data.paused !== 'boolean' || !Number.isSafeInteger(data.revision)) throw new RequestError(400, 'InvalidRequest')
      if (data.revision <= pauseRevision) return { accepted: true }
      if (!data.paused && data.did !== undefined && (!account || data.did !== account.did || switching)) {
        throw new RequestError(409, 'SignInAgain')
      }
      pauseRevision = data.revision
      paused = data.paused
      if (paused) controller?.abort()
      else if (progress) void progress.then(() => run())
      else run()
      return { accepted: true }
    }
    if (request.url === '/signin') {
      if (switching || account) throw new RequestError(409, 'SignOutFirst')
      if (typeof data.handle !== 'string' || data.handle.length > 253 ||
          !/^[a-z0-9-]+(?:\.[a-z0-9-]+)+$/i.test(data.handle)) throw new RequestError(400, 'InvalidHandle')
      try {
        accountError = ''
        return { url: await auth.signIn(data.handle, (server.address() as AddressInfo).port) }
      } catch (error) {
        accountError = classify(error, 'SignInFailed')
        throw new RequestError(502, accountError)
      }
    }
    if (request.url === '/reauthorize') {
      // Only a previously known DID, never switch to a different player while in-game.
      if (switching || auth.authorizationBusy || auth.reauthorizing) {
        throw new RequestError(409, 'SyncBusy', {phase:'Prepare',reason:'SyncBusy'})
      }
      if (typeof data.did !== 'string' || (account && account.did !== data.did) || !store.knownAccount(data.did)) {
        throw new RequestError(409, 'SignInAgain', {phase:'Prepare',reason:'WrongAccount'})
      }
      renewalFailure = undefined
      switching = true
      controller?.abort()
      try {
        await progress
        accountError = ''
        return {url: await auth.signIn('', (server.address() as AddressInfo).port, data.did)}
      } catch (error) {
        const diagnostic = auth.diagnostic(error)
        accountError = ['invalid_scope','scope_not_allowed','unsupported_scope'].includes(diagnostic.reason) ?
          'MissingPermission' : classify(error, 'SignInFailed')
        renewalFailure = {did:data.did,error:accountError,diagnostic}
        throw new RequestError(502, accountError, diagnostic)
      } finally { switching = false }
    }
    if (request.url === '/cancel-reauthorize') {
      if (switching || auth.authorizationBusy || auth.reauthorizationDid !== data.did || !auth.reauthorizationDid)
        throw new RequestError(409, 'SignInAgain')
      await auth.cancelAuthorization()
      return {accepted:true}
    }
    if (!account || data.did !== account.did || switching) throw new RequestError(409, 'SignInAgain')
    const { did } = account
    if (request.url === '/signout') {
      if (auth.authorizationBusy) throw new RequestError(409, 'SyncBusy')
      switching = true
      controller?.abort()
      try {
        await auth.cancelAuthorization()
        store.set('active', '')
        await progress
        await auth.signOut(did).catch(() => { accountError = 'SignOutFailed' })
        spaceReady = false; mediaReady = false; mediaAuthorized = false; mediaError = ''
      } finally { switching = false }
      return
    }
    if (request.url === '/auto' && typeof data.enabled === 'boolean') {
      // Older clients may still send this setting; an online player always syncs.
      store.auto(did, true)
      run()
      return
    }
    if (request.url === '/ride-consent') {
      if (data.mode !== 'new' && data.mode !== 'all' && data.mode !== 'manual') {
        throw new RequestError(400, 'InvalidRequest')
      }
      const consent = store.setRideConsent(did, 'all')
      if (progress) void progress.then(() => run())
      else run()
      return { accepted: true, rideConsent:consent }
    }
    if (request.url === '/retry-ride' && typeof data.rideId === 'string' && recordId.test(data.rideId)) {
      if (!store.retryRide(did, data.rideId)) throw new RequestError(404, 'MissingFile')
      if (progress) void progress.then(() => run(true))
      else run(true)
      return { accepted: true }
    }
    if (request.url === '/media-event') {
      if (paused) throw new RequestError(409, 'MediaUnavailable')
      try { mediaStore.stage(did,data.event) }
      catch { throw new RequestError(400,'InvalidMedia') }
      // Local durable stage acknowledgement; cloud transfer follows the account's auto setting.
      if (mediaAuthorized) {
        if (progress) void progress.then(() => run())
        else run()
      }
      return {accepted:true}
    }
    if (request.url === '/sync' && !paused) { run(true); return }
    if (request.url === '/configuration-conflict') {
      if (paused || progress) throw new RequestError(409, 'SyncBusy')
      if (typeof data.field !== 'string' || !/^settings:(?:[a-zA-Z]+|catalogRiderDelta:[a-zA-Z_][a-zA-Z0-9_-]{0,127})$/.test(data.field) ||
          typeof data.version !== 'string' || typeof data.id !== 'string' || !uuid.test(data.id) ||
          !['local', 'share', 'space'].includes(data.choice)) throw new RequestError(400, 'InvalidRequest')
      if (!store.resolveConfiguration(did, data.field, data.version, data.choice, data.id)) {
        throw new RequestError(409, 'ConflictChanged')
      }
      if (data.choice === 'share') run(true)
      return { accepted: true }
    }
    if (request.url === '/language-conflict') {
      if (paused || progress) throw new RequestError(409, 'SyncBusy')
      if (typeof data.version !== 'string' || typeof data.id !== 'string' || !uuid.test(data.id) ||
          (data.choice !== 'local' && data.choice !== 'share' && data.choice !== 'space')) {
        throw new RequestError(400, 'InvalidRequest')
      }
      if (!store.resolveLanguage(did, data.version, data.choice, data.id)) {
        throw new RequestError(409, 'ConflictChanged')
      }
      if (data.choice === 'share') run(true)
      return { accepted: true }
    }
    if (request.url === '/change' && typeof data.id === 'string' && uuid.test(data.id)) {
      if (data.locale === 'en' || data.locale === 'nl') {
        store.stageLanguage(did, data.locale, data.id, data.share === true)
      } else if (data.configuration) {
        if (!Array.isArray(data.basis) || data.basis.length > 256 ||
            !data.basis.every((id: unknown) => typeof id === 'string' && uuid.test(id)) ||
            new Set(data.basis).size !== data.basis.length) throw new RequestError(400, 'InvalidRequest')
        const validated = op.configuration.safeParse({ $type: op.configuration.$type, value: data.configuration })
        if (!validated.success) throw new RequestError(400, 'InvalidConfiguration')
        try { store.stageConfiguration(did, validated.value.value, data.basis, data.id) }
        catch (error) {
          if (error instanceof Error && error.message === 'InvalidConfiguration') throw new RequestError(400, 'InvalidConfiguration')
          throw error
        }
      } else if (typeof data.rideId === 'string' && recordId.test(data.rideId)) {
        try {
          const staged = readStagedRide(root, did, data.id, data.rideId)
          const proof = typeof data.rideConsentProof === 'string' && uuid.test(data.rideConsentProof)
            ? data.rideConsentProof : undefined
          store.stageRide(did, staged.job, staged.change, data.id, staged.omnium, data.automatic === true, proof)
        } catch (error) {
          if (error instanceof Error && error.message === 'RideConsentRequired') {
            throw new RequestError(409, 'RideConsentRequired')
          }
          throw new RequestError(400, classify(error, 'InvalidStage'))
        }
      } else if (data.sprint === true) {
        try {
          store.stageSprint(did, readStagedSprint(root, did, data.id), data.id)
        } catch (error) {
          throw new RequestError(400, classify(error, 'InvalidStage'))
        }
      } else if (data.omnium === true) {
        try {
          store.stageOmnium(did, readStagedOmnium(root, did, data.id), data.id)
        } catch (error) {
          throw new RequestError(400, classify(error, 'InvalidStage'))
        }
      } else if (data.activity === 'create') {
        store.append(did, completedRide, data.id)
      } else if (data.activity === 'delete') {
        store.append(did, deletedRide, data.id)
      } else throw new RequestError(400, 'InvalidRequest')
      const manual = (typeof data.rideId === 'string' && data.automatic !== true) || (data.omnium === true && data.manual === true)
      if (progress) void progress.then(() => run(manual))
      else run(manual)
      return { accepted: true }
    }
    throw new RequestError(400, 'InvalidRequest')
  }, async raw => {
    const renewalDid = auth.reauthorizationDid
    try {
      const accepted = await auth.callback(raw)
      if (accepted) {
        renewalFailure = undefined
        accountError = ''; spaceReady = false; mediaReady = false
        mediaAuthorized = accepted.mediaAuthorized
        mediaError = mediaAuthorized ? '' : 'MissingPermission'
        run()
      }
      return !!accepted
    } catch (error) {
      accountError = classify(error, 'SignInFailed')
      if (renewalDid) renewalFailure = {did:renewalDid,error:accountError,diagnostic:auth.diagnostic(error)}
      return false
    }
  })
  server.listen(0, '127.0.0.1')
  await once(server, 'listening')
  await writeFile(rendezvous, String((server.address() as AddressInfo).port), { mode: 0o600 })
  // Retry automatically after lost connectivity and pick up other laptops' changes.
  const timer = setInterval(run, 5_000)
  input.once('close', () => {
    controller?.abort()
    clearInterval(timer)
    server.closeAllConnections()
    server.close()
    void rm(rendezvous, { force: true }).finally(() => process.exit())
  })
}

function classify(error: unknown, fallback = 'SyncFailed'): string {
  const name = error instanceof Error ? error.message : ''
  const code = rpcError(error)
  if (['InvalidHandle', 'WrongAccount', 'MissingPermission', 'UnsafeSpace', 'CredentialStoreUnavailable',
    'ProviderUnsupported', 'SignInAgain', 'RecordCollision', 'OperationCollision', 'BlobIntegrity'].includes(name)) return name
  if (['MethodNotFound', 'MethodNotImplemented', 'UnsupportedPolicy', 'UnsupportedEndpoint', 'XRPCNotSupported'].includes(code)) return 'ProviderUnsupported'
  if (['invalid_scope', 'scope_not_allowed', 'unsupported_scope'].includes(code)) return 'MissingPermission'
  if (['InvalidToken', 'ExpiredToken', 'invalid_grant', 'AuthRequired', 'AuthenticationRequired'].includes(code)) return 'SignInAgain'
  if (['PayloadTooLarge', 'BlobTooLarge', 'StorageLimitExceeded', 'QuotaExceeded'].includes(code) ||
      (error as {status?: number} | null)?.status === 413) return 'StorageLimit'
  if (error instanceof Error && (['TimeoutError', 'FetchError', 'XrpcFetchError'].includes(error.name) ||
      error instanceof TypeError && /fetch|network/i.test(name))) return 'Offline'
  return fallback
}
