#!/usr/bin/env bash
# Disaster Recovery (DR_SCOPE=app): re-deploys the last known-good release
# into an already-healthy cluster whose application/namespace was lost.
# "Last known-good" is read from Prometheus directly (queried, not from
# this environment's own Helm release history) since a DR scenario is
# exactly the case where that local history may be exactly what's gone —
# see monitoring/recording-rules/dora-recording-rules.yaml's
# ecp_deployment_info metric, which scripts/dora-exporter.py populates
# with an image_tag label for precisely this purpose.
#
# Usage: dr-restore-app.sh <namespace> <release_name> <environment>
set -euo pipefail

namespace="$1"
release_name="$2"
environment="$3"

prometheus_url="${PROMETHEUS_URL:-http://kube-prometheus-stack-prometheus.monitoring.svc.cluster.local:9090}"

last_good_tag=$(curl -sf "${prometheus_url}/api/v1/query" \
  --data-urlencode "query=max(ecp_deployment_info{environment=\"${environment}\", status=\"success\"}) by (image_tag)" \
  | jq -r '.data.result[-1].metric.image_tag // empty')

if [ -z "$last_good_tag" ]; then
  echo "No prior successful deployment record found for '${environment}' in Prometheus." >&2
  echo "Set DR_FALLBACK_TAG in the pipeline run's variables and re-run with that tag if this persists." >&2
  exit 1
fi

echo "Restoring ${release_name} in ${namespace} to last known-good image tag: ${last_good_tag}"

helm upgrade --install "$release_name" "$HELM_CHART_REF" --version "$HELM_CHART_VERSION" \
  --namespace "$namespace" --create-namespace \
  -f "helm/sample-service/values-${environment}.yaml" \
  --set image.repository="$IMAGE_REPOSITORY" \
  --set image.tag="$last_good_tag" \
  --set externalSecret.irsaRoleArn="$EXTERNAL_SECRETS_ROLE_ARN" \
  --wait --timeout 10m
