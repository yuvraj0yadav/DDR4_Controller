#!/bin/bash
set -u

RTL=(
    rtl/ddr4_pkg.sv
    rtl/v04/ddr4_global_timing_manager.sv
    tb/v04/ddr4_gtm_parameter_probe_tb.sv
)

OUT_DIR="reports/v04_parameter_validation"
mkdir -p "$OUT_DIR"

LOG="$OUT_DIR/ddr4_gtm_negative_parameter_tests.log"
TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

TOTAL=0
PASSED=0
FAILED=0

exec > >(tee "$LOG") 2>&1

echo "===== DDR4 GTM NEGATIVE PARAMETER REGRESSION ====="
date
echo

run_test() {
    name="$1"
    parameter="$2"
    value="$3"
    expected="$4"

    TOTAL=$((TOTAL + 1))
    echo "===== $name ====="

    if ! iverilog -g2012 -s ddr4_gtm_parameter_probe_tb \
        "-Pddr4_gtm_parameter_probe_tb.${parameter}=${value}" \
        -o "$TMP_DIR/test.out" "${RTL[@]}" \
        > "$TMP_DIR/compile.log" 2>&1; then
        echo "FAIL: Compilation failed"
        cat "$TMP_DIR/compile.log"
        FAILED=$((FAILED + 1))
        echo
        return
    fi

    vvp "$TMP_DIR/test.out" > "$TMP_DIR/sim.log" 2>&1
    status=$?

    if [ "$status" -ne 0 ] &&
       grep -Fq "$expected" "$TMP_DIR/sim.log"; then
        echo "PASS: Invalid parameter correctly rejected"
        grep -F "$expected" "$TMP_DIR/sim.log"
        PASSED=$((PASSED + 1))
    else
        echo "FAIL: Expected rejection was not observed"
        echo "Simulation exit status: $status"
        cat "$TMP_DIR/sim.log"
        FAILED=$((FAILED + 1))
    fi
    echo
}

run_test bad_timer_width TIMER_WIDTH 1 \
    "TIMER_WIDTH must be between 2 and 30"

run_test bad_bank_count BANK_COUNT 17 \
    "BANK_COUNT must be between 1 and 16"

run_test bad_group_count_zero BANK_GROUP_COUNT 0 \
    "BANK_GROUP_COUNT must be positive"

run_test bad_group_count_large BANK_GROUP_COUNT 17 \
    "BANK_GROUP_COUNT cannot exceed BANK_COUNT"

run_test bad_group_divisibility BANK_COUNT 15 \
    "BANK_COUNT must be divisible by BANK_GROUP_COUNT"

run_test bad_bank_address_width BANK_ADDR_WIDTH 3 \
    "BANK_ADDR_WIDTH cannot represent all banks"

run_test bad_group_address_width BANK_GROUP_WIDTH 1 \
    "BANK_GROUP_WIDTH cannot represent all groups"

run_test bad_trc TRC_CYCLES 0 \
    "Timing values must be positive"

run_test bad_tfaw_range TFAW_CYCLES 65536 \
    "Timing parameter exceeds TIMER_WIDTH"

run_test bad_trtp TRTP_CYCLES 0 \
    "Timing values must be positive"

echo "===== FINAL SUMMARY ====="
echo "TOTAL:  $TOTAL"
echo "PASSED: $PASSED"
echo "FAILED: $FAILED"

if [ "$FAILED" -ne 0 ] || [ "$PASSED" -ne "$TOTAL" ]; then
    exit 1
fi

echo "RESULT: ALL NEGATIVE PARAMETER TESTS PASSED"
