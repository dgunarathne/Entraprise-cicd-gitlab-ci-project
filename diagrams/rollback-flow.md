# Diagram: Rollback Flow

See [`../docs/rollback-strategy.md`](../docs/rollback-strategy.md) for the
full decision guide this flow implements.

```mermaid
flowchart TD
    TRIGGER{"What triggered this?"}

    TRIGGER -->|"Verification job failed"| AUTO["Automatic Rollback\n(rules: when: on_failure)"]
    TRIGGER -->|"Human decision"| MANUAL_Q{"What's actually wrong?"}

    AUTO --> AUTO_ENV{"Which environment?"}
    AUTO_ENV -->|dev/qa/uat| AUTO_HELM["helm rollback\n(scripts/rollback-helm.sh)"]
    AUTO_ENV -->|staging| AUTO_CANARY["Canary Abort\n(scripts/canary-abort.sh)"]
    AUTO_ENV -->|prod| AUTO_BG["Flip router Service back\n(scripts/blue-green-cutover.sh)"]

    MANUAL_Q -->|"SEV-1 in Production, every minute counts"| EMERGENCY["Emergency Rollback\n1 approver, pages incident channel"]
    MANUAL_Q -->|"Bad database migration"| DB["Database Rollback\nrequires CONFIRM_DATA_LOSS=yes"]
    MANUAL_Q -->|"Bad image, chart/values are fine"| IMAGE["Image Rollback\nkeeps current chart/values"]
    MANUAL_Q -->|"Bad chart or values change"| HELM_RB["Helm Rollback\nreverts chart+values+image together"]
    MANUAL_Q -->|"General 'go back'"| MANUAL["Manual Rollback\nhelm rollback, any environment"]

    AUTO_HELM --> NOTIFY(["Notification: Slack/Teams/Email"])
    AUTO_CANARY --> NOTIFY
    AUTO_BG --> NOTIFY
    EMERGENCY --> NOTIFY
    DB --> NOTIFY
    IMAGE --> NOTIFY
    HELM_RB --> NOTIFY
    MANUAL --> NOTIFY

    style AUTO fill:#5e81ac,color:#fff
    style EMERGENCY fill:#bf616a,color:#fff
    style DB fill:#bf616a,color:#fff
```
