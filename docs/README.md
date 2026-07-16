# docs/

Deep-dive documentation. Each folder in this repository also has its own
`README.md` covering that folder specifically (`terraform/README.md`,
`helm/sample-service/README.md`, `security/README.md`,
`monitoring/README.md`, `scripts/README.md`, `application/sample-service/README.md`)
— read those for "what does this specific file do." Read the documents
here for the cross-cutting story: how the pieces fit together, and why.

## Start here

1. [`branch-strategy.md`](branch-strategy.md) — developer workflow, merge/release/hotfix
   strategy, branch protection, tag strategy. Read this first; almost
   everything else refers back to it.
2. [`folder-structure.md`](folder-structure.md) — a tour of every folder in the repository.
3. [`pipelines/`](pipelines/) — the 39-stage pipeline, explained stage by stage,
   split into three documents by lifecycle phase.

## Reference

| Document | Covers |
|---|---|
| [`deployment-strategies.md`](deployment-strategies.md) | Rolling, blue-green, and canary — the mechanism, why each environment uses the one it does, and how to override |
| [`rollback-strategy.md`](rollback-strategy.md) | All six rollback types, when each applies, and how to trigger them |
| [`dora-metrics.md`](dora-metrics.md) | The four DORA metrics: exact definitions, PromQL, data flow, performance bands |
| [`approval-gates.md`](approval-gates.md) | Every human approval point in the pipeline, who approves, and how it's configured in GitLab |
| [`security.md`](security.md) | Every security scan, what it catches, and what happens on a finding |
| [`monitoring.md`](monitoring.md) | The observability stack end to end: metrics, logs, traces, alerting |
| [`helm-chart.md`](helm-chart.md) | Every template in `helm/sample-service/`, what it renders, and when |
| [`terraform-modules.md`](terraform-modules.md) | Every Terraform module, its inputs/outputs, and how the roots compose them |

## Diagrams, runbooks, and architecture decisions

Visual counterparts to this documentation live in
[`../diagrams/`](../diagrams/) (Mermaid). Operational procedures live in
[`../runbooks/`](../runbooks/). The *why* behind platform-level choices
(why Terraform doesn't manage cluster add-ons, why blue-green for
Production specifically, why a trunk-adjacent GitFlow variant instead of
pure trunk-based) is recorded as ADRs in [`../architecture/`](../architecture/).
