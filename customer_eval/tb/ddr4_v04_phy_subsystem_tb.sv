
`timescale 1ns/1ps

module ddr4_v04_phy_subsystem_tb;

    localparam logic [3:0] PHY_OP_ACT  = 4'h1;
    localparam logic [3:0] PHY_OP_READ  = 4'h2;
    localparam logic [3:0] PHY_OP_WRITE = 4'h3;
    localparam logic [3:0] PHY_OP_MRS   = 4'h6;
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
    logic [3:0] req_bank = 4'd9;
    logic [15:0] req_row = 16'h1234;
    logic [9:0] req_column = 10'h025;

    logic init_busy;
    logic init_done;
    logic controller_busy;
    logic controller_error;
    logic [15:0] bank_open_status;
    logic refresh_busy;
    logic refresh_due;

    logic phy_cmd_ready = 0;
    logic phy_cmd_valid;
    logic [3:0] phy_cmd_opcode;
    logic phy_cmd_rank;
    logic [1:0] phy_cmd_bg;
    logic [1:0] phy_cmd_ba;
    logic [16:0] phy_cmd_addr;
    logic [1:0] phy_cmd_mr_index;
    logic [15:0] phy_cmd_mr_value;
    logic adapter_error;

    integer init_count = 0;
    integer act_count = 0;
    integer read_count = 0;
    integer write_count = 0;
    integer timeout;
    logic [1:0] init_mr_indices [0:3];
    logic [3:0] init_opcodes [0:4];

    always #5 clk = ~clk;

    ddr4_v04_phy_subsystem #(
        .ROW_WIDTH(16),
        .COL_WIDTH(10),
        .BANK_COUNT(16),
        .BANK_ADDR_WIDTH(4),
        .TPOWERUP_CYCLES(3),
        .TMOD_CYCLES(2),
        .TZQINIT_CYCLES(4),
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
        if (rst_n && phy_cmd_valid && phy_cmd_ready) begin
            if (init_count < 5) begin
                init_opcodes[init_count] = phy_cmd_opcode;

                if (phy_cmd_opcode == PHY_OP_MRS) begin
                    init_mr_indices[init_count] = phy_cmd_mr_index;
                end

                init_count = init_count + 1;
            end else begin
                if (phy_cmd_opcode == PHY_OP_ACT) begin
                    act_count = act_count + 1;

                    if (phy_cmd_rank !== 1'b0 ||
                        phy_cmd_bg !== 2'd2 ||
                        phy_cmd_ba !== 2'd1 ||
                        phy_cmd_addr !== 17'h01234)
                        $fatal(1, "ACT bank/address mapping incorrect");
                end

                if (phy_cmd_opcode == PHY_OP_READ) begin
                    read_count = read_count + 1;

                    if (phy_cmd_rank !== 1'b0 ||
                        phy_cmd_bg !== 2'd2 ||
                        phy_cmd_ba !== 2'd1 ||
                        phy_cmd_addr !== 17'h00025)
                        $fatal(1, "READ bank/address mapping incorrect");
                end

                if (phy_cmd_opcode == PHY_OP_WRITE) begin
                    write_count = write_count + 1;

                    if (phy_cmd_rank !== 1'b0 ||
                        phy_cmd_bg !== 2'd2 ||
                        phy_cmd_ba !== 2'd1 ||
                        phy_cmd_addr !== 17'h00055)
                        $fatal(1, "WRITE bank/address mapping incorrect");
                end
            end
        end
    end

    initial begin
        $display("DDR4 V04 controller-to-PHY integration test");

        repeat (3) @(negedge clk);

        if (phy_cmd_valid !== 1'b0 ||
            req_ready !== 1'b0 ||
            init_done !== 1'b0 ||
            bank_open_status !== 16'b0)
            $fatal(1, "Incorrect subsystem reset state");

        rst_n = 1'b1;
        init_start = 1'b1;
        req_valid = 1'b1;
        @(negedge clk);
        init_start = 1'b0;

        if (req_ready)
            $fatal(1, "Host request accepted before initialization");

        timeout = 0;
        while (!phy_cmd_valid && timeout < 40) begin
            @(negedge clk);
            timeout = timeout + 1;
        end

        if (!phy_cmd_valid ||
            phy_cmd_opcode != PHY_OP_MRS ||
            phy_cmd_mr_index != 2'd2 ||
            phy_cmd_mr_value != mr2_value)
            $fatal(1, "Expected MRS2 at PHY interface");

        repeat (3) begin
            @(negedge clk);
            if (!phy_cmd_valid ||
                phy_cmd_opcode != PHY_OP_MRS ||
                phy_cmd_mr_index != 2'd2 ||
                phy_cmd_mr_value != mr2_value)
                $fatal(1, "PHY command changed during backpressure");
        end

        $display("PASS: PHY command remains stable under backpressure");

        phy_cmd_ready = 1'b1;

        timeout = 0;
        while (init_count < 5 && timeout < 150) begin
            @(negedge clk);
            timeout = timeout + 1;
        end

        if (init_count != 5)
            $fatal(1, "Did not receive all five initialization commands");

        if (init_opcodes[0] != PHY_OP_MRS ||
            init_opcodes[1] != PHY_OP_MRS ||
            init_opcodes[2] != PHY_OP_MRS ||
            init_opcodes[3] != PHY_OP_MRS ||
            init_opcodes[4] != PHY_OP_ZQCL ||
            init_mr_indices[0] != 2'd2 ||
            init_mr_indices[1] != 2'd3 ||
            init_mr_indices[2] != 2'd1 ||
            init_mr_indices[3] != 2'd0)
            $fatal(1, "PHY initialization command order incorrect");

        timeout = 0;
        while (!init_done && timeout < 50) begin
            @(negedge clk);
            timeout = timeout + 1;
        end

        if (!init_done || init_busy)
            $fatal(1, "Controller initialization did not complete");

        if (!req_ready)
            $fatal(1, "Host interface did not become ready");

        @(posedge clk);
        #1;
        req_valid = 1'b0;

        timeout = 0;
        while ((act_count < 1 || read_count < 1) && timeout < 100) begin
            @(negedge clk);
            timeout = timeout + 1;
        end

        if (act_count != 1 || read_count != 1)
            $fatal(1, "Host request did not produce ACT and READ");

        $display("PASS: Host request produced ACT and READ");

        // Issue a WRITE to the already-open row.
        @(negedge clk);
        req_write = 1'b1;
        req_column = 10'h055;
        req_valid = 1'b1;

        timeout = 0;
        while (!req_ready && timeout < 50) begin
            @(negedge clk);
            timeout = timeout + 1;
        end

        if (!req_ready)
            $fatal(1, "Host interface did not accept WRITE request");

        @(posedge clk);
        #1;
        req_valid = 1'b0;

        timeout = 0;
        while (write_count < 1 && timeout < 100) begin
            @(negedge clk);
            timeout = timeout + 1;
        end

        if (write_count != 1)
            $fatal(1, "Host WRITE request did not produce PHY WRITE");

        if (controller_error || adapter_error)
            $fatal(1, "Controller or adapter reported an error");

        $display("PASS: MRS2, MRS3, MRS1, MRS0, ZQCL reached PHY");
        $display("PASS: Host request produced ACT and READ");
        $display("PASS: Host request produced WRITE");
        $display("PASS: WRITE bank/address mapping verified");
        $display("PASS: 16-bank BG/BA and address mapping verified");
        $display("DDR4 V04 PHY SUBSYSTEM TEST: PASS");
        $finish;
    end

    initial begin
        #20000;
        $fatal(1, "Global simulation timeout");
    end

endmodule
