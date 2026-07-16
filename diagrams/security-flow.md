# Diagram: Security Flow

See [`../docs/security.md`](../docs/security.md) for what each scan checks
and what happens on a finding.

```mermaid
flowchart TD
    MR(["Merge request opened"]) --> PARALLEL

    subgraph PARALLEL["Runs in parallel — scan stage"]
        direction TB
        SD["Secret Detection\nGitLeaks"]
        SAST["SAST\nSemgrep + GitLab SAST + SonarQube"]
        DEP["Dependency Scan\npip-audit + GitLab"]
        LIC["License Scan"]
        IAC["IaC Scan\nCheckov"]
        K8S["K8s Manifest Scan\nKubesec + Kubescape"]
        OPA["OPA Policy Validation\nconftest"]
        RBAC["RBAC Validation"]
    end

    PARALLEL --> BUILD["Docker Build + Push"]
    BUILD --> CONTAINER["Container Scan\nTrivy + Docker Scout"]
    CONTAINER --> SBOM["SBOM Generation\nCycloneDX"]
    SBOM --> SIGN["Image Signing\nCosign (keyless, Sigstore)"]
    SIGN --> GATE{"All checks passed?"}

    GATE -->|no| FAIL(["Pipeline fails\nfindings surface in MR"])
    GATE -->|yes| DEPLOY_DEV["Deploy to Development"]

    DEPLOY_DEV --> DAST["DAST\nOWASP ZAP baseline scan"]
    DAST --> GATE2{"Passed?"}
    GATE2 -->|no| FAIL
    GATE2 -->|yes| CONTINUE(["Continue to QA -> UAT -> Staging -> Production"])

    subgraph LIVE["Live in cluster (continuous, not per-pipeline)"]
        GATEKEEPER["OPA Gatekeeper\nadmission webhook\n(same policies as conftest)"]
        VAULT["Vault\ndynamic secrets, PKI"]
    end

    DEPLOY_DEV -.->|every apply, every environment| GATEKEEPER

    style PARALLEL fill:#bf616a,color:#fff
    style LIVE fill:#4c566a,color:#fff
```
