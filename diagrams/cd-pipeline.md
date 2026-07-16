# Diagram: CD Pipeline (Stages 23-38)

See [`../docs/pipelines/deployment-pipeline.md`](../docs/pipelines/deployment-pipeline.md).

```mermaid
flowchart TD
    ARTIFACT(["Signed image + Helm chart in ECR"]) --> DEV

    subgraph DEV["Development (rolling)"]
        D1["Deploy"] --> D2["Smoke Test"] --> D3["Integration Tests"]
        D3 --> D4["Performance Smoke Test"]
        D2 -.-> D5["DAST\n(OWASP ZAP)"]
    end

    DEV --> QA
    subgraph QA["QA (rolling)"]
        Q1["Deploy"] --> Q2["Regression Tests"]
    end

    QA --> UAT
    subgraph UAT["UAT (rolling)"]
        U1["Deploy\n(auto on release/* push)"] --> U2["Smoke Test"]
        U2 --> U3{"Approval Gate\nProduct Owner"}
    end

    UAT --> STAGING
    subgraph STAGING["Staging (canary)"]
        ST1["Deploy canary @ 10%"] --> ST2["Smoke Test canary track"]
        ST2 --> ST3["Load Testing (k6)"]
        ST2 --> ST4["Chaos Engineering (Litmus)"]
        ST3 --> ST5["Canary Analysis #1"]
        ST4 --> ST5
        ST5 -->|pass| ST6["Ramp to 50%"]
        ST5 -->|fail| ABORT1["Canary Abort\n(automatic rollback)"]
        ST6 --> ST7["Canary Analysis #2"]
        ST7 -->|pass| ST8["Promote to 100% stable"]
        ST7 -->|fail| ABORT2["Canary Abort\n(automatic rollback)"]
    end

    STAGING --> PROD
    subgraph PROD["Production (blue-green)"]
        P1{"Approval Gate\nCAB, 2 approvers"} --> P2["Deploy to idle slot"]
        P2 --> P3["Smoke Test idle slot"]
        P3 --> P4["Cutover\n(flip router Service)"]
        P4 --> P5["Health Validation"]
        P5 --> P6["Rollback Validation\n(verify, don't use)"]
        P5 -->|fail| AUTOROLLBACK["Automatic Rollback\n(flip back to prior slot)"]
    end

    PROD --> DONE(["Notification: success/failure to Slack/Teams/Email"])

    style DEV fill:#5e81ac,color:#fff
    style QA fill:#5e81ac,color:#fff
    style UAT fill:#8fbcbb,color:#000
    style STAGING fill:#d08770,color:#000
    style PROD fill:#bf616a,color:#fff
```
