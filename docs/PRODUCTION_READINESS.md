# Production readiness

See the [final hardening report](FINAL_PRODUCTION_READINESS.md) for the source based on `3ccd214`. The findings below refer to the earlier audit snapshot.

Date: 2026-12-10. This is an evidence record, not a launch approval.

## Scores

Numeric scores are not assigned where the evidence is missing. A static reading of the client is not a penetration-test score and is not a capacity score.

| Area | Score | Why |
| --- | --- | --- |
| Application security | NOT TESTED as a pentest score | Client controls were reviewed and some were unit-tested. No device attack was run. |
| API security | NOT TESTED | Public headers and the published schema were observed. Authorization and price checks were not executed. |
| Backend security | NOT TESTED | Backend source is not in this repository. |
| Performance | NOT TESTED | No profile or release device run. |
| Stability | NOT TESTED on device | Follow-up `flutter test --no-pub` passed 1435, failed 0. That is not a device run. |
| Scalability | NOT TESTED | No staging load run. |
| Code quality | No new analyzer error in the changed Dart files | 426 pre-existing info findings on Flutter 3.50. Coverage percent was not measured. |
| Test coverage | NOT TESTED | No coverage report was generated. |
| Production readiness | Not ready | See the launch blockers below. |

## Answers

1. Is Luqma ready for production? No.
2. Can Luqma support 1,000 new customers per minute? NOT TESTED. Scenario C starts 1,000 single API actions per minute. Scenario H starts 1,000 full journeys per minute. Neither has been run on staging.
3. Can Luqma support 1,000 concurrent active customers? NOT TESTED. That is scenario D, which has not been run on staging.
4. What is the maximum measured sustainable capacity? NOT TESTED. No number is implied.
5. What is the primary bottleneck? Not measured. The client is written for a host that sleeps, and the API is on shared hosting. That is a hypothesis, not a profile.
6. What critical vulnerabilities were discovered? None were confirmed by an exploit. The unverified risks that would be critical if true are: customer tokens accepted by admin routes, and checkout trusting a client total. Neither was tested, because those tests were not authorized against production.
7. Which issues were fixed? HTTPS and host checks on the production client, no redirect following, cleartext blocked, Android backup of session and address preferences disabled, release diagnostics silenced, favorite path encoding, unused admin path constants removed, checkout retry remains disabled and is now unit-tested, retry backoff has jitter, release signing can use a local keystore, obfuscated release command added, k6 scripts added with a production refusal.
8. Which issues require backend changes? Swagger exposure, role checks, checkout recomputation, idempotency, InstaPay unpaid state, HSTS, health check, rate limits, FCM ownership, and every scalability item. See `docs/security/BACKEND_REQUIREMENTS.md`.
9. What server resources are recommended based on actual measurements? None. There are no measurements. Do not buy capacity from this report.
10. What must be completed before the official launch?
    - Prove, on staging, that customer tokens cannot call admin or other customers' data.
    - Prove checkout recomputes price, fee, discount, and payment state, and that one checkout cannot create two orders.
    - Keep InstaPay unpaid until reconciliation.
    - Close public Swagger, add HSTS, add a health check.
    - Create a release keystore outside git and build the obfuscated app bundle. Store symbols outside git.
    - Decide the final application id with Firebase before the first store upload. Do not change it casually after users install the current id.
    - Run k6 scenarios A–H on staging and record real numbers. Keep the three 1,000 figures separate.
    - Restrict the Firebase client keys by package name and signing certificate.
    - Do not pin the current shared wildcard certificate.

## Client changes that must not be mistaken for a server fix

Removing an unused path string, obfuscating Dart, or blocking cleartext does not authorize an order or hide the API. The mobile client remains untrusted.
