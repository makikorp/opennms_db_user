#!/bin/bash
# OpenNMS Deployment with Kafka and Grafana (Core + PostgreSQL + Kafka + Grafana + optional Kafka UI)
# Single-tenant deployment with Kafka message streaming and Grafana dashboards

set -e

# Color output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Temporary files
TEMP_VALUES_FILE=""

# Cleanup function
cleanup() {
  if [[ -n "$TEMP_VALUES_FILE" ]] && [[ -f "$TEMP_VALUES_FILE" ]]; then
    rm -f "$TEMP_VALUES_FILE"
  fi
}
trap cleanup EXIT

# Show usage
usage() {
  cat <<EOF
${GREEN}OpenNMS Deployment with Kafka and Grafana Script${NC}

${YELLOW}Usage:${NC}
  $0 [OPTIONS]

${YELLOW}Options:${NC}
  -n, --namespace NAMESPACE      Kubernetes namespace (default: opennms)
  -r, --release RELEASE_NAME     Helm release name (default: opennms)
  -p, --path CHARTS_PATH         Path to Helm charts (default: .)
  -h, --host HOSTNAME            Gateway hostname (default: opennms.example.com)
  -g, --gateway NAME             Gateway resource name to attach to (default: "")
  -t, --tag IMAGE_TAG            OpenNMS image tag (default: bleeding)
  --gateway-controller-namespace NAMESPACE
                                  Namespace for Envoy Gateway controller (default: envoy-gateway-system)
  --gateway-class NAME           GatewayClass name for auto-created Gateway (default: eg)
  --gateway-namespace NAMESPACE  Gateway namespace (default: same as --namespace)
  --gateway-listener NAME        Gateway listener/sectionName to target (optional)
  --auto-create-gateway          Create Gateway if missing
  -c, --cpu CPU                  CPU request/limit (default: 500m/2000m)
  -m, --memory MEMORY            Memory request/limit (default: 2Gi/8Gi)
  --kafka-ui                     Deploy Kafka UI web console
  --kafka-ui-host HOSTNAME       Gateway hostname for Kafka UI (default: kafka-ui.example.com)
  --grafana-host HOSTNAME        Gateway hostname for Grafana (default: grafana.example.com)
  --grafana-password PASSWORD    Grafana admin password (default: admin)
  --skip-confirm                 Skip confirmation prompt
  --dry-run                      Show what would be deployed without deploying
  --verbose                      Verbose output
  --help                         Show this help message
EOF
}

# Configuration (defaults)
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
KAFKA_UI=false
KAFKA_UI_HOST="kafka-ui.example.com"
GRAFANA_HOST="grafana.example.com"
GRAFANA_PASSWORD="admin"
SKIP_CONFIRM=false
DRY_RUN=false
VERBOSE=false

# Parse arguments
while [[ $# -gt 0 ]]; do
  case $1 in
    -n|--namespace) NAMESPACE="$2"; shift 2 ;;
    -r|--release) RELEASE_NAME="$2"; shift 2 ;;
    -p|--path) CHARTS_PATH="$2"; shift 2 ;;
    -h|--host) HOSTNAME="$2"; shift 2 ;;
    -g|--gateway) GATEWAY_NAME="$2"; shift 2 ;;
    -t|--tag) IMAGE_TAG="$2"; shift 2 ;;
    --gateway-controller-namespace) GATEWAY_CONTROLLER_NAMESPACE="$2"; shift 2 ;;
    --gateway-class) GATEWAY_CLASS_NAME="$2"; shift 2 ;;
    --gateway-namespace) GATEWAY_NAMESPACE="$2"; shift 2 ;;
    --gateway-listener) GATEWAY_LISTENER="$2"; shift 2 ;;
    --auto-create-gateway) AUTO_CREATE_GATEWAY=true; shift ;;
    -c|--cpu) CPU_REQUEST="${2%/*}"; CPU_LIMIT="${2#*/}"; shift 2 ;;
    -m|--memory) MEMORY_REQUEST="${2%/*}"; MEMORY_LIMIT="${2#*/}"; shift 2 ;;
    --kafka-ui) KAFKA_UI=true; shift ;;
    --kafka-ui-host) KAFKA_UI_HOST="$2"; shift 2 ;;
    --grafana-host) GRAFANA_HOST="$2"; shift 2 ;;
    --grafana-password) GRAFANA_PASSWORD="$2"; shift 2 ;;
    --skip-confirm) SKIP_CONFIRM=true; shift ;;
    --dry-run) DRY_RUN=true; shift ;;
    --verbose) VERBOSE=true; shift ;;
    --help) usage; exit 0 ;;
    *) echo "Unknown option: $1"; usage; exit 1 ;;
  esac
done

if [[ -n "$GATEWAY_NAME" ]] && [[ -z "$GATEWAY_NAMESPACE" ]]; then
  GATEWAY_NAMESPACE="$NAMESPACE"
fi

# Check prerequisites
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

echo -e "${GREEN}=====================================${NC}"
echo -e "${GREEN}OpenNMS Deployment with Kafka + Grafana${NC}"
COMPONENTS="Core + PostgreSQL + Kafka + Grafana"
[[ "$KAFKA_UI" == "true" ]] && COMPONENTS="${COMPONENTS} + Kafka UI"
[[ -n "$GATEWAY_NAME" ]] && COMPONENTS="${COMPONENTS} + Gateway"
echo -e "${GREEN}Components: ${COMPONENTS}${NC}"
echo -e "${GREEN}=====================================${NC}"
echo -e "Namespace:          ${YELLOW}${NAMESPACE}${NC}"
echo -e "Release Name:       ${YELLOW}${RELEASE_NAME}${NC}"
echo -e "Charts Path:        ${YELLOW}${CHARTS_PATH}${NC}"
echo -e "OpenNMS Tag:            ${YELLOW}${IMAGE_TAG}${NC}"
if [[ -n "$GATEWAY_NAME" ]]; then
  echo -e "Gateway Name:       ${YELLOW}${GATEWAY_NAME}${NC}"
  echo -e "Gateway Controller Namespace: ${YELLOW}${GATEWAY_CONTROLLER_NAMESPACE}${NC}"
  echo -e "Gateway Class:      ${YELLOW}${GATEWAY_CLASS_NAME}${NC}"
  echo -e "Gateway Namespace:  ${YELLOW}${GATEWAY_NAMESPACE}${NC}"
  if [[ -n "$GATEWAY_LISTENER" ]]; then
    echo -e "Gateway Listener:   ${YELLOW}${GATEWAY_LISTENER}${NC}"
  fi
  echo -e "Auto-create Gateway:${YELLOW}${AUTO_CREATE_GATEWAY}${NC}"
  echo -e "Gateway Hostname:   ${YELLOW}${HOSTNAME}${NC}"
  echo -e "Grafana Host:       ${YELLOW}${GRAFANA_HOST}${NC}"
fi
echo -e "Kafka UI:           ${YELLOW}${KAFKA_UI}${NC}"
[[ "$KAFKA_UI" == "true" ]] && [[ -n "$GATEWAY_NAME" ]] && echo -e "Kafka UI Host:      ${YELLOW}${KAFKA_UI_HOST}${NC}"
echo -e "CPU (request/limit): ${YELLOW}${CPU_REQUEST}/${CPU_LIMIT}${NC}"
echo -e "Memory (req/limit):  ${YELLOW}${MEMORY_REQUEST}/${MEMORY_LIMIT}${NC}"
echo -e "Dry Run:            ${YELLOW}${DRY_RUN}${NC}"
echo ""

# Check prerequisites
check_prerequisites

# Show confirmation prompt
if [[ "$SKIP_CONFIRM" != "true" ]]; then
  read -p "$(echo -e ${YELLOW}Continue with deployment?${NC} [y/N]: )" -n 1 -r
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


# Step 1: Create namespace
echo -e "${BLUE}Step 1: Creating namespace...${NC}"
if [[ "$DRY_RUN" != "true" ]]; then
  kubectl create namespace ${NAMESPACE} --dry-run=client -o yaml | kubectl apply -f -
else
  echo "[DRY-RUN] kubectl create namespace ${NAMESPACE}"
fi

# Step 2: Deploy PostgreSQL
echo -e "${BLUE}Step 2: Deploying PostgreSQL...${NC}"
LOCAL_HELM_OPTS="--namespace ${NAMESPACE} --set database.name=opennms --set database.username=opennms --set database.password=opennms --set persistence.size=10Gi"
if [[ "$DRY_RUN" == "true" ]]; then
  echo "[DRY-RUN] helm upgrade --install ${RELEASE_NAME}-postgresql ${CHARTS_PATH}/dependencies/postgres ${LOCAL_HELM_OPTS} --wait --timeout 5m"
else
  helm upgrade --install ${RELEASE_NAME}-postgresql ${CHARTS_PATH}/dependencies/postgres \
    ${LOCAL_HELM_OPTS} \
    --wait \
    --timeout 5m
fi

echo -e "${GREEN}✓ PostgreSQL deployed successfully${NC}"

# Step 3: Deploy Kafka
echo -e "${BLUE}Step 3: Deploying Kafka...${NC}"
if [[ "$DRY_RUN" == "true" ]]; then
  echo "[DRY-RUN] helm upgrade --install ${RELEASE_NAME}-kafka ${CHARTS_PATH}/dependencies/kafka --namespace ${NAMESPACE} --wait --timeout 5m"
else
  helm upgrade --install ${RELEASE_NAME}-kafka ${CHARTS_PATH}/dependencies/kafka \
    --namespace ${NAMESPACE} \
    --wait \
    --timeout 5m
fi

echo -e "${GREEN}✓ Kafka deployed successfully${NC}"

# Step 4: Deploy Kafka UI (optional)
if [[ "$KAFKA_UI" == "true" ]]; then
  echo -e "${BLUE}Step 4: Deploying Kafka UI...${NC}"
  KAFKA_UI_HELM_OPTS="--namespace ${NAMESPACE} --set kafka.bootstrapServers=${RELEASE_NAME}-kafka:9092"
  if [[ -n "$GATEWAY_NAME" ]]; then
    KAFKA_UI_HELM_OPTS="${KAFKA_UI_HELM_OPTS} --set gateway.enabled=true"
    KAFKA_UI_HELM_OPTS="${KAFKA_UI_HELM_OPTS} --set gateway.name=${GATEWAY_NAME}"
    KAFKA_UI_HELM_OPTS="${KAFKA_UI_HELM_OPTS} --set gateway.namespace=${GATEWAY_NAMESPACE}"
    KAFKA_UI_HELM_OPTS="${KAFKA_UI_HELM_OPTS} --set gateway.hosts[0]=${KAFKA_UI_HOST}"
    if [[ -n "$GATEWAY_LISTENER" ]]; then
      KAFKA_UI_HELM_OPTS="${KAFKA_UI_HELM_OPTS} --set gateway.sectionName=${GATEWAY_LISTENER}"
    fi
  fi
  if [[ "$DRY_RUN" == "true" ]]; then
    echo "[DRY-RUN] helm upgrade --install ${RELEASE_NAME}-kafka-ui ${CHARTS_PATH}/dependencies/kafka-ui ${KAFKA_UI_HELM_OPTS} --wait --timeout 3m"
  else
    helm upgrade --install ${RELEASE_NAME}-kafka-ui ${CHARTS_PATH}/dependencies/kafka-ui \
      ${KAFKA_UI_HELM_OPTS} \
      --wait \
      --timeout 3m
  fi
  echo -e "${GREEN}✓ Kafka UI deployed successfully${NC}"
fi

# Step 5: Deploy Grafana
echo -e "${BLUE}Step 5: Deploying Grafana...${NC}"
GRAFANA_HELM_OPTS="--namespace ${NAMESPACE} --set admin.password=${GRAFANA_PASSWORD}"
if [[ -n "$GATEWAY_NAME" ]]; then
  GRAFANA_HELM_OPTS="${GRAFANA_HELM_OPTS} --set gateway.enabled=true"
  GRAFANA_HELM_OPTS="${GRAFANA_HELM_OPTS} --set gateway.name=${GATEWAY_NAME}"
  GRAFANA_HELM_OPTS="${GRAFANA_HELM_OPTS} --set gateway.namespace=${GATEWAY_NAMESPACE}"
  GRAFANA_HELM_OPTS="${GRAFANA_HELM_OPTS} --set gateway.hosts[0]=${GRAFANA_HOST}"
  if [[ -n "$GATEWAY_LISTENER" ]]; then
    GRAFANA_HELM_OPTS="${GRAFANA_HELM_OPTS} --set gateway.sectionName=${GATEWAY_LISTENER}"
  fi
fi
if [[ "$DRY_RUN" == "true" ]]; then
  echo "[DRY-RUN] helm upgrade --install ${RELEASE_NAME}-grafana ${CHARTS_PATH}/dependencies/grafana ${GRAFANA_HELM_OPTS} --wait --timeout 5m"
else
  helm upgrade --install ${RELEASE_NAME}-grafana ${CHARTS_PATH}/dependencies/grafana \
    ${GRAFANA_HELM_OPTS} \
    --wait \
    --timeout 5m
fi

echo -e "${GREEN}✓ Grafana deployed successfully${NC}"

# Step 6: Ensure Gateway controller and target Gateway are present (if gateway is enabled)
STEP_NUM=6
if [[ -n "$GATEWAY_NAME" ]]; then
  echo -e "${BLUE}Step ${STEP_NUM}: Installing/Updating Gateway controller...${NC}"
  GATEWAY_LISTENER_NAME="${GATEWAY_LISTENER:-http}"
  if [[ "$DRY_RUN" == "true" ]]; then
    echo "[DRY-RUN] helm upgrade --install eg oci://docker.io/envoyproxy/gateway-helm -n ${GATEWAY_CONTROLLER_NAMESPACE} --create-namespace"
    if [[ "$AUTO_CREATE_GATEWAY" == "true" ]]; then
      echo "[DRY-RUN] kubectl create namespace ${GATEWAY_NAMESPACE} --dry-run=client -o yaml | kubectl apply -f -"
      echo "[DRY-RUN] kubectl apply -f <generated Gateway ${GATEWAY_NAME} in ${GATEWAY_NAMESPACE}>"
    fi
  else
    helm upgrade --install eg oci://docker.io/envoyproxy/gateway-helm \
      -n ${GATEWAY_CONTROLLER_NAMESPACE} \
      --create-namespace \
      --skip-crds \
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
    until kubectl get gatewayclass "${GATEWAY_CLASS_NAME}" -o jsonpath='{.status.conditions[?(@.type=="Accepted")].status}' 2>/dev/null | grep -q "True"; do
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
        echo -e "${YELLOW}Gateway '${GATEWAY_NAME}' not found in namespace '${GATEWAY_NAMESPACE}'. Creating it...${NC}"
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
      hostname: "${HOSTNAME}"
      port: 80
      protocol: HTTP
EOF
      else
        echo -e "${RED}✗ Gateway '${GATEWAY_NAME}' not found in namespace '${GATEWAY_NAMESPACE}'.${NC}"
        echo -e "${YELLOW}Create it first, or re-run with --auto-create-gateway.${NC}"
        echo -e "${YELLOW}Example:${NC} kubectl apply -f gateway.yml"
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

# Deploy OpenNMS Core
echo -e "${BLUE}Step ${STEP_NUM}: Deploying OpenNMS Core...${NC}"

cat > /tmp/${RELEASE_NAME}-core-values.yaml <<EOF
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

kafka:
  enabled: true
  bootstrapServers: "${RELEASE_NAME}-kafka:9092"

grafana:
  enabled: true
  url: "http://${RELEASE_NAME}-grafana:3000"
  auth:
    username: admin
    password: "${GRAFANA_PASSWORD}"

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
  cat >> /tmp/${RELEASE_NAME}-core-values.yaml <<EOF
gateway:
  enabled: true
  name: "${GATEWAY_NAME}"
  namespace: "${GATEWAY_NAMESPACE}"
  hosts:
    - "${HOSTNAME}"
  paths:
    - path: /
      pathType: PathPrefix
EOF
  if [[ -n "$GATEWAY_LISTENER" ]]; then
    cat >> /tmp/${RELEASE_NAME}-core-values.yaml <<EOF
  sectionName: "${GATEWAY_LISTENER}"
EOF
  fi
else
  cat >> /tmp/${RELEASE_NAME}-core-values.yaml <<EOF
gateway:
  enabled: false
EOF
fi

TEMP_VALUES_FILE="/tmp/${RELEASE_NAME}-core-values.yaml"

if [[ "$VERBOSE" == "true" ]]; then
  echo -e "${BLUE}Generated values.yaml:${NC}"
  cat ${TEMP_VALUES_FILE}
  echo ""
fi

if [[ "$DRY_RUN" == "true" ]]; then
  HELM_WAIT_FLAG="--dry-run"
else
  HELM_WAIT_FLAG="--wait"
fi

helm upgrade --install ${RELEASE_NAME}-core ${CHARTS_PATH}/core \
  --namespace ${NAMESPACE} \
  --values /tmp/${RELEASE_NAME}-core-values.yaml \
  "${HELM_WAIT_FLAG}" \
  --timeout 10m

echo -e "${GREEN}✓ OpenNMS Core deployed successfully${NC}"

# Display deployment info
echo ""
echo -e "${GREEN}=====================================${NC}"
echo -e "${GREEN}Deployment Complete!${NC}"
echo -e "${GREEN}=====================================${NC}"
echo ""
echo -e "${YELLOW}Deployed Components:${NC}"
echo -e "  ✓ PostgreSQL Database"
echo -e "  ✓ Kafka"
[[ "$KAFKA_UI" == "true" ]] && echo -e "  ✓ Kafka UI"
echo -e "  ✓ Grafana"
echo -e "  ✓ OpenNMS Core"
[[ -n "$GATEWAY_NAME" ]] && echo -e "  ✓ Gateway Controller + HTTPRoute"
echo ""

if [[ "$DRY_RUN" != "true" ]]; then
  echo -e "${YELLOW}Resources:${NC}"
  kubectl get pods,svc -n ${NAMESPACE}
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

  echo -e "${YELLOW}/etc/hosts entry:${NC}"
  echo -e "  Add the following lines to ${BLUE}/etc/hosts${NC}:"
  echo -e "  ${BLUE}${GATEWAY_ADDR}  ${HOSTNAME}${NC}"
  echo -e "  ${BLUE}${GATEWAY_ADDR}  ${GRAFANA_HOST}${NC}"
  [[ "$KAFKA_UI" == "true" ]] && echo -e "  ${BLUE}${GATEWAY_ADDR}  ${KAFKA_UI_HOST}${NC}"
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
  echo -e "  ${YELLOW}Via Gateway:${NC}"
  echo -e "  Access at: ${BLUE}http://${HOSTNAME}/opennms${NC}"
  echo ""
fi
echo -e "  ${YELLOW}Via Port-forward:${NC}"
echo -e "  ${BLUE}kubectl port-forward -n ${NAMESPACE} svc/${RELEASE_NAME}-core 8980:8980${NC}"
echo -e "  Then open: ${BLUE}http://localhost:8980/opennms${NC}"
echo -e "  Default credentials: ${BLUE}admin/admin${NC}"
echo ""

echo -e "${YELLOW}Access Grafana:${NC}"
if [[ -n "$GATEWAY_NAME" ]]; then
  echo -e "  ${YELLOW}Via Gateway:${NC}"
  echo -e "  Access at: ${BLUE}http://${GRAFANA_HOST}${NC}"
  echo ""
fi
echo -e "  ${YELLOW}Via Port-forward:${NC}"
echo -e "  ${BLUE}kubectl port-forward -n ${NAMESPACE} svc/${RELEASE_NAME}-grafana 3000:3000${NC}"
echo -e "  Then open: ${BLUE}http://localhost:3000${NC}"
echo -e "  Default credentials: ${BLUE}admin/${GRAFANA_PASSWORD}${NC}"
echo ""

if [[ "$KAFKA_UI" == "true" ]]; then
  echo -e "${YELLOW}Access Kafka UI:${NC}"
  if [[ -n "$GATEWAY_NAME" ]]; then
    echo -e "  ${YELLOW}Via Gateway:${NC}"
    echo -e "  Access at: ${BLUE}http://${KAFKA_UI_HOST}${NC}"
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
UNINSTALL_RELEASES="${RELEASE_NAME}-core ${RELEASE_NAME}-kafka"
[[ "$KAFKA_UI" == "true" ]] && UNINSTALL_RELEASES="${UNINSTALL_RELEASES} ${RELEASE_NAME}-kafka-ui"
UNINSTALL_RELEASES="${UNINSTALL_RELEASES} ${RELEASE_NAME}-grafana ${RELEASE_NAME}-postgresql"
echo -e "  ${BLUE}helm uninstall ${UNINSTALL_RELEASES} -n ${NAMESPACE}${NC}"
echo -e "  ${BLUE}kubectl delete namespace ${NAMESPACE}${NC}"
echo ""
