{{/*
Expand the name of the chart.
*/}}
{{- define "core.name" -}}
{{- default .Chart.Name .Values.nameOverride | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Create a default fully qualified app name.
We truncate at 63 chars because some Kubernetes name fields are limited to this (by the DNS naming spec).
If release name contains chart name it will be used as a full name.
*/}}
{{- define "core.fullname" -}}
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
{{- define "core.chart" -}}
{{- printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Common labels
*/}}
{{- define "core.labels" -}}
helm.sh/chart: {{ include "core.chart" . }}
{{ include "core.selectorLabels" . }}
{{- if .Chart.AppVersion }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
{{- end }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
{{- if .Values.multiTenancy.enabled }}
{{- if .Values.multiTenancy.tenantId }}
app.kubernetes.io/tenant: {{ .Values.multiTenancy.tenantId | quote }}
{{- end }}
{{- with .Values.multiTenancy.labels }}
{{ toYaml . }}
{{- end }}
{{- end }}
{{- end }}

{{/*
Selector labels
*/}}
{{- define "core.selectorLabels" -}}
app.kubernetes.io/name: {{ include "core.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- if .Values.multiTenancy.enabled }}
{{- if .Values.multiTenancy.tenantId }}
app.kubernetes.io/tenant: {{ .Values.multiTenancy.tenantId | quote }}
{{- end }}
{{- end }}
{{- end }}

{{/*
Create the name of the service account to use
*/}}
{{- define "core.serviceAccountName" -}}
{{- if .Values.serviceAccount.create }}
{{- default (include "core.fullname" .) .Values.serviceAccount.name }}
{{- else }}
{{- default "default" .Values.serviceAccount.name }}
{{- end }}
{{- end }}

{{/*
PostgreSQL hostname
*/}}
{{- define "core.postgresql.host" -}}
{{- if .Values.postgresql.external.enabled }}
{{- .Values.postgresql.external.host }}
{{- else }}
{{- printf "%s-postgresql" (include "core.fullname" .) }}
{{- end }}
{{- end }}

{{/*
PostgreSQL port
*/}}
{{- define "core.postgresql.port" -}}
{{- if .Values.postgresql.external.enabled }}
{{- .Values.postgresql.external.port }}
{{- else }}
5432
{{- end }}
{{- end }}

{{/*
PostgreSQL database name
*/}}
{{- define "core.postgresql.database" -}}
{{- if .Values.postgresql.external.enabled }}
{{- .Values.postgresql.external.database }}
{{- else }}
opennms
{{- end }}
{{- end }}

{{/*
PostgreSQL secret name
*/}}
{{- define "core.postgresql.secretName" -}}
{{- if .Values.postgresql.auth.existingSecret -}}
{{- .Values.postgresql.auth.existingSecret -}}
{{- else -}}
{{- printf "%s-postgresql" (include "core.fullname" .) -}}
{{- end -}}
{{- end -}}

{{/*
PostgreSQL username key in secret
*/}}
{{- define "core.postgresql.usernameKey" -}}
{{- if .Values.postgresql.auth.existingSecret -}}
{{- .Values.postgresql.auth.existingSecretUsernameKey -}}
{{- else -}}
username
{{- end -}}
{{- end -}}

{{/*
PostgreSQL password key in secret
*/}}
{{- define "core.postgresql.passwordKey" -}}
{{- if .Values.postgresql.auth.existingSecret -}}
{{- .Values.postgresql.auth.existingSecretPasswordKey -}}
{{- else -}}
password
{{- end -}}
{{- end -}}

{{/*
PostgreSQL JDBC URL
*/}}
{{- define "core.postgresql.jdbcUrl" -}}
{{- if .Values.postgresql.advanced.customJdbcUrl }}
{{- .Values.postgresql.advanced.customJdbcUrl }}
{{- else }}
{{- $host := include "core.postgresql.host" . -}}
{{- $port := include "core.postgresql.port" . -}}
{{- $database := include "core.postgresql.database" . -}}
{{- $params := "" -}}
{{- if .Values.postgresql.ssl.enabled }}
{{- $params = printf "sslmode=%s" .Values.postgresql.ssl.mode -}}
{{- end }}
{{- if .Values.postgresql.external.parameters }}
{{- if $params }}
{{- $params = printf "%s&%s" $params .Values.postgresql.external.parameters -}}
{{- else }}
{{- $params = .Values.postgresql.external.parameters -}}
{{- end }}
{{- end }}
{{- if .Values.postgresql.advanced.jdbcParameters }}
{{- range $key, $value := .Values.postgresql.advanced.jdbcParameters }}
{{- if $params }}
{{- $params = printf "%s&%s=%v" $params $key $value -}}
{{- else }}
{{- $params = printf "%s=%v" $key $value -}}
{{- end }}
{{- end }}
{{- end }}
{{- if $params }}
{{- printf "jdbc:postgresql://%s:%s/%s?%s" $host $port $database $params }}
{{- else }}
{{- printf "jdbc:postgresql://%s:%s/%s" $host $port $database }}
{{- end }}
{{- end }}
{{- end }}

{{/*
Grafana configuration helpers
*/}}
{{- define "core.grafana.secretName" -}}
{{- if .Values.grafana.auth.existingSecret }}
{{- .Values.grafana.auth.existingSecret }}
{{- else }}
{{- printf "%s-grafana" (include "core.fullname" .) }}
{{- end }}
{{- end }}

{{- define "core.grafana.url" -}}
{{- .Values.grafana.url | default "http://grafana:3000" }}
{{- end }}

{{- define "core.grafana.datasourceName" -}}
{{- .Values.grafana.datasource.name | default "OpenNMS" }}
{{- end }}

{{- define "core.grafana.datasourceType" -}}
{{- .Values.grafana.datasource.type | default "opennms-helm-datasource" }}
{{- end }}

{{- define "core.grafana.datasourceUrl" -}}
{{- if .Values.grafana.datasource.url }}
{{- .Values.grafana.datasource.url }}
{{- else }}
{{- printf "http://%s:8980/opennms" (include "core.fullname" .) }}
{{- end }}
{{- end }}

{{- define "core.grafana.dashboardFolder" -}}
{{- .Values.grafana.dashboards.folder | default "OpenNMS" }}
{{- end }}

{{/*
Kafka secret helpers
*/}}
{{- define "core.kafka.secretName" -}}
{{- if .Values.kafka.auth.existingSecret -}}
{{- .Values.kafka.auth.existingSecret -}}
{{- else -}}
{{- printf "%s-kafka" (include "core.fullname" .) -}}
{{- end -}}
{{- end -}}

{{- define "core.kafka.usernameKey" -}}
{{- if .Values.kafka.auth.existingSecret -}}
{{- .Values.kafka.auth.existingSecretUsernameKey -}}
{{- else -}}
username
{{- end -}}
{{- end -}}

{{- define "core.kafka.passwordKey" -}}
{{- if .Values.kafka.auth.existingSecret -}}
{{- .Values.kafka.auth.existingSecretPasswordKey -}}
{{- else -}}
password
{{- end -}}
{{- end -}}

{{/*
Kafka topic name with optional multi-tenancy prefix.
When multiTenancy.enabled and tenantId is set, returns "{tenantId}.{topic}".
Otherwise returns the topic name unchanged.
Usage: {{ include "core.kafka.topicName" (list . .Values.kafka.topics.events) }}
*/}}
{{- define "core.kafka.topicName" -}}
{{- $ctx := index . 0 -}}
{{- $topic := index . 1 -}}
{{- if and $ctx.Values.multiTenancy.enabled $ctx.Values.multiTenancy.tenantId -}}
{{- printf "%s.%s" $ctx.Values.multiTenancy.tenantId $topic -}}
{{- else -}}
{{- $topic -}}
{{- end -}}
{{- end -}}

{{/*
Returns "true" if any enabled plugin defines boot or config files, empty string otherwise.
Used to conditionally create the plugin ConfigMap and its volume/mount.
*/}}
{{- define "core.plugins.hasConfigFiles" -}}
{{- $result := "" -}}
{{- range .Values.plugins.list -}}
{{- if .enabled -}}
{{- if or .bootFiles .configFiles -}}
{{- $result = "true" -}}
{{- end -}}
{{- end -}}
{{- end -}}
{{- $result -}}
{{- end -}}
