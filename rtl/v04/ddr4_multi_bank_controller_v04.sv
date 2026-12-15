// ============================================================
// DDR4 Controller IP
// File: ddr4_multi_bank_controller_v04.sv
// Version: 0.4
// Description: V03 multi-bank scheduler with a global timing gate.
//
// Prototype integration only. Timing parameters must be selected
// from the target DRAM specification and controller clock period.
// ============================================================

module ddr4_multi_bank_controller_v04 #(
    parameter integer ROW_WIDTH = 16,
    parameter integer COL_WIDTH = 10,
    parameter integer BANK_COUNT = 8,
    parameter integer BANK_ADDR_WIDTH = $clog2(BANK_COUNT),
    parameter integer TRCD_CYCLES = 2,
    parameter integer TRP_CYCLES = 2,
    parameter integer TRAS_CYCLES = 4,

    parameter integer BANK_GROUP_COUNT = 4,
    parameter integer BANK_GROUP_WIDTH = $clog2(BANK_GROUP_COUNT),
    parameter integer TIMER_WIDTH = 16,
    parameter integer TRRD_S_CYCLES = 2,
    parameter integer TRRD_L_CYCLES = 4,
    parameter integer TFAW_CYCLES   = 10,
    parameter integer TRC_CYCLES    = 8,
    parameter integer TRTP_CYCLES   = 2,
    parameter integer TCCD_S_CYCLES = 2,
    parameter integer TCCD_L_CYCLES = 4,
    parameter integer TWTR_S_CYCLES = 2,
    parameter integer TWTR_L_CYCLES = 4,
    parameter integer TWR_CYCLES    = 4
) (
    input logic clk,
    input logic rst_n,

    // Host request interface
    input logic req_valid,
    output logic req_ready,
    input logic req_write,
    input logic [BANK_ADDR_WIDTH-1:0] req_bank,
    input logic [ROW_WIDTH-1:0] req_row,
    input logic [COL_WIDTH-1:0] req_column,

    // DDR command interface
    output logic cmd_valid,
    input logic cmd_ready,
    output ddr4_pkg::ddr4_cmd_t cmd_type,
    output logic [BANK_ADDR_WIDTH-1:0] cmd_bank,
    output logic [ROW_WIDTH-1:0] cmd_row,
    output logic [COL_WIDTH-1:0] cmd_column,

    // Status
    output logic busy,
    output logic error,
    output logic [BANK_COUNT-1:0] bank_open_status,
    output logic timing_allow,
    output logic timing_error
);

    import ddr4_pkg::*;

    logic candidate_valid;
    logic core_cmd_ready;
    logic core_error;
    ddr4_cmd_t candidate_type;
    logic [BANK_ADDR_WIDTH-1:0] candidate_bank;
    logic [ROW_WIDTH-1:0] candidate_row;
    logic [COL_WIDTH-1:0] candidate_column;
    logic timing_cmd_accept;

    // V03 remains the source of per-bank scheduling and round-robin
    // arbitration. Give it an effective ready that includes timing
    // eligibility so its schedulers and bank-state trackers update only
    // when the command can really be accepted by the PHY-side interface.
    assign core_cmd_ready = cmd_ready && timing_allow;

    ddr4_multi_bank_controller_v03 #(
        .ROW_WIDTH(ROW_WIDTH),
        .COL_WIDTH(COL_WIDTH),
        .BANK_COUNT(BANK_COUNT),
        .BANK_ADDR_WIDTH(BANK_ADDR_WIDTH),
        .TRCD_CYCLES(TRCD_CYCLES),
        .TRP_CYCLES(TRP_CYCLES),
        .TRAS_CYCLES(TRAS_CYCLES)
    ) scheduler_core (
        .clk(clk),
        .rst_n(rst_n),
        .req_valid(req_valid),
        .req_ready(req_ready),
        .req_write(req_write),
        .req_bank(req_bank),
        .req_row(req_row),
        .req_column(req_column),
        .cmd_valid(candidate_valid),
        .cmd_ready(core_cmd_ready),
        .cmd_type(candidate_type),
        .cmd_bank(candidate_bank),
        .cmd_row(candidate_row),
        .cmd_column(candidate_column),
        .busy(busy),
        .error(core_error),
        .bank_open_status(bank_open_status)
    );

    ddr4_global_timing_manager #(
        .BANK_COUNT(BANK_COUNT),
        .BANK_GROUP_COUNT(BANK_GROUP_COUNT),
        .BANK_ADDR_WIDTH(BANK_ADDR_WIDTH),
        .BANK_GROUP_WIDTH(BANK_GROUP_WIDTH),
        .TIMER_WIDTH(TIMER_WIDTH),
        .TRRD_S_CYCLES(TRRD_S_CYCLES),
        .TRRD_L_CYCLES(TRRD_L_CYCLES),
        .TFAW_CYCLES(TFAW_CYCLES),
        .TRC_CYCLES(TRC_CYCLES),
        .TRTP_CYCLES(TRTP_CYCLES),
        .TCCD_S_CYCLES(TCCD_S_CYCLES),
        .TCCD_L_CYCLES(TCCD_L_CYCLES),
        .TWTR_S_CYCLES(TWTR_S_CYCLES),
        .TWTR_L_CYCLES(TWTR_L_CYCLES),
        .TWR_CYCLES(TWR_CYCLES)
    ) global_timing (
        .clk(clk),
        .rst_n(rst_n),
        .cmd_valid(candidate_valid),
        .cmd_ready(cmd_ready),
        .cmd_type(candidate_type),
        .cmd_bank(candidate_bank),
        .timing_allow(timing_allow),
        .timing_error(timing_error),
        .cmd_accept(timing_cmd_accept)
    );

    // Keep the selected command payload visible and stable while valid
    // is withheld by timing or downstream backpressure.
    assign cmd_valid = candidate_valid && timing_allow;
    assign cmd_type = candidate_type;
    assign cmd_bank = candidate_bank;
    assign cmd_row = candidate_row;
    assign cmd_column = candidate_column;

    assign error = core_error || timing_error;

endmodule
