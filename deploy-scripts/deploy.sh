#!/bin/bash
# OpenNMS Deployment Script
# Deploys OpenNMS Core + PostgreSQL, with optional Kafka, Grafana, and Kafka UI.

set -e

# Color output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

# Temporary files
TEMP_VALUES_FILE=""

cleanup() {
  if [[ -n "$TEMP_VALUES_FILE" ]] && [[ -f "$TEMP_VALUES_FILE" ]]; then
    rm -f "$TEMP_VALUES_FILE"
  fi
}
trap cleanup EXIT

usage() {
  cat <<EOF
${GREEN}OpenNMS Deployment Script${NC}

${YELLOW}Usage:${NC}
  $0 [OPTIONS]

${YELLOW}Core Options:${NC}
  -n, --namespace NAMESPACE      Kubernetes namespace (default: opennms)
  -r, --release RELEASE_NAME     Helm release name (default: opennms)
  -p, --path CHARTS_PATH         Path to Helm charts (default: .)
  -h, --host HOSTNAME            Gateway hostname for OpenNMS (default: opennms.example.com)
  -t, --tag IMAGE_TAG            OpenNMS image tag (default: bleeding)
  -c, --cpu CPU                  CPU request/limit as request/limit (default: 500m/2000m)
  -m, --memory MEMORY            Memory request/limit as request/limit (default: 2Gi/8Gi)

${YELLOW}Component Flags:${NC}
  --with-kafka                   Deploy Kafka
  --with-grafana                 Deploy Grafana
  --kafka-ui                     Deploy Kafka UI web console (requires --with-kafka)

${YELLOW}Component Hostnames:${NC}
  --kafka-ui-host HOSTNAME       Gateway hostname for Kafka UI (default: kafka-ui.example.com)
  --grafana-host HOSTNAME        Gateway hostname for Grafana (default: grafana.example.com)
  --grafana-password PASSWORD    Grafana admin password (default: admin)
  --admin-password PASSWORD      OpenNMS Core admin password (default: auto-generated)

${YELLOW}Gateway Options:${NC}
  -g, --gateway NAME             Gateway resource name to attach to (default: "")
  --gateway-controller-namespace NAMESPACE
                                  Namespace for Envoy Gateway controller (default: envoy-gateway-system)
  --gateway-class NAME           GatewayClass name for auto-created Gateway (default: eg)
  --gateway-namespace NAMESPACE  Gateway namespace (default: same as --namespace)
  --gateway-listener NAME        Gateway listener/sectionName to target (optional)
  --auto-create-gateway          Create Gateway if missing

${YELLOW}Overlay ConfigMaps:${NC}
  --overlay-configmap NAME[:unzip]
                                 Mount a ConfigMap as an overlay onto /opt/opennms-overlay before
                                 startup. Append :unzip to extract zip archives instead of plain copy.
                                 Can be specified multiple times; order determines apply order.

${YELLOW}Other:${NC}
  --skip-confirm                 Skip confirmation prompt
  --dry-run                      Show what would be deployed without deploying
  --verbose                      Print generated values.yaml before deploying Core
  --help                         Show this help message
EOF
}

# Defaults
NAMESPACE="opennms"
RELEASE_NAME="opennms"
CHARTS_PATH="."
HOSTNAME="opennms.example.com"
GATEWAY_NAME=""
GATEWAY_CONTROLLER_NAMESPACE="envoy-gateway-system"
GATEWAY_CLASS_NAME="eg"
GATEWAY_NAMESPACE=""
GATEWAY_LISTENER=""
CPU_REQUEST="500m"
CPU_LIMIT="2000m"
MEMORY_REQUEST="2Gi"
MEMORY_LIMIT="8Gi"
AUTO_CREATE_GATEWAY=false
WITH_KAFKA=false
WITH_GRAFANA=false
KAFKA_UI=false
KAFKA_UI_HOST="kafka-ui.example.com"
GRAFANA_HOST="grafana.example.com"
GRAFANA_PASSWORD="admin"
ADMIN_PASSWORD=""
OVERLAY_CONFIGMAPS=()
SKIP_CONFIRM=false
DRY_RUN=false
VERBOSE=false

while [[ $# -gt 0 ]]; do
  case $1 in
    -n|--namespace)                    NAMESPACE="$2";                    shift 2 ;;
    -r|--release)                      RELEASE_NAME="$2";                 shift 2 ;;
    -p|--path)                         CHARTS_PATH="$2";                  shift 2 ;;
    -h|--host)                         HOSTNAME="$2";                     shift 2 ;;
    -g|--gateway)                      GATEWAY_NAME="$2";                 shift 2 ;;
    -t|--tag)                          IMAGE_TAG="$2";                    shift 2 ;;
    --gateway-controller-namespace)    GATEWAY_CONTROLLER_NAMESPACE="$2"; shift 2 ;;
    --gateway-class)                   GATEWAY_CLASS_NAME="$2";           shift 2 ;;
    --gateway-namespace)               GATEWAY_NAMESPACE="$2";            shift 2 ;;
    --gateway-listener)                GATEWAY_LISTENER="$2";             shift 2 ;;
    --auto-create-gateway)             AUTO_CREATE_GATEWAY=true;          shift ;;
    -c|--cpu)                          CPU_REQUEST="${2%/*}"; CPU_LIMIT="${2#*/}"; shift 2 ;;
    -m|--memory)                       MEMORY_REQUEST="${2%/*}"; MEMORY_LIMIT="${2#*/}"; shift 2 ;;
    --with-kafka)                      WITH_KAFKA=true;                   shift ;;
    --with-grafana)                    WITH_GRAFANA=true;                 shift ;;
    --kafka-ui)                        KAFKA_UI=true;                     shift ;;
    --kafka-ui-host)                   KAFKA_UI_HOST="$2";                shift 2 ;;
    --grafana-host)                    GRAFANA_HOST="$2";                 shift 2 ;;
    --grafana-password)                GRAFANA_PASSWORD="$2";             shift 2 ;;
    --admin-password)                  ADMIN_PASSWORD="$2";               shift 2 ;;
    --overlay-configmap)               OVERLAY_CONFIGMAPS+=("$2");        shift 2 ;;
    --skip-confirm)                    SKIP_CONFIRM=true;                 shift ;;
    --dry-run)                         DRY_RUN=true;                      shift ;;
    --verbose)                         VERBOSE=true;                      shift ;;
    --help)                            usage; exit 0 ;;
    *)                                 echo "Unknown option: $1"; usage; exit 1 ;;
  esac
done

if [[ "$KAFKA_UI" == "true" ]] && [[ "$WITH_KAFKA" != "true" ]]; then
  echo -e "${RED}✗ --kafka-ui requires --with-kafka${NC}"
  exit 1
fi

if [[ -n "$GATEWAY_NAME" ]] && [[ -z "$GATEWAY_NAMESPACE" ]]; then
  GATEWAY_NAMESPACE="$NAMESPACE"
fi

check_prerequisites() {
  local missing=0

  echo -e "${BLUE}Checking prerequisites...${NC}"

  if ! command -v kubectl &> /dev/null; then
    echo -e "${RED}✗ kubectl not found${NC}"
    missing=1
  else
    echo -e "${GREEN}✓ kubectl found${NC}"
  fi

  if ! command -v helm &> /dev/null; then
    echo -e "${RED}✗ helm not found${NC}"
    missing=1
  else
    echo -e "${GREEN}✓ helm found${NC}"
  fi

  if ! kubectl cluster-info &> /dev/null; then
    echo -e "${RED}✗ Cannot connect to Kubernetes cluster${NC}"
    missing=1
  else
    echo -e "${GREEN}✓ Connected to Kubernetes cluster${NC}"
  fi

  if [[ $missing -eq 1 ]]; then
    echo -e "${RED}Missing prerequisites. Exiting.${NC}"
    exit 1
  fi

  echo ""
}

# ── Header ────────────────────────────────────────────────────────────────────
COMPONENTS="Core + PostgreSQL"
[[ "$WITH_KAFKA"   == "true" ]] && COMPONENTS="${COMPONENTS} + Kafka"
[[ "$KAFKA_UI"     == "true" ]] && COMPONENTS="${COMPONENTS} + Kafka UI"
[[ "$WITH_GRAFANA" == "true" ]] && COMPONENTS="${COMPONENTS} + Grafana"
[[ -n "$GATEWAY_NAME"        ]] && COMPONENTS="${COMPONENTS} + Gateway"

echo -e "${GREEN}=====================================${NC}"
echo -e "${GREEN}OpenNMS Deployment${NC}"
echo -e "${GREEN}Components: ${COMPONENTS}${NC}"
echo -e "${GREEN}=====================================${NC}"
echo -e "Namespace:           ${YELLOW}${NAMESPACE}${NC}"
echo -e "Release Name:        ${YELLOW}${RELEASE_NAME}${NC}"
echo -e "Charts Path:         ${YELLOW}${CHARTS_PATH}${NC}"
echo -e "OpenNMS Tag:         ${YELLOW}${IMAGE_TAG}${NC}"
if [[ -n "$GATEWAY_NAME" ]]; then
  echo -e "Gateway Name:        ${YELLOW}${GATEWAY_NAME}${NC}"
  echo -e "Gateway Ctrl NS:     ${YELLOW}${GATEWAY_CONTROLLER_NAMESPACE}${NC}"
  echo -e "Gateway Class:       ${YELLOW}${GATEWAY_CLASS_NAME}${NC}"
  echo -e "Gateway Namespace:   ${YELLOW}${GATEWAY_NAMESPACE}${NC}"
  [[ -n "$GATEWAY_LISTENER" ]] && echo -e "Gateway Listener:    ${YELLOW}${GATEWAY_LISTENER}${NC}"
  echo -e "Auto-create Gateway: ${YELLOW}${AUTO_CREATE_GATEWAY}${NC}"
  echo -e "OpenNMS Host:        ${YELLOW}${HOSTNAME}${NC}"
  [[ "$WITH_GRAFANA" == "true" ]] && echo -e "Grafana Host:        ${YELLOW}${GRAFANA_HOST}${NC}"
  [[ "$KAFKA_UI"     == "true" ]] && echo -e "Kafka UI Host:       ${YELLOW}${KAFKA_UI_HOST}${NC}"
fi
echo -e "CPU (request/limit): ${YELLOW}${CPU_REQUEST}/${CPU_LIMIT}${NC}"
echo -e "Memory (req/limit):  ${YELLOW}${MEMORY_REQUEST}/${MEMORY_LIMIT}${NC}"
echo -e "Dry Run:             ${YELLOW}${DRY_RUN}${NC}"
echo ""

check_prerequisites

if [[ "$SKIP_CONFIRM" != "true" ]]; then
  read -p "$(echo -e "${YELLOW}Continue with deployment?${NC} [y/N]: ")" -n 1 -r
  echo ""
  if [[ ! $REPLY =~ ^[Yy]$ ]]; then
    echo -e "${YELLOW}Deployment cancelled.${NC}"
    exit 0
  fi
fi

if [[ "$DRY_RUN" == "true" ]]; then
  echo -e "${YELLOW}DRY RUN MODE - No changes will be made${NC}"
  echo ""
fi

# ── Helpers ───────────────────────────────────────────────────────────────────

helm_install() {
  # helm_install <release> <chart> [extra helm args...]
  local release="$1" chart="$2"; shift 2
  if [[ "$DRY_RUN" == "true" ]]; then
    echo "[DRY-RUN] helm upgrade --install ${release} ${chart} $*"
  else
    helm upgrade --install "$release" "$chart" "$@"
  fi
}

# ── Deployment steps ──────────────────────────────────────────────────────────

STEP_NUM=1

# Step: Create namespace
echo -e "${BLUE}Step ${STEP_NUM}: Creating namespace...${NC}"
if [[ "$DRY_RUN" != "true" ]]; then
  kubectl create namespace "${NAMESPACE}" --dry-run=client -o yaml | kubectl apply -f -
else
  echo "[DRY-RUN] kubectl create namespace ${NAMESPACE}"
fi
STEP_NUM=$(( STEP_NUM + 1 ))

# Step: Gateway controller + CRDs (must precede any chart that creates HTTPRoute)
if [[ -n "$GATEWAY_NAME" ]]; then
  echo -e "${BLUE}Step ${STEP_NUM}: Installing/Updating Gateway controller...${NC}"
  GATEWAY_LISTENER_NAME="${GATEWAY_LISTENER:-http}"

  if [[ "$DRY_RUN" == "true" ]]; then
    echo "[DRY-RUN] helm upgrade --install eg oci://docker.io/envoyproxy/gateway-helm -n ${GATEWAY_CONTROLLER_NAMESPACE} --create-namespace --wait --timeout 3m"
    if [[ "$AUTO_CREATE_GATEWAY" == "true" ]]; then
      echo "[DRY-RUN] kubectl create namespace ${GATEWAY_NAMESPACE} --dry-run=client -o yaml | kubectl apply -f -"
      echo "[DRY-RUN] kubectl apply -f <generated Gateway ${GATEWAY_NAME} (wildcard listener) in ${GATEWAY_NAMESPACE}>"
    fi
  else
    helm upgrade --install eg oci://docker.io/envoyproxy/gateway-helm \
      -n "${GATEWAY_CONTROLLER_NAMESPACE}" \
      --create-namespace \
      --wait \
      --timeout 3m

    echo -e "${BLUE}Applying GatewayClass '${GATEWAY_CLASS_NAME}'...${NC}"
    kubectl apply -f - <<EOF
apiVersion: gateway.networking.k8s.io/v1
kind: GatewayClass
metadata:
  name: ${GATEWAY_CLASS_NAME}
spec:
  controllerName: gateway.envoyproxy.io/gatewayclass-controller
EOF

    echo -e "${BLUE}Waiting for GatewayClass '${GATEWAY_CLASS_NAME}' to be Accepted...${NC}"
    SECONDS_WAITED=0
    until kubectl get gatewayclass "${GATEWAY_CLASS_NAME}" \
        -o jsonpath='{.status.conditions[?(@.type=="Accepted")].status}' 2>/dev/null | grep -q "True"; do
      if (( SECONDS_WAITED >= 60 )); then
        echo -e "${RED}✗ GatewayClass '${GATEWAY_CLASS_NAME}' was not Accepted after 60s.${NC}"
        kubectl get gatewayclass "${GATEWAY_CLASS_NAME}" -o wide || true
        kubectl describe gatewayclass "${GATEWAY_CLASS_NAME}" || true
        echo -e "${YELLOW}Check that the controller in '${GATEWAY_CONTROLLER_NAMESPACE}' is running and its controllerName matches the GatewayClass.${NC}"
        exit 1
      fi
      sleep 3
      SECONDS_WAITED=$(( SECONDS_WAITED + 3 ))
    done
    echo -e "${GREEN}✓ GatewayClass '${GATEWAY_CLASS_NAME}' Accepted${NC}"

    if ! kubectl get gateway "${GATEWAY_NAME}" -n "${GATEWAY_NAMESPACE}" >/dev/null 2>&1; then
      if [[ "$AUTO_CREATE_GATEWAY" == "true" ]]; then
        echo -e "${YELLOW}Gateway '${GATEWAY_NAME}' not found in '${GATEWAY_NAMESPACE}'. Creating it...${NC}"
        kubectl create namespace "${GATEWAY_NAMESPACE}" --dry-run=client -o yaml | kubectl apply -f -
        kubectl apply -f - <<EOF
apiVersion: gateway.networking.k8s.io/v1
kind: Gateway
metadata:
  name: ${GATEWAY_NAME}
  namespace: ${GATEWAY_NAMESPACE}
spec:
  gatewayClassName: ${GATEWAY_CLASS_NAME}
  listeners:
    - name: ${GATEWAY_LISTENER_NAME}
      port: 80
      protocol: HTTP
EOF
      else
        echo -e "${RED}✗ Gateway '${GATEWAY_NAME}' not found in namespace '${GATEWAY_NAMESPACE}'.${NC}"
        echo -e "${YELLOW}Create it first, or re-run with --auto-create-gateway.${NC}"
        exit 1
      fi
    fi

    echo -e "${BLUE}Waiting for Gateway '${GATEWAY_NAME}' to be Programmed...${NC}"
    SECONDS_WAITED=0
    until kubectl get gateway "${GATEWAY_NAME}" -n "${GATEWAY_NAMESPACE}" \
        -o jsonpath='{.status.conditions[?(@.type=="Programmed")].status}' 2>/dev/null | grep -q "True"; do
      if (( SECONDS_WAITED >= 120 )); then
        echo -e "${RED}✗ Gateway '${GATEWAY_NAME}' was not Programmed after 120s.${NC}"
        echo ""
        kubectl get gateway "${GATEWAY_NAME}" -n "${GATEWAY_NAMESPACE}" -o wide || true
        echo ""
        kubectl describe gateway "${GATEWAY_NAME}" -n "${GATEWAY_NAMESPACE}" | tail -30 || true
        echo ""
        echo -e "${YELLOW}Troubleshooting:${NC}"
        echo -e "  • Check controller logs: ${BLUE}kubectl logs -n ${GATEWAY_CONTROLLER_NAMESPACE} -l control-plane=envoy-gateway -f${NC}"
        echo -e "  • Verify RBAC allows the controller to manage resources in '${GATEWAY_NAMESPACE}'"
        exit 1
      fi
      sleep 5
      SECONDS_WAITED=$(( SECONDS_WAITED + 5 ))
    done
    echo -e "${GREEN}✓ Gateway '${GATEWAY_NAME}' Programmed${NC}"
  fi
  echo -e "${GREEN}✓ Gateway controller ready${NC}"
  STEP_NUM=$(( STEP_NUM + 1 ))
fi

# Step: PostgreSQL
echo -e "${BLUE}Step ${STEP_NUM}: Deploying PostgreSQL...${NC}"
helm_install "${RELEASE_NAME}-postgresql" "${CHARTS_PATH}/dependencies/postgres" \
  --namespace "${NAMESPACE}" \
  --set database.name=opennms \
  --set database.username=opennms \
  --set database.password=opennms \
  --set persistence.size=10Gi \
  --wait \
  --timeout 5m
echo -e "${GREEN}✓ PostgreSQL deployed successfully${NC}"
STEP_NUM=$(( STEP_NUM + 1 ))

# Step: Kafka (optional)
if [[ "$WITH_KAFKA" == "true" ]]; then
  echo -e "${BLUE}Step ${STEP_NUM}: Deploying Kafka...${NC}"
  helm_install "${RELEASE_NAME}-kafka" "${CHARTS_PATH}/dependencies/kafka" \
    --namespace "${NAMESPACE}" \
    --wait \
    --timeout 5m
  echo -e "${GREEN}✓ Kafka deployed successfully${NC}"
  STEP_NUM=$(( STEP_NUM + 1 ))
fi

# Step: Kafka UI (optional, requires --with-kafka)
if [[ "$KAFKA_UI" == "true" ]]; then
  echo -e "${BLUE}Step ${STEP_NUM}: Deploying Kafka UI...${NC}"
  KAFKA_UI_ARGS=(
    --namespace "${NAMESPACE}"
    --set "kafka.bootstrapServers=${RELEASE_NAME}-kafka:9092"
  )
  if [[ -n "$GATEWAY_NAME" ]]; then
    KAFKA_UI_ARGS+=(
      --set gateway.enabled=true
      --set "gateway.name=${GATEWAY_NAME}"
      --set "gateway.namespace=${GATEWAY_NAMESPACE}"
      --set "gateway.hosts[0]=${KAFKA_UI_HOST}"
    )
    [[ -n "$GATEWAY_LISTENER" ]] && KAFKA_UI_ARGS+=(--set "gateway.sectionName=${GATEWAY_LISTENER}")
  fi
  helm_install "${RELEASE_NAME}-kafka-ui" "${CHARTS_PATH}/dependencies/kafka-ui" \
    "${KAFKA_UI_ARGS[@]}" \
    --wait \
    --timeout 3m
  echo -e "${GREEN}✓ Kafka UI deployed successfully${NC}"
  STEP_NUM=$(( STEP_NUM + 1 ))
fi

# Step: Grafana (optional)
if [[ "$WITH_GRAFANA" == "true" ]]; then
  echo -e "${BLUE}Step ${STEP_NUM}: Deploying Grafana...${NC}"
  GRAFANA_ARGS=(
    --namespace "${NAMESPACE}"
    --set "admin.password=${GRAFANA_PASSWORD}"
  )
  if [[ -n "$GATEWAY_NAME" ]]; then
    GRAFANA_ARGS+=(
      --set gateway.enabled=true
      --set "gateway.name=${GATEWAY_NAME}"
      --set "gateway.namespace=${GATEWAY_NAMESPACE}"
      --set "gateway.hosts[0]=${GRAFANA_HOST}"
    )
    [[ -n "$GATEWAY_LISTENER" ]] && GRAFANA_ARGS+=(--set "gateway.sectionName=${GATEWAY_LISTENER}")
  fi
  helm_install "${RELEASE_NAME}-grafana" "${CHARTS_PATH}/dependencies/grafana" \
    "${GRAFANA_ARGS[@]}" \
    --wait \
    --timeout 5m
  echo -e "${GREEN}✓ Grafana deployed successfully${NC}"
  STEP_NUM=$(( STEP_NUM + 1 ))
fi

# Step: OpenNMS Core
echo -e "${BLUE}Step ${STEP_NUM}: Deploying OpenNMS Core...${NC}"

TEMP_VALUES_FILE="/tmp/${RELEASE_NAME}-core-values.yaml"

cat > "${TEMP_VALUES_FILE}" <<EOF
replicaCount: 1

image:
  repository: opennms/horizon
  tag: "${IMAGE_TAG}"
  pullPolicy: IfNotPresent

postgresql:
  enabled: false
  external:
    enabled: true
    host: ${RELEASE_NAME}-postgresql
    port: 5432
    database: opennms
  auth:
    username: opennms
    password: opennms

karafDataVolume:
  enabled: true

dataVolume:
  enabled: true

etcArchiveVolume:
  enabled: true

logsVolume:
  enabled: true

mibVolume:
  enabled: true

requisitionVolume:
  enabled: true

adminPassword:
  value: "${ADMIN_PASSWORD}"

EOF

if [[ "$WITH_KAFKA" == "true" ]]; then
  cat >> "${TEMP_VALUES_FILE}" <<EOF
kafka:
  enabled: true
  bootstrapServers: "${RELEASE_NAME}-kafka:9092"

EOF
fi

if [[ "$WITH_GRAFANA" == "true" ]]; then
  cat >> "${TEMP_VALUES_FILE}" <<EOF
grafana:
  enabled: true
  url: "http://${RELEASE_NAME}-grafana:3000"
  auth:
    username: admin
    password: "${GRAFANA_PASSWORD}"

EOF
fi

cat >> "${TEMP_VALUES_FILE}" <<EOF
resources:
  limits:
    cpu: ${CPU_LIMIT}
    memory: ${MEMORY_LIMIT}
  requests:
    cpu: ${CPU_REQUEST}
    memory: ${MEMORY_REQUEST}

livenessProbe:
  httpGet:
    path: /opennms/login.jsp
    port: http
  initialDelaySeconds: 600
  periodSeconds: 30
  timeoutSeconds: 10
  failureThreshold: 6

readinessProbe:
  httpGet:
    path: /opennms/login.jsp
    port: http
  initialDelaySeconds: 300
  periodSeconds: 20
  timeoutSeconds: 5
  failureThreshold: 5

service:
  type: ClusterIP
  port: 8980

EOF

if [[ -n "$GATEWAY_NAME" ]]; then
  cat >> "${TEMP_VALUES_FILE}" <<EOF
gateway:
  enabled: true
  name: "${GATEWAY_NAME}"
  namespace: "${GATEWAY_NAMESPACE}"
  hosts:
    - "${HOSTNAME}"
  rootRedirect: true
  paths:
    - path: /opennms
      pathType: PathPrefix
EOF
  if [[ -n "$GATEWAY_LISTENER" ]]; then
    cat >> "${TEMP_VALUES_FILE}" <<EOF
  sectionName: "${GATEWAY_LISTENER}"
EOF
  fi
else
  cat >> "${TEMP_VALUES_FILE}" <<EOF
gateway:
  enabled: false
EOF
fi

if [[ ${#OVERLAY_CONFIGMAPS[@]} -gt 0 ]]; then
  echo "overlayConfigMaps:" >> "${TEMP_VALUES_FILE}"
  for cm in "${OVERLAY_CONFIGMAPS[@]}"; do
    name="${cm%%:*}"
    suffix="${cm#*:}"
    echo "  - name: \"${name}\"" >> "${TEMP_VALUES_FILE}"
    [[ "$suffix" == "unzip" && "$suffix" != "$cm" ]] && echo "    unzip: true" >> "${TEMP_VALUES_FILE}"
  done
  echo "" >> "${TEMP_VALUES_FILE}"
fi

if [[ "$VERBOSE" == "true" ]]; then
  echo -e "${BLUE}Generated values.yaml:${NC}"
  cat "${TEMP_VALUES_FILE}"
  echo ""
fi

if [[ "$DRY_RUN" == "true" ]]; then
  echo "[DRY-RUN] helm upgrade --install ${RELEASE_NAME}-core ${CHARTS_PATH}/core --namespace ${NAMESPACE} --values ${TEMP_VALUES_FILE} --dry-run --timeout 10m"
else
  helm upgrade --install "${RELEASE_NAME}-core" "${CHARTS_PATH}/core" \
    --namespace "${NAMESPACE}" \
    --values "${TEMP_VALUES_FILE}" \
    --wait \
    --timeout 10m
fi

echo -e "${GREEN}✓ OpenNMS Core deployed successfully${NC}"

# ── Summary ───────────────────────────────────────────────────────────────────

echo ""
echo -e "${GREEN}=====================================${NC}"
echo -e "${GREEN}Deployment Complete!${NC}"
echo -e "${GREEN}=====================================${NC}"
echo ""
echo -e "${YELLOW}Deployed Components:${NC}"
echo -e "  ✓ PostgreSQL Database"
[[ "$WITH_KAFKA"   == "true" ]] && echo -e "  ✓ Kafka"
[[ "$KAFKA_UI"     == "true" ]] && echo -e "  ✓ Kafka UI"
[[ "$WITH_GRAFANA" == "true" ]] && echo -e "  ✓ Grafana"
echo -e "  ✓ OpenNMS Core"
[[ -n "$GATEWAY_NAME"        ]] && echo -e "  ✓ Gateway Controller + HTTPRoute"
echo ""

if [[ "$DRY_RUN" != "true" ]]; then
  echo -e "${YELLOW}Resources:${NC}"
  kubectl get pods,svc -n "${NAMESPACE}"
  echo ""
fi

if [[ -n "$GATEWAY_NAME" ]] && [[ "$DRY_RUN" != "true" ]]; then
  echo -e "${YELLOW}Gateway status:${NC}"
  kubectl get gateway "${GATEWAY_NAME}" -n "${GATEWAY_NAMESPACE}" -o wide || true
  echo ""

  echo -e "${YELLOW}HTTPRoute status:${NC}"
  kubectl get httproute "${RELEASE_NAME}-core" -n "${NAMESPACE}" -o yaml | sed -n '/^status:/,$p' || true
  echo ""

  echo -e "${YELLOW}Envoy Gateway proxy service:${NC}"
  ENVOY_SVC=$(kubectl get svc -n "${GATEWAY_NAMESPACE}" \
    --no-headers -o custom-columns="NAME:.metadata.name,IP:.status.loadBalancer.ingress[0].ip,HOST:.status.loadBalancer.ingress[0].hostname" \
    2>/dev/null | grep "^envoy-" | head -1 || true)
  echo "${ENVOY_SVC}"
  ENVOY_IP=$(echo "${ENVOY_SVC}" | awk '{print $2}')
  ENVOY_HOST=$(echo "${ENVOY_SVC}" | awk '{print $3}')
  GATEWAY_ADDR="${ENVOY_HOST}"
  [[ -z "${GATEWAY_ADDR}" || "${GATEWAY_ADDR}" == "<none>" ]] && GATEWAY_ADDR="${ENVOY_IP}"
  [[ -z "${GATEWAY_ADDR}" || "${GATEWAY_ADDR}" == "<none>" ]] && GATEWAY_ADDR="127.0.0.1"
  echo ""

  echo -e "${YELLOW}/etc/hosts entries:${NC}"
  echo -e "  Add the following to ${BLUE}/etc/hosts${NC}:"
  echo -e "  ${BLUE}${GATEWAY_ADDR}  ${HOSTNAME}${NC}"
  [[ "$WITH_GRAFANA" == "true" ]] && echo -e "  ${BLUE}${GATEWAY_ADDR}  ${GRAFANA_HOST}${NC}"
  [[ "$KAFKA_UI"     == "true" ]] && echo -e "  ${BLUE}${GATEWAY_ADDR}  ${KAFKA_UI_HOST}${NC}"
  if [[ "${GATEWAY_ADDR}" == "127.0.0.1" ]]; then
    echo ""
    echo -e "  ${YELLOW}Note:${NC} The Envoy Gateway service has no external IP yet (LoadBalancer pending)."
    echo -e "  If using Docker Desktop/minikube/kind you may need to run:"
    echo -e "    ${BLUE}kubectl port-forward -n ${GATEWAY_NAMESPACE} svc/\$(kubectl get svc -n ${GATEWAY_NAMESPACE} --no-headers | grep '^envoy-' | awk '{print \$1}' | head -1) 8080:80${NC}"
    echo -e "  Then access: ${BLUE}http://localhost:8080/opennms${NC} (Host header is handled by HTTPRoute)"
  fi
  echo ""
fi

echo -e "${YELLOW}Access OpenNMS:${NC}"
if [[ -n "$GATEWAY_NAME" ]]; then
  echo -e "  ${YELLOW}Via Gateway:${NC}  ${BLUE}http://${HOSTNAME}/opennms${NC}"
  echo ""
fi
echo -e "  ${YELLOW}Via Port-forward:${NC}"
echo -e "  ${BLUE}kubectl port-forward -n ${NAMESPACE} svc/${RELEASE_NAME}-core 8980:8980${NC}"
echo -e "  Then open: ${BLUE}http://localhost:8980/opennms${NC}"
if [[ -n "$ADMIN_PASSWORD" ]]; then
  echo -e "  Default credentials: ${BLUE}admin/${ADMIN_PASSWORD}${NC}"
else
  echo -e "  Default credentials: ${BLUE}admin/<auto-generated — check secret ${RELEASE_NAME}-core-admin-secret>${NC}"
fi
echo ""

if [[ "$WITH_GRAFANA" == "true" ]]; then
  echo -e "${YELLOW}Access Grafana:${NC}"
  if [[ -n "$GATEWAY_NAME" ]]; then
    echo -e "  ${YELLOW}Via Gateway:${NC}  ${BLUE}http://${GRAFANA_HOST}${NC}"
    echo ""
  fi
  echo -e "  ${YELLOW}Via Port-forward:${NC}"
  echo -e "  ${BLUE}kubectl port-forward -n ${NAMESPACE} svc/${RELEASE_NAME}-grafana 3000:3000${NC}"
  echo -e "  Then open: ${BLUE}http://localhost:3000${NC}"
  echo -e "  Default credentials: ${BLUE}admin/${GRAFANA_PASSWORD}${NC}"
  echo ""
fi

if [[ "$KAFKA_UI" == "true" ]]; then
  echo -e "${YELLOW}Access Kafka UI:${NC}"
  if [[ -n "$GATEWAY_NAME" ]]; then
    echo -e "  ${YELLOW}Via Gateway:${NC}  ${BLUE}http://${KAFKA_UI_HOST}${NC}"
    echo ""
  fi
  echo -e "  ${YELLOW}Via Port-forward:${NC}"
  echo -e "  ${BLUE}kubectl port-forward -n ${NAMESPACE} svc/${RELEASE_NAME}-kafka-ui 8080:8080${NC}"
  echo -e "  Then open: ${BLUE}http://localhost:8080${NC}"
  echo ""
fi

echo -e "${YELLOW}View Logs:${NC}"
echo -e "  ${BLUE}kubectl logs -n ${NAMESPACE} -l app.kubernetes.io/name=core -f${NC}"
echo ""

echo -e "${YELLOW}Delete Deployment:${NC}"
UNINSTALL_RELEASES="${RELEASE_NAME}-core"
[[ "$WITH_GRAFANA" == "true" ]] && UNINSTALL_RELEASES="${UNINSTALL_RELEASES} ${RELEASE_NAME}-grafana"
[[ "$KAFKA_UI"     == "true" ]] && UNINSTALL_RELEASES="${UNINSTALL_RELEASES} ${RELEASE_NAME}-kafka-ui"
[[ "$WITH_KAFKA"   == "true" ]] && UNINSTALL_RELEASES="${UNINSTALL_RELEASES} ${RELEASE_NAME}-kafka"
UNINSTALL_RELEASES="${UNINSTALL_RELEASES} ${RELEASE_NAME}-postgresql"
echo -e "  ${BLUE}helm uninstall ${UNINSTALL_RELEASES} -n ${NAMESPACE}${NC}"
echo -e "  ${BLUE}kubectl delete namespace ${NAMESPACE}${NC}"
echo ""
