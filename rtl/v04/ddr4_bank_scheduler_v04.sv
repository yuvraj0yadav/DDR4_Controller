// ============================================================
// DDR4 Controller IP
// File: ddr4_bank_scheduler_v04.sv
// Version: 0.4
// Description: Per-bank scheduler with refresh precharge support
// ============================================================

module ddr4_bank_scheduler_v04 #(
    parameter integer ROW_WIDTH = 16,
    parameter integer COL_WIDTH = 10,
    parameter integer TRCD_CYCLES = 2,
    parameter integer TRP_CYCLES  = 2,
    parameter integer TRAS_CYCLES = 4,
    parameter integer TIMER_WIDTH = 16
)(
    input  logic clk,
    input  logic rst_n,

    // Request interface
    input  logic req_valid,
    output logic req_ready,
    input  logic req_write,
    input  logic [ROW_WIDTH-1:0] req_row,
    input  logic [COL_WIDTH-1:0] req_column,
    input  logic maintenance_precharge,

    // Bank status
    input  logic bank_open,
    input  logic [ROW_WIDTH-1:0] active_row,

    // Command interface
    output logic cmd_valid,
    input  logic cmd_ready,
    output ddr4_pkg::ddr4_cmd_t cmd_type,
    output logic [ROW_WIDTH-1:0] cmd_row,
    output logic [COL_WIDTH-1:0] cmd_column,

    // Status
    output logic busy,
    output logic error
);

    import ddr4_pkg::*;
    localparam logic [TIMER_WIDTH-1:0] TRCD_VALUE = TIMER_WIDTH'(TRCD_CYCLES);
    localparam logic [TIMER_WIDTH-1:0] TRP_VALUE  = TIMER_WIDTH'(TRP_CYCLES);
    localparam logic [TIMER_WIDTH-1:0] TRAS_VALUE = TIMER_WIDTH'(TRAS_CYCLES);
    typedef enum logic [2:0] {
        IDLE,
        ACTIVATE,
        WAIT_TRCD,
        COLUMN,
        WAIT_TRAS,
        PRECHARGE,
        WAIT_TRP,
        ERROR_STATE
    } state_t;

    state_t state;

    logic saved_write;
    logic [ROW_WIDTH-1:0] saved_row;
    logic [COL_WIDTH-1:0] saved_column;

    logic [TIMER_WIDTH-1:0] timer;
    logic [TIMER_WIDTH-1:0] active_age;
    logic maintenance_only;

    wire cmd_accept = cmd_valid && cmd_ready;
    wire req_accept = req_valid && req_ready;

    assign req_ready = (state == IDLE) && !maintenance_precharge;
    assign busy = (state != IDLE) ||
                  (maintenance_precharge && bank_open);
    assign error = (state == ERROR_STATE);

    always_comb begin
        cmd_valid  = 1'b0;
        cmd_type   = DDR4_CMD_NOP;
        cmd_row    = saved_row;
        cmd_column = saved_column;

        case (state)
            ACTIVATE: begin
                cmd_valid = 1'b1;
                cmd_type = DDR4_CMD_ACT;
            end

            COLUMN: begin
                cmd_valid = 1'b1;
                if (saved_write)
                    cmd_type = DDR4_CMD_WRITE;
                else
                    cmd_type = DDR4_CMD_READ;
            end

            PRECHARGE: begin
                cmd_valid = 1'b1;
                cmd_type = DDR4_CMD_PRE;
            end

            default: begin
                cmd_valid = 1'b0;
            end
        endcase
    end

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state        <= IDLE;
            saved_write  <= 1'b0;
            saved_row    <= '0;
            saved_column <= '0;
            timer        <= '0;
            active_age   <= '0;
            maintenance_only <= 1'b0;
        end else begin

            if (cmd_accept && cmd_type == DDR4_CMD_ACT)
                active_age <= '0;
            else if (cmd_accept && cmd_type == DDR4_CMD_PRE)
                active_age <= '0;
            else if (bank_open && active_age < TRAS_VALUE)
                active_age <= active_age + 1'b1;

            case (state)

                IDLE: begin
                    if (maintenance_precharge && bank_open) begin
                        saved_write  <= 1'b0;
                        saved_row    <= active_row;
                        saved_column <= '0;
                        maintenance_only <= 1'b1;

                        if (active_age >= TRAS_VALUE)
                            state <= PRECHARGE;
                        else
                            state <= WAIT_TRAS;
                    end else if (req_accept) begin
                        saved_write  <= req_write;
                        saved_row    <= req_row;
                        saved_column <= req_column;
                        maintenance_only <= 1'b0;

                        if (!bank_open)
                            state <= ACTIVATE;
                        else if (active_row == req_row)
                            state <= COLUMN;
                        else
                            state <= WAIT_TRAS;
                    end
                end

                ACTIVATE: begin
                    if (cmd_accept) begin
                        if (TRCD_VALUE <= 1) begin
                            state <= COLUMN;
                        end else begin
                            timer <= TRCD_VALUE - 1'b1;
                            state <= WAIT_TRCD;
                        end
                    end
                end

                WAIT_TRCD: begin
                    if (timer <= 1)
                        state <= COLUMN;
                    else
                        timer <= timer - 1'b1;
                end

                COLUMN: begin
                    if (cmd_accept)
                        state <= IDLE;
                end

                WAIT_TRAS: begin
                    if (active_age >= TRAS_VALUE)
                        state <= PRECHARGE;
                end

                PRECHARGE: begin
                    if (cmd_accept) begin
                        if (TRP_VALUE <= 1) begin
                            if (maintenance_only) begin
                                maintenance_only <= 1'b0;
                                state <= IDLE;
                            end else begin
                                state <= ACTIVATE;
                            end
                        end else begin
                            timer <= TRP_VALUE - 1'b1;
                            state <= WAIT_TRP;
                        end
                    end
                end

                WAIT_TRP: begin
                    if (timer <= 1) begin
                        if (maintenance_only) begin
                            maintenance_only <= 1'b0;
                            state <= IDLE;
                        end else begin
                            state <= ACTIVATE;
                        end
                    end else begin
                        timer <= timer - 1'b1;
                    end
                end

                ERROR_STATE: begin
                    state <= ERROR_STATE;
                end

                default: begin
                    state <= ERROR_STATE;
                end
            endcase
        end
    end


    // SCHEDULER_PARAMETER_VALIDATION
    initial begin
        if (ROW_WIDTH < 1 || COL_WIDTH < 1)
            $fatal(1, "ROW_WIDTH and COL_WIDTH must be positive");

        if (TIMER_WIDTH < 2 || TIMER_WIDTH > 30)
            $fatal(1, "TIMER_WIDTH must be between 2 and 30");
        else begin
            if (TRCD_CYCLES < 1 || TRP_CYCLES < 1 || TRAS_CYCLES < 1)
                $fatal(1, "TRCD, TRP and TRAS must be positive");

            if ((64'(TRCD_CYCLES) > ((64'd1 << TIMER_WIDTH) - 1)) ||
                (64'(TRP_CYCLES)  > ((64'd1 << TIMER_WIDTH) - 1)) ||
                (64'(TRAS_CYCLES) > ((64'd1 << TIMER_WIDTH) - 1)))
                $fatal(1, "TRCD, TRP or TRAS exceeds TIMER_WIDTH capacity");
        end
    end

endmodule
