`timescale 1ns/1ps

module ddr4_multi_bank_tb;

    import ddr4_pkg::*;

    logic clk = 0;
    logic rst_n = 0;

    logic req_valid = 0;
    logic req_ready;
    logic req_write = 0;
    logic [1:0] req_bank = 0;
    logic [15:0] req_row = 0;
    logic [9:0] req_column = 0;

    logic cmd_valid;
    logic cmd_ready = 1;
    ddr4_cmd_t cmd_type;
    logic [1:0] cmd_bank;
    logic [15:0] cmd_row;
    logic [9:0] cmd_column;

    logic busy;
    logic error;
    logic [3:0] bank_open_status;

    integer checks = 0;
    integer command_count = 0;

    ddr4_cmd_t observed_cmd [0:31];
    logic [1:0] observed_bank [0:31];
    logic [15:0] observed_row [0:31];

    always #5 clk = ~clk;

    ddr4_multi_bank_controller #(
        .ROW_WIDTH(16),
        .COL_WIDTH(10),
        .BANK_COUNT(4),
        .TRCD_CYCLES(2),
        .TRP_CYCLES(2),
        .TRAS_CYCLES(4)
    ) dut (
        .clk(clk),
        .rst_n(rst_n),

        .req_valid(req_valid),
        .req_ready(req_ready),
        .req_write(req_write),
        .req_bank(req_bank),
        .req_row(req_row),
        .req_column(req_column),

        .cmd_valid(cmd_valid),
        .cmd_ready(cmd_ready),
        .cmd_type(cmd_type),
        .cmd_bank(cmd_bank),
        .cmd_row(cmd_row),
        .cmd_column(cmd_column),

        .busy(busy),
        .error(error),
        .bank_open_status(bank_open_status)
    );

    // Record accepted commands.
    always @(posedge clk) begin
        if (rst_n && cmd_valid && cmd_ready) begin
            observed_cmd[command_count] = cmd_type;
            observed_bank[command_count] = cmd_bank;
            observed_row[command_count] = cmd_row;

            command_count = command_count + 1;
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
        input logic [1:0] bank,
        input logic [15:0] row,
        input logic [9:0] column
    );
        begin
            @(negedge clk);

            req_write  = write_request;
            req_bank   = bank;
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

            while (command_count < target && timeout < 200) begin
                @(negedge clk);
                timeout = timeout + 1;
            end

            if (command_count < target) begin
                $display("FAIL: Command timeout");
                $fatal(1);
            end
        end
    endtask

    initial begin

        $display("======================================");
        $display("DDR4 FOUR-BANK CONTROLLER TEST");
        $display("======================================");

        repeat (3) @(negedge clk);
        rst_n = 1'b1;
        @(negedge clk);

        // TEST 1: Reset state.
        check(bank_open_status == 4'b0000,
              "Reset closes all four banks");

        check(error == 0,
              "Reset clears controller errors");

        // TEST 2: Activate bank 0.
        send_request(0, 0, 16'h1001, 10'h010);
        wait_for_commands(2);

        check(observed_cmd[0] == DDR4_CMD_ACT &&
              observed_bank[0] == 0,
              "Bank 0 receives ACT");

        check(observed_cmd[1] == DDR4_CMD_READ &&
              observed_bank[1] == 0,
              "Bank 0 receives READ");

        check(bank_open_status[0],
              "Bank 0 remains open");

        // TEST 3: Activate bank 1.
        send_request(0, 1, 16'h2002, 10'h020);
        wait_for_commands(4);

        check(observed_cmd[2] == DDR4_CMD_ACT &&
              observed_bank[2] == 1,
              "Bank 1 receives ACT");

        check(observed_cmd[3] == DDR4_CMD_READ &&
              observed_bank[3] == 1,
              "Bank 1 receives READ");

        check(bank_open_status[1],
              "Bank 1 remains open");

        // TEST 4: Activate bank 2.
        send_request(0, 2, 16'h3003, 10'h030);
        wait_for_commands(6);

        check(observed_bank[4] == 2 &&
              observed_cmd[4] == DDR4_CMD_ACT,
              "Bank 2 receives ACT");

        check(observed_bank[5] == 2 &&
              observed_cmd[5] == DDR4_CMD_READ,
              "Bank 2 receives READ");

        // TEST 5: Activate bank 3.
        send_request(0, 3, 16'h4004, 10'h040);
        wait_for_commands(8);

        check(observed_bank[6] == 3 &&
              observed_cmd[6] == DDR4_CMD_ACT,
              "Bank 3 receives ACT");

        check(observed_bank[7] == 3 &&
              observed_cmd[7] == DDR4_CMD_READ,
              "Bank 3 receives READ");

        check(bank_open_status == 4'b1111,
              "All four banks are independently open");

        // TEST 6: Same-row WRITE to bank 2.
        send_request(1, 2, 16'h3003, 10'h055);
        wait_for_commands(9);

        check(observed_cmd[8] == DDR4_CMD_WRITE &&
              observed_bank[8] == 2,
              "Same-row WRITE routed to bank 2");

        // TEST 7: Bank 1 row conflict.
        send_request(1, 1, 16'h2222, 10'h066);
        wait_for_commands(12);

        check(observed_cmd[9] == DDR4_CMD_PRE &&
              observed_bank[9] == 1,
              "Bank 1 receives PRE");

        check(observed_cmd[10] == DDR4_CMD_ACT &&
              observed_bank[10] == 1,
              "Bank 1 receives new ACT");

        check(observed_cmd[11] == DDR4_CMD_WRITE &&
              observed_bank[11] == 1,
              "Bank 1 receives WRITE");

        check(bank_open_status == 4'b1111,
              "Other banks remain open after bank 1 row change");

        check(!error,
              "No controller or bank protocol errors");

        check(!busy,
              "Controller returns to idle");

        $display("--------------------------------------");
        $display("TOTAL CHECKS: %0d", checks);
        $display("TOTAL COMMANDS: %0d", command_count);
        $display("DDR4 FOUR-BANK TEST: PASS");
        $display("--------------------------------------");

        $finish;
    end

    initial begin
        #20000;
        $display("FAIL: Global simulation timeout");
        $fatal(1);
    end

endmodule
