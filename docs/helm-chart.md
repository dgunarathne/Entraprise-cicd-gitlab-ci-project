# Helm Chart

Template-by-template reference for `helm/sample-service/`. See
`helm/sample-service/README.md` for the values-file-per-environment table
and the verification performed (every strategy rendered and
schema-validated with `kubeconform` against the real Kubernetes API), and
`docs/deployment-strategies.md` for how rolling/blue-green/canary actually
work. This document is the template inventory in depth.

| Template | Kind(s) rendered | Rendered when | Notes |
|---|---|---|---|
| `_helpers.tpl` | — | always (included by others) | Name/label helpers + `sample-service.containers`, the shared container spec every Deployment variant includes via `include ... (dict "root" $ "imageTag" $tag)` — probe/env/resource definitions live in exactly one place |
| `deployment.yaml` | Deployment | `deployment.strategy == "rolling"` | Single Deployment, native `RollingUpdate` |
| `deployment-blue-green.yaml` | Deployment ×2 | `strategy == "blueGreen"` | Loops `["blue", "green"]`, each with its own persisted `imageTag` |
| `deployment-canary.yaml` | Deployment ×1-2 | `strategy == "canary"` | Stable always; canary only when `canary.enabled` |
| `service.yaml` | Service | always | The router/main Service — selector logic varies by strategy (see comments in the file) |
| `service-blue-green.yaml` | Service ×2 | `strategy == "blueGreen"` | Always-addressable per-slot Services, for pre-cutover smoke testing |
| `service-canary.yaml` | Service | `strategy == "canary" && canary.enabled` | Canary-track-only Service |
| `ingress.yaml` | Ingress | `ingress.enabled` | Main Ingress, TLS via cert-manager annotation |
| `ingress-canary.yaml` | Ingress | `strategy == "canary" && canary.enabled` | `nginx.ingress.kubernetes.io/canary-weight` — shares host+path with the main Ingress so nginx splits traffic |
| `configmap.yaml` | ConfigMap | always | Non-secret `APP_*` env vars |
| `secretstore.yaml` | SecretStore (External Secrets Operator CRD) | `externalSecret.enabled` | Points at AWS Secrets Manager, auth via the `external-secrets` ServiceAccount's IRSA role |
| `externalsecret.yaml` | ExternalSecret (ESO CRD) | `externalSecret.enabled` | Materializes the real k8s Secret `_helpers.tpl`'s `envFrom.secretRef` reads |
| `serviceaccount.yaml` | ServiceAccount ×2 | `serviceAccount.create`, `externalSecret.enabled` | The app's own SA (usually no AWS permissions) + the fixed-name `external-secrets` SA (IRSA) |
| `rbac.yaml` | Role, RoleBinding | `rbac.create` | Read-only, scoped to the app's own ConfigMap/Secret by `resourceNames` — nothing broader |
| `hpa.yaml` | HorizontalPodAutoscaler | `autoscaling.enabled` | Targets whichever Deployment is currently live (the active blue-green slot, or the rolling/stable Deployment) |
| `pdb.yaml` | PodDisruptionBudget | `podDisruptionBudget.enabled` | Matches base selector labels across all strategies/tracks |
| `networkpolicy.yaml` | NetworkPolicy | `networkPolicy.enabled` | Ingress only from the ingress-controller and monitoring namespaces; egress only to DNS, the OTel Collector, and this environment's VPC CIDR |
| `servicemonitor.yaml` | ServiceMonitor (Prometheus Operator CRD) | `serviceMonitor.enabled` | Scrapes `/metrics`; relabels the pod's `track`/`slot` labels onto every metric sample — what makes canary analysis possible |
| `cronjob.yaml` | CronJob | `cronJob.enabled` | Nightly `app.jobs.cleanup_stale_items` |
| `job-migration.yaml` | Job | `migrationJob.enabled` (a one-off `--set`, never a normal deploy) | Database migration — see `docs/pipelines/specialty-pipelines.md#database-migration-pipeline` |
| `NOTES.txt` | — | always (post-install output) | Strategy-aware rollout-status/rollback command hints |

## Values file layering

`values.yaml` holds every default shared across environments.
`values-<env>.yaml` overrides only what that environment actually differs
on — replica counts, resource limits, the strategy default, the ingress
host, the VPC CIDR for NetworkPolicy egress. A deploy job always passes
both `values.yaml` (implicit — it's the chart default) plus the
environment file, plus `--set` overrides for the three things that are
never committed to a values file at all: `image.repository`, `image.tag`,
and `externalSecret.irsaRoleArn` (see `helm/sample-service/README.md`'s
"Values files" section for why).
