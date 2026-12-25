{{/*
CA for advisory reads (crawler.advisories.caSecretRef), for a proxy that
re-signs TLS. Mounted into the crawler only, which makes the calls, at a fixed
path it reads from ADVISORIES_CA_FILE. A release whose values lack the block
(an upgrade with --reuse-values) mounts nothing.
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
The plain proxy URL, refused unless it's the form the crawler accepts. Checked
here and not in values.schema.json: a schema error quotes the refused value, and
this one can hold a password. Never print the value in the message.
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
