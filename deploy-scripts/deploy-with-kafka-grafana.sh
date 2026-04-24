#!/bin/bash
# OpenNMS deployment with Kafka and Grafana (Core + PostgreSQL + Kafka + Grafana).
# Wrapper around deploy.sh — add --kafka-ui for Kafka UI.
exec "$(dirname "$0")/deploy.sh" --with-kafka --with-grafana "$@"
