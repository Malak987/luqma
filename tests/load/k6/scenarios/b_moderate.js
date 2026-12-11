import { assertSafeTarget, assertVuCap, readThresholds } from '../lib/guard.js';
import { customerJourney } from '../lib/journey.js';

const baseUrl = assertSafeTarget();
assertVuCap(100);

export const options = {
  scenarios: {
    moderate: {
      executor: 'ramping-vus',
      startVUs: 0,
      stages: [
        { duration: '2m', target: 25 },
        { duration: '2m', target: 100 },
        { duration: '6m', target: 100 },
      ],
    },
  },
  thresholds: readThresholds(),
};

export default function () {
  customerJourney(baseUrl);
}
