#!/usr/bin/env bash
# Reverts an entire Helm release (chart, values, and image together) to a
# prior revision. Used by automatic-rollback (dev/qa/uat), manual-rollback,
# and helm-rollback — see gitlab/rollback/.
#
# Usage: rollback-helm.sh <namespace> <release_name> [revision]
# If <revision> is omitted, rolls back one revision (Helm's default).
set -euo pipefail

namespace="$1"
release_name="$2"
revision="${3:-}"

if [ -n "$revision" ]; then
  helm rollback "$release_name" "$revision" --namespace "$namespace" --wait --timeout 5m
else
  helm rollback "$release_name" --namespace "$namespace" --wait --timeout 5m
fi

helm history "$release_name" --namespace "$namespace" --max 5
