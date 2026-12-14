`timescale 1ns/1ps

module ddr4_multi_bank_v03_tb;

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

                DDR4_CMD_PRE:
                    $display("PRE  bank=%0d", cmd_bank);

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
        cmd_ready  = 0;

        for (i = 0; i < BANK_COUNT; i = i + 1) begin
            act_count[i] = 0;
            read_count[i] = 0;
        end

        $display("----------------------------------------");
        $display("DDR4 V03 MULTI-BANK TEST");
        $display("----------------------------------------");

        // Reset.
        repeat (4) @(posedge clk);
        @(negedge clk);
        rst_n = 1'b1;

        // Submit requests to two different banks while
        // the shared command interface is backpressured.
        $display("Submitting request to bank 0...");
        send_request(3'd0, 16'h1001, 10'h012);

        $display("Submitting request to bank 1...");
        send_request(3'd1, 16'h2002, 10'h034);

        // Wait for a command to appear.
        timeout = 0;
        while (!cmd_valid && timeout < 30) begin
            @(negedge clk);
            timeout = timeout + 1;
        end

        if (!cmd_valid)
            $fatal(1, "FAIL: No command appeared under backpressure");

        // Capture the stalled command.
        held_bank   = cmd_bank;
        held_type   = cmd_type;
        held_row    = cmd_row;
        held_column = cmd_column;

        $display("Backpressure test: holding bank %0d command %0d",
                 held_bank, held_type);

        // Verify command stability for three clock cycles.
        repeat (3) begin
            @(posedge clk);
            #1;

            if (!cmd_valid ||
                cmd_bank !== held_bank ||
                cmd_type !== held_type ||
                cmd_row !== held_row ||
                cmd_column !== held_column)
                $fatal(1, "FAIL: Command changed during backpressure");
        end

        $display("PASS: Command stable during backpressure");

        // Allow commands to be accepted.
        @(negedge clk);
        cmd_ready = 1'b1;

        // Wait for ACT and READ commands from both banks.
        timeout = 0;
        while ((act_count[0] < 1 ||
                act_count[1] < 1 ||
                read_count[0] < 1 ||
                read_count[1] < 1) &&
                timeout < 100) begin
            @(negedge clk);
            timeout = timeout + 1;
        end

        if (act_count[0] < 1 || act_count[1] < 1)
            $fatal(1, "FAIL: Missing ACT command");

        if (read_count[0] < 1 || read_count[1] < 1)
            $fatal(1, "FAIL: Missing READ command");

        // Wait for both bank schedulers to become idle.
        timeout = 0;
        while (busy && timeout < 30) begin
            @(negedge clk);
            timeout = timeout + 1;
        end

        if (busy)
            $fatal(1, "FAIL: Controller did not become idle");

        if (!bank_open_status[0] || !bank_open_status[1])
            $fatal(1, "FAIL: Expected banks 0 and 1 to remain open");

        if (error)
            $fatal(1, "FAIL: Controller reported an error");

        $display("----------------------------------------");
        $display("PASS: V03 MULTI-BANK TEST");
        $display("Bank 0: ACT=%0d READ=%0d",
                 act_count[0], read_count[0]);
        $display("Bank 1: ACT=%0d READ=%0d",
                 act_count[1], read_count[1]);
        $display("Bank open status = %b", bank_open_status);
        $display("----------------------------------------");

        $finish;
    end

    initial begin
        #5000;
        $fatal(1, "FAIL: Global simulation timeout");
    end

endmodule
