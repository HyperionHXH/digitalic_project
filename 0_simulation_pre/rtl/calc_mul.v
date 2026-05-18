// pipelined shift-add multiplier (right-shift partial product)
// throughput: 1 result/cycle, latency: B_WIDTH cycles
// each stage: 1 conditional add (A_WIDTH+1 bits) → extract LSB → shift right
// a_in, b_in are both captured into the pipeline so each stage uses its own copy

module calc_mul #(
    parameter A_WIDTH = 25,    // multiplicand width
    parameter B_WIDTH = 14     // multiplier width
) (
    input  wire                    clk,
    input  wire                    reset,
    input  wire                    valid_in,
    input  wire [A_WIDTH-1:0]      a_in,      // multiplicand (unsigned)
    input  wire [B_WIDTH-1:0]      b_in,      // multiplier (unsigned)
    output wire                    valid_out,
    output wire [A_WIDTH+B_WIDTH-1:0] product  // full product
);

    localparam P_WIDTH = A_WIDTH + B_WIDTH;

    reg [A_WIDTH:0]   partial [0:B_WIDTH];   // accumulator, extra bit for carry
    reg [B_WIDTH-1:0] mult_sr [0:B_WIDTH];   // multiplier shift register
    reg [B_WIDTH-1:0] lsb_acc [0:B_WIDTH];   // collected product LSBs
    reg [A_WIDTH-1:0] a_pipe  [0:B_WIDTH];   // multiplicand delay pipe
    reg               valid   [0:B_WIDTH];

    integer i;

    always @(posedge clk) begin
        if (reset) begin
            for (i = 0; i <= B_WIDTH; i = i + 1) begin
                partial[i] <= 0;
                mult_sr[i] <= 0;
                lsb_acc[i] <= 0;
                a_pipe[i]  <= 0;
                valid[i]   <= 0;
            end
        end else begin
            // stage 0: load all inputs into the pipe
            valid[0]   <= valid_in;
            partial[0] <= 0;
            mult_sr[0] <= b_in;
            lsb_acc[0] <= 0;
            a_pipe[0]  <= a_in;

            // stages 1..B_WIDTH: one multiplier bit per stage, LSB first
            for (i = 0; i < B_WIDTH; i = i + 1) begin
                valid[i+1]   <= valid[i];
                mult_sr[i+1] <= mult_sr[i] >> 1;
                a_pipe[i+1]  <= a_pipe[i];

                // use the multiplicand captured with THIS multiplier
                if (mult_sr[i][0]) begin
                    // sum = partial + a_pipe; LSB = xor (no carry into bit0)
                    partial[i+1] <= (partial[i] + a_pipe[i]) >> 1;
                    lsb_acc[i+1] <= {(partial[i][0] ^ a_pipe[i][0]), lsb_acc[i][B_WIDTH-1:1]};
                end else begin
                    partial[i+1] <= partial[i] >> 1;
                    lsb_acc[i+1] <= {partial[i][0], lsb_acc[i][B_WIDTH-1:1]};
                end
            end
        end
    end

    assign valid_out = valid[B_WIDTH];
    assign product   = {partial[B_WIDTH][A_WIDTH-1:0], lsb_acc[B_WIDTH]};

endmodule
