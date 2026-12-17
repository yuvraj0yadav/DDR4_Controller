`timescale 1ns/1ps

module ddr4_bank_scheduler_v04_backpressure_tb;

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
    logic cmd_ready = 0;
    ddr4_cmd_t cmd_type;
    logic [15:0] cmd_row;
    logic [9:0] cmd_column;

    logic busy;
    logic scheduler_error;
    logic bank_error;

    integer act_count = 0;
    integer read_count = 0;
    integer write_count = 0;
    integer pre_count = 0;
    integer timeout;

    always #5 clk = ~clk;

    ddr4_bank_scheduler_v04 #(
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

    always @(posedge clk) begin
        if (!rst_n) begin
            act_count = 0;
            read_count = 0;
            write_count = 0;
            pre_count = 0;
        end else if (cmd_valid && cmd_ready) begin
            case (cmd_type)
                DDR4_CMD_ACT:   act_count = act_count + 1;
                DDR4_CMD_READ:  read_count = read_count + 1;
                DDR4_CMD_WRITE: write_count = write_count + 1;
                DDR4_CMD_PRE:   pre_count = pre_count + 1;
                default: ;
            endcase
        end
    end

    initial begin
        $display("==============================================");
        $display("DDR4 V04 SCHEDULER BACKPRESSURE TEST");
        $display("==============================================");

        repeat (3) @(negedge clk);
        rst_n = 1;

        // Submit a READ request while command output is stalled.
        @(negedge clk);
        req_valid = 1;

        if (!req_ready)
            $fatal(1, "Initial host request was not ready");

        @(posedge clk);
        #1;
        @(negedge clk);
        req_valid = 0;

        // ACT must remain stable while the receiver is not ready.
        timeout = 0;
        while (!cmd_valid && timeout < 20) begin
            @(negedge clk);
            timeout = timeout + 1;
        end

        if (!cmd_valid || cmd_type != DDR4_CMD_ACT)
            $fatal(1, "ACT did not appear");

        repeat (3) begin
            @(negedge clk);
            if (!cmd_valid || cmd_type != DDR4_CMD_ACT ||
                cmd_row != 16'h1234)
                $fatal(1, "ACT changed while stalled");

            if (bank_open)
                $fatal(1, "Bank opened before ACT acceptance");

            if (act_count != 0)
                $fatal(1, "ACT counted before acceptance");
        end

        $display("PASS: ACT remains stable during backpressure");

        // Accept ACT.
        cmd_ready = 1;
        @(posedge clk);
        #1;

        if (!bank_open || active_row != 16'h1234)
            $fatal(1, "Bank state did not update after ACT acceptance");

        if (act_count != 1)
            $fatal(1, "ACT acceptance count incorrect");

        @(negedge clk);
        cmd_ready = 0;

        // Wait for READ and hold it under backpressure.
        timeout = 0;
        while (!cmd_valid && timeout < 20) begin
            @(negedge clk);
            timeout = timeout + 1;
        end

        if (!cmd_valid || cmd_type != DDR4_CMD_READ)
            $fatal(1, "READ did not appear");

        repeat (3) begin
            @(negedge clk);
            if (!cmd_valid || cmd_type != DDR4_CMD_READ ||
                cmd_row != 16'h1234 ||
                cmd_column != 10'h025)
                $fatal(1, "READ payload changed while stalled");

            if (!bank_open || active_row != 16'h1234)
                $fatal(1, "Bank state changed during READ stall");

            if (read_count != 0)
                $fatal(1, "READ counted before acceptance");
        end

        $display("PASS: READ and its address remain stable during backpressure");

        // Accept READ.
        cmd_ready = 1;
        @(posedge clk);
        #1;

        if (read_count != 1)
            $fatal(1, "READ acceptance count incorrect");

        if (!bank_open)
            $fatal(1, "READ unexpectedly closed the bank");

        @(negedge clk);
        cmd_ready = 0;

        // Submit a WRITE to the already-open row.
        req_write = 1;
        req_column = 10'h055;
        req_valid = 1;

        #1;
        if (!req_ready)
            $fatal(1, "WRITE request was not ready");

        @(posedge clk);
        #1;
        @(negedge clk);
        req_valid = 0;

        timeout = 0;
        while (!cmd_valid && timeout < 20) begin
            @(negedge clk);
            timeout = timeout + 1;
        end

        if (!cmd_valid || cmd_type != DDR4_CMD_WRITE)
            $fatal(1, "WRITE did not appear");

        repeat (3) begin
            @(negedge clk);
            if (!cmd_valid || cmd_type != DDR4_CMD_WRITE ||
                cmd_row != 16'h1234 ||
                cmd_column != 10'h055)
                $fatal(1, "WRITE payload changed while stalled");

            if (!bank_open || active_row != 16'h1234)
                $fatal(1, "Bank state changed during WRITE stall");

            if (write_count != 0)
                $fatal(1, "WRITE counted before acceptance");
        end

        $display("PASS: WRITE and its address remain stable during backpressure");

        cmd_ready = 1;
        @(posedge clk);
        #1;

        if (write_count != 1)
            $fatal(1, "WRITE acceptance count incorrect");

        if (!bank_open)
            $fatal(1, "WRITE unexpectedly closed the bank");

        @(negedge clk);
        cmd_ready = 0;
        maintenance_precharge = 1;

        // Maintenance PRE must also remain stable while stalled.
        timeout = 0;
        while (!cmd_valid && timeout < 30) begin
            @(negedge clk);
            timeout = timeout + 1;
        end

        if (!cmd_valid || cmd_type != DDR4_CMD_PRE)
            $fatal(1, "Maintenance PRE did not appear");

        repeat (3) begin
            @(negedge clk);
            if (!cmd_valid || cmd_type != DDR4_CMD_PRE)
                $fatal(1, "PRE changed while stalled");

            if (!bank_open || active_row != 16'h1234)
                $fatal(1, "Bank closed before PRE acceptance");

            if (pre_count != 0)
                $fatal(1, "PRE counted before acceptance");
        end

        $display("PASS: Maintenance PRE remains stable during backpressure");

        // Accept PRE.
        cmd_ready = 1;
        @(posedge clk);
        #1;

        if (bank_open)
            $fatal(1, "Bank did not close after PRE acceptance");

        if (pre_count != 1)
            $fatal(1, "PRE acceptance count incorrect");

        // Wait for tRP and scheduler return to IDLE.
        timeout = 0;
        while (busy && timeout < 20) begin
            @(negedge clk);
            timeout = timeout + 1;
        end

        if (busy)
            $fatal(1, "Scheduler did not return to IDLE after tRP");

        maintenance_precharge = 0;
        cmd_ready = 0;
        #1;

        if (!req_ready)
            $fatal(1, "Host request interface did not reopen");

        if (act_count != 1 || read_count != 1 ||
            write_count != 1 || pre_count != 1)
            $fatal(1, "Unexpected command acceptance counts");

        if (scheduler_error || bank_error)
            $fatal(1, "Unexpected scheduler or bank-state error");

        $display("PASS: Bank state changes only after accepted ACT/PRE");
        $display("PASS: No duplicate ACT, READ or PRE commands");
        $display("PASS: Scheduler returns to IDLE after maintenance");
        $display("DDR4 V04 SCHEDULER BACKPRESSURE TEST: PASS");

        $finish;
    end

    initial begin
        #10000;
        $fatal(1, "Global simulation timeout");
    end

endmodule
