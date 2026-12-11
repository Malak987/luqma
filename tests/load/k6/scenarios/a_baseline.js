import { assertSafeTarget, assertVuCap, readThresholds } from '../lib/guard.js';
import { customerJourney } from '../lib/journey.js';

const baseUrl = assertSafeTarget();
assertVuCap(10);

export const options = {
  scenarios: {
    baseline: {
      executor: 'constant-vus',
      vus: 10,
      duration: '5m',
    },
  },
  thresholds: readThresholds(),
};

export default function () {
  customerJourney(baseUrl);
}
