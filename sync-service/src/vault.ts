import { readFileSync } from 'node:fs'
import { execFile } from 'node:child_process'
import { rename, readFile, writeFile, rm } from 'node:fs/promises'
import path from 'node:path'
import { hash } from './model.js'
import type { NodeSavedSession, NodeSavedSessionStore } from '@atproto/oauth-client-node'

function helper(executable: string, args: string[], input?: string): Promise<string> {
  return new Promise((resolve, reject) => {
    const child = execFile(executable, args, { windowsHide: true, timeout: 15_000 }, (error, stdout) => {
      if (error) reject(new Error('CredentialStoreUnavailable'))
      else resolve(stdout.trim())
    })
    child.stdin!.on('error', () => {})
    child.stdin!.end(input)
  })
}

export function desktopVault(root: string, assets: string): NodeSavedSessionStore {
  const name = (did: string) => hash(did)
  const filename = (did: string) => path.join(root, name(did) + '.dpapi')
  const call = (operation: string, did: string, input?: string) => {
    if (process.platform === 'win32') {
      const source = "$Operation = '" + operation + "'; " + readFileSync(path.join(assets, 'dpapi.ps1'), 'utf8')
      return helper(path.join(process.env.SystemRoot ?? 'C:/Windows', 'System32/WindowsPowerShell/v1.0/powershell.exe'),
        ['-NoProfile', '-NonInteractive', '-Command', source], input)
    }
    if (process.platform === 'darwin') {
      return helper(path.join(assets, 'Velodrome OAuth.app/Contents/MacOS/VelodromeOAuth'),
        ['--vault', operation, name(did)], input)
    }
    throw new Error('CredentialStoreUnavailable')
  }
  return {
    async get(did) {
      let input: string | undefined
      if (process.platform === 'win32') {
        try { input = await readFile(filename(did), 'utf8') }
        catch (error) {
          if ((error as NodeJS.ErrnoException).code === 'ENOENT') return undefined
          throw error
        }
      }
      const payload = await call('get', did, input)
      return payload ? JSON.parse(Buffer.from(payload, 'base64').toString('utf8')) as NodeSavedSession : undefined
    },
    async set(did, session) {
      const payload = Buffer.from(JSON.stringify(session)).toString('base64')
      const result = await call('set', did, payload)
      if (process.platform === 'win32') {
        await writeFile(filename(did) + '.tmp', result, { mode: 0o600 })
        await rename(filename(did) + '.tmp', filename(did))
      }
    },
    async del(did) {
      if (process.platform === 'win32') await rm(filename(did), { force: true })
      else await call('del', did)
    },
  }
}
