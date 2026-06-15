#!/bin/bash
# tests/test-core-chart.sh
# Validates all meaningful option combinations for the core Helm chart.
#
# Phase 1 (always): helm template — verifies rendering and values.schema.json
# Phase 2 (needs cluster): kubectl apply --dry-run=server — validates against k8s API
#
# Usage: ./tests/test-core-chart.sh [OPTIONS]
#   --charts-path PATH   Path containing the core/ chart dir (default: .)
#   --skip-server        Skip Phase 2 (kubectl dry-run)
#   --fail-fast          Stop on first failure
#   -v, --verbose        Print full helm output on failure
#   --help

set -euo pipefail

# ── Config ────────────────────────────────────────────────────────────────────
CHARTS_PATH="${CHARTS_PATH:-.}"
RELEASE="tc"          # short release name keeps generated resource names < 63 chars
NAMESPACE="helm-test-$$"
SKIP_SERVER=false
FAIL_FAST=false
VERBOSE=false

# ── State ─────────────────────────────────────────────────────────────────────
PASS=0; FAIL=0; SKIP=0
declare -a FAILURES=()

# ── Colors ────────────────────────────────────────────────────────────────────
RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'
BLUE='\033[0;34m'; CYAN='\033[0;36m'; NC='\033[0m'

# ── Args ──────────────────────────────────────────────────────────────────────
while [[ $# -gt 0 ]]; do
  case $1 in
    --charts-path) CHARTS_PATH="$2"; shift 2 ;;
    --skip-server) SKIP_SERVER=true; shift ;;
    --fail-fast)   FAIL_FAST=true;   shift ;;
    -v|--verbose)  VERBOSE=true;     shift ;;
    --help)
      sed -n '2,10p' "$0" | sed 's/^# \?//'
      exit 0 ;;
    *) echo "Unknown option: $1"; exit 1 ;;
  esac
done

# PostgreSQL is always required by the chart
BASE="--set postgresql.external.host=postgres --set postgresql.auth.password=testpw"

# ── Helpers ───────────────────────────────────────────────────────────────────

# Check that a specific template file was rendered (via Source comment)
has_tmpl()  { grep -q "# Source: core/templates/$1" <<< "$2"; }
lacks_tmpl(){ ! grep -q "# Source: core/templates/$1" <<< "$2"; }

# Check that a specific Kubernetes Kind appears/is absent
has_kind()  { grep -q "^kind: $1$" <<< "$2"; }
lacks_kind(){ ! grep -q "^kind: $1$" <<< "$2"; }

# Check that a specific string appears/is absent anywhere in rendered output
has_str()  { grep -q "$1" <<< "$2"; }
lacks_str(){ ! grep -q "$1" <<< "$2"; }

record_pass() { echo -e "  ${GREEN}✓${NC} $1"; (( PASS++ )) || true; }
record_skip() { echo -e "  ${YELLOW}~${NC} $1 [${2}]"; (( SKIP++ )) || true; }
record_fail() {
  echo -e "  ${RED}✗${NC} $1: $2"
  FAILURES+=("$1: $2")
  (( FAIL++ )) || true
  $FAIL_FAST && { print_summary; exit 1; }
}

print_summary() {
  echo ""
  echo -e "${BLUE}══════════════════════════════════════════${NC}"
  echo -e "Results: ${GREEN}${PASS} passed${NC}  ${RED}${FAIL} failed${NC}  ${YELLOW}${SKIP} skipped${NC}"
  if [[ ${#FAILURES[@]} -gt 0 ]]; then
    echo ""
    echo -e "${RED}Failures:${NC}"
    for f in "${FAILURES[@]}"; do echo -e "  ${RED}▸${NC} $f"; done
  fi
  echo -e "${BLUE}══════════════════════════════════════════${NC}"
}

section() { echo ""; echo -e "${CYAN}── $1 ──${NC}"; }

# ── Core test runner ──────────────────────────────────────────────────────────
# T <name> <extra-flags> <must-have-tmpls> <must-lack-tmpls> <must-have-kinds> <must-lack-kinds> [<must-have-strs> [<must-lack-strs>]]
#
# All args after <name> are optional (pass "" to skip).
# <must-have-tmpls> / <must-lack-tmpls>  : space-separated template basenames
# <must-have-kinds> / <must-lack-kinds>  : space-separated Kubernetes Kind names
# <must-have-strs>  / <must-lack-strs>   : space-separated substrings to grep in rendered output
T() {
  local name="$1"
  local flags="${2:-}"
  local must_tmpls="${3:-}"
  local lack_tmpls="${4:-}"
  local must_kinds="${5:-}"
  local lack_kinds="${6:-}"
  local must_strs="${7:-}"
  local lack_strs="${8:-}"

  # Phase 1: helm template
  local output
  # shellcheck disable=SC2086
  if ! output=$(helm template "$RELEASE" "$CHARTS_PATH/core" \
      --namespace "$NAMESPACE" $BASE $flags 2>&1); then
    record_fail "$name" "helm template error: $(echo "$output" | head -1)"
    [[ "$VERBOSE" == "true" ]] && echo "$output" >&2
    return 0
  fi

  local err=""

  for t in $must_tmpls; do
    has_tmpl "$t" "$output" || { err="missing template: $t"; break; }
  done
  [[ -n "$err" ]] && { record_fail "$name" "$err"; return 0; }

  for t in $lack_tmpls; do
    lacks_tmpl "$t" "$output" || { err="unexpected template: $t"; break; }
  done
  [[ -n "$err" ]] && { record_fail "$name" "$err"; return 0; }

  for k in $must_kinds; do
    has_kind "$k" "$output" || { err="missing kind: $k"; break; }
  done
  [[ -n "$err" ]] && { record_fail "$name" "$err"; return 0; }

  for k in $lack_kinds; do
    lacks_kind "$k" "$output" || { err="unexpected kind: $k"; break; }
  done
  [[ -n "$err" ]] && { record_fail "$name" "$err"; return 0; }

  for s in $must_strs; do
    has_str "$s" "$output" || { err="missing string: $s"; break; }
  done
  [[ -n "$err" ]] && { record_fail "$name" "$err"; return 0; }

  for s in $lack_strs; do
    lacks_str "$s" "$output" || { err="unexpected string: $s"; break; }
  done
  [[ -n "$err" ]] && { record_fail "$name" "$err"; return 0; }

  # Phase 2: server dry-run (skipped if cluster unreachable or --skip-server)
  if [[ "${KUBE_OK:-}" == "1" ]]; then
    # Skip server dry-run for resources that need CRDs not present on this cluster
    local skip_crd=""
    has_kind "HTTPRoute" "$output"               && [[ -z "${HAS_HTTPROUTE:-}" ]] && skip_crd="HTTPRoute CRD absent"
    has_kind "Route" "$output"                   && [[ -z "${HAS_ROUTE:-}" ]]     && skip_crd="Route CRD absent"
    has_kind "SecurityContextConstraints" "$output" && [[ -z "${HAS_SCC:-}" ]]   && skip_crd="SCC CRD absent"

    if [[ -n "$skip_crd" ]]; then
      record_pass "$name (template-only — $skip_crd)"
      return 0
    fi

    local dry_out
    if ! dry_out=$(echo "$output" | kubectl apply \
        --dry-run=server --namespace "$NAMESPACE" -f - 2>&1); then
      record_fail "$name" "server dry-run: $(echo "$dry_out" | head -1)"
      [[ "$VERBOSE" == "true" ]] && echo "$dry_out" >&2
      return 0
    fi
  fi

  record_pass "$name"
}

# Tneg — expect helm template to FAIL (schema violation tests)
Tneg() {
  local name="$1" flags="${2:-}"
  local output
  # shellcheck disable=SC2086
  if output=$(helm template "$RELEASE" "$CHARTS_PATH/core" \
      --namespace "$NAMESPACE" $BASE $flags 2>&1); then
    record_fail "$name" "expected helm template to fail but it succeeded"
  else
    record_pass "$name (correctly rejected)"
  fi
}

# ── Setup ─────────────────────────────────────────────────────────────────────
echo -e "${BLUE}╔══════════════════════════════════════════╗${NC}"
echo -e "${BLUE}║   Core Helm Chart — Option Test Suite    ║${NC}"
echo -e "${BLUE}╚══════════════════════════════════════════╝${NC}"
echo -e "Charts path : ${YELLOW}${CHARTS_PATH}/core${NC}"
echo -e "Release     : ${YELLOW}${RELEASE}${NC}"
echo -e "Namespace   : ${YELLOW}${NAMESPACE}${NC}"
echo ""

if ! command -v helm &>/dev/null; then
  echo -e "${RED}✗ helm not found in PATH${NC}"; exit 1
fi

KUBE_OK=""
if ! $SKIP_SERVER; then
  if kubectl cluster-info &>/dev/null 2>&1; then
    KUBE_OK=1
    echo -e "${GREEN}✓ Cluster reachable — Phase 2 (server dry-run) enabled${NC}"

    # Create test namespace (idempotent)
    kubectl create namespace "$NAMESPACE" --dry-run=client -o yaml \
      | kubectl apply -f - >/dev/null

    # Detect optional CRDs
    kubectl get crd httproutes.gateway.networking.k8s.io &>/dev/null \
      && { HAS_HTTPROUTE=1; echo -e "${GREEN}  ✓ Gateway API CRDs present (HTTPRoute)${NC}"; } \
      || echo -e "${YELLOW}  ~ Gateway API CRDs absent — HTTPRoute tests are template-only${NC}"

    kubectl get crd routes.route.openshift.io &>/dev/null \
      && { HAS_ROUTE=1; echo -e "${GREEN}  ✓ OpenShift Route CRD present${NC}"; } \
      || echo -e "${YELLOW}  ~ OpenShift Route CRD absent — Route tests are template-only${NC}"

    kubectl get crd securitycontextconstraints.security.openshift.io &>/dev/null \
      && { HAS_SCC=1; echo -e "${GREEN}  ✓ OpenShift SCC CRD present${NC}"; } \
      || echo -e "${YELLOW}  ~ OpenShift SCC CRD absent — SCC tests are template-only${NC}"
  else
    echo -e "${YELLOW}~ Cluster unreachable — Phase 2 skipped (template-only)${NC}"
  fi
else
  echo -e "${YELLOW}~ Phase 2 skipped (--skip-server)${NC}"
fi

# Always-rendered templates (baseline)
ALWAYS="statefulset.yaml headless-service.yaml service.yaml serviceaccount.yaml admin-secret.yaml postgresql-configmap.yaml networkpolicy.yaml poddisruptionbudget.yaml"
# Optional-feature templates (never rendered by default)
OPTIONALS="kafka-configmap.yaml kafka-secret.yaml grafana-configmap.yaml grafana-secret.yaml \
           hpa.yaml httproute.yaml route.yaml \
           scc.yaml clusterrole.yaml clusterrolebinding.yaml \
           plugin-configmap.yaml plugin-deploy-pvc.yaml"

cleanup() {
  [[ "${KUBE_OK:-}" == "1" ]] && \
    kubectl delete namespace "$NAMESPACE" --ignore-not-found >/dev/null 2>&1 || true
}
trap cleanup EXIT

# ═══════════════════════════════════════════════════════════════════════════════
#  TEST CASES
# ═══════════════════════════════════════════════════════════════════════════════

# ── Baseline ──────────────────────────────────────────────────────────────────
section "Baseline"

T "baseline-all-defaults" "" \
  "$ALWAYS postgresql-secret.yaml" \
  "$OPTIONALS" \
  "StatefulSet Service ServiceAccount" "" \
  "wait-for-db NetworkPolicy PodDisruptionBudget"

# ── ServiceAccount ────────────────────────────────────────────────────────────
section "ServiceAccount"

T "sa-create-true" \
  "--set serviceAccount.create=true" \
  "serviceaccount.yaml" "" "ServiceAccount" ""

T "sa-create-false" \
  "--set serviceAccount.create=false" \
  "" "serviceaccount.yaml" "" ""

# ── RBAC ──────────────────────────────────────────────────────────────────────
section "RBAC"

T "rbac-disabled" "" \
  "" "clusterrole.yaml clusterrolebinding.yaml" \
  "" "ClusterRole ClusterRoleBinding"

T "rbac-cluster-scope" \
  "--set rbac.create=true" \
  "clusterrole.yaml clusterrolebinding.yaml" "" \
  "ClusterRole ClusterRoleBinding" ""

T "rbac-namespace-scope" \
  "--set rbac.create=true --set multiTenancy.rbacScope=namespace" \
  "clusterrole.yaml clusterrolebinding.yaml" "" \
  "Role RoleBinding" "ClusterRole ClusterRoleBinding"

T "rbac-configmap-access" \
  "--set rbac.create=true --set rbac.allowConfigMapAccess=true" \
  "clusterrole.yaml" "" "" ""

T "rbac-secret-access" \
  "--set rbac.create=true --set rbac.allowSecretAccess=true" \
  "clusterrole.yaml" "" "" ""

T "rbac-all-access" \
  "--set rbac.create=true --set rbac.allowConfigMapAccess=true --set rbac.allowSecretAccess=true" \
  "clusterrole.yaml" "" "" ""

# ── Autoscaling / HPA ─────────────────────────────────────────────────────────
section "Autoscaling (HPA)"

T "hpa-disabled" "" \
  "" "hpa.yaml" "" "HorizontalPodAutoscaler"

T "hpa-cpu-only" \
  "--set autoscaling.enabled=true" \
  "hpa.yaml" "" "HorizontalPodAutoscaler" ""

T "hpa-cpu-and-memory" \
  "--set autoscaling.enabled=true --set autoscaling.targetMemoryUtilizationPercentage=80" \
  "hpa.yaml" "" "HorizontalPodAutoscaler" ""

# ── PostgreSQL ────────────────────────────────────────────────────────────────
section "PostgreSQL"

T "pg-inline-password" "" \
  "postgresql-secret.yaml" "" "" ""

T "pg-existing-secret" \
  "--set postgresql.auth.existingSecret=my-pg-secret" \
  "" "postgresql-secret.yaml" "" ""

T "pg-ssl-enabled" \
  "--set postgresql.ssl.enabled=true" \
  "postgresql-configmap.yaml" "" "" ""

T "pg-custom-jdbc-url" \
  "--set postgresql.advanced.customJdbcUrl=jdbc:postgresql://custom:5432/mydb" \
  "postgresql-configmap.yaml" "" "" ""

# ── Kafka ─────────────────────────────────────────────────────────────────────
section "Kafka"

T "kafka-disabled" "" \
  "" "kafka-configmap.yaml kafka-secret.yaml" "" ""

T "kafka-basic" \
  "--set kafka.enabled=true --set kafka.bootstrapServers=kafka:9092" \
  "kafka-configmap.yaml" "kafka-secret.yaml" "" ""

T "kafka-ssl" \
  "--set kafka.enabled=true --set kafka.bootstrapServers=kafka:9092 --set kafka.ssl.enabled=true" \
  "kafka-configmap.yaml" "" "" ""

T "kafka-sasl-plain" \
  "--set kafka.enabled=true --set kafka.bootstrapServers=kafka:9092 --set kafka.auth.mechanism=PLAIN --set kafka.auth.username=user --set kafka.auth.password=pass" \
  "kafka-configmap.yaml kafka-secret.yaml" "" "" ""

T "kafka-sasl-scram256" \
  "--set kafka.enabled=true --set kafka.bootstrapServers=kafka:9092 --set kafka.auth.mechanism=SCRAM-SHA-256 --set kafka.auth.username=user --set kafka.auth.password=pass" \
  "kafka-configmap.yaml kafka-secret.yaml" "" "" ""

T "kafka-sasl-scram512" \
  "--set kafka.enabled=true --set kafka.bootstrapServers=kafka:9092 --set kafka.auth.mechanism=SCRAM-SHA-512 --set kafka.auth.username=user --set kafka.auth.password=pass" \
  "kafka-configmap.yaml kafka-secret.yaml" "" "" ""

T "kafka-existing-secret" \
  "--set kafka.enabled=true --set kafka.bootstrapServers=kafka:9092 --set kafka.auth.username=user --set kafka.auth.existingSecret=my-kafka-secret" \
  "kafka-configmap.yaml" "kafka-secret.yaml" "" ""

T "kafka-ssl-and-sasl" \
  "--set kafka.enabled=true --set kafka.bootstrapServers=kafka:9092 --set kafka.ssl.enabled=true --set kafka.auth.mechanism=PLAIN --set kafka.auth.username=user --set kafka.auth.password=pass" \
  "kafka-configmap.yaml kafka-secret.yaml" "" "" ""

# ── Grafana ───────────────────────────────────────────────────────────────────
section "Grafana"

T "grafana-disabled" "" \
  "" "grafana-configmap.yaml grafana-secret.yaml" "" ""

T "grafana-basic" \
  "--set grafana.enabled=true --set grafana.url=http://grafana:3000" \
  "grafana-configmap.yaml grafana-secret.yaml" "" "" ""

T "grafana-apitoken" \
  "--set grafana.enabled=true --set grafana.url=http://grafana:3000 --set grafana.auth.apiToken=mytoken123" \
  "grafana-configmap.yaml grafana-secret.yaml" "" "" ""

T "grafana-existing-secret" \
  "--set grafana.enabled=true --set grafana.url=http://grafana:3000 --set grafana.auth.existingSecret=my-grafana-secret" \
  "grafana-configmap.yaml" "grafana-secret.yaml" "" ""

T "grafana-no-datasource" \
  "--set grafana.enabled=true --set grafana.url=http://grafana:3000 --set grafana.datasource.enabled=false" \
  "grafana-configmap.yaml" "" "" ""

T "grafana-no-dashboards" \
  "--set grafana.enabled=true --set grafana.url=http://grafana:3000 --set grafana.dashboards.enabled=false" \
  "grafana-configmap.yaml" "" "" ""

T "grafana-no-plugin-autoinstall" \
  "--set grafana.enabled=true --set grafana.url=http://grafana:3000 --set grafana.plugin.autoInstall=false" \
  "grafana-configmap.yaml" "" "" ""

# ── Plugins ───────────────────────────────────────────────────────────────────
section "Plugins"

# Reusable base for a single URL-sourced plugin (no config files)
PL_URL="--set plugins.enabled=true --set plugins.list[0].name=test --set plugins.list[0].enabled=true --set plugins.list[0].source=url --set plugins.list[0].url=https://example.com/plugin.kar"

T "plugins-disabled" "" \
  "" "plugin-configmap.yaml plugin-deploy-pvc.yaml" \
  "" "" \
  "" "install-plugins"

T "plugins-enabled-no-config-files" \
  "$PL_URL" \
  "plugin-deploy-pvc.yaml" "plugin-configmap.yaml" \
  "PersistentVolumeClaim" "" \
  "install-plugins" "checksum/plugin-config"

T "plugins-with-boot-files" \
  "$PL_URL --set plugins.list[0].bootFiles[0].name=cortex.boot --set plugins.list[0].bootFiles[0].content=opennms-plugin-cortex" \
  "plugin-deploy-pvc.yaml plugin-configmap.yaml" "" \
  "" "" \
  "install-plugins checksum/plugin-config" ""

T "plugins-maven-source" \
  "--set plugins.enabled=true --set plugins.list[0].name=test --set plugins.list[0].enabled=true --set plugins.list[0].source=maven --set plugins.list[0].repository=https://maven.example.com --set plugins.list[0].artifact=org.example:plugin:1.0:kar" \
  "plugin-deploy-pvc.yaml" "plugin-configmap.yaml" \
  "" "" \
  "install-plugins" ""

# ── overlayConfigMaps ─────────────────────────────────────────────────────────
section "overlayConfigMaps"

T "overlaycm-empty" "" \
  "" "" "" "" \
  "" "OVERLAY_CONFIG_MAPS"

T "overlaycm-single" \
  "--set overlayConfigMaps[0].name=my-configmap" \
  "" "" "" "" \
  "OVERLAY_CONFIG_MAPS overlay-configmap-0 overlay-configmaps-work" ""

T "overlaycm-with-overlay-volume" \
  "--set overlayConfigMaps[0].name=my-configmap --set overlayVolume.enabled=true" \
  "" "" "" "" \
  "OVERLAY_CONFIG_MAPS overlay-configmaps-work" ""

T "overlaycm-and-plugins" \
  "--set overlayConfigMaps[0].name=my-configmap $PL_URL" \
  "plugin-deploy-pvc.yaml" "" "" "" \
  "OVERLAY_CONFIG_MAPS install-plugins overlay-configmaps-work" ""

# ── Gateway API (HTTPRoute) ───────────────────────────────────────────────────
section "Gateway API (HTTPRoute)"

T "gateway-disabled" "" \
  "" "httproute.yaml" "" "HTTPRoute"

T "gateway-basic" \
  "--set gateway.enabled=true --set gateway.name=my-gw" \
  "httproute.yaml" "" "HTTPRoute" ""

T "gateway-with-sectionname" \
  "--set gateway.enabled=true --set gateway.name=my-gw --set gateway.sectionName=https" \
  "httproute.yaml" "" "" ""

T "gateway-cross-namespace" \
  "--set gateway.enabled=true --set gateway.name=my-gw --set gateway.namespace=gateway-ns" \
  "httproute.yaml" "" "" ""

T "gateway-multi-host" \
  "--set gateway.enabled=true --set gateway.name=my-gw --set gateway.hosts[0]=a.example.com --set gateway.hosts[1]=b.example.com" \
  "httproute.yaml" "" "" ""

# ── OpenShift Route ───────────────────────────────────────────────────────────
section "OpenShift Route"

T "route-disabled" "" \
  "" "route.yaml" "" ""

T "route-basic" \
  "--set route.enabled=true" \
  "route.yaml" "" "Route" ""

T "route-custom-host-and-path" \
  "--set route.enabled=true --set route.host=opennms.example.com --set route.path=/opennms" \
  "route.yaml" "" "" ""

T "route-tls-edge" \
  "--set route.enabled=true --set route.tls.termination=edge" \
  "route.yaml" "" "" ""

# ── NetworkPolicy ─────────────────────────────────────────────────────────────
section "NetworkPolicy"

T "netpol-disabled" \
  "--set networkPolicy.enabled=false" \
  "" "networkpolicy.yaml" "" "NetworkPolicy"

T "netpol-basic" \
  "--set networkPolicy.enabled=true" \
  "networkpolicy.yaml" "" "NetworkPolicy" ""

# ── PodDisruptionBudget ───────────────────────────────────────────────────────
section "PodDisruptionBudget"

T "pdb-disabled" \
  "--set podDisruptionBudget.enabled=false" \
  "" "poddisruptionbudget.yaml" "" "PodDisruptionBudget"

T "pdb-min-available" \
  "--set podDisruptionBudget.enabled=true" \
  "poddisruptionbudget.yaml" "" "PodDisruptionBudget" ""

T "pdb-max-unavailable" \
  "--set podDisruptionBudget.enabled=true --set podDisruptionBudget.minAvailable=0 --set podDisruptionBudget.maxUnavailable=1" \
  "poddisruptionbudget.yaml" "" "" ""

# ── OpenShift SCC ─────────────────────────────────────────────────────────────
section "OpenShift SCC"

T "scc-disabled" "" \
  "" "scc.yaml" "" ""

T "scc-create" \
  "--set scc.create=true" \
  "scc.yaml" "" "SecurityContextConstraints" ""

# ── MultiTenancy ──────────────────────────────────────────────────────────────
section "MultiTenancy"

T "multitenant-disabled" "" "" "" "" ""

T "multitenant-cluster-rbac" \
  "--set multiTenancy.enabled=true --set rbac.create=true" \
  "clusterrole.yaml clusterrolebinding.yaml" "" \
  "ClusterRole ClusterRoleBinding" ""

T "multitenant-namespace-rbac" \
  "--set multiTenancy.enabled=true --set multiTenancy.rbacScope=namespace --set rbac.create=true" \
  "clusterrole.yaml clusterrolebinding.yaml" "" \
  "Role RoleBinding" "ClusterRole ClusterRoleBinding"

T "multitenant-network-isolation" \
  "--set multiTenancy.enabled=true --set multiTenancy.networkIsolation=true --set networkPolicy.enabled=true" \
  "networkpolicy.yaml" "" "NetworkPolicy" ""

# ── Karaf / Startup ───────────────────────────────────────────────────────────
section "Karaf / Startup"

# KARAF_CLEAN_ALL and KARAF_CLEAN_CACHE env vars are always present in the main container
T "karaf-env-always-rendered" "" \
  "" "" "" "" \
  "KARAF_CLEAN_ALL KARAF_CLEAN_CACHE" "karaf-clean-data"

# cleanAll=true without karafDataVolume: env passes through as-is, no init container
T "karaf-cleanAll-no-volume" \
  "--set karaf.cleanAll=true --set karafDataVolume.enabled=false" \
  "" "" "" "" \
  "KARAF_CLEAN_ALL" "karaf-clean-data"

# cleanAll=true with karafDataVolume: init container injected to wipe contents, PVC mounted
T "karaf-cleanAll-with-karafDataVolume" \
  "--set karaf.cleanAll=true --set karafDataVolume.enabled=true" \
  "" "" "" "" \
  "karaf-clean-data opennms-karaf-data-volume" ""

# karafDataVolume enabled, cleanAll=false: PVC mounted but no init container
T "karafDataVolume-no-cleanAll" \
  "--set karafDataVolume.enabled=true --set karaf.cleanAll=false" \
  "" "" "" "" \
  "opennms-karaf-data-volume" "karaf-clean-data"

# waitForDB init container — enabled by default
T "waitForDB-enabled-default" "" \
  "" "" "" "" \
  "wait-for-db" ""

# waitForDB disabled explicitly
T "waitForDB-disabled" \
  "--set waitForDB.enabled=false" \
  "" "" "" "" \
  "" "wait-for-db"

# ── Update Strategy ────────────────────────────────────────────────────────────
section "Update Strategy"

# Default is RollingUpdate
T "strategy-default-rollingupdate" "" \
  "" "" "" "" \
  "RollingUpdate" "OnDelete"

# Override to OnDelete (for manual pod replacement control)
T "strategy-on-delete" \
  "--set updateStrategy.type=OnDelete" \
  "" "" "" "" \
  "OnDelete" "RollingUpdate"

# ── Extra Environment Variables ────────────────────────────────────────────────
section "Extra Environment Variables"

# No extra env vars by default
T "extraenv-empty" "" \
  "" "" "" "" \
  "" "MY_EXTRA_VAR"

# Plain value is injected into the main container
T "extraenv-plain-value" \
  "--set extraEnv[0].name=MY_EXTRA_VAR --set extraEnv[0].value=hello" \
  "" "" "" "" \
  "MY_EXTRA_VAR" ""

# secretKeyRef variant is injected correctly
T "extraenv-secret-ref" \
  "--set extraEnv[0].name=MY_SECRET_VAR --set extraEnv[0].valueFrom.secretKeyRef.name=my-secret --set extraEnv[0].valueFrom.secretKeyRef.key=my-key" \
  "" "" "" "" \
  "MY_SECRET_VAR my-secret" ""

# ── Init / Extra Containers ───────────────────────────────────────────────────
section "Init / Extra Containers"

# User-defined init container appears in rendered output
T "initcontainers-custom" \
  "--set initContainers[0].name=my-init --set initContainers[0].image=busybox --set initContainers[0].command[0]=sh" \
  "" "" "" "" \
  "my-init" ""

# User-defined sidecar appears in rendered output
T "extracontainers-sidecar" \
  "--set extraContainers[0].name=my-sidecar --set extraContainers[0].image=busybox" \
  "" "" "" "" \
  "my-sidecar" ""

# ── Topology Spread Constraints ───────────────────────────────────────────────
section "Topology Spread Constraints"

# Constraint is rendered when set
T "topologyspread-zone" \
  "--set topologySpreadConstraints[0].maxSkew=1 --set topologySpreadConstraints[0].topologyKey=topology.kubernetes.io/zone --set topologySpreadConstraints[0].whenUnsatisfiable=ScheduleAnyway" \
  "" "" "" "" \
  "topologySpreadConstraints topology.kubernetes.io/zone" ""

# ── Schema Validation (negative tests) ───────────────────────────────────────
section "Schema Validation (expect rejection)"

Tneg "schema-invalid-pullpolicy" \
  "--set image.pullPolicy=Invalid"

Tneg "schema-invalid-strategy" \
  "--set updateStrategy.type=Invalid"

# ── Kitchen Sink ──────────────────────────────────────────────────────────────
section "Kitchen Sink"

# All standard k8s features combined
KS_STANDARD="--set kafka.enabled=true --set kafka.bootstrapServers=kafka:9092"
KS_STANDARD+=" --set grafana.enabled=true --set grafana.url=http://grafana:3000"
KS_STANDARD+=" --set rbac.create=true"

KS_STANDARD+=" --set networkPolicy.enabled=true"
KS_STANDARD+=" --set podDisruptionBudget.enabled=true"
KS_STANDARD+=" --set gateway.enabled=true --set gateway.name=my-gw"

T "kitchen-sink-standard" "$KS_STANDARD" \
  "kafka-configmap.yaml grafana-configmap.yaml httproute.yaml networkpolicy.yaml poddisruptionbudget.yaml clusterrole.yaml" \
  "hpa.yaml" "" ""

# Multi-tenant namespace-scope with Route instead of Gateway
KS_MULTITENANT="--set kafka.enabled=true --set kafka.bootstrapServers=kafka:9092"
KS_MULTITENANT+=" --set kafka.ssl.enabled=true --set kafka.auth.mechanism=PLAIN --set kafka.auth.username=u --set kafka.auth.password=p"
KS_MULTITENANT+=" --set grafana.enabled=true --set grafana.url=http://grafana:3000"
KS_MULTITENANT+=" --set rbac.create=true"
KS_MULTITENANT+=" --set multiTenancy.enabled=true --set multiTenancy.rbacScope=namespace"
KS_MULTITENANT+=" --set networkPolicy.enabled=true"
KS_MULTITENANT+=" --set podDisruptionBudget.enabled=true"
KS_MULTITENANT+=" --set route.enabled=true"

T "kitchen-sink-multitenant" "$KS_MULTITENANT" \
  "kafka-configmap.yaml kafka-secret.yaml grafana-configmap.yaml route.yaml networkpolicy.yaml poddisruptionbudget.yaml clusterrole.yaml" \
  "hpa.yaml httproute.yaml" \
  "Role RoleBinding" "ClusterRole ClusterRoleBinding"

# ── Summary ───────────────────────────────────────────────────────────────────
print_summary
[[ $FAIL -eq 0 ]]
