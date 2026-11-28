{{/*
CA for the bundled Meilisearch when the chart issues its certificate
(meilisearch.tls.enabled with createCertificate). That certificate is signed
by a private CA, and the services verify Meilisearch against the system trust
store. SSL_CERT_DIR adds the CA while keeping the system directory, so public
endpoints such as the identity provider still verify. An external Meilisearch,
or a certificate the operator supplies, is not handled here.
*/}}
{{- define "shoehorn.meilisearchCaConfigured" -}}
{{- $m := .Values.meilisearch -}}
{{- if and $m.enabled (not $m.external.enabled) $m.tls.enabled $m.tls.createCertificate }}true{{ end -}}
{{- end }}

{{- define "shoehorn.meilisearchCaEnv" -}}
{{- if include "shoehorn.meilisearchCaConfigured" . }}
- name: SSL_CERT_DIR
  value: "/etc/shoehorn/meilisearch-ca:/etc/ssl/certs"
{{- end }}
{{- end }}

{{- define "shoehorn.meilisearchCaVolumeMounts" -}}
{{- if include "shoehorn.meilisearchCaConfigured" . }}
- name: meilisearch-ca
  mountPath: /etc/shoehorn/meilisearch-ca
  readOnly: true
{{- end }}
{{- end }}

{{- define "shoehorn.meilisearchCaVolumes" -}}
{{- if include "shoehorn.meilisearchCaConfigured" . }}
- name: meilisearch-ca
  secret:
    secretName: {{ include "shoehorn.fullname" . }}-meilisearch-tls-cert
    items:
      - key: ca.crt
        path: ca.crt
    defaultMode: 0444
{{- end }}
{{- end }}
