#!/usr/bin/env bash
# Increases the canary track's traffic weight — nothing else changes.
# Usage: canary-ramp.sh <namespace> <release_name> <new_weight>
set -euo pipefail

namespace="$1"
release_name="$2"
weight="$3"

helm upgrade "$release_name" "$HELM_CHART_REF" --version "$HELM_CHART_VERSION" \
  --namespace "$namespace" \
  --reuse-values \
  --set canary.weight="$weight" \
  --wait --timeout 2m
