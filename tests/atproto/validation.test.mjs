import assert from 'node:assert/strict'
import { createHash } from 'node:crypto'
import { mkdir, mkdtemp, readFile, readdir, rm, writeFile } from 'node:fs/promises'
import path from 'node:path'
import { test } from 'node:test'
import { pathToFileURL } from 'node:url'
import { jsonToLex } from '@atproto/lex'
import { temporary } from '../../sync-service/scripts/temporary.mjs'
import { build as buildLexicons } from '@atproto/lex-builder'

const namespace = 'be.wielerpraat.velodrome.'
const lexicons = path.resolve(import.meta.dirname, '../../lexicons')
const examples = path.resolve(import.meta.dirname, '../../docs/atproto/examples')
const idPattern = /^v-[0-9a-f]{64}$/
const hash = (bytes) => createHash('sha256').update(bytes).digest()
const derive = (kind, ...parts) =>
  'v-' + hash(JSON.stringify(['velodrome:v1', kind, ...parts])).toString('hex')
const readJson = async (file) => JSON.parse(await readFile(file, 'utf8'))
const nsidPath = (id, extension) => path.join(...id.split('.')) + extension
const stageOrder = ['scratch', 'tempo', 'elimination', 'points']
const categoryFields = [
  'discipline', 'powerSource', 'omniumStage', 'venueId', 'geometryVersion', 'eventDistanceMm',
  'difficultyPermille', 'format', 'participants', 'teamSize', 'startType', 'leadout',
  'opponentKind', 'resistanceMode',
]

async function build(t, useTemporaryNamespace) {
  const working = await mkdtemp(path.join(import.meta.dirname, '.codegen-'))
  t.after(() => rm(working, { recursive: true, force: true }))
  const source = useTemporaryNamespace ? path.join(working, 'lexicons') : lexicons
  const generated = path.join(working, 'generated')
  const files = (await readdir(lexicons, { recursive: true })).filter((file) => file.endsWith('.json'))
  const definitions = new Map()
  for (const file of files) {
    const original = await readJson(path.join(lexicons, file))
    // Stage every dependency, including standard ATProto and radio Lexicons.
    assert.equal(file, nsidPath(original.id, '.json'))
    const doc = useTemporaryNamespace ? temporary(original) : original
    assert.ok(!definitions.has(doc.id), doc.id)
    if (original.id.startsWith(namespace)) definitions.set(doc.id, doc.defs)
    if (useTemporaryNamespace) {
      const target = path.join(source, nsidPath(doc.id, '.json'))
      await mkdir(path.dirname(target), { recursive: true })
      await writeFile(target, JSON.stringify(doc))
    }
  }

  await buildLexicons({
    lexicons: source,
    out: generated,
    importExt: '.ts',
    // Use ESM file URLs so generated imports also resolve with Windows paths.
    moduleSpecifier: (id) => pathToFileURL(path.join(generated, nsidPath(id, '.defs.ts'))).href,
  })
  const schemas = new Map()
  for (const id of definitions.keys()) {
    const { main } = await import(pathToFileURL(path.join(generated, nsidPath(id, '.ts'))))
    schemas.set(id, main)
  }
  return { schemas, definitions }
}

// Lexicon objects allow extension fields. The Velodrome outbound encoder uses
// the declared shape as an allowlist, including fields inside typed unions.
function assertOutboundFields(definitions, type, value, def) {
  const [id, label = 'main'] = type.split('#')
  const shape = def ?? definitions.get(id)[label]
  switch (shape.type) {
    case 'record':
      assertOutboundFields(definitions, type, value, shape.record)
      break
    case 'object':
      for (const [field, child] of Object.entries(value)) {
        if (field === '$type') continue
        assert.ok(Object.hasOwn(shape.properties, field), 'undeclared field: ' + field)
        assertOutboundFields(definitions, type, child, shape.properties[field])
      }
      break
    case 'ref':
      assertOutboundFields(definitions, shape.ref.startsWith('#') ? id + shape.ref : shape.ref, value)
      break
    case 'union':
      assertOutboundFields(definitions, value.$type, value)
      break
    case 'array':
      for (const item of value) assertOutboundFields(definitions, type, item, shape.items)
      break
    case 'string':
      if (shape.minLength === 66 && shape.maxLength === 66) assert.match(value, idPattern)
      if (shape.description?.startsWith('Resolved sRGB')) assert.match(value, /^#(?:[\da-fA-F]{6}|[\da-fA-F]{8})$/)
      break
  }
}

function assertContract(row, definitions, prefix) {
  const { rkey, record: value } = row
  const suffix = value.$type.slice(prefix.length)
  assertOutboundFields(definitions, value.$type, value)
  if (value.id !== undefined) assert.equal(rkey, value.id, 'record key must match id')
  switch (suffix) {
    case 'activity.ride': {
      const expected = value.powerSource === 'mixed' ? 'mixed'
        : value.powerSource === 'manual' || value.demo || value.trainerVirtual ? 'simulated'
          : value.powerSource === 'physical' ? 'measured' : 'unknown'
      assert.equal(value.powerProvenance, expected)
      break
    }
    case 'activity.file': {
      const format = value.file.$type.split('#')[1]
      assert.equal(rkey, derive('file', value.rideId, format, value.file.blob.ref.$link))
      break
    }
    case 'asset.image':
      assert.equal(rkey, derive('image', value.kind, value.image.ref.$link))
      break
    case 'activity.exportStatus':
      for (const key of ['athleteId', 'uploadId', 'externalActivityId']) {
        if (key in value) assert.match(value[key], /^[1-9][0-9]*$/)
      }
      assert.equal(rkey, derive('export', value.rideId, value.provider, value.athleteId))
      if (value.status === 'uploaded') assert.ok(value.externalActivityId, 'missing Strava receipt')
      if (value.status === 'processing') assert.ok(value.uploadId, 'missing Strava upload ID')
      break
    case 'race.result':
      if (value.rideId) assert.equal(value.id, value.rideId)
      assert.notEqual(value.category.discipline, 'omnium')
      if (value.category.omniumStage) assert.ok(value.omniumId)
      break
    case 'race.omnium': {
      const ids = value.riders.map((rider) => rider.id)
      assert.equal(new Set(ids).size, ids.length)
      assert.equal(new Set(value.riders.map((rider) => rider.country)).size, ids.length)
      assert.equal(value.riders.filter((rider) => rider.isPlayer).length, 1)
      if (value.status === 'completed') assert.equal(value.stages.length, 4)
      if (value.status !== 'active') {
        assert.ok(value.endedAt)
        assert.equal(value.attempt, undefined)
      }
      assert.deepEqual(value.stages.map((stage) => stage.discipline), stageOrder.slice(0, value.stages.length))
      if (value.attempt) assert.equal(value.attempt.discipline, stageOrder[value.stages.length])
      for (const stage of value.stages) {
        assert.deepEqual(new Set(stage.standings.map((standing) => standing.riderId)), new Set(ids))
        assert.equal(stage.standings.length, ids.length)
        for (const list of [
          stage.eliminationOrder ?? [],
          (stage.finalSprint ?? []).map((rider) => rider.riderId),
          ...(stage.sprints ?? []).map((sprint) => sprint.crossings.map((rider) => rider.riderId)),
        ]) {
          assert.equal(new Set(list).size, list.length)
          assert.ok(list.every((id) => ids.includes(id)))
        }
      }
      const aiIds = new Set(value.riders.filter((rider) => !rider.isPlayer).map((rider) => rider.id))
      assert.ok(value.energy.every((item) => aiIds.delete(item.riderId)), 'unknown, human or duplicate energy ID')
      break
    }
    case 'training.workout': {
      let total = 0
      for (const block of value.blocks) {
        const duration = block.durationMs ?? block.repeat * (block.onDurationMs + block.offDurationMs)
        assert.ok((block.events ?? []).every((event) => event.offsetMs <= duration), 'message beyond block')
        total += duration
      }
      assert.ok(total <= 86_400_000, 'workout exceeds 24 hours')
      break
    }
    case 'game.settings':
      if (value.madisonProgress) {
        assert.ok(value.madisonProgress.lastSuccesses <= value.madisonProgress.lastAttempts)
      }
      break
    case 'game.recordReset': {
      const scope = value.scope
      const kind = scope.$type.split('#')[1]
      const keys = {
        powerCutoff: () => derive('resetPowerCutoff', scope.cutoffAt),
        powerExclusion: () => derive('resetPower', scope.rideId),
        raceExclusion: () => derive('resetRace', categoryFields.map((key) => scope.category[key] ?? null),
          scope.candidateKind, scope.candidateId),
      }
      assert.equal(rkey, keys[kind]())
      break
    }
    case 'sync.tombstone':
      assert.match(value.recordKey, idPattern)
      assert.equal(rkey, derive('delete', value.collection.slice(prefix.length), value.recordKey))
      break
  }
}

const valid = await readJson(path.join(examples, 'valid.json'))
const invalid = await readJson(path.join(examples, 'invalid.json'))

for (const useTemporaryNamespace of [false, true]) {
  const prefix = useTemporaryNamespace ? namespace + 'temp.' : namespace
  test(prefix + 'official code generation and fixture validation', async (t) => {
    const { schemas, definitions } = await build(t, useTemporaryNamespace)
    assert.equal(schemas.size, 19)
    const fixtures = useTemporaryNamespace ? temporary(valid) : valid
    await t.test('public ride details resolve the standard strongRef dependency', () => {
      const schema = schemas.get(prefix + 'public.rideDetails')
      const cid = fixtures.records.find(row => row.record.$type.endsWith('.activity.file')).record.file.blob.ref.$link
      const record = {$type: prefix + 'public.rideDetails', subject: {
        uri: 'at://did:plc:aaaaaaaaaaaaaaaaaaaaaaaa/space.for-my.activity/3mfixture', cid,
      }}
      schema.validate(jsonToLex(record))
      assert.throws(() => schema.validate(jsonToLex({...record, subject: {uri: record.subject.uri}})))
      assert.throws(() => schema.validate(jsonToLex({...record, subject: {cid}})))
    })
    await t.test('sprint results and public details have a distinct discipline', () => {
      for (const suffix of ['race.result', 'game.personalRecord']) {
        const sample = fixtures.records.find(row => row.record.$type === prefix + suffix)
        const record = structuredClone(sample.record)
        record.category.discipline = 'h2hSprint'
        record.category.participants = 2
        schemas.get(prefix + suffix).validate(jsonToLex(record))
      }
      const schema = schemas.get(prefix + 'public.rideDetails')
      const cid = fixtures.records.find(row => row.record.$type.endsWith('.activity.file')).record.file.blob.ref.$link
      schema.validate(jsonToLex({$type:prefix+'public.rideDetails',subject:{
        uri:'at://did:plc:aaaaaaaaaaaaaaaaaaaaaaaa/space.for-my.activity/3mfixture',cid,
      },race:{discipline:'h2hSprint',rank:1,participants:2}}))
    })
    const space = schemas.get(fixtures.space.spaceType)
    assert.equal(space.type, 'space')
    space.keySchema.validate(fixtures.space.skey)
    assert.throws(() => space.keySchema.validate('private'))
    assert.equal(fixtures.space.policy.$type, 'com.atproto.personalspace.policy')
    assert.deepEqual(space.collections.map((schema) => schema.$type).sort(),
      [...new Set(fixtures.records.map((row) => row.record.$type))].sort())
    assert.equal(space.collections.length, 17)

    await t.test('catalogue overrides use the existing private operation collection', () => {
      const sample = fixtures.records.find(row => row.record.$type === prefix + 'sync.operation')
      const schema = schemas.get(prefix + 'sync.operation')
      for (const [kind, values] of [
        ['standard', [{key:'name',text:'Renamed rider'}]],
        ['standard', []],
        ['deleted', []],
        ['custom', [{key:'name',text:'Custom rider'}, {key:'country',text:'belgium'}, {key:'profile',text:'tt'}]],
      ]) {
        const row = structuredClone(sample)
        row.record.change = {$type:prefix+'sync.operation#configuration',value:{
          $type:prefix+'sync.operation#catalogRiderDelta',riderId:'ai_fixture',kind,values,cleared:[]}}
        schema.validate(jsonToLex(row.record))
        assertOutboundFields(definitions,row.record.$type,row.record)
        const invalid = structuredClone(row.record)
        invalid.change.value.values = [{key:'portrait_path',text:'/private/local/file'}]
        assert.throws(() => schema.validate(jsonToLex(invalid)))
      }
    })

    for (const row of fixtures.records) {
      await t.test(row.record.$type + '/' + row.rkey, () => {
        const schema = schemas.get(row.record.$type)
        schema.keySchema.validate(row.rkey)
        schema.validate(jsonToLex(row.record))
        assertContract(row, definitions, prefix)
      })
    }
    const negative = useTemporaryNamespace ? temporary(invalid) : invalid
    for (const row of negative) {
      await t.test(row.name, () => {
        const schema = schemas.get(row.record.$type)
        if (row.layer === 'key') {
          schema.validate(jsonToLex(row.record))
          assert.throws(() => schema.keySchema.validate(row.rkey))
        } else if (row.layer === 'lexicon') {
          schema.keySchema.validate(row.rkey)
          assert.throws(() => schema.validate(jsonToLex(row.record)))
        } else {
          schema.keySchema.validate(row.rkey)
          schema.validate(jsonToLex(row.record))
          assert.throws(() => assertContract(row, definitions, prefix))
        }
      })
    }
  })
}

test('blob references match the actual fixture bytes', async () => {
  const manifest = { fit: 'track.fit', gpx: 'track.gpx', samples: 'track.samples' }
  const blobRows = valid.records.filter(({ record }) => record.image || record.file)
  assert.equal(blobRows.length, 4)
  for (const { record } of blobRows) {
    const filename = record.image ? 'suit.png' : manifest[record.file.$type.split('#')[1]]
    const bytes = await readFile(path.join(examples, 'blobs', filename))
    const descriptor = jsonToLex(record.image ?? record.file.blob)
    assert.equal(descriptor.size, bytes.length)
    // CIDv1 metadata: raw codec (0x55), SHA-256 (0x12) and a 32-byte digest.
    assert.deepEqual(Buffer.from(descriptor.ref.bytes), Buffer.concat([Buffer.from([1, 0x55, 0x12, 32]), hash(bytes)]))
  }
})

test('child and sample identities are stable and isolated by role and account', () => {
  const ride = derive('legacy', 'activity.ride', 'test-ride')
  assert.equal(ride, valid.records.find(({ record }) => record.title === 'Track training').rkey)
  assert.notEqual(derive('legacy', 'race.omnium', 'test-ride'), ride)
  assert.notEqual(derive('export', ride, 'strava', '1234'), derive('export', ride, 'strava', '1235'))
  assert.notEqual(derive('file', ride, 'samples', 'same-cid'), derive('file', ride, 'fit', 'same-cid'))
  assert.notEqual(derive('file', ride, 'samples', 'same-cid'), derive('file', ride, 'samples', 'changed-cid'))
})

test('example archive keeps both activity originals and resolves snapshot assets independently', () => {
  const collection = (suffix) => valid.records
    .map(({ record }) => record)
    .filter((record) => record.$type === namespace + suffix)
  const files = collection('activity.file')
  const ride = collection('activity.ride').find((entry) => entry.kind === 'freeRide')
  const variants = files.filter(({ rideId }) => rideId === ride.id).map(({ file }) => file.$type.split('#')[1])
  assert.deepEqual(variants.sort(), ['fit', 'gpx', 'samples'])

  const [omnium] = collection('race.omnium')
  const [result] = collection('race.result')
  assert.equal(omnium.stages[0].rideId, result.rideId)
  assert.equal(omnium.stages[0].attemptId, result.attemptId)
  assert.equal(result.omniumId, omnium.id)
  assert.ok(collection('activity.ride').some((entry) => entry.id === result.rideId))

  const [asset] = collection('asset.image')
  const [ai] = collection('catalog.rider')
  assert.equal(omnium.riders[0].appearance.skinsuit.assetId, asset.id)
  assert.equal(omnium.riders[1].catalogRiderId, ai.id)
  assert.notEqual(omnium.riders[1].displayName, ai.displayName)
})
