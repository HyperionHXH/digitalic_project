module calc_core (
    input  wire        clk,
    input  wire        reset,
    input  wire [11:0] a_in,
    input  wire [11:0] b_in,
    input  wire [11:0] d_in,
    input  wire signed [13:0] cos_s,
    output reg  signed [12:0] y_out
);

    reg [11:0] a_d1, b_d1, d_d1;
    reg signed [13:0] cos_d1;

    wire        mul1_valid;
    wire [23:0] mul1_product;

    reg [11:0] a_delay [0:12];
    reg [11:0] d_delay [0:12];
    reg signed [13:0] cos_delay1 [0:12];

    reg [23:0] ab_mul_s2;
    reg [12:0] ad_sum_s2;
    reg signed [13:0] cos_s2;

    wire        mul2_valid;
    wire [38:0] mul2_product;

    reg [12:0] ad_sum_delay [0:14];

    wire        div_valid_out;
    wire [38:0] div_quotient_abs;

    reg [55:0] sign_pipe;
    wire signed [38:0] div_quotient;
    assign div_quotient = sign_pipe[55] ? -$signed(div_quotient_abs) : $signed(div_quotient_abs);

    integer i;

    always @(posedge clk) begin
        if (reset) begin
            a_d1 <= 0; b_d1 <= 0; d_d1 <= 0; cos_d1 <= 0;
            for (i = 0; i <= 12; i = i + 1) begin
                a_delay[i] <= 0; d_delay[i] <= 0; cos_delay1[i] <= 0;
            end
            ab_mul_s2 <= 0; ad_sum_s2 <= 0; cos_s2 <= 0;
            for (i = 0; i <= 14; i = i + 1) ad_sum_delay[i] <= 0;
            sign_pipe <= 0;
            y_out <= 0;
        end else begin
            a_d1 <= a_in; b_d1 <= b_in; d_d1 <= d_in; cos_d1 <= cos_s;

            a_delay[0] <= a_d1; d_delay[0] <= d_d1; cos_delay1[0] <= cos_d1;
            for (i = 0; i < 12; i = i + 1) begin
                a_delay[i+1] <= a_delay[i]; d_delay[i+1] <= d_delay[i];
                cos_delay1[i+1] <= cos_delay1[i];
            end

            ab_mul_s2 <= mul1_product;
            ad_sum_s2 <= a_delay[12] + d_delay[12];
            cos_s2 <= cos_delay1[12];

            ad_sum_delay[0] <= ad_sum_s2;
            for (i = 0; i < 14; i = i + 1)
                ad_sum_delay[i+1] <= ad_sum_delay[i];

            sign_pipe <= {sign_pipe[54:0], cos_s2[13]};

            if (div_valid_out) begin
                if ($signed(div_quotient) > 39'sd16777215)
                    y_out <= 13'sd4095;
                else if ($signed(div_quotient) < -39'sd16777216)
                    y_out <= -13'sd4096;
                else
                    y_out <= $signed(div_quotient[24:12]);
            end
        end
    end

    calc_mul #(.A_WIDTH(12), .B_WIDTH(12)) u_mul1 (
        .clk(clk), .reset(reset), .valid_in(~reset),
        .a_in(a_d1), .b_in(b_d1), .valid_out(mul1_valid), .product(mul1_product)
    );

    calc_mul #(.A_WIDTH(25), .B_WIDTH(14)) u_mul2 (
        .clk(clk), .reset(reset), .valid_in(~reset),
        .a_in({1'b0, ab_mul_s2}),
        .b_in(cos_s2[13] ? (~cos_s2 + 1'b1) : cos_s2),
        .valid_out(mul2_valid), .product(mul2_product)
    );

    calc_div #(.WIDTH(39)) u_div (
        .clk(clk), .reset(reset), .valid_in(mul2_valid),
        .numerator(mul2_product), .denominator(ad_sum_delay[14]),
        .valid_out(div_valid_out), .quotient(div_quotient_abs)
    );

endmodule
