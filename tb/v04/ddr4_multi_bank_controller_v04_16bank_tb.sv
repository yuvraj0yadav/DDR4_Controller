`timescale 1ns/1ps

module ddr4_multi_bank_controller_v04_16bank_tb;

    import ddr4_pkg::*;

    localparam integer BANK_COUNT = 16;
    localparam integer BANK_ADDR_WIDTH = 4;

    logic clk = 0;
    logic rst_n = 0;
    logic init_start = 0;

    logic [15:0] mr0_value = 16'h0100;
    logic [15:0] mr1_value = 16'h0020;
    logic [15:0] mr2_value = 16'h0008;
    logic [15:0] mr3_value = 16'h0001;

    logic req_valid = 0;
    logic req_ready;
    logic req_write = 0;
    logic [BANK_ADDR_WIDTH-1:0] req_bank = 0;
    logic [15:0] req_row = 16'h1234;
    logic [9:0] req_column = 10'h025;

    logic cmd_valid;
    logic cmd_ready = 1;
    ddr4_cmd_t cmd_type;
    logic [BANK_ADDR_WIDTH-1:0] cmd_bank;
    logic [15:0] cmd_row;
    logic [9:0] cmd_column;
    logic [1:0] cmd_mr_index;
    logic [15:0] cmd_mr_value;

    logic init_busy;
    logic init_done;
    logic busy;
    logic error;
    logic [BANK_COUNT-1:0] bank_open_status;
    logic refresh_busy;
    logic refresh_due;

    integer init_count = 0;
    integer timeout;
    integer act_count = 0;
    integer column_count = 0;
    integer checked_requests = 0;

    logic [3:0] expected_bank;
    logic expect_act;
    logic expect_column;

    logic [3:0] test_banks [0:7];

    always #5 clk = ~clk;

    ddr4_multi_bank_controller_v04_full #(
        .BANK_COUNT(BANK_COUNT),
        .BANK_ADDR_WIDTH(BANK_ADDR_WIDTH),
        .BANK_GROUP_COUNT(4),
        .BANK_GROUP_WIDTH(2),
        .TIMER_WIDTH(16),
        .TRCD_CYCLES(2),
        .TRP_CYCLES(2),
        .TRAS_CYCLES(4),
        .TREFI_CYCLES(60000),
        .TRFC_CYCLES(20),
        .TPOWERUP_CYCLES(3),
        .TMOD_CYCLES(2),
        .TZQINIT_CYCLES(4)
    ) dut (
        .clk(clk),
        .rst_n(rst_n),
        .init_start(init_start),
        .mr0_value(mr0_value),
        .mr1_value(mr1_value),
        .mr2_value(mr2_value),
        .mr3_value(mr3_value),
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
        .cmd_mr_index(cmd_mr_index),
        .cmd_mr_value(cmd_mr_value),
        .init_busy(init_busy),
        .init_done(init_done),
        .busy(busy),
        .error(error),
        .bank_open_status(bank_open_status),
        .refresh_busy(refresh_busy),
        .refresh_due(refresh_due)
    );

    always @(posedge clk) begin
        if (rst_n && cmd_valid && cmd_ready) begin
            if (!init_done) begin
                init_count = init_count + 1;
            end else begin
                if (cmd_type == DDR4_CMD_ACT) begin
                    if (!expect_act)
                        $fatal(1, "Unexpected ACT for bank %0d", cmd_bank);
                    if (cmd_bank !== expected_bank)
                        $fatal(1, "ACT bank mismatch: expected %0d got %0d",
                               expected_bank, cmd_bank);
                    if (cmd_row !== req_row)
                        $fatal(1, "ACT row mismatch");
                    expect_act = 0;
                    act_count = act_count + 1;
                end else if (cmd_type == DDR4_CMD_READ ||
                             cmd_type == DDR4_CMD_WRITE) begin
                    if (!expect_column)
                        $fatal(1, "Unexpected column command");
                    if (cmd_bank !== expected_bank)
                        $fatal(1, "Column bank mismatch: expected %0d got %0d",
                               expected_bank, cmd_bank);
                    if (cmd_column !== req_column)
                        $fatal(1, "Column address mismatch");
                    if ((req_write && cmd_type != DDR4_CMD_WRITE) ||
                        (!req_write && cmd_type != DDR4_CMD_READ))
                        $fatal(1, "Incorrect READ/WRITE command type");
                    expect_column = 0;
                    column_count = column_count + 1;
                end
            end
        end
    end

    task automatic issue_request(input logic [3:0] bank);
        integer local_timeout;
        begin
            expected_bank = bank;
            req_bank = bank;
            req_write = 0;
            req_row = 16'h1200 | bank;
            req_column = 10'h020 | bank;
            expect_act = 1;
            expect_column = 1;

            local_timeout = 0;
            while (!req_ready && local_timeout < 100) begin
                @(negedge clk);
                local_timeout = local_timeout + 1;
            end
            if (!req_ready)
                $fatal(1, "Request interface not ready for bank %0d", bank);

            @(negedge clk);
            req_valid = 1;
            @(negedge clk);
            req_valid = 0;

            local_timeout = 0;
            while ((expect_act || expect_column) &&
                   local_timeout < 100) begin
                @(negedge clk);
                local_timeout = local_timeout + 1;
            end

            if (expect_act || expect_column)
                $fatal(1, "Timeout waiting for commands for bank %0d", bank);

            if (error)
                $fatal(1, "Controller error after bank %0d request", bank);

            checked_requests = checked_requests + 1;
        end
    endtask

    initial begin
        test_banks[0] = 4'd0;
        test_banks[1] = 4'd3;
        test_banks[2] = 4'd4;
        test_banks[3] = 4'd7;
        test_banks[4] = 4'd8;
        test_banks[5] = 4'd11;
        test_banks[6] = 4'd12;
        test_banks[7] = 4'd15;

        expect_act = 0;
        expect_column = 0;

        $display("DDR4 V04 16-BANK FULL-TOP TEST");

        repeat (3) @(negedge clk);
        rst_n = 1;
        init_start = 1;
        @(negedge clk);
        init_start = 0;

        timeout = 0;
        while (!init_done && timeout < 100) begin
            @(negedge clk);
            timeout = timeout + 1;
        end

        if (!init_done || init_busy)
            $fatal(1, "Initialization failed in 16-bank configuration");
        if (init_count != 5)
            $fatal(1, "Expected five initialization commands, got %0d",
                   init_count);

        if (BANK_COUNT != 16 || BANK_ADDR_WIDTH != 4)
            $fatal(1, "Incorrect 16-bank test configuration");

        if (bank_open_status !== 16'b0)
            $fatal(1, "Unexpected open banks after initialization");

        $display("PASS: 16-bank initialization completed");

        for (integer i = 0; i < 8; i = i + 1)
            issue_request(test_banks[i]);

        if (act_count != 8 || column_count != 8 ||
            checked_requests != 8)
            $fatal(1, "Command totals incorrect: ACT=%0d COLUMN=%0d requests=%0d",
                   act_count, column_count, checked_requests);

        if (error)
            $fatal(1, "Controller error at end of 16-bank test");

        $display("PASS: Bank-group boundaries and bank 15 addressed correctly");
        $display("PASS: All ACT and column commands preserved bank addresses");
        $display("DDR4 V04 16-BANK FULL-TOP TEST: PASS");
        $finish;
    end

    initial begin
        #200000;
        $fatal(1, "Global simulation timeout");
    end

endmodule
