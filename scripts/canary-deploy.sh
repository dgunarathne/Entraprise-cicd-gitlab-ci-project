#!/usr/bin/env bash
# Deploys the new image as a canary track at the given initial traffic
# weight, alongside the existing stable track (untouched). See
# helm/sample-service/templates/deployment-canary.yaml and
# ingress-canary.yaml for the mechanism (nginx canary-weight annotation,
# no service mesh required).
#
# Usage: canary-deploy.sh <namespace> <release_name> <initial_weight>
set -euo pipefail

namespace="$1"
release_name="$2"
weight="$3"

if helm status "$release_name" --namespace "$namespace" >/dev/null 2>&1; then
  stable_tag=$(helm get values "$release_name" --namespace "$namespace" -o json | jq -r '.image.tag // empty')
else
  stable_tag=""
fi

helm upgrade --install "$release_name" "$HELM_CHART_REF" --version "$HELM_CHART_VERSION" \
  --namespace "$namespace" --create-namespace \
  -f helm/sample-service/values-staging.yaml \
  --set image.repository="$IMAGE_REPOSITORY" \
  --set image.tag="${stable_tag:-$IMAGE_TAG}" \
  --set externalSecret.irsaRoleArn="$EXTERNAL_SECRETS_ROLE_ARN" \
  --set canary.enabled=true \
  --set canary.imageTag="$IMAGE_TAG" \
  --set canary.weight="$weight" \
  --wait --timeout 5m
