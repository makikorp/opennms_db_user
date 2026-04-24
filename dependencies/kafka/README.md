# Kafka Helm Chart

A simple, single-node Apache Kafka deployment using KRaft mode (no Zookeeper required).

## Overview

This chart deploys a single-node Kafka broker suitable for development, testing, and small-scale production workloads. It uses Kafka's KRaft mode (Kafka Raft metadata mode), which eliminates the dependency on Zookeeper.

## Prerequisites

- Kubernetes 1.19+
- Helm 3.2.0+
- PV provisioner support in the underlying infrastructure (for persistent storage)

## Installation

### Basic Installation

```bash
helm install my-kafka ./kafka --namespace kafka --create-namespace
```

### With Custom Values

```bash
helm install my-kafka ./kafka \
  --namespace kafka \
  --create-namespace \
  --set persistence.size=50Gi \
  --set resources.requests.memory=4Gi \
  --set resources.limits.memory=8Gi
```

### Using a Values File

Create a `custom-values.yaml`:

```yaml
persistence:
  enabled: true
  size: 50Gi
  storageClass: "fast-ssd"

resources:
  requests:
    cpu: 1000m
    memory: 4Gi
  limits:
    cpu: 4000m
    memory: 8Gi

broker:
  numPartitions: 6
  logRetentionHours: 336  # 14 days
```

Then install:

```bash
helm install my-kafka ./kafka -f custom-values.yaml
```

## Configuration

### Key Parameters

| Parameter | Description | Default |
|-----------|-------------|---------|
| `image.repository` | Kafka image repository | `apache/kafka` |
| `image.tag` | Kafka image tag | `3.8.1` |
| `service.type` | Kubernetes service type | `ClusterIP` |
| `service.port` | Kafka service port | `9092` |
| `persistence.enabled` | Enable persistent storage | `true` |
| `persistence.size` | Size of persistent volume | `20Gi` |
| `broker.numPartitions` | Default partitions for auto-created topics | `3` |
| `broker.logRetentionHours` | Log retention period | `168` (7 days) |
| `resources.requests.memory` | Memory request | `2Gi` |
| `resources.limits.memory` | Memory limit | `4Gi` |

### Broker Configuration

```yaml
broker:
  defaultReplicationFactor: 1
  minInsyncReplicas: 1
  numPartitions: 3
  logRetentionHours: 168  # 7 days
  autoCreateTopics: true
  deleteTopicEnable: true
```

## Usage

### Connecting from OpenNMS

When deploying with OpenNMS, configure the bootstrap servers:

```yaml
kafka:
  enabled: true
  bootstrapServers: "my-kafka:9092"
```

### Creating Topics

```bash
kubectl run kafka-topics -it --rm --restart=Never --image=apache/kafka:3.8.1 -- \
  /opt/kafka/bin/kafka-topics.sh \
  --bootstrap-server my-kafka:9092 \
  --create \
  --topic opennms-events \
  --partitions 3 \
  --replication-factor 1
```

### Testing Kafka

Producer:
```bash
kubectl run kafka-producer -it --rm --restart=Never --image=apache/kafka:3.8.1 -- \
  /opt/kafka/bin/kafka-console-producer.sh \
  --bootstrap-server my-kafka:9092 \
  --topic test-topic
```

Consumer:
```bash
kubectl run kafka-consumer -it --rm --restart=Never --image=apache/kafka:3.8.1 -- \
  /opt/kafka/bin/kafka-console-consumer.sh \
  --bootstrap-server my-kafka:9092 \
  --topic test-topic \
  --from-beginning
```

## Upgrading

```bash
helm upgrade my-kafka ./kafka --namespace kafka
```

## Uninstalling

```bash
helm uninstall my-kafka --namespace kafka
```

Note: This will not delete the PVC by default. To delete it:

```bash
kubectl delete pvc data-my-kafka-0 --namespace kafka
```

## Limitations

- **Single-node deployment**: This chart is designed for a single Kafka broker. For high availability, consider using a multi-broker setup.
- **No authentication**: By default, Kafka runs without authentication. For production use, enable SASL/SSL.
- **Development/Testing focus**: While suitable for small production workloads, larger deployments should use dedicated Kafka operators or Bitnami charts.

## Production Considerations

For production use, consider:

1. **Multiple brokers** for high availability
2. **Authentication** (SASL/SCRAM or mTLS)
3. **Encryption** (SSL/TLS)
4. **Monitoring** (JMX exporters, Prometheus integration)
5. **Resource limits** based on workload
6. **Backup strategy** for critical topics

## Troubleshooting

### Check Pod Status
```bash
kubectl get pods -n kafka
kubectl logs -f my-kafka-0 -n kafka
```

### Check Broker Status
```bash
kubectl run kafka-broker-check -it --rm --restart=Never --image=apache/kafka:3.8.1 -- \
  /opt/kafka/bin/kafka-broker-api-versions.sh \
  --bootstrap-server my-kafka:9092
```

### List Topics
```bash
kubectl run kafka-topics -it --rm --restart=Never --image=apache/kafka:3.8.1 -- \
  /opt/kafka/bin/kafka-topics.sh \
  --bootstrap-server my-kafka:9092 \
  --list
```

## License

Apache 2.0
