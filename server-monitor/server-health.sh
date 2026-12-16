#!/usr/bin/env bash

# ==========================================
# Production Server Health Monitor
# Purpose: Monitor CPU, RAM and disk usage
# ==========================================

set -Eeuo pipefail

# Monitoring thresholds
CPU_WARN=1.0
CPU_CRITICAL=1.5