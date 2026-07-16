#!/usr/bin/env bash
# Polls a LitmusChaos ChaosResult until the experiment completes, then
# fails the pipeline job if the verdict isn't Pass — the experiment
# resource name is always "<chaosengine-name>-<experiment-name>".
#
# Usage: wait-for-chaosresult.sh <namespace> <chaosengine-name>
set -euo pipefail

namespace="$1"
chaosengine_name="$2"
result_name="${chaosengine_name}-pod-delete"
if [[ "$chaosengine_name" == *network-latency* ]]; then
  result_name="${chaosengine_name}-pod-network-latency"
fi

echo "Waiting for ChaosResult ${result_name} in ${namespace}..."
for _ in $(seq 1 30); do
  phase=$(kubectl get chaosresult "$result_name" -n "$namespace" -o jsonpath='{.status.experimentStatus.phase}' 2>/dev/null || echo "Pending")
  if [ "$phase" = "Completed" ]; then
    verdict=$(kubectl get chaosresult "$result_name" -n "$namespace" -o jsonpath='{.status.experimentStatus.verdict}')
    echo "Experiment ${result_name} completed with verdict: ${verdict}"
    if [ "$verdict" != "Pass" ]; then
      echo "Chaos experiment did not pass — sample-service failed to stay resilient under this fault." >&2
      exit 1
    fi
    exit 0
  fi
  sleep 10
done

echo "Timed out waiting for ChaosResult ${result_name} to complete." >&2
exit 1
