// ============================================================
// DDR4 Controller IP
// File: ddr4_command_scheduler.sv
// Version: 0.1
// Description: Single-bank DDR4 command scheduler prototype
// ============================================================

module ddr4_command_scheduler #(
    parameter integer ROW_WIDTH = 16,
    parameter integer COL_WIDTH = 10,

    // Timing values in controller clock cycles.
    // These are prototype parameters, not DDR4 speed-grade values.
    parameter integer TRCD_CYCLES = 2,
    parameter integer TRP_CYCLES  = 2,
    parameter integer TRAS_CYCLES = 4
) (
    input  logic clk,
    input  logic rst_n,

    // Host-side simplified request interface
    input  logic req_valid,
    output logic req_ready,
    input  logic req_write,
    input  logic [ROW_WIDTH-1:0] req_row,
    input  logic [COL_WIDTH-1:0] req_column,

    // Bank status from ddr4_bank_state
    input  logic bank_open,
    input  logic [ROW_WIDTH-1:0] active_row,

    // Command interface
    output logic cmd_valid,
    input  logic cmd_ready,
    output ddr4_pkg::ddr4_cmd_t cmd_type,
    output logic [ROW_WIDTH-1:0] cmd_row,
    output logic [COL_WIDTH-1:0] cmd_column,

    // Debug
    output logic busy,
    output logic error
);

    import ddr4_pkg::*;

    localparam integer TIMER_WIDTH = 16;

    localparam logic [TIMER_WIDTH-1:0] TRCD_VALUE =
        (TRCD_CYCLES < 1) ? 1 : TRCD_CYCLES;

    localparam logic [TIMER_WIDTH-1:0] TRP_VALUE =
        (TRP_CYCLES < 1) ? 1 : TRP_CYCLES;

    localparam logic [TIMER_WIDTH-1:0] TRAS_VALUE =
        (TRAS_CYCLES < 1) ? 1 : TRAS_CYCLES;

    typedef enum logic [3:0] {
        ST_IDLE,
        ST_ACT,
        ST_WAIT_TRCD,
        ST_COLUMN,
        ST_WAIT_TRAS,
        ST_PRE,
        ST_WAIT_TRP,
        ST_ERROR
    } scheduler_state_t;

    scheduler_state_t state;

    logic saved_write;
    logic [ROW_WIDTH-1:0] saved_row;
    logic [COL_WIDTH-1:0] saved_column;

    logic [TIMER_WIDTH-1:0] timer;
    logic [TIMER_WIDTH-1:0] active_age;

    wire cmd_accept = cmd_valid && cmd_ready;
    wire req_accept = req_valid && req_ready;

    // --------------------------------------------------------
    // Request interface
    // --------------------------------------------------------

    assign req_ready = (state == ST_IDLE);
    assign busy      = (state != ST_IDLE);
    assign error     = (state == ST_ERROR);

    // --------------------------------------------------------
    // Command generation
    // --------------------------------------------------------

    always_comb begin
        cmd_valid  = 1'b0;
        cmd_type   = DDR4_CMD_NOP;
        cmd_row    = saved_row;
        cmd_column = saved_column;

        case (state)

            ST_ACT: begin
                cmd_valid = 1'b1;
                cmd_type  = DDR4_CMD_ACT;
            end

            ST_COLUMN: begin
                cmd_valid = 1'b1;
                if (saved_write)
                    cmd_type = DDR4_CMD_WRITE;
                else
                    cmd_type = DDR4_CMD_READ;
            end

            ST_PRE: begin
                cmd_valid = 1'b1;
                cmd_type  = DDR4_CMD_PRE;
            end

            default: begin
                // No command in timer or idle states.
            end

        endcase
    end

    // --------------------------------------------------------
    // Scheduler and timing counters
    // --------------------------------------------------------

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state        <= ST_IDLE;
            saved_write  <= 1'b0;
            saved_row    <= '0;
            saved_column <= '0;
            timer        <= '0;
            active_age   <= '0;
        end else begin

            // Track time since bank activation.
            if (cmd_accept && cmd_type == DDR4_CMD_ACT) begin
                active_age <= '0;
            end else if (cmd_accept && cmd_type == DDR4_CMD_PRE) begin
                active_age <= '0;
            end else if (bank_open && active_age < TRAS_VALUE) begin
                active_age <= active_age + 1'b1;
            end

            case (state)

                ST_IDLE: begin
                    if (req_accept) begin
                        saved_write  <= req_write;
                        saved_row    <= req_row;
                        saved_column <= req_column;

                        if (!bank_open)
                            state <= ST_ACT;
                        else if (active_row == req_row)
                            state <= ST_COLUMN;
                        else
                            state <= ST_WAIT_TRAS;
                    end
                end

                ST_ACT: begin
                    if (cmd_accept) begin
                        timer <= TRCD_VALUE - 1'b1;
                        state <= ST_WAIT_TRCD;
                    end
                end

                ST_WAIT_TRCD: begin
                    if (timer == 0)
                        state <= ST_COLUMN;
                    else
                        timer <= timer - 1'b1;
                end

                ST_COLUMN: begin
                    if (cmd_accept)
                        state <= ST_IDLE;
                end

                ST_WAIT_TRAS: begin
                    if (active_age >= TRAS_VALUE)
                        state <= ST_PRE;
                end

                ST_PRE: begin
                    if (cmd_accept) begin
                        timer <= TRP_VALUE - 1'b1;
                        state <= ST_WAIT_TRP;
                    end
                end

                ST_WAIT_TRP: begin
                    if (timer == 0)
                        state <= ST_ACT;
                    else
                        timer <= timer - 1'b1;
                end

                ST_ERROR: begin
                    state <= ST_ERROR;
                end

                default: begin
                    state <= ST_ERROR;
                end

            endcase
        end
    end

endmodule
