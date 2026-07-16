#!/usr/bin/env bash
# Promotes the canary track to stable: the canary's image tag becomes the
# new stable image.tag, and the canary track is disabled (weight reset to
# its default). Called only after canary-analysis.py has passed at 100%
# confidence — see gitlab/deploy/deploy-staging.yml's canary-promote-staging job.
#
# Usage: canary-promote.sh <namespace> <release_name> <new_stable_tag>
set -euo pipefail

namespace="$1"
release_name="$2"
new_stable_tag="$3"

helm upgrade "$release_name" "$HELM_CHART_REF" --version "$HELM_CHART_VERSION" \
  --namespace "$namespace" \
  --reuse-values \
  --set image.tag="$new_stable_tag" \
  --set canary.enabled=false \
  --set canary.weight=10 \
  --wait --timeout 5m
