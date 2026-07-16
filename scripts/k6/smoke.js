// Stage 26: Performance Smoke Test. Light load (5 VUs, 1m — see
// gitlab/deploy/deploy-dev.yml's K6_VUS/K6_DURATION) against the read
// endpoints only — this runs on every develop-branch pipeline, so it must
// stay cheap. Real load characterization happens in load.js against
// Staging.
import http from "k6/http";
import { check, sleep } from "k6";

const TARGET_URL = __ENV.TARGET_URL;

export const options = {
  thresholds: {
    http_req_duration: ["p(95)<500"],
    http_req_failed: ["rate<0.01"],
  },
};

export default function () {
  const healthRes = http.get(`${TARGET_URL}/healthz`);
  check(healthRes, { "healthz is 200": (r) => r.status === 200 });

  const listRes = http.get(`${TARGET_URL}/api/v1/items`);
  check(listRes, { "list items is 200": (r) => r.status === 200 });

  sleep(1);
}
