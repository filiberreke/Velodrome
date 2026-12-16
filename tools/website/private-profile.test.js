import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { JSDOM } from 'jsdom';
import { fetchPrivateSettings } from './private-profile-data.js';
import { mountPrivateProfile } from './private-profile.js';

const ns = 'be.wielerpraat.velodrome.temp';
const did = 'did:plc:aaaaaaaaaaaaaaaaaaaaaaaa';
const op = ns + '.sync.operation';
const ownerSpace = `at:space/${did}/${ns}.space.personal/self`;
const scopes = ['activity.ride','sync.tombstone','sync.operation'];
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
const power = settings(4, 'riderPowerRecords', {resetAtMs:0, efforts:[
  {durationSeconds:5, averagePowerMilliwatts:300250, recordedAtMs:1797328800000, rideId:'v-' + '1'.repeat(64)},
]});
function session({scope = grant(scopes), space = ownerSpace, edits = [appearance, updated, original, power]} = {}) {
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
        assert.equal(collection, op);
        return Response.json({records: edits.map(value => ({collection, rkey:value.id, value}))});
      }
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

test('profile renders synced values and clears them on sign-out without reading rides', async () => {
  const html = readFileSync(new URL('../../website/en/profile/index.html', import.meta.url), 'utf8');
  const { window } = new JSDOM(html);
  const root = window.document.querySelector('[data-private-profile]');
  const remote = session();
  const ui = mountPrivateProfile(root, 'en', () => {});
  await ui.load(remote);
  assert.match(root.textContent, /72.5 kg/);
  assert.match(root.textContent, /240 W/);
  assert.ok(root.querySelector('[data-outfit=belgium]'));
  assert.match(root.querySelector('table').textContent, /300.25 W/);
  assert.deepEqual(remote.calls, ['getSpace', 'listRecords']);
  assert.ok(!root.querySelector('[data-power-refresh]'));
  ui.clear();
  assert.ok(root.hidden);
  assert.ok(!root.querySelector('table'));
  assert.doesNotMatch(root.textContent, /72.5 kg/);
});
