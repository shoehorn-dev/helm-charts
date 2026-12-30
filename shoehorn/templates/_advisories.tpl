{{/*
CA for advisory reads. The block can be missing on --reuse-values upgrades.
*/}}
{{- define "shoehorn.advisoriesCaConfigured" -}}
{{- $advisories := .Values.crawler.advisories | default dict -}}
{{- $ref := get $advisories "caSecretRef" | default dict -}}
{{- if (get $ref "key") }}true{{ end -}}
{{- end }}

{{- define "shoehorn.advisoriesCaFile" -}}
{{- if include "shoehorn.advisoriesCaConfigured" . }}/etc/shoehorn/advisories-ca/ca.crt{{ end -}}
{{- end }}

{{/*
Checked here, not in the schema: a schema error would print a password in the URL.
*/}}
{{- define "shoehorn.advisoriesHttpsProxy" -}}
{{- $proxy := get (.Values.crawler.advisories | default dict) "httpsProxy" | default "" | toString -}}
{{- if and $proxy (not (regexMatch "^https?://[A-Za-z0-9.-]+(:[0-9]{1,5})?/?$" $proxy)) }}
{{- fail "\n\ncrawler.advisories.httpsProxy must be an http or https URL with a host name or IPv4 address and an optional port, such as http://proxy.example.com:3128. Put a proxy URL with a password in a Secret and name it in crawler.advisories.httpsProxySecretRef.\n" }}
{{- end }}
{{- $proxy -}}
{{- end }}

{{- define "shoehorn.advisoriesCaVolumeMounts" -}}
{{- if include "shoehorn.advisoriesCaConfigured" . }}
- name: advisories-ca
  mountPath: /etc/shoehorn/advisories-ca
  readOnly: true
{{- end }}
{{- end }}

{{- define "shoehorn.advisoriesCaVolumes" -}}
{{- if include "shoehorn.advisoriesCaConfigured" . }}
{{- $ref := .Values.crawler.advisories.caSecretRef }}
{{- $name := (get $ref "name") | default ((.Values.secret | default dict).defaultName | default "") }}
{{- if not $name }}
{{- fail "\n\ncrawler.advisories.caSecretRef: set its name, or secret.defaultName at the top level.\n" }}
{{- end }}
- name: advisories-ca
  secret:
    secretName: {{ $name }}
    items:
      - key: {{ get $ref "key" }}
        path: ca.crt
    defaultMode: 0444
{{- end }}
{{- end }}
