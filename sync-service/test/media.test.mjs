import assert from 'node:assert/strict'
import { randomUUID } from 'node:crypto'
import { mkdtemp, readFile, rm } from 'node:fs/promises'
import path from 'node:path'
import { tmpdir } from 'node:os'
import { test } from 'node:test'
import { Client } from '@atproto/lex'
import { event, validateMedia, MediaStore, MediaSpace, syncMedia, mediaField } from '../dist/media.js'
import { hasMediaPermissions, hasSyncPermissions } from '../dist/auth.js'
import { scopedDirectory } from '../dist/activity.js'
import { files } from '../dist/model.js'
const owner='did:plc:aaaaaaaaaaaaaaaaaaaaaaaa'
const other='did:plc:bbbbbbbbbbbbbbbbbbbbbbbb'
const mediaId='a'.repeat(64)
const type='be.wielerpraat.media.space.personal'
const uri='at:space/'+owner+'/'+type+'/self'
const signal=AbortSignal.timeout(15000)
const build=(change,changedAtMs,id=randomUUID())=>event.main.$build({id,changedAtMs,change})
const progress=(pos,time,done=false)=>build(event.progress.$build({mediaId,positionMs:pos,durationMs:120000,completed:done}),time)

test('event semantics, owner scope and backwards compatible OAuth grants', async()=>{
  const metadata=JSON.parse(await readFile(new URL('../oauth-client-metadata.json',import.meta.url),'utf8'))
  const old=metadata.scope.split(' ').filter(x=>!x.startsWith('space:'+type+'?')).join(' ')
  assert.ok(hasSyncPermissions(old,owner)); assert.equal(hasMediaPermissions(old,owner),false)
  assert.ok(hasMediaPermissions(metadata.scope,owner))
  const wrong=metadata.scope.replace('space:'+type+'?authority=self','space:'+type+'?authority='+other)
  assert.equal(hasMediaPermissions(wrong,owner),false)
  assert.equal(hasMediaPermissions(metadata.scope.replace('collection=be.wielerpraat.media.playback.event&action=read_self&action=create','collection=be.wielerpraat.media.playback.event&action=read_self'),owner),false)
  const p=progress(3000,10)
  assert.equal(validateMedia(p.id,p).change.positionMs,3000)
  assert.throws(()=>validateMedia(p.id,{...p,change:{...p.change,positionMs:120001}}))
  assert.throws(()=>validateMedia(p.id,{...p,change:{...p.change,mediaId:'x'.repeat(64)}}))
  assert.throws(()=>validateMedia(p.id,{...p,change:event.feed.$build({url:'https://user:secret@example.com/feed',enabled:true})}))
})

test('Media Space uses only the same owner private repo; immutable retries and unsafe policy refusal',async()=>{
  let policy, drop=false
  const records=new Map(), calls=[]
  const json=(body,status=200)=>Response.json(body,{status})
  const cid=files.fit.record.file.blob.ref.toString()
  const agent=did=>({did,fetchHandler:async(target,init)=>{
    const url=new URL(target,'https://pds.test.invalid'),method=url.pathname.split('/').pop()
    calls.push(method)
    if(did!==owner)return json({error:'Forbidden'},403)
    if(method==='com.atproto.space.getSpace')return policy?json({policy,space:uri}):json({error:'SpaceNotFound'},404)
    if(method==='com.atproto.space.createSpace'){
      const input=JSON.parse(init.body);assert.equal(input.spaceType,type);assert.equal(input.skey,'self')
      policy=input.policy;return json({space:uri})
    }
    if(method==='com.atproto.space.getRecord'){
      assert.equal(url.searchParams.get('space'),uri);assert.equal(url.searchParams.get('repo'),owner)
      const key=url.searchParams.get('rkey'),value=records.get(key)
      return value?json({uri:'at://'+owner+'/'+event.main.$type+'/'+key,cid,value}):json({error:'RecordNotFound'},400)
    }
    if(method==='com.atproto.space.createRecord'){
      const input=JSON.parse(init.body);assert.equal(input.space,uri);assert.equal(input.repo,owner)
      assert.equal(input.collection,event.main.$type)
      if(records.has(input.rkey))return json({error:'RecordAlreadyExists'},400)
      records.set(input.rkey,input.record)
      if(drop){drop=false;return json({error:'InternalServerError'},500)}
      return json({uri:'at://'+owner+'/'+event.main.$type+'/'+input.rkey,cid})
    }
    throw Error('Unexpected public or unrelated RPC: '+method)
  }})
  const space=new MediaSpace(new Client(agent(owner)))
  await space.ensure(signal);await space.ensure(signal)
  assert.equal(calls.filter(x=>x==='com.atproto.space.createSpace').length,1)
  const p=progress(3000,10);drop=true
  await space.push(p,signal);await space.push(p,signal)
  assert.equal(records.size,1)
  await assert.rejects(space.push({...p,change:{...p.change,positionMs:1}},signal),/RecordCollision/)
  policy={$type:'com.atproto.memberspace.policy'}
  await assert.rejects(space.ensure(signal),/UnsafeSpace/)
  await assert.rejects(new MediaSpace(new Client(agent(other))).ensure(signal))
})

test('two clients converge per field, including backward seek, completion, offline removal and retries',async()=>{
  const dir=await mkdtemp(path.join(tmpdir(),'velo-media-'))
  const a=new MediaStore(path.join(dir,'a.db')),b=new MediaStore(path.join(dir,'b.db'))
  const remote=new Map();let offline=false
  const host={did:owner,ensure:async()=>{if(offline)throw Error('Offline')},pull:async store=>store.savePull(owner,false,undefined,[],[...remote.values()]),push:async item=>remote.set(item.id,item)}
  const pull=store=>syncMedia(store,host,dir,signal)
  try {
    a.stage(owner,progress(40000,100))
    a.stage(owner,progress(42000,110))
    assert.equal(a.pending(owner).length,1) // unsent state coalesced
    await pull(a); await pull(b)
    assert.equal(b.latest(owner)[0].change.positionMs,42000)
    b.stage(owner,progress(120000,200,true));await pull(b);await pull(a)
    assert.equal(a.latest(owner)[0].change.completed,true)
    // User explicitly replays/seeks backwards: latest event, not max position.
    a.stage(owner,progress(5000,300));await pull(a);await pull(b)
    assert.equal(b.latest(owner)[0].change.positionMs,5000)
    assert.equal(b.latest(owner)[0].change.completed,false)
    const fav=enabled=>event.favourite.$build({mediaId,enabled})
    const feed=enabled=>event.feed.$build({url:'https://example.test/podcast.xml',enabled})
    a.stage(owner,build(fav(true),400));a.stage(owner,build(feed(true),400))
    a.stage(owner,build(event.volume.$build({permille:350}),400))
    await pull(a);await pull(b)
    b.stage(owner,build(fav(false),500));b.stage(owner,build(feed(false),500))
    b.stage(owner,build(event.continuous.$build({enabled:true}),500))
    offline=true;await assert.rejects(pull(b),/Offline/);assert.equal(b.pending(owner).length,3)
    // Stale offline progress cannot overwrite a more recent remote position.
    a.stage(owner,progress(7000,250));assert.equal(a.pending(owner).length,0)
    offline=false;await pull(b);await pull(a)
    const latest=Object.fromEntries(a.latest(owner).map(item=>[mediaField(item),item.change]))
    assert.equal(latest['favourite:'+mediaId].enabled,false)
    assert.equal(latest['feed:https://example.test/podcast.xml'].enabled,false)
    assert.equal(latest.volume.permille,350);assert.equal(latest.continuous.enabled,true)
    assert.equal(a.latest(other).length,0)
    const snapshot=JSON.parse(await readFile(path.join(scopedDirectory(dir,'received',owner),'media.json'),'utf8'))
    assert.equal(snapshot.did,owner);assert.equal(snapshot.events.length,5)
    assert.equal(a.pending(owner).length,0)
  }finally{a.db.close();b.db.close();await rm(dir,{recursive:true,force:true})}
})

test('shared playlist: one entry per episode, playable via WielerPraat GUID or MP3 URL; unknown records are skipped',async()=>{
  const queue=items=>build(event.queue.$build({items}),5)
  const ok=queue([{mediaId,guid:'https://www.wielerpraat.be/artikel/abc'},{mediaId:'c'.repeat(64),audioUrl:'https://own.example/ep.mp3',title:'Own',show:'Club'}])
  assert.equal(validateMedia(ok.id,ok).change.items.length,2)
  assert.equal(mediaField(ok),'queue')
  for (const items of [[{mediaId}],[{mediaId,guid:'not a url'}],[{mediaId,guid:'https://a'},{mediaId,guid:'https://b'}],[{mediaId:'X'.repeat(64),guid:'https://a'}]]) {
    const bad=queue(items)
    assert.throws(()=>validateMedia(bad.id,bad),/InvalidMedia|Error/)
  }
  const dir=await mkdtemp(path.join(tmpdir(),'media-')), store=new MediaStore(path.join(dir,'m.db'))
  const good=progress(1000,5), id='11111111-1111-4111-8111-111111111111'
  const unknown={$type:event.main.$type,id,changedAtMs:6,change:{$type:event.main.$type+'#future',x:1}}
  const space=Object.create(MediaSpace.prototype)
  space.did=owner
  space.space={pullRepo:async()=>({type:'snapshot',head:{rev:'r1',state:new Uint8Array([1])},
    records:[{collection:event.main.$type,rkey:good.id,cid:'c1',record:good},{collection:event.main.$type,rkey:id,cid:'c2',record:unknown}]})}
  const warn = console.warn
  try {
    console.warn = () => {}
    await space.pull(store, signal)
    assert.equal(store.read(owner, good.id)?.id, good.id)
    assert.equal(store.read(owner, id), undefined)
  } finally {
    console.warn = warn
    store.db.close()
    await rm(dir, {recursive: true, force: true})
  }
})
