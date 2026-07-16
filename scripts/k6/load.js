// Stage 33: Load Testing. Exercises the full CRUD surface at realistic
// concurrency (50 VUs, 5m — see gitlab/deploy/deploy-staging.yml's
// K6_VUS/K6_DURATION) against Staging, where the canary mechanism is
// actively splitting traffic — this deliberately runs against the main
// Ingress host (not the canary-track Service directly) so the load test
// exercises the real weighted-routing path a Staging user would hit.
import http from "k6/http";
import { check, sleep } from "k6";

const TARGET_URL = __ENV.TARGET_URL;

export const options = {
  stages: [
    { duration: "1m", target: 50 },
    { duration: "3m", target: 50 },
    { duration: "1m", target: 0 },
  ],
  thresholds: {
    http_req_duration: ["p(95)<500", "p(99)<1000"],
    http_req_failed: ["rate<0.01"],
  },
};

export default function () {
  const listRes = http.get(`${TARGET_URL}/api/v1/items`);
  check(listRes, { "list items is 200": (r) => r.status === 200 });

  const createRes = http.post(
    `${TARGET_URL}/api/v1/items`,
    JSON.stringify({ name: `k6-load-${__VU}-${__ITER}`, description: "load test item" }),
    { headers: { "Content-Type": "application/json" } }
  );
  check(createRes, { "create item is 201": (r) => r.status === 201 });

  if (createRes.status === 201) {
    const itemId = JSON.parse(createRes.body).id;
    const getRes = http.get(`${TARGET_URL}/api/v1/items/${itemId}`);
    check(getRes, { "get item is 200": (r) => r.status === 200 });

    const deleteRes = http.del(`${TARGET_URL}/api/v1/items/${itemId}`);
    check(deleteRes, { "delete item is 204": (r) => r.status === 204 });
  }

  sleep(1);
}
