`timescale 1ns/1ps
// 顶层：连接按键/拨码、交通控制核心、方向灯和数码管扫描显示。
// CLOCK_HZ and polarities MUST be set from the board manual before downloading.
module traffic_top #(
    parameter CLOCK_HZ=6000000,
    parameter DEBOUNCE_CYCLES=120000,
    parameter SCAN_DIV=6000,
    parameter LED_ACTIVE_LOW=0,
    parameter SEG_ACTIVE_LOW=0,
    parameter DIGIT_ACTIVE_LOW=0,
    parameter KEY_ACTIVE_LOW=1
)(
    input wire clk,
    input wire reset_n,
    input wire [1:0] emergency_keys,
    input wire adaptive_switch,
    input wire left_display_switch,
    input wire [7:0] demand_switches,
    output wire [11:0] leds,
    output wire [7:0] segments,
    output wire [7:0] digit_select
);
    function integer bits;
        input integer n;
        begin bits=1; while ((2 ** bits) < n) bits=bits+1; end
    endfunction
    localparam SECOND_W=bits(CLOCK_HZ), SCAN_W=bits(SCAN_DIV);
    localparam FILTER_DIV=(CLOCK_HZ >= 1000) ? CLOCK_HZ/1000 : 1;
    localparam FILTER_STABLE=(DEBOUNCE_CYCLES+FILTER_DIV-1)/FILTER_DIV;
    reg [1:0] reset_pipe;
    wire rst=reset_pipe[1];
    always @(posedge clk or negedge reset_n)
        if (!reset_n) reset_pipe <= 2'b11;
        else reset_pipe <= {reset_pipe[0],1'b0};

    // controls[1:0] 紧急键，2动态配时，3左转显示，11:4四组车流需求。
    wire [11:0] controls;
    wire [1:0] key_pressed=KEY_ACTIVE_LOW ? ~emergency_keys : emergency_keys;
    input_filter #(.WIDTH(12),.STABLE_CYCLES(FILTER_STABLE),.SAMPLE_DIV(FILTER_DIV)) filter(
        .clk(clk),.rst(rst),
        .raw({demand_switches,left_display_switch,adaptive_switch,key_pressed}),
        .filtered(controls));

    reg [SECOND_W-1:0] second_count;
    // 分频得到每秒使能；不另造时钟，供核心倒计时使用。
    wire tick_s=(second_count == CLOCK_HZ-1);
    wire blink=(second_count < CLOCK_HZ/2);
    always @(posedge clk) begin
        if (rst || tick_s) second_count <= 0;
        else second_count <= second_count + 1'b1;
    end
    wire [3:0] green, yellow, red, right_green, countdown_valid;
    wire [27:0] countdown;
    wire [1:0] movement, stage, pending;
    wire [6:0] remaining;
    wire urgent, schedule_valid;
    traffic_core core(.clk(clk),.rst(rst),.tick_s(tick_s),
        .adaptive(controls[2]),.demand(controls[11:4]),.emergency_req(controls[1:0]),
        .green(green),.yellow(yellow),.red(red),.right_green(right_green),
        .movement(movement),.stage(stage),.remaining(remaining),
        .emergency_active(urgent),.pending(pending),.schedule_valid(schedule_valid),
        .countdown(countdown),.countdown_valid(countdown_valid));

    // 每方向三灯依次为直行、左转、右转。亮表示停车，灭表示通行，黄灯闪烁。
    // 南北共用相位、东西共用相位；右转灯按课程要求常绿（灭）。
    wire [3:0] stop=red | (yellow & {4{blink}});
    wire [11:0] led_on={1'b0,stop[3],stop[2],1'b0,stop[1],stop[0],
                         1'b0,stop[3],stop[2],1'b0,stop[1],stop[0]};
    assign leds=LED_ACTIVE_LOW ? ~led_on : led_on;

    // 八位数码管采用快速轮流扫描，人眼看到四组稳定的两位倒计时。
    reg [SCAN_W-1:0] scan_count;
    reg [2:0] digit;
    reg blank;
    reg [7:0] segment_on;
    wire [1:0] selected_movement={~digit[1],controls[3]};
    wire [6:0] value=countdown[selected_movement*7 +: 7];
    wire value_valid=countdown_valid[selected_movement];
    reg [3:0] decimal;
    reg [6:0] quotient, remainder;
    reg [7:0] decoded;
    always @* begin
        quotient=value/7'd10;
        remainder=value%7'd10;
        decimal=digit[0] ? quotient[3:0] : remainder[3:0];
        // Segment order: {DP,G,F,E,D,C,B,A}; bit one means illuminated.
        case(decimal)
            0: decoded=8'h3f; 1: decoded=8'h06; 2: decoded=8'h5b;
            3: decoded=8'h4f; 4: decoded=8'h66; 5: decoded=8'h6d;
            6: decoded=8'h7d; 7: decoded=8'h07; 8: decoded=8'h7f;
            9: decoded=8'h6f; default: decoded=8'h40;
        endcase
        if (!value_valid) decoded=8'h40;
        // Decimal points mark left-turn view on the units positions.
        if (controls[3] && !digit[0]) decoded=decoded | 8'h80;
    end
    always @(posedge clk) begin
        if (rst) begin scan_count<=0; digit<=0; blank<=1; segment_on<=0; end
        else if (scan_count == SCAN_DIV-1) begin
            scan_count<=0; digit<=digit+1'b1; blank<=1;
        end else begin
            scan_count<=scan_count+1'b1;
            if (scan_count == 0) segment_on<=decoded;
            if (scan_count == 1) blank<=0;
        end
    end
    wire [7:0] digit_on=blank ? 8'b0 : (8'b1 << digit);
    assign digit_select=DIGIT_ACTIVE_LOW ? ~digit_on : digit_on;
    assign segments=SEG_ACTIVE_LOW ? ~segment_on : segment_on;
endmodule
