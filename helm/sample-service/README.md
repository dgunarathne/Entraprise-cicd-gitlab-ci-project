# helm/sample-service

One Helm chart, deployed with `helm upgrade --install` from GitLab CI/CD —
no ArgoCD, no GitOps controller — into six environments via six values
files. Every deployment strategy (rolling, blue-green, canary) is a
rendering mode of this same chart, selected by `deployment.strategy`; there
is no separate chart per strategy.

## Values files

| File | Environment | Namespace | Strategy |
|---|---|---|---|
| `values-feature.yaml` | Feature (ephemeral) | `feature-<slug>` | rolling |
| `values-dev.yaml` | Development | `development` | rolling |
| `values-qa.yaml` | QA | `qa` | rolling |
| `values-uat.yaml` | UAT | `uat` | rolling |
| `values-staging.yaml` | Staging | `staging` | canary |
| `values-prod.yaml` | Production | `production` | blue-green |

`values.yaml` holds every default shared across environments; each
`values-<env>.yaml` overrides only what that environment actually differs
on (see the comments at the top of each file for the reasoning behind its
strategy choice). `image.repository`, `image.tag`, and
`externalSecret.irsaRoleArn` are never set in a committed values file —
they're supplied at deploy time via `--set` from `terraform output` and the
CI pipeline's own build (see `gitlab/deploy/`, delivered separately), so a
values file is never a source of a stale image tag.

## How the three deployment strategies work

Full rationale in `docs/deployment-strategies.md` (delivered with `docs/`).
Summary of what's actually in this chart:

- **Rolling** (`templates/deployment.yaml`): a single Deployment, native
  Kubernetes `RollingUpdate`. The default for every pre-production
  environment.
- **Blue-green** (`templates/deployment-blue-green.yaml` +
  `templates/service-blue-green.yaml`): two independent Deployments,
  `<release>-blue` and `<release>-green`, each with its own persisted image
  tag (`blueGreen.blue.imageTag` / `blueGreen.green.imageTag`). A deploy
  updates only the *idle* slot's tag; the router Service
  (`templates/service.yaml`) selects pods by `slot: {{ blueGreen.activeSlot
  }}`. Cutover and rollback are both just flipping `blueGreen.activeSlot`
  and re-running `helm upgrade` — no pod is ever deleted or restarted by a
  cutover. Two always-addressable per-slot Services
  (`<release>-blue`/`<release>-green`) exist regardless of which is active,
  so the idle slot can be smoke-tested before it takes traffic.
- **Canary** (`templates/deployment-canary.yaml` +
  `templates/ingress-canary.yaml`): a `stable` Deployment (current
  production image) and, when `canary.enabled: true`, a second `canary`
  Deployment running `canary.imageTag`. A second Ingress annotated
  `nginx.ingress.kubernetes.io/canary-weight: {{ canary.weight }}` shares
  the stable Ingress's host+path, so nginx splits live traffic between the
  two Deployments by weight — no service mesh required. The pipeline ramps
  `canary.weight` by re-running `helm upgrade` with an increasing value.

All three are exercised and schema-validated (`helm template` +
`kubeconform` against the Kubernetes 1.31 API) as part of building this
chart — see the verification commands below.

## Verification

```bash
helm lint . --strict -f values-<env>.yaml \
  --set image.repository=<ecr-url> --set image.tag=<tag> \
  --set externalSecret.irsaRoleArn=<role-arn>

helm template test-release . -f values-<env>.yaml \
  --set image.repository=<ecr-url> --set image.tag=<tag> \
  --set externalSecret.irsaRoleArn=<role-arn> \
  --namespace <env> | kubeconform -strict \
  -skip ExternalSecret,SecretStore,ServiceMonitor \
  -kubernetes-version 1.31.0
```

(`ExternalSecret`/`SecretStore`/`ServiceMonitor` are CRDs from External
Secrets Operator and the Prometheus Operator, not part of the core
Kubernetes API kubeconform ships schemas for — `-skip` is correct here, not
a workaround for a real problem.)

## Template inventory

| Template | Renders |
|---|---|
| `deployment.yaml` | Rolling strategy's single Deployment |
| `deployment-blue-green.yaml` | Blue-green's two Deployments |
| `deployment-canary.yaml` | Canary's stable + optional canary Deployment |
| `service.yaml` | The router/main Service (behavior varies by strategy — see comments in the file) |
| `service-blue-green.yaml` | Blue-green's two always-addressable per-slot Services |
| `service-canary.yaml` | Canary's canary-track Service |
| `ingress.yaml` / `ingress-canary.yaml` | Main Ingress / nginx-canary-weighted Ingress |
| `configmap.yaml` | Non-secret app config (`APP_*` env vars) |
| `secretstore.yaml` / `externalsecret.yaml` | External Secrets Operator resources syncing AWS Secrets Manager into a real k8s Secret |
| `serviceaccount.yaml` | The app's own ServiceAccount + the `external-secrets` ServiceAccount (IRSA) |
| `rbac.yaml` | Role/RoleBinding scoping the app's own ServiceAccount to read-only access to its own ConfigMap/Secret |
| `hpa.yaml` | HorizontalPodAutoscaler, targeting whichever Deployment is currently live |
| `pdb.yaml` | PodDisruptionBudget |
| `networkpolicy.yaml` | Default-deny-style NetworkPolicy: ingress only from the ingress controller and monitoring namespaces, egress only to DNS, the OTel Collector, and this environment's VPC CIDR |
| `servicemonitor.yaml` | Prometheus Operator scrape config for `/metrics` |
| `cronjob.yaml` | Nightly stale-data cleanup (`app.jobs.cleanup_stale_items`) |
| `job-migration.yaml` | One-off database migration Job, rendered only when `migrationJob.enabled=true` — see `docs/rollback-strategy.md` and `gitlab/deploy/db-migration-pipeline.yml` |
| `_helpers.tpl` | Name/label helpers + the shared container spec every Deployment variant includes, so probe/env/resource definitions live in exactly one place |
