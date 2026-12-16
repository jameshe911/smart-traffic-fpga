`timescale 1ns/1ps
module input_filter #(parameter WIDTH=1, parameter STABLE_CYCLES=20000, parameter SAMPLE_DIV=1)(
    input wire clk, input wire rst,
    input wire [WIDTH-1:0] raw,
    output reg [WIDTH-1:0] filtered
);
    function integer bits;
        input integer n;
        begin bits = 1; while ((2 ** bits) < n) bits = bits + 1; end
    endfunction
    localparam CW = bits(STABLE_CYCLES);
    localparam SW = bits(SAMPLE_DIV);
    reg [SW-1:0] sample_count;
    wire sample_tick=(sample_count == SAMPLE_DIV-1);
    reg [WIDTH-1:0] sync1, sync2;
    reg [CW-1:0] count [0:WIDTH-1];
    integer i;
    always @(posedge clk) begin
        if (rst) begin
            sync1 <= 0; sync2 <= 0; filtered <= 0;
            sample_count <= 0;
            for (i=0; i<WIDTH; i=i+1) count[i] <= 0;
        end else begin
            sync1 <= raw; sync2 <= sync1;
            if (sample_tick) sample_count <= 0;
            else sample_count <= sample_count + 1'b1;
            if (sample_tick) for (i=0; i<WIDTH; i=i+1) begin
                if (sync2[i] == filtered[i]) count[i] <= 0;
                else if (count[i] == STABLE_CYCLES-1) begin
                    filtered[i] <= sync2[i]; count[i] <= 0;
                end else count[i] <= count[i] + 1'b1;
            end
        end
    end
endmodule
