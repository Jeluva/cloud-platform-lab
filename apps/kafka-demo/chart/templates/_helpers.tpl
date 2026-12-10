{{- define "kafka-demo.labels" -}}
app.kubernetes.io/name: kafka-demo
app.kubernetes.io/instance: {{ .root.Release.Name }}
app.kubernetes.io/component: {{ .role }}
app.kubernetes.io/managed-by: {{ .root.Release.Service }}
{{- end }}
