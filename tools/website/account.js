import { BrowserOAuthClient } from '@atproto/oauth-client-browser';
import metadata from '../../website/oauth-web-client-metadata.json';
import { loopbackClientId } from './account-helpers.js';
import { mountAccount } from './account-view.js';

mountAccount({
  document,
  window,
  rideScope: metadata.scope,
  async createClient(hooks) {
    const options = { handleResolver: 'https://bsky.social', ...hooks };
    const clientId = loopbackClientId(window.location, metadata.scope);
    if (clientId) return BrowserOAuthClient.load({ clientId, ...options });
    if (window.location.origin !== new URL(metadata.client_id).origin) throw new Error('unsupported_origin');
    return new BrowserOAuthClient({ clientMetadata: metadata, ...options });
  },
});
