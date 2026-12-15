`timescale 1ns/1ps

module ddr4_global_timing_manager_tb;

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
        .TRRD_S_CYCLES(2),
        .TRRD_L_CYCLES(4),
        .TFAW_CYCLES(10)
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
            cmd_type = DDR4_CMD_NOP;
            repeat (2) @(posedge clk);
            @(negedge clk);
            rst_n = 1;
        end
    endtask

    task automatic issue_act(input logic [3:0] bank);
        begin
            @(negedge clk);
            cmd_type = DDR4_CMD_ACT;
            cmd_bank = bank;
            cmd_valid = 1;

            #1;
            if (!cmd_accept)
                $fatal(1, "Initial ACT was not accepted");

            @(posedge clk);
            #1;
            cmd_valid = 0;
        end
    endtask

    initial begin
        $display("====================================");
        $display("DDR4 GLOBAL TIMING MANAGER TEST");
        $display("====================================");

        // Test 1: Different bank groups, tRRD_S.
        reset_dut();

        issue_act(4'd0);

        @(negedge clk);
        cmd_type = DDR4_CMD_ACT;
        cmd_bank = 4'd4;
        cmd_valid = 1;

        repeat (2) begin
            #1;
            if (timing_allow)
                $fatal(1, "tRRD_S violation: ACT accepted too early");
            @(posedge clk);
            @(negedge clk);
        end

        #1;
        if (!timing_allow)
            $fatal(1, "tRRD_S boundary failed");

        $display("PASS: tRRD_S boundary");

        // Test 2: Same bank group, tRRD_L.
        reset_dut();

        issue_act(4'd0);

        @(negedge clk);
        cmd_type = DDR4_CMD_ACT;
        cmd_bank = 4'd1;
        cmd_valid = 1;

        repeat (4) begin
            #1;
            if (timing_allow)
                $fatal(1, "tRRD_L violation: ACT accepted too early");
            @(posedge clk);
            @(negedge clk);
        end

        #1;
        if (!timing_allow)
            $fatal(1, "tRRD_L boundary failed");

        $display("PASS: tRRD_L boundary");

        $display("====================================");
        $display("ALL tRRD TESTS PASSED");
        $display("====================================");

        $finish;
    end

endmodule
