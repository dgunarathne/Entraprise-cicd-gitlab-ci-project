package main

# No container image may reference ":latest" (implicit or explicit) — a
# mutable tag breaks the platform's core promotion guarantee that "what
# was scanned and signed is exactly what deploys" (see
# docs/branch-strategy.md#tag-strategy). ECR's IMAGE_TAG_MUTABILITY=IMMUTABLE
# (terraform/modules/ecr) prevents a tag from being repointed, but doesn't
# stop someone from writing `:latest` as the tag in the first place —
# that's what this policy catches.

deny[msg] {
	input.kind == "Deployment"
	container := input.spec.template.spec.containers[_]
	endswith(container.image, ":latest")
	msg := sprintf("Deployment %s: container %s must not use the ':latest' tag", [input.metadata.name, container.name])
}

deny[msg] {
	input.kind == "Deployment"
	container := input.spec.template.spec.containers[_]
	not contains(container.image, ":")
	msg := sprintf("Deployment %s: container %s image has no explicit tag (defaults to ':latest')", [input.metadata.name, container.name])
}
