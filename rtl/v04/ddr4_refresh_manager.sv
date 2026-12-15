module ddr4_refresh_manager #(
    parameter integer TREFI_CYCLES = 100,
    parameter integer TRFC_CYCLES  = 20,
    parameter integer TIMER_WIDTH  = 16
) (
    input  logic clk,
    input  logic rst_n,
    input  logic enable,
    input  logic all_banks_closed,
    input  logic ref_ready,

    output logic precharge_all_req,
    output logic ref_valid,
    output logic refresh_busy,
    output logic refresh_due
);

    typedef enum logic [1:0] {
        WAIT_INTERVAL,
        WAIT_BANKS_CLOSED,
        ISSUE_REFRESH,
        WAIT_TRFC
    } state_t;

    state_t state;

    logic [TIMER_WIDTH-1:0] trefi_timer;
    logic [TIMER_WIDTH-1:0] trfc_timer;

    always_comb begin
        precharge_all_req = (state == WAIT_BANKS_CLOSED);
        ref_valid         = (state == ISSUE_REFRESH);
        refresh_busy      = (state != WAIT_INTERVAL);
        refresh_due       = (state == WAIT_BANKS_CLOSED) ||
                            (state == ISSUE_REFRESH);
    end

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state       <= WAIT_INTERVAL;
            trefi_timer <= TIMER_WIDTH'(TREFI_CYCLES - 1);
            trfc_timer  <= '0;
        end else if (!enable) begin
            state       <= WAIT_INTERVAL;
            trefi_timer <= TIMER_WIDTH'(TREFI_CYCLES - 1);
            trfc_timer  <= '0;
        end else begin

            // TREFI counts from REF acceptance, including during tRFC.
            if ((state == ISSUE_REFRESH) && ref_ready)
                trefi_timer <= TIMER_WIDTH'(TREFI_CYCLES - 1);
            else if (trefi_timer != 0)
                trefi_timer <= trefi_timer - 1'b1;

            // tRFC is an independent recovery timer.
            if ((state == ISSUE_REFRESH) && ref_ready)
                trfc_timer <= TIMER_WIDTH'(TRFC_CYCLES - 1);
            else if ((state == WAIT_TRFC) && (trfc_timer != 0))
                trfc_timer <= trfc_timer - 1'b1;

            case (state)
                WAIT_INTERVAL: begin
                    if (trefi_timer == 0)
                        state <= WAIT_BANKS_CLOSED;
                end

                WAIT_BANKS_CLOSED: begin
                    if (all_banks_closed)
                        state <= ISSUE_REFRESH;
                end

                ISSUE_REFRESH: begin
                    if (ref_ready)
                        state <= WAIT_TRFC;
                end

                WAIT_TRFC: begin
                    if (trfc_timer == 0) begin
                        if (trefi_timer <= 1)
                            state <= WAIT_BANKS_CLOSED;
                        else
                            state <= WAIT_INTERVAL;
                    end
                end

                default: begin
                    state       <= WAIT_INTERVAL;
                    trefi_timer <= TIMER_WIDTH'(TREFI_CYCLES - 1);
                    trfc_timer  <= '0;
                end
            endcase
        end
    end

    // REFRESH_MANAGER_PARAMETER_VALIDATION
    initial begin
        if (TIMER_WIDTH < 2 || TIMER_WIDTH > 30) begin
            $fatal(1, "TIMER_WIDTH must be between 2 and 30");
        end else begin
            if (TREFI_CYCLES < 1 || TRFC_CYCLES < 1)
                $fatal(1, "TREFI_CYCLES and TRFC_CYCLES must be positive");

            if ((64'(TREFI_CYCLES) > (64'd1 << TIMER_WIDTH)) ||
                (64'(TRFC_CYCLES) > (64'd1 << TIMER_WIDTH)))
                $fatal(1, "Refresh timing does not fit TIMER_WIDTH");
        end
    end

endmodule
