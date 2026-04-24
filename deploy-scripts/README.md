# OpenNMS Helm Charts - Deployment Scripts

This directory contains scripts for deploying OpenNMS with Helm in Kubernetes.

## Quick Start

```bash
# Core + PostgreSQL only
./deploy-basic.sh --host opennms.example.com

# Core + PostgreSQL + Kafka
./deploy-with-kafka.sh --host opennms.example.com

# Core + PostgreSQL + Kafka + Grafana
./deploy-with-kafka-grafana.sh --host opennms.example.com
```

All three wrappers delegate to **`deploy.sh`**, which you can call directly for any combination of components.

## deploy.sh

The single entry point for all deployments. Components are opt-in via flags.

```
./deploy.sh [OPTIONS]
```

### Core options

| Flag | Default | Description |
|------|---------|-------------|
| `-n`, `--namespace` | `opennms` | Kubernetes namespace |
| `-r`, `--release` | `opennms` | Helm release name prefix |
| `-p`, `--path` | `.` | Path to the Helm charts directory |
| `-h`, `--host` | `opennms.example.com` | Hostname for OpenNMS HTTPRoute |
| `-t`, `--tag` | `bleeding` | OpenNMS image tag |
| `-c`, `--cpu` | `500m/2000m` | CPU request/limit (`request/limit`) |
| `-m`, `--memory` | `2Gi/8Gi` | Memory request/limit (`request/limit`) |

### Component flags

| Flag | Description |
|------|-------------|
| `--with-kafka` | Deploy Kafka |
| `--with-grafana` | Deploy Grafana |
| `--kafka-ui` | Deploy Kafka UI web console (requires `--with-kafka`) |

### Component hostnames

| Flag | Default | Description |
|------|---------|-------------|
| `--kafka-ui-host` | `kafka-ui.example.com` | Hostname for Kafka UI HTTPRoute |
| `--grafana-host` | `grafana.example.com` | Hostname for Grafana HTTPRoute |
| `--grafana-password` | `admin` | Grafana admin password |

### Gateway options

All components with a web UI create an `HTTPRoute` when `--gateway` is set.

| Flag | Default | Description |
|------|---------|-------------|
| `-g`, `--gateway` | _(none)_ | Gateway resource name to attach HTTPRoutes to |
| `--gateway-controller-namespace` | `envoy-gateway-system` | Namespace for the Envoy Gateway controller |
| `--gateway-class` | `eg` | GatewayClass name |
| `--gateway-namespace` | same as `--namespace` | Namespace where the Gateway lives |
| `--gateway-listener` | _(none)_ | Listener `sectionName` to target |
| `--auto-create-gateway` | `false` | Create the Gateway resource if it does not exist |

### Other flags

| Flag | Description |
|------|-------------|
| `--skip-confirm` | Skip the confirmation prompt |
| `--dry-run` | Print what would be deployed without making changes |
| `--verbose` | Print the generated `values.yaml` for OpenNMS Core |
| `--help` | Show usage |

## Examples

```bash
# Minimal — no gateway, no extra components
./deploy.sh --tag 33.0.0

# Kafka + Kafka UI, exposed via an existing gateway
./deploy.sh --with-kafka --kafka-ui \
  --gateway my-gw --gateway-namespace opennms \
  --host opennms.example.com --kafka-ui-host kafka-ui.example.com

# Full stack, let the script create the Gateway
./deploy.sh --with-kafka --with-grafana --kafka-ui \
  --gateway my-gw --gateway-controller-namespace my-eg-ns \
  --gateway-namespace opennms --auto-create-gateway \
  --host opennms.example.com \
  --grafana-host grafana.example.com \
  --kafka-ui-host kafka-ui.example.com

# Dry run to preview what would be deployed
./deploy.sh --with-kafka --with-grafana --dry-run
```

## Adding a new chart

1. Add your Helm chart under `dependencies/<name>/`.
2. Add a `--with-<name>` flag to `deploy.sh` (defaults, arg parsing, deploy step, summary output, uninstall command).
3. If the chart creates an `HTTPRoute`, add the gateway args block (same pattern as Kafka UI or Grafana) and add its hostname to the `/etc/hosts` hint.

The wrapper scripts (`deploy-basic.sh`, `deploy-with-kafka.sh`, `deploy-with-kafka-grafana.sh`) do not need to change — they simply prepend their fixed component flags and forward all other arguments to `deploy.sh`.
