// ============================================================
// DDR4 Controller IP
// File: ddr4_multi_bank_controller_v02.sv
// Version: 0.2
// Description: Eight-bank DDR4 controller prototype
// Architecture: One scheduler + eight independent bank states
// ============================================================

module ddr4_multi_bank_controller_v02 #(
    parameter integer ROW_WIDTH = 16,
    parameter integer COL_WIDTH = 10,
    parameter integer BANK_COUNT = 8,
    parameter integer BANK_ADDR_WIDTH = $clog2(BANK_COUNT),
    parameter integer TRCD_CYCLES = 2,
    parameter integer TRP_CYCLES  = 2,
    parameter integer TRAS_CYCLES = 4
)(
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
    output logic [BANK_COUNT-1:0] bank_open_status
);

    import ddr4_pkg::*;

    logic [BANK_ADDR_WIDTH-1:0] saved_bank;
    logic [BANK_ADDR_WIDTH-1:0] selected_bank;

    logic [ROW_WIDTH-1:0] active_rows [0:BANK_COUNT-1];
    logic [BANK_COUNT-1:0] bank_errors;
    logic [BANK_COUNT-1:0] bank_cmd_valid;

    logic selected_bank_open;
    logic [ROW_WIDTH-1:0] selected_active_row;

    logic scheduler_error;
    logic bank_error_any;

    // Save accepted request bank.
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            saved_bank <= '0;
        else if (req_valid && req_ready)
            saved_bank <= req_bank;
    end

    // Select current request bank or saved active bank.
    assign selected_bank = busy ? saved_bank : req_bank;

    assign selected_bank_open =
        bank_open_status[selected_bank];

    assign selected_active_row =
        active_rows[selected_bank];

    assign cmd_bank = saved_bank;

    // Shared command scheduler.
    ddr4_command_scheduler #(
        .ROW_WIDTH(ROW_WIDTH),
        .COL_WIDTH(COL_WIDTH),
        .TRCD_CYCLES(TRCD_CYCLES),
        .TRP_CYCLES(TRP_CYCLES),
        .TRAS_CYCLES(TRAS_CYCLES)
    ) scheduler (
        .clk(clk),
        .rst_n(rst_n),

        .req_valid(req_valid),
        .req_ready(req_ready),
        .req_write(req_write),
        .req_row(req_row),
        .req_column(req_column),

        .bank_open(selected_bank_open),
        .active_row(selected_active_row),

        .cmd_valid(cmd_valid),
        .cmd_ready(cmd_ready),
        .cmd_type(cmd_type),
        .cmd_row(cmd_row),
        .cmd_column(cmd_column),

        .busy(busy),
        .error(scheduler_error)
    );

    // Eight independent bank-state trackers.
    genvar b;

    generate
        for (b = 0; b < BANK_COUNT; b = b + 1) begin : BANKS

            assign bank_cmd_valid[b] =
                cmd_valid && (cmd_bank == b);

            ddr4_bank_state #(
                .ROW_WIDTH(ROW_WIDTH)
            ) bank_state (
                .clk(clk),
                .rst_n(rst_n),

                .cmd_valid(bank_cmd_valid[b]),
                .cmd_ready(cmd_ready),
                .cmd_type(cmd_type),
                .cmd_row(cmd_row),

                .clear_error(1'b0),

                .bank_open(bank_open_status[b]),
                .active_row(active_rows[b]),
                .error_sticky(bank_errors[b])
            );

        end
    endgenerate

    integer i;

    always_comb begin
        bank_error_any = 1'b0;

        for (i = 0; i < BANK_COUNT; i = i + 1)
            bank_error_any =
                bank_error_any | bank_errors[i];
    end

    assign error = scheduler_error | bank_error_any;

    // Configuration guard.
    initial begin
        if (BANK_COUNT < 1 || BANK_COUNT > 16)
            $fatal(1, "BANK_COUNT must be between 1 and 16");

        if (BANK_ADDR_WIDTH < $clog2(BANK_COUNT))
            $fatal(1, "BANK_ADDR_WIDTH is too small");
    end

endmodule
