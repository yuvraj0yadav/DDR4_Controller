module ddr4_gtm_parameter_probe_tb #(
    parameter integer BANK_COUNT = 16,
    parameter integer BANK_GROUP_COUNT = 4,
    parameter integer BANK_ADDR_WIDTH = 4,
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
    parameter integer TWR_CYCLES = 4
);

    logic timing_allow;
    logic timing_error;
    logic cmd_accept;

    ddr4_global_timing_manager #(
        .BANK_COUNT(BANK_COUNT),
        .BANK_GROUP_COUNT(BANK_GROUP_COUNT),
        .BANK_ADDR_WIDTH(BANK_ADDR_WIDTH),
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
        .TWR_CYCLES(TWR_CYCLES)
    ) dut (
        .clk(1'b0),
        .rst_n(1'b0),
        .cmd_valid(1'b0),
        .cmd_ready(1'b0),
        .cmd_type(ddr4_pkg::DDR4_CMD_NOP),
        .cmd_bank('0),
        .timing_allow(timing_allow),
        .timing_error(timing_error),
        .cmd_accept(cmd_accept)
    );

    initial begin
        #1;
        $display("VALID CONFIGURATION ACCEPTED");
        $finish;
    end

endmodule
