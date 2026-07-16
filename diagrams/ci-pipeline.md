# Diagram: CI Pipeline (Stages 1-22)

See [`../docs/pipelines/ci-pipeline.md`](../docs/pipelines/ci-pipeline.md)
for the full stage-by-stage table.

```mermaid
flowchart TD
    START(["MR opened / push to develop, main, release/*, hotfix/*"]) --> VALIDATE

    subgraph VALIDATE["validate stage"]
        direction LR
        V1["Repository Checkout"] --> V2["Branch Validation"]
        V2 --> V3["Commit Message Validation"]
        V3 --> V4["YAML Validation"]
        V4 --> V5["Dockerfile Lint"]
        V5 --> V6["Helm Lint"]
        V6 --> V7["Terraform Validate/Fmt/Plan\n(only if terraform/** changed)"]
    end

    VALIDATE --> TESTBUILD

    subgraph TESTBUILD["test + build stages"]
        direction LR
        T1["Unit Tests + Coverage"] --> B1["Resolve Build Metadata\n(immutable IMAGE_TAG)"]
        B1 --> B2["Docker Build + Push to ECR"]
        B2 --> B3["Helm Package + Push (OCI)"]
    end

    TESTBUILD --> SCAN

    subgraph SCAN["scan stage (parallel)"]
        direction LR
        S1["Secret Detection\nGitLeaks"]
        S2["SAST\nSemgrep + GitLab SAST + SonarQube"]
        S3["Dependency Scan\npip-audit + GitLab"]
        S4["License Scan"]
        S5["Container Scan\nTrivy + Docker Scout"]
        S6["SBOM Generation\nCycloneDX"]
        S7["IaC Scan\nCheckov"]
        S8["K8s Manifest Scan\nKubesec + Kubescape"]
        S9["OPA Policy Validation\nconftest"]
        S10["RBAC Validation"]
    end

    SCAN --> SIGN["Image Signing\nCosign (keyless, Sigstore)"]
    SIGN --> READY(["Artifact ready:\nsigned image + SBOM + Helm chart in ECR"])

    style VALIDATE fill:#4c566a,color:#fff
    style TESTBUILD fill:#5e81ac,color:#fff
    style SCAN fill:#bf616a,color:#fff
```
