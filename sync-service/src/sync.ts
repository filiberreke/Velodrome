import { completedRide, fileKinds, group, op } from './model.js'
import type { Store } from './store.js'

export interface SyncSpace {
  readonly did: string
  ensure(signal: AbortSignal): Promise<void>
  pull(store: Store, signal: AbortSignal): Promise<void>
  push(operation: ReturnType<Store['pending']>[number], deleted: boolean, signal: AbortSignal, store?: Store): Promise<void>
  receive?(store: Store, root: string, signal: AbortSignal): Promise<void>
  download(store: Store, signal: AbortSignal): Promise<void>
}

export async function sync(store: Store, space: SyncSpace, signal: AbortSignal,
  onReady: () => void = () => {}, root?: string): Promise<void> {
  const { did } = space
  await space.ensure(signal)
  onReady()
  await space.pull(store, signal)
  for (const operation of store.pending(did)) {
    signal.throwIfAborted()
    if (operation.change.$type === op.language.$type && store.language(did).conflict) continue
    if (operation.change.$type === op.configuration.$type && store.configuration(did, group(operation.change)).conflict) continue
    await space.push(operation, store.projection(did).deleted, signal, store)
    signal.throwIfAborted()
    store.acknowledge(did, operation.id)
  }
  await space.pull(store, signal)
  const state = store.projection(did)
  if (state.deleted) store.clearTransfers(did)
  else if (state.ride.some(row => row.change.$type === completedRide.$type) &&
      !fileKinds.every(kind => store.transfer(did, kind))) {
    await space.download(store, signal)
  }
  if (root) await space.receive?.(store, root, signal)
  signal.throwIfAborted()
  store.synced(did)
}
