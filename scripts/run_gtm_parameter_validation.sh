#!/bin/bash

set -uo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

BUILD_DIR="/tmp/ddr4_gtm_parameter_validation"
mkdir -p "$BUILD_DIR"

TOP="ddr4_gtm_parameter_validation_tb"
TB="tb/v04/ddr4_gtm_parameter_validation_tb.sv"
RTL="rtl/v04/ddr4_global_timing_manager.sv"

PARAMS=(
    TRC_CYCLES
    TRTP_CYCLES
    TRRD_S_CYCLES
    TRRD_L_CYCLES
    TFAW_CYCLES
    TCCD_S_CYCLES
    TCCD_L_CYCLES
    TWTR_S_CYCLES
    TWTR_L_CYCLES
    TWR_CYCLES
)

TOTAL=0
FAILURES=0

run_case() {
    local PARAM="$1"
    local VALUE="$2"
    local EXPECT="$3"
    local MESSAGE="$4"

    TOTAL=$((TOTAL + 1))

    echo
    echo "===== $PARAM=$VALUE EXPECT=$EXPECT ====="

    local -a DEFPARAMS=(
        "-P${TOP}.TIMER_WIDTH=16"
    )

    if [[ "$PARAM" == "TIMER_WIDTH" ]]; then
        DEFPARAMS=("-P${TOP}.TIMER_WIDTH=$VALUE")
        for P in "${PARAMS[@]}"; do
            DEFPARAMS+=("-P${TOP}.${P}=1")
        done
    else
        DEFPARAMS+=("-P${TOP}.${PARAM}=$VALUE")
    fi

    if ! iverilog -g2012 -s "$TOP" \
        "${DEFPARAMS[@]}" \
        -o "$BUILD_DIR/test" \
        rtl/ddr4_pkg.sv \
        "$RTL" \
        "$TB"; then
        echo "FAIL: Compilation failed"
        FAILURES=$((FAILURES + 1))
        return
    fi

    local OUTPUT
    local STATUS

    if OUTPUT=$(vvp "$BUILD_DIR/test" 2>&1); then
        STATUS=0
    else
        STATUS=$?
    fi

    echo "$OUTPUT"

    if [[ "$EXPECT" == "ACCEPT" ]]; then
        if [[ "$STATUS" -eq 0 ]] &&
           grep -Fq "VALID CONFIGURATION ACCEPTED" <<< "$OUTPUT"; then
            echo "RESULT: PASS"
        else
            echo "RESULT: FAIL"
            FAILURES=$((FAILURES + 1))
        fi
    else
        if [[ "$STATUS" -ne 0 ]] &&
           grep -Fq "$MESSAGE" <<< "$OUTPUT"; then
            echo "RESULT: PASS — Correctly rejected"
        else
            echo "RESULT: FAIL — Expected rejection not detected"
            FAILURES=$((FAILURES + 1))
        fi
    fi
}

echo "========================================"
echo "DDR4 GLOBAL TIMING PARAMETER VALIDATION"
echo "========================================"

# TIMER_WIDTH boundaries
run_case TIMER_WIDTH 1 REJECT "TIMER_WIDTH must be between 2 and 30"
run_case TIMER_WIDTH 2 ACCEPT ""
run_case TIMER_WIDTH 30 ACCEPT ""
run_case TIMER_WIDTH 31 REJECT "TIMER_WIDTH must be between 2 and 30"

# All timing parameters: zero, negative, maximum and overflow
for PARAM in "${PARAMS[@]}"; do
    run_case "$PARAM" 0 REJECT "Timing values must be positive"
    run_case "$PARAM" -1 REJECT "Timing values must be positive"
    run_case "$PARAM" 65535 ACCEPT ""
    run_case "$PARAM" 65536 REJECT "Timing parameter exceeds TIMER_WIDTH"
done

echo
echo "========================================"
echo "PARAMETER VALIDATION SUMMARY"
echo "Total tests: $TOTAL"
echo "Failures: $FAILURES"
echo "========================================"

if [[ "$FAILURES" -eq 0 ]]; then
    echo "ALL PARAMETER VALIDATION TESTS PASSED"
    exit 0
else
    echo "PARAMETER VALIDATION FAILED"
    exit 1
fi
