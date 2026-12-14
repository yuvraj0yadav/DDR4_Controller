`timescale 1ns/1ps

module ddr4_scheduler_timing_tb;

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

    ddr4_cmd_t observed [0:15];
    integer command_cycle [0:15];

    always #5 clk = ~clk;

    ddr4_command_scheduler #(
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

    // Record accepted commands and their clock cycles.
    always @(posedge clk) begin
        if (!rst_n) begin
            cycle_count = 0;
        end else begin
            cycle_count = cycle_count + 1;

            if (cmd_valid && cmd_ready) begin
                observed[command_count] = cmd_type;
                command_cycle[command_count] = cycle_count;

                $display(
                    "COMMAND: %0d CYCLE: %0d",
                    cmd_type, cycle_count
                );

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

            req_write = write_request;
            req_row = row;
            req_column = column;
            req_valid = 1'b1;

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

            if (command_count < target)
                $fatal(1, "FAIL: Command timeout");
        end
    endtask

    integer trcd_gap;
    integer tras_gap;
    integer trp_gap;

    initial begin

        $display("======================================");
        $display("DDR4 TIMING VERIFICATION TEST");
        $display("tRCD=%0d tRAS=%0d tRP=%0d",
                 TRCD, TRAS, TRP);
        $display("======================================");

        repeat (3) @(negedge clk);
        rst_n = 1'b1;

        // TEST 1: tRCD
        // Closed bank -> ACT -> READ.

        send_request(1'b0, 16'h1234, 10'h015);

        wait_for_commands(2);

        check(observed[0] == DDR4_CMD_ACT,
              "ACT issued for closed bank");

        check(observed[1] == DDR4_CMD_READ,
              "READ issued after activation");

        trcd_gap = command_cycle[1] - command_cycle[0];

        $display("Measured tRCD gap = %0d cycles", trcd_gap);

        check(trcd_gap >= TRCD,
              "ACT-to-READ meets minimum tRCD");

        // TEST 2: tRAS
        // Different row -> PRE.

        send_request(1'b1, 16'h5678, 10'h030);

        wait_for_commands(3);

        check(observed[2] == DDR4_CMD_PRE,
              "PRE issued for row conflict");

        tras_gap = command_cycle[2] - command_cycle[0];

        $display("Measured tRAS gap = %0d cycles", tras_gap);

        check(tras_gap >= TRAS,
              "ACT-to-PRE meets minimum tRAS");

        // TEST 3: tRP
        // PRE -> ACT.

        wait_for_commands(4);

        check(observed[3] == DDR4_CMD_ACT,
              "ACT issued after precharge");

        trp_gap = command_cycle[3] - command_cycle[2];

        $display("Measured tRP gap = %0d cycles", trp_gap);

        check(trp_gap >= TRP,
              "PRE-to-ACT meets minimum tRP");

        // TEST 4: Final WRITE and error checks.

        wait_for_commands(5);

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
        $display("DDR4 TIMING TEST: PASS");
        $display("--------------------------------------");

        $finish;
    end

    initial begin
        #10000;
        $fatal(1, "FAIL: Global simulation timeout");
    end

endmodule
