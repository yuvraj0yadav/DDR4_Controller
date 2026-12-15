`timescale 1ns/1ps

module ddr4_multi_bank_controller_v04_full_tb;

    import ddr4_pkg::*;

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
    logic [2:0] req_bank = 0;
    logic [15:0] req_row = 16'h1234;
    logic [9:0] req_column = 10'h025;
    logic cmd_valid;
    logic cmd_ready = 0;
    ddr4_cmd_t cmd_type;
    logic [2:0] cmd_bank;
    logic [15:0] cmd_row;
    logic [9:0] cmd_column;
    logic [1:0] cmd_mr_index;
    logic [15:0] cmd_mr_value;
    logic init_busy;
    logic init_done;
    logic busy;
    logic error;
    logic [7:0] bank_open_status;
    logic refresh_busy;
    logic refresh_due;
    integer init_count = 0;
    integer act_count = 0;
    integer read_count = 0;
    integer timeout;
    ddr4_cmd_t init_commands [0:4];
    logic [1:0] init_mr_indices [0:3];

    always #5 clk = ~clk;

    ddr4_multi_bank_controller_v04_full #(
        .BANK_COUNT(8),
        .BANK_ADDR_WIDTH(3),
        .TIMER_WIDTH(8),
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
                if (init_count > 4)
                    $fatal(1, "Unexpected extra initialization command");
                init_commands[init_count] = cmd_type;
                if (cmd_type == DDR4_CMD_MRS)
                    init_mr_indices[init_count] = cmd_mr_index;
                init_count = init_count + 1;
            end else begin
                if (cmd_type == DDR4_CMD_ACT)
                    act_count = act_count + 1;
                if (cmd_type == DDR4_CMD_READ)
                    read_count = read_count + 1;
            end
        end
    end

    initial begin
        $display("=================================================");
        $display("DDR4 V04 INITIALIZATION + HOST INTEGRATION TEST");
        $display("=================================================");

        repeat (3) @(negedge clk);

        // Verify externally visible reset state before initialization.
        if (cmd_valid !== 1'b0)
            $fatal(1, "Command interface active during reset");

        if (req_ready !== 1'b0)
            $fatal(1, "Host request interface ready during reset");

        if (init_done !== 1'b0 || init_busy !== 1'b0)
            $fatal(1, "Initialization status incorrect during reset");

        if (busy !== 1'b0 || error !== 1'b0)
            $fatal(1, "Busy or error asserted during reset");

        if (bank_open_status !== '0)
            $fatal(1, "Bank status not cleared during reset");

        if (refresh_busy !== 1'b0 || refresh_due !== 1'b0)
            $fatal(1, "Refresh status active during reset");

        $display("PASS: Full-top interfaces and status are reset");

        rst_n = 1'b1;
        init_start = 1'b1;
        req_valid = 1'b1;
        #1;
        if (req_ready)
            $fatal(1, "Host request accepted before initialization");

        @(negedge clk);
        init_start = 1'b0;

        timeout = 0;
        while (!cmd_valid && timeout < 30) begin
            @(negedge clk);
            timeout = timeout + 1;
        end
        if (!cmd_valid || cmd_type != DDR4_CMD_MRS || cmd_mr_index != 2'd2)
            $fatal(1, "Expected MRS2 first in the combined top");

        repeat (2) begin
            @(negedge clk);
            if (!cmd_valid || cmd_type != DDR4_CMD_MRS ||
                cmd_mr_index != 2'd2 || cmd_mr_value != mr2_value)
                $fatal(1, "Startup command changed under backpressure");
        end

        cmd_ready = 1'b1;
        timeout = 0;
        while (!init_done && timeout < 100) begin
            @(negedge clk);
            timeout = timeout + 1;
        end
        if (!init_done || init_busy || init_count != 5)
            $fatal(1, "Initialization did not complete its five commands");

        if (init_commands[0] != DDR4_CMD_MRS || init_mr_indices[0] != 2'd2 ||
            init_commands[1] != DDR4_CMD_MRS || init_mr_indices[1] != 2'd3 ||
            init_commands[2] != DDR4_CMD_MRS || init_mr_indices[2] != 2'd1 ||
            init_commands[3] != DDR4_CMD_MRS || init_mr_indices[3] != 2'd0 ||
            init_commands[4] != DDR4_CMD_ZQCL)
            $fatal(1, "Initialization command order was incorrect");

        timeout = 0;
        while (!req_ready && timeout < 20) begin
            @(negedge clk);
            timeout = timeout + 1;
        end
        if (!req_ready)
            $fatal(1, "Host interface did not open after initialization");
        @(posedge clk);
        #1;
        req_valid = 1'b0;

        timeout = 0;
        while ((act_count < 1 || read_count < 1) && timeout < 100) begin
            @(negedge clk);
            timeout = timeout + 1;
        end
        if (act_count != 1 || read_count != 1)
            $fatal(1, "Host request did not complete after initialization");
        if (error)
            $fatal(1, "Controller reported an error");

        $display("PASS: Host stayed blocked until initialization completed");
        $display("PASS: Startup commands were issued in the expected order");
        $display("PASS: Host request completed after initialization");
        $display("DDR4 V04 FULL TOP TEST: PASS");
        $finish;
    end

    initial begin
        #20000;
        $fatal(1, "Global simulation timeout");
    end

endmodule
