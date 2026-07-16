# Runbook: Vault Unseal

Vault is deployed with Raft integrated storage and **Shamir seal** (see
`security/vault/vault-values.yaml`'s header comment for why: no AWS KMS
auto-unseal dependency was added to keep this platform's Terraform scope
from growing further — see `architecture/0005-terraform-scope-boundary.md`).
This means every Vault pod restart — a node replacement, a cluster
upgrade, a crash — leaves that pod **sealed**, unable to serve any secret
operation until manually unsealed. `monitoring/alerts/infrastructure-alerts.yaml`'s
`VaultSealed` alert fires when this happens.

## Who holds the key shares

Vault's Shamir seal splits the master key into 5 shares, threshold 3 (the
chart's default `vault operator init` configuration). **This runbook
assumes those 5 shares were already distributed to 5 named individuals at
initial setup** — Platform Engineering lead, and 4 others across
Engineering leadership/Security, per your organization's actual holder
list (record it in your team's secrets-management documentation, not in
this public-facing runbook). If you're setting up Vault for the first
time and no shares exist yet, stop and run `vault operator init` first —
this runbook is for the *ongoing* unseal procedure, not initial setup.

## Procedure

1. Confirm which pods are sealed:

   ```bash
   kubectl exec -n vault vault-0 -- vault status
   kubectl exec -n vault vault-1 -- vault status
   kubectl exec -n vault vault-2 -- vault status
   ```

   Look for `Sealed: true` in the output of each.

2. For **each** sealed pod, 3 key-share holders each run:

   ```bash
   kubectl exec -it -n vault <pod-name> -- vault operator unseal
   ```

   and enter their own share when prompted. Repeat until that pod reports
   `Sealed: false` (3 distinct shares required per pod — the same 3
   holders can unseal all 3 pods, or different holders each time, as long
   as 3 valid shares are entered per pod).

3. Confirm the alert has cleared:

   ```bash
   kubectl exec -n vault vault-0 -- vault status
   ```

   `Sealed: false` and `HA Mode: active` (on exactly one pod; the other
   two should show `standby`).

4. Confirm External Secrets Operator recovers (if `ExternalSecretSyncFailing`
   was also firing as a consequence):

   ```bash
   kubectl get externalsecret -A
   ```

   Every `ExternalSecret` should return to `SecretSynced` status within
   one `refreshInterval` (see each chart's `values-<env>.yaml`
   — typically 1h, so this may take up to that long to clear on its own,
   or trigger it immediately with
   `kubectl annotate externalsecret <name> -n <namespace>
   force-sync=$(date +%s) --overwrite`).

## If you don't have 3 key-share holders available

Vault remains sealed and unavailable until you do. This is Shamir's
Secret Sharing working as designed — there is no bypass. Escalate to
whoever maintains the key-share holder list for your organization; this
is exactly the scenario that list exists to prevent.
