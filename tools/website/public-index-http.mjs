import { lookup } from 'node:dns/promises';
import { request } from 'node:https';
import { BlockList, isIP } from 'node:net';

// All connections use their preflight DNS address and the original hostname for TLS.
const denied = new BlockList();
for (const [address, bits] of [
  ['0.0.0.0', 8], ['10.0.0.0', 8], ['100.64.0.0', 10], ['127.0.0.0', 8], ['169.254.0.0', 16],
  ['172.16.0.0', 12], ['192.0.0.0', 24], ['192.0.2.0', 24], ['192.88.99.0', 24], ['192.168.0.0', 16],
  ['198.18.0.0', 15], ['198.51.100.0', 24], ['203.0.113.0', 24], ['224.0.0.0', 3], ['168.63.129.16', 32],
]) denied.addSubnet(address, bits, 'ipv4');
for (const [address, bits] of [['2001::', 23], ['2001:db8::', 32], ['2002::', 16], ['3fff::', 20]]) {
  denied.addSubnet(address, bits, 'ipv6');
}
const globalV6 = new BlockList();
globalV6.addSubnet('2000::', 3, 'ipv6');

export function publicAddress(address) {
  const family = isIP(address);
  if (family === 4) return !denied.check(address, 'ipv4');
  return family === 6 && globalV6.check(address, 'ipv6') && !denied.check(address, 'ipv6');
}

export function publicHostname(hostname) {
  return typeof hostname === 'string' && hostname.length <= 253 && !isIP(hostname) &&
    /^(?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z](?:[a-z0-9-]{0,61}[a-z0-9])$/i.test(hostname);
}

export async function getPublicJson(url, signal) {
  if (url.protocol !== 'https:' || url.username || url.password || url.port || !publicHostname(url.hostname)) {
    throw new Error('Unsupported public HTTPS endpoint');
  }
  const deadline = AbortSignal.any([signal, AbortSignal.timeout(8_000)]);
  const addresses = await lookup(url.hostname, { all:true, order:'ipv4first' });
  deadline.throwIfAborted();
  const address = addresses[0];
  if (!address || addresses.some((entry) => !publicAddress(entry.address))) {
    throw new Error('Endpoint has a non-public DNS address');
  }
  return new Promise((resolve, reject) => {
    const req = request(url, {
      method:'GET', agent:false, signal:deadline, family:address.family,
      headers:{ accept:'application/json', 'user-agent':'Velodrome public-ride index' },
      lookup:(_hostname, options, done) => {
        if (options.all) done(null, [address]);
        else done(null, address.address, address.family);
      },
    }, async (response) => {
      try {
        if (response.statusCode >= 300 && response.statusCode < 400) throw new Error('Redirects are unsupported');
        const chunks = [];
        let size = 0;
        for await (const chunk of response) {
          size += chunk.length;
          if (size > 4 * 1024 * 1024) throw new Error('Oversized public response');
          chunks.push(chunk);
        }
        let body;
        try { body = JSON.parse(Buffer.concat(chunks).toString()); }
        catch { throw new Error('Invalid public JSON'); }
        resolve({ status:response.statusCode, body });
      } catch (error) {
        response.destroy();
        reject(error);
      }
    });
    req.on('error', reject);
    req.end();
  });
}
