#!/usr/bin/env bash
# Image Rollback: re-deploys a prior immutable tag while keeping the
# current chart/values — the distinction from rollback-helm.sh, which
# reverts chart+values+image together as one unit. Use this when the
# infrastructure/chart is healthy and only the application image is bad.
#
# Usage: rollback-image.sh <namespace> <release_name> <environment> <rollback_tag>
set -euo pipefail

namespace="$1"
release_name="$2"
environment="$3"
rollback_tag="$4"

helm upgrade "$release_name" "$HELM_CHART_REF" --version "$HELM_CHART_VERSION" \
  --namespace "$namespace" \
  -f "helm/sample-service/values-${environment}.yaml" \
  --set image.repository="$IMAGE_REPOSITORY" \
  --set image.tag="$rollback_tag" \
  --set externalSecret.irsaRoleArn="$EXTERNAL_SECRETS_ROLE_ARN" \
  --wait --timeout 5m
