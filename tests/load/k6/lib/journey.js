import http from 'k6/http';
import { check, sleep } from 'k6';
import { Counter } from 'k6/metrics';

const skippedAuth = new Counter('luqma_skipped_auth');
const skippedCheckout = new Counter('luqma_skipped_checkout');
const dryRunCheckout = new Counter('luqma_checkout_dry_run');
const skippedCartWrite = new Counter('luqma_skipped_cart_write');
const journeysStarted = new Counter('luqma_journeys_started');
const journeysCompleted = new Counter('luqma_journeys_completed');
const journeysFailed = new Counter('luqma_journeys_failed');

const jsonHeaders = {
  Accept: 'application/json',
  'Content-Type': 'application/json',
};

function think() {
  // Realistic pause between customer actions. Not a retry loop.
  // LUQMA_THINK_MS is only for a local script check. Staging runs leave it unset.
  const override = (__ENV.LUQMA_THINK_MS || '').trim();
  if (override) {
    const ms = Number(override);
    if (!(ms >= 0 && ms <= 5000)) {
      throw new Error('LUQMA_THINK_MS must be a number from 0 to 5000');
    }
    if (ms > 0) sleep(ms / 1000);
    return;
  }
  sleep(1 + Math.random() * 2);
}

function authHeaders() {
  const token = (__ENV.LUQMA_SYNTHETIC_TOKEN || '').trim();
  if (!token) return null;
  return Object.assign({}, jsonHeaders, { Authorization: 'Bearer ' + token });
}

function get(baseUrl, path, params) {
  const response = http.get(
    baseUrl + path,
    params || { headers: jsonHeaders, tags: { name: path }, redirects: 0 },
  );
  check(response, {
    'read status is 2xx': (res) => res.status >= 200 && res.status < 300,
  });
  return response;
}

export function browseHome(baseUrl) {
  get(baseUrl, '/api/MainCategory/GetAll', {
    headers: jsonHeaders,
    tags: { name: 'MainCategory.GetAll' },
    redirects: 0,
  });
  think();
  get(baseUrl, '/api/Cuisine/GetAll?onlyActive=true', {
    headers: jsonHeaders,
    tags: { name: 'Cuisine.GetAll' },
    redirects: 0,
  });
  think();
}

export function browseRestaurants(baseUrl) {
  const category = (__ENV.LUQMA_MAIN_CATEGORY_ID || '').trim();
  const query = category
    ? '/api/Store/GetAll?isActive=true&pageNumber=1&pageSize=10&mainCategoryId=' + encodeURIComponent(category)
    : '/api/Store/GetAll?isActive=true&pageNumber=1&pageSize=10';
  get(baseUrl, query, { headers: jsonHeaders, tags: { name: 'Store.GetAll' }, redirects: 0 });
  think();
  const store = (__ENV.LUQMA_STORE_ID || '').trim();
  if (store) {
    get(baseUrl, '/api/MenuCategory/GetAll?onlyActive=true&storeId=' + encodeURIComponent(store), {
      headers: jsonHeaders,
      tags: { name: 'MenuCategory.GetAll' },
      redirects: 0,
    });
    think();
    get(baseUrl, '/api/MenuItem/GetAll?isActive=true&pageNumber=1&pageSize=10&storeId=' + encodeURIComponent(store), {
      headers: jsonHeaders,
      tags: { name: 'MenuItem.GetAll' },
      redirects: 0,
    });
  }
  think();
}

export function searchMenu(baseUrl) {
  const store = (__ENV.LUQMA_STORE_ID || '').trim();
  if (!store) {
    browseHome(baseUrl);
    return;
  }
  get(
    baseUrl,
    '/api/MenuItem/GetAll?isActive=true&pageNumber=1&pageSize=10&storeId=' +
      encodeURIComponent(store) +
      '&search=' +
      encodeURIComponent(__ENV.LUQMA_SEARCH_TEXT || 'a'),
    { headers: jsonHeaders, tags: { name: 'MenuItem.Search' }, redirects: 0 },
  );
  think();
}

export function cartRead(baseUrl) {
  const headers = authHeaders();
  if (!headers) {
    skippedAuth.add(1);
    browseRestaurants(baseUrl);
    return;
  }
  const response = http.get(baseUrl + '/api/Cart/GetMyCart', {
    headers: headers,
    tags: { name: 'Cart.GetMyCart' },
    redirects: 0,
  });
  check(response, {
    'cart read is authorized': (res) => res.status === 200,
  });
  think();
}

export function trackOrders(baseUrl) {
  const headers = authHeaders();
  if (!headers) {
    skippedAuth.add(1);
    browseHome(baseUrl);
    return;
  }
  const response = http.get(baseUrl + '/api/Order/GetMyOrders?pageNumber=1&pageSize=10', {
    headers: headers,
    tags: { name: 'Order.GetMyOrders' },
    redirects: 0,
  });
  check(response, {
    'order list is authorized': (res) => res.status === 200,
  });
  think();
}

export function authenticate(baseUrl) {
  // Login is opt-in. This script never embeds a password and never retries
  // a failed login.
  const email = (__ENV.LUQMA_SYNTHETIC_EMAIL || '').trim();
  const password = __ENV.LUQMA_SYNTHETIC_PASSWORD || '';
  if (!email || !password || (__ENV.LUQMA_ENABLE_AUTH || '') !== 'yes') {
    skippedAuth.add(1);
    if ((__ENV.LUQMA_JOURNEY_MODE || '') !== 'full') browseHome(baseUrl);
    return null;
  }
  const response = http.post(
    baseUrl + '/api/Account/Login',
    JSON.stringify({ email: email, password: password }),
    { headers: jsonHeaders, tags: { name: 'Account.Login' }, redirects: 0 },
  );
  check(response, {
    'login reached the staging API': (res) => res.status === 200 || res.status === 401,
  });
  think();
  return response;
}

export function checkout(baseUrl) {
  // Default is a dry run. A staging POST is cash-on-delivery only, never
  // InstaPay, and only after an explicit authorization flag. No payment
  // provider, SMS, or notification is called by this script.
  if ((__ENV.LUQMA_CHECKOUT_MODE || 'dry-run') !== 'staging-post') {
    dryRunCheckout.add(1);
    sleep(0.5);
    return;
  }
  if ((__ENV.LUQMA_AUTHORIZE_CHECKOUT || '') !== 'yes') {
    skippedCheckout.add(1);
    return;
  }
  const headers = authHeaders();
  const addressId = (__ENV.LUQMA_SYNTHETIC_ADDRESS_ID || '').trim();
  if (!headers || !addressId) {
    skippedCheckout.add(1);
    return;
  }
  const response = http.post(
    baseUrl + '/api/Order/Checkout',
    JSON.stringify({
      orderType: 2,
      paymentMethod: 0,
      addressId: addressId,
    }),
    { headers: headers, tags: { name: 'Order.Checkout' }, redirects: 0 },
  );
  check(response, {
    'checkout was accepted or rejected without a 5xx': (res) => res.status < 500,
  });
  think();
}

function checkoutPercent() {
  const raw = (__ENV.LUQMA_CHECKOUT_PERCENT || '5').trim();
  const value = Number(raw);
  if (!(value >= 0 && value <= 100)) {
    throw new Error('LUQMA_CHECKOUT_PERCENT must be a number from 0 to 100');
  }
  return value;
}

function note(response, failed) {
  if (response.status < 200 || response.status >= 300) failed.current = true;
  return response;
}

/// One newly started customer. This is not one HTTP request and not one
/// concurrent user. Scenarios A-G do not call this function.
export function fullCustomerJourney(baseUrl) {
  __ENV.LUQMA_JOURNEY_MODE = 'full';
  journeysStarted.add(1);
  const failed = { current: false };
  const headers = authHeaders();
  const store = (__ENV.LUQMA_STORE_ID || '').trim();

  if ((__ENV.LUQMA_ENABLE_AUTH || '') === 'yes') {
    const login = authenticate(baseUrl);
    if (!login || (login.status !== 200 && login.status !== 401)) failed.current = true;
    if (login && login.status !== 200) failed.current = true;
  } else {
    skippedAuth.add(1);
  }

  note(get(baseUrl, '/api/MainCategory/GetAll', {
    headers: jsonHeaders,
    tags: { name: 'Journey.HomeCategories' },
    redirects: 0,
  }), failed);
  think();
  note(get(baseUrl, '/api/Cuisine/GetAll?onlyActive=true', {
    headers: jsonHeaders,
    tags: { name: 'Journey.Cuisines' },
    redirects: 0,
  }), failed);
  think();
  note(get(baseUrl, '/api/Store/GetAll?isActive=true&pageNumber=1&pageSize=10', {
    headers: jsonHeaders,
    tags: { name: 'Journey.Restaurants' },
    redirects: 0,
  }), failed);
  think();

  if (store) {
    note(get(baseUrl, '/api/Store/GetById/' + encodeURIComponent(store), {
      headers: jsonHeaders,
      tags: { name: 'Journey.RestaurantDetails' },
      redirects: 0,
    }), failed);
    think();
    note(get(
      baseUrl,
      '/api/MenuCategory/GetAll?onlyActive=true&storeId=' + encodeURIComponent(store),
      { headers: jsonHeaders, tags: { name: 'Journey.Menu' }, redirects: 0 },
    ), failed);
    think();
    // The app builds product details from this list. There is no separate
    // customer MenuItem/GetById call in the client.
    note(get(
      baseUrl,
      '/api/MenuItem/GetAll?isActive=true&pageNumber=1&pageSize=10&storeId=' +
        encodeURIComponent(store),
      { headers: jsonHeaders, tags: { name: 'Journey.Products' }, redirects: 0 },
    ), failed);
    think();
    note(get(
      baseUrl,
      '/api/MenuItem/GetAll?isActive=true&pageNumber=1&pageSize=10&storeId=' +
        encodeURIComponent(store) +
        '&search=' +
        encodeURIComponent(__ENV.LUQMA_SEARCH_TEXT || 'a'),
      { headers: jsonHeaders, tags: { name: 'Journey.Search' }, redirects: 0 },
    ), failed);
    think();
  }

  if (!headers) {
    skippedAuth.add(1);
    skippedCartWrite.add(1);
  } else {
    note(http.get(baseUrl + '/api/Cart/GetMyCart', {
      headers: headers,
      tags: { name: 'Journey.CartRead' },
      redirects: 0,
    }), failed);
    think();
    const item = (__ENV.LUQMA_MENU_ITEM_ID || '').trim();
    if ((__ENV.LUQMA_ENABLE_CART_WRITE || '') === 'yes' && item) {
      const response = http.post(
        baseUrl + '/api/Cart/AddToCart',
        JSON.stringify({ menuItemId: item, quantity: 1, addonIds: [] }),
        { headers: headers, tags: { name: 'Journey.CartAdd' }, redirects: 0 },
      );
      check(response, {
        'cart add accepted': (res) => res.status >= 200 && res.status < 300,
      });
      if (response.status < 200 || response.status >= 300) failed.current = true;
      think();
    } else {
      skippedCartWrite.add(1);
    }
  }

  if (Math.random() * 100 < checkoutPercent()) {
    checkout(baseUrl);
  } else {
    sleep(0.5);
  }

  if (headers) {
    note(http.get(baseUrl + '/api/Order/GetMyOrders?pageNumber=1&pageSize=10', {
      headers: headers,
      tags: { name: 'Journey.OrderTracking' },
      redirects: 0,
    }), failed);
    think();
  }

  if (failed.current) journeysFailed.add(1);
  else journeysCompleted.add(1);
}

export function customerJourney(baseUrl) {
  const roll = Math.random();
  if (roll < 0.35) {
    browseRestaurants(baseUrl);
  } else if (roll < 0.55) {
    browseHome(baseUrl);
  } else if (roll < 0.70) {
    searchMenu(baseUrl);
  } else if (roll < 0.80) {
    cartRead(baseUrl);
  } else if (roll < 0.90) {
    trackOrders(baseUrl);
  } else if (roll < 0.95) {
    authenticate(baseUrl);
  } else {
    checkout(baseUrl);
  }
}
