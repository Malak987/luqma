import { assertFlag, assertSafeTarget, assertVuCap, readThresholds } from '../lib/guard.js';
import { customerJourney } from '../lib/journey.js';

const baseUrl = assertSafeTarget();
assertFlag('LUQMA_AUTHORIZE_SOAK');
assertVuCap(25);

export const options = {
  scenarios: {
    soak: {
      executor: 'constant-vus',
      vus: 25,
      duration: '2h',
    },
  },
  thresholds: readThresholds(),
};

export default function () {
  customerJourney(baseUrl);
}
