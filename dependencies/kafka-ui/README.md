# Kafka UI Helm Chart

A Helm chart for deploying [Kafka UI](https://github.com/provectus/kafka-ui) - a web-based tool for managing Apache Kafka clusters.

## Features

- Web-based UI for Kafka cluster management
- Topic browsing and management
- Consumer group monitoring
- Broker health and metrics
- ACL management
- Multi-cluster support
- Optional authentication
- Optional Gateway API (HTTPRoute) configuration
- Configurable resource limits

## Prerequisites

- Kubernetes 1.16+
- Helm 3.0+
- Existing Kafka cluster accessible from the Kubernetes cluster

## Installation

### Basic Installation

```bash
helm install kafka-ui . \
  --namespace opennms \
  --set kafka.bootstrapServers="kafka:9092"
```

### With Gateway API

```bash
helm install kafka-ui . \
  --namespace opennms \
  --set kafka.bootstrapServers="kafka:9092" \
  --set gateway.enabled=true \
  --set gateway.name="my-gateway" \
  --set gateway.hosts[0]="kafka-ui.example.com"
```

### With SASL Authentication

```bash
helm install kafka-ui . \
  --namespace opennms \
  --set kafka.bootstrapServers="kafka:9092" \
  --set kafka.sasl.enabled=true \
  --set kafka.sasl.mechanism="PLAIN" \
  --set kafka.sasl.username="your-username" \
  --set kafka.sasl.password="your-password"
```

### With UI Authentication

```bash
helm install kafka-ui . \
  --namespace opennms \
  --set kafka.bootstrapServers="kafka:9092" \
  --set ui.auth.enabled=true \
  --set ui.auth.username="admin" \
  --set ui.auth.password="secure-password"
```

## Configuration

See `values.yaml` for all available configuration options.

### Common Configuration Options

| Parameter | Description | Default |
|-----------|-------------|---------|
| `replicaCount` | Number of replicas | `1` |
| `image.repository` | Docker image repository | `provectuslabs/kafka-ui` |
| `image.tag` | Docker image tag | `v0.7.2` |
| `kafka.clusterName` | Kafka cluster display name | `opennms-kafka` |
| `kafka.bootstrapServers` | Kafka bootstrap servers | `kafka:9092` |
| `kafka.securityProtocol` | Security protocol | `PLAINTEXT` |
| `service.type` | Service type | `ClusterIP` |
| `service.port` | Service port | `8080` |
| `gateway.enabled` | Enable Gateway API HTTPRoute | `false` |
| `gateway.name` | Gateway resource name (required when enabled) | `""` |
| `resources.limits.cpu` | CPU limit | `500m` |
| `resources.limits.memory` | Memory limit | `512Mi` |

## Usage

### Accessing Kafka UI

#### Via Port-Forward

```bash
kubectl port-forward -n opennms svc/kafka-ui 8080:8080
# Then visit: http://localhost:8080
```

#### Via Gateway API

```bash
# With gateway.enabled=true, access at your configured hostname
curl http://kafka-ui.example.com
```

### View Logs

```bash
kubectl logs -n opennms -l app.kubernetes.io/name=kafka-ui -f
```

### Verify Kafka Connection

```bash
kubectl run -it --rm --restart=Never --image=busybox -- \
  nc -zv kafka.opennms.svc.cluster.local 9092
```

## Upgrading

```bash
helm upgrade kafka-ui . \
  --namespace opennms \
  --values values.yaml
```

## Uninstalling

```bash
helm uninstall kafka-ui -n opennms
```

## Support

For issues or questions:
1. Check the logs: `kubectl logs -n opennms -l app.kubernetes.io/name=kafka-ui`
2. Verify Kafka connectivity
3. Refer to [Kafka UI documentation](https://github.com/provectus/kafka-ui)
4. Check Kubernetes events: `kubectl describe pod -n opennms <pod-name>`

## License

This Helm chart is provided as part of the OpenNMS project.

For Kafka UI licensing, see: https://github.com/provectus/kafka-ui/blob/main/LICENSE
