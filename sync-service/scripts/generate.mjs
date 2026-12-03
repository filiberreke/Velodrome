import { execFileSync } from 'node:child_process'
import { mkdir, readFile, readdir, writeFile, copyFile } from 'node:fs/promises'
import path from 'node:path'
import { temporary } from './temporary.mjs'

const root = path.resolve(import.meta.dirname, '..')
const lexicons = path.resolve(root, '../lexicons')
const input = path.join(root, 'build/lexicons')
for (const file of await readdir(lexicons, { recursive: true })) {
  if (!file.endsWith('.json')) continue
  const doc = temporary(JSON.parse(await readFile(path.join(lexicons, file), 'utf8')))
  const target = path.join(input, doc.id.replaceAll('.', '/') + '.json')
  await mkdir(path.dirname(target), { recursive: true })
  await writeFile(target, JSON.stringify(doc))
}
const cli = path.join(root, 'node_modules/@atproto/lex/bin/lex')
execFileSync(process.execPath, [cli, 'build', '--override', '--lexicons', input, '--out',
  path.join(root, 'src/generated'), '--import-ext', '.js'], { stdio: 'inherit' })

const examples = path.resolve(root, '../docs/atproto/examples')
const fixtures = temporary(JSON.parse(await readFile(path.join(examples, 'valid.json'), 'utf8')))
const ride = fixtures.records.find(({ record }) => record.$type.endsWith('.activity.ride'))
const files = fixtures.records.filter(({ record }) => record.rideId === ride.rkey &&
  ['#fit', '#samples'].some(suffix => record.file?.$type.endsWith(suffix)))
if (files.length !== 2) throw new Error('Missing synthetic activity fixtures')
const output = path.join(root, 'dist/fixture')
await mkdir(output, { recursive: true })
await writeFile(path.join(output, 'activity.json'), JSON.stringify({ ride, files }))
for (const ext of ['fit', 'samples']) {
  await copyFile(path.join(examples, 'blobs', 'track.' + ext), path.join(output, 'track.' + ext))
}
