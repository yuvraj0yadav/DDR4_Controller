`timescale 1ns/1ps

module ddr4_global_timing_manager_tfaw_strict_tb;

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

    integer i;

    always #5 clk = ~clk;

    ddr4_global_timing_manager #(
        .BANK_COUNT(16),
        .BANK_GROUP_COUNT(4),
        .TRRD_S_CYCLES(1),
        .TRRD_L_CYCLES(1),
        .TFAW_CYCLES(20)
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

    task automatic send_act(input logic [3:0] bank);
        integer timeout;
        begin
            @(negedge clk);

            cmd_type = DDR4_CMD_ACT;
            cmd_bank = bank;
            cmd_valid = 1'b1;

            timeout = 0;

            // Wait for all timing constraints to permit ACT.
            #1;
            while (!cmd_accept && timeout < 30) begin
                @(negedge clk);
                #1;
                timeout = timeout + 1;
            end

            if (!cmd_accept)
                $fatal(1, "ACT timeout: bank=%0d", bank);

            // Accept ACT on the rising edge.
            @(posedge clk);
            #1;

            cmd_valid = 1'b0;

            $display(
                "ACT accepted: bank=%0d time=%0t count=%0d pointer=%0d",
                bank, $time, dut.faw_count, dut.faw_pointer
            );
        end
    endtask

    initial begin
        $display("====================================");
        $display("STRICT DDR4 tFAW BOUNDARY TEST");
        $display("====================================");

        repeat (2) @(posedge clk);
        @(negedge clk);
        rst_n = 1;

        // Four ACTs, one per bank group.
        send_act(4'd0);
        send_act(4'd4);
        send_act(4'd8);
        send_act(4'd12);

        if (dut.faw_count != 4 || dut.faw_pointer != 0)
            $fatal(1, "Four-ACT history setup failed");

        // Present fifth ACT and keep it pending.
        @(negedge clk);
        cmd_type = DDR4_CMD_ACT;
        cmd_bank = 4'd1;
        cmd_valid = 1;

        #1;
        if (cmd_accept)
            $fatal(1, "Fifth ACT accepted before tFAW boundary");

        $display("PASS: Fifth ACT initially blocked");

        // Check every age value below the tFAW threshold.
        while (dut.faw_age[dut.faw_pointer] < 19) begin
            @(negedge clk);
            #1;

            if (cmd_accept)
                $fatal(1, "Fifth ACT accepted before tFAW boundary");

            if (dut.rrd_s_timer != 0)
                $fatal(1, "tRRD_S unexpectedly blocks boundary test");
        end

        // At age 19, the fifth ACT must still be blocked.
        if (dut.faw_age[dut.faw_pointer] != 19)
            $fatal(1, "Unexpected oldest ACT age");

        if (cmd_accept)
            $fatal(1, "Fifth ACT accepted at age 19");

        $display("PASS: Fifth ACT blocked at age 19");

        // One more clock edge advances the oldest ACT age to 20.
        @(posedge clk);
        #1;

        if (dut.faw_age[dut.faw_pointer] != 20)
            $fatal(1, "Oldest ACT age did not reach 20");

        if (!timing_allow)
            $fatal(1, "Fifth ACT not eligible at age 20");

        if (!cmd_accept)
            $fatal(1, "Fifth ACT not ready for acceptance at age 20");

        $display("PASS: Fifth ACT eligible at age 20");

        // The handshake occurs on the next rising edge.
        @(posedge clk);
        #1;
        cmd_valid = 0;

        if (dut.faw_pointer != 1)
            $fatal(1, "FAW pointer did not advance after fifth ACT");

        $display("PASS: Fifth ACT accepted");
        $display("====================================");
        $display("STRICT tFAW TEST PASSED");
        $display("====================================");

        $finish;
    end

endmodule
