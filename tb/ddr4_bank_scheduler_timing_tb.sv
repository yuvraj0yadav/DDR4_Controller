`timescale 1ns/1ps

module ddr4_bank_scheduler_timing_tb;

    import ddr4_pkg::*;

    localparam integer TRCD = 2;
    localparam integer TRP  = 2;
    localparam integer TRAS = 4;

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

    integer cycle_count = 0;
    integer command_count = 0;
    integer checks = 0;

    ddr4_cmd_t observed [0:7];
    integer command_cycle [0:7];

    integer trcd_gap;
    integer tras_gap;
    integer trp_gap;
    integer timeout;

    always #5 clk = ~clk;

    ddr4_bank_scheduler #(
        .ROW_WIDTH(16),
        .COL_WIDTH(10),
        .TRCD_CYCLES(TRCD),
        .TRP_CYCLES(TRP),
        .TRAS_CYCLES(TRAS)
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

    // Record accepted commands.
    always @(posedge clk) begin
        if (!rst_n) begin
            cycle_count = 0;
        end else begin
            cycle_count = cycle_count + 1;

            if (cmd_valid && cmd_ready) begin
                if (command_count >= 8)
                    $fatal(1, "FAIL: Unexpected extra command");

                observed[command_count] = cmd_type;
                command_cycle[command_count] = cycle_count;

                $display("COMMAND: %0d CYCLE: %0d",
                         cmd_type, cycle_count);

                command_count = command_count + 1;
            end
        end
    end

    task automatic check(
        input logic condition,
        input string message
    );
        begin
            checks = checks + 1;
            if (condition !== 1'b1)
                $fatal(1, "FAIL: %s", message);
            else
                $display("PASS: %s", message);
        end
    endtask

    task automatic send_request(
        input logic write_request,
        input logic [15:0] row,
        input logic [9:0] column
    );
        integer wait_count;
        begin
            @(negedge clk);

            req_write = write_request;
            req_row = row;
            req_column = column;
            req_valid = 1;

            wait_count = 0;

            while (req_ready !== 1'b1 && wait_count < 100) begin
                @(negedge clk);
                wait_count = wait_count + 1;
            end

            if (req_ready !== 1'b1)
                $fatal(1, "FAIL: Request ready timeout");

            @(posedge clk);
            #1;

            @(negedge clk);
            req_valid = 0;
        end
    endtask

    task automatic wait_for_commands(input integer target);
        integer wait_count;
        begin
            wait_count = 0;

            while (command_count < target && wait_count < 150) begin
                @(negedge clk);
                wait_count = wait_count + 1;
            end

            if (command_count < target)
                $fatal(1, "FAIL: Command timeout");
        end
    endtask

    initial begin
        $display("======================================");
        $display("DDR4 V03 BANK SCHEDULER TIMING TEST");
        $display("tRCD=%0d tRAS=%0d tRP=%0d",
                 TRCD, TRAS, TRP);
        $display("======================================");

        repeat (3) @(negedge clk);
        rst_n = 1;

        // TEST 1: tRCD.
        send_request(0, 16'h1234, 10'h015);
        wait_for_commands(2);

        check(observed[0] == DDR4_CMD_ACT,
              "ACT issued for closed bank");

        check(observed[1] == DDR4_CMD_READ,
              "READ issued after activation");

        trcd_gap = command_cycle[1] - command_cycle[0];

        $display("Measured tRCD gap = %0d cycles", trcd_gap);

        check(trcd_gap >= TRCD,
              "ACT-to-READ meets minimum tRCD");

        // TEST 2: tRAS.
        send_request(1, 16'h5678, 10'h030);
        wait_for_commands(3);

        check(observed[2] == DDR4_CMD_PRE,
              "PRE issued for row conflict");

        tras_gap = command_cycle[2] - command_cycle[0];

        $display("Measured tRAS gap = %0d cycles", tras_gap);

        check(tras_gap >= TRAS,
              "ACT-to-PRE meets minimum tRAS");

        // TEST 3: tRP.
        wait_for_commands(5);

        check(observed[3] == DDR4_CMD_ACT,
              "ACT issued after precharge");

        trp_gap = command_cycle[3] - command_cycle[2];

        $display("Measured tRP gap = %0d cycles", trp_gap);

        check(trp_gap >= TRP,
              "PRE-to-ACT meets minimum tRP");

        check(observed[4] == DDR4_CMD_WRITE,
              "WRITE follows new activation");

        check(bank_open && active_row == 16'h5678,
              "Bank tracks newly activated row");

        check(!bank_error,
              "No bank protocol error");

        check(!scheduler_error,
              "No scheduler error");

        $display("--------------------------------------");
        $display("TOTAL CHECKS: %0d", checks);
        $display("tRCD GAP: %0d cycles", trcd_gap);
        $display("tRAS GAP: %0d cycles", tras_gap);
        $display("tRP GAP: %0d cycles", trp_gap);
        $display("--------------------------------------");
        $display("DDR4 V03 TIMING TEST: PASS");
        $display("--------------------------------------");

        $finish;
    end

    initial begin
        #10000;
        $fatal(1, "FAIL: Global simulation timeout");
    end

endmodule
