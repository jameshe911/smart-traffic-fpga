`timescale 1ns/1ps
// Hardware bring-up only: measure the real clock before accepting seconds.
module traffic_board (
    input wire clk, reset_n,
    input wire [1:0] emergency_keys,
    input wire [7:0] demand_switches,
    input wire adaptive_switch, left_display_switch,
    input wire segment_invert, digit_invert, display_enable,
    output wire [11:0] leds,
    output wire [7:0] segments, digit_select,
    output wire [3:0] debug_leds
);
    wire [7:0] seg, sel;
    traffic_top #(.CLOCK_HZ(6000000), .DEBOUNCE_CYCLES(120000),
        .SCAN_DIV(6000), .LED_ACTIVE_LOW(0), .SEG_ACTIVE_LOW(0),
        .DIGIT_ACTIVE_LOW(0), .KEY_ACTIVE_LOW(1)) system_inst (
        .clk(clk), .reset_n(reset_n), .emergency_keys(emergency_keys),
        .adaptive_switch(adaptive_switch), .left_display_switch(left_display_switch),
        .demand_switches(demand_switches), .leds(leds),
        .segments(seg), .digit_select(sel)
    );
    assign segments = display_enable ? (seg ^ {8{segment_invert}}) : 8'bz;
    assign digit_select = display_enable ? (sel ^ {8{digit_invert}}) : 8'bz;
    reg [22:0] heartbeat;
    always @(posedge clk or negedge reset_n)
        if (!reset_n) heartbeat <= 0;
        else heartbeat <= heartbeat + 1'b1;
    // Y4 toggles every 2^22 source clocks; Y5/Y6/Y7 mirror K0/K1/K7.
    assign debug_leds = {reset_n, emergency_keys[1], emergency_keys[0], heartbeat[22]};
endmodule
