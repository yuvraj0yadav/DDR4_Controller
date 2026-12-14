
`timescale 1ns/1ps

module ddr4_concurrent_bank_tb;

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
    logic [3:0] cmd_type;
    logic [2:0] cmd_bank;
    logic [15:0] cmd_row;
    logic [9:0] cmd_column;

    logic busy;
    logic error;

    integer act_count [0:7];
    integer read_count [0:7];
    integer write_count [0:7];

    integer act_order [0:3];
    integer act_order_count;

    integer i;
    integer cycle_count;

    always #5 clk = ~clk;

    ddr4_multi_bank_controller_v03 #(
        .ROW_WIDTH(16),
        .COL_WIDTH(10),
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
        .error(error)
    );

    task automatic submit_request(
        input logic [2:0] bank,
        input logic write,
        input logic [15:0] row,
        input logic [9:0] column
    );
    begin
        @(negedge clk);
        req_valid  = 1'b1;
        req_write  = write;
        req_bank   = bank;
        req_row    = row;
        req_column = column;
        #1;

        if (!req_ready)
            $fatal(1, "FAIL: Bank %0d was not ready", bank);

        @(posedge clk);
        #1;
        @(negedge clk);
        req_valid = 1'b0;
    end
    endtask

    always @(posedge clk) begin
        if (rst_n && cmd_valid && cmd_ready) begin
            case (cmd_type)
                ddr4_pkg::DDR4_CMD_ACT: begin
                    act_count[cmd_bank] <= act_count[cmd_bank] + 1;

                    if (act_order_count < 4) begin
                        act_order[act_order_count] = cmd_bank;
                        act_order_count = act_order_count + 1;
                    end
                end

                ddr4_pkg::DDR4_CMD_READ:
                    read_count[cmd_bank] <= read_count[cmd_bank] + 1;

                ddr4_pkg::DDR4_CMD_WRITE:
                    write_count[cmd_bank] <= write_count[cmd_bank] + 1;
            endcase
        end
    end

    initial begin
        req_valid = 0;
        req_write = 0;
        req_bank = 0;
        req_row = 0;
        req_column = 0;
        cmd_ready = 0;

        for (i = 0; i < 8; i = i + 1) begin
            act_count[i] = 0;
            read_count[i] = 0;
            write_count[i] = 0;
        end

        act_order_count = 0;
        for (i = 0; i < 4; i = i + 1)
            act_order[i] = -1;

        repeat (4) @(negedge clk);
        rst_n = 1;

        $display("----------------------------------------");
        $display("DDR4 V03 CONCURRENT BANK TEST");
        $display("----------------------------------------");

        $display("Submitting requests to banks 0, 1, 2 and 3");

        submit_request(0, 0, 16'h1000, 10'h010);
        submit_request(1, 0, 16'h2000, 10'h020);
        submit_request(2, 1, 16'h3000, 10'h030);
        submit_request(3, 1, 16'h4000, 10'h040);

        $display("All four requests accepted.");

        // Keep command interface stalled and check command stability.
        cycle_count = 0;
        while (!cmd_valid && cycle_count < 30) begin
            @(negedge clk);
            #1;
            cycle_count = cycle_count + 1;
        end

        if (!cmd_valid)
            $fatal(1, "FAIL: No command appeared");

        $display("Backpressure active: checking full command stability");

        begin
            reg [3:0]  held_type;
            reg [2:0]  held_bank;
            reg [15:0] held_row;
            reg [9:0]  held_column;

            held_type   = cmd_type;
            held_bank   = cmd_bank;
            held_row    = cmd_row;
            held_column = cmd_column;

            repeat (4) begin
                @(negedge clk);
                #1;

                if (!cmd_valid)
                    $fatal(1, "FAIL: cmd_valid dropped under backpressure");

                if (cmd_type !== held_type ||
                    cmd_bank !== held_bank ||
                    cmd_row !== held_row ||
                    cmd_column !== held_column)
                    $fatal(1, "FAIL: Command payload changed under backpressure");
            end
        end

        $display("PASS: Full command payload stable during backpressure");

        cmd_ready = 1;

        // Wait for all four banks to complete ACT and column commands.
        cycle_count = 0;
        while (((read_count[0] + write_count[0]) == 0 ||
                (read_count[1] + write_count[1]) == 0 ||
                (read_count[2] + write_count[2]) == 0 ||
                (read_count[3] + write_count[3]) == 0) &&
               cycle_count < 100) begin
            @(negedge clk);
            cycle_count = cycle_count + 1;
        end

        if (cycle_count >= 100)
            $fatal(1, "FAIL: Timeout waiting for bank commands");

        for (i = 0; i < 4; i = i + 1) begin
            if (act_count[i] != 1)
                $fatal(1, "FAIL: Bank %0d ACT count=%0d", i, act_count[i]);

            if (i < 2 && read_count[i] != 1)
                $fatal(1, "FAIL: Bank %0d READ count=%0d", i, read_count[i]);

            if (i >= 2 && write_count[i] != 1)
                $fatal(1, "FAIL: Bank %0d WRITE count=%0d", i, write_count[i]);
        end

        wait (!busy);
        #1;

        if (act_order_count != 4)
            $fatal(1, "FAIL: Expected 4 ACT commands, observed %0d",
                   act_order_count);

        for (i = 0; i < 4; i = i + 1) begin
            $display("ACT arbitration order[%0d] = bank %0d",
                     i, act_order[i]);

            if (act_order[i] != i)
                $fatal(1, "FAIL: Expected bank %0d at ACT position %0d",
                       i, i);
        end

        if (error)
            $fatal(1, "FAIL: Controller error asserted");

        $display("----------------------------------------");
        $display("PASS: V03 CONCURRENT BANK TEST");
        for (i = 0; i < 4; i = i + 1)
            $display("Bank %0d: ACT=%0d READ=%0d WRITE=%0d",
                     i, act_count[i], read_count[i], write_count[i]);
        $display("----------------------------------------");

        $finish;
    end

    initial begin
        #5000;
        $fatal(1, "FAIL: Global simulation timeout");
    end

endmodule

