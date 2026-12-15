`timescale 1ns/1ps

module ddr4_global_timing_manager_turnaround_tb;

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
    integer timeout;

    always #5 clk = ~clk;

    ddr4_global_timing_manager #(
        .BANK_COUNT(16),
        .BANK_GROUP_COUNT(4),
        .BANK_ADDR_WIDTH(4),
        .BANK_GROUP_WIDTH(2),
        .TRRD_S_CYCLES(1),
        .TRRD_L_CYCLES(1),
        .TFAW_CYCLES(20),
        .TRC_CYCLES(8),
        .TRTP_CYCLES(3),
        .TCCD_S_CYCLES(2),
        .TCCD_L_CYCLES(4),
        .TWTR_S_CYCLES(2),
        .TWTR_L_CYCLES(4),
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

    task automatic reset_manager;
        begin
            @(negedge clk);
            rst_n = 1'b0;
            cmd_valid = 1'b0;
            cmd_type = DDR4_CMD_NOP;
            repeat (2) @(posedge clk);
            @(negedge clk);
            rst_n = 1'b1;
            @(negedge clk);
        end
    endtask

    task automatic accept_command(
        input ddr4_cmd_t command,
        input logic [3:0] bank
    );
        begin
            @(negedge clk);
            cmd_type = command;
            cmd_bank = bank;
            cmd_valid = 1'b1;
            #1;
            if (!cmd_accept)
                $fatal(1, "Expected immediate acceptance: cmd=%0d bank=%0d",
                       command, bank);
            @(posedge clk);
            #1;
            @(negedge clk);
            cmd_valid = 1'b0;
            cmd_type = DDR4_CMD_NOP;
        end
    endtask

    task automatic expect_timing_block_then_release(
        input ddr4_cmd_t command,
        input logic [3:0] bank,
        input string label_text
    );
        begin
            @(negedge clk);
            cmd_type = command;
            cmd_bank = bank;
            cmd_valid = 1'b1;
            #1;

            if (timing_allow)
                $fatal(1, "%s was not blocked", label_text);

            timeout = 0;
            while (!timing_allow && timeout < 20) begin
                @(negedge clk);
                #1;
                timeout = timeout + 1;
            end

            if (!timing_allow)
                $fatal(1, "%s remained blocked", label_text);

            if (!cmd_accept)
                $fatal(1, "%s was eligible but not accepted", label_text);

            @(posedge clk);
            #1;
            @(negedge clk);
            cmd_valid = 1'b0;
            cmd_type = DDR4_CMD_NOP;
            $display("PASS: %s blocked, then released", label_text);
        end
    endtask

    initial begin
        $display("==============================================");
        $display("DDR4 GLOBAL TIMING TURNAROUND TEST");
        $display("==============================================");

        // tCCD_L: consecutive column commands in the same bank group.
        reset_manager();
        accept_command(DDR4_CMD_READ, 4'd0);
        expect_timing_block_then_release(
            DDR4_CMD_READ, 4'd1, "tCCD_L same-group READ"
        );

        // tCCD_S: consecutive column commands across bank groups.
        reset_manager();
        accept_command(DDR4_CMD_READ, 4'd0);
        expect_timing_block_then_release(
            DDR4_CMD_READ, 4'd4, "tCCD_S cross-group READ"
        );

        // tWTR_L: READ after WRITE in the same bank group.
        reset_manager();
        accept_command(DDR4_CMD_WRITE, 4'd0);
        expect_timing_block_then_release(
            DDR4_CMD_READ, 4'd1, "tWTR_L same-group READ"
        );

        // tWTR_S: READ after WRITE across bank groups.
        reset_manager();
        accept_command(DDR4_CMD_WRITE, 4'd0);
        expect_timing_block_then_release(
            DDR4_CMD_READ, 4'd4, "tWTR_S cross-group READ"
        );

        // tWR: PRECHARGE to the writing bank must wait for write recovery.
        reset_manager();
        accept_command(DDR4_CMD_WRITE, 4'd0);
        expect_timing_block_then_release(
            DDR4_CMD_PRE, 4'd0, "tWR same-bank PRE"
        );

        // tRTP: PRECHARGE must also wait after a READ to the same bank.
        reset_manager();
        accept_command(DDR4_CMD_READ, 4'd0);
        expect_timing_block_then_release(
            DDR4_CMD_PRE, 4'd0, "tRTP same-bank PRE"
        );

        // tRC: a bank cannot be activated again too soon after ACT.
        reset_manager();
        accept_command(DDR4_CMD_ACT, 4'd0);
        expect_timing_block_then_release(
            DDR4_CMD_ACT, 4'd0, "tRC same-bank ACT"
        );

        if (timing_error)
            $fatal(1, "Timing manager reported an unexpected error");

        $display("ALL tCCD/tWTR/tWR/tRTP/tRC TESTS PASSED");
        $finish;
    end

    initial begin
        #20000;
        $fatal(1, "Global simulation timeout");
    end

endmodule
