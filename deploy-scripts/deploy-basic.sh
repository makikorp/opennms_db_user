#!/bin/bash
# Basic OpenNMS deployment (Core + PostgreSQL).
# Wrapper around deploy.sh — add --with-kafka, --with-grafana, --kafka-ui for more components.
exec "$(dirname "$0")/deploy.sh" "$@"
