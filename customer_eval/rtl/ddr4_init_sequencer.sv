// ============================================================
// DDR4 Controller IP
// File: ddr4_init_sequencer.sv
// Description: Parameterized DDR4 startup command sequencer model.
//
// Mode-register values and delays are supplied by the integration.
// Defaults are simulation examples, not a device initialization profile.
// ============================================================

module ddr4_init_sequencer #(
    parameter integer TIMER_WIDTH = 16,
    parameter integer TPOWERUP_CYCLES = 10,
    parameter integer TMOD_CYCLES = 4,
    parameter integer TZQINIT_CYCLES = 20
) (
    input logic clk,
    input logic rst_n,
    input logic start,
    input logic cmd_ready,
    input logic [15:0] mr0_value,
    input logic [15:0] mr1_value,
    input logic [15:0] mr2_value,
    input logic [15:0] mr3_value,
    output logic cmd_valid,
    output ddr4_pkg::ddr4_cmd_t cmd_type,
    output logic [1:0] cmd_mr_index,
    output logic [15:0] cmd_mr_value,
    output logic busy,
    output logic init_done
);

    import ddr4_pkg::*;

    typedef enum logic [3:0] {
        INIT_IDLE,
        INIT_POWERUP_WAIT,
        INIT_MRS2,
        INIT_MRS2_WAIT,
        INIT_MRS3,
        INIT_MRS3_WAIT,
        INIT_MRS1,
        INIT_MRS1_WAIT,
        INIT_MRS0,
        INIT_MRS0_WAIT,
        INIT_ZQCL,
        INIT_ZQ_WAIT,
        INIT_DONE
    } init_state_t;

    init_state_t state;
    logic [TIMER_WIDTH-1:0] timer;
    wire cmd_accept = cmd_valid && cmd_ready;

    always_comb begin
        cmd_valid = 1'b0;
        cmd_type = DDR4_CMD_NOP;
        cmd_mr_index = '0;
        cmd_mr_value = '0;

        case (state)
            INIT_MRS2: begin
                cmd_valid = 1'b1;
                cmd_type = DDR4_CMD_MRS;
                cmd_mr_index = 2'd2;
                cmd_mr_value = mr2_value;
            end
            INIT_MRS3: begin
                cmd_valid = 1'b1;
                cmd_type = DDR4_CMD_MRS;
                cmd_mr_index = 2'd3;
                cmd_mr_value = mr3_value;
            end
            INIT_MRS1: begin
                cmd_valid = 1'b1;
                cmd_type = DDR4_CMD_MRS;
                cmd_mr_index = 2'd1;
                cmd_mr_value = mr1_value;
            end
            INIT_MRS0: begin
                cmd_valid = 1'b1;
                cmd_type = DDR4_CMD_MRS;
                cmd_mr_index = 2'd0;
                cmd_mr_value = mr0_value;
            end
            INIT_ZQCL: begin
                cmd_valid = 1'b1;
                cmd_type = DDR4_CMD_ZQCL;
            end
            default: begin
            end
        endcase
    end

    assign busy = (state != INIT_IDLE) && (state != INIT_DONE);
    assign init_done = (state == INIT_DONE);

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= INIT_IDLE;
            timer <= '0;
        end else begin
            case (state)
                INIT_IDLE: begin
                    if (start) begin
                        timer <= TIMER_WIDTH'(TPOWERUP_CYCLES - 1);
                        state <= INIT_POWERUP_WAIT;
                    end
                end

                INIT_POWERUP_WAIT: begin
                    if (timer == 0)
                        state <= INIT_MRS2;
                    else
                        timer <= timer - 1'b1;
                end

                INIT_MRS2: if (cmd_accept) begin
                    timer <= TIMER_WIDTH'(TMOD_CYCLES - 1);
                    state <= INIT_MRS2_WAIT;
                end
                INIT_MRS2_WAIT: if (timer == 0) state <= INIT_MRS3;
                                else timer <= timer - 1'b1;

                INIT_MRS3: if (cmd_accept) begin
                    timer <= TIMER_WIDTH'(TMOD_CYCLES - 1);
                    state <= INIT_MRS3_WAIT;
                end
                INIT_MRS3_WAIT: if (timer == 0) state <= INIT_MRS1;
                                else timer <= timer - 1'b1;

                INIT_MRS1: if (cmd_accept) begin
                    timer <= TIMER_WIDTH'(TMOD_CYCLES - 1);
                    state <= INIT_MRS1_WAIT;
                end
                INIT_MRS1_WAIT: if (timer == 0) state <= INIT_MRS0;
                                else timer <= timer - 1'b1;

                INIT_MRS0: if (cmd_accept) begin
                    timer <= TIMER_WIDTH'(TMOD_CYCLES - 1);
                    state <= INIT_MRS0_WAIT;
                end
                INIT_MRS0_WAIT: if (timer == 0) state <= INIT_ZQCL;
                                else timer <= timer - 1'b1;

                INIT_ZQCL: if (cmd_accept) begin
                    timer <= TIMER_WIDTH'(TZQINIT_CYCLES - 1);
                    state <= INIT_ZQ_WAIT;
                end
                INIT_ZQ_WAIT: begin
                    if (timer == 0)
                        state <= INIT_DONE;
                    else
                        timer <= timer - 1'b1;
                end

                INIT_DONE: begin
                    if (start)
                        state <= INIT_DONE;
                end

                default: state <= INIT_IDLE;
            endcase
        end
    end

    // INIT_SEQUENCER_PARAMETER_VALIDATION
    initial begin
        if (TIMER_WIDTH < 2 || TIMER_WIDTH > 30) begin
            $fatal(1, "TIMER_WIDTH must be between 2 and 30");
        end else begin
            if (TPOWERUP_CYCLES < 1 ||
                TMOD_CYCLES < 1 ||
                TZQINIT_CYCLES < 1)
                $fatal(1, "Initialization delays must be positive");

            if ((64'(TPOWERUP_CYCLES) > (64'd1 << TIMER_WIDTH)) ||
                (64'(TMOD_CYCLES) > (64'd1 << TIMER_WIDTH)) ||
                (64'(TZQINIT_CYCLES) > (64'd1 << TIMER_WIDTH)))
                $fatal(1, "Initialization delay does not fit TIMER_WIDTH");
        end
    end

endmodule
