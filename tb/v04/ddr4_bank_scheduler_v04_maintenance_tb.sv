`timescale 1ns/1ps

module ddr4_bank_scheduler_v04_maintenance_tb;

    import ddr4_pkg::*;

    logic clk = 0;
    logic rst_n = 0;
    logic req_valid = 0;
    logic req_ready;
    logic req_write = 0;
    logic [15:0] req_row = 0;
    logic [9:0] req_column = 0;
    logic maintenance_precharge = 0;
    logic bank_open;
    logic [15:0] active_row;
    logic cmd_valid;
    logic cmd_ready = 1;
    ddr4_cmd_t cmd_type;
    logic [15:0] cmd_row;
    logic [9:0] cmd_column;
    logic busy;
    logic scheduler_error;
    logic bank_error;
    integer command_count = 0;
    integer timeout;
    ddr4_cmd_t observed [0:2];

    always #5 clk = ~clk;

    ddr4_bank_scheduler_v04 #(
        .ROW_WIDTH(16),
        .COL_WIDTH(10),
        .TRCD_CYCLES(2),
        .TRP_CYCLES(2),
        .TRAS_CYCLES(8)
    ) scheduler (
        .clk(clk),
        .rst_n(rst_n),
        .req_valid(req_valid),
        .req_ready(req_ready),
        .req_write(req_write),
        .req_row(req_row),
        .req_column(req_column),
        .maintenance_precharge(maintenance_precharge),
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

    ddr4_bank_state #(.ROW_WIDTH(16)) bank (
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

    always @(posedge clk) begin
        if (!rst_n) begin
            command_count = 0;
        end else if (cmd_valid && cmd_ready) begin
            if (command_count > 2)
                $fatal(1, "Unexpected extra command");
            observed[command_count] = cmd_type;
            command_count = command_count + 1;
        end
    end

    initial begin
        $display("==============================================");
        $display("DDR4 V04 BANK MAINTENANCE PRECHARGE TEST");
        $display("==============================================");

        repeat (3) @(negedge clk);
        rst_n = 1'b1;

        @(negedge clk);
        req_row = 16'h1234;
        req_column = 10'h025;
        req_valid = 1'b1;
        #1;
        if (!req_ready)
            $fatal(1, "Initial request was not ready");
        @(posedge clk);
        #1;
        @(negedge clk);
        req_valid = 1'b0;

        timeout = 0;
        while (command_count < 2 && timeout < 100) begin
            @(negedge clk);
            timeout = timeout + 1;
        end
        if (command_count != 2)
            $fatal(1, "Timed out waiting for ACT and READ");
        if (observed[0] != DDR4_CMD_ACT || observed[1] != DDR4_CMD_READ)
            $fatal(1, "Initial request did not issue ACT then READ");

        // The maintenance request waits for tRAS, issues PRE, then waits tRP.
        maintenance_precharge = 1'b1;
        #1;
        if (req_ready)
            $fatal(1, "New host request accepted during maintenance");

        timeout = 0;
        while (command_count < 3 && timeout < 100) begin
            @(negedge clk);
            timeout = timeout + 1;
        end
        if (command_count != 3 || observed[2] != DDR4_CMD_PRE)
            $fatal(1, "Maintenance did not issue PRE");

        timeout = 0;
        while (busy && timeout < 100) begin
            @(negedge clk);
            timeout = timeout + 1;
        end
        if (busy || bank_open)
            $fatal(1, "Bank did not close and return idle after tRP");
        if (scheduler_error || bank_error)
            $fatal(1, "Unexpected scheduler or bank error");

        maintenance_precharge = 1'b0;
        #1;
        if (!req_ready)
            $fatal(1, "Scheduler did not resume host requests");

        $display("PASS: Maintenance waits for tRAS, then issues PRE");
        $display("PASS: Bank closes after tRP and host requests resume");
        $display("DDR4 V04 BANK MAINTENANCE TEST: PASS");
        $finish;
    end

    initial begin
        #10000;
        $fatal(1, "Global simulation timeout");
    end

endmodule
