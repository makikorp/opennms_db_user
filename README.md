# opennms-helm-charts

Official Helm Charts for deploying **OpenNMS Meridian** on Kubernetes.

> Supports Meridian 2026+.

## Contents

- [Overview](#overview)
- [Repository Structure](#repository-structure)
- [Charts](#charts)
  - [Core](#core-chart)
  - [Dependencies](#dependency-charts)
- [Quick Start](#quick-start)
- [Configuration](#configuration)
- [Testing](#testing)
- [Requirements](#requirements)

---

## Overview

OpenNMS is an enterprise-grade open-source network monitoring and management platform. This repository provides production-ready Helm charts for deploying OpenNMS on any Kubernetes distribution, including vanilla Kubernetes, kubeadm, and OpenShift.

**Key capabilities:**

- Multi-protocol monitoring — SNMP, ICMP, HTTP, DNS, and 200+ protocols
- Real-time event and alarm processing
- Performance metrics collection
- Kafka streaming for event/alarm publishing
- Grafana integration with pre-built dashboards
- Multi-tenancy (multiple isolated instances in one cluster)
- High availability — HPA, PodDisruptionBudget, configurable probes
- Gateway API support — Envoy Gateway, NGINX Gateway Fabric, Istio, Traefik v3+
- OpenShift support — Routes and SecurityContextConstraints
- RBAC, NetworkPolicy, and pod security controls

---

## Repository Structure

```
.
├── core/                   # OpenNMS Core Helm chart
├── dependencies/           # Supporting service charts
│   ├── postgres/           # PostgreSQL 15
│   ├── kafka/              # Apache Kafka 3.8.1
│   ├── kafka-ui/           # Kafka UI v0.7.2
│   ├── grafana/            # Grafana 12.4.3 (with OpenNMS plugin)
│   └── snmp-simulator/     # SNMP Simulator (dev/testing only)
├── deploy-scripts/         # Ready-to-use deployment scripts, for development/testing
└── tests/                  # Helm chart test suite
```

---

## Charts

### Core Chart

**Location:** `core/`  
**Chart version:** 1.0.0 | **App version:** 36.0.0

The main chart. Deploys the OpenNMS Core (Horizon) application along with all required Kubernetes resources.

**Resources created:**

| Resource | Condition |
|----------|-----------|
| StatefulSet | Always |
| Service | Always |
| Headless Service | Always |
| ServiceAccount | `serviceAccount.create=true` (default) |
| ConfigMap (postgresql) | Always |
| Secret (postgresql) | No `postgresql.auth.existingSecret` |
| Secret (admin) | Always |
| NetworkPolicy | Always (`networkPolicy.enabled=true` by default) |
| PodDisruptionBudget | Always (`podDisruptionBudget.enabled=true` by default) |
| ConfigMap (kafka) | `kafka.enabled=true` |
| Secret (kafka) | `kafka.enabled=true` + credentials + no existing secret |
| ConfigMap (grafana) | `grafana.enabled=true` |
| Secret (grafana) | `grafana.enabled=true` + no existing secret |
| HorizontalPodAutoscaler | `autoscaling.enabled=true` |
| HTTPRoute | `gateway.enabled=true` |
| Route | `route.enabled=true` (OpenShift) |
| ClusterRole / ClusterRoleBinding | `rbac.create=true` + cluster scope |
| Role / RoleBinding | `rbac.create=true` + namespace scope |
| SecurityContextConstraints | `scc.create=true` (OpenShift) |

### Dependency Charts

These charts are standalone and deployed separately via the deployment scripts or directly with `helm install`.

| Chart | Version | App Version | Purpose |
|-------|---------|-------------|---------|
| `dependencies/postgres` | 0.1.0 | PostgreSQL 15.10 | Required database for Core |
| `dependencies/kafka` | 0.1.0 | Apache Kafka 3.8.1 | Event/alarm streaming |
| `dependencies/kafka-ui` | 1.0.0 | v0.7.2 | Web console for Kafka management |
| `dependencies/grafana` | 1.0.0 | Grafana 12.4.3 | Dashboards (OpenNMS plugin pre-installed) |
| `dependencies/snmp-simulator` | 0.1.0 | l8opensim 0.2.0 | SNMP simulation for dev/testing |

---

## Quick Start

Three deployment scripts are provided under `deploy-scripts/` for common scenarios. All scripts require `helm` and `kubectl` and support `--dry-run`, `--skip-confirm`, and `--verbose` flags.

### Basic (Core + PostgreSQL)

```bash
./deploy-scripts/deploy-basic.sh \
  --namespace opennms \
  --tag 36.0.0
```

### With Kafka

```bash
./deploy-scripts/deploy-with-kafka.sh \
  --namespace opennms \
  --tag 36.0.0 \
  --kafka-ui   # optional: deploy Kafka UI web console
```

### With Kafka + Grafana

```bash
./deploy-scripts/deploy-with-kafka-grafana.sh \
  --namespace opennms \
  --tag 36.0.0 \
  --kafka-ui \
  --grafana-password mysecurepassword
```

### Exposing via Gateway API

All three scripts accept Gateway API flags:

```bash
./deploy-scripts/deploy-basic.sh \
  --namespace opennms \
  --tag 36.0.0 \
  --gateway my-gateway \
  --host opennms.example.com \
  --auto-create-gateway
```

| Flag | Description | Default |
|------|-------------|---------|
| `-n, --namespace` | Kubernetes namespace | `opennms` |
| `-r, --release` | Helm release name | `opennms` |
| `-p, --path` | Path to charts directory | `.` |
| `-t, --tag` | OpenNMS image tag | `bleeding` |
| `-h, --host` | Gateway hostname for OpenNMS | `opennms.example.com` |
| `-g, --gateway` | Existing Gateway resource name | — |
| `--gateway-namespace` | Namespace of the Gateway resource | same as `--namespace` |
| `--gateway-listener` | Specific listener/sectionName | — |
| `--gateway-class` | GatewayClass name | `eg` |
| `--auto-create-gateway` | Create Gateway if not found | `false` |
| `-c, --cpu` | CPU `request/limit` | `500m/2000m` |
| `-m, --memory` | Memory `request/limit` | `2Gi/8Gi` |
| `--kafka-ui` | Deploy Kafka UI | `false` |
| `--kafka-ui-host` | Gateway hostname for Kafka UI | `kafka-ui.example.com` |
| `--grafana-host` | Gateway hostname for Grafana | `grafana.example.com` |
| `--grafana-password` | Grafana admin password | `admin` |
| `--skip-confirm` | Skip confirmation prompt | `false` |
| `--dry-run` | Print commands without running | `false` |
| `--verbose` | Print generated values.yaml | `false` |

### Accessing OpenNMS after deployment

```bash
# Via port-forward (no gateway required)
kubectl port-forward -n opennms svc/opennms-core 8980:8980

# Then open: http://localhost:8980/opennms
# Default credentials: admin / admin
```

---

## Configuration

All chart options are configured through `values.yaml`. The full reference is in [`core/values.yaml`](core/values.yaml); the table below summarises the top-level sections.

| Section | Description |
|---------|-------------|
| `image` | Repository, tag, pull policy, pull secrets |
| `updateStrategy.type` | StatefulSet update strategy (`RollingUpdate` or `OnDelete`) |
| `adminPassword.value` | OpenNMS admin user password (auto-generated if empty) |
| `adminPassword.setOnRestart` | Re-apply password on every pod restart via postStart hook |
| `multiTenancy` | Enable multi-tenant mode, RBAC scope, network isolation |
| `postgresql` | External PostgreSQL host, credentials, SSL, connection pool, JDBC overrides |
| `kafka` | Bootstrap servers, topics, producer/consumer tuning, SASL auth, SSL/TLS |
| `grafana` | Grafana URL, API token or user/pass auth, datasource and dashboard provisioning |
| `plugins` | Install OpenNMS plugins from URL or Maven on startup; boot/config file injection |
| `overlayConfigMaps` | Mount ConfigMaps into `/opt/opennms-overlay` before startup (supports zip extraction) |
| `serviceAccount` | Create, name, annotations |
| `rbac` | Create ClusterRole/Role, ConfigMap/Secret access flags, custom rules |
| `scc` | OpenShift SecurityContextConstraints |
| `service` | Service type and port |
| `ports` | Optional additional ports: SNMP traps, syslog, Karaf SSH, JMX, ActiveMQ |
| `gateway` | HTTPRoute — Gateway name, namespace, hosts, paths, sectionName, rootRedirect |
| `route` | OpenShift Route — host, path, TLS termination |
| `networkPolicy` | Ingress/egress rules (enabled by default, controls port 8980 ingress) |
| `podDisruptionBudget` | minAvailable / maxUnavailable (enabled by default, `minAvailable: 1`) |
| `autoscaling` | HPA — min/max replicas, CPU/memory target utilization |
| `resources` | CPU and memory requests/limits |
| `waitForDB` | Init container that polls PostgreSQL TCP before OpenNMS starts (enabled by default) |
| `karaf` | Karaf startup flags: `cleanAll` (wipe work/cache dir) and `cleanCache` (wipe OSGi bundle cache) |
| `karafDataVolume` | PVC for Karaf runtime data (`/opt/opennms/data`) — prevents stale cache failures |
| `dataVolume` | PVC for RRD/alarm/event data (`/opennms-data`) |
| `etcArchiveVolume` | PVC for `etc/datacollection` backup used during schema migrations |
| `requisitionVolume` | PVC for provisioning requisition files |
| `logsVolume` | PVC for OpenNMS log files |
| `mibVolume` | PVC for SNMP MIB files |
| `overlayVolume` | PVC base layer for overlay configuration |
| `terminationGracePeriodSeconds` | Seconds Kubernetes waits after SIGTERM before SIGKILL (default: 300) |
| `startupProbe` | TCP check — 60s initial delay, up to 10 min (60 × 10s) for startup |
| `livenessProbe` | HTTP GET `/opennms/login.jsp` — 30s period, 6 failures allowed |
| `readinessProbe` | HTTP GET `/opennms/login.jsp` — 20s period, 5 failures allowed |
| `extraEnv` | Additional environment variables injected into the core container |
| `podSecurityContext` / `securityContext` | Pod and container security (`runAsNonRoot: true` by default) |
| `nodeSelector` / `tolerations` / `affinity` | Pod scheduling |
| `volumes` / `volumeMounts` | Extra volumes and mounts |
| `podAnnotations` / `podLabels` | Pod metadata |

### Using an existing secret for credentials

PostgreSQL, Kafka, and Grafana all support referencing a pre-existing Kubernetes Secret:

```yaml
postgresql:
  auth:
    existingSecret: my-pg-secret          # Secret must contain: username, password
    existingSecretUsernameKey: username
    existingSecretPasswordKey: password

kafka:
  auth:
    existingSecret: my-kafka-secret

grafana:
  auth:
    existingSecret: my-grafana-secret
    existingSecretApiTokenKey: apiToken
```

### Multi-tenancy

```yaml
multiTenancy:
  enabled: true
  tenantId: customer-acme
  rbacScope: namespace        # "namespace" uses Role/RoleBinding instead of ClusterRole
  networkIsolation: true      # Requires networkPolicy.enabled=true
```

---

## Testing

The `tests/` directory contains a shell-based test suite that validates all option combinations for the Core chart.

```bash
# No cluster required (~5 seconds)
./tests/test-core-chart.sh --skip-server

# Full validation including server-side dry-run
./tests/test-core-chart.sh
```

74 test cases covering every feature flag: RBAC, Kafka (all auth modes), Grafana, Gateway API, OpenShift Route/SCC, NetworkPolicy, PodDisruptionBudget, multi-tenancy, autoscaling, waitForDB, overlayConfigMaps, plugins, extra env vars, and schema rejection tests.

See [`tests/README.md`](tests/README.md) for full documentation.

---

## Requirements

### Cluster

| Requirement | Version |
|-------------|---------|
| Kubernetes | ≥ 1.21 |
| Helm | ≥ 3.10 |
| PostgreSQL | ≥ 14 (external, or via `dependencies/postgres`) |

### Optional

| Component | Required when |
|-----------|---------------|
| Gateway API CRDs | `gateway.enabled=true` |
| Envoy Gateway controller | Using the `--gateway` deploy script flags |
| OpenShift | `route.enabled=true` or `scc.create=true` |
| Network plugin with NetworkPolicy support (Calico, Cilium) | `networkPolicy.enabled=true` |

### Resource guidance (single-node development)

| Component | CPU request | Memory request |
|-----------|------------|----------------|
| OpenNMS Core | 500m | 2Gi |
| PostgreSQL | 250m | 512Mi |
| Kafka | 500m | 2Gi |
| Grafana | 100m | 256Mi |
| Kafka UI | 100m | 256Mi |
| **Total** | **~1.5 cores** | **~5Gi** |

For production, set explicit `resources.requests` and `resources.limits` in your values file and tune the liveness/readiness probe delays to match your environment.
