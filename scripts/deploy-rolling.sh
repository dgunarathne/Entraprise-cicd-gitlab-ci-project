#!/usr/bin/env bash
# Rolling deployment — dev/qa/uat. `--atomic` makes Helm itself roll back
# to the prior release revision if the rollout doesn't reach Ready within
# --timeout, which is the "Automatic Rollback" mechanism for these three
# environments (see gitlab/rollback/automatic-rollback.yml's dev/qa/uat
# jobs, which handle the *separate* case of the deploy succeeding but a
# later smoke-test/regression job failing).
#
# Usage: deploy-rolling.sh <namespace> <release_name> <environment>
# Requires (exported by gitlab/deploy/deploy-base.yml and
# gitlab/ci/docker-build.yml's dotenv artifact): HELM_CHART_REF,
# HELM_CHART_VERSION, IMAGE_REPOSITORY, IMAGE_TAG, EXTERNAL_SECRETS_ROLE_ARN
set -euo pipefail

namespace="$1"
release_name="$2"
environment="$3"

helm upgrade --install "$release_name" "$HELM_CHART_REF" --version "$HELM_CHART_VERSION" \
  --namespace "$namespace" --create-namespace \
  -f "helm/sample-service/values-${environment}.yaml" \
  --set image.repository="$IMAGE_REPOSITORY" \
  --set image.tag="$IMAGE_TAG" \
  --set externalSecret.irsaRoleArn="$EXTERNAL_SECRETS_ROLE_ARN" \
  --atomic --wait --timeout 5m
