{{/*
Expand the name of the chart.
*/}}
{{- define "shoehorn-agent.name" -}}
{{- default .Chart.Name .Values.nameOverride | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Create a default fully qualified app name.
*/}}
{{- define "shoehorn-agent.fullname" -}}
{{- if .Values.fullnameOverride }}
{{- .Values.fullnameOverride | trunc 63 | trimSuffix "-" }}
{{- else }}
{{- $name := default .Chart.Name .Values.nameOverride }}
{{- if contains $name .Release.Name }}
{{- .Release.Name | trunc 63 | trimSuffix "-" }}
{{- else }}
{{- printf "%s-%s" .Release.Name $name | trunc 63 | trimSuffix "-" }}
{{- end }}
{{- end }}
{{- end }}

{{/*
Create chart name and version as used by the chart label.
*/}}
{{- define "shoehorn-agent.chart" -}}
{{- printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Common labels
*/}}
{{- define "shoehorn-agent.labels" -}}
helm.sh/chart: {{ include "shoehorn-agent.chart" . }}
{{ include "shoehorn-agent.selectorLabels" . }}
{{- if .Chart.AppVersion }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
{{- end }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
{{- end }}

{{/*
Shoehorn ownership annotations
*/}}
{{- define "shoehorn-agent.annotations" -}}
{{- if .Values.annotations.shoehorn.team }}
shoehorn.dev/team: {{ .Values.annotations.shoehorn.team | quote }}
{{- end }}
{{- end }}

{{/*
Selector labels
*/}}
{{- define "shoehorn-agent.selectorLabels" -}}
app.kubernetes.io/name: {{ include "shoehorn-agent.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end }}

{{/*
Create the name of the service account to use
*/}}
{{- define "shoehorn-agent.serviceAccountName" -}}
{{- if .Values.serviceAccount.create }}
{{- default (include "shoehorn-agent.fullname" .) .Values.serviceAccount.name }}
{{- else }}
{{- default "default" .Values.serviceAccount.name }}
{{- end }}
{{- end }}

{{/*
Image name - constructs full image path from registry/repository:tag.
User-supplied image.tag is used verbatim. Fallback to Chart.AppVersion
is prefixed with "v" to match the release workflow's tag format
(images are published as v0.4.42, not 0.4.42).
*/}}
{{- define "shoehorn-agent.image" -}}
{{- $tag := .Values.image.tag | default (printf "v%s" .Chart.AppVersion) }}
{{- printf "%s/%s:%s" .Values.image.registry .Values.image.repository $tag }}
{{- end }}

{{/*
The agent ConfigMap data. configmap.yaml renders it and the Deployment's
checksum/config hashes it, so the pod restarts on every config change. Keep
it the single source: never copy these keys elsewhere.
*/}}
{{- define "shoehorn-agent.configmap" -}}
{{- $tool := include "shoehorn-agent.gitopsTool" . -}}
SHOEHORN_API_ENDPOINT: {{ .Values.shoehorn.apiURL | required "shoehorn.apiURL is required" | quote }}
SHOEHORN_CLUSTER_ID: {{ .Values.shoehorn.cluster.id | required "shoehorn.cluster.id is required" | quote }}
SHOEHORN_CLUSTER_NAME: {{ .Values.shoehorn.cluster.name | default .Values.shoehorn.cluster.id | quote }}
{{- if .Values.shoehorn.cluster.provider }}
SHOEHORN_PROVIDER: {{ .Values.shoehorn.cluster.provider | quote }}
{{- end }}
{{- if .Values.shoehorn.cluster.region }}
SHOEHORN_REGION: {{ .Values.shoehorn.cluster.region | quote }}
{{- end }}
{{- if .Values.shoehorn.cluster.environment }}
SHOEHORN_ENVIRONMENT: {{ .Values.shoehorn.cluster.environment | quote }}
{{- end }}
SHOEHORN_LOG_LEVEL: {{ .Values.agent.logLevel | quote }}
SHOEHORN_LOG_FORMAT: {{ .Values.agent.logFormat | quote }}
SHOEHORN_BATCH_INTERVAL: {{ .Values.agent.batchInterval | quote }}
SHOEHORN_BATCH_SIZE: {{ .Values.agent.batchSize | quote }}
{{- if .Values.agent.eventChannelSize }}
SHOEHORN_EVENT_CHANNEL_SIZE: {{ .Values.agent.eventChannelSize | quote }}
{{- end }}
{{- if .Values.agent.batchChannelSize }}
SHOEHORN_BATCH_CHANNEL_SIZE: {{ .Values.agent.batchChannelSize | quote }}
{{- end }}
{{- if .Values.agent.resyncPeriod }}
SHOEHORN_RESYNC_PERIOD: {{ .Values.agent.resyncPeriod | quote }}
{{- end }}
{{- if .Values.agent.rateLimit }}
SHOEHORN_RATE_LIMIT: {{ .Values.agent.rateLimit | quote }}
{{- end }}
{{- if .Values.agent.rateBurst }}
SHOEHORN_RATE_BURST: {{ .Values.agent.rateBurst | quote }}
{{- end }}
SHOEHORN_PUSH_RETRIES: {{ .Values.agent.pushRetries | quote }}
SHOEHORN_PUSH_TIMEOUT: {{ .Values.agent.pushTimeout | quote }}
{{- if .Values.agent.fullSyncMaxWait }}
SHOEHORN_FULL_SYNC_MAX_WAIT: {{ .Values.agent.fullSyncMaxWait | quote }}
{{- end }}
SHOEHORN_HEARTBEAT_INTERVAL: {{ .Values.agent.heartbeatInterval | quote }}
SHOEHORN_HEALTH_PORT: {{ .Values.agent.healthPort | quote }}
SHOEHORN_IN_CLUSTER: "true"
{{- if .Values.agent.kubernetes.namespaces }}
SHOEHORN_NAMESPACES: {{ .Values.agent.kubernetes.namespaces | join "," | quote }}
{{- end }}
{{- if .Values.agent.kubernetes.excludeNamespaces }}
SHOEHORN_EXCLUDE_NAMESPACES: {{ .Values.agent.kubernetes.excludeNamespaces | join "," | quote }}
{{- end }}
{{- if .Values.agent.kubernetes.labelSelector }}
SHOEHORN_LABEL_SELECTOR: {{ .Values.agent.kubernetes.labelSelector | quote }}
{{- end }}
{{- if .Values.agent.kubernetes.watchedKinds }}
SHOEHORN_WATCHED_KINDS: {{ .Values.agent.kubernetes.watchedKinds | join "," | quote }}
{{- end }}
{{- if ne .Values.agent.kubernetes.scopeMode "cluster" }}
SHOEHORN_SCOPE_MODE: {{ .Values.agent.kubernetes.scopeMode | quote }}
{{- end }}
{{- with include "shoehorn-agent.kubeAPILimitsEnv" . | trim }}
{{ . }}
{{- end }}
{{- if .Values.agent.annotations }}
SHOEHORN_ANNOTATION_DEFAULT_BEHAVIOR: {{ .Values.agent.annotations.defaultBehavior | default "monitor-all" | quote }}
SHOEHORN_ANNOTATION_DEFAULT_LEVEL: {{ .Values.agent.annotations.defaultLevel | default "full" | quote }}
{{- end }}
{{- if .Values.agent.metrics }}
SHOEHORN_METRICS_SAMPLE_INTERVAL: {{ .Values.agent.metrics.sampleInterval | default "5m" | quote }}
SHOEHORN_METRICS_WINDOW_HOURS: {{ .Values.agent.metrics.windowHours | default 168 | quote }}
{{- end }}
{{- if $tool }}
SHOEHORN_GITOPS_TOOL: {{ $tool | quote }}
SHOEHORN_GITOPS_WATCH_ALL_NAMESPACES: {{ .Values.agent.gitops.watchAllNamespaces | toString | quote }}
SHOEHORN_GITOPS_COMMAND_POLL_INTERVAL: {{ .Values.agent.gitops.commandPollInterval | default "30s" | quote }}
{{- if eq $tool "argocd" }}
SHOEHORN_GITOPS_ARGOCD_NAMESPACE: {{ .Values.agent.gitops.argocd.namespace | default "argocd" | quote }}
{{- if .Values.agent.gitops.argocd.serverURL }}
SHOEHORN_GITOPS_ARGOCD_SERVER_URL: {{ .Values.agent.gitops.argocd.serverURL | quote }}
{{- end }}
{{- end }}
{{- if eq $tool "fluxcd" }}
SHOEHORN_GITOPS_FLUXCD_NAMESPACE: {{ .Values.agent.gitops.fluxcd.namespace | default "flux-system" | quote }}
{{- end }}
{{- end }}
{{- /* Helm and connected discovery are always rendered: an explicit "false"
       keeps the opt-out working whatever the agent's own default is. */}}
SHOEHORN_HELM_ENABLED: {{ .Values.agent.helm.enabled | quote }}
{{- if .Values.agent.helm.enabled }}
SHOEHORN_HELM_NAMESPACE: {{ .Values.agent.helm.namespace | default "" | quote }}
SHOEHORN_HELM_INTERVAL: {{ .Values.agent.helm.interval | default "5m" | quote }}
{{- end }}
SHOEHORN_CONNECTED_ENABLED: {{ .Values.agent.connected.enabled | quote }}
{{- /* Always rendered: the agent's own default is on, so omitting the key
       would not turn the mirror off. */}}
SHOEHORN_MANIFEST_MIRROR_ENABLED: {{ .Values.agent.manifestMirror.enabled | quote }}
{{- /* Always rendered: the agent's own default is on, so omitting the key
       would not turn container config collection off. */}}
SHOEHORN_CONTAINER_CONFIG_ENABLED: {{ include "shoehorn-agent.containerConfigEnabled" . | quote }}
{{- /* Always rendered: the agent's own default is on, so omitting the key
       would not turn node/control-plane version collection off. */}}
SHOEHORN_NODE_INFO_ENABLED: {{ .Values.agent.nodeInfo.enabled | quote }}
{{- end }}

{{/*
Kubernetes API client rate limit env, part of the ConfigMap data above. Each
key renders only when its value is set, so the agent's own default applies
otherwise. Any set value renders, 0 included: the agent refuses an invalid
value at startup instead of silently falling back to its default.
*/}}
{{- define "shoehorn-agent.kubeAPILimitsEnv" -}}
{{- $qps := .Values.agent.kubernetes.apiQPS -}}
{{- $burst := .Values.agent.kubernetes.apiBurst -}}
{{- if and (not (kindIs "invalid" $qps)) (ne (toString $qps) "") }}
SHOEHORN_K8S_API_QPS: {{ toString $qps | quote }}
{{- end }}
{{- if and (not (kindIs "invalid" $burst)) (ne (toString $burst) "") }}
SHOEHORN_K8S_API_BURST: {{ toString $burst | quote }}
{{- end }}
{{- end }}

{{/*
Secret name. Returns existingSecret if set, otherwise the chart-managed secret.
*/}}
{{- define "shoehorn-agent.secretName" -}}
{{- if .Values.shoehorn.existingSecret -}}
{{- .Values.shoehorn.existingSecret -}}
{{- else -}}
{{- include "shoehorn-agent.fullname" . -}}
{{- end -}}
{{- end -}}

{{/*
Secret key lookup from secretMappings.
Usage: {{ include "shoehorn-agent.secretKey" (dict "env" "SHOEHORN_API_TOKEN" "default" "api-token" "root" .) }}
*/}}
{{- define "shoehorn-agent.secretKey" -}}
{{- if and .root.Values.shoehorn.secretMappings (hasKey .root.Values.shoehorn.secretMappings .env) -}}
{{- index .root.Values.shoehorn.secretMappings .env -}}
{{- else -}}
{{- .default -}}
{{- end -}}
{{- end -}}

{{/*
Secret data for checksum calculation (only when chart manages the secret).
*/}}
{{- define "shoehorn-agent.secret" -}}
{{- if not .Values.shoehorn.existingSecret -}}
api-token: {{ .Values.shoehorn.apiToken | required "shoehorn.apiToken is required (or set shoehorn.existingSecret)" | quote }}
{{- if and (eq (include "shoehorn-agent.gitopsTool" .) "argocd") .Values.agent.gitops.argocd.token }}
argocd-token: {{ .Values.agent.gitops.argocd.token | quote }}
{{- end }}
{{- end -}}
{{- end }}

{{/*
Resolve the effective GitOps tool. Precedence:
  1. explicit legacy override: .Values.agent.gitops.tool (if non-empty)
  2. per-tool enable booleans: argocd.enabled / fluxcd.enabled
  3. "" (disabled)
*/}}
{{- define "shoehorn-agent.gitopsTool" -}}
{{- $g := .Values.agent.gitops -}}
{{- if $g.tool -}}
{{- $g.tool -}}
{{- else if $g.argocd.enabled -}}
argocd
{{- else if $g.fluxcd.enabled -}}
fluxcd
{{- end -}}
{{- end -}}

{{/*
Validate GitOps config. Call once from a template that always renders
(e.g. top of configmap.yaml). Fails the render with an actionable message.
*/}}
{{- define "shoehorn-agent.gitopsValidate" -}}
{{- $g := .Values.agent.gitops -}}
{{- $tool := include "shoehorn-agent.gitopsTool" . -}}
{{- if and $g.argocd.enabled $g.fluxcd.enabled -}}
{{- fail "agent.gitops: enable only one of argocd.enabled / fluxcd.enabled" -}}
{{- end -}}
{{- if and $g.tool (not (has $g.tool (list "argocd" "fluxcd"))) -}}
{{- fail (printf "agent.gitops.tool must be \"argocd\", \"fluxcd\", or \"\" (got %q)" $g.tool) -}}
{{- end -}}
{{- if and (or $g.argocd.serverURL $g.argocd.token) (ne $tool "argocd") -}}
{{- fail "agent.gitops.argocd.serverURL/token are set but ArgoCD is not enabled — set agent.gitops.argocd.enabled=true (these creds are optional and only power the UI Sync/Refresh actions)" -}}
{{- end -}}
{{- end -}}

{{/*
Validate Helm release detection. In scopeMode namespaces the chart grants
Secret list only in agent.kubernetes.namespaces, so a Helm namespace elsewhere
would be refused on every scan. The agent refuses it at startup too.
*/}}
{{- define "shoehorn-agent.helmValidate" -}}
{{- $k := .Values.agent.kubernetes -}}
{{- $h := .Values.agent.helm -}}
{{- if and (eq $k.scopeMode "namespaces") $h.enabled $h.namespace (not (has $h.namespace ($k.namespaces | default list))) -}}
{{- fail (printf "agent.helm.namespace %q is not one of agent.kubernetes.namespaces; in scopeMode namespaces the agent can only read Secrets in the watched namespaces. Leave agent.helm.namespace empty to scan them all." $h.namespace) -}}
{{- end -}}
{{- end -}}


{{/*
agent.containerConfig.enabled, "true" or "false". Read with dig and a default
of true (the chart default): helm upgrade --reuse-values from a 0.7.1 release
adds no new chart defaults, so agent.containerConfig may not exist.
*/}}
{{- define "shoehorn-agent.containerConfigEnabled" -}}
{{- dig "containerConfig" "enabled" true .Values.agent -}}
{{- end }}
