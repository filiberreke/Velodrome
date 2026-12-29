import { cp, mkdir } from 'node:fs/promises'
import path from 'node:path'
import { execFileSync } from 'node:child_process'
import { fileURLToPath } from 'node:url'

const root = path.resolve(import.meta.dirname, '..')
const target = process.argv[2] && path.resolve(process.argv[2])
if (Number(process.versions.node.split('.')[0]) < 24) throw new Error('Node.js 24+ is required for the bundled runtime')
if (!target || path.basename(target) !== 'sync-service' || target === root)
  throw new Error('Provide a separate destination named sync-service')
if (!['win32', 'darwin'].includes(process.platform))
  throw new Error('Build the bundle on its target desktop OS')
const npm = process.env.npm_execpath
if (!npm) throw new Error('Run using npm run bundle -- DESTINATION')
const nodeName = process.platform === 'win32' ? 'node.exe' : 'node'
await mkdir(path.join(target, 'native'), { recursive: true })
for (const name of ['dist', 'oauth-client-metadata.json', 'package.json', 'package-lock.json']) {
  await cp(path.join(root, name), path.join(target, name), { recursive: true })
}
await cp(process.execPath, path.join(target, nodeName))
execFileSync(process.execPath, [npm, 'ci', '--omit=dev', '--ignore-scripts', '--no-audit', '--no-fund'],
  { cwd: target, stdio: 'inherit' })
if (process.platform === 'win32') {
  await cp(path.join(root, 'native/dpapi.ps1'), path.join(target, 'native/dpapi.ps1'))
} else {
  const app = path.join(target, 'native/Velodrome OAuth.app')
  const bundle = path.join(app, 'Contents')
  const executable = path.join(bundle, 'MacOS/VelodromeOAuth')
  await mkdir(path.dirname(executable), { recursive: true })
  await cp(path.join(root, 'native/Info.plist'), path.join(bundle, 'Info.plist'))
  // Without -target swiftc requires the build machine's macOS version.
  const arch = process.arch === 'arm64' ? 'arm64' : 'x86_64'
  execFileSync('swiftc', ['-target', `${arch}-apple-macos13.5`, path.join(root, 'native/OAuth.swift'), '-o', executable],
    { stdio: 'inherit' })
  execFileSync('codesign', ['--force', '--sign', '-', app], { stdio: 'inherit' })
}
console.log('Bundle ready at ' + target)
