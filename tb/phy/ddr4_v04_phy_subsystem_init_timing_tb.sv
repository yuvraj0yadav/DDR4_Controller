`timescale 1ns/1ps

module ddr4_v04_phy_subsystem_init_timing_tb;

    localparam integer TPOWERUP = 7;
    localparam integer TMOD = 3;
    localparam integer TZQINIT = 6;

    localparam logic [3:0] PHY_OP_MRS = 4'h6;
    localparam logic [3:0] PHY_OP_ZQCL = 4'h7;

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
    logic [3:0] req_bank = 0;
    logic [15:0] req_row = 0;
    logic [9:0] req_column = 0;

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
    integer start_cycle = -1;
    integer mrs2_cycle = -1;
    integer mrs3_cycle = -1;
    integer mrs1_cycle = -1;
    integer mrs0_cycle = -1;
    integer zqcl_cycle = -1;
    integer done_cycle = -1;

    integer mrs_count = 0;
    integer timeout = 0;

    always #5 clk = ~clk;

    ddr4_v04_phy_subsystem #(
        .ROW_WIDTH(16),
        .COL_WIDTH(10),
        .BANK_COUNT(16),
        .BANK_ADDR_WIDTH(4),
        .TPOWERUP_CYCLES(TPOWERUP),
        .TMOD_CYCLES(TMOD),
        .TZQINIT_CYCLES(TZQINIT),
        .TREFI_CYCLES(1000),
        .TRFC_CYCLES(20)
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

            if (init_start)
                start_cycle = cycle_count;

            if (phy_cmd_valid && phy_cmd_ready) begin
                if (phy_cmd_opcode == PHY_OP_MRS) begin
                    case (phy_cmd_mr_index)
                        2'd2: begin
                            mrs2_cycle = cycle_count;
                            mrs_count = mrs_count + 1;
                        end
                        2'd3: begin
                            mrs3_cycle = cycle_count;
                            mrs_count = mrs_count + 1;
                        end
                        2'd1: begin
                            mrs1_cycle = cycle_count;
                            mrs_count = mrs_count + 1;
                        end
                        2'd0: begin
                            mrs0_cycle = cycle_count;
                            mrs_count = mrs_count + 1;
                        end
                        default: $fatal(1, "Unexpected MRS index");
                    endcase
                end else if (phy_cmd_opcode == PHY_OP_ZQCL) begin
                    zqcl_cycle = cycle_count;
                end
            end

            if (init_done && done_cycle < 0)
                done_cycle = cycle_count;
        end
    end

    initial begin
        $display("DDR4 V04 PHY INITIALIZATION TIMING TEST");
        $display("TPOWERUP=%0d TMOD=%0d TZQINIT=%0d",
                 TPOWERUP, TMOD, TZQINIT);

        repeat (3) @(negedge clk);
        rst_n = 1;

        @(negedge clk);
        init_start = 1;

        @(negedge clk);
        init_start = 0;

        timeout = 0;
        while (done_cycle < 0 && timeout < 200) begin
            @(negedge clk);
            timeout = timeout + 1;
        end

        if (done_cycle < 0)
            $fatal(1, "Initialization timeout");

        if (mrs_count != 4)
            $fatal(1, "Expected exactly four MRS commands");

        if (start_cycle < 0 || mrs2_cycle < 0 ||
            mrs3_cycle < 0 || mrs1_cycle < 0 ||
            mrs0_cycle < 0 || zqcl_cycle < 0)
            $fatal(1, "Missing initialization command timestamp");

        $display("Start to MRS2: %0d cycles",
                 mrs2_cycle - start_cycle);
        $display("MRS2 to MRS3: %0d cycles",
                 mrs3_cycle - mrs2_cycle);
        $display("MRS3 to MRS1: %0d cycles",
                 mrs1_cycle - mrs3_cycle);
        $display("MRS1 to MRS0: %0d cycles",
                 mrs0_cycle - mrs1_cycle);
        $display("MRS0 to ZQCL: %0d cycles",
                 zqcl_cycle - mrs0_cycle);
        $display("ZQCL to init_done: %0d cycles",
                 done_cycle - zqcl_cycle);

        if ((mrs2_cycle - start_cycle) != TPOWERUP + 2)
            $fatal(1, "TPOWERUP timing mismatch");

        if ((mrs3_cycle - mrs2_cycle) != TMOD + 1 ||
            (mrs1_cycle - mrs3_cycle) != TMOD + 1 ||
            (mrs0_cycle - mrs1_cycle) != TMOD + 1 ||
            (zqcl_cycle - mrs0_cycle) != TMOD + 1)
            $fatal(1, "TMOD timing mismatch");

        if ((done_cycle - zqcl_cycle) != TZQINIT)
            $fatal(1, "TZQINIT timing mismatch");

        if (!init_done || init_busy || controller_error || adapter_error)
            $fatal(1, "Initialization status or error check failed");

        $display("PASS: TPOWERUP override propagated");
        $display("PASS: TMOD override propagated");
        $display("PASS: TZQINIT override propagated");
        $display("DDR4 V04 PHY INITIALIZATION TIMING TEST: PASS");

        $finish;
    end

    initial begin
        #20000;
        $fatal(1, "Global simulation timeout");
    end

endmodule
