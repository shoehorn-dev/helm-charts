{{/*
Expand the name of the chart.
*/}}
{{- define "shoehorn.name" -}}
{{- default .Chart.Name .Values.nameOverride | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Create a default fully qualified app name.
*/}}
{{- define "shoehorn.fullname" -}}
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
{{- define "shoehorn.chart" -}}
{{- printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Common labels
*/}}
{{- define "shoehorn.labels" -}}
helm.sh/chart: {{ include "shoehorn.chart" . }}
{{ include "shoehorn.selectorLabels" . }}
{{- if .Chart.AppVersion }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
{{- end }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
{{- end }}

{{/*
Selector labels
*/}}
{{- define "shoehorn.selectorLabels" -}}
app.kubernetes.io/name: {{ include "shoehorn.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end }}

{{/*
Service catalog annotations (shoehorn.dev/ prefixed).
Merges global.annotations with a service's annotations (service wins per key).
Usage: {{ include "shoehorn.serviceAnnotations" (dict "root" . "service" .Values.api.annotations) }}
*/}}
{{- define "shoehorn.serviceAnnotations" -}}
{{- $global := .root.Values.global.annotations | default dict -}}
{{- $service := .service | default dict -}}
{{- $merged := merge (deepCopy $service) $global -}}
{{- range $key, $value := $merged }}
shoehorn.dev/{{ $key }}: {{ $value | quote }}
{{- end }}
{{- end }}

{{/*
Create the name of the service account to use
*/}}
{{- define "shoehorn.serviceAccountName" -}}
{{- if .Values.serviceAccount.create }}
{{- default (include "shoehorn.fullname" .) .Values.serviceAccount.name }}
{{- else }}
{{- default "default" .Values.serviceAccount.name }}
{{- end }}
{{- end }}

{{/*
A service's pod or container security context: the chart-wide one with the
service's own keys on top.
Usage: include "shoehorn.securityContext" (dict "root" . "component" .Values.worker "key" "securityContext")
*/}}
{{- define "shoehorn.securityContext" -}}
{{- $own := get .component .key | default dict -}}
{{- toYaml (mergeOverwrite (deepCopy (get .root.Values .key | default dict)) $own) -}}
{{- end }}

{{/*
The API's container security context. The API runs addon code, so its root
filesystem is read-only unless api.securityContext says otherwise, also when an
upgrade's reused values lack the key.
*/}}
{{- define "shoehorn.api.securityContext" -}}
{{- $own := mergeOverwrite (dict "readOnlyRootFilesystem" true) (deepCopy (.Values.api.securityContext | default dict)) -}}
{{- include "shoehorn.securityContext" (dict "root" . "component" (dict "securityContext" $own) "key" "securityContext") -}}
{{- end }}

{{/*
Component labels
*/}}
{{- define "shoehorn.componentLabels" -}}
{{- $component := . -}}
app.kubernetes.io/component: {{ $component }}
{{- end }}

{{/*
API labels
*/}}
{{- define "shoehorn.api.labels" -}}
{{ include "shoehorn.labels" . }}
{{ include "shoehorn.componentLabels" "api" }}
{{- end }}

{{/*
API selector labels
*/}}
{{- define "shoehorn.api.selectorLabels" -}}
{{ include "shoehorn.selectorLabels" . }}
{{ include "shoehorn.componentLabels" "api" }}
{{- end }}

{{/*
Web labels
*/}}
{{- define "shoehorn.web.labels" -}}
{{ include "shoehorn.labels" . }}
{{ include "shoehorn.componentLabels" "web" }}
{{- end }}

{{/*
Web selector labels
*/}}
{{- define "shoehorn.web.selectorLabels" -}}
{{ include "shoehorn.selectorLabels" . }}
{{ include "shoehorn.componentLabels" "web" }}
{{- end }}

{{/*
Worker labels
*/}}
{{- define "shoehorn.worker.labels" -}}
{{ include "shoehorn.labels" . }}
{{ include "shoehorn.componentLabels" "worker" }}
{{- end }}

{{/*
Worker selector labels
*/}}
{{- define "shoehorn.worker.selectorLabels" -}}
{{ include "shoehorn.selectorLabels" . }}
{{ include "shoehorn.componentLabels" "worker" }}
{{- end }}

{{/*
Crawler labels
*/}}
{{- define "shoehorn.crawler.labels" -}}
{{ include "shoehorn.labels" . }}
{{ include "shoehorn.componentLabels" "crawler" }}
{{- end }}

{{/*
Crawler selector labels
*/}}
{{- define "shoehorn.crawler.selectorLabels" -}}
{{ include "shoehorn.selectorLabels" . }}
{{ include "shoehorn.componentLabels" "crawler" }}
{{- end }}

{{/*
Forge labels
*/}}
{{- define "shoehorn.forge.labels" -}}
{{ include "shoehorn.labels" . }}
{{ include "shoehorn.componentLabels" "forge" }}
{{- end }}

{{/*
Forge selector labels
*/}}
{{- define "shoehorn.forge.selectorLabels" -}}
{{ include "shoehorn.selectorLabels" . }}
{{ include "shoehorn.componentLabels" "forge" }}
{{- end }}

{{/*
Cerbos labels
*/}}
{{- define "shoehorn.cerbos.labels" -}}
{{ include "shoehorn.labels" . }}
{{ include "shoehorn.componentLabels" "cerbos" }}
{{- end }}

{{/*
Cerbos selector labels
*/}}
{{- define "shoehorn.cerbos.selectorLabels" -}}
{{ include "shoehorn.selectorLabels" . }}
{{ include "shoehorn.componentLabels" "cerbos" }}
{{- end }}

{{/*
Traefik labels
*/}}
{{- define "shoehorn.traefik.labels" -}}
{{ include "shoehorn.labels" . }}
{{ include "shoehorn.componentLabels" "traefik" }}
{{- end }}

{{/*
Traefik selector labels
*/}}
{{- define "shoehorn.traefik.selectorLabels" -}}
{{ include "shoehorn.selectorLabels" . }}
{{ include "shoehorn.componentLabels" "traefik" }}
{{- end }}

{{/*
Image pull secrets - combines global.imagePullSecrets and generated registry credentials
*/}}
{{- define "shoehorn.imagePullSecrets" -}}
{{- $secrets := list }}
{{- /* Add global imagePullSecrets */ -}}
{{- range .Values.global.imagePullSecrets }}
  {{- $secrets = append $secrets .name }}
{{- end }}
{{- /* Add generated registry credential secrets */ -}}
{{- if .Values.registryCredentials.enabled }}
  {{- range .Values.registryCredentials.registries }}
    {{- $secrets = append $secrets (printf "%s-registry-%s" (include "shoehorn.fullname" $) .name) }}
  {{- end }}
{{- end }}
{{- /* Add dockerconfigjson secret if provided */ -}}
{{- if .Values.registryCredentials.existingDockerConfigJson }}
  {{- $secrets = append $secrets (printf "%s-dockerconfig" (include "shoehorn.fullname" $)) }}
{{- end }}
{{- /* Output imagePullSecrets if any exist */ -}}
{{- if $secrets }}
imagePullSecrets:
{{- range $secrets }}
  - name: {{ . }}
{{- end }}
{{- end }}
{{- end }}

{{/*
Return the proper component image name.

Tag precedence:    component.image.tag > .Values.image.tag > Chart.AppVersion.
  The AppVersion fallback is prefixed with "v" to match the release workflow's
  tag format (images are published as v0.6.0, not 0.6.0). It exists because the release workflow rewrites
  Chart.yaml only: a hardcoded default in values.yaml goes stale the moment a
  release ships and silently installs an older platform than the chart claims.
Registry handling:
  - If component.image.repository already starts with a registry host
    (first path segment contains `.` or `:`, e.g. `ghcr.io/foo/bar` or
    `localhost:5000/foo`), the repository is used verbatim.
  - Otherwise, .Values.image.registry is prepended so users can swap
    registries globally via a single override. Set image.registry to ""
    to opt out of the prefix entirely (relies on the runtime's default
    registry, typically docker.io).

Shoehorn does not publish a `:latest` tag. Render fails if no tag is set.
*/}}
{{- define "shoehorn.componentImage" -}}
{{- $componentRepo := .component.image.repository -}}
{{- $tag := .component.image.tag | default .Values.image.tag | default (printf "v%s" .Chart.AppVersion) -}}
{{- if not $tag -}}
{{- fail (printf "shoehorn.componentImage: no tag set for %s. Set component.image.tag or .Values.image.tag (Shoehorn does not publish :latest)." $componentRepo) -}}
{{- end -}}
{{- $firstSegment := regexFind "^[^/]+" $componentRepo -}}
{{- if or (contains "." $firstSegment) (contains ":" $firstSegment) -}}
{{- printf "%s:%s" $componentRepo $tag -}}
{{- else if .Values.image.registry -}}
{{- printf "%s/%s:%s" .Values.image.registry $componentRepo $tag -}}
{{- else -}}
{{- printf "%s:%s" $componentRepo $tag -}}
{{- end -}}
{{- end }}

{{/*
PostgreSQL host - returns external host or internal service name
*/}}
{{- define "shoehorn.postgresql.host" -}}
{{- if .Values.postgresql.external.enabled -}}
{{- .Values.postgresql.external.host -}}
{{- else -}}
{{- include "shoehorn.fullname" . }}-postgresql.{{ .Release.Namespace }}.svc.cluster.local
{{- end -}}
{{- end }}

{{/*
PostgreSQL port
*/}}
{{/*
The database the services use: the external server's when one is configured.
*/}}
{{- define "shoehorn.postgresql.database" -}}
{{- if .Values.postgresql.external.enabled -}}
{{- .Values.postgresql.external.database | default "shoehorn" -}}
{{- else -}}
shoehorn
{{- end -}}
{{- end }}

{{/*
The user that runs migrations: the external server's when one is configured.
*/}}
{{- define "shoehorn.postgresql.migrationUser" -}}
{{- if .Values.postgresql.external.enabled -}}
{{- .Values.postgresql.external.user | default "shoehorn_user" -}}
{{- else -}}
shoehorn_user
{{- end -}}
{{- end }}

{{/*
The sslmode the services and the migrate step connect with.
*/}}
{{- define "shoehorn.postgresql.sslMode" -}}
{{- if .Values.postgresql.tls.enabled -}}
{{- .Values.postgresql.tls.sslMode | default "require" -}}
{{- else -}}
disable
{{- end -}}
{{- end }}

{{- define "shoehorn.postgresql.port" -}}
{{- if .Values.postgresql.external.enabled -}}
{{- .Values.postgresql.external.port -}}
{{- else -}}
5432
{{- end -}}
{{- end }}

{{/*
A Meilisearch probe. With meilisearch.tls.enabled the server only answers
HTTPS, so an httpGet probe gets scheme HTTPS unless the values set one.
Usage: {{ include "shoehorn.meilisearch.probe" (dict "root" . "probe" .Values.meilisearch.livenessProbe) }}
*/}}
{{- define "shoehorn.meilisearch.probe" -}}
{{- $probe := deepCopy .probe -}}
{{- if and .root.Values.meilisearch.tls.enabled $probe.httpGet (not $probe.httpGet.scheme) -}}
{{- $_ := set $probe.httpGet "scheme" "HTTPS" -}}
{{- end -}}
{{- toYaml $probe -}}
{{- end }}

{{/*
Valkey host - returns external host or internal service name
*/}}
{{- define "shoehorn.valkey.host" -}}
{{- if .Values.valkey.external.enabled -}}
{{- .Values.valkey.external.host -}}
{{- else -}}
{{- include "shoehorn.fullname" . }}-valkey.{{ .Release.Namespace }}.svc.cluster.local
{{- end -}}
{{- end }}

{{/*
Valkey port
*/}}
{{- define "shoehorn.valkey.port" -}}
{{- if .Values.valkey.external.enabled -}}
{{- .Values.valkey.external.port -}}
{{- else -}}
6379
{{- end -}}
{{- end }}

{{/*
Meilisearch host - returns external host or internal service name
*/}}
{{- define "shoehorn.meilisearch.host" -}}
{{- if .Values.meilisearch.external.enabled -}}
{{- .Values.meilisearch.external.host -}}
{{- else -}}
{{- include "shoehorn.fullname" . }}-meilisearch.{{ .Release.Namespace }}.svc.cluster.local
{{- end -}}
{{- end }}

{{/*
Meilisearch port
*/}}
{{- define "shoehorn.meilisearch.port" -}}
{{- if .Values.meilisearch.external.enabled -}}
{{- .Values.meilisearch.external.port -}}
{{- else -}}
7700
{{- end -}}
{{- end }}

{{/*
Meilisearch protocol
*/}}
{{- define "shoehorn.meilisearch.protocol" -}}
{{- if .Values.meilisearch.external.enabled -}}
{{- .Values.meilisearch.external.protocol -}}
{{- else -}}
http
{{- end -}}
{{- end }}

{{/*
Redpanda brokers - returns external brokers or internal service name
*/}}
{{- define "shoehorn.redpanda.brokers" -}}
{{- if .Values.redpanda.external.enabled -}}
{{- .Values.redpanda.external.brokers -}}
{{- else -}}
{{- if .Values.redpanda.tls.enabled -}}
{{- include "shoehorn.fullname" . }}-redpanda.{{ .Release.Namespace }}.svc.cluster.local:9093
{{- else -}}
{{- include "shoehorn.fullname" . }}-redpanda.{{ .Release.Namespace }}.svc.cluster.local:9092
{{- end -}}
{{- end -}}
{{- end }}

{{/*
Redpanda broker host (without port) - for init-container connectivity checks
*/}}
{{- define "shoehorn.redpanda.host" -}}
{{- include "shoehorn.redpanda.brokers" . | splitList ":" | first -}}
{{- end }}

{{/*
Redpanda broker port - for init-container connectivity checks
*/}}
{{- define "shoehorn.redpanda.port" -}}
{{- include "shoehorn.redpanda.brokers" . | splitList ":" | last -}}
{{- end }}

{{/*
The API's address inside the cluster
*/}}
{{- define "shoehorn.api.url" -}}
http://{{ include "shoehorn.fullname" . }}-api.{{ .Release.Namespace }}.svc.cluster.local:8080
{{- end }}

{{/*
Worker GRPC address
*/}}
{{- define "shoehorn.worker.grpc" -}}
{{- include "shoehorn.fullname" . }}-worker.{{ .Release.Namespace }}.svc.cluster.local:9085
{{- end }}

{{/*
Crawler GRPC address
*/}}
{{- define "shoehorn.crawler.grpc" -}}
{{- include "shoehorn.fullname" . }}-crawler.{{ .Release.Namespace }}.svc.cluster.local:9086
{{- end }}

{{/*
Forge GRPC address
*/}}
{{- define "shoehorn.forge.grpc" -}}
{{- include "shoehorn.fullname" . }}-forge.{{ .Release.Namespace }}.svc.cluster.local:9087
{{- end }}

{{/*
Namespace helpers - all components deploy to Release.Namespace
*/}}
{{- define "shoehorn.namespace.frontend" -}}
{{- .Release.Namespace -}}
{{- end }}

{{- define "shoehorn.namespace.backend" -}}
{{- .Release.Namespace -}}
{{- end }}

{{- define "shoehorn.namespace.data" -}}
{{- .Release.Namespace -}}
{{- end }}

{{/*
Fails fast when persistence.size no longer matches a live StatefulSet, instead of
letting the apiserver reject the whole helm upgrade with a raw "Forbidden: updates to
statefulset spec... are forbidden" error (volumeClaimTemplates is immutable). Skips
silently when lookup has no cluster access (helm template/lint) or the StatefulSet
doesn't exist yet (fresh install) - see shoehorn.validateValues for that convention.
Usage: {{ include "shoehorn.persistence.validateSize" (dict "root" $ "component" "valkey" "size" .Values.valkey.persistence.size) }}
*/}}
{{- define "shoehorn.persistence.validateSize" -}}
{{- $name := printf "%s-%s" (include "shoehorn.fullname" .root) .component -}}
{{- $sts := lookup "apps/v1" "StatefulSet" (include "shoehorn.namespace.data" .root) $name -}}
{{- if $sts -}}
{{- $claims := $sts.spec.volumeClaimTemplates | default list -}}
{{- if $claims -}}
{{- $liveSize := (index $claims 0).spec.resources.requests.storage -}}
{{- if and $liveSize (ne $liveSize .size) -}}
{{- fail (printf "\n\n%s.persistence.size changed from %s to %s, but Kubernetes StatefulSets cannot update volumeClaimTemplates in place - the apiserver would reject this whole upgrade. Revert the value, or see the chart README 'Changing a data volume size' section to recreate the %s StatefulSet." .component $liveSize .size $name) -}}
{{- end -}}
{{- end -}}
{{- end -}}
{{- end -}}

{{/*
Render a public numeric id exactly; refuse a number YAML has already rounded (2^53 and up).
*/}}
{{- define "shoehorn.publicId" -}}
{{- $v := index . 0 -}}
{{- $name := index . 1 -}}
{{- if kindIs "float64" $v -}}
  {{- if or (ge $v 9007199254740992.0) (ne $v (floor $v)) -}}
    {{- fail (printf "\n\n%s is too long a number for YAML to keep exactly; quote it in your values file (%s: \"349308689758290610\") or pass it with --set-string." $name (last (splitList "." $name))) -}}
  {{- end -}}
  {{- printf "%.0f" $v -}}
{{- else -}}
  {{- toString $v -}}
{{- end -}}
{{- end -}}

{{/*
Validate required plain values at template render time.
Each *SecretRef is validated by the shoehorn.secretRef helper itself when called.
*/}}
{{- define "shoehorn.validateValues" -}}
{{- /*
The api, crawler and forge get their database settings as separate values
(DB_HOST and the other DB_* settings), which Shoehorn reads from v0.7.2. An
older pinned image would crash-loop asking for DATABASE_URL, so refuse it here.
Only release versions are checked; a tag like hotfix-auth is the operator's call.
*/ -}}
{{- range $name := list "api" "crawler" "forge" -}}
{{- $pinned := toString (dig "image" "tag" "" (index $.Values $name) | default $.Values.image.tag) -}}
{{- if regexMatch "^v?[0-9]+\\.[0-9]+\\.[0-9]+(-[0-9A-Za-z.-]+)?(\\+[0-9A-Za-z.-]+)?$" $pinned -}}
{{- if semverCompare "<0.7.2-0" (trimPrefix "v" $pinned) -}}
{{- fail (printf "\n\n%s runs %s, older than v0.7.2. This chart gives the services their database settings as separate values, which Shoehorn reads from v0.7.2. Remove image.tag (and %s.image.tag) to run the version the chart installs, or set it to v0.7.2 or later." $name $pinned $name) -}}
{{- end -}}
{{- end -}}
{{- end -}}
{{- if not .Values.global.domain -}}
  {{- fail "\n\nglobal.domain is required. Set it to the hostname customers will use to reach Shoehorn on your infra (e.g. idp.acme.internal). Pass --set global.domain=YOUR_DOMAIN or override it in your values file." -}}
{{- else if eq .Values.global.domain "idp.example.com" -}}
  {{- fail "\n\nglobal.domain still has the example value 'idp.example.com'. Set it to the hostname customers will use to reach Shoehorn on your infra (e.g. idp.acme.internal)." -}}
{{- end -}}
{{- if .Values.ingressRoute.enabled -}}
  {{/* The kube-system lookup tells us whether `lookup` has live cluster access.
       During `helm template` (offline), every lookup returns nil and we must
       skip the CRD check or we'd block CI dry-runs. During `helm install`,
       kube-system exists so we run the real Traefik CRD check. */}}
  {{- $kubeSystem := lookup "v1" "Namespace" "" "kube-system" -}}
  {{- if $kubeSystem -}}
    {{- $crd := lookup "apiextensions.k8s.io/v1" "CustomResourceDefinition" "" "ingressroutes.traefik.io" -}}
    {{- if not $crd -}}
      {{- fail "\n\ningressRoute.enabled is true but the Traefik CRD ingressroutes.traefik.io is not installed in this cluster. Either install Traefik (see chart README Prerequisites) or switch to standard Ingress: --set ingressRoute.enabled=false --set ingress.enabled=true." -}}
    {{- end -}}
  {{- end -}}
{{- end -}}
{{- if and .Values.redpanda.enabled (not .Values.redpanda.external.enabled) -}}
  {{/* The bundled broker config has no seed servers and every pod advertises
       redpanda-0, so extra replicas each form their own one-broker cluster. */}}
  {{- $replicasKey := ternary "replicaCount.redpanda" "redpanda.replicas" (not (empty .Values.replicaCount.redpanda)) -}}
  {{- $replicas := .Values.replicaCount.redpanda | default .Values.redpanda.replicas | int -}}
  {{- if gt $replicas 1 -}}
    {{- fail (printf "\n\n%s is %d, but the bundled Redpanda only runs as a single broker: extra replicas would each start their own separate cluster. Set it back to 1, or run a multi-broker cluster outside the chart and point the services at it with redpanda.external.enabled=true and redpanda.external.brokers." $replicasKey $replicas) -}}
  {{- end -}}
  {{/* The services have no Kafka TLS client settings, so they would speak
       plaintext to a TLS-only listener and never connect. */}}
  {{- if .Values.redpanda.tls.enabled -}}
    {{- fail "\n\nredpanda.tls.enabled is not supported: the Shoehorn services connect to the bundled Redpanda over plaintext and cannot reach a TLS-only listener. Set redpanda.tls.enabled=false. To keep other workloads off the broker, set redpanda.networkPolicy.enabled=true." -}}
  {{- end -}}
{{- end -}}
{{- if eq .Values.auth.provider "zitadel" -}}
  {{- if not .Values.auth.zitadel.projectId -}}
    {{- fail "\n\nauth.zitadel.projectId is required when auth.provider is 'zitadel'." -}}
  {{- end -}}
  {{- $_ := include "shoehorn.publicId" (list .Values.auth.zitadel.projectId "auth.zitadel.projectId") -}}
  {{- if eq (toString .Values.auth.zitadel.projectId) "YOUR_PROJECT_ID" -}}
    {{- fail "\n\nauth.zitadel.projectId still has the example placeholder 'YOUR_PROJECT_ID'. Set it to the project ID from your Zitadel console." -}}
  {{- end -}}
  {{- if not .Values.auth.zitadel.clientId -}}
    {{- fail "\n\nauth.zitadel.clientId is required when auth.provider is 'zitadel'." -}}
  {{- end -}}
  {{- $_ := include "shoehorn.publicId" (list .Values.auth.zitadel.clientId "auth.zitadel.clientId") -}}
  {{- if eq (toString .Values.auth.zitadel.clientId) "YOUR_CLIENT_ID" -}}
    {{- fail "\n\nauth.zitadel.clientId still has the example placeholder 'YOUR_CLIENT_ID'. Set it to the OIDC client ID from your Zitadel app." -}}
  {{- end -}}
  {{- if not .Values.auth.zitadel.externalUrl -}}
    {{- fail "\n\nauth.zitadel.externalUrl is required when auth.provider is 'zitadel'." -}}
  {{- end -}}
  {{- if contains "YOUR_INSTANCE" .Values.auth.zitadel.externalUrl -}}
    {{- fail "\n\nauth.zitadel.externalUrl still contains the example placeholder 'YOUR_INSTANCE'. Set it to your Zitadel hostname (e.g. https://acme-corp.zitadel.cloud)." -}}
  {{- end -}}
{{- end -}}
{{- if eq .Values.auth.provider "okta" -}}
  {{- if not .Values.auth.okta.domain -}}
    {{- fail "\n\nauth.okta.domain is required when auth.provider is 'okta'." -}}
  {{- end -}}
  {{- if eq .Values.auth.okta.domain "your-org.okta.com" -}}
    {{- fail "\n\nauth.okta.domain still has the example placeholder 'your-org.okta.com'. Set it to your Okta org domain (e.g. acme.okta.com or acme.oktapreview.com)." -}}
  {{- end -}}
  {{- if not .Values.auth.okta.clientId -}}
    {{- fail "\n\nauth.okta.clientId is required when auth.provider is 'okta'." -}}
  {{- end -}}
  {{- if eq .Values.auth.okta.clientId "0oaXXXXXXXXXXXXXX" -}}
    {{- fail "\n\nauth.okta.clientId still has the example placeholder '0oaXXXXXXXXXXXXXX'. Set it to the Client ID from your Okta app integration." -}}
  {{- end -}}
{{- end -}}
{{- if eq .Values.auth.provider "entra-id" -}}
  {{- if not .Values.auth.entraId.tenantId -}}
    {{- fail "\n\nauth.entraId.tenantId is required when auth.provider is 'entra-id'." -}}
  {{- end -}}
  {{- if not .Values.auth.entraId.clientId -}}
    {{- fail "\n\nauth.entraId.clientId is required when auth.provider is 'entra-id'." -}}
  {{- end -}}
{{- end -}}
{{- end -}}

{{/*
Typed-ref secret environment variable.

Each credential lives under its owner block as a `*SecretRef` shaped like
Kubernetes' native valueFrom.secretKeyRef:

  database:
    passwordSecretRef:
      name: shoehorn-db          # optional if secret.defaultName is set
      key:  db_password           # required if the env var is required

The helper resolves `name` to `ref.name` first, then falls back to
`secret.defaultName`.

Usage (required ref):
  {{- include "shoehorn.secretRef" (dict
       "env"  "DB_PASSWORD"
       "ref"  .Values.database.passwordSecretRef
       "root" .) | nindent 8 }}

Usage (optional ref, omits the env var if `ref.key` is unset):
  {{- include "shoehorn.secretRef" (dict
       "env"  "UPCLOUD_TOKEN"
       "ref"  .Values.cloudProviders.upcloud.tokenSecretRef
       "root" .
       "optional" true) | nindent 8 }}

Behavior:
  1. If ref.key is non-empty: emit valueFrom.secretKeyRef (resolved name + key).
  2. Else if optional: emit nothing.
  3. Else: fail with a clear error pointing at the env var.
*/}}
{{- define "shoehorn.secretRef" -}}
{{- $env := required "shoehorn.secretRef: env is required" .env -}}
{{- $optional := .optional | default false -}}
{{- $key := "" -}}
{{- $refName := "" -}}
{{- if .ref -}}
{{- $key = (get .ref "key") | default "" -}}
{{- $refName = (get .ref "name") | default "" -}}
{{- end -}}
{{- $defaultName := (get (.root.Values.secret | default dict) "defaultName") | default "" -}}
{{- $name := $refName | default $defaultName -}}
{{- if $key -}}
{{- if not $name -}}
{{- fail (printf "\n\nCannot resolve secret name for env %s.\nSet the *SecretRef.name field or set secret.defaultName at the top level.\n" $env) -}}
{{- end }}
- name: {{ $env }}
  valueFrom:
    secretKeyRef:
      name: {{ $name }}
      key: {{ $key }}
{{- else if not $optional -}}
{{- fail (printf "\n\nMissing required SecretRef for env %s.\nSet the corresponding *SecretRef.key in values, or set secret.defaultName and provide a key.\nSee the chart README 'Secret configuration' section for the full list of *SecretRef paths.\n" $env) -}}
{{- end -}}
{{- end -}}

{{/*
Extra volumes. Renders user-provided extraVolumes list.
Usage: {{- include "shoehorn.extraVolumes" . | nindent 6 }}
*/}}
{{- define "shoehorn.extraVolumes" -}}
{{- range .Values.extraVolumes }}
- {{- toYaml . | nindent 2 }}
{{- end }}
{{- end -}}

{{/*
Extra volume mounts. Renders user-provided extraVolumeMounts list.
Usage: {{- include "shoehorn.extraVolumeMounts" . | nindent 8 }}
*/}}
{{/*
The API and MCP routes' request timeout: "40s" when an upgrade's reused values
lack the key, nothing when it's set to "" (the gateway's own default).
*/}}
{{- define "shoehorn.apiRequestTimeout" -}}
{{- if hasKey .Values.httpRoute "apiRequestTimeout" -}}
{{- .Values.httpRoute.apiRequestTimeout -}}
{{- else -}}
40s
{{- end -}}
{{- end -}}

{{- define "shoehorn.extraVolumeMounts" -}}
{{- range .Values.extraVolumeMounts }}
- {{- toYaml . | nindent 2 }}
{{- end }}
{{- end -}}
