module function_gen (
    input  wire        clk,
    input  wire        reset,
    input  wire [11:0] a,
    input  wire [11:0] b,
    input  wire [11:0] c,
    input  wire        e,
    output wire [12:0] y
);

    reg [11:0] d_shift, d_pending, d;
    reg        pending_valid;
    reg [3:0]  bit_cnt;

    always @(posedge clk) begin
        if (reset) begin
            d_shift <= 0; d_pending <= 0; d <= 0;
            pending_valid <= 0; bit_cnt <= 0;
        end else begin
            if (pending_valid) d <= d_pending;
            pending_valid <= 1'b0;
            d_shift <= {d_shift[10:0], e};
            if (bit_cnt == 4'd11) begin
                d_pending <= {d_shift[10:0], e};
                pending_valid <= 1'b1;
                bit_cnt <= 4'd0;
            end else
                bit_cnt <= bit_cnt + 4'd1;
        end
    end

    reg [11:0] A_reg, B_reg, C_reg, D_reg;
    reg [11:0] A_d1, B_d1, D_d1;
    wire signed [13:0] cos_val;

    always @(posedge clk) begin
        if (reset) begin
            A_reg <= 0; B_reg <= 0; C_reg <= 0; D_reg <= 0;
            A_d1 <= 0; B_d1 <= 0; D_d1 <= 0;
        end else begin
            D_reg <= d;
            if (d[0] == 1'b0) begin
                A_reg <= a; B_reg <= b; C_reg <= c;
            end else begin
                A_reg <= b; B_reg <= c; C_reg <= a;
            end
            A_d1 <= A_reg; B_d1 <= B_reg; D_d1 <= D_reg;
        end
    end

    calc_cos u_cos (
        .clk     (clk),
        .phase   (C_reg),
        .cos_val (cos_val)
    );

    calc_core u_core (
        .clk    (clk),
        .reset  (reset),
        .a_in   (A_d1),
        .b_in   (B_d1),
        .d_in   (D_d1),
        .cos_s  (cos_val),
        .y_out  (y)
    );

endmodule
