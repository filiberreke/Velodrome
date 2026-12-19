import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { test } from 'node:test';
import { JSDOM } from 'jsdom';
import { collection, newPublicRecordKey, projectPublicRide } from './public-ride.js';
import { detailsCollection } from './public-ride-details.js';
import { buildPublicRideIndex, didDocumentUrl } from './public-ride-index.mjs';
import { publicAddress } from './public-index-http.mjs';
import { mountCommunityTimeline } from '../../website/assets/community-timeline.js';

const a = 'did:plc:' + 'a'.repeat(24);
const b = 'did:web:track.example:members:renner';
const now = new Date('2026-12-15T20:01:00Z');
const ok = (body) => ({ status:200, body });
const failure = (status, error) => ({status, body:{error}});
const row = (did, offset, overrides = {}) => ({
  uri:'at://' + did + '/' + collection + '/' + newPublicRecordKey(now.getTime() + offset, 0),
  cid:'cid-' + offset,
  value: {
    ...projectPublicRide({
      final:true, kind:'race', powerSource:'physical', powerProvenance:'measured',
      startedAt:'2026-12-14T18:43:02Z', distanceMm:6543210, durationMs:512700,
      stats:{averagePowerMilliwatts:231000}, venue:{venueId:'gent'}, race:{performance:{finishMs:510256}},
    }, now),
    ...overrides,
  },
});

function sources({ documents = {}, records = {}, detailsByDid = {}, repoPages = [[a], [b]] } = {}) {
  const calls = [];
  const get = async (url) => {
    calls.push(url.href);
    const cursor = url.searchParams.get('cursor');
    if (url.pathname.endsWith('.listReposByCollection')) {
      assert.equal(url.origin,'https://relay1.us-east.bsky.network');
      assert.equal(url.searchParams.get('collection'),collection);
      const n = cursor === null ? 0 : Number(cursor);
      const repos = repoPages[n].map(did => ({did}));
      return ok({repos, ...(repoPages[n+1] && {cursor:String(n+1)})});
    }
    if (url.pathname.endsWith('.listRecords')) {
      const did = url.searchParams.get('repo');
      assert.equal(url.origin,did === a ? 'https://pds-one.example' : 'https://pds-two.example');
      const target = url.searchParams.get('collection');
      assert.ok([collection, detailsCollection].includes(target));
      const value = (target === collection ? records[did] : detailsByDid[did]) ?? [[]];
      if (!Array.isArray(value)) return value;
      const n = cursor === null ? 0 : Number(cursor);
      return ok({records:value[n], ...(value[n+1] && {cursor:String(n+1)})});
    }
    if (url.pathname.endsWith('.getProfiles')) {
      assert.equal(url.origin,'https://public.api.bsky.app');
      return ok({profiles:[{did:a,handle:'renner.bsky.social',displayName:'Hidden in index'},
        {did:'did:plc:other',handle:'unrelated.example'}]});
    }
    const did = url.hostname === 'plc.directory' ? a : b;
    return ok(documents[did] ?? {
      id:did, service:[{id:did + '#atproto_pds',type:'AtprotoPersonalDataServer',
        serviceEndpoint:did === a ? 'https://pds-one.example' : 'https://pds-two.example'}],
    });
  };
  return {calls,get};
}

test('reconciles all pages across users and exports only the allowed summary', async () => {
  const shared = row(a, 0, {
    description:'not in the index', sources:[{file:'not in the index'}],
    metrics:{avgPower:231,avgHeartRate:205}, omniumId:'not in the index',
  });
  const aLater = row(a, 1, {startedAt:'2026-12-15T12:00:00.000Z'});
  const bLatest = row(b, 2, {startedAt:'2026-12-15T12:00:00Z'});
  const fake = sources({records:{
    [a]:[[shared, row(a,3,{createdWith:{clientId:'https://elsewhere.example/oauth.json'}}), row(b,4)],
      [aLater, aLater, row(a,5,{startedAt:'2026-12-15T09:00:00Z'})]],
    [b]:[[bLatest, row(b,6,{startedAt:'2026-11-31T12:00:00.000Z'})]],
  }});
  const index = await buildPublicRideIndex({get:fake.get, now});
  assert.equal(index.status,'complete');
  assert.equal(index.indexedAt,now.toISOString());
  assert.deepEqual(index.rides.map(ride => ride.uri), [bLatest.uri,aLater.uri,shared.uri]);
  assert.deepEqual(JSON.parse(JSON.stringify(index.rides[2])), {
    uri:shared.uri,did:a,date:'2026-12-14',kind:'race',venue:'gent',distanceMm:6543210,
    durationSeconds:513,finishMs:510256,averageWatts:231,handle:'renner.bsky.social',
  });
  assert.equal(index.rides[0].handle,undefined);
  assert.ok(fake.calls.includes('https://track.example/members/renner/did.json'));
});

test('removes withdrawn or unavailable rides without repeating the old snapshot', async () => {
  const dids = [[a,b]];
  const first = sources({repoPages:dids, records:{[a]:[[row(a,1)]],[b]:[[row(b,2)]]}});
  assert.equal((await buildPublicRideIndex({get:first.get, now})).rides.length,2);
  const revoked = sources({repoPages:dids, records:{[a]:failure(400,'RepoNotFound'),[b]:[[row(b,2)]]}});
  const confirmed = await buildPublicRideIndex({get:revoked.get, now});
  assert.equal(confirmed.status,'complete');
  assert.deepEqual(confirmed.rides.map(ride => ride.did),[b]);
  const offline = sources({repoPages:dids, records:{[a]:failure(503,'Offline'),[b]:[[row(b,2)]]}});
  const partial = await buildPublicRideIndex({get:offline.get, now});
  assert.equal(partial.status,'partial');
  assert.deepEqual(partial.rides.map(ride => ride.did),[b]);
  const outage = await buildPublicRideIndex({get:async () => failure(503,'Offline'), now});
  assert.equal(outage.status,'unavailable');
  assert.deepEqual(outage.rides,[]);
});

test('handles repeated relay cursors and keeps older rides in the index', async () => {
  const rows = Array.from({length:110}, (_, i) => row(a,i));
  const healthy = sources({repoPages:[[a]], records:{[a]:[rows.slice(0,40),rows.slice(40,80),rows.slice(80)]}});
  const get = (url, signal) => url.pathname.endsWith('.listReposByCollection')
    ? ok({repos:[{did:a}], cursor:'duplicate'}) : healthy.get(url, signal);
  const index = await buildPublicRideIndex({get,now});
  assert.equal(index.status,'partial');
  assert.equal(index.rides.length,110);
  assert.equal(index.rides[0].uri,rows.at(-1).uri);
  assert.equal(index.rides.at(-1).uri,rows[0].uri);
});

test('refuses private destinations and unexpected PDS identity', async () => {
  for (const address of ['127.1.1.1','10.2.3.4','192.168.10.1','169.254.169.254',
    '100.64.10.10','192.0.2.5','198.18.0.1','240.0.0.1','::1','::ffff:8.8.8.8','fc01::a','fe80::a','2002::a']) {
    assert.equal(publicAddress(address),false,address);
  }
  assert.equal(publicAddress('8.8.8.8'),true);
  assert.equal(publicAddress('2606:4700:4700::1111'),true);
  for (const did of ['did:web:127.0.0.1','did:web:track.example%3A443','did:web:track.example:..',
    'did:web:track.example:in?valid','did:web:user@track.example','did:unknown:track.example']) {
    assert.equal(didDocumentUrl(did),null);
  }
  const sourcesWithBadIdentity = sources({repoPages:[[a,b]], documents:{
    [a]:{id:b,service:[]},
    [b]:{id:b,service:[{id:'#atproto_pds',type:'AtprotoPersonalDataServer',serviceEndpoint:'https://user@pds-two.example'}]},
  }});
  const index = await buildPublicRideIndex({get:sourcesWithBadIdentity.get,now});
  assert.equal(index.status,'unavailable');
  assert.ok(!sourcesWithBadIdentity.calls.some(url => url.includes('.listRecords')));
});

test('the signed-out timeline shows rides, refreshes withdrawals and rejects stale indexes', async () => {
  const html = await readFile(new URL('../../website/nl/peloton/index.html',import.meta.url), 'utf8');
  const dom = new JSDOM(html);
  const document = dom.window.document;
  const root = document.querySelector('[data-community]');
  assert.equal(document.querySelector('[data-account]'),null);
  const rows = Array.from({length:25}, (_, i) => row(a,i));
  const fixture = sources({repoPages:[[a]],records:{[a]:[rows]}});
  let index = await buildPublicRideIndex({get:fixture.get,now});
  const clock = () => now.getTime() + 1000;
  await mountCommunityTimeline(root, {now:clock, fetchIndex:async (url, options) => {
    assert.equal(url,'/assets/community-rides.json');
    assert.equal(options.credentials,'omit');
    return Response.json(index);
  }});
  assert.match(root.querySelector('.ride-card').textContent,/14 december 2026/);
  assert.match(root.querySelector('.ride-card').textContent,/231 W/);
  assert.equal(root.querySelector('.community-rider a').textContent,'@renner.bsky.social');
  assert.equal(root.querySelectorAll('.ride-card').length,24);
  const more = root.querySelector('[data-community-more]');
  more.click();
  assert.equal(root.querySelectorAll('.ride-card').length,25);
  assert.equal(more.hidden,true);
  const refresh = root.querySelector('[data-community-refresh]');
  index = {...index, rides:[]};
  refresh.click();
  await new Promise(resolve => setImmediate(resolve));
  assert.equal(root.querySelector('.ride-card'),null);
  assert.match(root.querySelector('[data-community-status]').textContent,/nog geen openbare ritten/);
  index.indexedAt = '2026-12-15T14:00:00Z';
  refresh.click();
  await new Promise(resolve => setImmediate(resolve));
  assert.match(root.querySelector('[data-community-status]').textContent,/tijdelijk niet beschikbaar/);
});

test('indexes optional track and race data only for its current public ride', async () => {
  const shared = row(a, 0);
  const key = shared.uri.split('/').at(-1);
  const extra = {uri:`at://${a}/${detailsCollection}/${key}`, cid:'extra',
    value:{$type:detailsCollection,subject:{uri:shared.uri,cid:shared.cid},
      track:{venueId:'gent',lapLengthMm:166667},race:{discipline:'points',rank:2,participants:16,points:21,
        omnium:{rank:3,participants:16,points:76,completedEvents:4,private:'rider details'},
        privateId:'private race id'}}};
  const getIndex = (detail, core = shared) => {
    const sourcesWithDetails = sources({repoPages:[[a]],records:{[a]:[[core]]},detailsByDid:{[a]:[[detail]]}});
    return buildPublicRideIndex({get:sourcesWithDetails.get, now});
  };
  const visible = await getIndex(extra);
  assert.deepEqual(visible.rides[0].details,{track:{venueId:'gent',lapLengthMm:166667},
    race:{discipline:'points',rank:2,participants:16,points:21,
      omnium:{rank:3,participants:16,points:76,completedEvents:4}}});
  const changed = await getIndex(extra,{...shared,cid:'replaced'});
  assert.equal(changed.rides[0].details,undefined);
  const removed = await getIndex(extra,null);
  assert.deepEqual(removed.rides,[]);
  const html = await readFile(new URL('../../website/nl/peloton/index.html',import.meta.url), 'utf8');
  const document = new JSDOM(html).window.document;
  const root = document.querySelector('[data-community]');
  await mountCommunityTimeline(root,{now:() => now.getTime(),fetchIndex:async () => Response.json(visible)});
  assert.match(root.querySelector('.ride-card').textContent,/166,667 m/);
  assert.match(root.querySelector('.ride-card').textContent,/3\/16 · 76 punten · 4\/4 onderdelen/);
});
