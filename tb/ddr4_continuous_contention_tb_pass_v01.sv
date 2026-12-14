
`timescale 1ns/1ps

module ddr4_continuous_contention_tb;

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
    logic [7:0] bank_open_status;

    integer act_count [0:7];
    integer read_count [0:7];
    integer read_order [0:23];
    integer read_order_count;
    integer act_order [0:7];

    integer i;
    integer timeout;
    integer order_count;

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

    always @(posedge clk) begin
        if (rst_n && cmd_valid && cmd_ready) begin
            if (cmd_type == ddr4_pkg::DDR4_CMD_ACT) begin
                act_count[cmd_bank] <= act_count[cmd_bank] + 1;

                if (order_count < 8) begin
                    act_order[order_count] = cmd_bank;
                    order_count = order_count + 1;
                end

                $display("ACT accepted: bank=%0d", cmd_bank);
            end

            if (cmd_type == ddr4_pkg::DDR4_CMD_READ) begin
                read_count[cmd_bank] <= read_count[cmd_bank] + 1;
                if (read_order_count < 24) begin
                    read_order[read_order_count] = cmd_bank;
                    read_order_count = read_order_count + 1;
                end
                $display("READ accepted: bank=%0d", cmd_bank);
            end
        end
    end

    task automatic submit_request(input logic [2:0] bank);
    begin
        @(negedge clk);
        req_valid = 1;
        req_write = 0;
        req_bank = bank;
        req_row = 16'h1000 + bank;
        req_column = 10'h010 + bank;
        #1;

        if (!req_ready)
            $fatal(1, "FAIL: Bank %0d not ready", bank);

        @(posedge clk);
        #1;
        @(negedge clk);
        req_valid = 0;
    end
    endtask

    initial begin
        req_valid = 0;
        req_write = 0;
        req_bank = 0;
        req_row = 0;
        req_column = 0;
        cmd_ready = 0;
        order_count = 0;
        read_order_count = 0;

        for (i = 0; i < 8; i = i + 1) begin
            act_count[i] = 0;
            read_count[i] = 0;
            act_order[i] = -1;
        end
        for (i = 0; i < 24; i = i + 1) begin
            read_order[i] = -1;
        end

        repeat (4) @(negedge clk);
        rst_n = 1;

        $display("----------------------------------------");
        $display("DDR4 V03 EIGHT-BANK ROUND-ROBIN TEST");
        $display("----------------------------------------");

        for (i = 0; i < 8; i = i + 1) begin
            $display("Submitting bank %0d", i);
            submit_request(i);
        end

        $display("All eight requests accepted.");

        // Release command backpressure so arbitration can progress.
        @(negedge clk);
        cmd_ready = 1;

        timeout = 0;
        while (order_count < 8 && timeout < 150) begin
            @(negedge clk);
            timeout = timeout + 1;
        end

        if (order_count < 8)
            $fatal(1, "FAIL: Timeout waiting for eight ACT commands");

        // Verify initial arbitration order.
        for (i = 0; i < 8; i = i + 1) begin
            $display("ACT order[%0d] = bank %0d",
                     i, act_order[i]);

            if (act_order[i] != i)
                $fatal(1, "FAIL: Unexpected ACT order");
        end

        // Allow remaining READ commands to complete.

        timeout = 0;
        while (busy && timeout < 100) begin
            @(negedge clk);
            timeout = timeout + 1;
        end

        if (busy)
            $fatal(1, "FAIL: Controller did not become idle");

        // Second round: submit same-row requests to all banks.
        $display("Submitting second round of row-hit requests.");

        @(negedge clk);
        cmd_ready = 0;

        for (i = 0; i < 8; i = i + 1)
            submit_request(i);

        @(negedge clk);
        cmd_ready = 1;

        timeout = 0;
        while (read_order_count < 16 && timeout < 150) begin
            @(negedge clk);
            timeout = timeout + 1;
        end

        if (read_order_count < 16)
            $fatal(1, "FAIL: Timeout waiting for second-round READs");

        for (i = 8; i < 16; i = i + 1) begin
            $display("Second READ order[%0d] = bank %0d",
                     i - 8, read_order[i]);
            if (read_order[i] != i - 8)
                $fatal(1, "FAIL: Unexpected second-round READ order");
        end

        timeout = 0;
        while (busy && timeout < 100) begin
            @(negedge clk);
            timeout = timeout + 1;
        end

        if (busy)
            $fatal(1, "FAIL: Second round did not become idle");

        // Third round: repeat row-hit requests to all banks.
        $display("Submitting third round of row-hit requests.");

        @(negedge clk);
        cmd_ready = 0;

        for (i = 0; i < 8; i = i + 1)
            submit_request(i);

        @(negedge clk);
        cmd_ready = 1;

        timeout = 0;
        while (read_order_count < 24 && timeout < 150) begin
            @(negedge clk);
            timeout = timeout + 1;
        end

        if (read_order_count < 24)
            $fatal(1, "FAIL: Timeout waiting for third-round READs");

        for (i = 16; i < 24; i = i + 1) begin
            $display("Third READ order[%0d] = bank %0d",
                     i - 16, read_order[i]);
            if (read_order[i] != i - 16)
                $fatal(1, "FAIL: Unexpected third-round READ order");
        end

        timeout = 0;
        while (busy && timeout < 100) begin
            @(negedge clk);
            timeout = timeout + 1;
        end

        if (busy)
            $fatal(1, "FAIL: Third round did not become idle");

        for (i = 0; i < 8; i = i + 1) begin
            if (act_count[i] != 1)
                $fatal(1, "FAIL: Bank %0d ACT count=%0d",
                       i, act_count[i]);
            if (read_count[i] != 3)
                $fatal(1, "FAIL: Bank %0d READ count=%0d",
                       i, read_count[i]);
        end

        if (error)
            $fatal(1, "FAIL: Controller error");

        $display("----------------------------------------");
        $display("PASS: THREE-ROUND EIGHT-BANK CONTENTION TEST");
        $display("All banks received one ACT and three READs.");
        $display("Each round READ order: 0,1,2,3,4,5,6,7");
        $display("----------------------------------------");
        $finish;
    end

    initial begin
        #10000;
        $fatal(1, "FAIL: Global timeout");
    end

endmodule

