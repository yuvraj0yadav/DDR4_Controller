`timescale 1ns/1ps

module ddr4_bank_state_tb;

    import ddr4_pkg::*;

    logic clk = 0;
    logic rst_n = 0;

    logic cmd_valid = 0;
    logic cmd_ready = 1;
    ddr4_cmd_t cmd_type = DDR4_CMD_NOP;
    logic [15:0] cmd_row = 0;

    logic clear_error = 0;

    logic bank_open;
    logic [15:0] active_row;
    logic error_sticky;

    integer checks = 0;

    always #5 clk = ~clk;

    ddr4_bank_state #(
        .ROW_WIDTH(16)
    ) dut (
        .clk(clk),
        .rst_n(rst_n),
        .cmd_valid(cmd_valid),
        .cmd_ready(cmd_ready),
        .cmd_type(cmd_type),
        .cmd_row(cmd_row),
        .clear_error(clear_error),
        .bank_open(bank_open),
        .active_row(active_row),
        .error_sticky(error_sticky)
    );

    task automatic check(
        input logic condition,
        input string message
    );
        begin
            checks = checks + 1;
            if (condition !== 1'b1) begin
                $display("FAIL: %s", message);
                $fatal(1);
            end else begin
                $display("PASS: %s", message);
            end
        end
    endtask

    task automatic issue_command(
        input ddr4_cmd_t command,
        input logic [15:0] row
    );
        begin
            @(negedge clk);
            cmd_type  = command;
            cmd_row   = row;
            cmd_valid = 1'b1;

            @(negedge clk);
            cmd_valid = 1'b0;
            cmd_type  = DDR4_CMD_NOP;
        end
    endtask

    initial begin
        $display("==================================");
        $display("DDR4 BANK STATE TEST");
        $display("==================================");

        repeat (2) @(negedge clk);
        rst_n = 1'b1;
        @(negedge clk);

        check(bank_open == 0, "Reset closes bank");
        check(error_sticky == 0, "Reset clears error");

        issue_command(DDR4_CMD_ACT, 16'h1234);
        check(bank_open == 1, "ACT opens bank");
        check(active_row == 16'h1234, "ACT stores active row");

        issue_command(DDR4_CMD_READ, 16'h1234);
        check(error_sticky == 0, "READ accepted on open bank");

        issue_command(DDR4_CMD_ACT, 16'h5678);
        check(error_sticky == 1, "ACT on open bank raises error");
        check(active_row == 16'h1234, "Illegal ACT preserves active row");

        @(negedge clk);
        clear_error = 1'b1;
        @(negedge clk);
        clear_error = 1'b0;
        check(error_sticky == 0, "Error clears");

        issue_command(DDR4_CMD_PRE, 16'h0000);
        check(bank_open == 0, "PRE closes bank");

        issue_command(DDR4_CMD_PRE, 16'h0000);
        check(error_sticky == 1, "PRE on closed bank raises error");

        $display("----------------------------------");
        $display("TOTAL CHECKS: %0d", checks);
        $display("DDR4 BANK STATE TEST: PASS");
        $display("----------------------------------");

        $finish;
    end

endmodule
