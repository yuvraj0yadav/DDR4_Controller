`timescale 1ns/1ps

module ddr4_bank_scheduler_v04_timing_nominal_tb;

    import ddr4_pkg::*;

    logic clk = 0;
    logic rst_n = 0;

    logic req_valid = 0;
    logic req_ready;
    logic req_write = 0;
    logic [15:0] req_row = 16'h1234;
    logic [9:0] req_column = 10'h025;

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
    integer cycle_count = 0;
    integer accepted_cycle [0:3];
    ddr4_cmd_t observed [0:3];
    integer timeout = 0;

    always #5 clk = ~clk;

    ddr4_bank_scheduler_v04 #(
        .ROW_WIDTH(16),
        .COL_WIDTH(10),
        .TRCD_CYCLES(2),
        .TRP_CYCLES(2),
        .TRAS_CYCLES(2)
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
            cycle_count = 0;
        end else begin
            cycle_count = cycle_count + 1;

            if (cmd_valid && cmd_ready) begin
                if (command_count > 3)
                    $fatal(1, "Unexpected extra command");

                observed[command_count] = cmd_type;
                accepted_cycle[command_count] = cycle_count;
                command_count = command_count + 1;
            end
        end
    end

    initial begin
        $display("DDR4 V04 NOMINAL TIMING TEST");

        repeat (3) @(negedge clk);
        rst_n = 1;

        // First request opens row 0x1234.
        @(negedge clk);
        req_valid = 1;
        req_row = 16'h1234;

        if (!req_ready)
            $fatal(1, "Initial request was not ready");

        @(posedge clk);
        @(negedge clk);
        req_valid = 0;

        // Wait for ACT and READ.
        timeout = 0;
        while (command_count < 2 && timeout < 30) begin
            @(negedge clk);
            timeout = timeout + 1;
        end

        if (command_count < 2)
            $fatal(1, "Timed out waiting for initial ACT and READ");

        if (observed[0] != DDR4_CMD_ACT ||
            observed[1] != DDR4_CMD_READ)
            $fatal(1, "Initial command sequence was not ACT, READ");

        if (!bank_open || active_row != 16'h1234)
            $fatal(1, "Initial row did not open correctly");

        // Request a different row in the same bank.
        // This forces PRE followed by a new ACT.
        @(negedge clk);
        req_row = 16'h5678;
        req_column = 10'h030;
        req_valid = 1;

        if (!req_ready)
            $fatal(1, "Row-conflict request was not ready");

        @(posedge clk);
        @(negedge clk);
        req_valid = 0;

        // Wait for PRE and the second ACT.
        timeout = 0;
        while (command_count < 4 && timeout < 40) begin
            @(negedge clk);
            timeout = timeout + 1;
        end

        if (command_count < 4)
            $fatal(1, "Timed out waiting for PRE and second ACT");

        if (observed[2] != DDR4_CMD_PRE ||
            observed[3] != DDR4_CMD_ACT)
            $fatal(1, "Expected PRE followed by ACT");

        if ((accepted_cycle[1] - accepted_cycle[0]) != 2)
            $fatal(1,
                "tRCD violation: ACT-to-READ spacing was %0d cycles",
                accepted_cycle[1] - accepted_cycle[0]);

        if ((accepted_cycle[3] - accepted_cycle[2]) != 2)
            $fatal(1,
                "tRP violation: PRE-to-ACT spacing was %0d cycles",
                accepted_cycle[3] - accepted_cycle[2]);

        if (scheduler_error || bank_error)
            $fatal(1, "Unexpected scheduler or bank error");

        $display("PASS: ACT-to-READ spacing = %0d clock cycle(s)",
                 accepted_cycle[1] - accepted_cycle[0]);
        $display("PASS: PRE-to-ACT spacing = %0d clock cycle(s)",
                 accepted_cycle[3] - accepted_cycle[2]);
        $display("DDR4 V04 NOMINAL TIMING TEST: PASS");

        $finish;
    end

    initial begin
        #5000;
        $fatal(1, "Global simulation timeout");
    end

endmodule
