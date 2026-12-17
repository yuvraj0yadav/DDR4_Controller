module ddr4_global_timing_manager #(
    parameter integer BANK_COUNT = 16,
    parameter integer BANK_GROUP_COUNT = 4,
    parameter integer BANK_ADDR_WIDTH = 4,
    parameter integer BANK_GROUP_WIDTH = 2,
    parameter integer TIMER_WIDTH = 16,

    parameter integer TRRD_S_CYCLES = 2,
    parameter integer TRRD_L_CYCLES = 4,
    parameter integer TFAW_CYCLES   = 10,
    parameter integer TRC_CYCLES    = 8,
    parameter integer TRTP_CYCLES   = 2,

    parameter integer TCCD_S_CYCLES = 2,
    parameter integer TCCD_L_CYCLES = 4,

    parameter integer TWTR_S_CYCLES = 2,
    parameter integer TWTR_L_CYCLES = 4,
    parameter integer TWR_CYCLES    = 4
) (
    input  logic clk,
    input  logic rst_n,

    input  logic cmd_valid,
    input  logic cmd_ready,
    input  ddr4_pkg::ddr4_cmd_t cmd_type,
    input  logic [BANK_ADDR_WIDTH-1:0] cmd_bank,

    output logic timing_allow,
    output logic timing_error,
    output logic cmd_accept
);

    import ddr4_pkg::*;

    localparam integer SAFE_GROUP_COUNT =
        (BANK_GROUP_COUNT > 0) ? BANK_GROUP_COUNT : 1;

    localparam integer BANKS_PER_GROUP =
        BANK_COUNT / SAFE_GROUP_COUNT;

    logic [TIMER_WIDTH-1:0] rrd_s_timer;
    logic [TIMER_WIDTH-1:0] rrd_l_timer;

    logic [TIMER_WIDTH-1:0] ccd_s_timer;
    logic [TIMER_WIDTH-1:0] ccd_l_timer;

    logic [TIMER_WIDTH-1:0] wtr_s_timer;
    logic [TIMER_WIDTH-1:0] wtr_l_timer;

    logic [TIMER_WIDTH-1:0] wr_timer [0:BANK_COUNT-1];
    logic [TIMER_WIDTH-1:0] trc_timer [0:BANK_COUNT-1];
    logic [TIMER_WIDTH-1:0] trtp_timer [0:BANK_COUNT-1];

    logic [TIMER_WIDTH-1:0] faw_age [0:3];

    logic [1:0] faw_pointer;
    logic [2:0] faw_count;

    logic [BANK_GROUP_WIDTH-1:0] cmd_group;
    logic [BANK_GROUP_WIDTH-1:0] last_act_group;
    logic [BANK_GROUP_WIDTH-1:0] last_col_group;
    logic [BANK_GROUP_WIDTH-1:0] last_write_group;

    logic last_act_valid;
    logic last_col_valid;
    logic last_write_valid;

    logic is_act;
    logic is_read;
    logic is_write;
    logic is_column;

    logic same_act_group;
    logic same_col_group;
    logic same_write_group;

    logic faw_blocked;

    integer i;

    // Bank-group mapping:
    // Banks  0-3  -> Group 0
    // Banks  4-7  -> Group 1
    // Banks  8-11 -> Group 2
    // Banks 12-15 -> Group 3

    assign cmd_group =
        BANK_GROUP_WIDTH'(int'(cmd_bank) / BANKS_PER_GROUP);

    assign is_act = (cmd_type == DDR4_CMD_ACT);
    assign is_read = (cmd_type == DDR4_CMD_READ);
    assign is_write = (cmd_type == DDR4_CMD_WRITE);

    assign is_column = is_read || is_write;

    assign same_act_group =
        last_act_valid && (cmd_group == last_act_group);

    assign same_col_group =
        last_col_valid && (cmd_group == last_col_group);

    assign same_write_group =
        last_write_valid && (cmd_group == last_write_group);

    // Four-entry rolling ACT window.
    // faw_pointer identifies the oldest recorded ACT.
    assign faw_blocked =
        (faw_count == 4) &&
        (faw_age[faw_pointer] < TIMER_WIDTH'(TFAW_CYCLES));

    // Timing eligibility.
    always_comb begin
        timing_allow = 1'b0;
        timing_error = 1'b0;

        if (cmd_valid) begin

            if (int'(cmd_bank) >= BANK_COUNT) begin
                timing_error = 1'b1;
            end
            else begin

                case (cmd_type)

                    DDR4_CMD_ACT: begin
                        timing_allow =
                            (trc_timer[cmd_bank] == 0) &&
                            (rrd_s_timer == 0) &&
                            (!same_act_group ||
                             (rrd_l_timer == 0)) &&
                            !faw_blocked;
                    end

                    DDR4_CMD_READ: begin
                        timing_allow =
                            (ccd_s_timer == 0) &&
                            (!same_col_group ||
                             (ccd_l_timer == 0)) &&
                            (!last_write_valid ||
                             (same_write_group ?
                              (wtr_l_timer == 0) :
                              (wtr_s_timer == 0)));
                    end

                    DDR4_CMD_WRITE: begin
                        timing_allow =
                            (ccd_s_timer == 0) &&
                            (!same_col_group ||
                             (ccd_l_timer == 0));
                    end

                    DDR4_CMD_PRE: begin
                        timing_allow =
                            (wr_timer[cmd_bank] == 0) &&
                            (trtp_timer[cmd_bank] == 0);
                    end

                    default: begin
                        timing_error = 1'b1;
                    end

                endcase

            end
        end
    end

    // A command is accepted only when both downstream readiness
    // and timing eligibility are true.
    assign cmd_accept =
        rst_n && cmd_valid && cmd_ready && timing_allow;

    // Timing state.
    always_ff @(posedge clk or negedge rst_n) begin

        if (!rst_n) begin

            rrd_s_timer <= '0;
            rrd_l_timer <= '0;

            ccd_s_timer <= '0;
            ccd_l_timer <= '0;

            wtr_s_timer <= '0;
            wtr_l_timer <= '0;

            faw_pointer <= '0;
            faw_count <= '0;

            last_act_group <= '0;
            last_col_group <= '0;
            last_write_group <= '0;

            last_act_valid <= 1'b0;
            last_col_valid <= 1'b0;
            last_write_valid <= 1'b0;

            for (i = 0; i < 4; i = i + 1)
                faw_age[i] <= '0;

            for (i = 0; i < BANK_COUNT; i = i + 1) begin
                wr_timer[i] <= '0;
                trc_timer[i] <= '0;
                trtp_timer[i] <= '0;
            end

        end
        else begin

            // Countdown timers.
            if (rrd_s_timer != 0)
                rrd_s_timer <= rrd_s_timer - 1'b1;

            if (rrd_l_timer != 0)
                rrd_l_timer <= rrd_l_timer - 1'b1;

            if (ccd_s_timer != 0)
                ccd_s_timer <= ccd_s_timer - 1'b1;

            if (ccd_l_timer != 0)
                ccd_l_timer <= ccd_l_timer - 1'b1;

            if (wtr_s_timer != 0)
                wtr_s_timer <= wtr_s_timer - 1'b1;

            if (wtr_l_timer != 0)
                wtr_l_timer <= wtr_l_timer - 1'b1;

            for (i = 0; i < BANK_COUNT; i = i + 1) begin
                if (wr_timer[i] != 0)
                    wr_timer[i] <= wr_timer[i] - 1'b1;
                if (trc_timer[i] != 0)
                    trc_timer[i] <= trc_timer[i] - 1'b1;
                if (trtp_timer[i] != 0)
                    trtp_timer[i] <= trtp_timer[i] - 1'b1;
            end

            // Saturating ACT ages.
            for (i = 0; i < 4; i = i + 1) begin
                if (faw_age[i] < TIMER_WIDTH'(TFAW_CYCLES))
                    faw_age[i] <= faw_age[i] + 1'b1;
            end

            // Only accepted commands change timing state.
            if (cmd_accept) begin

                if (is_act) begin

                    rrd_s_timer <= TIMER_WIDTH'(TRRD_S_CYCLES);
                    rrd_l_timer <= TIMER_WIDTH'(TRRD_L_CYCLES);

                    faw_age[faw_pointer] <= '0;
                    faw_pointer <= faw_pointer + 1'b1;

                    if (faw_count < 4)
                        faw_count <= faw_count + 1'b1;

                    last_act_group <= cmd_group;
                    last_act_valid <= 1'b1;
                    trc_timer[cmd_bank] <= TIMER_WIDTH'(TRC_CYCLES);

                end

                if (is_column) begin

                    ccd_s_timer <= TIMER_WIDTH'(TCCD_S_CYCLES);
                    ccd_l_timer <= TIMER_WIDTH'(TCCD_L_CYCLES);

                    last_col_group <= cmd_group;
                    last_col_valid <= 1'b1;

                    if (is_read)
                        trtp_timer[cmd_bank] <= TIMER_WIDTH'(TRTP_CYCLES);

                end

                if (is_write) begin

                    wtr_s_timer <= TIMER_WIDTH'(TWTR_S_CYCLES);
                    wtr_l_timer <= TIMER_WIDTH'(TWTR_L_CYCLES);

                    wr_timer[cmd_bank] <= TIMER_WIDTH'(TWR_CYCLES);

                    last_write_group <= cmd_group;
                    last_write_valid <= 1'b1;

                end

            end

        end
    end

    // GLOBAL_TIMING_PARAMETER_VALIDATION
    initial begin
        if (BANK_COUNT < 1 || BANK_COUNT > 16)
            $fatal(1, "BANK_COUNT must be between 1 and 16");

        if (BANK_GROUP_COUNT < 1)
            $fatal(1, "BANK_GROUP_COUNT must be positive");
        else if (BANK_GROUP_COUNT > BANK_COUNT)
            $fatal(1, "BANK_GROUP_COUNT cannot exceed BANK_COUNT");
        else if ((BANK_COUNT % BANK_GROUP_COUNT) != 0)
            $fatal(1, "BANK_COUNT must be divisible by BANK_GROUP_COUNT");

        if (BANK_ADDR_WIDTH < 1 || BANK_ADDR_WIDTH > 30)
            $fatal(1, "Invalid BANK_ADDR_WIDTH");

        if (BANK_GROUP_WIDTH < 1 || BANK_GROUP_WIDTH > 30)
            $fatal(1, "Invalid BANK_GROUP_WIDTH");

        if ((BANK_ADDR_WIDTH >= 1 && BANK_ADDR_WIDTH <= 30) &&
            (64'(BANK_COUNT) > (64'd1 << BANK_ADDR_WIDTH)))
            $fatal(1, "BANK_ADDR_WIDTH cannot represent all banks");

        if ((BANK_GROUP_WIDTH >= 1 && BANK_GROUP_WIDTH <= 30) &&
            (64'(BANK_GROUP_COUNT) > (64'd1 << BANK_GROUP_WIDTH)))
            $fatal(1, "BANK_GROUP_WIDTH cannot represent all groups");

        if (TIMER_WIDTH < 2 || TIMER_WIDTH > 30) begin
            $fatal(1, "TIMER_WIDTH must be between 2 and 30");
        end else begin
            if (TRC_CYCLES < 1 || TRTP_CYCLES < 1 ||
                TRRD_S_CYCLES < 1 || TRRD_L_CYCLES < 1 ||
                TFAW_CYCLES < 1 ||
                TCCD_S_CYCLES < 1 || TCCD_L_CYCLES < 1 ||
                TWTR_S_CYCLES < 1 || TWTR_L_CYCLES < 1 ||
                TWR_CYCLES < 1)
                $fatal(1, "Timing values must be positive");

            if ((64'(TRC_CYCLES) > ((64'd1 << TIMER_WIDTH) - 1)) ||
                (64'(TRTP_CYCLES) > ((64'd1 << TIMER_WIDTH) - 1)) ||
                (64'(TRRD_S_CYCLES) > ((64'd1 << TIMER_WIDTH) - 1)) ||
                (64'(TRRD_L_CYCLES) > ((64'd1 << TIMER_WIDTH) - 1)) ||
                (64'(TFAW_CYCLES) > ((64'd1 << TIMER_WIDTH) - 1)) ||
                (64'(TCCD_S_CYCLES) > ((64'd1 << TIMER_WIDTH) - 1)) ||
                (64'(TCCD_L_CYCLES) > ((64'd1 << TIMER_WIDTH) - 1)) ||
                (64'(TWTR_S_CYCLES) > ((64'd1 << TIMER_WIDTH) - 1)) ||
                (64'(TWTR_L_CYCLES) > ((64'd1 << TIMER_WIDTH) - 1)) ||
                (64'(TWR_CYCLES) > ((64'd1 << TIMER_WIDTH) - 1)))
                $fatal(1, "Timing parameter exceeds TIMER_WIDTH");
        end

    end

endmodule
