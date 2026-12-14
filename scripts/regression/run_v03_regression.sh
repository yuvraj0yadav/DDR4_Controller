#!/bin/bash

set -u

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$ROOT" || exit 1

RTL=(
    rtl/ddr4_pkg.sv
    rtl/ddr4_bank_state.sv
    rtl/ddr4_bank_scheduler.sv
    rtl/ddr4_multi_bank_controller_v03.sv
)

LOG_DIR="reports/regression"
BUILD_DIR="/tmp/ddr4_v03_regression"

mkdir -p "$LOG_DIR" "$BUILD_DIR"

SUMMARY="$LOG_DIR/v03_regression_summary.txt"

TESTS=(
    ddr4_bank_scheduler_timing_tb
    ddr4_round_robin_8bank_tb
    ddr4_multi_bank_v03_tb
    ddr4_sustained_multi_bank_stress_tb
    ddr4_continuous_contention_tb
)

FILES=(
    tb/ddr4_bank_scheduler_timing_tb.sv
    tb/ddr4_round_robin_8bank_tb.sv
    tb/ddr4_multi_bank_v03_tb.sv
    tb/ddr4_sustained_multi_bank_stress_tb.sv
    tb/ddr4_continuous_contention_tb.sv
)

PASS=0
FAIL=0

echo "DDR4 V03 REGRESSION" | tee "$SUMMARY"
echo "Date: $(date)" | tee -a "$SUMMARY"
echo "====================================" | tee -a "$SUMMARY"

for i in "${!TESTS[@]}"; do
    TEST="${TESTS[$i]}"
    TB="${FILES[$i]}"

    echo
    echo "===================================="
    echo "TEST: $TEST"
    echo "===================================="

    if ! iverilog -g2012 -Wall \
        -s "$TEST" \
        -o "$BUILD_DIR/$TEST" \
        "${RTL[@]}" "$TB" \
        > "$LOG_DIR/${TEST}_compile.log" 2>&1; then

        echo "FAIL: Compilation failed: $TEST"
        cat "$LOG_DIR/${TEST}_compile.log"
        echo "FAIL: $TEST (compile)" | tee -a "$SUMMARY"
        FAIL=$((FAIL + 1))
        break
    fi

    if ! vvp "$BUILD_DIR/$TEST" \
        > "$LOG_DIR/${TEST}_simulation.log" 2>&1; then

        echo "FAIL: Simulation failed: $TEST"
        cat "$LOG_DIR/${TEST}_simulation.log"
        echo "FAIL: $TEST (simulation)" | tee -a "$SUMMARY"
        FAIL=$((FAIL + 1))
        break
    fi

    if ! grep -q "PASS" "$LOG_DIR/${TEST}_simulation.log"; then
        echo "FAIL: PASS marker missing: $TEST"
        cat "$LOG_DIR/${TEST}_simulation.log"
        echo "FAIL: $TEST (missing PASS marker)" | tee -a "$SUMMARY"
        FAIL=$((FAIL + 1))
        break
    fi

    cat "$LOG_DIR/${TEST}_simulation.log"

    echo "PASS: $TEST" | tee -a "$SUMMARY"
    PASS=$((PASS + 1))
done

echo
echo "===================================="
echo "REGRESSION SUMMARY"
echo "===================================="
echo "Passed: $PASS"
echo "Failed: $FAIL"

{
    echo "------------------------------------"
    echo "Passed: $PASS"
    echo "Failed: $FAIL"
    echo "Finished: $(date)"
} | tee -a "$SUMMARY"

if [ "$FAIL" -ne 0 ]; then
    exit 1
fi

if [ "$PASS" -ne "${#TESTS[@]}" ]; then
    echo "ERROR: Not all tests were executed."
    exit 1
fi

echo "DDR4 V03 REGRESSION: PASS"
exit 0
