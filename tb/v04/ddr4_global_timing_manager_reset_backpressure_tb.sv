`timescale 1ns/1ps

module ddr4_global_timing_manager_reset_backpressure_tb;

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
            cmd_ready = 1;
            cmd_type = DDR4_CMD_NOP;
            repeat (2) @(posedge clk);
            @(negedge clk);
            rst_n = 1;
            #1;
        end
    endtask

    task automatic send_act(input logic [3:0] bank);
        begin
            @(negedge clk);
            cmd_type = DDR4_CMD_ACT;
            cmd_bank = bank;
            cmd_valid = 1;
            cmd_ready = 1;

            // Respect timing restrictions before issuing ACT.
            while (!timing_allow)
                @(negedge clk);

            #1;
            if (!cmd_accept)
                $fatal(1, "Expected ACT acceptance failed");

            @(posedge clk);
            #1;
            cmd_valid = 0;
        end
    endtask

    initial begin
        $display("========================================");
        $display("RESET AND BACKPRESSURE TEST");
        $display("========================================");

        // Test 1: Command must not be accepted during reset.
        @(negedge clk);
        rst_n = 0;
        cmd_valid = 1;
        cmd_ready = 1;
        cmd_type = DDR4_CMD_ACT;
        cmd_bank = 0;
        #1;

        if (cmd_accept)
            $fatal(1, "FAIL: ACT accepted during reset");

        $display("PASS: ACT blocked during reset");

        cmd_valid = 0;
        repeat (2) @(posedge clk);

        // Test 2: ACT accepted after reset.
        @(negedge clk);
        rst_n = 1;
        cmd_valid = 1;
        cmd_type = DDR4_CMD_ACT;
        cmd_bank = 0;
        #1;

        if (!cmd_accept)
            $fatal(1, "FAIL: ACT not accepted after reset");

        @(posedge clk);
        #1;
        cmd_valid = 0;

        $display("PASS: ACT accepted after reset");

        // Test 3: Backpressure must prevent acceptance.
        @(negedge clk);
        cmd_type = DDR4_CMD_ACT;
        cmd_bank = 4;
        cmd_valid = 1;
        cmd_ready = 0;
        #1;

        if (cmd_accept)
            $fatal(1, "FAIL: ACT accepted during backpressure");

        $display("PASS: Backpressure blocks acceptance");

        @(posedge clk);
        #1;

        // Test 4: Wait for timing eligibility while backpressured.
        while (!timing_allow)
        @(negedge clk);

        // Release downstream backpressure.
        cmd_ready = 1;
        #1;

        if (!cmd_accept)
        $fatal(1, "FAIL: ACT not accepted after backpressure");

        @(posedge clk);
        #1;
        cmd_valid = 0;

        $display("PASS: ACT accepted after timing and backpressure release");

        $display("PASS: ACT accepted after backpressure release");

        // Test 5: Invalid command must not be accepted.
        @(negedge clk);
        cmd_valid = 1;
        cmd_type = DDR4_CMD_NOP;
        #1;

        if (cmd_accept || !timing_error)
            $fatal(1, "FAIL: Invalid command handling");

        $display("PASS: Invalid command rejected");

        cmd_valid = 0;

        // Test 6: Reset clears ACT timing history.
        reset_dut();

        send_act(0);
        send_act(4);
        send_act(8);
        send_act(12);

        // Fifth ACT must be blocked by tFAW.
        @(negedge clk);
        cmd_type = DDR4_CMD_ACT;
        cmd_bank = 0;
        cmd_valid = 1;
        #1;

        if (timing_allow)
            $fatal(1, "FAIL: Fifth ACT was not blocked");

        // Assert reset and verify history clears.
        rst_n = 0;
        cmd_valid = 0;
        repeat (2) @(posedge clk);

        @(negedge clk);
        rst_n = 1;
        cmd_valid = 1;
        cmd_type = DDR4_CMD_ACT;
        cmd_bank = 0;
        #1;

        if (!cmd_accept)
            $fatal(1, "FAIL: ACT history not cleared by reset");

        $display("PASS: Reset clears tFAW history");

        $display("========================================");
        $display("RESET/BACKPRESSURE TEST PASSED");
        $display("========================================");

        $finish;
    end

endmodule
