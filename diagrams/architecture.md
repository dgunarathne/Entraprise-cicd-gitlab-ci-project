# Diagram: Overall Architecture

See [`../docs/folder-structure.md`](../docs/folder-structure.md) for the
narrative. This diagram shows how GitLab CI/CD, Terraform, Helm, and AWS
compose into one platform — no GitOps controller anywhere in the chain.

```mermaid
flowchart TB
    subgraph GL["GitLab.com SaaS"]
        REPO["enterprise-cicd-platform repo"]
        CI["GitLab CI/CD Pipelines\n(gitlab/*)"]
        REG["Container Registry\n(source images before ECR push)"]
    end

    subgraph AWS["AWS Account (single account, 5 environment VPCs)"]
        subgraph TFGLOBAL["terraform/global"]
            OIDC["GitLab OIDC Provider"]
            CIROLES["Per-env CI deploy roles\n+ platform-admin role"]
            ECR["Shared ECR\n(app images + Helm OCI charts)"]
        end

        subgraph ENV["terraform/environments/<dev|qa|uat|staging|prod>"]
            VPC["VPC\n(public/private subnets, NAT, VPC endpoints)"]
            EKS["EKS Cluster"]
            IRSA["IRSA roles\n(External Secrets, EBS CSI)"]
            SM["AWS Secrets Manager"]
        end

        subgraph CLUSTER["Inside each EKS cluster"]
            APP["sample-service\n(Helm-deployed, rolling/blue-green/canary)"]
            ESO["External Secrets Operator"]
            MON["kube-prometheus-stack\nLoki + Promtail, Tempo, OTel Collector"]
            VAULT["HashiCorp Vault"]
            OPA["OPA Gatekeeper"]
            INGRESS["ingress-nginx + cert-manager"]
        end
    end

    REPO -->|triggers| CI
    CI -->|"assume role via OIDC\n(no long-lived AWS keys)"| CIROLES
    CI -->|"docker build + push"| ECR
    CI -->|"helm package + push (OCI)"| ECR
    CI -->|"helm upgrade --install"| APP
    CI -->|"helm upgrade --install\n(platform-bootstrap.yml)"| MON
    CI -->|"helm upgrade --install"| VAULT
    CI -->|"helm upgrade --install"| OPA
    CI -->|"terraform plan/apply"| ENV

    ESO -->|reads| SM
    APP -->|"secrets via ESO"| ESO
    APP -->|"metrics"| MON
    APP -->|"traces (OTLP)"| MON
    OPA -.->|"admission control"| APP

    style GL fill:#4c566a,color:#fff
    style AWS fill:#2e3440,color:#fff
    style CLUSTER fill:#3b4252,color:#fff
```
