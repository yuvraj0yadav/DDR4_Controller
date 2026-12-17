`timescale 1ns/1ps

module ddr4_v04_phy_subsystem_invalid_geometry_tb;

    ddr4_v04_phy_subsystem #(
        .BANK_COUNT(8),
        .BANK_ADDR_WIDTH(3),
        .BANK_GROUP_COUNT(4),
        .BANK_GROUP_WIDTH(2)
    ) dut (
        .clk(1'b0),
        .rst_n(1'b0),
        .init_start(1'b0),
        .mr0_value(16'b0),
        .mr1_value(16'b0),
        .mr2_value(16'b0),
        .mr3_value(16'b0),
        .req_valid(1'b0),
        .req_ready(),
        .req_write(1'b0),
        .req_bank(3'b0),
        .req_row(16'b0),
        .req_column(10'b0),
        .init_busy(),
        .init_done(),
        .controller_busy(),
        .controller_error(),
        .bank_open_status(),
        .refresh_busy(),
        .refresh_due(),
        .phy_cmd_ready(1'b1),
        .phy_cmd_valid(),
        .phy_cmd_opcode(),
        .phy_cmd_rank(),
        .phy_cmd_bg(),
        .phy_cmd_ba(),
        .phy_cmd_addr(),
        .phy_cmd_mr_index(),
        .phy_cmd_mr_value(),
        .adapter_error()
    );

    initial begin
        #1;
        $display("ERROR: Invalid BANK_COUNT was unexpectedly accepted");
        $finish;
    end

endmodule
