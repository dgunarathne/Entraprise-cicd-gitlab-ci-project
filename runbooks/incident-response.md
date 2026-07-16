# Runbook: Incident Response

General triage flow for any alert reaching `#platform-incidents` (see
`monitoring/alerts/alertmanager-config.yaml`'s routing). Read this first;
it hands off to `rollback-runbook.md` or `disaster-recovery.md` once
you've identified which situation you're actually in.

## 1. Acknowledge and orient (target: under 5 minutes)

1. Acknowledge the page. Post in `#platform-incidents`: environment,
   alert name, your name, "investigating."
2. Open the alert in Alertmanager and follow its `runbook_url` annotation
   if it has one (see `monitoring/alerts/application-alerts.yaml`).
3. Open the environment's Grafana dashboard
   (`monitoring/dashboards/application-overview.json`) filtered to the
   affected `environment`. Check: error ratio, p99 latency, pod restart
   count, HPA state — in that order, since they're ordered from "what's
   user-visible" to "what's the likely cause."
4. Check recent deployments: `helm history sample-service -n <namespace>`
   or the environment's GitLab environment page
   (Deployments → Environments → `<environment>`). If a deploy landed in
   the last hour, that's the first suspect.

## 2. Classify severity

| Severity | Definition | Response |
|---|---|---|
| SEV-1 | Production down or severely degraded for real users | Page immediately if not already paged. Consider Emergency Rollback (`rollback-runbook.md#emergency-rollback`) without waiting for full root-cause understanding. |
| SEV-2 | Production degraded but functional, or any non-prod environment down | Standard rollback process. No need for the emergency (1-approver) path. |
| SEV-3 | Alert fired but no user-visible impact confirmed (e.g. `PodsUnschedulable` with autoscaler already compensating) | Investigate on a normal timeline; no rollback needed unless investigation finds otherwise. |

## 3. Decide: rollback, forward-fix, or wait

- **A recent deploy correlates with the alert** → rollback. Go to
  `rollback-runbook.md` and pick the type matching what's actually wrong
  (image vs. chart/values vs. database vs. "just go back").
- **No recent deploy, but a dependency is degraded** (RDS, an upstream
  API, AWS itself) → this may not be fixable by rollback at all. Check
  `monitoring/alerts/infrastructure-alerts.yaml`'s
  `ExternalSecretSyncFailing`/`VaultSealed`/`CertificateExpiringSoon`
  first — several infra issues have their own direct fix (see
  `vault-unseal.md` for the Vault case) rather than needing an app
  rollback.
- **The cluster or namespace itself appears gone** (not just unhealthy —
  actually unreachable, or resources missing that `kubectl get` can't
  find at all) → this is `disaster-recovery.md`, not a rollback.

## 4. During the incident

- Keep `#platform-incidents` updated at least every 15 minutes even if
  the update is "still investigating."
- Every rollback/mitigation action fires its own notification
  (`gitlab/notifications/notifications.yml`) — don't duplicate that
  manually, but do narrate *why* you took the action in the channel.
- Don't run `database-rollback` without reading `rollback-strategy.md`'s
  warning about data loss first, even under time pressure — it requires
  `CONFIRM_DATA_LOSS=yes` for exactly this reason.

## 5. After resolution

1. Confirm `prod-health-validation` (or the equivalent for the affected
   environment) is green before declaring the incident over.
2. Open a GitLab issue labeled `incident` with `severity::<sev>` and
   `environment::<env>` labels — this is what
   `scripts/dora-exporter.py` reads to compute Mean Time To Recovery
   (`docs/dora-metrics.md`). Set `created_at` to when the alert first
   fired (not when you started investigating) and close it when service
   was actually restored.
3. Schedule a post-incident review if SEV-1 or SEV-2.
