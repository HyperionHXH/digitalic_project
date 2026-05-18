// simple pipelined restoring divider: one shift-and-subtract per stage
// latency = WIDTH cycles, throughput = 1 result/cycle

module calc_div #(
    parameter WIDTH = 38
) (
    input  wire                 clk,
    input  wire                 reset,
    input  wire                 valid_in,
    input  wire [WIDTH-1:0]     numerator,
    input  wire [12:0]          denominator,
    output wire                 valid_out,
    output wire [WIDTH-1:0]     quotient
);

    reg [WIDTH-1:0]   rem_pipe [0:WIDTH];
    reg [WIDTH-1:0]   num_pipe [0:WIDTH];
    reg               val_pipe [0:WIDTH];
    reg [WIDTH-1:0]   quot_acc [0:WIDTH];
    reg [WIDTH-1:0]   dbg_num_in [0:WIDTH];
    reg [12:0]        den_pipe [0:WIDTH];     // denominator delayed through pipeline

    integer i;

    always @(posedge clk) begin
        if (reset) begin
            for (i = 0; i <= WIDTH; i = i + 1) begin
                rem_pipe[i]   <= 0;
                num_pipe[i]   <= 0;
                val_pipe[i]   <= 0;
                quot_acc[i]   <= 0;
                dbg_num_in[i] <= 0;
                den_pipe[i]   <= 0;
            end
        end else begin
            // stage 0: load
            val_pipe[0]   <= valid_in;
            num_pipe[0]   <= numerator;
            rem_pipe[0]   <= 0;
            quot_acc[0]   <= 0;
            dbg_num_in[0] <= numerator;
            den_pipe[0]   <= denominator;

            // stages 1..WIDTH: one bit per stage (MSB first)
            for (i = 0; i < WIDTH; i = i + 1) begin
                val_pipe[i+1]   <= val_pipe[i];
                dbg_num_in[i+1] <= dbg_num_in[i];
                den_pipe[i+1]   <= den_pipe[i];

                // use pipelined denominator so each division uses a consistent pair
                if ({rem_pipe[i][WIDTH-2:0], num_pipe[i][WIDTH-1]} >= den_pipe[i]) begin
                    rem_pipe[i+1] <= {rem_pipe[i][WIDTH-2:0], num_pipe[i][WIDTH-1]} - den_pipe[i];
                    quot_acc[i+1] <= {quot_acc[i][WIDTH-2:0], 1'b1};
                end else begin
                    rem_pipe[i+1] <= {rem_pipe[i][WIDTH-2:0], num_pipe[i][WIDTH-1]};
                    quot_acc[i+1] <= {quot_acc[i][WIDTH-2:0], 1'b0};
                end
                num_pipe[i+1] <= {num_pipe[i][WIDTH-2:0], 1'b0};
            end
        end
    end

    assign valid_out = val_pipe[WIDTH];
    assign quotient  = quot_acc[WIDTH];

endmodule
