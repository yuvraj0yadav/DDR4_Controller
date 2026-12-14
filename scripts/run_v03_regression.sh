#!/bin/bash

set -u

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT" || exit 1

OUT="reports/v03_regression"
mkdir -p "$OUT"

RTL=(
    rtl/ddr4_pkg.sv
    rtl/ddr4_bank_state.sv
    rtl/ddr4_bank_scheduler.sv
    rtl/ddr4_multi_bank_controller_v03.sv
)

TESTS=(
    ddr4_multi_bank_v03_tb
    ddr4_concurrent_bank_tb
    ddr4_round_robin_8bank_tb
    ddr4_continuous_contention_tb
    ddr4_bank_conflict_tb
)

SOURCES=(
    tb/ddr4_multi_bank_v03_tb.sv
    tb/ddr4_concurrent_bank_tb.sv
    tb/ddr4_round_robin_8bank_tb.sv
    tb/ddr4_continuous_contention_tb.sv
    tb/ddr4_bank_conflict_tb.sv
)

PASS=0
FAIL=0

echo "=========================================="
echo "DDR4 V03 REGRESSION"
echo "=========================================="

for index in "${!TESTS[@]}"; do
    TEST="${TESTS[$index]}"
    SOURCE="${SOURCES[$index]}"

    echo
    echo "Running: $TEST"

    if ! iverilog -g2012 -Wall \
        -s "$TEST" \
        -o "$OUT/$TEST.out" \
        "${RTL[@]}" \
        "$SOURCE" \
        > "$OUT/${TEST}_compile.log" 2>&1; then

        echo "COMPILE FAIL: $TEST"
        cat "$OUT/${TEST}_compile.log"
        FAIL=$((FAIL + 1))
        continue
    fi

    if vvp "$OUT/$TEST.out" > "$OUT/$TEST.log" 2>&1; then
        if grep -q "PASS:" "$OUT/$TEST.log"; then
            echo "PASS: $TEST"
            PASS=$((PASS + 1))
        else
            echo "FAIL: $TEST (no PASS marker)"
            cat "$OUT/$TEST.log"
            FAIL=$((FAIL + 1))
        fi
    else
        echo "SIMULATION FAIL: $TEST"
        cat "$OUT/$TEST.log"
        FAIL=$((FAIL + 1))
    fi
done

echo
echo "=========================================="
echo "REGRESSION SUMMARY"
echo "Passed: $PASS"
echo "Failed: $FAIL"
echo "=========================================="

if [ "$FAIL" -ne 0 ]; then
    exit 1
fi

exit 0
