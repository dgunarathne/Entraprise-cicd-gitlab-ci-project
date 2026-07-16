#!/usr/bin/env bash
# Proves the blue-green rollback path is viable without using it: confirms
# the non-active slot's Deployment is healthy and its dedicated Service
# resolves and responds — see
# helm/sample-service/templates/service-blue-green.yaml. Never flips
# traffic; this is Stage 38 (Rollback Validation), not a rollback.
#
# Usage: verify-rollback-path.sh <namespace> <release_name>
set -euo pipefail

namespace="$1"
release_name="$2"

current_values=$(helm get values "$release_name" --namespace "$namespace" -o json)
active_slot=$(echo "$current_values" | jq -r '.blueGreen.activeSlot')
if [ "$active_slot" = "blue" ]; then previous_slot="green"; else previous_slot="blue"; fi

echo "Verifying rollback target slot: ${previous_slot}"
kubectl rollout status "deployment/${release_name}-${previous_slot}" --namespace "$namespace" --timeout=60s

pod_name="rollback-path-check-$(date +%s)"
kubectl run "$pod_name" --rm -i --restart=Never --namespace "$namespace" \
  --image=curlimages/curl:8.10.1 --command -- \
  curl -sf "http://${release_name}-${previous_slot}.${namespace}.svc.cluster.local/readyz"

echo "Rollback path verified: ${previous_slot} slot is healthy and ready to receive traffic if ever needed."
