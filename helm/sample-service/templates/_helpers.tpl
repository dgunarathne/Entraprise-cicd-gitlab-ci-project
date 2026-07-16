{{/*
Chart name, truncated/sanitized for use in Kubernetes object names.
*/}}
{{- define "sample-service.name" -}}
{{- default .Chart.Name .Values.nameOverride | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{/*
Fully-qualified app name, used as the base for every resource name.
*/}}
{{- define "sample-service.fullname" -}}
{{- if .Values.fullnameOverride -}}
{{- .Values.fullnameOverride | trunc 63 | trimSuffix "-" -}}
{{- else -}}
{{- $name := default .Chart.Name .Values.nameOverride -}}
{{- if contains $name .Release.Name -}}
{{- .Release.Name | trunc 63 | trimSuffix "-" -}}
{{- else -}}
{{- printf "%s-%s" .Release.Name $name | trunc 63 | trimSuffix "-" -}}
{{- end -}}
{{- end -}}
{{- end -}}

{{/*
Common labels applied to every resource.
*/}}
{{- define "sample-service.labels" -}}
helm.sh/chart: {{ printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" }}
{{ include "sample-service.selectorLabels" . }}
app.kubernetes.io/version: {{ .Values.image.tag | default .Chart.AppVersion | quote }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
app.kubernetes.io/part-of: enterprise-cicd-platform
environment: {{ .Values.environment }}
{{- end -}}

{{/*
Selector labels — the stable subset every Deployment variant and its
Service(s) must agree on. Deliberately excludes "track"/"slot" so the
router Service (blue-green) or stable Service (canary) can layer an
additional selector key on top without this base changing.
*/}}
{{- define "sample-service.selectorLabels" -}}
app.kubernetes.io/name: {{ include "sample-service.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end -}}

{{/*
Fully-qualified name of the ServiceAccount this release uses.
*/}}
{{- define "sample-service.serviceAccountName" -}}
{{- if .Values.serviceAccount.create -}}
{{- default (include "sample-service.fullname" .) .Values.serviceAccount.name -}}
{{- else -}}
{{- default "default" .Values.serviceAccount.name -}}
{{- end -}}
{{- end -}}

{{/*
Shared container spec — used by the rolling, blue-green, and canary
Deployment templates so probe/env/resource definitions live in exactly one
place. Called as:

  include "sample-service.containers" (dict "root" $ "imageTag" $tag)

"root" is the top-level chart context (what "." would normally be).
"imageTag" is optional; defaults to .Values.image.tag. Blue-green passes
each slot's own persisted tag (see deployment-blue-green.yaml — this is
what lets the idle slot be upgraded to a new image without touching the
live slot's Deployment); canary passes .Values.canary.imageTag for the
canary track.
*/}}
{{- define "sample-service.containers" -}}
{{- $root := .root -}}
{{- $imageTag := .imageTag | default $root.Values.image.tag | default $root.Chart.AppVersion -}}
- name: {{ $root.Chart.Name }}
  image: "{{ $root.Values.image.repository }}:{{ $imageTag }}"
  imagePullPolicy: {{ $root.Values.image.pullPolicy }}
  ports:
    - name: http
      containerPort: {{ $root.Values.service.targetPort }}
      protocol: TCP
  envFrom:
    - configMapRef:
        name: {{ include "sample-service.fullname" $root }}
    - secretRef:
        name: {{ include "sample-service.fullname" $root }}
  livenessProbe:
    httpGet:
      path: /healthz
      port: http
    initialDelaySeconds: {{ $root.Values.probes.liveness.initialDelaySeconds }}
    periodSeconds: {{ $root.Values.probes.liveness.periodSeconds }}
    timeoutSeconds: {{ $root.Values.probes.liveness.timeoutSeconds }}
    failureThreshold: {{ $root.Values.probes.liveness.failureThreshold }}
  readinessProbe:
    httpGet:
      path: /readyz
      port: http
    initialDelaySeconds: {{ $root.Values.probes.readiness.initialDelaySeconds }}
    periodSeconds: {{ $root.Values.probes.readiness.periodSeconds }}
    timeoutSeconds: {{ $root.Values.probes.readiness.timeoutSeconds }}
    failureThreshold: {{ $root.Values.probes.readiness.failureThreshold }}
  resources:
    {{- toYaml $root.Values.resources | nindent 4 }}
  securityContext:
    {{- toYaml $root.Values.containerSecurityContext | nindent 4 }}
{{- end -}}
