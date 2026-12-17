module ddr4_v04_phy_subsystem #(
    parameter integer ROW_WIDTH = 16,
    parameter integer COL_WIDTH = 10,
    parameter integer BANK_COUNT = 16,
    parameter integer BANK_ADDR_WIDTH = 4,

    parameter integer TRCD_CYCLES = 2,
    parameter integer TRP_CYCLES = 2,
    parameter integer TRAS_CYCLES = 4,

    parameter integer BANK_GROUP_COUNT = 4,
    parameter integer BANK_GROUP_WIDTH = 2,

    parameter integer TIMER_WIDTH = 16,

    parameter integer TRRD_S_CYCLES = 2,
    parameter integer TRRD_L_CYCLES = 4,
    parameter integer TFAW_CYCLES = 10,
    parameter integer TRC_CYCLES = 8,
    parameter integer TRTP_CYCLES = 2,
    parameter integer TCCD_S_CYCLES = 2,
    parameter integer TCCD_L_CYCLES = 4,
    parameter integer TWTR_S_CYCLES = 2,
    parameter integer TWTR_L_CYCLES = 4,
    parameter integer TWR_CYCLES = 4,

    parameter integer TREFI_CYCLES = 100,
    parameter integer TRFC_CYCLES = 20,

    parameter integer TPOWERUP_CYCLES = 10,
    parameter integer TMOD_CYCLES = 4,
    parameter integer TZQINIT_CYCLES = 20
) (
    input logic clk,
    input logic rst_n,
    input logic init_start,
    input logic [15:0] mr0_value,
    input logic [15:0] mr1_value,
    input logic [15:0] mr2_value,
    input logic [15:0] mr3_value,
    input logic req_valid,
    output logic req_ready,
    input logic req_write,
    input logic [BANK_ADDR_WIDTH-1:0] req_bank,
    input logic [ROW_WIDTH-1:0] req_row,
    input logic [COL_WIDTH-1:0] req_column,
    output logic init_busy,
    output logic init_done,
    output logic controller_busy,
    output logic controller_error,
    output logic [BANK_COUNT-1:0] bank_open_status,
    output logic refresh_busy,
    output logic refresh_due,
    input logic phy_cmd_ready,
    output logic phy_cmd_valid,
    output logic [3:0] phy_cmd_opcode,
    output logic phy_cmd_rank,
    output logic [1:0] phy_cmd_bg,
    output logic [1:0] phy_cmd_ba,
    output logic [16:0] phy_cmd_addr,
    output logic [1:0] phy_cmd_mr_index,
    output logic [15:0] phy_cmd_mr_value,
    output logic adapter_error
);

    import ddr4_pkg::*;

    logic ctrl_cmd_valid;
    logic ctrl_cmd_ready;
    ddr4_cmd_t ctrl_cmd_type;
    logic [BANK_ADDR_WIDTH-1:0] ctrl_cmd_bank;
    logic [ROW_WIDTH-1:0] ctrl_cmd_row;
    logic [COL_WIDTH-1:0] ctrl_cmd_column;
    logic [1:0] ctrl_cmd_mr_index;
    logic [15:0] ctrl_cmd_mr_value;

    ddr4_multi_bank_controller_v04_full #(
        .ROW_WIDTH(ROW_WIDTH),
        .COL_WIDTH(COL_WIDTH),
        .BANK_COUNT(BANK_COUNT),
        .BANK_ADDR_WIDTH(BANK_ADDR_WIDTH),
        .TRCD_CYCLES(TRCD_CYCLES),
        .TRP_CYCLES(TRP_CYCLES),
        .TRAS_CYCLES(TRAS_CYCLES),
        .BANK_GROUP_COUNT(BANK_GROUP_COUNT),
        .BANK_GROUP_WIDTH(BANK_GROUP_WIDTH),
        .TIMER_WIDTH(TIMER_WIDTH),
        .TRRD_S_CYCLES(TRRD_S_CYCLES),
        .TRRD_L_CYCLES(TRRD_L_CYCLES),
        .TFAW_CYCLES(TFAW_CYCLES),
        .TRC_CYCLES(TRC_CYCLES),
        .TRTP_CYCLES(TRTP_CYCLES),
        .TCCD_S_CYCLES(TCCD_S_CYCLES),
        .TCCD_L_CYCLES(TCCD_L_CYCLES),
        .TWTR_S_CYCLES(TWTR_S_CYCLES),
        .TWTR_L_CYCLES(TWTR_L_CYCLES),
        .TWR_CYCLES(TWR_CYCLES),
        .TPOWERUP_CYCLES(TPOWERUP_CYCLES),
        .TMOD_CYCLES(TMOD_CYCLES),
        .TZQINIT_CYCLES(TZQINIT_CYCLES),
        .TREFI_CYCLES(TREFI_CYCLES),
        .TRFC_CYCLES(TRFC_CYCLES)
    ) controller (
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
        .cmd_valid(ctrl_cmd_valid),
        .cmd_ready(ctrl_cmd_ready),
        .cmd_type(ctrl_cmd_type),
        .cmd_bank(ctrl_cmd_bank),
        .cmd_row(ctrl_cmd_row),
        .cmd_column(ctrl_cmd_column),
        .cmd_mr_index(ctrl_cmd_mr_index),
        .cmd_mr_value(ctrl_cmd_mr_value),
        .init_busy(init_busy),
        .init_done(init_done),
        .busy(controller_busy),
        .error(controller_error),
        .bank_open_status(bank_open_status),
        .refresh_busy(refresh_busy),
        .refresh_due(refresh_due)
    );

    ddr4_controller_phy_adapter #(
        .ROW_WIDTH(ROW_WIDTH),
        .COL_WIDTH(COL_WIDTH),
        .BANK_ADDR_WIDTH(BANK_ADDR_WIDTH)
    ) adapter (
        .clk(clk),
        .rst_n(rst_n),
        .cmd_valid(ctrl_cmd_valid),
        .cmd_ready(ctrl_cmd_ready),
        .cmd_type(ctrl_cmd_type),
        .cmd_bank(ctrl_cmd_bank),
        .cmd_row(ctrl_cmd_row),
        .cmd_column(ctrl_cmd_column),
        .cmd_mr_index(ctrl_cmd_mr_index),
        .cmd_mr_value(ctrl_cmd_mr_value),
        .phy_cmd_valid(phy_cmd_valid),
        .phy_cmd_ready(phy_cmd_ready),
        .phy_cmd_opcode(phy_cmd_opcode),
        .phy_cmd_rank(phy_cmd_rank),
        .phy_cmd_bg(phy_cmd_bg),
        .phy_cmd_ba(phy_cmd_ba),
        .phy_cmd_addr(phy_cmd_addr),
        .phy_cmd_mr_index(phy_cmd_mr_index),
        .phy_cmd_mr_value(phy_cmd_mr_value),
        .cmd_error(adapter_error)
    );

    // PHY SUBSYSTEM PARAMETER VALIDATION
    initial begin
        if (ROW_WIDTH < 1 || ROW_WIDTH > 17)
            $fatal(1, "ROW_WIDTH must be between 1 and 17");

        if (COL_WIDTH < 1 || COL_WIDTH > 17)
            $fatal(1, "COL_WIDTH must be between 1 and 17");

        // Current PHY adapter supports a fixed 16-bank organization:
        // 4 bank groups x 4 banks per group.
        if (BANK_COUNT != 16)
            $fatal(1, "PHY subsystem currently requires BANK_COUNT=16");

        if (BANK_ADDR_WIDTH != 4)
            $fatal(1, "PHY subsystem currently requires BANK_ADDR_WIDTH=4");

        if (BANK_GROUP_COUNT != 4)
            $fatal(1, "PHY subsystem currently requires BANK_GROUP_COUNT=4");

        if (BANK_GROUP_WIDTH != 2)
            $fatal(1, "PHY subsystem currently requires BANK_GROUP_WIDTH=2");

        if (TIMER_WIDTH < 2 || TIMER_WIDTH > 30)
            $fatal(1, "TIMER_WIDTH must be between 2 and 30");
    end

endmodule
