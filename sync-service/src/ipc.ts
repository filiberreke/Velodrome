import { timingSafeEqual } from 'node:crypto'
import { createServer, type IncomingMessage, type ServerResponse } from 'node:http'
import type { AddressInfo } from 'node:net'

export class RequestError extends Error {
  constructor(readonly status: number, message: string, readonly diagnostic?: {phase: string, reason: string, httpStatus?: number}) { super(message) }
}
export async function body(request: IncomingMessage): Promise<string> {
  const buffers: Buffer[] = []
  let length = 0
  for await (const chunk of request) {
    length += chunk.length
    if (length > 8192) throw new RequestError(413, 'InvalidRequest')
    buffers.push(chunk)
  }
  return Buffer.concat(buffers).toString('utf8')
}
export function localServer(token: string,
  dispatch: (request: IncomingMessage, response: ServerResponse) => Promise<unknown>,
  callback: (raw: string) => Promise<boolean>) {
  const expected = Buffer.from('Bearer ' + token)
  const server = createServer({ requestTimeout: 10_000, headersTimeout: 5000 }, async (request, response) => {
    response.setHeader('Cache-Control', 'no-store')
    response.setHeader('Content-Type', 'application/json; charset=utf-8')
    try {
      if (request.headers.host !== '127.0.0.1:' + (server.address() as AddressInfo).port ||
          request.headers.origin || request.headers['sec-fetch-site']) throw new RequestError(403, 'Forbidden')
      if (request.method === 'POST' && request.url === '/oauth/callback' &&
          request.headers['content-type'] === 'text/plain') {
        if (!await callback(await body(request))) throw new RequestError(403, 'Forbidden')
        response.end('{}')
        return
      }
      const provided = Buffer.from(request.headers.authorization ?? '')
      if (provided.length !== expected.length || !timingSafeEqual(provided, expected)) {
        throw new RequestError(401, 'Unauthorized')
      }
      response.end(JSON.stringify(await dispatch(request, response) ?? {}))
    } catch (error) {
      response.statusCode = error instanceof RequestError ? error.status : 500
      response.end(JSON.stringify({ error: error instanceof RequestError ? error.message : 'ServiceError',
        ...(error instanceof RequestError && error.diagnostic ? {diagnostic:error.diagnostic}: {}) }))
    }
  })
  return server
}
