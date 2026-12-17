`timescale 1ns/1ps

module ddr4_controller_phy_adapter_tb;

    import ddr4_pkg::*;

    logic clk = 0;
    logic rst_n = 0;

    logic cmd_valid = 0;
    logic cmd_ready;
    ddr4_cmd_t cmd_type = DDR4_CMD_NOP;
    logic [3:0] cmd_bank = 0;
    logic [15:0] cmd_row = 0;
    logic [9:0] cmd_column = 0;
    logic [1:0] cmd_mr_index = 0;
    logic [15:0] cmd_mr_value = 0;

    logic phy_cmd_valid;
    logic phy_cmd_ready = 0;
    logic [3:0] phy_cmd_opcode;
    logic phy_cmd_rank;
    logic [1:0] phy_cmd_bg;
    logic [1:0] phy_cmd_ba;
    logic [16:0] phy_cmd_addr;
    logic [1:0] phy_cmd_mr_index;
    logic [15:0] phy_cmd_mr_value;
    logic cmd_error;

    integer checks = 0;

    always #5 clk = ~clk;

    ddr4_controller_phy_adapter #(
        .ROW_WIDTH(16),
        .COL_WIDTH(10),
        .BANK_ADDR_WIDTH(4)
    ) dut (
        .clk(clk),
        .rst_n(rst_n),
        .cmd_valid(cmd_valid),
        .cmd_ready(cmd_ready),
        .cmd_type(cmd_type),
        .cmd_bank(cmd_bank),
        .cmd_row(cmd_row),
        .cmd_column(cmd_column),
        .cmd_mr_index(cmd_mr_index),
        .cmd_mr_value(cmd_mr_value),
        .phy_cmd_valid(phy_cmd_valid),
        .phy_cmd_ready(phy_cmd_ready),
        .phy_cmd_opcode(phy_cmd_opcode),
        .phy_cmd_rank(phy_cmd_rank),
        .phy_cmd_bg(phy_cmd_bg),
        .phy_cmd_ba(phy_cmd_ba),
        .phy_cmd_addr(phy_cmd_addr),
        .phy_cmd_mr_index(phy_cmd_mr_index),
        .phy_cmd_mr_value(phy_cmd_mr_value),
        .cmd_error(cmd_error)
    );

    task automatic check_output(
        input logic [3:0] expected_opcode,
        input logic [3:0] expected_bank,
        input logic [16:0] expected_addr,
        input logic [1:0] expected_mr_index,
        input logic [15:0] expected_mr_value
    );
        begin
            if (!phy_cmd_valid)
                $fatal(1, "Expected phy_cmd_valid");

            if (phy_cmd_opcode !== expected_opcode)
                $fatal(1, "Opcode mismatch: got %h expected %h",
                       phy_cmd_opcode, expected_opcode);

            if (phy_cmd_rank !== 1'b0)
                $fatal(1, "Rank mismatch");

            if (phy_cmd_bg !== (expected_bank >> 2))
                $fatal(1, "BG mismatch for bank %h", expected_bank);

            if (phy_cmd_ba !== expected_bank[1:0])
                $fatal(1, "BA mismatch for bank %h", expected_bank);

            if (phy_cmd_addr !== expected_addr)
                $fatal(1, "Address mismatch: got %h expected %h",
                       phy_cmd_addr, expected_addr);

            if (phy_cmd_mr_index !== expected_mr_index)
                $fatal(1, "MR index mismatch");

            if (phy_cmd_mr_value !== expected_mr_value)
                $fatal(1, "MR value mismatch");

            checks = checks + 1;
        end
    endtask

    task automatic issue_check(
        input ddr4_cmd_t typ,
        input logic [3:0] expected_opcode,
        input logic [3:0] bank,
        input logic [16:0] addr,
        input logic [1:0] mr_index,
        input logic [15:0] mr_value
    );
        begin
            @(negedge clk);
            phy_cmd_ready = 0;
            cmd_type = typ;
            cmd_bank = bank;
            cmd_row = addr[15:0];
            cmd_column = addr[9:0];
            cmd_mr_index = mr_index;
            cmd_mr_value = mr_value;
            cmd_valid = 1;

            #1;
            if (!cmd_ready)
                $fatal(1, "Adapter should be ready before command");

            @(posedge clk);
            #1;
            check_output(expected_opcode, bank, addr,
                         mr_index, mr_value);

            @(negedge clk);
            cmd_valid = 0;
            phy_cmd_ready = 1;

            @(posedge clk);
            #1;
            if (phy_cmd_valid)
                $fatal(1, "Command stage did not drain");

            @(negedge clk);
            phy_cmd_ready = 0;
        end
    endtask

    initial begin
        $display("Starting DDR4 controller-to-PHY adapter tests");

        repeat (2) @(posedge clk);
        #1;
        rst_n = 1;

        // NOP
        issue_check(DDR4_CMD_NOP, 4'h0, 4'h0,
                    17'h0, 2'h0, 16'h0);

        // ACT: row address and bank mapping
        issue_check(DDR4_CMD_ACT, 4'h1, 4'hB,
                    17'h01234, 2'h0, 16'h0);

        // READ: column address and bank mapping
        issue_check(DDR4_CMD_READ, 4'h2, 4'h4,
                    17'h002A5, 2'h0, 16'h0);

        // WRITE
        issue_check(DDR4_CMD_WRITE, 4'h3, 4'hF,
                    17'h00155, 2'h0, 16'h0);

        // PRE: single-bank precharge
        issue_check(DDR4_CMD_PRE, 4'h4, 4'h9,
                    17'h0, 2'h0, 16'h0);

        // REF
        issue_check(DDR4_CMD_REF, 4'h5, 4'h6,
                    17'h0, 2'h0, 16'h0);

        // MRS
        issue_check(DDR4_CMD_MRS, 4'h6, 4'h0,
                    17'h0, 2'h2, 16'h1234);

        // ZQCL
        issue_check(DDR4_CMD_ZQCL, 4'h7, 4'h0,
                    17'h0, 2'h0, 16'h0);

        // Unsupported command must be flagged when accepted.
        issue_check(DDR4_CMD_INVALID, 4'hF, 4'h0,
                    17'h0, 2'h0, 16'h0);

        #1;
        if (cmd_error !== 1'b1)
            $fatal(1, "Unsupported command did not set cmd_error");
        checks = checks + 1;

        // Sticky error must remain set.
        issue_check(DDR4_CMD_NOP, 4'h0, 4'h0,
                    17'h0, 2'h0, 16'h0);

        if (cmd_error !== 1'b1)
            $fatal(1, "cmd_error was not sticky");

        // Backpressure: hold first command, then replace it
        // on the same cycle that the PHY accepts it.
        @(negedge clk);
        phy_cmd_ready = 0;
        cmd_valid = 1;
        cmd_type = DDR4_CMD_ACT;
        cmd_bank = 4'h5;
        cmd_row = 16'h4567;

        @(posedge clk);
        #1;
        check_output(4'h1, 4'h5, 17'h04567, 2'h0, 16'h0);

        @(negedge clk);
        cmd_type = DDR4_CMD_READ;
        cmd_bank = 4'hA;
        cmd_column = 10'h155;

        #1;
        if (cmd_ready !== 1'b0)
            $fatal(1, "Expected backpressure while stage is full");

        if (phy_cmd_opcode !== 4'h1 ||
            phy_cmd_addr !== 17'h04567 ||
            phy_cmd_bg !== 2'h1 ||
            phy_cmd_ba !== 2'h1)
            $fatal(1, "Output changed while backpressured");

        checks = checks + 1;

        // Consume ACT and capture READ in the same clock.
        phy_cmd_ready = 1;
        @(posedge clk);
        #1;
        check_output(4'h2, 4'hA, 17'h00155, 2'h0, 16'h0);

        @(negedge clk);
        cmd_valid = 0;
        phy_cmd_ready = 1;
        @(posedge clk);
        #1;

        if (phy_cmd_valid)
            $fatal(1, "READ command did not drain");

        // Reset while a command is pending.
        @(negedge clk);
        phy_cmd_ready = 0;
        cmd_valid = 1;
        cmd_type = DDR4_CMD_WRITE;
        cmd_bank = 4'h3;
        cmd_column = 10'h222;

        @(posedge clk);
        #1;
        if (!phy_cmd_valid)
            $fatal(1, "Expected pending command before reset");

        @(negedge clk);
        rst_n = 0;
        cmd_valid = 0;

        @(posedge clk);
        #1;
        if (phy_cmd_valid !== 1'b0)
            $fatal(1, "Reset did not clear pending command");

        if (cmd_error !== 1'b0)
            $fatal(1, "Reset did not clear sticky cmd_error");

        checks = checks + 2;

        @(negedge clk);
        rst_n = 1;

        repeat (2) @(posedge clk);
        #1;

        $display("PASS: DDR4 adapter tests completed. Checks=%0d", checks);
        $finish;
    end

    initial begin
        #10000;
        $fatal(1, "Testbench timeout");
    end

endmodule
