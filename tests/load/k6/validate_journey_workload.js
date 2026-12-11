// Local workload-generation check. Not a capacity result.
// Refuses every host except http://127.0.0.1:<port>.

import http from 'k6/http';
import { check } from 'k6';
import { fullCustomerJourney } from './lib/journey.js';

const raw = (__ENV.LUQMA_MOCK_URL || '').trim().replace(/\/$/, '');
if (!/^http:\/\/127\.0\.0\.1:\d+$/.test(raw)) {
  throw new Error(
    'LUQMA_MOCK_URL must be http://127.0.0.1:<port>. This harness cannot target staging or production.',
  );
}

export const options = {
  scenarios: {
    localJourneyGeneration: {
      executor: 'constant-arrival-rate',
      rate: 30,
      timeUnit: '1m',
      duration: '4s',
      preAllocatedVUs: 2,
      maxVUs: 4,
    },
  },
  thresholds: {
    checks: ['rate==1'],
    http_req_failed: ['rate==0'],
  },
};

export default function () {
  __ENV.LUQMA_THINK_MS = '0';
  __ENV.LUQMA_ENABLE_AUTH = 'yes';
  __ENV.LUQMA_SYNTHETIC_EMAIL = 'load-user@example.test';
  __ENV.LUQMA_SYNTHETIC_PASSWORD = 'not-a-real-password';
  __ENV.LUQMA_SYNTHETIC_TOKEN = 'synthetic-token';
  __ENV.LUQMA_STORE_ID = 'store-1';
  __ENV.LUQMA_ENABLE_CART_WRITE = 'yes';
  __ENV.LUQMA_MENU_ITEM_ID = 'item-1';
  __ENV.LUQMA_CHECKOUT_PERCENT = '100';
  __ENV.LUQMA_CHECKOUT_MODE = 'staging-post';
  __ENV.LUQMA_AUTHORIZE_CHECKOUT = 'yes';
  __ENV.LUQMA_SYNTHETIC_ADDRESS_ID = 'address-1';
  fullCustomerJourney(raw);
  const report = http.get(raw + '/__mock/report', { redirects: 0 });
  check(report, {
    'workload stayed on the loopback mock': (res) => {
      const body = res.json();
      return body &&
        body.stolenHits === 0 &&
        body.cartForbiddenPrice === false &&
        body.forbiddenPriceField === false;
    },
  });
}
