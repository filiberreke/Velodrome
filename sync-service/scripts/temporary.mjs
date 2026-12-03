const namespace = 'be.wielerpraat.velodrome.'
const nsidFields = new Set(['id', 'ref', 'refs', 'collections', 'enum', '$type', 'collection', 'spaceType'])

export function temporary(value, field) {
  if (typeof value === 'string' && nsidFields.has(field) && value.startsWith(namespace)) {
    return namespace + 'temp.' + value.slice(namespace.length)
  }
  if (Array.isArray(value)) return value.map((child) => temporary(child, field))
  if (value && typeof value === 'object') {
    return Object.fromEntries(Object.entries(value).map(([key, child]) => [key, temporary(child, key)]))
  }
  return value
}
