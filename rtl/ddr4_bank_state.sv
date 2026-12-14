// ============================================================
// DDR4 Controller IP
// File: ddr4_bank_state.sv
// Version: 0.1
// Description: Single-bank state tracker
// ============================================================

module ddr4_bank_state #(
    parameter integer ROW_WIDTH = 16
) (
    input  logic clk,
    input  logic rst_n,

    // Accepted command interface
    input  logic cmd_valid,
    input  logic cmd_ready,
    input  ddr4_pkg::ddr4_cmd_t cmd_type,
    input  logic [ROW_WIDTH-1:0] cmd_row,

    // Error management
    input  logic clear_error,

    // Bank status
    output logic bank_open,
    output logic [ROW_WIDTH-1:0] active_row,
    output logic error_sticky
);

    import ddr4_pkg::*;

    ddr4_bank_state_t state;

    wire cmd_accept = cmd_valid && cmd_ready;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state        <= DDR4_BANK_CLOSED;
            active_row   <= '0;
            error_sticky <= 1'b0;
        end else begin

            if (clear_error)
                error_sticky <= 1'b0;

            if (cmd_accept) begin
                case (cmd_type)

                    DDR4_CMD_ACT: begin
                        if (state == DDR4_BANK_CLOSED) begin
                            state      <= DDR4_BANK_OPEN;
                            active_row <= cmd_row;
                        end else begin
                            error_sticky <= 1'b1;
                        end
                    end

                    DDR4_CMD_PRE: begin
                        if (state == DDR4_BANK_OPEN) begin
                            state <= DDR4_BANK_CLOSED;
                        end else begin
                            error_sticky <= 1'b1;
                        end
                    end

                    DDR4_CMD_READ,
                    DDR4_CMD_WRITE: begin
                        if (state != DDR4_BANK_OPEN)
                            error_sticky <= 1'b1;
                    end

                    default: begin
                        // Other commands do not change
                        // this bank's state.
                    end

                endcase
            end
        end
    end

    assign bank_open = (state == DDR4_BANK_OPEN);

endmodule

