{{/*
ADDONS_HTTPS_PROXY for the API. The addons block can be missing on --reuse-values upgrades.
The URL is checked here, not in the schema: a schema error would print a password in it.
*/}}
{{- define "shoehorn.addonsHttpsProxyEnv" -}}
{{- $addons := .Values.addons | default dict -}}
{{- $proxy := get $addons "httpsProxy" | default "" | toString -}}
{{- $ref := get $addons "httpsProxySecretRef" | default dict -}}
{{- if and $proxy (not (regexMatch "^https?://[A-Za-z0-9.-]+(:[0-9]{1,5})?/?$" $proxy)) }}
{{- fail "\n\naddons.httpsProxy must be an http or https URL with a host name or IPv4 address and an optional port, such as http://proxy.example.com:3128. Put a proxy URL with a password in a Secret and name it in addons.httpsProxySecretRef.\n" }}
{{- end }}
{{- if and (get $ref "name") (not (get $ref "key")) }}
{{- fail "\n\naddons.httpsProxySecretRef: set its key, the entry in the Secret that holds the proxy URL.\n" }}
{{- end }}
{{- if get $ref "key" }}
{{- include "shoehorn.secretRef" (dict "env" "ADDONS_HTTPS_PROXY" "ref" $ref "root" .) }}
{{- else if $proxy }}
- name: ADDONS_HTTPS_PROXY
  value: {{ $proxy | quote }}
{{- end }}
{{- end }}
