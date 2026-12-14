`timescale 1ns/1ps

module ddr4_scheduler_tb;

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
    logic cmd_ready = 1;
    ddr4_cmd_t cmd_type;
    logic [15:0] cmd_row;
    logic [9:0] cmd_column;

    logic busy;
    logic scheduler_error;

    integer command_count = 0;
    integer checks = 0;

    ddr4_cmd_t observed [0:15];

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

    // Record every accepted command.
    always @(posedge clk) begin
        if (rst_n && cmd_valid && cmd_ready) begin
            observed[command_count] = cmd_type;
            command_count = command_count + 1;
            $display("COMMAND: %0d at time %0t",
                     cmd_type, $time);
        end
    end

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

    task automatic send_request(
        input logic write_request,
        input logic [15:0] row,
        input logic [9:0] column
    );
        begin
            @(negedge clk);
            req_write  = write_request;
            req_row    = row;
            req_column = column;
            req_valid  = 1'b1;

            while (req_ready !== 1'b1)
                @(negedge clk);

            @(posedge clk);
            @(negedge clk);
            req_valid = 1'b0;
        end
    endtask

    task automatic wait_for_commands(input integer target);
        integer timeout;
        begin
            timeout = 0;
            while (command_count < target && timeout < 100) begin
                @(negedge clk);
                timeout = timeout + 1;
            end

            if (command_count < target) begin
                $display("FAIL: command timeout");
                $fatal(1);
            end
        end
    endtask

    initial begin
        $display("======================================");
        $display("DDR4 COMMAND SCHEDULER TEST");
        $display("======================================");

        repeat (3) @(negedge clk);
        rst_n = 1'b1;

        @(negedge clk);

        // Test 1: Closed bank -> ACT -> READ.
        send_request(1'b0, 16'h1234, 10'h015);
        wait_for_commands(2);

        check(observed[0] == DDR4_CMD_ACT,
              "First request activates closed bank");

        check(observed[1] == DDR4_CMD_READ,
              "READ follows activation");

        check(bank_open && active_row == 16'h1234,
              "Bank remains open on requested row");

        // Test 2: Same row -> WRITE without another ACT.
        send_request(1'b1, 16'h1234, 10'h020);
        wait_for_commands(3);

        check(observed[2] == DDR4_CMD_WRITE,
              "Same-row request issues WRITE");

        // Test 3: Different row -> PRE -> ACT -> WRITE.
        send_request(1'b1, 16'h5678, 10'h030);
        wait_for_commands(6);

        check(observed[3] == DDR4_CMD_PRE,
              "Row conflict issues PRE");

        check(observed[4] == DDR4_CMD_ACT,
              "New row is activated");

        check(observed[5] == DDR4_CMD_WRITE,
              "WRITE follows new activation");

        check(bank_open && active_row == 16'h5678,
              "Bank tracks new active row");

        check(!bank_error, "No illegal bank commands");
        check(!scheduler_error, "Scheduler has no error");

        $display("--------------------------------------");
        $display("TOTAL CHECKS: %0d", checks);
        $display("TOTAL COMMANDS: %0d", command_count);
        $display("DDR4 SCHEDULER TEST: PASS");
        $display("--------------------------------------");

        $finish;
    end

    initial begin
        #10000;
        $display("FAIL: Global simulation timeout");
        $fatal(1);
    end

endmodule
