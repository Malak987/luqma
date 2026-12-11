import { assertFlag, assertSafeTarget, assertVuCap, readThresholds } from '../lib/guard.js';
import { customerJourney } from '../lib/journey.js';

const baseUrl = assertSafeTarget();
assertFlag('LUQMA_AUTHORIZE_HIGH_LOAD');
assertVuCap(1000);

export const options = {
  scenarios: {
    highConcurrency: {
      executor: 'ramping-vus',
      startVUs: 0,
      stages: [
        { duration: '3m', target: 100 },
        { duration: '3m', target: 250 },
        { duration: '3m', target: 500 },
        { duration: '3m', target: 1000 },
        { duration: '3m', target: 1000 },
      ],
    },
  },
  thresholds: readThresholds(),
};

export default function () {
  customerJourney(baseUrl);
}
