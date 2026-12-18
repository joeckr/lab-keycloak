{{- define "lab-keycloak.secretName" -}}
{{- if .Values.secret.existingSecret -}}
{{- .Values.secret.existingSecret -}}
{{- else -}}
{{- printf "%s-secret" (.Values.keycloak.fullnameOverride | default "keycloak") -}}
{{- end -}}
{{- end -}}
