`timescale 1ns/1ps

module ddr4_bank_conflict_tb;

    import ddr4_pkg::*;

    localparam integer BANK_COUNT = 8;

    logic clk = 0;
    logic rst_n = 0;

    logic req_valid;
    logic req_ready;
    logic req_write;
    logic [2:0] req_bank;
    logic [15:0] req_row;
    logic [9:0] req_column;

    logic cmd_valid;
    logic cmd_ready;
    ddr4_cmd_t cmd_type;
    logic [2:0] cmd_bank;
    logic [15:0] cmd_row;
    logic [9:0] cmd_column;

    logic busy;
    logic error;
    logic [BANK_COUNT-1:0] bank_open_status;

    integer act_count [0:7];
    integer read_count [0:7];
    integer pre_count [0:7];
    integer i;
    integer timeout;

    logic [2:0] held_bank;
    ddr4_cmd_t held_type;
    logic [15:0] held_row;
    logic [9:0] held_column;

    always #5 clk = ~clk;

    ddr4_multi_bank_controller_v03 #(
        .ROW_WIDTH(16),
        .COL_WIDTH(10),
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

    // Count accepted commands.
    always @(posedge clk) begin
        if (rst_n && cmd_valid && cmd_ready) begin
            case (cmd_type)
                DDR4_CMD_ACT: begin
                    act_count[cmd_bank] <=
                        act_count[cmd_bank] + 1;
                    $display("ACT  bank=%0d row=%0d",
                             cmd_bank, cmd_row);
                end

                DDR4_CMD_READ: begin
                    read_count[cmd_bank] <=
                        read_count[cmd_bank] + 1;
                    $display("READ bank=%0d column=%0d",
                             cmd_bank, cmd_column);
                end

                DDR4_CMD_WRITE:
                    $display("WRITE bank=%0d column=%0d",
                             cmd_bank, cmd_column);

                DDR4_CMD_PRE: begin
                    pre_count[cmd_bank] <=
                        pre_count[cmd_bank] + 1;
                    $display("PRE bank=%0d", cmd_bank);
                end

                default:
                    $display("OTHER command=%0d bank=%0d",
                             cmd_type, cmd_bank);
            endcase
        end
    end

    // Submit one host request.
    task automatic send_request(
        input logic [2:0] bank,
        input logic [15:0] row,
        input logic [9:0] column
    );
        begin
            @(negedge clk);
            req_valid  = 1'b1;
            req_write  = 1'b0;
            req_bank   = bank;
            req_row    = row;
            req_column = column;
            #1; // Allow combinational request-ready logic to settle.

            $display("DEBUG: bank=%0d req_ready=%b time=%0t",
                     bank, req_ready, $time);

            while (!req_ready) begin
                @(negedge clk);
                #1;
                $display("DEBUG: waiting bank=%0d req_ready=%b time=%0t",
                         bank, req_ready, $time);
            end

            @(posedge clk);
            $display("DEBUG: request handshake bank=%0d time=%0t",
                     bank, $time);
            #1;
            @(negedge clk);
            req_valid = 1'b0;
        end
    endtask

    initial begin
        req_valid  = 0;
        req_write  = 0;
        req_bank   = 0;
        req_row    = 0;
        req_column = 0;
        cmd_ready  = 1;

        for (i = 0; i < BANK_COUNT; i = i + 1) begin
            act_count[i] = 0;
            read_count[i] = 0;
            pre_count[i] = 0;
        end

        $display("----------------------------------------");
        $display("DDR4 V03 BANK ROW-CONFLICT TEST");
        $display("----------------------------------------");

        repeat (4) @(posedge clk);
        @(negedge clk);
        rst_n = 1'b1;

        // First request: open row 0x1001 in bank 0.
        $display("Request 1: bank 0, row 0x1001");
        send_request(3'd0, 16'h1001, 10'h012);

        timeout = 0;
        while ((act_count[0] < 1 || read_count[0] < 1) &&
               timeout < 100) begin
            @(negedge clk);
            timeout = timeout + 1;
        end

        if (act_count[0] != 1 || read_count[0] != 1)
            $fatal(1, "FAIL: First row ACT/READ missing");

        timeout = 0;
        while (busy && timeout < 30) begin
            @(negedge clk);
            timeout = timeout + 1;
        end

        if (busy)
            $fatal(1, "FAIL: First request did not complete");

        if (!bank_open_status[0])
            $fatal(1, "FAIL: Bank 0 should remain open after first READ");

        // Second request: different row in the same bank.
        $display("Request 2: bank 0, row 0x1002 (row conflict)");
        send_request(3'd0, 16'h1002, 10'h025);

        timeout = 0;
        while ((pre_count[0] < 1 ||
                act_count[0] < 2 ||
                read_count[0] < 2) &&
               timeout < 150) begin
            @(negedge clk);
            timeout = timeout + 1;
        end

        if (pre_count[0] != 1)
            $fatal(1, "FAIL: Expected exactly one PRE command");

        if (act_count[0] != 2)
            $fatal(1, "FAIL: Expected exactly two ACT commands");

        if (read_count[0] != 2)
            $fatal(1, "FAIL: Expected exactly two READ commands");

        timeout = 0;
        while (busy && timeout < 30) begin
            @(negedge clk);
            timeout = timeout + 1;
        end

        if (busy)
            $fatal(1, "FAIL: Controller did not become idle");

        if (!bank_open_status[0])
            $fatal(1, "FAIL: Bank 0 should be open on the second row");

        if (error)
            $fatal(1, "FAIL: Controller reported an error");

        $display("----------------------------------------");
        $display("PASS: BANK ROW-CONFLICT TEST");
        $display("Bank 0: ACT=%0d PRE=%0d READ=%0d",
                 act_count[0], pre_count[0], read_count[0]);
        $display("Expected flow: ACT -> READ -> PRE -> ACT -> READ");
        $display("Bank open status = %b", bank_open_status);
        $display("----------------------------------------");
        $finish;
    end

    initial begin
        #5000;
        $fatal(1, "FAIL: Global simulation timeout");
    end

endmodule
