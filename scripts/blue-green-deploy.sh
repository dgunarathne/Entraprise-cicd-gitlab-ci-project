#!/usr/bin/env bash
# Deploys the new image to production's *idle* slot only — the live slot
# keeps serving traffic on its current image, untouched, for the entire
# duration of this script. See helm/sample-service/README.md's
# "blue-green" section for the full mechanism.
#
# Usage: blue-green-deploy.sh <namespace> <release_name>
# Prints (to stdout, as a dotenv-formatted block — the caller redirects
# this to slot.env, which gitlab/deploy/deploy-prod.yml picks up via
# `artifacts: reports: dotenv:`):
#   IDLE_SLOT=<blue|green>       the slot just deployed to, not yet live
#   PREVIOUS_SLOT=<blue|green>   the slot still live — this is the
#                                rollback target if the idle slot's smoke
#                                test or cutover ever needs to be undone
set -euo pipefail

namespace="$1"
release_name="$2"

if helm status "$release_name" --namespace "$namespace" >/dev/null 2>&1; then
  current_values=$(helm get values "$release_name" --namespace "$namespace" -o json)
  current_active=$(echo "$current_values" | jq -r '.blueGreen.activeSlot // "blue"')
  if [ "$current_active" = "blue" ]; then idle_slot="green"; else idle_slot="blue"; fi
  active_tag=$(echo "$current_values" | jq -r --arg slot "$current_active" '.blueGreen[$slot].imageTag // empty')

  helm upgrade --install "$release_name" "$HELM_CHART_REF" --version "$HELM_CHART_VERSION" \
    --namespace "$namespace" --create-namespace \
    -f helm/sample-service/values-prod.yaml \
    --set image.repository="$IMAGE_REPOSITORY" \
    --set externalSecret.irsaRoleArn="$EXTERNAL_SECRETS_ROLE_ARN" \
    --set blueGreen.activeSlot="$current_active" \
    --set "blueGreen.${current_active}.imageTag=${active_tag:-$IMAGE_TAG}" \
    --set "blueGreen.${idle_slot}.imageTag=$IMAGE_TAG" \
    --wait --timeout 5m
else
  # First-ever install in this environment: no "previous" release to
  # preserve, so both slots start on the same image. blue is active by
  # the chart's own default (helm/sample-service/values.yaml).
  current_active="blue"
  idle_slot="green"

  helm upgrade --install "$release_name" "$HELM_CHART_REF" --version "$HELM_CHART_VERSION" \
    --namespace "$namespace" --create-namespace \
    -f helm/sample-service/values-prod.yaml \
    --set image.repository="$IMAGE_REPOSITORY" \
    --set externalSecret.irsaRoleArn="$EXTERNAL_SECRETS_ROLE_ARN" \
    --set blueGreen.blue.imageTag="$IMAGE_TAG" \
    --set blueGreen.green.imageTag="$IMAGE_TAG" \
    --wait --timeout 5m
fi

echo "IDLE_SLOT=$idle_slot"
echo "PREVIOUS_SLOT=$current_active"
