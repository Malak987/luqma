# Load test report

Date: 2026-12-10.

## Result

No load test was executed against an authorized staging environment. No load test was executed against production.

The production host is refused by `tests/load/k6/run.sh` and by `tests/load/k6/lib/guard.js`. That refusal was executed locally:

- A non-production `https://staging.example.test` URL, with an allowlist and `LUQMA_CONFIRM_STAGING=yes`, was accepted by the guard.
- `https://luqma-api.runasp.net` was refused.
- A `*.runasp.net` name was refused.
- An `http://` URL was refused.

A one-second k6 process was started against the non-resolving name `staging.example.test` to confirm a scenario file loads. It made one DNS lookup, failed, and aborted on the error-rate threshold. That is a script check. It is not a latency, throughput, or error-rate result for Luqma.

On a later pass, `k6 run -e` refused production, `*.runasp.net`, cleartext, a missing staging confirmation, a host outside the allowlist, and missing high-load, stress, soak, and VU-cap flags. `k6 inspect -e` loaded scenarios A–G against the non-resolving name `staging.example.test` and did not send traffic. A loopback mock then accepted the journey functions: catalog, cart, orders, one synthetic login, and one cash checkout with payment method `0` and no price field. A 302 was not followed. That mock run is a script check. Its latency is not Luqma latency and is not recorded here as a result.

## Not measured

All of the following are NOT TESTED:

- Requests per second
- Successful journeys per minute
- Average, p50, p95, and p99 latency
- HTTP error rate under load
- Checkout success rate
- Duplicate orders under concurrency
- CPU, RAM, database pool, bandwidth, queue latency, and recovery time

The acceptance targets in the audit request are not claimed. They were not measured.

## Scripts

| Scenario | File | Definition | Run status |
| --- | --- | --- | --- |
| A baseline | `tests/load/k6/scenarios/a_baseline.js` | 10 VUs, 5 minutes | NOT RUN |
| B moderate | `tests/load/k6/scenarios/b_moderate.js` | ramp to 100 VUs | NOT RUN |
| C production target | `tests/load/k6/scenarios/c_production_target.js` | 1,000 arrivals per minute, 15 minutes | NOT RUN |
| D high concurrency | `tests/load/k6/scenarios/d_high_concurrency.js` | ramp to 1,000 VUs | NOT RUN |
| E stress | `tests/load/k6/scenarios/e_stress.js` | rising arrival rate, aborts on thresholds | NOT RUN |
| F spike | `tests/load/k6/scenarios/f_spike.js` | jump toward 200 VUs, then recovery | NOT RUN |
| G soak | `tests/load/k6/scenarios/g_soak.js` | 25 VUs for 2 hours | NOT RUN |

Checkout in these scripts is a dry run unless staging authorization flags are set, and even then it sends payment method `0` only. InstaPay, SMS, and live notifications are not called by the scripts.

## How to produce a real report

Run scenario A on staging first. Record the k6 summary and the host CPU, RAM, database pool, and error logs. Do not copy the requested targets into a results table until those numbers exist.
