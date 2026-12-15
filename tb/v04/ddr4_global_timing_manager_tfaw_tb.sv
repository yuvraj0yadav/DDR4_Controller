`timescale 1ns/1ps

module ddr4_global_timing_manager_tfaw_tb;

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

    integer cycles_waited;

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

    task automatic send_act(input logic [3:0] bank);
        integer timeout;
        begin
            @(negedge clk);
            cmd_type = DDR4_CMD_ACT;
            cmd_bank = bank;
            cmd_valid = 1;

            timeout = 0;

            while (!cmd_accept && timeout < 15) begin
                @(negedge clk);
                timeout = timeout + 1;
            end

            if (!cmd_accept)
                $fatal(1, "ACT timeout for bank %0d", bank);

            @(posedge clk);
            @(negedge clk);
            cmd_valid = 0;

            $display("ACT accepted: bank=%0d time=%0t",
                     bank, $time);
        end
    endtask

    initial begin
        $display("================================");
        $display("DDR4 tFAW VERIFICATION");
        $display("================================");

        repeat (2) @(posedge clk);
        @(negedge clk);
        rst_n = 1;

        // Four ACT commands, one per bank group.
        send_act(4'd0);
        send_act(4'd4);
        send_act(4'd8);
        send_act(4'd12);

        // Fifth ACT must initially be blocked.
        @(negedge clk);
        cmd_type = DDR4_CMD_ACT;
        cmd_bank = 4'd1;
        cmd_valid = 1;

        #1;
        if (cmd_accept)
            $fatal(1, "tFAW FAILED: Fifth ACT accepted too early");

        $display("PASS: Fifth ACT initially blocked");

        // Wait for the oldest ACT to leave the tFAW window.
        cycles_waited = 0;

        while (!timing_allow && cycles_waited < 12) begin
            @(negedge clk);
            #1;
            cycles_waited = cycles_waited + 1;
        end

        if (!timing_allow)
            $fatal(1, "tFAW FAILED: Fifth ACT remained blocked");

        if (!cmd_accept)
            $fatal(1, "Fifth ACT not accepted despite timing_allow");

        $display("PASS: Fifth ACT released after %0d cycles",
                 cycles_waited);

        @(posedge clk);
        $display("================================");
        $display("ALL tFAW TESTS PASSED");
        $display("================================");

        $finish;
    end

endmodule
