import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { JSDOM } from 'jsdom';
import { bestPower, fetchPowerRecords, fetchPrivateSettings } from './private-profile-data.js';
import { mountPrivateProfile } from './private-profile.js';

const ns = 'be.wielerpraat.velodrome.temp';
const did = 'did:plc:aaaaaaaaaaaaaaaaaaaaaaaa';
const op = ns + '.sync.operation';
const activity = ns + '.activity.ride';
const file = ns + '.activity.file';
const id = 'v-' + '1'.repeat(64);
const samplesId = 'v-' + '2'.repeat(64);
const ownerSpace = `at:space/${did}/${ns}.space.personal/self`;
const scopes = ['activity.ride','sync.tombstone','sync.operation','activity.file'];
const grant = (collections) => `atproto space:${ns}.space.personal?authority=self&skey=self&action=read_self` +
  collections.map(name => '&collection=' + ns + '.' + name).join('');
const change = (seq, content, parent) => ({
  id: '00000000-0000-4000-8000-' + String(seq).padStart(12, '0'), $type:op,
  parents: parent ? [parent.id] : [], change:content,
});
const settings = (seq, group, value, parent) => change(seq, {
  $type:op + '#configuration', value: { $type:op + '#' + group, ...value },
}, parent);
const original = settings(1, 'riderPhysiology', {weightGrams:81000});
const updated = settings(2, 'riderPhysiology', {weightGrams:72500, ftpMilliwatts:240000, maxHeartRateBpm:191}, original);
const appearance = settings(3, 'riderAppearance', {outfitId:'belgium', helmetId:'white', visorId:'donker'});
const ride = {$type:activity, id, final:true, kind:'freeRide', controlMode:'trainer',
  powerSource:'manual', trainerVirtual:true, powerProvenance:'simulated', endedAt:new Date().toISOString()};
const finished = change(4, {$type:op + '#completedRide', rideId:id, samplesId});
const bytes = Buffer.from(JSON.stringify(Array.from({length:7}, (_, i) => ({time_s:i, power_w:300}))));
const cid = 'bafkrei' + 'a'.repeat(52);
function session({scope = grant(scopes), space = ownerSpace, edits = [appearance, updated, original, finished]} = {}) {
  const calls = [];
  return {
    sub:did, calls, getTokenInfo:async () => ({scope}),
    async fetchHandler(path, options) {
      options.signal.throwIfAborted();
      const url = new URL(path, 'https://pds.example');
      const method = url.pathname.split('.').at(-1);
      const collection = url.searchParams.get('collection');
      assert.equal(url.searchParams.get('space'), ownerSpace);
      if (method !== 'getSpace') assert.equal(url.searchParams.get('repo'), did);
      assert.equal(options.cache, 'no-store');
      calls.push(method);
      if (method === 'getSpace') return Response.json({space, policy:{$type:'com.atproto.personalspace.policy'}});
      if (method === 'listRecords') {
        const values = collection === op ? edits : collection === activity ? [ride] : [];
        return Response.json({records: values.map(value => ({collection, rkey:value.id, value}))});
      }
      if (method === 'getRecord') return Response.json({value:{$type:file, id:samplesId, rideId:id, file:{
        $type:file + '#samples', formatVersion:1, blob:{$type:'blob', ref:{$link:cid}, size:bytes.length},
      }}});
      if (method === 'getBlob' && url.searchParams.get('cid') === cid) return new Response(bytes);
      throw new Error('unexpected request');
    },
  };
}

test('private settings follow causal heads, require read permission and check the Space', async () => {
  const signal = AbortSignal.timeout(2000);
  const remote = session({edits:[appearance, updated, original, settings(8, 'riderPhysiology', {weightGrams:78000})]});
  const data = await fetchPrivateSettings(remote, signal);
  assert.deepEqual(data.get('riderPhysiology').map(value => value.weightGrams), [72500, 78000]);
  assert.equal(data.get('riderAppearance')[0].outfitId, 'belgium');
  assert.ok(!remote.calls.includes('getBlob'));
  await assert.rejects(fetchPrivateSettings(session({scope:grant(['activity.ride'])}), signal), /ride_permission/);
  await assert.rejects(fetchPrivateSettings(session({space:'at:space/other'}), signal), /unsafe_space/);
});

test('best power uses time-weighted windows and excludes held samples and gaps', () => {
  const trace = [0, 0.5, 1.5, 3, 5, 6, 8, 8.5, 15, 16].map((time, i) => ({
    time_s:time, power_w:i < 6 ? 230 : 900, power_held:i === 6,
  }));
  const best = bestPower(trace);
  assert.equal(best.get(5), 230);
  assert.equal(best.get(1), 900);
  assert.equal(best.has(10), false);
  assert.equal(bestPower([{time_s:0,power_w:80},{time_s:0.5,power_w:400},{time_s:2,power_w:0}]).get(1), 400);
});

test('virtual trainer records come from the original private samples', async () => {
  const remote = session();
  const result = await fetchPowerRecords(remote, AbortSignal.timeout(2000));
  assert.equal(result.unavailable, 0);
  for (const {best} of result.periods) assert.equal(best.get(5).watts, 300);
  assert.equal(remote.calls.filter(method => method === 'getBlob').length, 1);
});

test('profile shows private settings and kit, loads samples on request, clears on sign-out', async () => {
  const html = readFileSync(new URL('../../website/en/profile/index.html', import.meta.url), 'utf8');
  const { window } = new JSDOM(html);
  const root = window.document.querySelector('[data-private-profile]');
  const remote = session();
  const ui = mountPrivateProfile(root, 'en', () => {});
  await ui.load(remote);
  assert.match(root.textContent, /72.5 kg/);
  assert.match(root.textContent, /240 W/);
  assert.ok(root.querySelector('[data-outfit=belgium]'));
  assert.ok(!remote.calls.includes('getBlob'));
  const ready = new Promise((resolve) => {
    const observer = new window.MutationObserver(() => {
      if (root.querySelector('[data-power-content] table')) {observer.disconnect(); resolve();}
    });
    observer.observe(root, {childList:true, subtree:true});
  });
  root.querySelector('[data-power-refresh]').click();
  await Promise.race([ready, new Promise((_, reject) => {
    const timer = setTimeout(() => reject(new Error(root.textContent)), 1500);
    timer.unref();
  })]);
  assert.match(root.querySelector('table').textContent, /300 W/);
  ui.clear();
  assert.ok(root.hidden);
  assert.ok(!root.querySelector('table'));
  assert.doesNotMatch(root.textContent, /72.5 kg/);
});
