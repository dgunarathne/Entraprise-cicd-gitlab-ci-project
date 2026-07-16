# Runbook: Rollback

Exact steps for each rollback type. Read `docs/rollback-strategy.md` first
if you haven't already decided *which* type you need — this runbook
assumes you have.

## Before any manual rollback

Confirm you're looking at the right environment and the right prior
state:

```bash
export NAMESPACE=<development|qa|uat|staging|production>
helm history sample-service -n "$NAMESPACE" --max 10
```

Note the revision number you're rolling back to (for Helm Rollback) or the
prior image tag (for Image Rollback — check `IMAGE` column via
`kubectl get deployment sample-service -n "$NAMESPACE" -o jsonpath='{.spec.template.spec.containers[0].image}'`
against a known-good deploy in GitLab's Environment history).

## Manual Rollback / Helm Rollback

1. In GitLab: CI/CD → Pipelines → **Run pipeline**.
2. Set variables:
   - `ROLLBACK_ENVIRONMENT` = the target environment
   - `ROLLBACK_TYPE` = `helm` (omit entirely for a plain Manual Rollback —
     both use the same script, `helm-rollback.yml` just also requires
     `ROLLBACK_TYPE=helm` to appear as a distinct job)
   - `ROLLBACK_REVISION` = the revision number from `helm history`
     (optional — omit to just go back one revision)
3. Run the pipeline. Only the job matching your `ROLLBACK_ENVIRONMENT`
   (and `ROLLBACK_TYPE`, if set) will be runnable — click it manually.
4. Watch the job log for `helm rollback` output and the `helm history`
   tail it prints at the end — confirm the new top revision matches what
   you expected.
5. Run a smoke test against the environment if the automated post-job
   verification doesn't cover it:
   `python3 scripts/smoke-test.py <environment-url>`

## Image Rollback

Same "Run pipeline" flow as above, with:
- `ROLLBACK_TYPE` = `image`
- `ROLLBACK_IMAGE_TAG` = the prior immutable tag to redeploy (find it via
  `kubectl get deployment` as above, or the environment's GitLab
  Environment page)

This keeps the current chart/values and only reverts the image — use this
instead of Helm Rollback when you know a values/chart change since the
last good deploy should be *kept*.

## Emergency Rollback (Production, SEV-1 only)

1. "Run pipeline" with `ROLLBACK_ENVIRONMENT=prod`,
   `ROLLBACK_TYPE=emergency`, `ROLLBACK_TARGET_SLOT` set to whichever
   slot was live before this deploy (check
   `helm get values sample-service -n production -o json | jq
   '.blueGreen.activeSlot'` from before the bad deploy, or ask whoever ran
   it).
2. This requires only 1 approver (the `production-emergency` Protected
   Environment) — get it approved and merged fast; this path exists
   specifically so you don't wait on a second approver during a SEV-1.
3. The job pages `#platform-incidents` automatically, before and after
   the cutover — you don't need to post manually, but keep narrating in
   the channel per `incident-response.md`.
4. Once stable, follow up with a normal Manual/Helm Rollback if the
   emergency cutover only got you back to a *safe* state, not the
   *correct* one (e.g. you cut back to an older release than the last
   known-good one).

## Database Rollback

**Read `docs/rollback-strategy.md`'s Database Rollback section fully
before running this** — it can discard data. Only proceed if you've
confirmed the migration itself (not the application code) is the problem.

1. "Run pipeline" with `ROLLBACK_ENVIRONMENT`, `ROLLBACK_TYPE=database`,
   and `CONFIRM_DATA_LOSS=yes` — the job refuses to run without the last
   variable set explicitly.
2. Watch the migration Job's logs
   (`kubectl logs job/sample-service-migrate-rollback-<pipeline-id> -n
   <namespace>`) for the Alembic `downgrade` output.
3. Verify application functionality that depends on the rolled-back
   schema change specifically, not just a generic smoke test.

## Verifying any rollback worked

Regardless of type, confirm:

```bash
python3 scripts/health-check.py \
  --target-url <environment-url> \
  --prometheus-url <prometheus-url> \
  --namespace <namespace> \
  --duration-seconds 120
```

This is the same check Stage 37 (Health Validation) runs — it polls for a
sustained period rather than a single request, which is what catches a
rollback that looks fine for the first few seconds but isn't actually
stable.
