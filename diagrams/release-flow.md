# Diagram: Release Flow

See [`../docs/branch-strategy.md#release-strategy`](../docs/branch-strategy.md#release-strategy)
and [`../gitlab/release/release-pipeline.yml`](../gitlab/release/release-pipeline.yml).

```mermaid
flowchart LR
    A["release/1.4 cut from develop"] --> B["Auto-deploy to UAT\non every push"]
    B --> C{"Product Owner\napproval"}
    C -->|approved| D["Auto-deploy to Staging\n(canary)"]
    D --> E["Load test + chaos engineering\n+ canary analysis"]
    E --> F{"CAB approval\n(2 approvers)"}
    F -->|approved| G["Merge release/1.4 -> main\n(merge commit, no squash)"]
    G --> H["determine-version\n(bump minor for release, patch for hotfix)"]
    H --> I["retag-release-image\n(re-tag existing digest, no rebuild)"]
    I --> J["generate-release-notes\n(git log since last tag)"]
    J --> K["create-release-tag\nvX.Y.Z, protected tag pattern v*"]
    K --> L["Production deploy triggers\n(tag push, blue-green)"]
    G --> M["Back-merge main -> develop\n(merge commit)"]

    style C fill:#d08770,color:#000
    style F fill:#bf616a,color:#fff
    style K fill:#a3be8c,color:#000
```
