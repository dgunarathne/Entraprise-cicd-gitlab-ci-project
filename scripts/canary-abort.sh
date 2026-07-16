#!/usr/bin/env bash
# Disables the canary track, leaving the stable track's image untouched —
# this is the canary rollback: 100% of traffic returns to whatever was
# already stable, and the failed candidate image is simply discarded.
# Called automatically by gitlab/rollback/automatic-rollback.yml's
# canary-abort-staging job when canary-analysis.py fails.
#
# Usage: canary-abort.sh <namespace> <release_name>
set -euo pipefail

namespace="$1"
release_name="$2"

helm upgrade "$release_name" "$HELM_CHART_REF" --version "$HELM_CHART_VERSION" \
  --namespace "$namespace" \
  --reuse-values \
  --set canary.enabled=false \
  --set canary.weight=10 \
  --wait --timeout 2m
