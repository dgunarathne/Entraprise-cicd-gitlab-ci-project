#!/usr/bin/env bash
# Prints a small Helm values overlay for one ephemeral feature environment
# to stdout — gitlab/deploy/feature.yml layers this on top of
# helm/sample-service/values-feature.yaml (`-f values-feature.yaml -f
# feature-values.yaml`), since the ingress host is the one thing that must
# be unique per branch and can't be a static value in a committed file.
#
# Usage: render-feature-values.sh <branch-slug>
set -euo pipefail

branch_slug="$1"

cat <<EOF
ingress:
  host: sample-service.feature-${branch_slug}.dev.enterprise-cicd-platform.example.com
EOF
