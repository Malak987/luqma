// 1,000 newly started full customer journeys per minute.
// This is not scenario C. Scenario C starts 1,000 single actions per minute.
// This file was not run against production. A loopback sequence check is not
// a capacity result.

import { assertFlag, assertSafeTarget, assertVuCap, readThresholds } from '../lib/guard.js';
import { fullCustomerJourney } from '../lib/journey.js';

const baseUrl = assertSafeTarget();
assertFlag('LUQMA_AUTHORIZE_HIGH_LOAD');
assertFlag('LUQMA_AUTHORIZE_FULL_JOURNEY');
// Think time makes a journey last tens of seconds, so overlapping journeys
// need hundreds of VUs. 800 is the script ceiling, not a measured capacity.
assertVuCap(800);

export const options = {
  scenarios: {
    fullCustomerJourneys: {
      executor: 'constant-arrival-rate',
      rate: 1000,
      timeUnit: '1m',
      duration: '15m',
      preAllocatedVUs: 200,
      maxVUs: 800,
    },
  },
  // k6 also records http_reqs, http_req_duration, http_req_failed, vus,
  // and dropped_iterations. Those are measurements, not a pass of capacity.
  thresholds: readThresholds(),
};

export default function () {
  fullCustomerJourney(baseUrl);
}
