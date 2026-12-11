import { assertFlag, assertSafeTarget, assertVuCap, readThresholds } from '../lib/guard.js';
import { customerJourney } from '../lib/journey.js';

const baseUrl = assertSafeTarget();
assertFlag('LUQMA_AUTHORIZE_HIGH_LOAD');
assertVuCap(200);

export const options = {
  scenarios: {
    spike: {
      executor: 'ramping-vus',
      startVUs: 0,
      stages: [
        { duration: '1m', target: 10 },
        { duration: '30s', target: 200 },
        { duration: '2m', target: 200 },
        { duration: '1m', target: 10 },
        { duration: '2m', target: 10 },
      ],
    },
  },
  thresholds: readThresholds(),
};

export default function () {
  customerJourney(baseUrl);
}
