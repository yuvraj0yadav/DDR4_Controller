// ============================================================
// DDR4 Controller IP
// File: ddr4_multi_bank_controller_v04_refresh.sv
// Description: V04 scheduler with global timing and refresh control.
// Prototype only: timing cycles must be derived for a target device.
// ============================================================

module ddr4_multi_bank_controller_v04_refresh #(
    parameter integer ROW_WIDTH = 16,
    parameter integer COL_WIDTH = 10,
    parameter integer BANK_COUNT = 8,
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
    parameter integer TRFC_CYCLES = 20
) (
    input logic clk,
    input logic rst_n,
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
    output logic busy,
    output logic error,
    output logic [BANK_COUNT-1:0] bank_open_status,
    output logic refresh_busy,
    output logic refresh_due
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

    logic [BANK_ADDR_WIDTH-1:0] candidate;

    logic candidate_valid;
    ddr4_cmd_t candidate_type;
    logic [BANK_ADDR_WIDTH-1:0] candidate_bank;
    logic [ROW_WIDTH-1:0] candidate_row;
    logic [COL_WIDTH-1:0] candidate_column;
    logic timing_allow;
    logic timing_error;
    logic core_cmd_ready;
    logic timing_cmd_accept;
    logic core_error;

    logic precharge_all_req;
    logic refresh_ref_valid;
    logic refresh_ref_ready;
    logic refresh_error_unused;

    always_comb begin
        for (integer j = 0; j < BANK_COUNT; j = j + 1)
            bank_req_valid[j] = req_valid && !refresh_busy &&
                                (int'(req_bank) == j);

        req_ready = 1'b0;
        if (!refresh_busy && (int'(req_bank) < BANK_COUNT))
            req_ready = bank_req_ready[req_bank];
    end

    genvar b;
    generate
        for (b = 0; b < BANK_COUNT; b = b + 1) begin : BANKS
            ddr4_bank_scheduler_v04 #(
                .ROW_WIDTH(ROW_WIDTH),
                .COL_WIDTH(COL_WIDTH),
                .TRCD_CYCLES(TRCD_CYCLES),
                .TRP_CYCLES(TRP_CYCLES),
                .TRAS_CYCLES(TRAS_CYCLES),
                .TIMER_WIDTH(TIMER_WIDTH)
            ) scheduler (
                .clk(clk),
                .rst_n(rst_n),
                .req_valid(bank_req_valid[b]),
                .req_ready(bank_req_ready[b]),
                .req_write(req_write),
                .req_row(req_row),
                .req_column(req_column),
                .maintenance_precharge(precharge_all_req),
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

            ddr4_bank_state #(.ROW_WIDTH(ROW_WIDTH)) bank_state (
                .clk(clk),
                .rst_n(rst_n),
                .cmd_valid(bank_cmd_valid[b] && bank_grant[b]),
                .cmd_ready(core_cmd_ready),
                .cmd_type(bank_cmd_type[b]),
                .cmd_row(bank_cmd_row[b]),
                .clear_error(1'b0),
                .bank_open(bank_open_status[b]),
                .active_row(active_rows[b]),
                .error_sticky(bank_errors[b])
            );

            assign bank_cmd_ready[b] = bank_grant[b] && core_cmd_ready;
        end
    endgenerate

    // Round-robin selection among per-bank commands. The selection remains
    // locked while timing or PHY backpressure prevents command acceptance.
    always_comb begin
        candidate = 0;
        candidate_valid = 1'b0;
        candidate_type = DDR4_CMD_NOP;
        candidate_bank = '0;
        candidate_row = '0;
        candidate_column = '0;
        bank_grant = '0;
        selected_bank = rr_pointer;
        found = 1'b0;

        if (lock_valid) begin
            if (bank_cmd_valid[locked_bank]) begin
                found = 1'b1;
                selected_bank = locked_bank;
            end
        end else begin
            for (int k = 0; k < BANK_COUNT; k = k + 1) begin
                candidate = BANK_ADDR_WIDTH'((int'(rr_pointer) + k) % BANK_COUNT);
                if (!found && bank_cmd_valid[candidate]) begin
                    found = 1'b1;
                    selected_bank = candidate;
                end
            end
        end

        if (found) begin
            candidate_valid = 1'b1;
            bank_grant[selected_bank] = 1'b1;
            candidate_type = bank_cmd_type[selected_bank];
            candidate_bank = selected_bank;
            candidate_row = bank_cmd_row[selected_bank];
            candidate_column = bank_cmd_column[selected_bank];
        end
    end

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
        .cmd_valid(candidate_valid && !refresh_ref_valid),
        .cmd_ready(cmd_ready),
        .cmd_type(candidate_type),
        .cmd_bank(candidate_bank),
        .timing_allow(timing_allow),
        .timing_error(timing_error),
        .cmd_accept(timing_cmd_accept)
    );

    assign core_cmd_ready = cmd_ready && timing_allow && !refresh_ref_valid;

    ddr4_refresh_manager #(
        .TREFI_CYCLES(TREFI_CYCLES),
        .TRFC_CYCLES(TRFC_CYCLES),
        .TIMER_WIDTH(TIMER_WIDTH)
    ) refresh_manager (
        .clk(clk),
        .rst_n(rst_n),
        .enable(1'b1),
        // Wait until bank state is closed and every scheduler has finished
        // its current request, so no pending ACT can follow the precharge.
        .all_banks_closed((~(|bank_open_status)) && (~(|bank_busy))),
        .ref_ready(refresh_ref_ready),
        .precharge_all_req(precharge_all_req),
        .ref_valid(refresh_ref_valid),
        .refresh_busy(refresh_busy),
        .refresh_due(refresh_due)
    );

    assign refresh_ref_ready = cmd_ready;
    assign cmd_valid = refresh_ref_valid ||
                       (candidate_valid && timing_allow);
    assign cmd_bank = refresh_ref_valid ? '0 : candidate_bank;
    assign cmd_row = refresh_ref_valid ? '0 : candidate_row;
    assign cmd_column = refresh_ref_valid ? '0 : candidate_column;

    always_comb begin
        if (refresh_ref_valid)
            cmd_type = DDR4_CMD_REF;
        else
            cmd_type = candidate_type;
    end

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            rr_pointer <= '0;
            locked_bank <= '0;
            lock_valid <= 1'b0;
        end else if (timing_cmd_accept) begin
            lock_valid <= 1'b0;
            if (int'(selected_bank) == BANK_COUNT-1)
                rr_pointer <= '0;
            else
                rr_pointer <= selected_bank + 1'b1;
        end else if (candidate_valid &&
                     !refresh_ref_valid &&
                     !core_cmd_ready) begin
            lock_valid <= 1'b1;
            locked_bank <= selected_bank;
        end
    end
    always_comb begin
        busy = refresh_busy;
        core_error = timing_error;
        for (integer j = 0; j < BANK_COUNT; j = j + 1) begin
            busy = busy | bank_busy[j];
            core_error = core_error | bank_errors[j] | scheduler_errors[j];
        end
        error = core_error;
    end

    initial begin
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
    end

endmodule
