
`timescale 1ns/1ps

module ddr4_phy_cmd_stage_tb;

    logic clk = 0;
    logic rst_n = 0;

    logic cmd_valid;
    logic cmd_ready;
    logic [3:0] cmd_opcode;
    logic cmd_rank;
    logic [1:0] cmd_bg, cmd_ba;
    logic [16:0] cmd_addr;
    logic [1:0] cmd_mr_index;
    logic [15:0] cmd_mr_value;

    logic phy_cmd_valid;
    logic phy_cmd_ready;
    logic [3:0] phy_cmd_opcode;
    logic phy_cmd_rank;
    logic [1:0] phy_cmd_bg, phy_cmd_ba;
    logic [16:0] phy_cmd_addr;
    logic [1:0] phy_cmd_mr_index;
    logic [15:0] phy_cmd_mr_value;

    integer errors = 0;

    always #5 clk = ~clk;

    ddr4_phy_cmd_stage dut (.*);

    task automatic check(input logic condition, input string message);
        if (condition !== 1'b1) begin
            $display("FAIL: %s", message);
            errors = errors + 1;
        end else begin
            $display("PASS: %s", message);
        end
    endtask

    initial begin
        cmd_valid = 0;
        phy_cmd_ready = 0;
        cmd_opcode = 0;
        cmd_rank = 0;
        cmd_bg = 0;
        cmd_ba = 0;
        cmd_addr = 0;
        cmd_mr_index = 0;
        cmd_mr_value = 0;

        // Reset
        repeat (2) @(negedge clk);
        rst_n = 1;
        @(negedge clk);

        check(phy_cmd_valid == 0, "Reset clears valid");
        check(cmd_ready == 1, "Empty stage is ready");

        // Accept ACT
        cmd_valid = 1;
        cmd_opcode = 4'd1;
        cmd_rank = 0;
        cmd_bg = 2'd2;
        cmd_ba = 2'd1;
        cmd_addr = 17'h1234;

        @(posedge clk);
        #1;
        cmd_valid = 0;

        check(phy_cmd_valid == 1, "ACT command accepted");
        check(phy_cmd_opcode == 4'd1, "ACT opcode preserved");
        check(phy_cmd_bg == 2'd2, "Bank group preserved");
        check(phy_cmd_ba == 2'd1, "Bank address preserved");
        check(phy_cmd_addr == 17'h1234, "Address preserved");

        // Backpressure: command must remain stable
        repeat (3) begin
            @(negedge clk);
            check(phy_cmd_valid == 1, "Command remains valid under backpressure");
            check(phy_cmd_opcode == 4'd1, "Command opcode remains stable");
            check(phy_cmd_addr == 17'h1234, "Command address remains stable");
        end

        // Consume ACT and replace with READ on same edge
        cmd_valid = 1;
        cmd_opcode = 4'd2;
        cmd_addr = 17'h0055;
        phy_cmd_ready = 1;

        @(posedge clk);
        #1;
        cmd_valid = 0;
        phy_cmd_ready = 0;

        check(phy_cmd_valid == 1, "Replacement command remains valid");
        check(phy_cmd_opcode == 4'd2, "READ replaces consumed ACT");
        check(phy_cmd_addr == 17'h0055, "Replacement address preserved");

        // Consume final command
        @(negedge clk);
        phy_cmd_ready = 1;

        @(posedge clk);
        #1;
        phy_cmd_ready = 0;

        check(phy_cmd_valid == 0, "Stage becomes empty after consumption");

        if (errors == 0)
            $display("DDR4 PHY COMMAND STAGE TEST: PASS");
        else
            $fatal(1, "DDR4 PHY COMMAND STAGE TEST: FAIL (%0d errors)", errors);

        $finish;
    end

endmodule
