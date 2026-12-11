// Loopback sequence check for fullCustomerJourney. Not a capacity run.
// The values below are fixed mock credentials, never production secrets.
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

const expected = [
  'POST /api/Account/Login',
  'GET /api/MainCategory/GetAll',
  'GET /api/Cuisine/GetAll',
  'GET /api/Store/GetAll',
  'GET /api/Store/GetById/store-1',
  'GET /api/MenuCategory/GetAll',
  'GET /api/MenuItem/GetAll',
  'GET /api/MenuItem/GetAll',
  'GET /api/Cart/GetMyCart',
  'POST /api/Cart/AddToCart',
  'POST /api/Order/Checkout',
  'GET /api/Order/GetMyOrders',
];

export default function () {
  // k6 does not populate __ENV from the OS environment. -e does, but this
  // validator is self-contained so it cannot accidentally inherit a target.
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
  __ENV.LUQMA_SEARCH_TEXT = 'a';

  fullCustomerJourney(raw);
  const report = http.get(raw + '/__mock/report', { redirects: 0 });
  check(report, {
    'full journey sequence stayed on the mock': (res) => {
      const body = res.json();
      if (!body || !body.paths) return false;
      let cursor = 0;
      for (let i = 0; i < expected.length; i++) {
        const at = body.paths.indexOf(expected[i], cursor);
        if (at < 0) return false;
        cursor = at + 1;
      }
      return (
        body.checkoutPosts === 1 &&
        body.paymentMethod === 0 &&
        body.forbiddenPriceField === false &&
        body.cartPosts === 1 &&
        body.cartQuantity === 1 &&
        body.cartForbiddenPrice === false &&
        body.stolenHits === 0
      );
    },
  });
}
