#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BUILD_DIR="/tmp/ddr4_customer_eval"

mkdir -p "$BUILD_DIR"

cd "$ROOT"

RTL=(
    rtl/ddr4_pkg.sv
    rtl/ddr4_bank_state.sv
    rtl/ddr4_bank_scheduler_v04.sv
    rtl/ddr4_global_timing_manager.sv
    rtl/ddr4_refresh_manager.sv
    rtl/ddr4_init_sequencer.sv
    rtl/ddr4_multi_bank_controller_v04_refresh.sv
    rtl/ddr4_multi_bank_controller_v04_full.sv
    rtl/ddr4_phy_cmd_stage.sv
    rtl/ddr4_controller_phy_adapter.sv
    rtl/ddr4_v04_phy_subsystem.sv
)

echo "========================================"
echo "DDR4 V04 CUSTOMER EVALUATION"
echo "========================================"

echo
echo "TEST 1: PHY subsystem integration"

iverilog -g2012 -Wall \
    -s ddr4_v04_phy_subsystem_tb \
    -o "$BUILD_DIR/subsystem_test" \
    "${RTL[@]}" \
    tb/ddr4_v04_phy_subsystem_tb.sv

vvp "$BUILD_DIR/subsystem_test" \
    | tee "$BUILD_DIR/subsystem_test.log"

echo
echo "TEST 2: Initialization reset recovery"

iverilog -g2012 -Wall \
    -s ddr4_v04_phy_subsystem_recovery_tb \
    -o "$BUILD_DIR/recovery_test" \
    "${RTL[@]}" \
    tb/ddr4_v04_phy_subsystem_recovery_tb.sv

vvp "$BUILD_DIR/recovery_test" \
    | tee "$BUILD_DIR/recovery_test.log"

echo
echo "========================================"
echo "CUSTOMER EVALUATION TESTS PASSED"
echo "========================================"
