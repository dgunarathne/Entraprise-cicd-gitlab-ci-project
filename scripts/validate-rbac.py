#!/usr/bin/env python3
"""RBAC Validation. Statically checks every Role/ClusterRole/RoleBinding/
ClusterRoleBinding in the given rendered manifest file(s) for the specific
over-broad grants that turn a single compromised pod into a cluster
compromise. Run by gitlab/security/rbac-validation.yml against every
environment's rendered Helm output.

Checks:
  - No wildcard ("*") verbs or resources on any Role/ClusterRole rule.
  - No rule granting "secrets" access at cluster scope (ClusterRole) —
    namespaced Role scoping to a specific resourceName, as
    helm/sample-service/templates/rbac.yaml does, is fine.
  - No RoleBinding/ClusterRoleBinding to "cluster-admin" outside the
    explicit allowlist below.

Usage: validate-rbac.py <file.yaml> [file2.yaml ...]
Exit code 0 = no violations. Non-zero = at least one violation (printed).
"""

from __future__ import annotations

import sys

import yaml

# Principals allowed to bind cluster-admin — kept short and reviewed
# deliberately; anything not on this list failing the check is the
# intended behavior, not a bug to work around by adding more entries.
CLUSTER_ADMIN_ALLOWLIST = {
    "ecp-platform-admin",  # terraform/global's platform-bootstrap role — see gitlab/ci/platform-bootstrap.yml
}


def check_role_rules(doc: dict, source: str) -> list[str]:
    violations = []
    kind = doc.get("kind")
    if kind not in ("Role", "ClusterRole"):
        return violations

    name = doc.get("metadata", {}).get("name", "<unnamed>")
    for rule in doc.get("rules", []):
        verbs = rule.get("verbs", [])
        resources = rule.get("resources", [])

        if "*" in verbs:
            violations.append(f"{source}: {kind} '{name}' grants wildcard verbs ('*')")
        if "*" in resources:
            violations.append(f"{source}: {kind} '{name}' grants wildcard resources ('*')")
        if kind == "ClusterRole" and "secrets" in resources:
            violations.append(f"{source}: ClusterRole '{name}' grants cluster-scoped access to 'secrets' — scope to a namespaced Role instead")

    return violations


def check_bindings(doc: dict, source: str) -> list[str]:
    violations = []
    kind = doc.get("kind")
    if kind not in ("RoleBinding", "ClusterRoleBinding"):
        return violations

    name = doc.get("metadata", {}).get("name", "<unnamed>")
    role_ref_name = doc.get("roleRef", {}).get("name", "")

    if role_ref_name == "cluster-admin":
        subjects = doc.get("subjects", []) or []
        for subject in subjects:
            subject_name = subject.get("name", "")
            if subject_name not in CLUSTER_ADMIN_ALLOWLIST:
                violations.append(
                    f"{source}: {kind} '{name}' binds cluster-admin to '{subject_name}', "
                    f"which is not in the allowlist ({sorted(CLUSTER_ADMIN_ALLOWLIST)})"
                )

    return violations


def main() -> int:
    if len(sys.argv) < 2:
        print(f"usage: {sys.argv[0]} <file.yaml> [file2.yaml ...]", file=sys.stderr)
        return 2

    all_violations: list[str] = []

    for path in sys.argv[1:]:
        with open(path) as f:
            docs = [d for d in yaml.safe_load_all(f) if d]

        for doc in docs:
            all_violations.extend(check_role_rules(doc, path))
            all_violations.extend(check_bindings(doc, path))

    if all_violations:
        print(f"{len(all_violations)} RBAC violation(s) found:")
        for violation in all_violations:
            print(f"  - {violation}")
        return 1

    print("No RBAC violations found.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
