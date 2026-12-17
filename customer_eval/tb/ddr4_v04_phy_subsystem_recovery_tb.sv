
`timescale 1ns/1ps

module ddr4_v04_phy_subsystem_recovery_tb;

    localparam logic [3:0] PHY_OP_MRS  = 4'h6;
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
    logic [3:0] req_bank = 4'd2;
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

    integer command_count = 0;
    integer timeout;
    logic [1:0] mr_indices [0:3];
    logic [3:0] opcodes [0:4];

    always #5 clk = ~clk;

    ddr4_v04_phy_subsystem #(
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
            if (command_count >= 5)
                $fatal(1, "Unexpected extra initialization command");

            opcodes[command_count] = phy_cmd_opcode;

            if (phy_cmd_opcode == PHY_OP_MRS)
                mr_indices[command_count] = phy_cmd_mr_index;

            command_count = command_count + 1;
        end
    end

    task automatic check_initialization_sequence;
        begin
            if (command_count != 5)
                $fatal(1, "Expected five PHY commands, got %0d",
                       command_count);

            if (opcodes[0] != PHY_OP_MRS ||
                opcodes[1] != PHY_OP_MRS ||
                opcodes[2] != PHY_OP_MRS ||
                opcodes[3] != PHY_OP_MRS ||
                opcodes[4] != PHY_OP_ZQCL)
                $fatal(1, "Incorrect PHY initialization opcodes");

            if (mr_indices[0] != 2'd2 ||
                mr_indices[1] != 2'd3 ||
                mr_indices[2] != 2'd1 ||
                mr_indices[3] != 2'd0)
                $fatal(1, "Incorrect PHY mode-register order");
        end
    endtask

    initial begin
        $display("DDR4 V04 PHY SUBSYSTEM RESET RECOVERY TEST");

        repeat (3) @(negedge clk);

        if (phy_cmd_valid !== 1'b0 ||
            init_done !== 1'b0 ||
            req_ready !== 1'b0)
            $fatal(1, "Incorrect initial reset state");

        rst_n = 1'b1;
        init_start = 1'b1;

        @(negedge clk);
        init_start = 1'b0;

        timeout = 0;
        while (!phy_cmd_valid && timeout < 40) begin
            @(negedge clk);
            timeout = timeout + 1;
        end

        if (!phy_cmd_valid ||
            phy_cmd_opcode != PHY_OP_MRS ||
            phy_cmd_mr_index != 2'd2 ||
            phy_cmd_mr_value != mr2_value)
            $fatal(1, "Expected pending MRS2 at PHY interface");

        if (!init_busy || init_done)
            $fatal(1, "Unexpected initialization state");

        $display("PASS: MRS2 pending at PHY interface");

        // Reset while the PHY command stage holds MRS2.
        rst_n = 1'b0;
        #1;

        if (phy_cmd_valid !== 1'b0)
            $fatal(1, "Reset failed to clear pending PHY command");

        if (init_busy !== 1'b0 || init_done !== 1'b0)
            $fatal(1, "Initialization status failed to reset");

        if (controller_error !== 1'b0 ||
            adapter_error !== 1'b0)
            $fatal(1, "Error status failed to reset");

        if (bank_open_status !== 16'b0)
            $fatal(1, "Bank state failed to reset");

        $display("PASS: Asynchronous reset cleared pending PHY command");

        repeat (2) @(negedge clk);

        command_count = 0;
        phy_cmd_ready = 1'b1;
        rst_n = 1'b1;
        init_start = 1'b1;

        @(negedge clk);
        init_start = 1'b0;

        timeout = 0;
        while (!init_done && timeout < 150) begin
            @(negedge clk);
            timeout = timeout + 1;
        end

        if (!init_done || init_busy)
            $fatal(1, "Initialization failed to restart");

        check_initialization_sequence();

        if (!req_ready)
            $fatal(1, "Host request interface did not reopen");

        if (controller_error || adapter_error)
            $fatal(1, "Error reported after recovery");

        $display("PASS: Initialization restarted from MRS2");
        $display("PASS: All five PHY initialization commands recovered");
        $display("PASS: Host interface reopened after recovery");
        $display("DDR4 V04 PHY SUBSYSTEM RECOVERY TEST: PASS");

        $finish;
    end

    initial begin
        #20000;
        $fatal(1, "Global simulation timeout");
    end

endmodule
