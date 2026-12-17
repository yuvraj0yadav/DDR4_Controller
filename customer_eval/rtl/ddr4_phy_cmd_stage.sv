module ddr4_phy_cmd_stage (
    input  logic        clk,
    input  logic        rst_n,

    // Controller-side command interface
    input  logic        cmd_valid,
    output logic        cmd_ready,

    input  logic [3:0]  cmd_opcode,
    input  logic        cmd_rank,
    input  logic [1:0]  cmd_bg,
    input  logic [1:0]  cmd_ba,
    input  logic [16:0] cmd_addr,

    input  logic [1:0]  cmd_mr_index,
    input  logic [15:0] cmd_mr_value,

    // Downstream PHY command interface
    output logic        phy_cmd_valid,
    input  logic        phy_cmd_ready,

    output logic [3:0]  phy_cmd_opcode,
    output logic        phy_cmd_rank,
    output logic [1:0]  phy_cmd_bg,
    output logic [1:0]  phy_cmd_ba,
    output logic [16:0] phy_cmd_addr,

    output logic [1:0]  phy_cmd_mr_index,
    output logic [15:0] phy_cmd_mr_value
);

    localparam logic [3:0] CMD_NOP = 4'd0;

    logic valid_q;

    // One-entry elastic command register
    assign cmd_ready = !valid_q || phy_cmd_ready;

    assign phy_cmd_valid = valid_q;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            valid_q          <= 1'b0;

            phy_cmd_opcode   <= CMD_NOP;
            phy_cmd_rank     <= 1'b0;
            phy_cmd_bg       <= 2'b00;
            phy_cmd_ba       <= 2'b00;
            phy_cmd_addr     <= 17'b0;

            phy_cmd_mr_index <= 2'b00;
            phy_cmd_mr_value <= 16'b0;
        end else begin
            if (cmd_ready) begin
                valid_q <= cmd_valid;

                if (cmd_valid) begin
                    phy_cmd_opcode   <= cmd_opcode;
                    phy_cmd_rank     <= cmd_rank;
                    phy_cmd_bg       <= cmd_bg;
                    phy_cmd_ba       <= cmd_ba;
                    phy_cmd_addr     <= cmd_addr;

                    phy_cmd_mr_index <= cmd_mr_index;
                    phy_cmd_mr_value <= cmd_mr_value;
                end
            end
        end
    end

endmodule
