// Single-action arrivals only. 1,000 iterations per minute is not 1,000
// full customer journeys. Use scenarios/h_full_customer_journey.js for that.
import { assertFlag, assertSafeTarget, readThresholds } from '../lib/guard.js';
import { customerJourney } from '../lib/journey.js';

const baseUrl = assertSafeTarget();
assertFlag('LUQMA_AUTHORIZE_HIGH_LOAD');

export const options = {
  scenarios: {
    arrivals: {
      executor: 'constant-arrival-rate',
      rate: 1000,
      timeUnit: '1m',
      duration: '15m',
      preAllocatedVUs: 50,
      maxVUs: 200,
    },
  },
  thresholds: readThresholds(),
};

export default function () {
  customerJourney(baseUrl);
}
