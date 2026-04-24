#!/bin/bash
# OpenNMS deployment with Kafka (Core + PostgreSQL + Kafka).
# Wrapper around deploy.sh — add --kafka-ui, --with-grafana for more components.
exec "$(dirname "$0")/deploy.sh" --with-kafka "$@"
