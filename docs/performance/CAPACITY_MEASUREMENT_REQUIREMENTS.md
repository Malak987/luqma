# Requirements for measuring 1,000 customer journeys and 1,000 concurrent customers

Date: 2026-12-10.

Support for 1,000 new customer journeys per minute is **NOT TESTED**. Support for 1,000 concurrent active customers is **NOT TESTED**. No maximum sustainable capacity was measured. This file lists what a measurement must contain before either number can be claimed. It is not a claim that Luqma can or cannot meet them.

## Two different questions

They are not interchangeable.

| Question | Meaning | What would count as a measurement | Current script |
| --- | --- | --- | --- |
| 1,000 new customer journeys per minute | 1,000 new customers each complete a defined journey in a 60-second window, sustained for the agreed duration | Arrival rate of completed journeys, not of single HTTP calls | `scenarios/c_production_target.js` starts 1,000 iterations per minute. Each iteration is one random action, not a full journey |
| 1,000 concurrent active customers | 1,000 customers are in the app at the same time, each with a session that continues to browse, read the cart, or check out | 1,000 held virtual users, plus server sessions and pool metrics | `scenarios/d_high_concurrency.js` ramps to 1,000 VUs of the same single-action mix. It has not been run |

A pass of scenario C, even on staging, would not by itself prove 1,000 new customers per minute. A pass of scenario D would not by itself prove the database can hold 1,000 connections. One thousand journeys per minute is not one thousand database connections.

## Define the journey before the test

Write the definition down and keep it with the result. For a launch claim, a new customer journey should include, in order, with synthetic data:

1. Register or log in. Count only a new account if the claim is "new customers". A login of an existing synthetic user is a returning journey and must be labeled as such.
2. Open home and one restaurant menu.
3. Add one item to the cart.
4. Read the cart.
5. Checkout with payment method `0` only, unless a separate unpaid InstaPay test is authorized.
6. Read the created order.

Success is the server creating exactly one order for that journey, with the server-computed total. A 200 on `MainCategory/GetAll` is not a completed journey.

The current mix in `tests/load/k6/lib/journey.js` picks one of browse, search, cart, orders, login, or checkout at random. Think time is 1 to 3 seconds inside an action. That mix is a realistic background load. It is not the funnel above. A valid 1,000-journey measurement needs a separate staging scenario that runs the funnel and counts completed funnels per minute. Do not rename scenario C and treat it as that count.

## What must be recorded for the journey claim

Run on the staging stack described in `STAGING_LOAD_TEST_CHECKLIST.md`. Duration at least 15 minutes after warm-up, not a single minute. Record:

- Completed journeys per minute, p50 and p95 of that rate.
- HTTP error rate, separately for login, catalog, cart, and checkout.
- Checkout attempts, checkout successes, and orders actually stored. These three numbers must be explained if they differ.
- Duplicate orders for one journey id or one cart.
- p50, p95, and p99 of the funnel, and of checkout alone.
- CPU, RAM, garbage collection or thread-pool saturation, and database pool wait.
- Time to recover after the run stops: health check green, and p95 back to the baseline from scenario A.
- Confirmation that no production host, real payment, SMS, or customer notification was used.

If any of those rows is missing, the result stays NOT TESTED. Do not fill the gap with the localhost mock. The mock proved the script can send the cash checkout body. Its latency is not Luqma latency.

## What must be recorded for the concurrency claim

1,000 concurrent active customers means 1,000 sessions overlapping, not 1,000 requests in flight for one second.

Record:

- 1,000 virtual users held for at least 10 minutes after the ramp, each with a synthetic token.
- Server-side authenticated session count during that window.
- Database connections in use and waiting. The pool ceiling must be lower than 1,000 if the application does not hold one connection per customer. Record the ceiling that was configured.
- Error rate and p95 during the plateau, not only during the ramp.
- Behavior when the 1,001st session arrives: reject, queue, or collapse. Write down which one happened.
- Whether FCM or catalog caches stampeded. A stampede is a failure even if the average looks acceptable.
- File descriptors, socket count, and process restarts.

Scenario D is the closest existing script, and only after `LUQMA_AUTHORIZE_HIGH_LOAD=yes` and `LUQMA_MAX_VUS` is at least 1000. It still uses the single-action mix. Say that in the result. Do not describe it as 1,000 checkouts in parallel unless the iteration was changed to checkout and the duplicate-order count was recorded.

## Warm-up and the sleeping host

The client timeouts exist because the current shared host can sleep. A fair measurement waits until the health check is green, runs scenario A, and only then starts the target run. A cold-start timeout on the first request is a separate result. Do not average it away, and do not ignore it.

## Abort and invalid runs

A run is invalid, and must not be quoted, if:

- the URL was production or `*.runasp.net`;
- real customer data or a real payment was used;
- checkout created more orders than accepted responses;
- metrics from the host were not collected;
- the script was changed during the run;
- thresholds were raised after the run started so that a failing run could be called a pass.

The existing thresholds abort above 5% failed requests or p95 above 2,000 ms unless the operator sets different limits before the run. Crossing a threshold is a stop, not a success.

## What this repository can already do

- Refuse production before a request is built.
- Run the current single-action mix against an allowlisted HTTPS staging host once that host exists.
- Keep checkout on payment method `0` and off unless staging flags are set.
- Show, on a loopback mock, that the journey functions build the expected calls. That was done on 2026-12-10. It is not a capacity result.

## What is still required before either number is claimed

1. Staging host and synthetic data from the checklist.
2. A written funnel definition for "new customer journey".
3. A k6 scenario that counts completed funnels per minute, separate from scenario C, or a documented change to C that actually runs that funnel.
4. Scenario D, or an equivalent 1,000-VU run, with session and pool metrics.
5. Saved k6 summaries and host metrics.
6. A sentence in the report that quotes those saved numbers and no others.

Until those six exist, both answers remain NOT TESTED. No server size is recommended.
