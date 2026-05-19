`timescale 1ns/1ps

module tb_function_gen;
    // Clock params
    localparam real CLK_PERIOD = 5.0; // ns -> 200 MHz

    reg clk = 0;
    always #(CLK_PERIOD/2.0) clk = ~clk;

    // DUT signals
    reg [11:0] a;
    reg [11:0] b;
    reg [11:0] c;
    reg e;
    reg reset;
    wire signed [12:0] y;

    // Instantiate DUT
    function_gen dut (
        .a(a), .b(b), .c(c), .e(e),
        .clk(clk), .reset(reset),
        .y(y)
    );

    // FSDB �������ɣ����ڷ������Ĳ��β鿴���ߣ�
    initial begin
        $fsdbDumpfile("tb_function_gen.fsdb");
        $fsdbDumpvars;
        $fsdbDumpMDA;
    end

    // --- Testbench model of d-shift (mirrors DUT) ---
    reg [11:0] tb_d_shift;
    reg [11:0] tb_d_pending;
    reg [11:0] tb_d;
    reg        tb_pending_valid;
    reg [3:0]  tb_bit_cnt;

    // Expected FIFO (to align latency L)
    localparam integer LATENCY = 72;
    localparam integer FIFO_DEPTH = 512;
    localparam integer MAX_ERRORS = 999999;
    real expected_fifo [0:FIFO_DEPTH-1];
    reg [11:0] a_fifo [0:FIFO_DEPTH-1];
    reg [11:0] b_fifo [0:FIFO_DEPTH-1];
    reg [11:0] c_fifo [0:FIFO_DEPTH-1];
    reg [11:0] d_fifo [0:FIFO_DEPTH-1];
    integer fifo_wp = 0, fifo_rp = 0;
    integer fifo_count = 0;
    integer cycle_cnt = 0;
    integer errors = 0;
    integer big_errors = 0;
    integer trans_cnt = 0;
    integer settle_cnt = 3;
    reg [11:0] prev_a, prev_b, prev_c, prev_d;
    real eps = 1.0e-4;
    real big_eps = 1.0e-3;
    integer i;
    integer reset_i;
    integer write_i;
    integer rand_i;
    reg [11:0] rand_a, rand_b, rand_c, rand_d;

    // waveform debug signals (all viewable in Verdi)
    reg signed [12:0] expected_y_q;   // expected y in Q1.12 (13-bit signed)
    reg               mismatch_flag;  // pulses 1 when error detected
    reg [11:0]        cmp_a, cmp_b, cmp_c, cmp_d;  // (a,b,c,d) being compared this cycle
    reg               cmp_active;     // high during comparison cycles

    // Golden model function
    function real golden_compute;
        input [11:0] ga;
        input [11:0] gb;
        input [11:0] gd; // effective d
        input [11:0] gc;
        real a_r, b_r, d_r, c_phase, cos_r, cos_q, num_r, den_r, y_r;
        integer cos_i;
        begin
            // apply data reorder according to d[0]
            if (gd[0] == 1'b0) begin
                a_r = ga; b_r = gb; d_r = gd; // C (phase) will be gc
            end else begin
                // A=b, B=c, C=a according to spec
                a_r = gb; b_r = gc; d_r = gd; // note: pass phase separately below
            end
            // define phase source after reordering: if d[0]==0 use gc, else use ga (because C becomes a)
            // we'll pass correct phase value into cos calculation below
            // compute cos(2*pi*C/4096) where C is the reordered phase
            // choose C_phase_source: if gd[0]==0 then C=gc else C=ga
            if (gd[0] == 1'b0) begin
                c_phase = (2.0 * 3.14159265358979323846 * gc) / 4096.0;
            end else begin
                c_phase = (2.0 * 3.14159265358979323846 * ga) / 4096.0;
            end
            cos_r = $cos(c_phase);
            // quantize cos to match LUT behavior (Q1.12 scale factor 4096)
            cos_i = $rtoi($floor(cos_r * 4096.0 + ((cos_r >= 0.0) ? 0.5 : -0.5)));
            cos_q = cos_i / 4096.0;
            // numerator: A*B*cos
            num_r = a_r * b_r * cos_q;
            // denominator: (A + d) * 2^12 per original formula
            den_r = (a_r + d_r) * 4096.0;
            if (den_r == 0.0) begin
                y_r = 0.0;
            end else begin
                y_r = num_r / den_r;
            end
            golden_compute = y_r;
        end
    endfunction

    // Mirror DUT's d generation (same logic)
    always @(posedge clk) begin
        if (reset) begin
            tb_d_shift <= 12'd0;
            tb_d_pending <= 12'd0;
            tb_d <= 12'd0;
            tb_pending_valid <= 1'b0;
            tb_bit_cnt <= 4'd0;
        end else begin
            if (tb_pending_valid) begin
                tb_d <= tb_d_pending;
            end
            tb_pending_valid <= 1'b0;
            tb_d_shift <= {tb_d_shift[10:0], e};
            if (tb_bit_cnt == 4'd11) begin
                tb_d_pending <= {tb_d_shift[10:0], e};
                tb_pending_valid <= 1'b1;
                tb_bit_cnt <= 4'd0;
            end else begin
                tb_bit_cnt <= tb_bit_cnt + 4'd1;
            end
        end
    end

    // On each posedge, compute golden for current inputs and push into FIFO.
    // Circular buffer: wp writes every cycle, rp reads LATENCY cycles behind.
    // When rp advances (compare phase), wp also advanced this cycle, so count stays same.
    always @(posedge clk) begin
        cycle_cnt = cycle_cnt + 1;
        if (reset) begin
            fifo_wp = 0;
            fifo_rp = 0;
            fifo_count = 0;
            settle_cnt = 3;
        end else begin
            // --- write: always push new golden result ---
            expected_fifo[fifo_wp] <= golden_compute(a, b, tb_d, c);
            a_fifo[fifo_wp] <= a;
            b_fifo[fifo_wp] <= b;
            c_fifo[fifo_wp] <= c;
            d_fifo[fifo_wp] <= tb_d;
            fifo_wp = (fifo_wp + 1) % FIFO_DEPTH;

            // --- read & compare: starts after LATENCY entries accumulated ---
            if (fifo_count >= LATENCY) begin
                real y_real, exp_real, diff, abs_err;
                y_real = $itor($signed(y)) / 4096.0;
                exp_real = expected_fifo[fifo_rp];
                diff = y_real - exp_real;
                abs_err = (diff < 0.0) ? -diff : diff;

                expected_y_q = $rtoi($floor(exp_real * 4096.0 + ((exp_real >= 0.0) ? 0.5 : -0.5)));
                cmp_a <= a_fifo[fifo_rp];
                cmp_b <= b_fifo[fifo_rp];
                cmp_c <= c_fifo[fifo_rp];
                cmp_d <= d_fifo[fifo_rp];
                cmp_active <= 1'b1;

                if (a_fifo[fifo_rp] != prev_a || b_fifo[fifo_rp] != prev_b ||
                    c_fifo[fifo_rp] != prev_c || d_fifo[fifo_rp] != prev_d) begin
                    trans_cnt = trans_cnt + 1;
                    settle_cnt = 0;
                    prev_a = a_fifo[fifo_rp]; prev_b = b_fifo[fifo_rp];
                    prev_c = c_fifo[fifo_rp]; prev_d = d_fifo[fifo_rp];
                end else if (settle_cnt < 3)
                    settle_cnt = settle_cnt + 1;

                if (settle_cnt >= 3 && abs_err > eps) begin
                    mismatch_flag <= 1'b1;
                    if (abs_err > big_eps) big_errors = big_errors + 1;
                    if (errors < MAX_ERRORS) begin
                        $display("Time: %0t a: %0d , b: %0d , c: %0d , d: %0d , y: %0f , expected: %0f , abs_error: %0e",
                                 $time, a_fifo[fifo_rp], b_fifo[fifo_rp], c_fifo[fifo_rp], d_fifo[fifo_rp], y_real, exp_real, abs_err);
                    end
                    errors = errors + 1;
                end else begin
                    mismatch_flag <= 1'b0;
                end

                // advance read pointer: wp+1 and rp+1 cancel, count unchanged
                fifo_rp = (fifo_rp + 1) % FIFO_DEPTH;
            end else begin
                cmp_active <= 1'b0;
                mismatch_flag <= 1'b0;
                // still filling buffer: only wp advanced, count grows
                fifo_count = fifo_count + 1;
            end
        end
    end

    // Utility tasks
    task tb_reset_pulse(input integer cycles);
        begin
            reset <= 1;
            for (reset_i=0; reset_i<cycles; reset_i=reset_i+1) @(negedge clk);
            reset <= 0;
            @(negedge clk);
        end
    endtask

    task tb_write_d_bits(input [11:0] bits);
        begin
            for (write_i=0; write_i<12; write_i=write_i+1) begin
                e <= bits[11 - write_i];
                @(negedge clk);
            end
            e <= 0;
            repeat(11) @(negedge clk);
        end
    endtask

    // Scenario runner
    initial begin
        // init
        a = 0; b = 0; c = 0; e = 0; reset = 1;
        tb_d_shift = 0; tb_d_pending = 0; tb_d = 0; tb_pending_valid = 0; tb_bit_cnt = 0;
        fifo_wp = 0; fifo_rp = 0; cycle_cnt = 0; errors = 0; big_errors = 0; trans_cnt = 0;
        prev_a = 0; prev_b = 0; prev_c = 0; prev_d = 0; settle_cnt = 3;

        // 1) reset on-power: keep reset for 4 cycles
        tb_reset_pulse(4);
        @(negedge clk);

        // 2) release reset then write a d pattern and check first effective cycle
        tb_write_d_bits(12'hA5A);
        a <= 12'd100; b <= 12'd200; c <= 12'd512;
        @(negedge clk);

        // 3) during operation, assert reset to check d write discard
        // start writing a new d then assert reset in middle
        fork
            begin
                tb_write_d_bits(12'hFFF);
            end
            begin
                repeat (5) @(negedge clk);
                reset <= 1;
                @(negedge clk);
                reset <= 0;
            end
        join
        // reset interrupted the write; restart a fresh d write to realign
        // TB and RTL state machines after the reset event
        tb_write_d_bits(12'hFFF);

        // 4) test both d[0] = 0 and d[0] = 1 permutations
        // generate two sequences with different LSBs
        // case A: d LSB 0
        tb_write_d_bits(12'h2AA);
        a <= 12'd1; b <= 12'd2; c <= 12'd0;
        @(negedge clk);
        // case B: d LSB 1
        tb_write_d_bits(12'h2AB);
        a <= 12'd3; b <= 12'd4; c <= 12'd1024;
        @(negedge clk);

        // 5) d boundary switch: write new d right after old becomes effective
        tb_write_d_bits(12'h0FF);
        @(negedge clk);
        tb_write_d_bits(12'hF00);
        @(negedge clk);

        // 6) while new d not complete, computation uses old d -> covered by above sequences

        // 7) test special a/b/c patterns
        a <= 12'd0; b <= 12'd0; c <= 12'd0; @(negedge clk);
        a <= 12'd1; b <= 12'd1; c <= 12'd1; @(negedge clk);
        a <= 12'hFFF; b <= 12'hFFF; c <= 12'hFFF; @(negedge clk);
        a <= 12'ha5a; b <= 12'h5a5; c <= 12'h123; @(negedge clk);

        // 8-9) test values causing cos positive/negative and saturation
        a <= 12'd4000; b <= 12'd4000; c <= 12'd1024; @(negedge clk);
        a <= 12'd4095; b <= 12'd4095; c <= 12'd0; @(negedge clk);
        a <= 12'd4095; b <= 12'd4095; c <= 12'd2048; @(negedge clk);

        // 10) random inputs at least 1000 groups
        for (rand_i=0; rand_i<1200; rand_i=rand_i+1) begin
            rand_a = $urandom_range(0, 4095);
            rand_b = $urandom_range(0, 4095);
            rand_c = $urandom_range(0, 4095);
            // write a random d by serializing
            rand_d = $urandom_range(0, 4095);
            tb_write_d_bits(rand_d);
            a <= rand_a; b <= rand_b; c <= rand_c;
            @(negedge clk);
        end

        // let few cycles flush
        repeat (10) @(posedge clk);

        // Summary
        $display("========================================");
        $display("Test finished.");
        $display("Total cycles:          %0d", cycle_cnt);
        $display("Data transitions:      %0d", trans_cnt);
        $display("Total errors (>1e-4):  %0d", errors);
        $display("  Big errors (>1e-3):  %0d", big_errors);
        $display("  Small errors (<=1e-3): %0d", errors - big_errors);
        $display("========================================");
        if (big_errors == 0) $display("ALL BIG ERRORS PASSED");
        else $display("FAILED with %0d big mismatches", big_errors);
        $finish;
    end
endmodule
