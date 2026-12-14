// ============================================================
// DDR4 Controller IP
// File: ddr4_multi_bank_controller_v03.sv
// Version: 0.3
// Description: Eight independent bank schedulers with
//              shared round-robin command arbitration.
// ============================================================

module ddr4_multi_bank_controller_v03 #(
    parameter integer ROW_WIDTH = 16,
    parameter integer COL_WIDTH = 10,
    parameter integer BANK_COUNT = 8,
    parameter integer BANK_ADDR_WIDTH = $clog2(BANK_COUNT),
    parameter integer TRCD_CYCLES = 2,
    parameter integer TRP_CYCLES = 2,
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

    // Shared DDR command interface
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

    logic [BANK_COUNT-1:0] bank_req_valid;
    logic [BANK_COUNT-1:0] bank_req_ready;

    logic [BANK_COUNT-1:0] bank_cmd_valid;
    logic [BANK_COUNT-1:0] bank_cmd_ready;

    logic [BANK_COUNT-1:0] bank_grant;
    logic [BANK_COUNT-1:0] bank_errors;
    logic [BANK_COUNT-1:0] scheduler_errors;
    logic [BANK_COUNT-1:0] bank_busy;

    logic [ROW_WIDTH-1:0] bank_cmd_row [0:BANK_COUNT-1];
    logic [COL_WIDTH-1:0] bank_cmd_column [0:BANK_COUNT-1];
    ddr4_cmd_t bank_cmd_type [0:BANK_COUNT-1];
    logic [ROW_WIDTH-1:0] active_rows [0:BANK_COUNT-1];

    logic [BANK_ADDR_WIDTH-1:0] rr_pointer;
    logic [BANK_ADDR_WIDTH-1:0] selected_bank;
    logic [BANK_ADDR_WIDTH-1:0] locked_bank;

    logic lock_valid;
    logic found;

    integer i;
    integer k;
    integer candidate;

    // --------------------------------------------------------
    // Request dispatcher
    // --------------------------------------------------------

    always_comb begin
        for (integer j = 0; j < BANK_COUNT; j = j + 1)
            bank_req_valid[j] =
                req_valid && (req_bank == j);

        req_ready = 1'b0;

        if (req_bank < BANK_COUNT)
            req_ready = bank_req_ready[req_bank];
    end

    // --------------------------------------------------------
    // Eight independent bank schedulers and state trackers
    // --------------------------------------------------------

    genvar b;

    generate
        for (b = 0; b < BANK_COUNT; b = b + 1) begin : BANKS

            ddr4_bank_scheduler #(
                .ROW_WIDTH(ROW_WIDTH),
                .COL_WIDTH(COL_WIDTH),
                .TRCD_CYCLES(TRCD_CYCLES),
                .TRP_CYCLES(TRP_CYCLES),
                .TRAS_CYCLES(TRAS_CYCLES)
            ) scheduler (
                .clk(clk),
                .rst_n(rst_n),

                .req_valid(bank_req_valid[b]),
                .req_ready(bank_req_ready[b]),
                .req_write(req_write),
                .req_row(req_row),
                .req_column(req_column),

                .bank_open(bank_open_status[b]),
                .active_row(active_rows[b]),

                .cmd_valid(bank_cmd_valid[b]),
                .cmd_ready(bank_cmd_ready[b]),
                .cmd_type(bank_cmd_type[b]),
                .cmd_row(bank_cmd_row[b]),
                .cmd_column(bank_cmd_column[b]),

                .busy(bank_busy[b]),
                .error(scheduler_errors[b])
            );

            ddr4_bank_state #(
                .ROW_WIDTH(ROW_WIDTH)
            ) bank_state (
                .clk(clk),
                .rst_n(rst_n),

                .cmd_valid(bank_cmd_valid[b] && bank_grant[b]),
                .cmd_ready(cmd_ready),
                .cmd_type(bank_cmd_type[b]),
                .cmd_row(bank_cmd_row[b]),

                .clear_error(1'b0),

                .bank_open(bank_open_status[b]),
                .active_row(active_rows[b]),
                .error_sticky(bank_errors[b])
            );

            assign bank_cmd_ready[b] =
                bank_grant[b] && cmd_ready;

        end
    endgenerate

    // --------------------------------------------------------
    // Round-robin command arbiter
    // Holds arbitration selection during backpressure.
    // --------------------------------------------------------

    always_comb begin
        cmd_valid = 1'b0;
        cmd_type = DDR4_CMD_NOP;
        cmd_bank = '0;
        cmd_row = '0;
        cmd_column = '0;

        bank_grant = '0;
        selected_bank = rr_pointer;
        found = 1'b0;

        if (lock_valid) begin

            if (bank_cmd_valid[locked_bank]) begin
                found = 1'b1;
                selected_bank = locked_bank;
            end

        end else begin

            for (k = 0; k < BANK_COUNT; k = k + 1) begin
                candidate = (rr_pointer + k) % BANK_COUNT;

                if (!found && bank_cmd_valid[candidate]) begin
                    found = 1'b1;
                    selected_bank = candidate;
                end
            end

        end

        if (found) begin
            cmd_valid = 1'b1;
            bank_grant[selected_bank] = 1'b1;

            cmd_type = bank_cmd_type[selected_bank];
            cmd_bank = selected_bank;
            cmd_row = bank_cmd_row[selected_bank];
            cmd_column = bank_cmd_column[selected_bank];
        end
    end

    // --------------------------------------------------------
    // Arbitration state
    // --------------------------------------------------------

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            rr_pointer <= '0;
            locked_bank <= '0;
            lock_valid <= 1'b0;
        end else begin

            if (cmd_valid && cmd_ready) begin
                lock_valid <= 1'b0;

                if (selected_bank == BANK_COUNT-1)
                    rr_pointer <= '0;
                else
                    rr_pointer <= selected_bank + 1'b1;

            end else if (cmd_valid && !cmd_ready) begin
                lock_valid <= 1'b1;
                locked_bank <= selected_bank;
            end

        end
    end

    // --------------------------------------------------------
    // Aggregated status
    // --------------------------------------------------------

    always_comb begin
        busy = 1'b0;
        error = 1'b0;

        for (integer j = 0; j < BANK_COUNT; j = j + 1) begin
            busy = busy | bank_busy[j];
            error = error | bank_errors[j] |
                    scheduler_errors[j];
        end
    end

    // --------------------------------------------------------
    // Configuration checks
    // --------------------------------------------------------

    initial begin
        if (BANK_COUNT < 1 || BANK_COUNT > 16)
            $fatal(1, "BANK_COUNT must be between 1 and 16");

        if (BANK_ADDR_WIDTH < $clog2(BANK_COUNT))
            $fatal(1, "BANK_ADDR_WIDTH is too small");
    end

endmodule
