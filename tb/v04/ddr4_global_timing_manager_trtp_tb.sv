`timescale 1ns/1ps

module ddr4_global_timing_manager_trtp_tb;

    import ddr4_pkg::*;

    logic clk = 0;
    logic rst_n = 0;
    logic cmd_valid = 0;
    logic cmd_ready = 1;
    ddr4_cmd_t cmd_type = DDR4_CMD_NOP;
    logic [3:0] cmd_bank = 0;
    logic timing_allow;
    logic timing_error;
    logic cmd_accept;

    always #5 clk = ~clk;

    ddr4_global_timing_manager #(
        .BANK_COUNT(16),
        .BANK_GROUP_COUNT(4),
        .TRTP_CYCLES(3)
    ) dut (
        .clk(clk),
        .rst_n(rst_n),
        .cmd_valid(cmd_valid),
        .cmd_ready(cmd_ready),
        .cmd_type(cmd_type),
        .cmd_bank(cmd_bank),
        .timing_allow(timing_allow),
        .timing_error(timing_error),
        .cmd_accept(cmd_accept)
    );

    task automatic reset_dut;
        begin
            @(negedge clk);
            rst_n = 0;
            cmd_valid = 0;
            cmd_ready = 1;
            cmd_type = DDR4_CMD_NOP;
            repeat (2) @(posedge clk);
            @(negedge clk);
            rst_n = 1;
        end
    endtask

    task automatic issue_cmd(
        input ddr4_cmd_t typ,
        input logic [3:0] bank
    );
        begin
            @(negedge clk);
            cmd_type = typ;
            cmd_bank = bank;
            cmd_valid = 1;
            cmd_ready = 1;
            #1;

            if (!cmd_accept)
                $fatal(1, "Initial command was not accepted");

            @(posedge clk);
            #1;
            cmd_valid = 0;
        end
    endtask

    initial begin
        $display("========================================");
        $display("DDR4 tRTP BOUNDARY TEST");
        $display("========================================");

        reset_dut();

        // READ bank 0.
        issue_cmd(DDR4_CMD_READ, 4'd0);

        // PRE bank 0 must remain blocked before tRTP expires.
        @(negedge clk);
        cmd_type = DDR4_CMD_PRE;
        cmd_bank = 4'd0;
        cmd_valid = 1;
        cmd_ready = 0;

        #1;
        if (timing_allow)
            $fatal(1, "tRTP violation: PRE allowed immediately after READ");

        repeat (2) begin
            @(posedge clk);
            @(negedge clk);
            #1;
            if (timing_allow)
                $fatal(1, "tRTP violation: PRE allowed too early");
        end

        // Third countdown cycle reaches the boundary.
        @(posedge clk);
        @(negedge clk);
        #1;

        if (!timing_allow)
            $fatal(1, "tRTP boundary failed");

        if (cmd_accept)
            $fatal(1, "PRE accepted despite backpressure");

        // Release backpressure at the eligible boundary.
        cmd_ready = 1;
        #1;

        if (!cmd_accept)
            $fatal(1, "PRE not accepted at tRTP boundary");

        $display("PASS: tRTP early blocking");
        $display("PASS: tRTP exact-boundary acceptance");

        @(posedge clk);
        #1;
        cmd_valid = 0;

        $display("========================================");
        $display("tRTP TEST PASSED");
        $display("========================================");
        $finish;
    end

endmodule
