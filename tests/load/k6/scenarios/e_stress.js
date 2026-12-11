import { assertFlag, assertSafeTarget, readThresholds } from '../lib/guard.js';
import { customerJourney } from '../lib/journey.js';

const baseUrl = assertSafeTarget();
assertFlag('LUQMA_AUTHORIZE_STRESS');

const start = Number(__ENV.LUQMA_STRESS_START_PER_MIN || '60');
const step = Number(__ENV.LUQMA_STRESS_STEP_PER_MIN || '60');
const stages = [];
for (let rate = start; rate <= start + step * 8; rate += step) {
  stages.push({ duration: '1m', target: rate });
}

export const options = {
  scenarios: {
    stress: {
      executor: 'ramping-arrival-rate',
      startRate: start,
      timeUnit: '1m',
      preAllocatedVUs: 20,
      maxVUs: Number(__ENV.LUQMA_MAX_VUS || '25'),
      stages: stages,
    },
  },
  thresholds: readThresholds(),
};

export default function () {
  customerJourney(baseUrl);
}
