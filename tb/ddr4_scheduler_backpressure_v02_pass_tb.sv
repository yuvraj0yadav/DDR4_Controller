`timescale 1ns/1ps

module ddr4_scheduler_backpressure_tb;

    import ddr4_pkg::*;

    logic clk = 0;
    logic rst_n = 0;

    logic req_valid = 0;
    logic req_ready;
    logic req_write = 0;
    logic [15:0] req_row = 0;
    logic [9:0] req_column = 0;

    logic bank_open;
    logic [15:0] active_row;
    logic bank_error;

    logic cmd_valid;
    logic cmd_ready = 0;
    ddr4_cmd_t cmd_type;
    logic [15:0] cmd_row;
    logic [9:0] cmd_column;

    logic busy;
    logic scheduler_error;

    integer checks = 0;

    always #5 clk = ~clk;

    ddr4_command_scheduler #(
        .ROW_WIDTH(16),
        .COL_WIDTH(10),
        .TRCD_CYCLES(2),
        .TRP_CYCLES(2),
        .TRAS_CYCLES(4)
    ) scheduler (
        .clk(clk),
        .rst_n(rst_n),
        .req_valid(req_valid),
        .req_ready(req_ready),
        .req_write(req_write),
        .req_row(req_row),
        .req_column(req_column),
        .bank_open(bank_open),
        .active_row(active_row),
        .cmd_valid(cmd_valid),
        .cmd_ready(cmd_ready),
        .cmd_type(cmd_type),
        .cmd_row(cmd_row),
        .cmd_column(cmd_column),
        .busy(busy),
        .error(scheduler_error)
    );

    ddr4_bank_state #(
        .ROW_WIDTH(16)
    ) bank (
        .clk(clk),
        .rst_n(rst_n),
        .cmd_valid(cmd_valid),
        .cmd_ready(cmd_ready),
        .cmd_type(cmd_type),
        .cmd_row(cmd_row),
        .clear_error(1'b0),
        .bank_open(bank_open),
        .active_row(active_row),
        .error_sticky(bank_error)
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

    initial begin
        $display("======================================");
        $display("DDR4 SCHEDULER BACKPRESSURE TEST");
        $display("======================================");

        repeat (3) @(negedge clk);
        rst_n = 1'b1;

        // Submit a READ request to a closed bank.
        @(negedge clk);
        req_row = 16'h1234;
        req_column = 10'h015;
        req_write = 1'b0;
        req_valid = 1'b1;

        @(posedge clk);
        @(negedge clk);
        req_valid = 1'b0;

        // Keep downstream command interface stalled.
        cmd_ready = 1'b0;

        // Wait until ACT becomes valid.
        wait (cmd_valid === 1'b1);
        #1;

        check(cmd_type == DDR4_CMD_ACT,
              "ACT command appears for closed bank");

        check(cmd_row == 16'h1234,
              "ACT row address is correct");

        check(busy == 1'b1,
              "Scheduler remains busy while stalled");

        // Save command information.
        begin
            ddr4_cmd_t saved_type;
            logic [15:0] saved_row;
            logic [9:0] saved_column;

            saved_type = cmd_type;
            saved_row = cmd_row;
            saved_column = cmd_column;

            // Hold the interface stalled for three clock cycles.
            repeat (3) begin
                @(negedge clk);
                #1;

                check(cmd_valid == 1'b1,
                      "cmd_valid remains asserted during stall");

                check(cmd_type == saved_type,
                      "Command type remains stable");

                check(cmd_row == saved_row,
                      "Command row remains stable");

                check(cmd_column == saved_column,
                      "Command column remains stable");

                check(bank_open == 1'b0,
                      "Bank does not accept stalled ACT");
            end
        end

        // Release backpressure.
        @(negedge clk);
        cmd_ready = 1'b1;

        @(posedge clk);
        #1;

        check(bank_open == 1'b1,
              "Bank accepts ACT after ready");

        check(active_row == 16'h1234,
              "Bank records correct active row");

        check(!bank_error,
              "No bank protocol error");

        check(!scheduler_error,
              "No scheduler error");

        $display("--------------------------------------");
        $display("TOTAL CHECKS: %0d", checks);
        $display("DDR4 BACKPRESSURE TEST: PASS");
        $display("--------------------------------------");

        $finish;
    end

    initial begin
        #5000;
        $display("FAIL: Global simulation timeout");
        $fatal(1);
    end

endmodule
