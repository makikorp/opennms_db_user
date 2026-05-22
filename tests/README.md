# Helm Chart Tests

Shell-based test suite that validates all meaningful option combinations for the OpenNMS Helm charts.

## Structure

```
tests/
├── README.md
└── test-core-chart.sh    # Core chart option tests
```

Minion and Sentinel chart tests will be added here as those charts are developed.

## How It Works

Each script runs in two phases:

| Phase | Tool | Needs cluster? | What it validates |
|-------|------|---------------|-------------------|
| 1 | `helm template` | No | Template rendering, conditional logic, `values.schema.json` |
| 2 | `kubectl apply --dry-run=server` | Yes | Kubernetes API schema, resource field validation |

Phase 2 is skipped automatically if the cluster is unreachable. For resources that require CRDs not present on the cluster (HTTPRoute, OpenShift Route, SCC), the test falls back to Phase 1 only and notes it in the output.

## Prerequisites

- `helm` ≥ 3.10
- `kubectl` configured against a cluster (for Phase 2)
- Kubernetes ≥ 1.21 (tested against 1.34.1 / kubeadm)

Optional CRDs for full coverage:

| CRD | Resource | Install |
|-----|----------|---------|
| `gateway.networking.k8s.io` | HTTPRoute | [Gateway API install guide](https://gateway-api.sigs.k8s.io/guides/) |
| `route.openshift.io` | Route | OpenShift cluster required |
| `security.openshift.io` | SCC | OpenShift cluster required |

## Running the Tests

From the **repository root**:

```bash
# Phase 1 only (no cluster required, ~5 seconds)
./tests/test-core-chart.sh --skip-server

# Phase 1 + Phase 2 (cluster required)
./tests/test-core-chart.sh

# Custom charts path
./tests/test-core-chart.sh --charts-path /path/to/charts

# Stop on first failure
./tests/test-core-chart.sh --fail-fast

# Show full helm output on failure
./tests/test-core-chart.sh --verbose

# Combine options
./tests/test-core-chart.sh --fail-fast --verbose
```

### Options

| Flag | Description |
|------|-------------|
| `--charts-path PATH` | Directory containing the `core/` chart (default: `.`) |
| `--skip-server` | Skip Phase 2 kubectl dry-run |
| `--fail-fast` | Exit immediately on first failure |
| `-v`, `--verbose` | Print full helm/kubectl output on failure |
| `--help` | Show usage |

## Test Coverage — `test-core-chart.sh`

| Section | Cases | What is tested |
|---------|-------|----------------|
| Baseline | 1 | Default render: always-present resources, no optional resources |
| ServiceAccount | 2 | `serviceAccount.create` true/false |
| RBAC | 6 | `rbac.create`, cluster vs namespace scope, `allowConfigMapAccess`, `allowSecretAccess` |
| Autoscaling | 3 | HPA disabled, CPU-only, CPU+memory |
| PostgreSQL | 4 | Inline password, existing secret, SSL, custom JDBC URL |
| Kafka | 8 | Disabled, basic, SSL, SASL PLAIN/SCRAM-256/SCRAM-512, existing secret, SSL+SASL |
| Grafana | 7 | Disabled, basic, API token, existing secret, datasource/dashboard/plugin flags |
| Plugins | 4 | Disabled, enabled (no config files), with bootFiles (configmap + checksum annotation), maven source |
| overlayConfigMaps | 4 | Empty, single entry (init container + volume injected), with overlayVolume, combined with plugins |
| Gateway API | 5 | Disabled, basic, sectionName, cross-namespace, multi-host |
| OpenShift Route | 4 | Disabled, basic, custom host+path, TLS edge |
| NetworkPolicy | 2 | Disabled, basic |
| PodDisruptionBudget | 3 | Disabled, minAvailable, maxUnavailable |
| OpenShift SCC | 2 | Disabled, create |
| MultiTenancy | 4 | Disabled, cluster RBAC, namespace RBAC, network isolation |
| Schema validation | 2 | Invalid `pullPolicy` enum, negative `replicaCount` (expect rejection) |
| Kitchen sink | 2 | All standard features combined; all features with multi-tenancy |
| **Total** | **63** | |

## Adding Tests for New Charts

When Minion or Sentinel charts are added, create `tests/test-<chart>-chart.sh` following the same pattern:

```bash
# Minimal structure
BASE="--set <required-fields>"

T "test-name" \
  "--set feature.enabled=true" \
  "expected-template.yaml" \     # must-have templates
  "absent-template.yaml" \       # must-lack templates
  "ExpectedKind" \               # must-have kinds
  "AbsentKind"                   # must-lack kinds
```

If there is enough shared logic across chart test scripts, extract common helpers into `tests/lib.sh` and source it at the top of each script.
