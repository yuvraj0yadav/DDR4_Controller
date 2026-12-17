module ddr4_v04_phy_subsystem_init_param_reject_tb #(
    parameter integer TEST_TPOWERUP = 10,
    parameter integer TEST_TMOD = 4,
    parameter integer TEST_TZQINIT = 20
);

    ddr4_v04_phy_subsystem #(
        .TPOWERUP_CYCLES(TEST_TPOWERUP),
        .TMOD_CYCLES(TEST_TMOD),
        .TZQINIT_CYCLES(TEST_TZQINIT)
    ) dut (
        .clk(1'b0),
        .rst_n(1'b0),
        .init_start(1'b0),
        .mr0_value(16'b0),
        .mr1_value(16'b0),
        .mr2_value(16'b0),
        .mr3_value(16'b0),
        .req_valid(1'b0),
        .req_write(1'b0),
        .req_bank(4'b0),
        .req_row(16'b0),
        .req_column(10'b0),
        .phy_cmd_ready(1'b0)
    );

    initial begin
        #1;
        $display("CONFIGURATION ACCEPTED");
        $finish;
    end

endmodule
