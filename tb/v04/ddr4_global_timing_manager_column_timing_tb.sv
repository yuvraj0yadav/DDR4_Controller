`timescale 1ns/1ps

module ddr4_global_timing_manager_column_timing_tb;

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
        .TCCD_S_CYCLES(2),
        .TCCD_L_CYCLES(4),
        .TWTR_S_CYCLES(6),
        .TWTR_L_CYCLES(8),
        .TWR_CYCLES(5)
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

    task automatic check_boundary(
        input ddr4_cmd_t previous_cmd,
        input logic [3:0] previous_bank,
        input ddr4_cmd_t next_cmd,
        input logic [3:0] next_bank,
        input integer cycles,
        input integer test_id
    );
        integer i;
        begin
            reset_dut();
            issue_cmd(previous_cmd, previous_bank);

            @(negedge clk);
            cmd_type = next_cmd;
            cmd_bank = next_bank;
            cmd_valid = 1;
            cmd_ready = 0;

            #1;
            if (timing_allow)
                $fatal(1, "Test %0d: command allowed too early", test_id);

            for (i = 1; i <= cycles; i = i + 1) begin
                @(posedge clk);
                @(negedge clk);
                #1;

                if (i < cycles && timing_allow)
                    $fatal(1, "Test %0d: command allowed before boundary", test_id);

                if (i == cycles && !timing_allow)
                    $fatal(1, "Test %0d: command blocked at boundary", test_id);
            end

            if (cmd_accept)
                $fatal(1, "Test %0d: command accepted despite backpressure", test_id);

            cmd_ready = 1;
            #1;
            if (!cmd_accept)
                $fatal(1, "Test %0d: command not accepted at boundary", test_id);

            @(posedge clk);
            #1;
            cmd_valid = 0;

            $display("PASS: Timing boundary and acceptance test %0d", test_id);
        end
    endtask

    initial begin
        $display("========================================");
        $display("DDR4 COLUMN TIMING BOUNDARY TEST");
        $display("========================================");

        // tCCD_S: WRITE followed by WRITE in a different bank group.
        check_boundary(
            DDR4_CMD_WRITE, 4'd0,
            DDR4_CMD_WRITE, 4'd4,
            2, 1
        );

        // tCCD_L: WRITE followed by WRITE in the same bank group.
        check_boundary(
            DDR4_CMD_WRITE, 4'd0,
            DDR4_CMD_WRITE, 4'd1,
            4, 2
        );

        // tWTR_S: WRITE followed by READ in a different bank group.
        check_boundary(
            DDR4_CMD_WRITE, 4'd0,
            DDR4_CMD_READ, 4'd4,
            6, 3
        );

        // tWTR_L: WRITE followed by READ in the same bank group.
        check_boundary(
            DDR4_CMD_WRITE, 4'd0,
            DDR4_CMD_READ, 4'd1,
            8, 4
        );

        // tWR: WRITE followed by PRE to the same bank.
        check_boundary(
            DDR4_CMD_WRITE, 4'd0,
            DDR4_CMD_PRE, 4'd0,
            5, 5
        );

        $display("========================================");
        $display("ALL COLUMN TIMING TESTS PASSED");
        $display("========================================");
        $finish;
    end

endmodule
