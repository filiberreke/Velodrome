import { currentDatetimeString } from '@atproto/lex'
import { DatabaseSync } from 'node:sqlite'
import { randomUUID } from 'node:crypto'
import { isDeepStrictEqual } from 'node:util'
import { group, hash, op, validateOperation, type Change, type Operation, type FileKind } from './model.js'

type Head = { rev: string, state: Uint8Array }
type Group = ReturnType<typeof group>
type Account = { did: string, handle: string, auto: number, lastSync?: string }
type Row = { body: string }
type Projection = { language: Operation[], ride: Operation[], deleted: boolean }
type Language = 'en' | 'nl'
export type LanguageChoice = 'local' | 'share' | 'space'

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
      CREATE TABLE IF NOT EXISTS transfers (did TEXT, kind TEXT, cid TEXT, bytes BLOB NOT NULL,
        PRIMARY KEY(did,kind));
    `)
    this.db.prepare("INSERT OR IGNORE INTO local VALUES ('installation', ?)").run(randomUUID())
    this.installation = this.setting('installation')!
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
  account(): Account | undefined {
    return this.db.prepare('SELECT * FROM accounts WHERE did = ?').get(this.setting('active') ?? '') as Account | undefined
  }
  activate(did: string, handle: string): void {
    this.transaction(() => {
      this.db.prepare(`INSERT INTO accounts(did,handle) VALUES (?,?) ON CONFLICT(did)
        DO UPDATE SET handle=excluded.handle`).run(did, handle)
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
    const heads = { language: new Map<string, Operation>(), ride: new Map<string, Operation>() }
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
      for (const id of row.parents) {
        // Keep tombstones terminal even when a client later cites one as a parent.
        if (byId.get(id)?.change.$type !== op.deletedRide.$type) heads[field].delete(id)
      }
      heads[field].set(row.id, row)
    }
    this.db.prepare('DELETE FROM heads WHERE did=?').run(did)
    this.db.prepare('DELETE FROM conflicts WHERE did=?').run(did)
    for (const field of ['language', 'ride'] as const) {
      const candidates = [...heads[field].values()]
      for (const row of candidates) this.db.prepare('INSERT INTO heads VALUES (?,?,?)').run(did, field, row.id)
      if (new Set(candidates.map(row => JSON.stringify(row.change))).size > 1) {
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
