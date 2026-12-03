import { execFileSync } from 'node:child_process'
import path from 'node:path'

const root = path.resolve(import.meta.dirname, '..')
const executable = process.env.npm_node_execpath || process.execPath
const action = process.argv[2]
const run = args => execFileSync(executable, args, { cwd: root, stdio: 'inherit' })
const major = Number(execFileSync(executable, ['-p', 'process.versions.node.split(".")[0]'], { encoding: 'utf8' }))
if (major < 24) throw new Error('Node.js 24+ is required to build and test Velodrome sync')

run(['scripts/generate.mjs'])
run(['node_modules/typescript/bin/tsc'])
if (action === 'test') run(['--test', '--test-timeout=20000', 'test/*.test.mjs'])
if (action === 'bundle') run(['scripts/bundle.mjs', ...process.argv.slice(3)])
