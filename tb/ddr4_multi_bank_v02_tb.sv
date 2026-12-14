`timescale 1ns/1ps

module ddr4_multi_bank_v02_tb;

    import ddr4_pkg::*;

    logic clk = 0;
    logic rst_n = 0;

    logic req_valid = 0;
    logic req_ready;
    logic req_write = 0;

    logic [2:0] req_bank = 0;
    logic [15:0] req_row = 0;
    logic [9:0] req_column = 0;

    logic cmd_valid;
    logic cmd_ready = 1;
    ddr4_cmd_t cmd_type;

    logic [2:0] cmd_bank;
    logic [15:0] cmd_row;
    logic [9:0] cmd_column;

    logic busy;
    logic error;
    logic [7:0] bank_open_status;

    integer checks = 0;
    integer command_count = 0;
    integer timeout;

    ddr4_cmd_t observed_cmd [0:31];
    logic [2:0] observed_bank [0:31];

    always #5 clk = ~clk;

    ddr4_multi_bank_controller_v02 #(
        .BANK_COUNT(8),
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

    always @(posedge clk) begin
        if (rst_n && cmd_valid && cmd_ready) begin
            observed_cmd[command_count] = cmd_type;
            observed_bank[command_count] = cmd_bank;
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
        input logic [2:0] bank,
        input logic [15:0] row,
        input logic [9:0] column
    );
        begin
            @(negedge clk);

            req_write = write_request;
            req_bank = bank;
            req_row = row;
            req_column = column;
            req_valid = 1;

            timeout = 0;

            while (req_ready !== 1'b1 && timeout < 100) begin
                @(negedge clk);
                timeout = timeout + 1;
            end

            if (req_ready !== 1'b1)
                $fatal(1, "Request timeout");

            @(posedge clk);
            @(negedge clk);

            req_valid = 0;
        end
    endtask

    task automatic wait_commands(input integer target);
        begin
            timeout = 0;

            while (command_count < target && timeout < 100) begin
                @(negedge clk);
                timeout = timeout + 1;
            end

            if (command_count < target)
                $fatal(1, "Command timeout");
        end
    endtask

    integer b;

    initial begin

        $display("======================================");
        $display("DDR4 EIGHT-BANK CONTROLLER TEST");
        $display("======================================");

        repeat (3) @(negedge clk);
        rst_n = 1;

        @(negedge clk);

        check(bank_open_status == 8'b00000000,
              "Reset closes all eight banks");

        // Activate all eight banks independently.
        for (b = 0; b < 8; b = b + 1) begin

            send_request(
                1'b0,
                b[2:0],
                16'h1000 + b,
                10'h010 + b
            );

            wait_commands((b + 1) * 2);

            check(
                observed_cmd[(b * 2)] == DDR4_CMD_ACT &&
                observed_bank[(b * 2)] == b,
                $sformatf("Bank %0d receives ACT", b)
            );

            check(
                observed_cmd[(b * 2) + 1] == DDR4_CMD_READ &&
                observed_bank[(b * 2) + 1] == b,
                $sformatf("Bank %0d receives READ", b)
            );

            check(
                bank_open_status[b] == 1'b1,
                $sformatf("Bank %0d remains open", b)
            );

        end

        check(bank_open_status == 8'b11111111,
              "All eight banks are independently open");

        check(!error,
              "No controller or bank errors");

        check(!busy,
              "Controller returns to idle");

        $display("--------------------------------------");
        $display("TOTAL CHECKS: %0d", checks);
        $display("TOTAL COMMANDS: %0d", command_count);
        $display("DDR4 EIGHT-BANK TEST: PASS");
        $display("--------------------------------------");

        $finish;
    end

    initial begin
        #20000;
        $fatal(1, "Global simulation timeout");
    end

endmodule
