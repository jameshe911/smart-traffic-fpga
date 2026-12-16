`timescale 1ns/1ps
module tb_traffic_top;
    reg clk=0; always #5 clk=~clk;
    reg reset_n=0;
    reg [1:0] emergency_keys=3;
    reg adaptive_switch=0, left_display_switch=0;
    reg [7:0] demand_switches=0;
    wire [11:0] leds;
    wire [7:0] segments, digit_select;
    integer checks=0, i, seen=0, last_digit=-1, tick_count=0;
    integer cycle=0, previous_tick=-1;
    reg [1:0] last_stage;
    traffic_top #(.CLOCK_HZ(80),.DEBOUNCE_CYCLES(3),.SCAN_DIV(4)) dut(
        .clk(clk),.reset_n(reset_n),.emergency_keys(emergency_keys),
        .adaptive_switch(adaptive_switch),.left_display_switch(left_display_switch),
        .demand_switches(demand_switches),.leds(leds),.segments(segments),.digit_select(digit_select));
    task check;
        input condition;
        input [511:0] label;
        begin checks=checks+1; if(condition !== 1'b1) begin
            $display("FAIL top %0s",label); $fatal(1); end end
    endtask
    task clocks;
        input integer n;
        begin for(i=0;i<n;i=i+1) begin @(posedge clk); #1; end end
    endtask
    always @(posedge clk) begin
        if (!dut.rst) begin
            cycle=cycle+1;
            if (dut.tick_s) begin
                if (previous_tick >= 0) check(cycle-previous_tick == 80,"one tick per CLOCK_HZ");
                previous_tick=cycle; tick_count=tick_count+1;
            end
        end
        #1;
        if (!dut.rst) begin
            check((digit_select & (digit_select-1'b1)) == 0,"one-hot-or-blank digit scan");
            check(leds[2] == 0 && leds[5] == 0 && leds[8] == 0 && leds[11] == 0,"right LEDs off");
            if (digit_select != 0) seen=seen | digit_select;
            if (last_digit >= 0 && dut.digit != last_digit)
                check(digit_select == 0,"blank before digit change");
            last_digit=dut.digit;
            if (dut.stage == 1)
                check(leds[dut.movement[1] ? (dut.movement[0] ? 4 : 3) : (dut.movement[0] ? 1 : 0)] == dut.blink,
                      "yellow maps to blink");
        end
    end
    initial begin
        clocks(4); @(negedge clk); reset_n=1;
        clocks(100);
        check(seen == 255,"all eight digits scan");
        check(dut.stage == 0 && dut.movement == 0,"divider starts core");
        // Short bounce must not become a latched emergency.
        @(negedge clk); emergency_keys=2; clocks(1);
        @(negedge clk); emergency_keys=3; clocks(8);
        check(dut.pending == 0,"short key bounce filtered");
        @(negedge clk); emergency_keys=1; clocks(10);
        check(dut.pending == 2,"debounced EW request captured");
        @(negedge clk); emergency_keys=3;
        clocks(700);
        check(dut.urgent && dut.movement == 2,"integrated urgent path");
        @(negedge clk); left_display_switch=1; adaptive_switch=1; demand_switches=8'hff;
        clocks(40);
        check(dut.controls[11:2] == 10'h3ff,"switch settings filtered");
        check(dut.decoded[7] == !dut.digit[0],"left view decimal marker");
        @(negedge clk); reset_n=0; clocks(4);
        check(dut.stage == 2 && dut.green == 0,"integrated reset");
        check(tick_count >= 10,"multiple seconds tested");
        $display("ALL PASS top checks=%0d ticks=%0d",checks,tick_count);
        $finish;
    end
    initial begin #1000000; $fatal(1,"top watchdog"); end
endmodule
