package main

# Every container must declare CPU/memory requests AND limits — without
# them the scheduler can't bin-pack correctly and one runaway pod can
# starve every other workload on the node.

deny[msg] {
	input.kind == "Deployment"
	container := input.spec.template.spec.containers[_]
	not container.resources.requests.cpu
	msg := sprintf("Deployment %s: container %s is missing resources.requests.cpu", [input.metadata.name, container.name])
}

deny[msg] {
	input.kind == "Deployment"
	container := input.spec.template.spec.containers[_]
	not container.resources.requests.memory
	msg := sprintf("Deployment %s: container %s is missing resources.requests.memory", [input.metadata.name, container.name])
}

deny[msg] {
	input.kind == "Deployment"
	container := input.spec.template.spec.containers[_]
	not container.resources.limits.cpu
	msg := sprintf("Deployment %s: container %s is missing resources.limits.cpu", [input.metadata.name, container.name])
}

deny[msg] {
	input.kind == "Deployment"
	container := input.spec.template.spec.containers[_]
	not container.resources.limits.memory
	msg := sprintf("Deployment %s: container %s is missing resources.limits.memory", [input.metadata.name, container.name])
}
