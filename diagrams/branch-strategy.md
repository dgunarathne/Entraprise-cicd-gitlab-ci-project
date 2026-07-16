# Diagram: Branch Strategy

See [`docs/branch-strategy.md`](../docs/branch-strategy.md) for the full
written strategy. This diagram shows the commit/branch topology described
there.

```mermaid
gitGraph
   commit id: "init"
   branch develop
   checkout develop
   commit id: "d1"
   branch feature/JIRA-1234-add-refund-api
   checkout feature/JIRA-1234-add-refund-api
   commit id: "feat: refund api"
   commit id: "test: refund api tests"
   checkout develop
   merge feature/JIRA-1234-add-refund-api tag: "squash"
   commit id: "d2"
   branch release/1.4
   checkout release/1.4
   commit id: "fix: uat feedback"
   checkout develop
   merge release/1.4 tag: "back-merge"
   checkout release/1.4
   commit id: "fix: staging feedback"
   checkout main
   merge release/1.4 tag: "v1.4.0"
   checkout develop
   merge main
   checkout main
   branch hotfix/JIRA-5678-fix-auth-bypass
   checkout hotfix/JIRA-5678-fix-auth-bypass
   commit id: "fix: auth bypass"
   checkout main
   merge hotfix/JIRA-5678-fix-auth-bypass tag: "v1.4.1"
   checkout develop
   merge main
```

## Branch → environment mapping

```mermaid
flowchart LR
    FB["feature/*, bugfix/*"] -->|"on push"| FEAT["Feature env\n(ephemeral, per-branch)"]
    DEV_BRANCH["develop"] -->|"on push, auto"| DEV["Development"]
    DEV -->|"smoke test pass"| QA["QA"]
    REL["release/*"] -->|"on push, auto"| UAT["UAT"]
    UAT -->|"Product Owner approval"| STG["Staging"]
    STG -->|"CAB approval x2"| MAIN_TAG["main (tagged vX.Y.Z)"]
    MAIN_TAG -->|"auto, signed image only"| PROD["Production"]
    HOTFIX["hotfix/*"] -->|"fast-track"| STG
    HOTFIX -.->|"emergency bypass, 1 approver"| PROD

    style FEAT fill:#4c566a,color:#fff
    style DEV fill:#5e81ac,color:#fff
    style QA fill:#5e81ac,color:#fff
    style UAT fill:#8fbcbb,color:#000
    style STG fill:#d08770,color:#000
    style PROD fill:#bf616a,color:#fff
```

## Merge direction summary

```mermaid
flowchart TD
    feature["feature/*, bugfix/*"] -- "squash merge" --> develop
    release["release/*"] -- "merge commit" --> main
    release -- "back-merge, merge commit" --> develop
    hotfix["hotfix/*"] -- "merge commit" --> main
    hotfix -- "back-merge, merge commit" --> develop
    main -- "tag vMAJOR.MINOR.PATCH" --> tag(("Git tag\n= image tag"))
```
