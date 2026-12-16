`timescale 1ns/1ps
module tb_traffic_core;
    reg clk = 0;
    always #5 clk = ~clk;
    reg rst = 1, tick_s = 0, adaptive = 0;
    reg [7:0] demand = 0;
    reg [1:0] req = 0;
    wire [1:0] movement, stage, pending;
    wire [6:0] remaining;
    wire [3:0] green, yellow, red, right_green, valid;
    wire active, schedule_valid;
    wire [27:0] countdown;
    integer checks = 0;
    integer ticks = 0;
    integer i, j, duration;
    integer seed = 1923;
    integer seen_normal = 0, seen_urgent = 0;
    integer phase_start [0:3];
    integer pos, target, expected_count, urgent_streak, normal_grants;
    reg [1:0] previous_stage;
    reg [31:0] rng;
    traffic_core dut(.clk(clk), .rst(rst), .tick_s(tick_s),
        .adaptive(adaptive), .demand(demand), .emergency_req(req),
        .movement(movement), .stage(stage), .remaining(remaining),
        .green(green), .yellow(yellow), .red(red), .right_green(right_green),
        .emergency_active(active), .pending(pending),
        .schedule_valid(schedule_valid), .countdown(countdown), .countdown_valid(valid));

    task check;
        input condition;
        input [511:0] label;
        begin
            checks = checks + 1;
            if (condition !== 1'b1) begin
                $display("FAIL tick=%0d %0s movement=%0d stage=%0d rem=%0d pending=%b",
                    ticks, label, movement, stage, remaining, pending);
                $fatal(1);
            end
        end
    endtask

    task safety;
        begin
            check((green & (green - 1'b1)) == 0, "mutually exclusive green");
            check((yellow & (yellow - 1'b1)) == 0, "mutually exclusive yellow");
            check((green & yellow) == 0, "no green/yellow overlap");
            check((green | yellow | red) == 15, "all movements have a color");
            check(remaining >= 1 && remaining <= 99, "remaining range and no extra zero");
            check(right_green == 15, "right turn always green");
            check((stage == 0 && green == (1 << movement) && yellow == 0) ||
                  (stage == 1 && yellow == (1 << movement) && green == 0) ||
                  (stage == 2 && green == 0 && yellow == 0), "stage/color consistency");
        end
    endtask

    task step;
        begin
            @(negedge clk); tick_s = 1;
            @(posedge clk); #1;
            ticks = ticks + 1;
            safety;
            $fdisplay(trace, "%0d,%0d,%0d,%0d,%0b,%0b,%0b,%0d,%0d,%0d,%0d,%0h,%0h,%0b",
                ticks, movement, stage, remaining, green, yellow, active,
                countdown[6:0], countdown[13:7], countdown[20:14], countdown[27:21],
                valid, pending, schedule_valid);
            @(negedge clk); tick_s = 0;
            @(posedge clk); #1;
        end
    endtask

    task reset;
        begin
            @(negedge clk); rst = 1; req = 0;
            @(posedge clk); #1;
            check(stage == 2 && green == 0 && remaining == 1, "reset all red");
            @(negedge clk); rst = 0;
        end
    endtask

    task pulse;
        input [1:0] bits;
        begin
            @(negedge clk); req = bits;
            @(posedge clk); #1;
            @(negedge clk); req = 0;
            @(posedge clk); #1;
            check((pending & bits) == bits, "request captured without second tick");
        end
    endtask

    integer trace;
    initial begin
        trace = $fopen("traffic_trace.csv", "w");
        $fdisplay(trace, "tick,movement,stage,remaining,green,yellow,urgent,c0,c1,c2,c3,valid,pending,schedule_valid");
        $dumpfile("traffic_core.vcd");
        $dumpvars(0, tb_traffic_core);
        reset;
        step;
        check(movement == 0 && stage == 0 && remaining == 12, "start normal cycle");
        check(countdown[13:7] == 16 && countdown[20:14] == 26 && countdown[27:21] == 42,
              "red countdown includes green yellow and all-red");
        for (i = 0; i < 4; i = i + 1) begin
            duration = (i % 2 == 0) ? 12 : 6;
            check(movement == i && stage == 0 && remaining == duration, "normal phase start");
            for (j = duration; j > 1; j = j - 1) begin
                check(remaining == j, "green second decrement");
                step;
            end
            check(remaining == 1 && stage == 0, "green last second");
            step;
            for (j = 3; j > 0; j = j - 1) begin
                check(stage == 1 && remaining == j && movement == i, "yellow duration");
                step;
            end
            check(stage == 2 && remaining == 1, "clearance duration");
            step;
        end
        check(movement == 0 && stage == 0, "full normal cycle wraps");
        $display("PASS normal cycle and exact countdown");

        // Independent 52-second calendar for every normal red countdown.
        phase_start[0]=0; phase_start[1]=16; phase_start[2]=26; phase_start[3]=42;
        for (pos=0; pos<52; pos=pos+1) begin
            for (target=0; target<4; target=target+1) begin
                if (target == movement && stage != 2) expected_count=remaining;
                else expected_count=(phase_start[target]-pos+52)%52;
                check(valid[target] && countdown[target*7 +: 7] == expected_count,
                      "calendar countdown at every normal second");
            end
            step;
        end
        $display("PASS full-cycle independent red countdown calendar");

        adaptive = 1; demand = 8'b11_10_01_11;
        check(dut.plan[0] == 12, "demand does not change committed current plan");
        for (j = 0; j < 52; j = j + 1) step;
        check(movement == 0 && stage == 0 && remaining == 18, "adaptive at cycle boundary");
        check(dut.plan[0] == 18 && dut.plan[1] == 8 && dut.plan[2] == 16 && dut.plan[3] == 12,
              "all movement demand levels update");
        $display("PASS demand levels and cycle plan commitment");

        adaptive = 0; demand = 0; reset; step;
        pulse(2'b11);
        check(schedule_valid == 0, "pending invalidates red prediction");
        step; check(stage == 0 && remaining == 11, "minimum green second one");
        step; check(stage == 0 && remaining == 10, "minimum green second two");
        step; check(stage == 1 && remaining == 3, "preempt only after minimum green");
        step; step; step;
        check(stage == 2, "urgent clearance");
        step;
        check(active && movement == 0 && remaining == 8 && pending == 2, "simultaneous NS first");
        for (j = 0; j < 12; j = j + 1) step;
        check(active && movement == 2 && remaining == 8 && pending == 0, "simultaneous EW next");
        for (j = 0; j < 12; j = j + 1) step;
        check(!active && movement == 1 && remaining == 6, "resume next normal movement");
        $display("PASS safe preemption simultaneous requests and normal resume");

        reset; @(negedge clk); req = 2;
        for (j = 0; j < 110; j = j + 1) begin
            step;
            if (active && stage == 0 && remaining == 8) seen_urgent = seen_urgent + 1;
        end
        check(seen_urgent == 1, "held request does not retrigger");
        reset; step; pulse(1);
        for (j = 0; j < 8; j = j + 1) step;
        check(active, "urgent entered before reset");
        reset;
        check(pending == 0 && !active, "reset cancels urgent and pending");
        $display("PASS held request and reset during emergency");

        reset; step;
        urgent_streak=0; normal_grants=0;
        for (j=0; j<180; j=j+1) begin
            pulse(3);
            previous_stage=stage;
            step;
            if (stage == 0 && previous_stage == 2) begin
                if (active) urgent_streak=urgent_streak+1;
                else begin urgent_streak=0; normal_grants=normal_grants+1; end
                check(urgent_streak <= 2, "maximum two urgent grants under flood");
            end
        end
        check(normal_grants >= 4, "normal service continues under sustained urgent requests");
        $display("PASS sustained requests and bounded urgent grant streak");

        // Deterministic stress; gate gaps exercise clock-enable behavior too.
        for (j = 0; j < 2000; j = j + 1) begin
            @(negedge clk);
            rng = $random(seed);
            req = (rng[4:0] == 0) ? rng[6:5] : 0;
            adaptive = rng[7]; demand = rng[15:8];
            step;
            if (stage == 0 && !active) seen_normal = seen_normal | (1 << movement);
        end
        check(seen_normal == 15, "all normal movements served under stress");
        $display("PASS deterministic stress");
        $display("ALL PASS checks=%0d ticks=%0d", checks, ticks);
        $fclose(trace);
        $finish;
    end
    initial begin #1000000; $fatal(1, "simulation watchdog"); end
endmodule
