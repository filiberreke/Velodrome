import { currentDatetimeString, lexToJson } from '@atproto/lex'
import { DatabaseSync } from 'node:sqlite'
import { randomUUID } from 'node:crypto'
import { isDeepStrictEqual } from 'node:util'
import { group, hash, op, uuid, validateOperation, validateCatalogDelta, sprintState, type Change, type Operation, type FileKind, type ride } from './model.js'

type Head = { rev: string, state: Uint8Array }
type Group = ReturnType<typeof group>
type Account = { did: string, handle: string, auto: number, lastSync?: string }
type Row = { body: string }
type Configuration = Extract<Change, { $type: typeof op.configuration.$type }>['value']
type RideEntries = { record: ride.Main, fit: Uint8Array, samples: Uint8Array }
type Projection = { language: Operation[], ride: Operation[], deleted: boolean }
type Language = 'en' | 'nl'
export type LanguageChoice = 'local' | 'share' | 'space'
export type RideConsentMode = 'new' | 'all' | 'manual'
type RideConsent = {mode: 'new', token: string} | {mode: 'all' | 'manual' | 'unset'}
type RideJob = {automatic: number, consent: string | null}
type PowerRecords = Extract<Configuration, { $type: typeof op.riderPowerRecords.$type }>
const powerField = 'settings:riderPowerRecords'
const raceField = 'settings:racePreferences'

function bestEffort(candidate: op.PowerEffort, previous: op.PowerEffort): boolean {
  if (candidate.averagePowerMilliwatts !== previous.averagePowerMilliwatts) {
    return candidate.averagePowerMilliwatts > previous.averagePowerMilliwatts
  }
  if (candidate.recordedAtMs !== previous.recordedAtMs) return candidate.recordedAtMs < previous.recordedAtMs
  if (candidate.rideId !== previous.rideId) return candidate.rideId < previous.rideId
  return (candidate.localDate ?? '\uffff') < (previous.localDate ?? '\uffff')
}

function mergePowerRecords(values: (Configuration | null | undefined)[]): PowerRecords {
  const snapshots = values.filter((value): value is PowerRecords => value?.$type === op.riderPowerRecords.$type)
  const resetAtMs = Math.max(0, ...snapshots.map(value => value.resetAtMs))
  const efforts = new Map<number, op.PowerEffort>()
  for (const snapshot of snapshots) {
    if (snapshot.resetAtMs !== resetAtMs) continue
    for (const effort of snapshot.efforts) {
      if (effort.recordedAtMs < resetAtMs) continue
      const current = efforts.get(effort.durationSeconds)
      if (!current || bestEffort(effort, current)) efforts.set(effort.durationSeconds, effort)
    }
  }
  return { $type:op.riderPowerRecords.$type,
    resetAtMs, efforts: [...efforts.values()].sort((a,b) => a.durationSeconds - b.durationSeconds),
  }
}

function localeOf(operation?: Operation): Language | undefined {
  const change = operation?.change
  return change?.$type === op.language.$type ? change.locale : undefined
}

export class Store {
  readonly db: DatabaseSync
  readonly installation: string

  constructor(path: string) {
    this.db = new DatabaseSync(path)
    this.db.exec(`
      PRAGMA journal_mode = WAL;
      PRAGMA synchronous = FULL;
      PRAGMA busy_timeout = 3000;
      CREATE TABLE IF NOT EXISTS local (key TEXT PRIMARY KEY, value TEXT NOT NULL);
      CREATE TABLE IF NOT EXISTS accounts (did TEXT PRIMARY KEY, handle TEXT NOT NULL,
        auto INTEGER NOT NULL DEFAULT 1, lastSync TEXT);
      CREATE TABLE IF NOT EXISTS operations (
        did TEXT, id TEXT, installation TEXT NOT NULL, seq INTEGER NOT NULL,
        lamport INTEGER NOT NULL, body TEXT NOT NULL, pending INTEGER NOT NULL,
        PRIMARY KEY(did,id), UNIQUE(did,installation,seq));
      CREATE TABLE IF NOT EXISTS heads (
        did TEXT, field TEXT, id TEXT, PRIMARY KEY(did,field,id));
      CREATE TABLE IF NOT EXISTS conflicts (
        did TEXT, field TEXT, body TEXT NOT NULL, PRIMARY KEY(did,field));
      CREATE TABLE IF NOT EXISTS cursors (did TEXT PRIMARY KEY, rev TEXT, state BLOB);
      CREATE TABLE IF NOT EXISTS ids (did TEXT, collection TEXT, key TEXT, cid TEXT,
        PRIMARY KEY(did,collection,key));
      CREATE TABLE IF NOT EXISTS ride_uploads (did TEXT, id TEXT, record TEXT NOT NULL,
        fit BLOB NOT NULL, samples BLOB NOT NULL, PRIMARY KEY(did,id));
      CREATE TABLE IF NOT EXISTS ride_jobs (did TEXT, id TEXT, automatic INTEGER NOT NULL,
        failed INTEGER NOT NULL DEFAULT 0, consent TEXT, PRIMARY KEY(did,id));
      CREATE TABLE IF NOT EXISTS transfers (did TEXT, kind TEXT, cid TEXT, bytes BLOB NOT NULL,
        PRIMARY KEY(did,kind));
    `)
    if (!this.db.prepare("PRAGMA table_info(ride_jobs)").all().some(column => column.name === 'consent')) {
      this.db.exec('ALTER TABLE ride_jobs ADD COLUMN consent TEXT')
    }
    this.db.prepare("INSERT OR IGNORE INTO local VALUES ('installation', ?)").run(randomUUID())
    this.installation = this.setting('installation')!
    // Conflict rows are a derived projection; older releases also counted menu choices.
    this.db.prepare('DELETE FROM conflicts WHERE field=?').run(raceField)
    // Signing in now enables personal sync, including existing account-owned rides.
    // Migrate former opt-in choices once; retain the legacy IPC API for older clients.
    if (this.setting('automaticPersonalSync') !== '2') {
      this.transaction(() => {
        this.db.exec("UPDATE accounts SET auto=1; DELETE FROM local WHERE key LIKE 'rideConsent:%'")
        this.set('automaticPersonalSync', '2')
      })
    }
  }

  transaction<T>(work: () => T): T {
    this.db.exec('BEGIN IMMEDIATE')
    try {
      const result = work()
      this.db.exec('COMMIT')
      return result
    } catch (error) {
      this.db.exec('ROLLBACK')
      throw error
    }
  }

  setting(key: string): string | undefined {
    return (this.db.prepare('SELECT value FROM local WHERE key = ?').get(key) as {value: string} | undefined)?.value
  }
  set(key: string, value: string): void {
    this.db.prepare('INSERT OR REPLACE INTO local VALUES (?, ?)').run(key, value)
  }
  knownAccount(did: string): Account | undefined {
    return this.db.prepare('SELECT * FROM accounts WHERE did = ?').get(did) as Account | undefined
  }
  account(): Account | undefined {
    return this.knownAccount(this.setting('active') ?? '')
  }
  activate(did: string, handle: string): void {
    this.transaction(() => {
      this.db.prepare(`INSERT INTO accounts(did,handle) VALUES (?,?) ON CONFLICT(did)
        DO UPDATE SET handle=excluded.handle, auto=1`).run(did, handle)
      this.set('rideConsent:' + did, 'all')
      this.set('active', did)
    })
  }
  auto(did: string, enabled: boolean): void {
    this.db.prepare('UPDATE accounts SET auto=? WHERE did=?').run(+enabled, did)
  }
  synced(did: string): void {
    this.db.prepare('UPDATE accounts SET lastSync=? WHERE did=?').run(new Date().toISOString(), did)
  }

  pending(did: string): Operation[] {
    return (this.db.prepare('SELECT body FROM operations WHERE did=? AND pending=1 ORDER BY seq')
      .all(did) as Row[]).map(row => JSON.parse(row.body) as Operation)
  }
  acknowledge(did: string, id: string): void {
    this.db.prepare('UPDATE operations SET pending=0 WHERE did=? AND id=?').run(did,id)
  }
  heads(did: string, field: Group): Operation[] {
    return (this.db.prepare(`SELECT o.body FROM heads h JOIN operations o ON h.did=o.did AND h.id=o.id
      WHERE h.did=? AND h.field=? ORDER BY o.lamport DESC, o.id DESC`).all(did, field) as Row[])
      .map(row => JSON.parse(row.body) as Operation)
  }
  projection(did: string): Projection {
    const language = this.heads(did, 'language')
    const ride = this.heads(did, 'ride')
    return { language, ride, deleted: this.setting('deleted:' + did) === '1' || ride.some(row => row.change.$type === op.deletedRide.$type) }
  }
  conflicts(did: string): number {
    return (this.db.prepare('SELECT count(*) AS count FROM conflicts WHERE did=?').get(did) as { count: number }).count
  }

  language(did: string) {
    const heads = this.heads(did, 'language')
    const localOnly = this.setting('language:local:' + did)
    if (localOnly) return { locale: localOnly, localOnly: true }
    const local = localeOf(heads.find(row => row.installation === this.installation))
    const space = localeOf(heads.find(row => row.installation !== this.installation && localeOf(row) !== local))
    if (!local || !space) return { locale: localeOf(heads[0]), localOnly: false }
    const version = hash(heads.map(row => row.id).sort().join(','))
    if (this.setting('language:accepted:' + did) === version) return { locale: space, localOnly: false }
    return { locale: local, localOnly: false, conflict: { version, local, space } }
  }

  stageLanguage(did: string, value: Language, requestId: string, share = false): void {
    this.transaction(() => {
      if (this.setting('language:request:' + did) === requestId) return
      this.set('language:request:' + did, requestId)
      const state = this.language(did)
      if (state.localOnly && !share) {
        this.set('language:local:' + did, value)
        return
      }
      if (!share && !state.conflict && state.locale === value) return
      this.set('language:local:' + did, '')
      this.set('language:accepted:' + did, '')
      const parents = state.conflict ? this.heads(did, 'language').filter(row => row.installation === this.installation) : undefined
      this.appendChange(did, op.language.$build({ locale: value }), requestId, parents)
    })
  }

  resolveLanguage(did: string, version: string, choice: LanguageChoice, requestId: string): boolean {
    return this.transaction(() => {
      const conflict = this.language(did).conflict
      if (!conflict || conflict.version !== version) return false
      if (choice === 'share') {
        this.appendChange(did, op.language.$build({ locale: conflict.local }), requestId)
        return true
      }
      // Retain identities for a later acknowledgement after an ambiguous write.
      for (const row of this.pending(did)) {
        if (group(row.change) === 'language') this.db.prepare('UPDATE operations SET pending=-1 WHERE did=? AND id=?').run(did, row.id)
      }
      this.rebuild(did)
      if (choice === 'local') this.set('language:local:' + did, conflict.local)
      else {
        this.set('language:backup:' + did, conflict.local)
        const remaining = this.heads(did, 'language')
        this.set('language:accepted:' + did, hash(remaining.map(row => row.id).sort().join(',')))
      }
      return true
    })
  }

  configuration(did: string, field: string) {
    const heads = this.heads(did, field)
    const basis = heads.map(row => row.id).sort()
    const valueOf = (row?: Operation) => row?.change.$type === op.configuration.$type ? row.change.value : null
    if (field === powerField) {
      return {value: heads.length ? mergePowerRecords(heads.map(valueOf)) : null, basis, conflict:null, localOnly:false}
    }
    if (field === raceField) {
      // These are the last menu choices, so concurrent saves need no user decision.
      // Only causal heads compete; a save that observed another always supersedes it.
      // Equal timestamps retain the stable Lamport/id order used by heads().
      const latest = heads.reduce<Operation | undefined>((best, row) =>
        !best || Date.parse(row.createdAt) > Date.parse(best.createdAt) ? row : best, undefined)
      return {value: valueOf(latest), basis, conflict:null, localOnly:false}
    }
    const override = this.setting(did + ':' + field + ':local')
    if (override) return { value: JSON.parse(override) as Configuration, localOnly: true, basis }
    const local = heads.find(row => row.installation === this.installation)
    const winner = heads.find(row => row.id !== local?.id &&
      !isDeepStrictEqual(valueOf(row), valueOf(local)))
    const version = hash(basis.join(','))
    const accepted = this.setting(did + ':' + field + ':accepted') === version
    const conflict = local && winner && !accepted ?
      { version, local: valueOf(local), space: valueOf(winner),
        spaceBasis: heads.filter(row => row.installation !== this.installation).map(row => row.id) } : null
    return { value: valueOf(accepted ? winner ?? heads[0] : local ?? heads[0]), basis, conflict, localOnly: false }
  }

  configurationFields(did: string) {
    const rows = this.db.prepare("SELECT DISTINCT field FROM heads WHERE did=? AND field LIKE 'settings:%'")
      .all(did) as {field: string}[]
    return Object.fromEntries(rows.map(({ field }) => [field, this.configuration(did, field)]))
  }

  stageConfiguration(did: string, value: Configuration, basis: string[], id: string): void {
    if (value.$type === op.catalogRiderDelta.$type) validateCatalogDelta(value)
    this.transaction(() => {
      const field = group(op.configuration.$build({ value }))
      const state = this.configuration(did, field)
      const power = field === powerField
      if (power) {
        value = mergePowerRecords([state.value, value])
        basis = state.basis
      }
      // A new menu choice replaces every observed version, including old conflicts.
      if (field === raceField) basis = state.basis
      if (state.localOnly) {
        this.set(did + ':' + field + ':local', JSON.stringify(value))
        return
      }
      if (!state.conflict && isDeepStrictEqual(state.value, value) &&
          (!(power || field === raceField) || basis.length <= 1)) return
      const change = op.configuration.$build({ value })
      const query = this.db.prepare('SELECT body FROM operations WHERE did=? AND id=? AND pending>=0')
      const parents = basis.flatMap(key => {
        const row = query.get(did, key) as Row | undefined
        if (!row) return []
        const parent = JSON.parse(row.body) as Operation
        return group(parent.change) === field ? [parent] : []
      })
      this.appendChange(did, change, id, parents)
    })
  }

  resolveConfiguration(did: string, field: string, version: string, choice: LanguageChoice, id: string) {
    return this.transaction(() => {
      const conflict = this.configuration(did, field).conflict
      if (!conflict?.local || conflict.version !== version) return false
      if (choice === 'share') {
        this.appendChange(did, op.configuration.$build({ value: conflict.local }), id)
        return true
      }
      for (const row of this.pending(did)) {
        if (group(row.change) === field) this.db.prepare('UPDATE operations SET pending=-1 WHERE did=? AND id=?').run(did, row.id)
      }
      this.rebuild(did)
      const key = did + ':' + field
      this.set(key + ':backup', JSON.stringify(conflict.local))
      if (choice === 'local') this.set(key + ':local', JSON.stringify(conflict.local))
      else this.set(key + ':accepted', hash(this.heads(did, field).map(row => row.id).sort().join(',')))
      return true
    })
  }

  rideConsent(did: string): RideConsent {
    const saved = this.setting('rideConsent:' + did)
    if (saved === 'manual' || saved === 'all') return {mode: saved}
    if (saved?.startsWith('new:') && uuid.test(saved.slice(4))) return {mode:'new', token:saved.slice(4)}
    return {mode:'all'}
  }

  setRideConsent(did: string, mode: RideConsentMode): RideConsent {
    const current = this.rideConsent(did)
    if (current.mode === mode) return current
    this.set('rideConsent:' + did, mode === 'new' ? 'new:' + randomUUID() : mode)
    return this.rideConsent(did)
  }

  private permitsAutomaticRide(did: string, proof?: string | null): boolean {
    const consent = this.rideConsent(did)
    return consent.mode === 'all' || (consent.mode === 'new' && consent.token === proof)
  }

  rideMayPush(did: string, id: string): boolean {
    const row = this.db.prepare('SELECT automatic,consent FROM ride_jobs WHERE did=? AND id=?')
      .get(did,id) as RideJob | undefined
    return row?.automatic !== 1 || this.permitsAutomaticRide(did, row.consent)
  }

  setRideFailed(did: string, id: string, failed: boolean): void {
    this.db.prepare(`INSERT INTO ride_jobs(did,id,automatic,failed) VALUES (?,?,0,?)
      ON CONFLICT(did,id) DO UPDATE SET failed=excluded.failed`).run(did,id,+failed)
  }

  failedRides(did: string): string[] {
    return (this.db.prepare(`SELECT j.id FROM ride_jobs j WHERE j.did=? AND j.failed=1 AND EXISTS (
      SELECT 1 FROM heads h JOIN operations o ON o.did=h.did AND o.id=h.id
      WHERE h.did=j.did AND h.field='ride:' || j.id AND o.pending=1)`).all(did) as {id: string}[])
      .map(row => row.id)
  }

  retryRide(did: string, id: string): boolean {
    if (!this.db.prepare('SELECT 1 FROM ride_uploads WHERE did=? AND id=?').get(did,id)) return false
    this.db.prepare(`INSERT INTO ride_jobs(did,id,automatic,failed) VALUES (?,?,0,0)
      ON CONFLICT(did,id) DO UPDATE SET automatic=0, failed=0`).run(did,id)
    return true
  }

  stageRide(did: string, job: RideEntries, change: Change, id: string, omnium?: Change,
    automatic = false, proof?: string): void {
    this.transaction(() => {
      if (automatic && !this.permitsAutomaticRide(did, proof)) throw new Error('RideConsentRequired')
      const previous = this.rideUpload(did, job.record.id)
      if (previous && (!isDeepStrictEqual(previous.record, job.record) ||
          hash(previous.fit) !== hash(job.fit) || hash(previous.samples) !== hash(job.samples))) {
        throw new Error('RecordCollision')
      }
      if (!previous) this.db.prepare('INSERT INTO ride_uploads VALUES (?,?,?,?,?)')
        .run(did, job.record.id, JSON.stringify(lexToJson(job.record)), job.fit, job.samples)
      this.db.prepare(`INSERT INTO ride_jobs(did,id,automatic,consent) VALUES (?,?,?,?)
        ON CONFLICT(did,id) DO UPDATE SET automatic=min(automatic, excluded.automatic),
          consent=coalesce(excluded.consent, consent)`)
        .run(did,job.record.id,+automatic,proof ?? null)
      this.appendChange(did, change, id)
      if (omnium?.$type === op.omniumProgress.$type) this.appendOmnium(did, omnium, randomUUID())
    })
  }

  stageSprint(did: string, change: ReturnType<typeof op.sprintProgress.$build>, requestId: string): void {
    this.transaction(() => {
      sprintState(change)
      const heads = this.heads(did, group(change))
      const supersedes = (next: op.SprintProgress, previous: op.SprintProgress) => {
        if (!previous.journal.every((event, i) => event === next.journal[i])) return false
        const a = sprintState(next)
        const b = sprintState(previous)
        if (b.status === 'stopped' || b.status === 'completed') {
          return a.status === b.status && next.journal.length === previous.journal.length && a.clock >= b.clock
        }
        if (a.status === 'stopped' && a.clock < b.clock) return false
        return next.journal.length > previous.journal.length || a.clock >= b.clock
      }
      if (heads.some(row => row.change.$type === op.sprintProgress.$type &&
        (isDeepStrictEqual(row.change, change) || !supersedes(change, row.change) && supersedes(row.change, change)))) return
      const parents = heads.filter(row => row.change.$type === op.sprintProgress.$type && supersedes(change, row.change))
      this.appendChange(did, change, requestId, parents)
    })
  }

  stageOmnium(did: string, change: Extract<Change, { $type: typeof op.omniumProgress.$type }>, requestId: string): void {
    this.transaction(() => this.appendOmnium(did, change, requestId))
  }

  private appendOmnium(did: string, change: Extract<Change, { $type: typeof op.omniumProgress.$type }>, requestId: string) {
    const heads = this.heads(did, group(change))
    if (heads.some(row => isDeepStrictEqual(row.change, change))) return
    const parents = heads.filter(row => {
      if (row.change.$type !== op.omniumProgress.$type) return false
      const previous = row.change
      const extendsStages = previous.stages.every((stage, i) => stage.attemptId === change.stages[i]?.attemptId &&
        (!stage.rideId || stage.rideId === change.stages[i]?.rideId))
      return extendsStages && (previous.status === 'active' ||
        previous.status === change.status && previous.stages.length === change.stages.length)
    })
    if (!parents.length && heads.some(row => {
      if (row.change.$type !== op.omniumProgress.$type) return false
      const previous = row.change
      return change.status === 'active' && (previous.status !== 'active' || previous.stages.length > change.stages.length) &&
        change.stages.every((stage, i) => stage.attemptId === previous.stages[i]?.attemptId &&
          (!stage.rideId || stage.rideId === previous.stages[i]?.rideId))
    })) return
    this.appendChange(did, change, requestId, parents)
  }

  rideUpload(did: string, id: string): RideEntries | undefined {
    const item = this.db.prepare('SELECT record,fit,samples FROM ride_uploads WHERE did=? AND id=?')
      .get(did, id) as {record: string, fit: Uint8Array, samples: Uint8Array} | undefined
    return item && { ...item, record: JSON.parse(item.record) as ride.Main }
  }

  published(did: string): Operation[] {
    return (this.db.prepare(`SELECT o.body FROM heads h JOIN operations o ON h.did=o.did AND h.id=o.id
      WHERE h.did=? AND (h.field LIKE 'ride:%' OR h.field LIKE 'omnium:%' OR h.field LIKE 'sprint:%') AND o.pending=0
      ORDER BY o.lamport DESC, o.id DESC`).all(did) as Row[]).map(row => JSON.parse(row.body) as Operation)
  }

  append(did: string, change: Change, requestId: string): void {
    this.transaction(() => this.appendChange(did, change, requestId))
  }

  private appendChange(did: string, change: Change, requestId: string, parents?: Operation[]): void {
    const previous = this.db.prepare('SELECT body FROM operations WHERE did=? AND id=?').get(did, requestId) as Row | undefined
    if (previous) {
      if (!isDeepStrictEqual(JSON.parse(previous.body).change, change)) throw new Error('OperationCollision')
      return
    }
    const field = group(change)
    const heads = parents ?? this.heads(did, field)
    if (field === 'ride' && this.setting('deleted:' + did) === '1' || heads.some(row => row.change.$type === op.deletedRide.$type) ||
        heads.length === 1 && isDeepStrictEqual(heads[0].change, change)) return
    const { seq, clock } = this.db.prepare(`SELECT
      coalesce(max(CASE WHEN installation=? THEN seq END),0) AS seq,
      coalesce(max(lamport),0) AS clock FROM operations WHERE did=?`)
      .get(this.installation, did) as {seq: number, clock: number}
    const record = op.main.$build({ id: requestId, installation: this.installation,
      sequence: seq + 1, lamport: clock + 1, parents: heads.map(row => row.id).sort(),
      change, createdAt: currentDatetimeString() })
    this.ingest(did, [record], true)
  }

  ingest(did: string, records: Operation[], pending = false): void {
    if (!records.length) return
    const insert = this.db.prepare('INSERT OR IGNORE INTO operations VALUES (?,?,?,?,?,?,?)')
    const existing = this.db.prepare('SELECT body FROM operations WHERE did=? AND id=?')
    for (const raw of records) {
      const record = validateOperation(raw.id, raw)
      const result = insert.run(did, record.id, record.installation, record.sequence, record.lamport,
        JSON.stringify(record), +pending)
      if (!result.changes) {
        const prior = existing.get(did, record.id) as Row | undefined
        if (!prior || !isDeepStrictEqual(JSON.parse(prior.body), record)) throw new Error('OperationCollision')
        if (!pending) this.acknowledge(did, record.id)
      }
    }
    this.rebuild(did)
  }

  private rebuild(did: string): void {
    const operations = (this.db.prepare('SELECT body FROM operations WHERE did=? AND pending>=0 ORDER BY lamport,id')
      .all(did) as Row[]).map(row => JSON.parse(row.body) as Operation)
    const byId = new Map(operations.map(row => [row.id, row]))
    const integrated = new Set<string>()
    const heads = new Map<string, Map<string, Operation>>()
    for (const row of operations) {
      const field = group(row.change)
      for (const id of row.parents) {
        const parent = byId.get(id)
        if (parent && (group(parent.change) !== field || parent.lamport >= row.lamport)) {
          throw new Error('InvalidCausality')
        }
      }
      if (row.parents.some(id => !integrated.has(id))) continue
      integrated.add(row.id)
      const fieldHeads = heads.get(field) ?? new Map<string, Operation>()
      heads.set(field, fieldHeads)
      for (const id of row.parents) {
        // Keep tombstones terminal even when a client later cites one as a parent.
        if (byId.get(id)?.change.$type !== op.deletedRide.$type) fieldHeads.delete(id)
      }
      fieldHeads.set(row.id, row)
    }
    this.db.prepare('DELETE FROM heads WHERE did=?').run(did)
    this.db.prepare('DELETE FROM conflicts WHERE did=?').run(did)
    for (const [field, fieldHeads] of heads) {
      const candidates = [...fieldHeads.values()]
      for (const row of candidates) this.db.prepare('INSERT INTO heads VALUES (?,?,?)').run(did, field, row.id)
      if (field !== raceField && new Set(candidates.map(row => JSON.stringify(row.change))).size > 1) {
        this.db.prepare('INSERT INTO conflicts VALUES (?,?,?)').run(did, field, JSON.stringify(candidates))
      }
    }
  }

  cursor(did: string): Head | undefined {
    return this.db.prepare('SELECT rev,state FROM cursors WHERE did=?').get(did) as Head | undefined
  }
  cid(did: string, collection: string, key: string): string | undefined {
    return (this.db.prepare('SELECT cid FROM ids WHERE did=? AND collection=? AND key=?')
      .get(did,collection,key) as {cid: string} | undefined)?.cid
  }
  savePull(did: string, reset: boolean, head: Head | undefined,
    ids: {collection: string, rkey: string, cid: string | null}[], records: Operation[], deleted = false): void {
    this.transaction(() => {
      if (reset) this.db.prepare('DELETE FROM ids WHERE did=?').run(did)
      for (const { collection, rkey, cid } of ids) {
        if (cid) this.db.prepare('INSERT OR REPLACE INTO ids VALUES (?,?,?,?)').run(did,collection,rkey,cid)
        else this.db.prepare('DELETE FROM ids WHERE did=? AND collection=? AND key=?').run(did,collection,rkey)
      }
      if (head) this.db.prepare('INSERT OR REPLACE INTO cursors VALUES (?,?,?)').run(did,head.rev,head.state)
      else this.db.prepare('DELETE FROM cursors WHERE did=?').run(did)
      if (deleted) this.set('deleted:' + did, '1')
      this.ingest(did, records)
    })
  }
  transfer(did: string, kind: FileKind): {cid: string, bytes: Uint8Array} | undefined {
    return this.db.prepare('SELECT cid,bytes FROM transfers WHERE did=? AND kind=?').get(did,kind) as {cid: string, bytes: Uint8Array} | undefined
  }
  saveTransfer(did: string, kind: FileKind, cid: string, bytes: Uint8Array): void {
    this.db.prepare('INSERT OR REPLACE INTO transfers VALUES (?,?,?,?)').run(did,kind,cid,bytes)
  }
  clearTransfers(did: string): void {
    this.db.prepare('DELETE FROM transfers WHERE did=?').run(did)
  }
}

