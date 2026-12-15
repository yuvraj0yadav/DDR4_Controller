`timescale 1ns/1ps

module ddr4_multi_bank_controller_v04_refresh_tb;

    import ddr4_pkg::*;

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
    logic [7:0] bank_open_status;
    logic refresh_busy;
    logic refresh_due;
    integer act_count = 0;
    integer read_count = 0;
    integer pre_count = 0;
    integer ref_count = 0;
    integer timeout;

    always #5 clk = ~clk;

    ddr4_multi_bank_controller_v04_refresh #(
        .BANK_COUNT(8),
        .BANK_ADDR_WIDTH(3),
        .BANK_GROUP_COUNT(4),
        .BANK_GROUP_WIDTH(2),
        .TRCD_CYCLES(8),
        .TRP_CYCLES(2),
        .TRAS_CYCLES(12),
        .TRRD_S_CYCLES(1),
        .TRRD_L_CYCLES(1),
        .TFAW_CYCLES(20),
        .TRC_CYCLES(20),
        .TRTP_CYCLES(2),
        .TCCD_S_CYCLES(1),
        .TCCD_L_CYCLES(1),
        .TWTR_S_CYCLES(1),
        .TWTR_L_CYCLES(1),
        .TWR_CYCLES(2),
        .TREFI_CYCLES(10),
        .TRFC_CYCLES(6)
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
        .refresh_busy(refresh_busy),
        .refresh_due(refresh_due)
    );

    always @(posedge clk) begin
        if (rst_n && cmd_valid && cmd_ready) begin
            case (cmd_type)
                DDR4_CMD_ACT: act_count = act_count + 1;
                DDR4_CMD_READ: read_count = read_count + 1;
                DDR4_CMD_PRE: pre_count = pre_count + 1;
                DDR4_CMD_REF: begin
                    ref_count = ref_count + 1;
                    if (bank_open_status != 0)
                        $fatal(1, "REF issued before all banks closed");
                    if (pre_count != 1 || read_count != 1)
                        $fatal(1, "REF issued before active request drained: PRE=%0d READ=%0d",
                               pre_count, read_count);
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
            req_row = 16'h2000 + bank;
            req_column = 10'h040 + bank;
            req_write = 1'b0;
            req_valid = 1'b1;
            #1;
            if (!req_ready)
                $fatal(1, "Request not ready for bank %0d", bank);
            @(posedge clk);
            #1;
            @(negedge clk);
            req_valid = 1'b0;
        end
    endtask

    initial begin
        $display("===============================================");
        $display("DDR4 V04 CONTROLLER REFRESH INTEGRATION TEST");
        $display("===============================================");

        repeat (3) @(negedge clk);
        rst_n = 1'b1;

        submit_read(3'd0);

        timeout = 0;
        while (!refresh_due && timeout < 100) begin
            @(negedge clk);
            timeout = timeout + 1;
        end
        if (!refresh_due)
            $fatal(1, "Refresh did not become due");

        if (act_count != 1 || read_count != 0)
            $fatal(1, "Refresh did not overlap ACT-to-READ interval: ACT=%0d READ=%0d",
                   act_count, read_count);

        if (!bank_open_status[0])
            $fatal(1, "Expected bank 0 to remain open when refresh became due");

        // A new request must be held off while refresh is servicing.
        @(negedge clk);
        req_bank = 3'd2;
        req_row = 16'h3002;
        req_column = 10'h050;
        req_valid = 1'b1;
        #1;
        if (req_ready)
            $fatal(1, "Controller accepted a host request during refresh");
        req_valid = 1'b0;

                // Wait until PRE is accepted before applying REF backpressure.
        timeout = 0;
        while (pre_count < 1 && timeout < 100) begin
            @(negedge clk);
            timeout = timeout + 1;
        end
        if (pre_count != 1)
            $fatal(1, "PRE command was not issued");

        @(negedge clk);
        cmd_ready = 1'b0;

        // Wait for REF to appear while the command interface is blocked.
        timeout = 0;
        while (!(cmd_valid && cmd_type == DDR4_CMD_REF) && timeout < 100) begin
            @(negedge clk);
            timeout = timeout + 1;
        end
        if (!(cmd_valid && cmd_type == DDR4_CMD_REF))
            $fatal(1, "REF was not presented under backpressure");

        // REF must remain valid and stable for three cycles.
        repeat (3) begin
            @(negedge clk);
            if (!cmd_valid || cmd_type != DDR4_CMD_REF)
                $fatal(1, "REF valid dropped during backpressure");
            if (cmd_bank != 0 || cmd_row != 0 || cmd_column != 0)
                $fatal(1, "REF command fields changed during backpressure");
            if (ref_count != 0)
                $fatal(1, "REF accepted while cmd_ready was low");
        end

        $display("PASS: REF remains valid during command backpressure");

        // Release backpressure and allow REF acceptance.
        cmd_ready = 1'b1;

        timeout = 0;
        while (ref_count < 1 && timeout < 100) begin
            @(negedge clk);
            timeout = timeout + 1;
        end
        if (ref_count != 1)
            $fatal(1, "REF command was not accepted after backpressure");

        timeout = 0;
        while (refresh_busy && timeout < 100) begin
            @(negedge clk);
            timeout = timeout + 1;
        end
        if (refresh_busy)
            $fatal(1, "Refresh did not complete after tRFC");

        if (act_count != 1 || read_count != 1 || pre_count != 1)
            $fatal(1, "Unexpected command totals ACT=%0d READ=%0d PRE=%0d",
                   act_count, read_count, pre_count);
        if (bank_open_status != 0)
            $fatal(1, "Banks were not closed after refresh");
        if (error || busy)
            $fatal(1, "Controller reported error or stayed busy");

        $display("PASS: Open banks precharged before REF");
        $display("PASS: Host request blocked while refresh active");
        $display("PASS: Controller waited through tRFC and returned idle");
        $display("DDR4 V04 REFRESH INTEGRATION TEST: PASS");
        $finish;
    end

    initial begin
        #20000;
        $fatal(1, "Global simulation timeout");
    end

endmodule
