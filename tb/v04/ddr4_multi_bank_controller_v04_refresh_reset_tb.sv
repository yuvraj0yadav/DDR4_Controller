`timescale 1ns/1ps

module ddr4_multi_bank_controller_v04_refresh_reset_tb;

    import ddr4_pkg::*;

    logic clk = 0;
    logic rst_n = 0;

    logic req_valid = 0;
    logic req_ready;
    logic req_write = 0;
    logic [2:0] req_bank = 0;
    logic [15:0] req_row = 0;
    logic [9:0] req_column = 0;

    logic cmd_valid;
    logic cmd_ready = 1;
    ddr4_cmd_t cmd_type;
    logic [2:0] cmd_bank;
    logic [15:0] cmd_row;
    logic [9:0] cmd_column;

    logic busy;
    logic error;
    logic [7:0] bank_open_status;
    logic refresh_busy;
    logic refresh_due;

    integer ref_count = 0;
    integer timeout;

    always #5 clk = ~clk;

    ddr4_multi_bank_controller_v04_refresh #(
        .BANK_COUNT(8),
        .BANK_ADDR_WIDTH(3),
        .BANK_GROUP_COUNT(4),
        .BANK_GROUP_WIDTH(2),
        .TRCD_CYCLES(8),
        .TRP_CYCLES(2),
        .TRAS_CYCLES(12),
        .TRRD_S_CYCLES(1),
        .TRRD_L_CYCLES(1),
        .TFAW_CYCLES(20),
        .TRC_CYCLES(20),
        .TRTP_CYCLES(2),
        .TCCD_S_CYCLES(1),
        .TCCD_L_CYCLES(1),
        .TWTR_S_CYCLES(1),
        .TWTR_L_CYCLES(1),
        .TWR_CYCLES(2),
        .TREFI_CYCLES(5),
        .TRFC_CYCLES(6)
    ) dut (
        .clk(clk),
        .rst_n(rst_n),
        .req_valid(req_valid),
        .req_ready(req_ready),
        .req_write(req_write),
        .req_bank(req_bank),
        .req_row(req_row),
        .req_column(req_column),
        .cmd_valid(cmd_valid),
        .cmd_ready(cmd_ready),
        .cmd_type(cmd_type),
        .cmd_bank(cmd_bank),
        .cmd_row(cmd_row),
        .cmd_column(cmd_column),
        .busy(busy),
        .error(error),
        .bank_open_status(bank_open_status),
        .refresh_busy(refresh_busy),
        .refresh_due(refresh_due)
    );

    always @(posedge clk) begin
        if (rst_n && cmd_valid && cmd_ready &&
            cmd_type == DDR4_CMD_REF)
            ref_count = ref_count + 1;
    end

    initial begin
        $display("===============================================");
        $display("DDR4 V04 REFRESH RESET RECOVERY TEST");
        $display("===============================================");

        repeat (3) @(negedge clk);
        rst_n = 1'b1;

        timeout = 0;
        while (ref_count < 1 && timeout < 100) begin
            @(negedge clk);
            timeout = timeout + 1;
        end

        if (ref_count != 1)
            $fatal(1, "Initial REF command was not accepted");

        if (refresh_busy !== 1'b1 || refresh_due !== 1'b0)
            $fatal(1, "Refresh did not enter the tRFC wait state");

        $display("PASS: First REF accepted and tRFC wait started");

        // Assert asynchronous reset during the tRFC interval.
        @(negedge clk);
        rst_n = 1'b0;
        #1;

        if (refresh_busy !== 1'b0 || refresh_due !== 1'b0)
            $fatal(1, "Refresh status did not clear during reset");

        if (cmd_valid !== 1'b0)
            $fatal(1, "Command interface remained active during reset");

        if (busy !== 1'b0 || error !== 1'b0)
            $fatal(1, "Busy or error remained asserted during reset");

        if (bank_open_status !== '0)
            $fatal(1, "Bank status did not clear during reset");

        $display("PASS: Reset aborted refresh and cleared controller status");

        repeat (2) @(negedge clk);
        rst_n = 1'b1;

        // A fresh tREFI interval must elapse after reset release.
        repeat (5) @(negedge clk);

        if (ref_count != 1)
            $fatal(1, "REF issued before a fresh tREFI interval elapsed");

        if (cmd_valid && cmd_type == DDR4_CMD_REF)
            $fatal(1, "Unexpected early REF after reset");

        $display("PASS: Fresh tREFI interval respected after reset");

        timeout = 0;
        while (ref_count < 2 && timeout < 100) begin
            @(negedge clk);
            timeout = timeout + 1;
        end

        if (ref_count != 2)
            $fatal(1, "Refresh did not recover after reset");

        if (!refresh_busy)
            $fatal(1, "Second REF did not start a new refresh interval");

        $display("PASS: Refresh restarted after reset");
        $display("DDR4 V04 REFRESH RESET RECOVERY TEST: PASS");

        $finish;
    end

    initial begin
        #20000;
        $fatal(1, "Global simulation timeout");
    end

endmodule
