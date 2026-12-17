`timescale 1ns/1ps

module ddr4_v04_phy_subsystem_trcd_override_tb;

    localparam logic [3:0] PHY_OP_ACT  = 4'h1;
    localparam logic [3:0] PHY_OP_READ = 4'h2;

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
    logic [3:0] req_bank = 4'd5;
    logic [15:0] req_row = 16'h1234;
    logic [9:0] req_column = 10'h025;

    logic init_busy;
    logic init_done;
    logic controller_busy;
    logic controller_error;
    logic [15:0] bank_open_status;
    logic refresh_busy;
    logic refresh_due;

    logic phy_cmd_ready = 1;
    logic phy_cmd_valid;
    logic [3:0] phy_cmd_opcode;
    logic phy_cmd_rank;
    logic [1:0] phy_cmd_bg;
    logic [1:0] phy_cmd_ba;
    logic [16:0] phy_cmd_addr;
    logic [1:0] phy_cmd_mr_index;
    logic [15:0] phy_cmd_mr_value;
    logic adapter_error;

    integer cycle_count = 0;
    integer act_cycle = -1;
    integer read_cycle = -1;
    integer timeout;

    always #5 clk = ~clk;

    ddr4_v04_phy_subsystem #(
        .ROW_WIDTH(16),
        .COL_WIDTH(10),
        .BANK_COUNT(16),
        .BANK_ADDR_WIDTH(4),
        .TRCD_CYCLES(3),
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
        .init_busy(init_busy),
        .init_done(init_done),
        .controller_busy(controller_busy),
        .controller_error(controller_error),
        .bank_open_status(bank_open_status),
        .refresh_busy(refresh_busy),
        .refresh_due(refresh_due),
        .phy_cmd_ready(phy_cmd_ready),
        .phy_cmd_valid(phy_cmd_valid),
        .phy_cmd_opcode(phy_cmd_opcode),
        .phy_cmd_rank(phy_cmd_rank),
        .phy_cmd_bg(phy_cmd_bg),
        .phy_cmd_ba(phy_cmd_ba),
        .phy_cmd_addr(phy_cmd_addr),
        .phy_cmd_mr_index(phy_cmd_mr_index),
        .phy_cmd_mr_value(phy_cmd_mr_value),
        .adapter_error(adapter_error)
    );

    always @(posedge clk) begin
        if (!rst_n) begin
            cycle_count = 0;
        end else begin
            cycle_count = cycle_count + 1;

            if (phy_cmd_valid && phy_cmd_ready && init_done) begin
                if (phy_cmd_opcode == PHY_OP_ACT) begin
                    if (act_cycle != -1)
                        $fatal(1, "Unexpected duplicate ACT");

                    act_cycle = cycle_count;
                    $display("ACT accepted at cycle %0d", act_cycle);
                end

                if (phy_cmd_opcode == PHY_OP_READ) begin
                    if (read_cycle != -1)
                        $fatal(1, "Unexpected duplicate READ");

                    read_cycle = cycle_count;
                    $display("READ accepted at cycle %0d", read_cycle);
                end
            end
        end
    end

    initial begin
        $display("DDR4 PHY SUBSYSTEM TRCD OVERRIDE TEST");
        $display("Configured TRCD_CYCLES = 3");

        repeat (3) @(negedge clk);
        rst_n = 1'b1;
        init_start = 1'b1;

        @(negedge clk);
        init_start = 1'b0;

        timeout = 0;
        while (!init_done && timeout < 200) begin
            @(negedge clk);
            timeout = timeout + 1;
        end

        if (!init_done || init_busy)
            $fatal(1, "Initialization did not complete");

        if (!req_ready)
            $fatal(1, "Request interface not ready after initialization");

        $display("PASS: Initialization completed");

        @(negedge clk);
        req_valid = 1'b1;

        @(negedge clk);
        req_valid = 1'b0;

        timeout = 0;
        while (read_cycle == -1 && timeout < 100) begin
            @(negedge clk);
            timeout = timeout + 1;
        end

        if (act_cycle == -1 || read_cycle == -1)
            $fatal(1, "Timed out waiting for ACT and READ");

        if ((read_cycle - act_cycle) != 3)
            $fatal(1,
                "TRCD override failed: expected 3 cycles, measured %0d",
                read_cycle - act_cycle);

        if (controller_error || adapter_error)
            $fatal(1, "Controller or adapter error detected");

        $display("PASS: ACT-to-READ spacing = %0d cycles",
                 read_cycle - act_cycle);
        $display("DDR4 PHY SUBSYSTEM TRCD OVERRIDE TEST: PASS");
        $finish;
    end

    initial begin
        #20000;
        $fatal(1, "Global simulation timeout");
    end

endmodule
