{{/*
TLS from the services to external Kafka or Redpanda brokers
(redpanda.external.tls). The services read REDPANDA_TLS_ENABLED and the three
REDPANDA_TLS_*_FILE paths. The bundled broker stays plaintext, so this only
applies with redpanda.external.enabled.
*/}}
{{- define "shoehorn.redpandaTlsEnabled" -}}
{{- $tls := (.Values.redpanda.external | default dict).tls | default dict -}}
{{- if (get $tls "enabled") -}}
{{- if not .Values.redpanda.external.enabled -}}
{{- fail "\n\nredpanda.external.tls.enabled needs redpanda.external.enabled=true: it is TLS to external brokers. The bundled broker is plaintext.\n" -}}
{{- end -}}
true
{{- end -}}
{{- end }}

{{- define "shoehorn.redpandaTlsCaConfigured" -}}
{{- if include "shoehorn.redpandaTlsEnabled" . -}}
{{- $ref := .Values.redpanda.external.tls.caSecretRef | default dict -}}
{{- if (get $ref "key") }}true{{ end -}}
{{- end -}}
{{- end }}

{{- define "shoehorn.redpandaTlsClientCertConfigured" -}}
{{- if include "shoehorn.redpandaTlsEnabled" . -}}
{{- $ref := .Values.redpanda.external.tls.clientCertSecretRef | default dict -}}
{{- $cert := get $ref "certKey" -}}
{{- $key := get $ref "keyKey" -}}
{{- if and $cert $key -}}
true
{{- else if or $cert $key -}}
{{- fail "\n\nredpanda.external.tls.clientCertSecretRef: set both certKey and keyKey, or neither.\n" -}}
{{- end -}}
{{- end -}}
{{- end }}

{{- define "shoehorn.redpandaTlsEnv" -}}
{{- if include "shoehorn.redpandaTlsEnabled" . }}
- name: REDPANDA_TLS_ENABLED
  value: "true"
{{- if include "shoehorn.redpandaTlsCaConfigured" . }}
- name: REDPANDA_TLS_CA_FILE
  value: "/etc/shoehorn/redpanda-ca/ca.crt"
{{- end }}
{{- if include "shoehorn.redpandaTlsClientCertConfigured" . }}
- name: REDPANDA_TLS_CERT_FILE
  value: "/etc/shoehorn/redpanda-client/tls.crt"
- name: REDPANDA_TLS_KEY_FILE
  value: "/etc/shoehorn/redpanda-client/tls.key"
{{- end }}
{{- end }}
{{- end }}

{{/* True when a Secret has to be mounted for it. */}}
{{- define "shoehorn.redpandaTlsFilesConfigured" -}}
{{- if or (include "shoehorn.redpandaTlsCaConfigured" .) (include "shoehorn.redpandaTlsClientCertConfigured" .) }}true{{ end -}}
{{- end }}

{{- define "shoehorn.redpandaTlsVolumeMounts" -}}
{{- if include "shoehorn.redpandaTlsCaConfigured" . }}
- name: redpanda-ca
  mountPath: /etc/shoehorn/redpanda-ca
  readOnly: true
{{- end }}
{{- if include "shoehorn.redpandaTlsClientCertConfigured" . }}
- name: redpanda-client
  mountPath: /etc/shoehorn/redpanda-client
  readOnly: true
{{- end }}
{{- end }}

{{- define "shoehorn.redpandaTlsVolumes" -}}
{{- $default := (.Values.secret | default dict).defaultName | default "" }}
{{- if include "shoehorn.redpandaTlsCaConfigured" . }}
{{- $ref := .Values.redpanda.external.tls.caSecretRef }}
{{- $name := (get $ref "name") | default $default }}
{{- if not $name }}
{{- fail "\n\nredpanda.external.tls.caSecretRef: set its name, or secret.defaultName at the top level.\n" }}
{{- end }}
- name: redpanda-ca
  secret:
    secretName: {{ $name }}
    items:
      - key: {{ get $ref "key" }}
        path: ca.crt
    defaultMode: 0444
{{- end }}
{{- if include "shoehorn.redpandaTlsClientCertConfigured" . }}
{{- $ref := .Values.redpanda.external.tls.clientCertSecretRef }}
{{- $name := (get $ref "name") | default $default }}
{{- if not $name }}
{{- fail "\n\nredpanda.external.tls.clientCertSecretRef: set its name, or secret.defaultName at the top level.\n" }}
{{- end }}
- name: redpanda-client
  secret:
    secretName: {{ $name }}
    items:
      - key: {{ get $ref "certKey" }}
        path: tls.crt
      - key: {{ get $ref "keyKey" }}
        path: tls.key
    defaultMode: 0440
{{- end }}
{{- end }}
