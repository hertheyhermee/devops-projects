#!/usr/bin/env bash

# This script is documented as a production-style server health monitor.
# It inspects CPU, memory, and disk usage and reports a classified health status.

# Enable strict Bash behavior: exit on errors, unset variables, or failures in pipelines.
set -Eeuo pipefail

# CPU values are compared as load-average numbers, so the warning threshold is 1.0.
CPU_WARN=1.0
# CPU usage or load at 1.5 or above is classified as critical.
CPU_CRITICAL=1.5

# Memory usage at 80 percent or above should produce a warning.
MEMORY_WARN=80
# Memory usage at 90 percent or above should produce a critical result.
MEMORY_CRITICAL=90

# Disk usage at 80 percent or above should produce a warning.
DISK_WARN=80
# Disk usage at 90 percent or above should produce a critical result.
DISK_CRITICAL=90

# Start with status 0, meaning that no warning or critical resource issue has been found.
OVERALL_STATUS=0

# ------------------------------------------
# Function 1: Display monitoring information
# ------------------------------------------

log() {
    # Print a timestamp in brackets, followed by the supplied message.
    printf '[%s] %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$1"
}

# ------------------------------------------
# Function 2: Classify resource health
# ------------------------------------------

classify() {
    # Store the first argument as the measured resource value.
    local value="$1"
    # Store the second argument as the threshold that starts WARNING status.
    local warning="$2"
    # Store the third argument as the threshold that starts CRITICAL status.
    local critical="$3"

    # Use awk to test whether the value meets or exceeds the critical threshold.
    if awk -v v="$value" -v c="$critical" 'BEGIN { exit !(v >= c) }'; then
        # Return CRITICAL when the comparison in the if condition succeeds.
        echo "CRITICAL"

    # If it is not critical, use awk to test whether the value meets or exceeds the warning threshold.
    elif awk -v v="$value" -v w="$warning" 'BEGIN { exit !(v >= w) }'; then
        # Return WARNING when the warning comparison succeeds.
        echo "WARNING"

    # Use this branch when neither threshold has been reached.
    else
        # Return HEALTHY for values below both configured thresholds.
        echo "HEALTHY"
    fi
}

# Define check_resource, which logs a result and updates the overall script status.
check_resource() {
    # Store the resource label passed by the caller, such as CPU or Memory.
    local name="$1"
    # Store the measured numeric value for the resource.
    local value="$2"
    # Store the warning threshold for this resource.
    local warning="$3"
    # Store the critical threshold for this resource.
    local critical="$4"
    # Store the unit suffix, such as % or an empty load-average suffix.
    local unit="$5"

    # Reserve a function-local variable for the classification returned by classify.
    local result

    # Call classify with the value and thresholds, and capture its output.
    result=$(classify "$value" "$warning" "$critical")

    # Write a timestamped health record showing the name, value, unit, and classification.
    log "$name: $value$unit [$result]"

    # Apply status escalation rules based on the classification.
    case "$result" in
        # Warning is a status-severity value of 1.
        WARNING)
            # Promote only if the current status is lower than warning (0).
            if (( OVERALL_STATUS < 1 )); then
                # Set the overall status to warning.
                OVERALL_STATUS=1
            fi
            ;;
        # Critical is the highest status-severity value.
        CRITICAL)
            # Set the overall status to critical regardless of earlier warning or healthy results.
            OVERALL_STATUS=2
            ;;
    esac
}

# ------------------------------------------
# Main monitoring process
# ------------------------------------------

main() {
    log "Starting server health monitoring..."

    # CPU load per core is obtained from the first field of the uptime command output.
    read -r LOAD_1M _ < /proc/loadavg
    CPU_CORES=$(nproc)

    CPU_LOAD=$(awk \
        -v load="$LOAD_1M" \
        -v cores="$CPU_CORES" \
        'BEGIN { printf "%.2f", load / cores }
    ')

    check_resource \
    "CPU load per core" \
    "$CPU_LOAD" \
    "$CPU_WARN" \
    "$CPU_CRITICAL" \
    ""

    # Memory usage percentage
    MEMORY_USAGE=$(free -b | awk '
        /Mem:/ { 
            printf "%.0f", (($2 - $7) / $2) * 100 
        }
    ')

    check_resource \
        "Memory usage" \
        "$MEMORY_USAGE" \
        "$MEMORY_WARN" \
        "$MEMORY_CRITICAL" \
        "%"

    # Root filesystem usage
    DISK_USAGE=$(df -P / | awk '
        NR==2 { 
            gsub(/%/, "", $5); 
            print $5 
        }
    ')

    check_resource \
        "Disk usage" \
        "$DISK_USAGE" \
        "$DISK_WARN" \
        "$DISK_CRITICAL" \
        "%"

    # Final status report
    case "$OVERALL_STATUS" in
        0)
            log "SERVER STATUS: HEALTHY"
            ;;
        1)
            log "SERVER STATUS: WARNING - Investigation recommended"
            ;;
        2)
            log "SERVER STATUS: CRITICAL - Immediate investigation required"
            ;;
    esac

    log "Monitoring completed."

    return "$OVERALL_STATUS"
}

main