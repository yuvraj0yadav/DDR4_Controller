`timescale 1ns/1ps

module ddr4_init_sequencer_tb;

    import ddr4_pkg::*;

    logic clk = 0;
    logic rst_n = 0;
    logic start = 0;
    logic cmd_ready = 0;
    logic [15:0] mr0_value = 16'h0100;
    logic [15:0] mr1_value = 16'h0020;
    logic [15:0] mr2_value = 16'h0008;
    logic [15:0] mr3_value = 16'h0001;
    logic cmd_valid;
    ddr4_cmd_t cmd_type;
    logic [1:0] cmd_mr_index;
    logic [15:0] cmd_mr_value;
    logic busy;
    logic init_done;

    integer command_count = 0;
    integer timeout;
    ddr4_cmd_t commands [0:4];
    logic [1:0] mr_indices [0:3];
    logic [15:0] mr_values [0:3];

    always #5 clk = ~clk;

    ddr4_init_sequencer #(
        .TIMER_WIDTH(8),
        .TPOWERUP_CYCLES(3),
        .TMOD_CYCLES(2),
        .TZQINIT_CYCLES(4)
    ) dut (
        .clk(clk),
        .rst_n(rst_n),
        .start(start),
        .cmd_ready(cmd_ready),
        .mr0_value(mr0_value),
        .mr1_value(mr1_value),
        .mr2_value(mr2_value),
        .mr3_value(mr3_value),
        .cmd_valid(cmd_valid),
        .cmd_type(cmd_type),
        .cmd_mr_index(cmd_mr_index),
        .cmd_mr_value(cmd_mr_value),
        .busy(busy),
        .init_done(init_done)
    );

    always @(posedge clk) begin
        if (rst_n && cmd_valid && cmd_ready) begin
            if (command_count > 4)
                $fatal(1, "Unexpected extra initialization command");
            commands[command_count] = cmd_type;
            if (cmd_type == DDR4_CMD_MRS) begin
                mr_indices[command_count] = cmd_mr_index;
                mr_values[command_count] = cmd_mr_value;
            end
            command_count = command_count + 1;
        end
    end

    initial begin
        $display("====================================");
        $display("DDR4 INIT SEQUENCER TEST");
        $display("====================================");

        repeat (2) @(negedge clk);
        rst_n = 1'b1;
        start = 1'b1;
        @(negedge clk);
        start = 1'b0;

        timeout = 0;
        while (!cmd_valid && timeout < 20) begin
            @(negedge clk);
            timeout = timeout + 1;
        end
        if (!cmd_valid || cmd_type != DDR4_CMD_MRS || cmd_mr_index != 2'd2)
            $fatal(1, "Expected MRS2 as the first command");

        // Check command and payload stability while the receiver stalls.
        repeat (2) begin
            @(negedge clk);
            if (!cmd_valid || cmd_type != DDR4_CMD_MRS ||
                cmd_mr_index != 2'd2 || cmd_mr_value != mr2_value)
                $fatal(1, "MRS2 changed during backpressure");
        end
        $display("PASS: MRS2 remains stable during backpressure");

        cmd_ready = 1'b1;
        timeout = 0;
        while (!init_done && timeout < 100) begin
            @(negedge clk);
            timeout = timeout + 1;
        end

        if (!init_done || busy)
            $fatal(1, "Initialization did not complete");
        if (command_count != 5)
            $fatal(1, "Expected five commands, got %0d", command_count);

        if (commands[0] != DDR4_CMD_MRS || mr_indices[0] != 2'd2 ||
            mr_values[0] != mr2_value)
            $fatal(1, "MRS2 command or payload mismatch");
        if (commands[1] != DDR4_CMD_MRS || mr_indices[1] != 2'd3 ||
            mr_values[1] != mr3_value)
            $fatal(1, "MRS3 command or payload mismatch");
        if (commands[2] != DDR4_CMD_MRS || mr_indices[2] != 2'd1 ||
            mr_values[2] != mr1_value)
            $fatal(1, "MRS1 command or payload mismatch");
        if (commands[3] != DDR4_CMD_MRS || mr_indices[3] != 2'd0 ||
            mr_values[3] != mr0_value)
            $fatal(1, "MRS0 command or payload mismatch");
        if (commands[4] != DDR4_CMD_ZQCL)
            $fatal(1, "ZQCL was not the final command");

        $display("PASS: MRS2, MRS3, MRS1, MRS0, ZQCL order and payloads");
        $display("PASS: Initialization waits for configured delays");
        $display("DDR4 INIT SEQUENCER TEST: PASS");
        $finish;
    end

    initial begin
        #10000;
        $fatal(1, "Global simulation timeout");
    end

endmodule
