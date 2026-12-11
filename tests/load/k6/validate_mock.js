// Local harness only. It refuses every host except loopback HTTP.
// The scenario files still call assertSafeTarget() and still refuse production.
// A passing run is a script check. It is not a capacity result.

import http from 'k6/http';
import { check } from 'k6';
import {
  authenticate,
  browseHome,
  browseRestaurants,
  cartRead,
  checkout,
  searchMenu,
  trackOrders,
} from './lib/journey.js';

const raw = (__ENV.LUQMA_MOCK_URL || '').trim().replace(/\/$/, '');
if (!/^http:\/\/(127\.0\.0\.1|localhost):\d+$/.test(raw)) {
  throw new Error(
    'LUQMA_MOCK_URL must be http://127.0.0.1:<port>. This harness cannot target staging or production.',
  );
}
if (raw.toLowerCase().indexOf('runasp.net') !== -1) {
  throw new Error('Refusing to validate against the production host');
}

export const options = {
  vus: 1,
  iterations: 1,
  thresholds: {
    checks: ['rate==1'],
  },
};

export default function () {
  browseHome(raw);
  browseRestaurants(raw);
  searchMenu(raw);
  cartRead(raw);
  trackOrders(raw);
  authenticate(raw);
  checkout(raw);

  const redirect = http.get(raw + '/__mock/redirect', { redirects: 0 });
  check(redirect, {
    'redirect is not followed': (res) => res.status === 302,
  });

  const report = http.get(raw + '/__mock/report', { redirects: 0 });
  check(report, {
    'mock saw one cash checkout and no price fields': (res) => {
      const body = res.json();
      return (
        body.checkoutPosts === 1 &&
        body.paymentMethod === 0 &&
        body.forbiddenPriceField === false &&
        body.loginPosts === 1 &&
        body.loginHasPassword === true &&
        body.cartHasAuthorization === true &&
        body.orderHasAuthorization === true &&
        body.redirectHits === 1 &&
        body.stolenHits === 0
      );
    },
  });
}
