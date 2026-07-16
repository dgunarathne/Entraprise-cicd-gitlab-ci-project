#!/usr/bin/env bash
# Flips production's router Service to the given slot — this is the
# *entire* cutover: no pods are created, deleted, or restarted, just a
# Service selector change (see helm/sample-service/templates/service.yaml).
# The same script is the rollback mechanism (called with the opposite
# slot) — see gitlab/rollback/automatic-rollback.yml and
# emergency-rollback.yml.
#
# Usage: blue-green-cutover.sh <namespace> <release_name> <target_slot>
set -euo pipefail

namespace="$1"
release_name="$2"
target_slot="$3"

helm upgrade "$release_name" "$HELM_CHART_REF" --version "$HELM_CHART_VERSION" \
  --namespace "$namespace" \
  --reuse-values \
  --set blueGreen.activeSlot="$target_slot" \
  --wait --timeout 2m
