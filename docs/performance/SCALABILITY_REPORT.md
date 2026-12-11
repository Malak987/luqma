# Scalability report

Date: 2026-12-10.

## Measured capacity

NOT TESTED.

There is no backend project in this repository, no staging host was authorized for a load run, and no server metrics were collected. This report does not estimate a maximum sustainable rate, and it does not recommend a machine size from a measurement.

## What the client shows about the current host

Timeouts in the client describe a shared host that sleeps and can take tens of seconds on the first call. That is a capacity smell, not a measurement.

The public origin answered one catalog request on 2026-12-10. That says the process was awake. It does not say how many concurrent customers it can serve.

## Static observations

These are not proven bottlenecks under load.

- Order history and menu lists are paged in the client. The server still has to enforce a maximum page size. NOT TESTED.
- Search is debounced in the discovery and menu fields. That reduces keystroke traffic. It was not profiled.
- Cart quantity changes are coalesced and reconciled with one cart read after a short pause. Concurrent devices are a server problem.
- Home uses caches so a cold host does not block the first frame. The address cache is a privacy tradeoff, documented in the security audit.
- Impeller is disabled on Android by an existing manifest flag. It was left unchanged because the Android app was already tested with that setting. Frame time was NOT TESTED.
- There is no health endpoint for a load balancer. `/health` returned 404.
- Map tiles come from OpenFreeMap over HTTPS, not from the Luqma API. Map frame time was NOT TESTED.

## Before any 1,000-customer claim

1. A staging stack shaped like production, with synthetic data only.
2. Scenarios C and D in `tests/load/k6`, run with the safety flags, without real payments or SMS.
3. Host metrics beside the k6 summary.
4. A checkout test that proves one logical checkout creates one order.
5. A database connection plan. One thousand held connections is not the same as one thousand journeys per minute. Neither has been run.

Until those exist, support for 1,000 new customers per minute and for 1,000 concurrent customers is NOT TESTED.
