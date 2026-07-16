package main

# No container may run privileged, escalate privileges, or run as root —
# matches the securityContext every environment's values-<env>.yaml
# already sets (see helm/sample-service/values.yaml's
# containerSecurityContext), enforced here so a future chart change can't
# silently drop it.

deny[msg] {
	input.kind == "Deployment"
	container := input.spec.template.spec.containers[_]
	container.securityContext.privileged == true
	msg := sprintf("Deployment %s: container %s must not run privileged", [input.metadata.name, container.name])
}

deny[msg] {
	input.kind == "Deployment"
	container := input.spec.template.spec.containers[_]
	container.securityContext.allowPrivilegeEscalation == true
	msg := sprintf("Deployment %s: container %s must not allow privilege escalation", [input.metadata.name, container.name])
}

deny[msg] {
	input.kind == "Deployment"
	container := input.spec.template.spec.containers[_]
	# runAsNonRoot is honored at the container level if set there, and
	# inherited from the pod's own securityContext otherwise — a container
	# with no container-level override is compliant as long as the pod
	# level sets it. Flag only when *neither* level sets it.
	not container.securityContext.runAsNonRoot == true
	not input.spec.template.spec.securityContext.runAsNonRoot == true
	msg := sprintf("Deployment %s: container %s must set runAsNonRoot: true (at the container or pod level)", [input.metadata.name, container.name])
}
