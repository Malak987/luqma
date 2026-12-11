// Safety gate for every load script. There is no override that allows the
// production host. Call assertSafeTarget() from setup() and from the init
// context before any request is built.

const PRODUCTION_HOSTS = ['luqma-api.runasp.net', 'runasp.net'];

export function assertSafeTarget() {
  const raw = (__ENV.LUQMA_BASE_URL || '').trim();
  const match = raw.match(/^https:\/\/([^\/:?#]+)(?::(\d+))?(?:\/|$)/i);
  if (!match) {
    throw new Error('LUQMA_BASE_URL must be an https:// staging URL');
  }
  const host = match[1].toLowerCase();
  const port = match[2];
  if (port && port !== '443') {
    throw new Error('Only port 443 is allowed');
  }
  if (
    PRODUCTION_HOSTS.indexOf(host) !== -1 ||
    host.endsWith('.runasp.net')
  ) {
    throw new Error('Refusing to load-test the production host');
  }
  const allowed = (__ENV.LUQMA_ALLOWED_HOSTS || '')
    .split(',')
    .map((item) => item.trim().toLowerCase())
    .filter(Boolean);
  if (allowed.indexOf(host) === -1) {
    throw new Error('Host is not in LUQMA_ALLOWED_HOSTS');
  }
  if ((__ENV.LUQMA_CONFIRM_STAGING || '') !== 'yes') {
    throw new Error('Set LUQMA_CONFIRM_STAGING=yes after confirming the host is staging');
  }
  return raw.replace(/\/$/, '');
}

export function assertVuCap(required) {
  const cap = Number(__ENV.LUQMA_MAX_VUS || '25');
  if (!(cap >= required)) {
    throw new Error(
      'Refusing ' + required + ' concurrent users; raise LUQMA_MAX_VUS only for an authorized staging run',
    );
  }
}

export function assertFlag(name) {
  if ((__ENV[name] || '') !== 'yes') {
    throw new Error('Refusing to start without ' + name + '=yes');
  }
}

export function readThresholds() {
  const errorRate = __ENV.LUQMA_ABORT_ERROR_RATE || '0.05';
  const p95 = __ENV.LUQMA_ABORT_P95_MS || '2000';
  return {
    http_req_failed: [
      { threshold: 'rate<' + errorRate, abortOnFail: true, delayAbortEval: '30s' },
    ],
    http_req_duration: [
      { threshold: 'p(95)<' + p95, abortOnFail: true, delayAbortEval: '30s' },
    ],
    checks: [
      { threshold: 'rate>0.95', abortOnFail: true, delayAbortEval: '30s' },
    ],
  };
}
