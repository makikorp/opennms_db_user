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
- PostgreSQL 13+ (external - managed separately)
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

# High availability
replicaCount: 2
autoscaling:
  enabled: true
  minReplicas: 2
  maxReplicas: 5
  targetCPUUtilizationPercentage: 70

# Ingress configuration
ingress:
  enabled: true
  className: "nginx"
  hosts:
    - host: "opennms.example.com"
      paths:
        - path: /opennms
          pathType: Prefix
  tls:
    - secretName: opennms-tls
      hosts:
        - opennms.example.com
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
| `replicaCount` | Number of Core replicas | `1` |
| `image.repository` | OpenNMS image repository | `opennms/horizon` |
| `image.tag` | Image version (empty = use appVersion) | `""` |
| `image.pullPolicy` | Image pull policy | `IfNotPresent` |
| `service.type` | Kubernetes service type | `ClusterIP` |
| `service.port` | Service port | `8980` |
| `startupProbe` | Probe used to keep Core out of service endpoints until the port is accepting connections | TCP on `http` port |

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

### Ingress & Networking

| Parameter | Description | Default |
|-----------|-------------|---------|
| `ingress.enabled` | Enable ingress resource | `false` |
| `ingress.className` | Ingress controller class | `""` |
| `ingress.hosts[0].host` | Ingress hostname | `opennms.example.com` |
| `ingress.tls` | TLS configuration | `[]` |
| `gateway.enabled` | Enable Gateway API HTTPRoute | `false` |
| `gateway.name` | Gateway resource name to attach to | `""` |
| `gateway.namespace` | Namespace of the Gateway resource | `""` |
| `gateway.sectionName` | Specific listener section name (e.g. `https`) | `""` |
| `gateway.hosts` | Hostnames to match | `[opennms.example.com]` |
| `gateway.paths` | Path rules (`path` + `pathType`) | `[{path: /opennms, pathType: PathPrefix}]` |
| `gateway.rootRedirect` | Add a 301 redirect from `/` to `/opennms` | `true` |
| `route.enabled` | Enable OpenShift route | `false` |
| `networkPolicy.enabled` | Enable network policies | `false` |

### High Availability & Scaling

| Parameter | Description | Default |
|-----------|-------------|---------|
| `autoscaling.enabled` | Enable HPA | `false` |
| `autoscaling.minReplicas` | Minimum replicas | `1` |
| `autoscaling.maxReplicas` | Maximum replicas | `100` |
| `autoscaling.targetCPUUtilizationPercentage` | CPU threshold | `80` |
| `podDisruptionBudget.enabled` | Enable PDB | `false` |
| `podDisruptionBudget.minAvailable` | Minimum available pods | `1` |

### Storage / Volumes

| Parameter | Description | Default |
|-----------|-------------|---------|
| `dataVolume.enabled` | Enable PVC for OpenNMS data (RRD files, alarms, events) | `true` |
| `dataVolume.name` | PVC name | `opennms-data` |
| `dataVolume.mountPath` | Mount path inside the container | `/opt/opennms/data` |
| `dataVolume.storageClass` | Storage class; empty uses cluster default | `""` |
| `dataVolume.size` | PVC storage request | `10Gi` |
| `dataVolume.accessMode` | PVC access mode | `ReadWriteOnce` |
| `etcArchiveVolume.enabled` | Enable PVC for etc/datacollection config archive | `true` |
| `etcArchiveVolume.name` | PVC name | `opennms-etc-archive` |
| `etcArchiveVolume.mountPath` | Mount path inside the container | `/opt/opennms/etc_archive` |
| `etcArchiveVolume.storageClass` | Storage class; empty uses cluster default | `""` |
| `etcArchiveVolume.size` | PVC storage request | `1Gi` |
| `etcArchiveVolume.accessMode` | PVC access mode | `ReadWriteOnce` |
| `mibVolume.enabled` | Enable PVC for SNMP MIB files | `true` |
| `mibVolume.name` | PVC name | `opennms-mib-volume` |
| `mibVolume.mountPath` | Mount path inside the container | `/var/lib/opennms/mibs` |
| `mibVolume.storageClass` | Storage class; empty uses cluster default | `""` |
| `mibVolume.size` | PVC storage request | `1Gi` |
| `mibVolume.accessMode` | PVC access mode (`ReadWriteMany` required for shared NFS storage) | `ReadWriteOnce` |

### Multi-Tenancy

| Parameter | Description | Default |
|-----------|-------------|---------|
| `multiTenancy.enabled` | Enable multi-tenancy mode | `false` |
| `multiTenancy.tenantId` | Tenant identifier | `""` |
| `multiTenancy.rbacScope` | RBAC scope (cluster/namespace) | `cluster` |
| `multiTenancy.networkIsolation` | Enable network isolation | `false` |
| `multiTenancy.labels` | Custom labels for tenant | `{}` |

### Admin Password

The chart sets the OpenNMS admin password via a `postStart` lifecycle hook on the Core container. The hook waits for OpenNMS to be ready, then runs `install -S -R` directly inside the container. This runs on every pod start, including restarts and crashes, ensuring the password is always applied.

The password is read from a mounted Kubernetes Secret (`<release>-core-admin-secret`) rather than an environment variable to avoid exposing it in the process environment.

| Parameter | Description | Default |
|-----------|-------------|---------|
| `adminPassword` | Admin password (auto-generated if empty) | `""` |
| `adminPasswordJob.setOnRestart` | Re-apply the admin password on every pod start via a postStart lifecycle hook | `true` |

### User Provisioning

Automatically create users with specific roles in OpenNMS Core. Useful for creating service accounts like Minion or integration users.

| Parameter | Description | Default |
|-----------|-------------|---------|
| `adminPassword` | Admin user password for Core | `admin` |
| `users.enabled` | Enable automatic user provisioning | `false` |
| `users.list` | List of users to create | `[]` |
| `users.exportSecrets` | Export credentials as Kubernetes secrets | `true` |
| `users.secretPattern` | Secret naming pattern | `{name}-opennms-user` |
| `userProvisioning.enabled` | Enable provisioning job | `false` |
| `userProvisioning.job.image.repository` | Job image repository | `opennms/opennms-core` |
| `userProvisioning.job.backoffLimit` | Job retry limit | `3` |

**User Configuration:**

Each user in `users.list` requires:
- `username`: User login name (required)
- `password`: User password (auto-generates 20-char random if empty)
- `role`: OpenNMS role (required, e.g., ROLE_MINION, ROLE_USER, ROLE_ADMIN)
- `email`: User email (optional)
- `comment`: User description (optional)

## Examples

### Basic User Provisioning for Minion

```yaml
adminPassword: "your-admin-password"

users:
  enabled: true
  list:
    - username: "minion"
      password: ""  # Auto-generate
      role: "ROLE_MINION"
      email: "minion@opennms.local"
      comment: "Service account for Minion instances"
  exportSecrets: true

userProvisioning:
  enabled: true
  job:
    backoffLimit: 3
```

**Deploy:**
```bash
helm install opennms-core ./core \
  --namespace opennms \
  --set adminPassword='admin123' \
  --set users.enabled=true \
  --set 'users.list[0].username=minion' \
  --set 'users.list[0].role=ROLE_MINION' \
  --set userProvisioning.enabled=true
```

**Access exported credentials:**
```bash
# Get the Minion user secret created by user provisioning
kubectl get secret -n opennms opennms-core-opennms-user -o yaml

# Extract variables for use with Minion chart
kubectl get secret opennms-core-opennms-user -n opennms \
  -o jsonpath='{.data.username}' | base64 -d
kubectl get secret opennms-core-opennms-user -n opennms \
  -o jsonpath='{.data.password}' | base64 -d
```

### Multiple Users with Different Roles

```yaml
users:
  enabled: true
  list:
    - username: "minion"
      role: "ROLE_MINION"
      email: "minion@opennms.local"
    
    - username: "grafana"
      password: "grafana-secure-pass"
      role: "ROLE_USER"
      email: "grafana@opennms.local"
    
    - username: "api-integration"
      role: "ROLE_USER"
      email: "api@opennms.local"
      comment: "Integration API account"

userProvisioning:
  enabled: true
```

### Kafka Deployment with User Provisioning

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

users:
  enabled: true
  list:
    - username: "minion"
      role: "ROLE_MINION"

userProvisioning:
  enabled: true
```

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

### High Availability Setup

```yaml
replicaCount: 3

autoscaling:
  enabled: true
  minReplicas: 3
  maxReplicas: 10
  targetCPUUtilizationPercentage: 70

podDisruptionBudget:
  enabled: true
  minAvailable: 2

resources:
  requests:
    cpu: 1000m
    memory: 4Gi
  limits:
    cpu: 2000m
    memory: 8Gi
```

### HTTPS with Ingress

```yaml
ingress:
  enabled: true
  className: "nginx"
  annotations:
    cert-manager.io/cluster-issuer: "letsencrypt-prod"
    nginx.ingress.kubernetes.io/proxy-body-size: "0"
  hosts:
    - host: "opennms.company.com"
      paths:
        - path: /opennms
          pathType: Prefix
  tls:
    - secretName: opennms-tls
      hosts:
        - opennms.company.com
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
kubectl scale deployment -n opennms opennms-core --replicas=3
```

### User Provisioning Issues

1. Check if provisioning job is running:
```bash
# View job status
kubectl get jobs -n opennms -l app.kubernetes.io/component=user-provisioning

# Check job logs
kubectl logs -n opennms job/opennms-core-user-provisioning
```

2. Verify user was created:
```bash
# Get Core pod and check user via REST API
CORE_POD=$(kubectl get pod -n opennms -l app.kubernetes.io/name=core -o jsonpath='{.items[0].metadata.name}')

kubectl exec -n opennms $CORE_POD -- \
  curl -s -u admin:admin http://localhost:8980/opennms/rest/users/minion
```

3. Check exported secret:
```bash
# Verify secret exists
kubectl get secret -n opennms opennms-core-opennms-user

# View secret contents
kubectl get secret -n opennms opennms-core-opennms-user -o yaml
```

4. Provisioning job failed:
```bash
# View detailed job status
kubectl describe job -n opennms opennms-core-user-provisioning

# Check job pod logs
PROV_POD=$(kubectl get pod -n opennms -l job-name=opennms-core-user-provisioning -o jsonpath='{.items[0].metadata.name}')
kubectl logs -n opennms $PROV_POD
```

5. Common issues:
- **"Failed to create user"**: Check Core is ready (may need to increase initialDelaySeconds)
- **"Secret not found"**: Ensure user provisioning job completed successfully
- **"Connection refused"**: Verify Core URL is correct and Core pod is running
- **"Authentication failed"**: Check adminPassword matches Core's actual admin password

## Additional Resources

- [OpenNMS Documentation](https://docs.opennms.com/)
