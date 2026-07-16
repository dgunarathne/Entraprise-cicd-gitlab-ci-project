# Diagram: Promotion Flow

How one immutable artifact moves through environments — the same image
digest and Helm chart version travel end to end; nothing is rebuilt
per-environment. See
[`../docs/branch-strategy.md#tag-strategy`](../docs/branch-strategy.md#tag-strategy).

```mermaid
sequenceDiagram
    participant Dev as develop branch
    participant Rel as release/* branch
    participant Main as main (tagged)
    participant ECR as ECR (image + Helm chart)
    participant D as Development
    participant Q as QA
    participant Ua as UAT
    participant S as Staging
    participant Pr as Production

    Dev->>ECR: build, scan, sign, push (tag: develop-<sha>)
    ECR->>D: helm upgrade --install
    D->>D: smoke + integration + perf + DAST
    ECR->>Q: helm upgrade --install (same image)
    Q->>Q: regression tests

    Note over Rel: release/* cut from develop
    Rel->>ECR: build, scan, sign, push (tag: release-<sha>)
    ECR->>Ua: helm upgrade --install
    Ua->>Ua: smoke test, Product Owner approval

    ECR->>S: helm upgrade --install (canary 10% -> 50% -> 100%)
    S->>S: load test, chaos engineering, canary analysis

    Note over Main: release/* merged to main -> tag vX.Y.Z created
    Main->>ECR: re-tag existing image as vX.Y.Z\n(no rebuild)
    ECR->>Pr: helm upgrade --install (CAB approval, blue-green)
    Pr->>Pr: health validation, rollback validation
```

## The invariant this preserves

Every arrow into an environment above deploys the exact same image
digest that was built once, on `develop` or `release/*`, and scanned +
signed exactly once. Production's tag (`vX.Y.Z`) is a re-tag of that same
digest, not a new build (`gitlab/release/release-pipeline.yml`'s
`retag-release-image` job) — so "what passed every gate on the way to
Production" and "what Production actually runs" are provably the same
bytes, not just the same source code rebuilt twice.
