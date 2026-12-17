module ddr4_controller_phy_adapter #(
    parameter integer ROW_WIDTH = 16,
    parameter integer COL_WIDTH = 10,
    parameter integer BANK_ADDR_WIDTH = 4
) (
    input  logic clk,
    input  logic rst_n,

    // V04 controller interface
    input  logic cmd_valid,
    output logic cmd_ready,
    input  ddr4_pkg::ddr4_cmd_t cmd_type,
    input  logic [BANK_ADDR_WIDTH-1:0] cmd_bank,
    input  logic [ROW_WIDTH-1:0] cmd_row,
    input  logic [COL_WIDTH-1:0] cmd_column,
    input  logic [1:0] cmd_mr_index,
    input  logic [15:0] cmd_mr_value,

    // Downstream PHY command interface
    output logic phy_cmd_valid,
    input  logic phy_cmd_ready,
    output logic [3:0] phy_cmd_opcode,
    output logic phy_cmd_rank,
    output logic [1:0] phy_cmd_bg,
    output logic [1:0] phy_cmd_ba,
    output logic [16:0] phy_cmd_addr,
    output logic [1:0] phy_cmd_mr_index,
    output logic [15:0] phy_cmd_mr_value,

    // Sticky indication of an unsupported logical command
    output logic cmd_error
);

    import ddr4_pkg::*;

    // Internal PHY-interface opcode definitions.
    // These are NOT physical DDR4 command/address pin encodings.
    localparam logic [3:0] PHY_OP_NOP   = 4'h0;
    localparam logic [3:0] PHY_OP_ACT   = 4'h1;
    localparam logic [3:0] PHY_OP_READ  = 4'h2;
    localparam logic [3:0] PHY_OP_WRITE = 4'h3;
    localparam logic [3:0] PHY_OP_PRE   = 4'h4;
    localparam logic [3:0] PHY_OP_REF   = 4'h5;
    localparam logic [3:0] PHY_OP_MRS   = 4'h6;
    localparam logic [3:0] PHY_OP_ZQCL  = 4'h7;
    localparam logic [3:0] PHY_OP_INVALID = 4'hF;

    logic stage_cmd_valid;
    logic stage_cmd_ready;

    logic [3:0] stage_cmd_opcode;
    logic stage_cmd_rank;
    logic [1:0] stage_cmd_bg;
    logic [1:0] stage_cmd_ba;
    logic [16:0] stage_cmd_addr;
    logic [1:0] stage_cmd_mr_index;
    logic [15:0] stage_cmd_mr_value;

    logic unsupported_command;

    // Translate logical controller commands into the
    // documented internal PHY command representation.
    always_comb begin
        stage_cmd_opcode   = PHY_OP_INVALID;
        stage_cmd_rank     = 1'b0;
        stage_cmd_bg       = 2'b00;
        stage_cmd_ba       = 2'b00;
        stage_cmd_addr     = 17'b0;
        stage_cmd_mr_index = 2'b00;
        stage_cmd_mr_value = 16'b0;
        unsupported_command = 1'b0;

        // Initial implementation supports one rank.
        stage_cmd_rank = 1'b0;

        // Flattened bank mapping:
        // BG = bank[3:2], BA = bank[1:0].
        // Shift and assignment also support smaller parameter widths.
        stage_cmd_bg = cmd_bank >> 2;
        stage_cmd_ba = cmd_bank;

        case (cmd_type)

            DDR4_CMD_NOP: begin
                stage_cmd_opcode = PHY_OP_NOP;
            end

            DDR4_CMD_ACT: begin
                stage_cmd_opcode = PHY_OP_ACT;
                stage_cmd_addr = {{(17-ROW_WIDTH){1'b0}}, cmd_row};
            end

            DDR4_CMD_READ: begin
                stage_cmd_opcode = PHY_OP_READ;
                stage_cmd_addr = {{(17-COL_WIDTH){1'b0}}, cmd_column};
            end

            DDR4_CMD_WRITE: begin
                stage_cmd_opcode = PHY_OP_WRITE;
                stage_cmd_addr = {{(17-COL_WIDTH){1'b0}}, cmd_column};
            end

            DDR4_CMD_PRE: begin
                stage_cmd_opcode = PHY_OP_PRE;
                // Single-bank precharge.
                // A10 remains zero; all-bank PRE is not implemented.
                stage_cmd_addr = 17'b0;
            end

            DDR4_CMD_REF: begin
                stage_cmd_opcode = PHY_OP_REF;
            end

            DDR4_CMD_MRS: begin
                stage_cmd_opcode = PHY_OP_MRS;
                stage_cmd_mr_index = cmd_mr_index;
                stage_cmd_mr_value = cmd_mr_value;
            end

            DDR4_CMD_ZQCL: begin
                stage_cmd_opcode = PHY_OP_ZQCL;
            end

            default: begin
                stage_cmd_opcode = PHY_OP_INVALID;
                unsupported_command = 1'b1;
            end

        endcase
    end

    // Preserve controller commands under downstream backpressure.
    assign cmd_ready = stage_cmd_ready;
    assign stage_cmd_valid = cmd_valid;

    ddr4_phy_cmd_stage command_stage (
        .clk(clk),
        .rst_n(rst_n),

        .cmd_valid(stage_cmd_valid),
        .cmd_ready(stage_cmd_ready),
        .cmd_opcode(stage_cmd_opcode),
        .cmd_rank(stage_cmd_rank),
        .cmd_bg(stage_cmd_bg),
        .cmd_ba(stage_cmd_ba),
        .cmd_addr(stage_cmd_addr),
        .cmd_mr_index(stage_cmd_mr_index),
        .cmd_mr_value(stage_cmd_mr_value),

        .phy_cmd_valid(phy_cmd_valid),
        .phy_cmd_ready(phy_cmd_ready),
        .phy_cmd_opcode(phy_cmd_opcode),
        .phy_cmd_rank(phy_cmd_rank),
        .phy_cmd_bg(phy_cmd_bg),
        .phy_cmd_ba(phy_cmd_ba),
        .phy_cmd_addr(phy_cmd_addr),
        .phy_cmd_mr_index(phy_cmd_mr_index),
        .phy_cmd_mr_value(phy_cmd_mr_value)
    );

    // Record unsupported commands when they are accepted.
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            cmd_error <= 1'b0;
        end else if (cmd_valid && cmd_ready && unsupported_command) begin
            cmd_error <= 1'b1;
        end
    end

    initial begin
        if (ROW_WIDTH < 1 || ROW_WIDTH > 17)
            $fatal(1, "ROW_WIDTH must be between 1 and 17");

        if (COL_WIDTH < 1 || COL_WIDTH > 17)
            $fatal(1, "COL_WIDTH must be between 1 and 17");

        if (BANK_ADDR_WIDTH < 1 || BANK_ADDR_WIDTH > 4)
            $fatal(1, "BANK_ADDR_WIDTH must be between 1 and 4");
    end

endmodule
