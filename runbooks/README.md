# runbooks/

Operational procedures — what an on-call engineer actually does, in what
order, with which exact commands. Where `docs/` explains *how the platform
is designed*, these explain *what to do at 2am when something's wrong*.

| Runbook | Use when |
|---|---|
| [`incident-response.md`](incident-response.md) | Any Production alert fires; general triage flow |
| [`rollback-runbook.md`](rollback-runbook.md) | You've decided a rollback is needed and need the exact steps for the type you've chosen |
| [`disaster-recovery.md`](disaster-recovery.md) | An entire cluster or environment is gone, not just a bad deploy |
| [`vault-unseal.md`](vault-unseal.md) | Vault pods restarted (any reason) and are sealed |
