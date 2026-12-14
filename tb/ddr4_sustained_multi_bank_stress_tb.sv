`timescale 1ns/1ps

module ddr4_sustained_multi_bank_stress_tb;

    logic clk = 0;
    logic rst_n = 0;

    logic req_valid = 0;
    logic req_ready;
    logic req_write = 0;
    logic [2:0] req_bank = 0;
    logic [15:0] req_row = 0;
    logic [9:0] req_column = 0;

    logic cmd_valid;
    logic cmd_ready = 0;
    ddr4_pkg::ddr4_cmd_t cmd_type;
    logic [2:0] cmd_bank;
    logic [15:0] cmd_row;
    logic [9:0] cmd_column;

    logic busy;
    logic error;
    logic [7:0] bank_open_status;

    integer act_count = 0;
    integer read_count = 0;
    integer total_count = 0;
    integer timeout;
    integer i;

    logic [2:0] held_bank;
    ddr4_pkg::ddr4_cmd_t held_type;
    logic [15:0] held_row;
    logic [9:0] held_column;

    always #5 clk = ~clk;

    ddr4_multi_bank_controller_v03 #(
        .BANK_COUNT(8),
        .BANK_ADDR_WIDTH(3),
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

    // Count commands accepted by the shared interface.
    always @(posedge clk) begin
        if (rst_n && cmd_valid && cmd_ready) begin
            total_count = total_count + 1;

            if (cmd_type == ddr4_pkg::DDR4_CMD_ACT) begin
                act_count = act_count + 1;
                $display("ACT accepted: bank=%0d", cmd_bank);
            end

            if (cmd_type == ddr4_pkg::DDR4_CMD_READ) begin
                read_count = read_count + 1;
                $display("READ accepted: bank=%0d", cmd_bank);
            end
        end
    end

    // Submit one request to a selected bank.
    task automatic submit_request(input logic [2:0] bank);
    begin
        @(negedge clk);

        req_valid = 1;
        req_write = 0;
        req_bank = bank;
        req_row = 16'h2000 + bank;
        req_column = 10'h020 + bank;

        #1;

        if (!req_ready)
            $fatal(1, "FAIL: Bank %0d did not accept request", bank);

        @(posedge clk);
        #1;
        req_valid = 0;

        $display("Request accepted: bank=%0d", bank);
    end
    endtask

    initial begin
        $display("----------------------------------------");
        $display("DDR4 V03 SUSTAINED MULTI-BANK STRESS TEST");
        $display("----------------------------------------");

        repeat (3) @(posedge clk);
        @(negedge clk);
        rst_n = 1;

        // Phase 1: Submit requests to all eight banks
        // while the shared command interface is stalled.

        $display("\nPHASE 1: Back-to-back bank requests");

        for (i = 0; i < 8; i = i + 1)
            submit_request(i);

        // Wait for the first pending command.
        timeout = 0;
        while (!cmd_valid && timeout < 20) begin
            @(negedge clk);
            timeout = timeout + 1;
        end

        if (!cmd_valid)
            $fatal(1, "FAIL: No command generated");

        // Phase 2: Verify arbitration lock and output stability.

        $display("\nPHASE 2: Command backpressure");

        held_bank = cmd_bank;
        held_type = cmd_type;
        held_row = cmd_row;
        held_column = cmd_column;

        repeat (4) begin
            @(posedge clk);
            #1;

            if (!cmd_valid ||
                cmd_bank !== held_bank ||
                cmd_type !== held_type ||
                cmd_row !== held_row ||
                cmd_column !== held_column)
                $fatal(1, "FAIL: Command changed during backpressure");
        end

        $display("PASS: Command remained stable for four stalled cycles");
        $display("PASS: Arbitration selection remained locked");

        // Phase 3: Release command backpressure.

        $display("\nPHASE 3: Release command interface");

        @(negedge clk);
        cmd_ready = 1;

        timeout = 0;

        while (total_count < 16 && timeout < 200) begin
            @(negedge clk);
            timeout = timeout + 1;

            if (error)
                $fatal(1, "FAIL: Controller reported an error");
        end

        if (total_count != 16)
            $fatal(1, "FAIL: Expected 16 commands, observed %0d",
                   total_count);

        // Allow final status updates.
        repeat (2) @(negedge clk);

        // Phase 4: Check command accounting.

        $display("\nPHASE 4: Command accounting");

        if (act_count != 8)
            $fatal(1, "FAIL: Expected 8 ACT commands, got %0d",
                   act_count);

        if (read_count != 8)
            $fatal(1, "FAIL: Expected 8 READ commands, got %0d",
                   read_count);

        if (bank_open_status !== 8'hFF)
            $fatal(1, "FAIL: Not all banks are open: %b",
                   bank_open_status);

        if (error)
            $fatal(1, "FAIL: Controller error detected");

        if (busy)
            $fatal(1, "FAIL: Controller remained busy");

        $display("PASS: Exactly 8 ACT commands");
        $display("PASS: Exactly 8 READ commands");
        $display("PASS: All eight banks are open");
        $display("PASS: No controller error");
        $display("PASS: Controller returned to idle");

        $display("\n----------------------------------------");
        $display("DDR4 V03 SUSTAINED MULTI-BANK TEST: PASS");
        $display("Total commands: %0d", total_count);
        $display("ACT commands:   %0d", act_count);
        $display("READ commands:  %0d", read_count);
        $display("----------------------------------------");

        $finish;
    end

    initial begin
        #10000;
        $fatal(1, "FAIL: Global simulation timeout");
    end

endmodule
