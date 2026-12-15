`timescale 1ns/1ps

module ddr4_refresh_manager_tb;

    localparam integer TREFI = 5;
    localparam integer TRFC = 3;

    logic clk = 0;
    logic rst_n = 0;
    logic enable = 1;
    logic all_banks_closed = 0;
    logic ref_ready = 0;

    logic precharge_all_req;
    logic ref_valid;
    logic refresh_busy;
    logic refresh_due;

    integer timeout;

    always #5 clk = ~clk;

    ddr4_refresh_manager #(
        .TREFI_CYCLES(TREFI),
        .TRFC_CYCLES(TRFC),
        .TIMER_WIDTH(8)
    ) dut (
        .clk(clk),
        .rst_n(rst_n),
        .enable(enable),
        .all_banks_closed(all_banks_closed),
        .ref_ready(ref_ready),
        .precharge_all_req(precharge_all_req),
        .ref_valid(ref_valid),
        .refresh_busy(refresh_busy),
        .refresh_due(refresh_due)
    );

    initial begin
        $display("====================================");
        $display("DDR4 REFRESH MANAGER TEST");
        $display("====================================");

        repeat (2) @(negedge clk);
        rst_n = 1'b1;

        // Verify exact TREFI interval after reset release.
        repeat (TREFI - 1) begin
            @(negedge clk);
            if (precharge_all_req)
                $fatal(1, "Refresh requested precharge before TREFI boundary");
        end

        @(negedge clk);
        if (!precharge_all_req || !refresh_due || !refresh_busy)
            $fatal(1, "Refresh did not request precharge at exact TREFI boundary");
        if (ref_valid)
            $fatal(1, "REF issued before banks were closed");
        $display("PASS: Refresh requests precharge after TREFI");

        repeat (2) begin
            @(negedge clk);
            if (!precharge_all_req || ref_valid)
                $fatal(1, "Refresh did not wait for all banks to close");
        end
        $display("PASS: Refresh waits while banks remain open");

        all_banks_closed = 1'b1;
        @(negedge clk);
        #1;
        if (!ref_valid)
            $fatal(1, "REF was not presented after all banks closed");
        $display("PASS: REF is presented after all banks close");

        // Hold the REF command under backpressure.
        repeat (2) begin
            @(negedge clk);
            if (!ref_valid)
                $fatal(1, "REF valid dropped before the handshake");
        end
        $display("PASS: REF remains valid during backpressure");

        ref_ready = 1'b1;
        @(posedge clk);
        #1;
        ref_ready = 1'b0;
        @(negedge clk);

        if (ref_valid || !refresh_busy || precharge_all_req)
            $fatal(1, "Manager did not enter the tRFC wait after REF");
        $display("PASS: Manager waits through tRFC after REF acceptance");

                // Verify exact tRFC duration after REF acceptance.
        repeat (TRFC - 1) begin
            @(negedge clk);
            if (!refresh_busy)
                $fatal(1, "Refresh busy cleared before tRFC boundary");
        end

        @(negedge clk);
        if (refresh_busy || refresh_due)
            $fatal(1, "Refresh busy did not clear at exact tRFC boundary");

        if (precharge_all_req || ref_valid)
            $fatal(1, "Refresh outputs did not return to idle");

        $display("PASS: Refresh manager returns idle after tRFC");

        // TREFI continues during tRFC; next refresh is due
        // five cycles after REF acceptance, not five cycles after tRFC.
        @(negedge clk);
        if (precharge_all_req || refresh_due || refresh_busy)
            $fatal(1, "Next refresh became due before the TREFI boundary");

        @(negedge clk);
        if (!precharge_all_req || !refresh_due || !refresh_busy)
            $fatal(1, "Next refresh did not become due at the TREFI boundary");

        if (ref_valid)
            $fatal(1, "Next REF issued before banks were closed");

        $display("PASS: TREFI runs independently of tRFC");
        $display("DDR4 REFRESH MANAGER TEST: PASS");
        $finish;
    end

    initial begin
        #5000;
        $fatal(1, "Global simulation timeout");
    end

endmodule
