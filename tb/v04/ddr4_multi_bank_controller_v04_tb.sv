`timescale 1ns/1ps

module ddr4_multi_bank_controller_v04_tb;

    import ddr4_pkg::*;

    localparam integer BANK_COUNT = 8;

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
    logic [BANK_COUNT-1:0] bank_open_status;
    logic timing_allow;
    logic timing_error;

    integer accepted_acts = 0;
    integer accepted_reads = 0;
    integer timeout;
    integer blocked_bank;
    integer i;
    logic [15:0] blocked_row;

    always #5 clk = ~clk;

    ddr4_multi_bank_controller_v04 #(
        .ROW_WIDTH(16),
        .COL_WIDTH(10),
        .BANK_COUNT(BANK_COUNT),
        .BANK_ADDR_WIDTH(3),
        .TRCD_CYCLES(2),
        .TRP_CYCLES(2),
        .TRAS_CYCLES(4),
        .BANK_GROUP_COUNT(4),
        .BANK_GROUP_WIDTH(2),
        .TRRD_S_CYCLES(1),
        .TRRD_L_CYCLES(1),
        .TFAW_CYCLES(40),
        .TCCD_S_CYCLES(1),
        .TCCD_L_CYCLES(1),
        .TWTR_S_CYCLES(1),
        .TWTR_L_CYCLES(1),
        .TWR_CYCLES(1)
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
        .bank_open_status(bank_open_status),
        .timing_allow(timing_allow),
        .timing_error(timing_error)
    );

    // Count commands only when the V04 output handshake accepts them.
    always @(posedge clk) begin
        if (!rst_n) begin
            accepted_acts = 0;
            accepted_reads = 0;
        end else if (cmd_valid && cmd_ready) begin
            case (cmd_type)
                DDR4_CMD_ACT: begin
                    accepted_acts = accepted_acts + 1;
                    $display("Accepted ACT: bank=%0d", cmd_bank);
                end
                DDR4_CMD_READ: begin
                    accepted_reads = accepted_reads + 1;
                    $display("Accepted READ: bank=%0d", cmd_bank);
                end
                default: begin
                end
            endcase
        end
    end

    task automatic submit_read(input logic [2:0] bank);
        begin
            @(negedge clk);
            req_bank = bank;
            req_row = 16'h1000 + bank;
            req_column = 10'h020 + bank;
            req_write = 1'b0;
            req_valid = 1'b1;

            // Allow combinational request routing to settle after changing
            // req_bank and req_valid at the falling clock edge.
            #1;
            if (req_ready !== 1'b1)
                $fatal(1, "Request not ready for bank %0d", bank);

            @(posedge clk);
            #1;
            @(negedge clk);
            req_valid = 1'b0;
        end
    endtask

    initial begin
        $display("==============================================");
        $display("DDR4 V04 CONTROLLER tFAW INTEGRATION TEST");
        $display("==============================================");

        repeat (3) @(negedge clk);
        rst_n = 1'b1;

        // Queue five independent bank requests so the fifth ACT reaches
        // the integrated timing gate while the four-ACT window is active.
        for (i = 0; i < 5; i = i + 1)
            submit_read(i[2:0]);

        timeout = 0;
        while (accepted_acts < 4 && timeout < 200) begin
            @(negedge clk);
            timeout = timeout + 1;
        end

        if (accepted_acts != 4)
            $fatal(1, "Timed out before four ACT commands were accepted");

        // The next command should be held behind tFAW. The public command
        // valid must stay low, and the pending bank must remain closed.
        timeout = 0;
        while (!((cmd_type == DDR4_CMD_ACT) && !timing_allow) &&
               timeout < 200) begin
            @(negedge clk);
            timeout = timeout + 1;
        end

        if (!((cmd_type == DDR4_CMD_ACT) && !timing_allow))
            $fatal(1, "Fifth ACT was not observed blocked by timing");

        if (cmd_valid !== 1'b0)
            $fatal(1, "Blocked ACT was exposed as valid");

        blocked_bank = cmd_bank;
        blocked_row = cmd_row;

        if (bank_open_status[blocked_bank] !== 1'b0)
            $fatal(1, "Blocked bank opened before its ACT was accepted");

        // Check that arbitration keeps the blocked command stable.
        repeat (3) begin
            @(negedge clk);
            if (cmd_valid !== 1'b0 || timing_allow !== 1'b0 ||
                cmd_type !== DDR4_CMD_ACT || cmd_bank !== blocked_bank ||
                cmd_row !== blocked_row)
                $fatal(1, "Blocked ACT changed while waiting for tFAW");
        end

        // Wait for tFAW to expire and require the held ACT to be accepted.
        timeout = 0;
        while (cmd_valid !== 1'b1 && timeout < 100) begin
            @(negedge clk);
            timeout = timeout + 1;
        end

        if (cmd_valid !== 1'b1 || timing_allow !== 1'b1)
            $fatal(1, "Held ACT did not become valid after timing cleared");

        if (cmd_type !== DDR4_CMD_ACT || cmd_bank !== blocked_bank ||
            cmd_row !== blocked_row)
            $fatal(1, "Released command does not match the held ACT");

        @(posedge clk);
        @(negedge clk);

        timeout = 0;
        while ((accepted_acts < 5 || accepted_reads < 5 || busy) &&
               timeout < 200) begin
            @(negedge clk);
            timeout = timeout + 1;
        end

        if (accepted_acts != 5 || accepted_reads != 5)
            $fatal(1, "Unexpected command totals: ACT=%0d READ=%0d",
                   accepted_acts, accepted_reads);

        if (busy)
            $fatal(1, "Controller did not return to idle");

        if (error || timing_error)
            $fatal(1, "Controller reported an error");

        if (bank_open_status[4:0] !== 5'b11111)
            $fatal(1, "Expected all five requested banks to be open");

        $display("PASS: Fifth ACT blocked until tFAW allowed it");
        $display("PASS: Blocked ACT stayed stable and bank state did not update early");
        $display("PASS: All five requests completed without controller errors");
        $display("DDR4 V04 CONTROLLER INTEGRATION TEST: PASS");
        $finish;
    end

    initial begin
        #20000;
        $fatal(1, "Global simulation timeout");
    end

endmodule
