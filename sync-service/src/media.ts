import { Client, parseCid, lexToJson, type DidString, type LexMap } from '@atproto/lex'
import { personalspace, SpaceClient, SpaceManager } from '@atproto/lex-space'
import { DatabaseSync } from 'node:sqlite'
import { isDeepStrictEqual } from 'node:util'
import { main as definition } from './generated/be/wielerpraat/media/space/personal.js'
import * as event from './generated/be/wielerpraat/media/playback/event.js'
import { rpcError } from './space.js'
import { uuid } from './model.js'
import { publishLocal, scopedDirectory } from './activity.js'

export { event }
export type MediaEvent = event.Main
const hex = /^[0-9a-f]{64}$/
type Head = { rev: string, state: Uint8Array }
type Row = { body: string }
const same = (a: MediaEvent, b: MediaEvent) => isDeepStrictEqual(lexToJson(a), lexToJson(b))
const webUrl = (url: unknown) => typeof url === 'string' && /^https?:\/\//.test(url) && !/\s/.test(url) &&
  URL.canParse(url) && Buffer.byteLength(url,'utf8') <= 4096
export function validateMedia(key: string, value: unknown): MediaEvent {
  const item = event.main.parse(value)
  if (item.id !== key || !uuid.test(key) || !Number.isSafeInteger(item.changedAtMs)) throw new Error('InvalidMedia')
  const change = item.change
  if ('mediaId' in change && !hex.test(change.mediaId)) throw new Error('InvalidMedia')
  if (change.$type === event.progress.$type && (change.positionMs > change.durationMs ||
      (change.completed && (change.durationMs === 0 || change.positionMs !== change.durationMs)))) throw new Error('InvalidMedia')
  if (change.$type === event.feed.$type) {
    // User-added RSS URLs are private. Accept the exact same HTTP(S) URL identity as the game.
    const parsed = URL.parse(change.url)
    if (!parsed || !/^https?:\/\//.test(change.url) || !['https:', 'http:'].includes(parsed.protocol) || change.url.trim() !== change.url || parsed.username || parsed.password || Buffer.byteLength(change.url,'utf8') > 4096 ||
        /\s/.test(change.url)) throw new Error('InvalidMedia')
  }
  if (change.$type === event.queue.$type) {
    // The shared playlist: each episode once, playable through a WielerPraat GUID or its MP3 URL.
    const seen = new Set<string>()
    for (const entry of change.items) {
      if (!hex.test(entry.mediaId) || seen.has(entry.mediaId)) throw new Error('InvalidMedia')
      seen.add(entry.mediaId)
      if (entry.guid !== undefined && !webUrl(entry.guid)) throw new Error('InvalidMedia')
      if (entry.audioUrl !== undefined && !webUrl(entry.audioUrl)) throw new Error('InvalidMedia')
      if (entry.guid === undefined && entry.audioUrl === undefined) throw new Error('InvalidMedia')
    }
  }
  return item
}
export function mediaField(item: MediaEvent): string {
  const change = item.change
  const type = change.$type.split('#')[1]
  if ('mediaId' in change) return type + ':' + change.mediaId
  if ('url' in change) return type + ':' + change.url
  return type
}
export function newer(a: MediaEvent, b: MediaEvent): boolean {
  return a.changedAtMs > b.changedAtMs || (a.changedAtMs === b.changedAtMs && a.id > b.id)
}

/** A distinct DID-scoped database, cursor and outbox; no interaction with training records. */
export class MediaStore {
  readonly db: DatabaseSync
  constructor(filename: string) {
    this.db = new DatabaseSync(filename)
    this.db.exec(`
      PRAGMA journal_mode=WAL;
      PRAGMA synchronous=FULL;
      PRAGMA busy_timeout=3000;
      CREATE TABLE IF NOT EXISTS events(did TEXT NOT NULL,id TEXT NOT NULL,field TEXT NOT NULL,
        changed INTEGER NOT NULL,body TEXT NOT NULL,pending INTEGER NOT NULL,PRIMARY KEY(did,id));
      CREATE INDEX IF NOT EXISTS media_field ON events(did,field,changed DESC,id DESC);
      CREATE TABLE IF NOT EXISTS cursors(did TEXT PRIMARY KEY,rev TEXT,state BLOB);
      CREATE TABLE IF NOT EXISTS ids(did TEXT NOT NULL,collection TEXT,key TEXT,cid TEXT,
        PRIMARY KEY(did,collection,key));
    `)
  }
  transaction<T>(work: () => T): T {
    this.db.exec('BEGIN IMMEDIATE')
    try { const result = work(); this.db.exec('COMMIT'); return result }
    catch (error) { this.db.exec('ROLLBACK'); throw error }
  }
  private read(did: string, id: string): MediaEvent | undefined {
    const row = this.db.prepare('SELECT body FROM events WHERE did=? AND id=?').get(did,id) as Row | undefined
    return row && validateMedia(id, JSON.parse(row.body))
  }
  private insert(did: string, item: MediaEvent, pending: boolean) {
    this.db.prepare('INSERT INTO events VALUES(?,?,?,?,?,?)').run(did,item.id,mediaField(item),item.changedAtMs,
      JSON.stringify(lexToJson(item)),+pending)
  }
  latest(did: string): MediaEvent[] {
    return (this.db.prepare(`SELECT body FROM (SELECT body,ROW_NUMBER() OVER
      (PARTITION BY field ORDER BY changed DESC,id DESC) AS rank FROM events WHERE did=?) WHERE rank=1`)
      .all(did) as Row[]).map(row => JSON.parse(row.body) as MediaEvent)
  }
  private latestField(did: string, field: string): MediaEvent | undefined {
    const row = this.db.prepare('SELECT body FROM events WHERE did=? AND field=? ORDER BY changed DESC,id DESC LIMIT 1')
      .get(did,field) as Row | undefined
    return row && JSON.parse(row.body) as MediaEvent
  }
  stage(did: string, value: unknown) {
    const item = event.main.parse(value)
    validateMedia(item.id,item)
    this.transaction(() => {
      const existing = this.read(did,item.id)
      if (existing) { if (!same(existing,item)) throw new Error('RecordCollision'); return }
      const field = mediaField(item)
      const latest = this.latestField(did,field)
      if (latest && !newer(item,latest)) return
      // Only unsent events are coalesced. Published records are immutable.
      this.db.prepare('DELETE FROM events WHERE did=? AND field=? AND pending=1').run(did,field)
      this.insert(did,item,true)
    })
  }
  pending(did: string): MediaEvent[] {
    return (this.db.prepare('SELECT body FROM events WHERE did=? AND pending=1 ORDER BY changed,id').all(did) as Row[])
      .map(row => JSON.parse(row.body) as MediaEvent)
  }
  count(did: string): number { return this.pending(did).length }
  acknowledge(did: string,id: string) { this.db.prepare('UPDATE events SET pending=0 WHERE did=? AND id=?').run(did,id) }
  current(did: string,item: MediaEvent) { return this.latestField(did,mediaField(item))?.id === item.id }
  discard(did: string,id: string) { this.db.prepare('DELETE FROM events WHERE did=? AND id=? AND pending=1').run(did,id) }
  cursor(did: string): Head | undefined {
    return this.db.prepare('SELECT rev,state FROM cursors WHERE did=?').get(did) as Head | undefined
  }
  cid(did: string,collection: string,key: string): string | undefined {
    return (this.db.prepare('SELECT cid FROM ids WHERE did=? AND collection=? AND key=?').get(did,collection,key) as {cid:string}|undefined)?.cid
  }
  savePull(did: string, reset: boolean, head: Head|undefined,
    ids: {collection:string,rkey:string,cid:string|null}[], records: MediaEvent[]) {
    this.transaction(() => {
      if (reset) this.db.prepare('DELETE FROM ids WHERE did=?').run(did)
      for (const {collection,rkey,cid} of ids) {
        if (cid) this.db.prepare('INSERT OR REPLACE INTO ids VALUES(?,?,?,?)').run(did,collection,rkey,cid)
        else this.db.prepare('DELETE FROM ids WHERE did=? AND collection=? AND key=?').run(did,collection,rkey)
      }
      for (const item of records) {
        const existing = this.read(did,item.id)
        if (existing && !same(existing,item)) throw new Error('RecordCollision')
        if (existing) this.acknowledge(did,item.id)
        else this.insert(did,item,false)
      }
      if (head) this.db.prepare('INSERT OR REPLACE INTO cursors VALUES(?,?,?)').run(did,head.rev,head.state)
      else this.db.prepare('DELETE FROM cursors WHERE did=?').run(did)
    })
  }
}
export class MediaSpace {
  readonly did: DidString
  private readonly space
  private readonly manager
  constructor(private readonly client: Client, options: SpaceClient.Options = {}) {
    this.did = client.assertDid
    this.space = SpaceClient.openSpace(definition,{authority:this.did},{...options,agent:client.agent})
    this.manager = new SpaceManager(this.space.agent,this.space.ref)
  }
  private async policy(signal: AbortSignal) {
    const {policy,space} = await this.manager.getSpace({signal})
    if (space !== this.manager.uri || policy.$type !== personalspace.policy.$type) throw new Error('UnsafeSpace')
    personalspace.policy.$validate(policy)
  }
  async ensure(signal: AbortSignal) {
    try { await this.policy(signal) }
    catch (error) {
      if (rpcError(error) !== 'SpaceNotFound') throw error
      try { await SpaceClient.createSpace(this.client.agent,definition,{policy:personalspace.policy.$build({})},{signal}) }
      catch (creation) { if (rpcError(creation) !== 'SpaceAlreadyExists') throw creation }
      await this.policy(signal)
    }
  }
  async pull(store: MediaStore, signal: AbortSignal) {
    const pulled = await this.space.pullRepo({repo:this.did,signal,head:store.cursor(this.did),
      lookup:(collection,key) => {
        const cid=store.cid(this.did,collection,key)
        return cid ? parseCid(cid) : null
      }})
    const entries = pulled.type === 'snapshot' ? pulled.records : pulled.type === 'changes' ? pulled.changes : []
    const records: MediaEvent[] = []
    for (const {collection,rkey,cid,record} of entries) {
      if (collection !== event.main.$type || !cid) continue
      // A record from a newer contract (or an invalid one) must not stop all other media sync.
      try { records.push(validateMedia(rkey,record)) }
      catch { console.warn('media: skipped unknown or invalid record', rkey) }
    }
    signal.throwIfAborted()
    store.savePull(this.did,pulled.type !== 'changes',pulled.type === 'empty' ? undefined : pulled.head,
      entries.map(({collection,rkey,cid})=>({collection,rkey,cid:cid?.toString()??null})),records)
  }
  private async read(key: string, signal: AbortSignal): Promise<LexMap|null> {
    try { return (await this.space.getRecord(event.main.$type,key,{signal})).body.value }
    catch (error) { if (['RecordNotFound','RepoNotFound'].includes(rpcError(error))) return null; throw error }
  }
  async push(item: MediaEvent, signal: AbortSignal) {
    validateMedia(item.id,item)
    const previous = await this.read(item.id,signal)
    if (previous) { if (!same(validateMedia(item.id,previous),item)) throw new Error('RecordCollision'); return }
    try { await this.space.createRecord(item,item.id,{signal}) }
    catch (error) {
      signal.throwIfAborted()
      const committed = await this.read(item.id,signal)
      if (!committed) throw error
      if (!same(validateMedia(item.id,committed),item)) throw new Error('RecordCollision')
    }
  }
}
export interface MediaTransport {
  readonly did: string
  ensure(signal: AbortSignal): Promise<void>
  pull(store: MediaStore,signal: AbortSignal): Promise<void>
  push(item: MediaEvent,signal: AbortSignal): Promise<void>
}
export async function syncMedia(store: MediaStore, space: MediaTransport, root: string, signal: AbortSignal) {
  const {did}=space
  await space.ensure(signal)
  await space.pull(store,signal)
  for (const item of store.pending(did).slice(0,100)) {
    signal.throwIfAborted()
    if (!store.current(did,item)) { store.discard(did,item.id); continue }
    await space.push(item,signal)
    signal.throwIfAborted()
    store.acknowledge(did,item.id)
  }
  await space.pull(store,signal)
  signal.throwIfAborted()
  await publishLocal(scopedDirectory(root,'received',did),'media.json',JSON.stringify({did,events:store.latest(did)}))
}
