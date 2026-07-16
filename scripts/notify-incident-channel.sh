#!/usr/bin/env bash
# Posts an urgent message to the incident Slack channel, bypassing the
# normal grouped notification jobs in gitlab/notifications/ — used only by
# gitlab/rollback/emergency-rollback.yml, where every second before
# responders are aware matters more than message formatting consistency.
#
# Usage: notify-incident-channel.sh "<message>"
set -euo pipefail

message="$1"

curl -sf -X POST "${SLACK_WEBHOOK_URL}" \
  -H 'Content-Type: application/json' \
  -d "{\"channel\": \"#platform-incidents\", \"text\": \":rotating_light: ${message}\"}"
