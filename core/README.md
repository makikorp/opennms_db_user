# OpenNMS Core Helm Chart

Helm chart for deploying OpenNMS Horizon - enterprise-grade open-source network monitoring and management platform.

## Overview

OpenNMS Core is the central monitoring and alarm management system for network operations. This chart deploys OpenNMS Horizon in Kubernetes with support for:

- **Multi-protocol monitoring**: SNMP, ICMP, HTTP, DNS, and 200+ other protocols
- **Event and alarm management**: Real-time event processing and correlation
- **Performance metrics collection**: Time-series data collection and storage
- **Grafana integration**: Pre-built dashboards for visualization
- **Kafka streaming**: Event/alarm publishing for external systems
- **Multi-tenancy**: Deploy multiple isolated OpenNMS instances
- **High availability**: Auto-scaling and pod disruption budgets
- **Enterprise-ready**: RBAC, network policies, security context constraints

## Prerequisites

- Kubernetes 1.19+
- Helm 3.2.0+
- PostgreSQL 14+ (external - managed separately)
- PV provisioner support (if persistence is required)

## Installation

### Basic Installation

```bash
helm install opennms-core ./core \
  --namespace opennms \
  --create-namespace \
  --set postgresql.external.host=postgres-server \
  --set postgresql.auth.password=myPassword
```

### With Values File

Create `core-values.yaml`:

```yaml
postgresql:
  external:
    enabled: true
    host: "postgres.example.com"
    port: 5432
    database: "opennms"
  
  auth:
    username: "opennms"
    password: "securePassword"
    # OR use existing secret:
    # existingSecret: "pg-credentials"

# Enable Kafka for event streaming
kafka:
  enabled: true
  bootstrapServers: "kafka-1:9092,kafka-2:9092,kafka-3:9092"
  topics:
    events: "opennms-events"
    alarms: "opennms-alarms"
    nodes: "opennms-nodes"

# Enable Grafana integration
grafana:
  enabled: true
  url: "http://grafana:3000"
  auth:
    apiToken: "your-grafana-api-token"

# Resource allocation
resources:
  requests:
    cpu: 500m
    memory: 2Gi
  limits:
    cpu: 2000m
    memory: 4Gi

# Gateway API routing
gateway:
  enabled: true
  name: "my-gateway"
  sectionName: "https"
  hosts:
    - opennms.example.com
  rootRedirect: true
  paths:
    - path: /opennms
      pathType: PathPrefix
```

Deploy:
```bash
helm install opennms-core ./core \
  --namespace opennms \
  --values core-values.yaml
```

## Configuration

### PostgreSQL Database

| Parameter | Description | Default |
|-----------|-------------|---------|
| `postgresql.external.enabled` | Use external PostgreSQL instance | `true` |
| `postgresql.external.host` | PostgreSQL hostname | `""` |
| `postgresql.external.port` | PostgreSQL port | `5432` |
| `postgresql.external.database` | Database name | `opennms` |
| `postgresql.auth.username` | Database username | `opennms` |
| `postgresql.auth.password` | Database password | `""` |
| `postgresql.auth.existingSecret` | Use existing secret for credentials | `""` |
| `postgresql.connectionPool.minSize` | Min connection pool size | `10` |
| `postgresql.connectionPool.maxSize` | Max connection pool size | `50` |
| `postgresql.ssl.enabled` | Enable SSL connection | `false` |

### Core Configuration

| Parameter | Description | Default |
|-----------|-------------|---------|
| `updateStrategy.type` | StatefulSet update strategy (`RollingUpdate` or `OnDelete`). `RollingUpdate` (default) terminates the existing pod before starting the replacement, which is safe for `ReadWriteOnce` PVCs. Use `OnDelete` to control pod replacement manually. | `RollingUpdate` |
| `image.repository` | OpenNMS image repository | `opennms/horizon` |
| `image.tag` | Image version (empty = use appVersion) | `""` |
| `image.pullPolicy` | Image pull policy | `IfNotPresent` |
| `service.type` | Kubernetes service type | `ClusterIP` |
| `service.port` | Service port | `8980` |
| `startupProbe` | Probe used to keep Core out of service endpoints until the port is accepting connections | TCP on `http` port |
| `extraEnv` | Additional environment variables injected into the core container. Accepts the full Kubernetes `env` entry spec — plain `value`, `secretKeyRef`, `configMapKeyRef`, `fieldRef`, etc. | `[]` |
| `initContainers` | Additional init containers to run before the main OpenNMS container. Useful for pre-flight checks, secret injection, or one-time setup tasks. | `[]` |
| `extraContainers` | Additional sidecar containers to run alongside the main OpenNMS container. Useful for log shippers, metrics exporters, or debug containers. | `[]` |
| `terminationGracePeriodSeconds` | Seconds Kubernetes waits after SIGTERM before sending SIGKILL. Should be long enough for the preStop hook to run `/opt/opennms/bin/stop`. | `300` |
| `topologySpreadConstraints` | Spread pods across failure domains (zones, nodes). See [topology spread constraints](https://kubernetes.io/docs/concepts/scheduling-eviction/topology-spread-constraints/). | `[]` |

### Kafka Integration

| Parameter | Description | Default |
|-----------|-------------|---------|
| `kafka.enabled` | Enable Kafka support | `false` |
| `kafka.bootstrapServers` | Kafka bootstrap servers | `""` |
| `kafka.topics.events` | Events topic | `opennms-events` |
| `kafka.topics.alarms` | Alarms topic | `opennms-alarms` |
| `kafka.topics.nodes` | Nodes topic | `opennms-nodes` |
| `kafka.topics.metrics` | Metrics topic (for Sentinel) | `opennms-metrics` |
| `kafka.auth.mechanism` | Auth mechanism (PLAIN, SCRAM-SHA-512) | `""` |
| `kafka.ssl.enabled` | Enable SSL/TLS | `false` |

### Grafana Integration

| Parameter | Description | Default |
|-----------|-------------|---------|
| `grafana.enabled` | Enable Grafana integration | `false` |
| `grafana.url` | Grafana server URL | `http://grafana:3000` |
| `grafana.auth.apiToken` | Grafana API token | `""` |
| `grafana.datasource.enabled` | Auto-provision datasource | `true` |
| `grafana.dashboards.enabled` | Auto-provision dashboards | `true` |
| `grafana.dashboards.folder` | Grafana folder name | `OpenNMS` |

### Additional Ports

All ports are disabled by default. Enable any combination independently.

| Parameter | Description | Default |
|-----------|-------------|---------|
| `ports.snmpTraps.enabled` | Expose SNMP trap receiver — Core processes inbound traps directly without a Minion | `false` |
| `ports.snmpTraps.port` | UDP port for SNMP traps | `1162` |
| `ports.syslog.enabled` | Expose syslog receiver | `false` |
| `ports.syslog.port` | UDP port for syslog | `10514` |
| `ports.karafSsh.enabled` | Expose Karaf SSH shell (ops/debugging without `kubectl exec`) | `false` |
| `ports.karafSsh.port` | TCP port for Karaf SSH | `8101` |
| `ports.jmx.enabled` | Expose JMX (needed for external tools such as a Prometheus JMX exporter sidecar) | `false` |
| `ports.jmx.port` | TCP port for JMX | `18980` |
| `ports.activemq.enabled` | Expose embedded ActiveMQ broker (only if something outside the pod needs a direct MQ connection) | `false` |
| `ports.activemq.port` | TCP port for ActiveMQ | `61616` |

### Ingress & Networking

| Parameter | Description | Default |
|-----------|-------------|---------|
| `gateway.enabled` | Enable Gateway API HTTPRoute | `false` |
| `gateway.name` | Gateway resource name to attach to | `""` |
| `gateway.namespace` | Namespace of the Gateway resource | `""` |
| `gateway.sectionName` | Specific listener section name (e.g. `https`) | `""` |
| `gateway.hosts` | Hostnames to match | `[opennms.example.com]` |
| `gateway.paths` | Path rules (`path` + `pathType`) | `[{path: /opennms, pathType: PathPrefix}]` |
| `gateway.rootRedirect` | Add a 301 redirect from `/` to `/opennms` | `true` |
| `route.enabled` | Enable OpenShift Route | `false` |
| `route.host` | Hostname for the route (auto-generated if empty) | `""` |
| `route.path` | Path for the route | `""` |
| `route.annotations` | Annotations for the route | `{}` |
| `route.tls` | TLS configuration (e.g. `termination: edge`) | `{}` |
| `route.wildcardPolicy` | Wildcard policy (`None` or `Subdomain`) | `None` |
| `networkPolicy.enabled` | Enable network policies | `false` |

### Pod Disruption Budget

| Parameter | Description | Default |
|-----------|-------------|---------|
| `podDisruptionBudget.enabled` | Enable PDB | `false` |
| `podDisruptionBudget.minAvailable` | Minimum available pods | `1` |

### Storage / Volumes

> **ReadWriteOnce and update strategy**: volumes with `accessMode: ReadWriteOnce` can only be mounted by one pod at a time. The StatefulSet's `RollingUpdate` strategy terminates the existing pod before starting the replacement, so the PVC is always released before the new pod attempts to mount it. This is safe by default. Use `updateStrategy.type: OnDelete` if you need manual control over when the replacement pod starts.

> **`karafDataVolume` + `karaf.cleanAll`**: when both are enabled, an init container wipes the contents of `/opt/opennms/data` before OpenNMS starts (instead of letting OpenNMS delete the directory, which fails because it is a mount point). `KARAF_CLEAN_ALL` is automatically set to `false` in the main container in this case.

| Parameter | Description | Default |
|-----------|-------------|---------|
| `karafDataVolume.enabled` | Enable PVC for Karaf runtime data (`/opt/opennms/data`). Prevents startup failures after unclean pod shutdown caused by missing Karaf Maven cache or Jetty JSP scratch files. When enabled alongside `karaf.cleanAll: true`, a `karaf-clean-data` init container wipes the directory contents on each startup instead. | `false` |
| `karafDataVolume.name` | PVC name | `opennms-karaf-data-volume` |
| `karafDataVolume.mountPath` | Mount path inside the container | `/opt/opennms/data` |
| `karafDataVolume.storageClass` | Storage class; empty uses cluster default | `""` |
| `karafDataVolume.size` | PVC storage request | `5Gi` |
| `karafDataVolume.accessMode` | PVC access mode | `ReadWriteOnce` |
| `dataVolume.enabled` | Enable PVC for OpenNMS data (RRD files, alarms, events) | `false` |
| `dataVolume.name` | PVC name | `opennms-data-volume` |
| `dataVolume.mountPath` | Mount path inside the container | `/opennms-data` |
| `dataVolume.storageClass` | Storage class; empty uses cluster default | `""` |
| `dataVolume.size` | PVC storage request | `10Gi` |
| `dataVolume.accessMode` | PVC access mode | `ReadWriteOnce` |
| `etcArchiveVolume.enabled` | Enable PVC for etc/datacollection config archive | `false` |
| `etcArchiveVolume.name` | PVC name | `opennms-etc-archive-volume` |
| `etcArchiveVolume.mountPath` | Mount path inside the container | `/opt/opennms/etc_archive` |
| `etcArchiveVolume.storageClass` | Storage class; empty uses cluster default | `""` |
| `etcArchiveVolume.size` | PVC storage request | `1Gi` |
| `etcArchiveVolume.accessMode` | PVC access mode | `ReadWriteOnce` |
| `requisitionVolume.enabled` | Enable PVC for requisition files used in node/service provisioning | `true` |
| `requisitionVolume.name` | PVC name | `opennms-requisition-volume` |
| `requisitionVolume.mountPath` | Mount path inside the container | `/opt/opennms/etc/imports` |
| `requisitionVolume.storageClass` | Storage class; empty uses cluster default | `""` |
| `requisitionVolume.size` | PVC storage request | `1Gi` |
| `requisitionVolume.accessMode` | PVC access mode (`ReadWriteMany` for shared storage across replicas) | `ReadWriteOnce` |
| `logsVolume.enabled` | Enable PVC for OpenNMS log files | `false` |
| `logsVolume.name` | PVC name | `opennms-logs-volume` |
| `logsVolume.mountPath` | Mount path inside the container | `/opt/opennms/log` |
| `logsVolume.storageClass` | Storage class; empty uses cluster default | `""` |
| `logsVolume.size` | PVC storage request | `1Gi` |
| `logsVolume.accessMode` | PVC access mode (`ReadWriteMany` for shared log aggregation across replicas) | `ReadWriteOnce` |
| `mibVolume.enabled` | Enable PVC for SNMP MIB files | `false` |
| `mibVolume.name` | PVC name | `opennms-mib-volume` |
| `mibVolume.mountPath` | Mount path inside the container | `/var/lib/opennms/mibs` |
| `mibVolume.storageClass` | Storage class; empty uses cluster default | `""` |
| `mibVolume.size` | PVC storage request | `1Gi` |
| `mibVolume.accessMode` | PVC access mode (`ReadWriteMany` required for shared NFS storage) | `ReadWriteOnce` |
| `overlayVolume.enabled` | Enable PVC for custom overlay files (config, scripts, etc.) | `false` |
| `overlayVolume.name` | PVC name | `opennms-overlay-volume` |
| `overlayVolume.mountPath` | Mount path inside the container | `/opt/opennms-overlay` |
| `overlayVolume.storageClass` | Storage class; empty uses cluster default | `""` |
| `overlayVolume.size` | PVC storage request | `1Gi` |
| `overlayVolume.accessMode` | PVC access mode | `ReadWriteOnce` |
| `overlayConfigMaps` | List of ConfigMaps to overlay onto `/opt/opennms-overlay` before startup | `[]` |
| `overlayConfigMaps[].name` | Name of the ConfigMap to mount | — |
| `overlayConfigMaps[].unzip` | Treat ConfigMap keys as `.zip` archives to extract (instead of plain file copy) | `false` |

### Plugins

| Parameter | Description | Default |
|-----------|-------------|---------|
| `plugins.enabled` | Enable plugin management via init container | `false` |
| `plugins.deployVolume.name` | PVC name for the Karaf hot-deploy folder | `opennms-plugins-deploy` |
| `plugins.deployVolume.storageClass` | Storage class; empty uses cluster default | `""` |
| `plugins.deployVolume.size` | PVC storage request | `2Gi` |
| `plugins.deployVolume.accessMode` | PVC access mode | `ReadWriteOnce` |
| `plugins.list[].name` | Unique plugin identifier | — |
| `plugins.list[].enabled` | Set `false` to disable without removing config | `true` |
| `plugins.list[].source` | Download source: `url` or `maven` | — |
| `plugins.list[].url` | Direct HTTPS download URL for the `.kar`/`.jar` bundle (required when `source=url`) | — |
| `plugins.list[].repository` | Maven/Nexus repository base URL (required when `source=maven`) | — |
| `plugins.list[].artifact` | Maven coordinates `groupId:artifactId:version[:ext]` (required when `source=maven`) | — |
| `plugins.list[].auth.enabled` | Enable authenticated download | `false` |
| `plugins.list[].auth.secretName` | Name of an existing K8s secret with repository credentials | `""` |
| `plugins.list[].auth.usernameKey` | Key in the secret holding the username | `username` |
| `plugins.list[].auth.passwordKey` | Key in the secret holding the password | `password` |
| `plugins.list[].bootFiles` | Files written to `/opt/opennms/etc/featuresBoot.d/` — Karaf reads these at startup to activate features | `[]` |
| `plugins.list[].configFiles` | Karaf/OSGi configuration files written to `/opt/opennms/etc/` | `[]` |

### Multi-Tenancy

| Parameter | Description | Default |
|-----------|-------------|---------|
| `multiTenancy.enabled` | Enable multi-tenancy mode | `false` |
| `multiTenancy.tenantId` | Tenant identifier | `""` |
| `multiTenancy.rbacScope` | RBAC scope (`cluster` = ClusterRole, `namespace` = Role) | `cluster` |
| `multiTenancy.networkIsolation` | Enable network isolation between tenants | `false` |
| `multiTenancy.labels` | Custom labels added to all resources for tenant identification | `{}` |

### Admin Password

The chart sets the OpenNMS admin password via a `postStart` lifecycle hook on the Core container. The hook waits for OpenNMS to be ready, then runs `install -S -R` directly inside the container. This runs on every pod start, including restarts and crashes, ensuring the password is always applied.

The password is read from a mounted Kubernetes Secret (`<release>-core-admin-secret`) rather than an environment variable to avoid exposing it in the process environment.

| Parameter | Description | Default |
|-----------|-------------|---------|
| `adminPassword.value` | Admin password (auto-generated if empty) | `""` |
| `adminPassword.setOnRestart` | Re-apply the admin password on every pod start via a postStart lifecycle hook | `true` |

## Examples

### Basic Kafka Deployment

```yaml
postgresql:
  external:
    enabled: true
    host: "postgres"
    port: 5432
    database: "opennms"
  auth:
    username: "opennms"
    password: "password"

kafka:
  enabled: true
  bootstrapServers: "kafka:9092"
```

### Production Resource Setup

Core runs as a single-instance StatefulSet. Use a PodDisruptionBudget to prevent voluntary disruptions (node drains, rolling cluster upgrades) from taking the pod down without warning.

```yaml
podDisruptionBudget:
  enabled: true
  minAvailable: 1

resources:
  requests:
    cpu: 1000m
    memory: 4Gi
  limits:
    cpu: 2000m
    memory: 8Gi
```

### HTTPS with Gateway API

```yaml
gateway:
  enabled: true
  name: "my-gateway"
  sectionName: "https"
  hosts:
    - opennms.company.com
  rootRedirect: true
  paths:
    - path: /opennms
      pathType: PathPrefix
```

> TLS is configured on the Gateway listener itself, not in this chart.

### HTTPS with OpenShift Route

```yaml
route:
  enabled: true
  host: "opennms.company.com"
  path: /opennms
  tls:
    termination: edge
    insecureEdgeTerminationPolicy: Redirect
```

### Multi-Tenant Deployment

```yaml
multiTenancy:
  enabled: true
  tenantId: "tenant-alpha"
  rbacScope: "namespace"
  networkIsolation: true
  labels:
    tenant: "tenant-alpha"
    environment: "production"

postgresql:
  external:
    host: "tenant-alpha-postgres"
    database: "tenant_alpha_opennms"

kafka:
  bootstrapServers: "tenant-alpha-kafka:9092"
  topics:
    events: "tenant-alpha-events"
    alarms: "tenant-alpha-alarms"

grafana:
  enabled: true
  url: "http://tenant-alpha-grafana:3000"
```

### With Kafka Authentication & SSL

```yaml
kafka:
  enabled: true
  bootstrapServers: "kafka.example.com:9093"
  auth:
    mechanism: "SCRAM-SHA-512"
    username: "opennms"
    password: "kafka-password"
    # OR use secret:
    # existingSecret: "kafka-auth"
  
  ssl:
    enabled: true
    protocol: "SASL_SSL"
    certificatesSecret: "kafka-certs"
    truststorePassword: "truststore-pwd"
```

### PostgreSQL with SSL

```yaml
postgresql:
  external:
    enabled: true
    host: "postgres.example.com"
    port: 5432
  
  auth:
    username: "opennms"
    existingSecret: "pg-credentials"
  
  ssl:
    enabled: true
    mode: "require"
    certificatesSecret: "postgres-certs"
```

### Plugins

An init container (`install-plugins`) runs before OpenNMS starts. It downloads plugin bundles to the Karaf hot-deploy folder and writes boot/config files into the overlay directory, so all configuration is in place when Karaf initialises.

**How upgrades work**: the init container builds a list of expected filenames from the current plugin list and removes any stale `.kar`/`.jar` files on the PVC before downloading. A `helm upgrade` is all that is needed — no manual pod restart or file cleanup.

**Cortex time-series plugin (public URL)**:

```yaml
plugins:
  enabled: true
  list:
    - name: cortex
      enabled: true
      source: url
      url: "https://github.com/OpenNMS/opennms-cortex-tss-plugin/releases/download/v2.1.0/opennms-cortex-tss-plugin-2.1.0.kar"
      bootFiles:
        - name: "cortex.boot"
          content: |
            opennms-plugins-cortex-tss
      configFiles:
        - name: "org.opennms.features.timeseries.cortex.cfg"
          content: |
            writeUrl=http://cortex-distributor.monitoring.svc:9009/api/v1/push
            readUrl=http://cortex-query-frontend.monitoring.svc:9009/prometheus/api/v1
            externalTagsCacheSize=1000
            bulkheadMaxWaitDuration=0
```

**Private Nexus repository with authentication**:

First create the credentials secret (do not store credentials in `values.yaml`):
```bash
kubectl create secret generic nexus-plugin-creds \
  --from-literal=username=my-user \
  --from-literal=password=my-password \
  -n opennms
```

Then reference it:
```yaml
plugins:
  enabled: true
  list:
    - name: acme-plugin
      enabled: true
      source: maven
      repository: "https://nexus.example.com/repository/releases"
      artifact: "com.example.opennms:acme-plugin:1.2.3:kar"
      auth:
        enabled: true
        secretName: nexus-plugin-creds
        usernameKey: username
        passwordKey: password
      configFiles:
        - name: "com.example.acme.cfg"
          content: |
            endpoint=http://acme-service.svc:8080
```

**Upgrading a plugin**: change the `url` or `artifact` version and run `helm upgrade`. The init container removes the old `.kar` from the PVC and downloads the new one before OpenNMS starts.

**Disabling a plugin temporarily**: set `enabled: false` on the entry. The pod restarts, the init container skips download and omits the plugin from the expected-files list (so the file is cleaned up), and boot/config files are not written.

### SNMP Traps and Syslog

Enable Core to receive SNMP traps and syslog messages directly (no Minion required):

```yaml
ports:
  snmpTraps:
    enabled: true   # listens on UDP 1162
  syslog:
    enabled: true   # listens on UDP 10514
```

Send a test trap from within the cluster:

```bash
kubectl run trap-test -n opennms -it --rm --restart=Never \
  --image=alpine -- sh -c "apk add net-snmp && \
  snmptrap -v 2c -c public <release>-core:1162 0 \
  1.3.6.1.6.3.1.1.5.1 1.3.6.1.2.1.1.3.0 t 0"
```

### Configuration Overlays

`overlayConfigMaps` lets you inject custom configuration files into the Core pod without modifying the base image. An init container copies the ConfigMap contents into `/opt/opennms-overlay` before `entrypoint.sh` runs, so OpenNMS starts with your customizations already in place.

**Plain file overlay** — ConfigMap keys are copied directly into `/opt/opennms-overlay`:

```yaml
overlayConfigMaps:
  - name: my-opennms-etc-overlay       # files land in /opt/opennms-overlay/
  - name: my-surveillance-categories   # applied after, in order
```

**Zip archive overlay** — set `unzip: true` when the ConfigMap contains `.zip` keys. The archive is extracted into `/opt/opennms-overlay`:

```yaml
overlayConfigMaps:
  - name: my-config-bundle
    unzip: true
```

**Layered with `overlayVolume`** — when both are set, the PVC is copied in first as a base layer and then ConfigMaps are applied on top. Files present in both sources are overwritten by the ConfigMap version:

```yaml
overlayVolume:
  enabled: true
  name: opennms-overlay-pvc
  size: 1Gi

overlayConfigMaps:
  - name: my-etc-overrides    # wins over anything already in the PVC
```

> **Ordering**: entries are processed in list order. Lower index = applied first, so later entries override earlier ones for conflicting paths.

**Debug overlay processing** — check the init container logs:

```bash
kubectl logs -n opennms <core-pod> -c overlay-configmaps
```

## Verification

### Check Core Status

```bash
# View Core logs
kubectl logs -n opennms -l app.kubernetes.io/name=core -f

# Check Core pod
kubectl get pods -n opennms -l app.kubernetes.io/name=core

# Verify database connectivity
kubectl exec -n opennms <core-pod> -- \
  curl -v http://localhost:8980/opennms/login.jsp

# Check health endpoint
kubectl exec -n opennms <core-pod> -- \
  curl -v http://localhost:8980/opennms/rest/health
```

### Verify PostgreSQL Connection

```bash
# Check PostgreSQL connection from Core pod
kubectl exec -n opennms <core-pod> -- \
  psql -h <postgres-host> -U opennms -d opennms -c "SELECT version();"
```

### Verify Kafka Integration (if enabled)

```bash
# Check Kafka connectivity
kubectl exec -n opennms <core-pod> -- \
  nc -zv <kafka-host> 9092

# View Kafka configuration in running Core
kubectl exec -n opennms <core-pod> -- \
  grep -r "kafka" /opt/opennms/etc/
```

### Verify Grafana Integration (if enabled)

```bash
# Check Grafana datasource
kubectl logs -n opennms -l app.kubernetes.io/name=core | grep -i grafana
```

## Troubleshooting

### Core Not Starting

Check the pod status and logs:
```bash
kubectl describe pod -n opennms <core-pod>
kubectl logs -n opennms <core-pod> --all-containers=true
```

If Core is behind Gateway API or Envoy Gateway and users see `upstream connect error or disconnect/reset before headers`, tune the startup and readiness probes so Kubernetes does not publish the pod to the Service until Core is actually reachable:

```yaml
startupProbe:
  tcpSocket:
    port: http
  initialDelaySeconds: 60
  periodSeconds: 10
  timeoutSeconds: 5
  failureThreshold: 90

readinessProbe:
  httpGet:
    path: /opennms/login.jsp
    port: http
  initialDelaySeconds: 0
  periodSeconds: 15
  timeoutSeconds: 5
  failureThreshold: 10
```

This does not make Envoy hold a request open until the backend starts. It prevents the pod from becoming a Service endpoint until the process is listening, which is the practical way to avoid early connection-refused responses during rollout.

### Database Connection Issues

```bash
# Verify PostgreSQL credentials
kubectl get secret -n opennms

# Test database connection manually
kubectl exec -n opennms <core-pod> -- \
  nc -zv <postgres-host> 5432

# Check connection string
kubectl get configmap -n opennms -l app.kubernetes.io/name=core -o yaml
```

### Kafka Connection Issues

1. Verify Kafka bootstrap servers:
```bash
kubectl get configmap -n opennms -l app.kubernetes.io/name=core -o yaml | grep -i kafka
```

2. Test connectivity:
```bash
kubectl exec -n opennms <core-pod> -- \
  nc -zv <kafka-host> 9092
```

3. Check authentication (if enabled):
```bash
kubectl get secret -n opennms kafka-credentials -o yaml
```

### Ingress Not Working

```bash
# Check ingress status
kubectl get ingress -n opennms

# View ingress details
kubectl describe ingress -n opennms opennms-core

# Test connectivity to service
kubectl exec -n opennms <core-pod> -- \
  curl -v http://opennms-core:8980/opennms/login.jsp
```

### Plugin Not Loading

Check the init container log first — it shows every download attempt and stale-file cleanup:

```bash
kubectl logs -n opennms <core-pod> -c install-plugins
```

If a download fails (HTTP 401/403), verify the credentials secret and confirm `auth.secretName`, `auth.usernameKey`, and `auth.passwordKey` match the secret's actual keys:

```bash
kubectl get secret -n opennms <secret-name> -o jsonpath='{.data}' | \
  python3 -c "import sys,json,base64; [print(k,'=',base64.b64decode(v).decode()) for k,v in json.load(sys.stdin).items()]"
```

If the plugin downloads but the feature is not active, confirm the boot file content is correct:

```bash
kubectl exec -n opennms <core-pod> -- \
  cat /opt/opennms/etc/featuresBoot.d/<plugin>.boot
```

### High Memory Usage

```bash
# Check resource limits
kubectl get pod -n opennms <core-pod> -o yaml | grep -A 10 resources

# Monitor resource usage
kubectl top pod -n opennms <core-pod>

# Increase memory limit
helm upgrade opennms-core ./core \
  --namespace opennms \
  --reuse-values \
  --set resources.limits.memory=8Gi
```

### Scaling Issues

```bash
# Check autoscaler status
kubectl get hpa -n opennms

# View metrics used by HPA
kubectl describe hpa -n opennms opennms-core

# Manually scale
kubectl scale statefulset -n opennms opennms-core --replicas=1
```

## Additional Resources

- [OpenNMS Documentation](https://docs.opennms.com/)
