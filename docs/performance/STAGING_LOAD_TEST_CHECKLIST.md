# Staging checklist for k6 scenarios A–H

Date: 2026-12-10. This is the list required before any scenario is treated as a measurement. Nothing in this file was measured against Luqma staging or production.

Do not point any variable at `https://luqma-api.runasp.net`, `runasp.net`, or a `*.runasp.net` name. `tests/load/k6/lib/guard.js` and `tests/load/k6/run.sh` refuse those names. There is no override. A local mock run does not satisfy this checklist.

## Environment that must exist first

- A staging API with the same build and schema as the intended production release, on a hostname the team controls.
- TLS on port 443. The guard rejects any other port and rejects `http://`.
- Synthetic restaurants, products, add-ons, offers, addresses, and customer accounts. No production customer data.
- A database that can be reset. Do not share it with production.
- Host metrics: CPU, RAM, disk, network, process restarts, and the database connection pool, sampled at least once a second.
- An application log that records request id, status, and duration, without tokens, passwords, phone numbers, addresses, or payment payloads.
- A health URL that does not return secrets. Production `/health` returned 404 on 2026-12-10. Staging needs one before a load balancer is introduced.
- No live InstaPay, SMS, restaurant push, or paid map call. Checkout in these scripts is cash method `0` only, and only after the flags below.
- A written abort owner. The scripts abort when the error rate or p95 crosses the configured limits. Someone must also be able to stop the process.

## Values every run must set

```bash
export LUQMA_BASE_URL=https://staging.example.test
export LUQMA_ALLOWED_HOSTS=staging.example.test
export LUQMA_CONFIRM_STAGING=yes
```

Replace the host with the real staging host. The allowlist must contain that exact host. `LUQMA_CONFIRM_STAGING=yes` is an operator confirmation, not a secret.

Optional, and only with synthetic data:

```bash
export LUQMA_MAIN_CATEGORY_ID=<synthetic-category-id>
export LUQMA_STORE_ID=<synthetic-store-id>
export LUQMA_SEARCH_TEXT=a
export LUQMA_SYNTHETIC_TOKEN=<staging-bearer>
export LUQMA_ENABLE_AUTH=yes
export LUQMA_SYNTHETIC_EMAIL=<synthetic-user>
export LUQMA_SYNTHETIC_PASSWORD=<synthetic-password>
```

Do not put those values in git, in this checklist, or in a chat log. Login is not retried by the script. Without a token, cart and order calls are skipped and counted in `luqma_skipped_auth`. A skipped authenticated call is not an authenticated result.

Checkout stays a dry run unless all of these are set:

```bash
export LUQMA_CHECKOUT_MODE=staging-post
export LUQMA_AUTHORIZE_CHECKOUT=yes
export LUQMA_SYNTHETIC_ADDRESS_ID=<address-owned-by-the-synthetic-user>
```

The posted body is `orderType: 2`, `paymentMethod: 0`, and that address id. It does not send a price. Do not set the mode to anything other than `staging-post` or `dry-run`.

Abort limits, if the defaults are wrong for the host:

```bash
export LUQMA_ABORT_ERROR_RATE=0.05
export LUQMA_ABORT_P95_MS=2000
```

These limits abort the run. They are not a claim that the host meets them.

## Scenario gates

Run from `tests/load/k6` with `./run.sh <letter>` after the exports above. k6 must be on `PATH`.

| Scenario | Command | Required extra variables | What it starts | Do not claim until |
| --- | --- | --- | --- | --- |
| A baseline | `./run.sh a` | `LUQMA_MAX_VUS` at least 10 | 10 VUs for 5 minutes | the summary and host metrics are saved |
| B moderate | `./run.sh b` | `LUQMA_MAX_VUS` at least 100 | ramp to 100 VUs | same |
| C arrival target | `./run.sh c` | `LUQMA_AUTHORIZE_HIGH_LOAD=yes` | 1,000 single-action iterations per minute for 15 minutes, max 200 VUs | read the capacity requirements; this is not 1,000 full funnels |
| D concurrency | `./run.sh d` | `LUQMA_AUTHORIZE_HIGH_LOAD=yes` and `LUQMA_MAX_VUS` at least 1000 | ramp to 1,000 VUs | host and pool metrics exist for the whole ramp |
| E stress | `./run.sh e` | `LUQMA_AUTHORIZE_STRESS=yes` | rising arrival rate, stops on thresholds | the abort point is recorded, not treated as a pass |
| F spike | `./run.sh f` | `LUQMA_AUTHORIZE_HIGH_LOAD=yes` and `LUQMA_MAX_VUS` at least 200 | jump toward 200 VUs, then recovery | recovery time is recorded |
| G soak | `./run.sh g` | `LUQMA_AUTHORIZE_SOAK=yes` and `LUQMA_MAX_VUS` at least 25 | 25 VUs for 2 hours | error rate does not climb at the end |
| H full journey | `./run.sh h` | `LUQMA_AUTHORIZE_HIGH_LOAD=yes`, `LUQMA_AUTHORIZE_FULL_JOURNEY=yes`, and `LUQMA_MAX_VUS` at least 800 | 1,000 newly started full journeys per minute for 15 minutes | record completed journeys, RPS, dropped iterations, VUs, latency, and failures. This is not scenario C and not 1,000 concurrent customers |

`LUQMA_MAX_VUS` defaults to 25. Raising it is an explicit staging decision.

## Before the first request

1. Confirm the hostname does not end with `runasp.net`.
2. Confirm staging data is synthetic and can be deleted.
3. Confirm checkout mode is `dry-run` for the first A run.
4. Start host and database metric collection.
5. Run `k6 inspect` with the same `-e` variables and read the printed scenario. Inspect does not send traffic. A successful inspect is not a load result.
6. Run scenario A only. Save the k6 summary. Do not start B–G on the same hour if A is already failing.

## After each run, record

- k6 summary: iterations, requests, checks, `http_req_failed`, p50, p95, p99, and the custom counters `luqma_skipped_auth`, `luqma_skipped_checkout`, `luqma_checkout_dry_run`.
- Host CPU, RAM, and restarts.
- Database pool size, wait time, and errors.
- Count of orders created, if checkout posting was authorized. It must match accepted checkout responses. A higher count is a duplicate-order failure.
- Whether any SMS, InstaPay, or restaurant notification left the staging boundary. If one did, stop and treat the run as invalid.

## What was already checked locally

On 2026-12-10 the guards were executed with `k6 run -e` and `k6 inspect -e`. Production, `*.runasp.net`, cleartext, a missing confirmation, a host outside the allowlist, and missing high-load, stress, soak, and VU-cap flags were refused before traffic. A loopback mock accepted the single-action journey functions, one cash checkout without price fields, and a redirect that was not followed. A second loopback check, `validate_full_journey.js` against `http://127.0.0.1:18081`, completed one full sequence: login, categories, cuisines, restaurants, restaurant details, menu, product list, search, cart read, cart add with quantity 1 and no price field, one cash checkout, and order list. The mock was stopped. Those mock runs are script checks. They are not staging results and not capacity results.

## Still not done

Scenarios A–H have not been run against an authorized staging host. No latency or capacity number from this repository is a Luqma measurement.

Three different requests remain untested:

| Request | Script | What 1,000 means | Staging |
| --- | --- | --- | --- |
| API actions per minute | C | one random action per arrival | NOT TESTED |
| Newly started customer journeys per minute | H | one full sequence per arrival, with think time | NOT TESTED |
| Concurrent customers | D | 1,000 VUs at once | NOT TESTED |
