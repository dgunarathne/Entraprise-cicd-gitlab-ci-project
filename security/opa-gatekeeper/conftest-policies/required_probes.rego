package main

# Every container in a Deployment must define both livenessProbe and
# readinessProbe — this is what lets Kubernetes (and, upstream of that,
# the blue-green/canary cutover scripts) know a pod is actually ready to
# receive traffic rather than just "created".

deny[msg] {
	input.kind == "Deployment"
	container := input.spec.template.spec.containers[_]
	not container.livenessProbe
	msg := sprintf("Deployment %s: container %s is missing livenessProbe", [input.metadata.name, container.name])
}

deny[msg] {
	input.kind == "Deployment"
	container := input.spec.template.spec.containers[_]
	not container.readinessProbe
	msg := sprintf("Deployment %s: container %s is missing readinessProbe", [input.metadata.name, container.name])
}
