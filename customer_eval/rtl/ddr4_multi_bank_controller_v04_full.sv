// ============================================================
// DDR4 Controller IP
// File: ddr4_multi_bank_controller_v04_full.sv
// Description: Initialization wrapper around the refresh-enabled V04 core.
// Prototype only: MR values and cycle counts require a target device profile.
// ============================================================

module ddr4_multi_bank_controller_v04_full #(
    parameter integer ROW_WIDTH = 16,
    parameter integer COL_WIDTH = 10,
    parameter integer BANK_COUNT = 16,
    parameter integer BANK_ADDR_WIDTH =
        (BANK_COUNT > 1) ? $clog2(BANK_COUNT) : 1,

    parameter integer TRCD_CYCLES = 2,
    parameter integer TRP_CYCLES = 2,
    parameter integer TRAS_CYCLES = 4,

    parameter integer BANK_GROUP_COUNT = 4,
    parameter integer BANK_GROUP_WIDTH =
        (BANK_GROUP_COUNT > 1) ? $clog2(BANK_GROUP_COUNT) : 1,

    parameter integer TIMER_WIDTH = 16,

    parameter integer TRRD_S_CYCLES = 2,
    parameter integer TRRD_L_CYCLES = 4,
    parameter integer TFAW_CYCLES = 10,
    parameter integer TRC_CYCLES = 8,
    parameter integer TRTP_CYCLES = 2,
    parameter integer TCCD_S_CYCLES = 2,
    parameter integer TCCD_L_CYCLES = 4,
    parameter integer TWTR_S_CYCLES = 2,
    parameter integer TWTR_L_CYCLES = 4,
    parameter integer TWR_CYCLES = 4,

    parameter integer TREFI_CYCLES = 100,
    parameter integer TRFC_CYCLES = 20,

    parameter integer TPOWERUP_CYCLES = 10,
    parameter integer TMOD_CYCLES = 4,
    parameter integer TZQINIT_CYCLES = 20
) (
    input logic clk,
    input logic rst_n,
    input logic init_start,
    input logic [15:0] mr0_value,
    input logic [15:0] mr1_value,
    input logic [15:0] mr2_value,
    input logic [15:0] mr3_value,
    input logic req_valid,
    output logic req_ready,
    input logic req_write,
    input logic [BANK_ADDR_WIDTH-1:0] req_bank,
    input logic [ROW_WIDTH-1:0] req_row,
    input logic [COL_WIDTH-1:0] req_column,
    output logic cmd_valid,
    input logic cmd_ready,
    output ddr4_pkg::ddr4_cmd_t cmd_type,
    output logic [BANK_ADDR_WIDTH-1:0] cmd_bank,
    output logic [ROW_WIDTH-1:0] cmd_row,
    output logic [COL_WIDTH-1:0] cmd_column,
    output logic [1:0] cmd_mr_index,
    output logic [15:0] cmd_mr_value,
    output logic init_busy,
    output logic init_done,
    output logic busy,
    output logic error,
    output logic [BANK_COUNT-1:0] bank_open_status,
    output logic refresh_busy,
    output logic refresh_due
);

    import ddr4_pkg::*;

    logic init_cmd_valid;
    ddr4_cmd_t init_cmd_type;
    logic [1:0] init_cmd_mr_index;
    logic [15:0] init_cmd_mr_value;

    logic core_req_ready;
    logic core_cmd_valid;
    ddr4_cmd_t core_cmd_type;
    logic [BANK_ADDR_WIDTH-1:0] core_cmd_bank;
    logic [ROW_WIDTH-1:0] core_cmd_row;
    logic [COL_WIDTH-1:0] core_cmd_column;
    logic core_busy;
    logic core_error;
    logic core_refresh_busy;
    logic core_refresh_due;
    logic [BANK_COUNT-1:0] core_bank_open_status;

    // Keep the refresh controller reset until initialization finishes. This
    // also starts its refresh interval only after the startup command script.
    ddr4_multi_bank_controller_v04_refresh #(
        .ROW_WIDTH(ROW_WIDTH),
        .COL_WIDTH(COL_WIDTH),
        .BANK_COUNT(BANK_COUNT),
        .BANK_ADDR_WIDTH(BANK_ADDR_WIDTH),

        .TRCD_CYCLES(TRCD_CYCLES),
        .TRP_CYCLES(TRP_CYCLES),
        .TRAS_CYCLES(TRAS_CYCLES),

        .BANK_GROUP_COUNT(BANK_GROUP_COUNT),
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
        .TWR_CYCLES(TWR_CYCLES),

        .TREFI_CYCLES(TREFI_CYCLES),
        .TRFC_CYCLES(TRFC_CYCLES)
    ) refresh_core (
        .clk(clk),
        .rst_n(rst_n && init_done),
        .req_valid(req_valid && init_done),
        .req_ready(core_req_ready),
        .req_write(req_write),
        .req_bank(req_bank),
        .req_row(req_row),
        .req_column(req_column),
        .cmd_valid(core_cmd_valid),
        .cmd_ready(cmd_ready && init_done && !init_cmd_valid),
        .cmd_type(core_cmd_type),
        .cmd_bank(core_cmd_bank),
        .cmd_row(core_cmd_row),
        .cmd_column(core_cmd_column),
        .busy(core_busy),
        .error(core_error),
        .bank_open_status(core_bank_open_status),
        .refresh_busy(core_refresh_busy),
        .refresh_due(core_refresh_due)
    );

    ddr4_init_sequencer #(
        .TIMER_WIDTH(TIMER_WIDTH),
        .TPOWERUP_CYCLES(TPOWERUP_CYCLES),
        .TMOD_CYCLES(TMOD_CYCLES),
        .TZQINIT_CYCLES(TZQINIT_CYCLES)
    ) init_sequencer (
        .clk(clk),
        .rst_n(rst_n),
        .start(init_start),
        .cmd_ready(cmd_ready),
        .mr0_value(mr0_value),
        .mr1_value(mr1_value),
        .mr2_value(mr2_value),
        .mr3_value(mr3_value),
        .cmd_valid(init_cmd_valid),
        .cmd_type(init_cmd_type),
        .cmd_mr_index(init_cmd_mr_index),
        .cmd_mr_value(init_cmd_mr_value),
        .busy(init_busy),
        .init_done(init_done)
    );

    assign req_ready = init_done && core_req_ready;
    assign cmd_valid = init_cmd_valid || (init_done && core_cmd_valid);
    assign cmd_bank = init_cmd_valid ? '0 : core_cmd_bank;
    assign cmd_row = init_cmd_valid ? '0 : core_cmd_row;
    assign cmd_column = init_cmd_valid ? '0 : core_cmd_column;
    assign busy = init_busy || (init_done && core_busy);
    assign error = init_done && core_error;
    assign bank_open_status = core_bank_open_status;
    assign refresh_busy = init_done && core_refresh_busy;
    assign refresh_due = init_done && core_refresh_due;

    always_comb begin
        if (init_cmd_valid) begin
            cmd_type = init_cmd_type;
            cmd_mr_index = init_cmd_mr_index;
            cmd_mr_value = init_cmd_mr_value;
        end else begin
            cmd_type = core_cmd_type;
            cmd_mr_index = '0;
            cmd_mr_value = '0;
        end
    end


    // FULL_TOP_PARAMETER_VALIDATION
    initial begin
        if (ROW_WIDTH < 1 || COL_WIDTH < 1)
            $fatal(1, "ROW_WIDTH and COL_WIDTH must be positive");

        if (BANK_COUNT < 1 || BANK_COUNT > 16)
            $fatal(1, "BANK_COUNT must be between 1 and 16");

        if (BANK_ADDR_WIDTH < ((BANK_COUNT > 1) ?
                               $clog2(BANK_COUNT) : 1))
            $fatal(1, "BANK_ADDR_WIDTH is too small");

        if (BANK_GROUP_COUNT < 1 || BANK_GROUP_COUNT > BANK_COUNT)
            $fatal(1, "BANK_GROUP_COUNT must be between 1 and BANK_COUNT");
        else begin
            if ((BANK_COUNT % BANK_GROUP_COUNT) != 0)
                $fatal(1, "BANK_COUNT must be divisible by BANK_GROUP_COUNT");

            if (BANK_GROUP_WIDTH < ((BANK_GROUP_COUNT > 1) ?
                                    $clog2(BANK_GROUP_COUNT) : 1))
                $fatal(1, "BANK_GROUP_WIDTH is too small");
        end

        if (TIMER_WIDTH < 2 || TIMER_WIDTH > 30)
            $fatal(1, "TIMER_WIDTH must be between 2 and 30");
    end

endmodule
