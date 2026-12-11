# Luqma k6 load tests

These scripts were **not executed** in the production-readiness audit. They refuse the production host `luqma-api.runasp.net` and any `*.runasp.net` name. There is no flag that disables that refusal.

Run them only against a dedicated staging environment with synthetic accounts, restaurants, products, addresses, and orders. Do not point them at production, and do not use customer credentials.

## Safety controls

- `LUQMA_BASE_URL` must be `https://` staging.
- `LUQMA_ALLOWED_HOSTS` must include that host.
- `LUQMA_CONFIRM_STAGING=yes` is required.
- `LUQMA_MAX_VUS` defaults to 25. Higher scenarios refuse to start until this cap is raised on purpose.
- High-arrival, spike, and 1,000-VU scenarios also require `LUQMA_AUTHORIZE_HIGH_LOAD=yes`.
- Scenario H also requires `LUQMA_AUTHORIZE_FULL_JOURNEY=yes`. Cart writes stay off unless `LUQMA_ENABLE_CART_WRITE=yes` and a synthetic menu-item id are set. Checkout stays a dry run unless the existing checkout flags are set. `LUQMA_CHECKOUT_PERCENT` defaults to 5 and must be 0–100.
- Stress requires `LUQMA_AUTHORIZE_STRESS=yes`.
- The 2-hour soak requires `LUQMA_AUTHORIZE_SOAK=yes`.
- Thresholds abort the run when the failure rate or p95 latency exceeds the configured limits (defaults: 5% failures, 2,000 ms p95).
- Checkout defaults to a local dry run. It does not call InstaPay, SMS, or notification providers.
- A real checkout POST is possible only with `LUQMA_CHECKOUT_MODE=staging-post`, `LUQMA_AUTHORIZE_CHECKOUT=yes`, a synthetic bearer token, and a synthetic address id. The body uses payment method `0` (cash) only.
- Login is sent only when `LUQMA_ENABLE_AUTH=yes` and synthetic credentials are supplied. Failed logins are not retried.

## Scenarios

| Script | Workload | Extra gate |
| --- | --- | --- |
| `scenarios/a_baseline.js` | 10 active customers, 5 minutes | VU cap |
| `scenarios/b_moderate.js` | ramp to 100, then 10 minutes | VU cap of 100 |
| `scenarios/c_production_target.js` | 1,000 **single actions** per minute, 15 minutes. Not a full journey. | high-load flag |
| `scenarios/d_high_concurrency.js` | ramp to 1,000 VUs, 15 minutes. Concurrency, not journeys per minute. | high-load flag and VU cap |
| `scenarios/e_stress.js` | rising arrival rate, stops on thresholds | stress flag |
| `scenarios/f_spike.js` | sudden jump to 200 VUs, then recovery | high-load flag |
| `scenarios/g_soak.js` | 25 VUs for 2 hours | soak flag |
| `scenarios/h_full_customer_journey.js` | 1,000 **newly started full journeys** per minute, 15 minutes, with think time | high-load flag, full-journey flag, and a VU cap of at least 800 |

Scenarios A–G pick **one** action from this mix: 35% restaurant/menu browsing, 20% home/category browsing, 15% search, 10% cart reads, 10% order reads, 5% authentication, 5% checkout. Cart, orders, and login fall back to public browsing when no synthetic token is configured, and the `luqma_skipped_auth` metric records that. That fallback is not a substitute for an authenticated staging run.

## Example

```bash
export LUQMA_BASE_URL=https://staging.example.test
export LUQMA_ALLOWED_HOSTS=staging.example.test
export LUQMA_CONFIRM_STAGING=yes
export LUQMA_MAX_VUS=10
./tests/load/k6/run.sh a
```

Do not treat a dry-run checkout or a skipped login as a measured checkout or authentication result.

## Local script check

`validate_mock.js` talks only to `http://127.0.0.1:<port>`. It is not a scenario and it is not a capacity run. Start `mock_server.py` on that port, then:

```bash
k6 run -e LUQMA_MOCK_URL=http://127.0.0.1:18080 \
  -e LUQMA_CHECKOUT_MODE=staging-post \
  -e LUQMA_AUTHORIZE_CHECKOUT=yes \
  -e LUQMA_SYNTHETIC_TOKEN=synthetic-token \
  -e LUQMA_SYNTHETIC_ADDRESS_ID=synthetic-address \
  -e LUQMA_ENABLE_AUTH=yes \
  -e LUQMA_SYNTHETIC_EMAIL=synthetic@example.test \
  -e LUQMA_SYNTHETIC_PASSWORD=synthetic-not-real \
  validate_mock.js
```

The mock must stay on loopback. The harness refuses any other host, including production. Journey calls use `redirects: 0`.

`validate_journey_workload.js` starts a few full journeys per minute against that same mock and records whether the script generates work. It is not a measurement of Luqma capacity. Scenario H remains 1,000 newly started journeys per minute and has not been run on staging.

`validate_full_journey.js` is the same kind of loopback check for one complete journey. It refuses every host except `http://127.0.0.1:<port>` and does not need staging credentials. A passing check is not a capacity result.

```bash
python3 tests/load/k6/mock_server.py 18081
k6 run -e LUQMA_MOCK_URL=http://127.0.0.1:18081 tests/load/k6/validate_full_journey.js
```
