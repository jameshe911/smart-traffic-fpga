`timescale 1ns/1ps
// 交通控制核心：tick_s 每来一次代表一秒，状态和倒计时在此更新。
// Verilog-2001. All inputs are synchronous to clk; tick_s is a clock enable.
module traffic_core #(
    parameter [6:0] BASE_STRAIGHT = 7'd12,
    parameter [6:0] BASE_LEFT = 7'd6,
    parameter [6:0] LEVEL_STEP = 7'd2,
    parameter [6:0] MIN_GREEN = 7'd3,
    parameter [6:0] MAX_GREEN = 7'd18,
    parameter [6:0] YELLOW = 7'd3,
    parameter [6:0] ALL_RED = 7'd1,
    parameter [6:0] EMERGENCY_GREEN = 7'd8
)(
    input wire clk,
    input wire rst,
    input wire tick_s,
    input wire adaptive,
    input wire [7:0] demand,
    input wire [1:0] emergency_req,
    output reg [1:0] movement,
    output reg [1:0] stage,
    output reg [6:0] remaining,
    output reg [3:0] green,
    output reg [3:0] yellow,
    output wire [3:0] red,
    output wire [3:0] right_green,
    output reg emergency_active,
    output reg [1:0] pending,
    output wire schedule_valid,
    output wire [27:0] countdown,
    output wire [3:0] countdown_valid
);
    // movement：0南北直行，1南北左转，2东西直行，3东西左转。
    // stage：G绿灯，Y黄灯，R全红清空。
    localparam G = 2'd0, Y = 2'd1, R = 2'd2;
    localparam [6:0] YELLOW_S = YELLOW, RED_S = ALL_RED;
    localparam [6:0] URGENT_S = EMERGENCY_GREEN;
    localparam [10:0] TRANSITION_S = {4'b0,YELLOW} + {4'b0,ALL_RED};
    reg [6:0] plan [0:3];
    reg [6:0] elapsed;
    reg [1:0] normal_next;
    reg [1:0] req_d;
    reg last_grant;
    reg [1:0] urgent_run;
    integer k;
    wire [1:0] requests = pending | (emergency_req & ~req_d);
    wire grant_ew = requests[1] && (!requests[0] || !last_grant);
    assign right_green = 4'b1111;
    assign red = ~(green | yellow);
    assign schedule_valid = !emergency_active && (requests == 0);

    function [6:0] green_length;
        input is_left;
        input [1:0] level;
        input use_adaptive;
        integer value;
        begin
            // 基础时长 + 需求档位×步长，再限制在最小/最大绿灯范围内。
            value = is_left ? BASE_LEFT : BASE_STRAIGHT;
            if (use_adaptive) value = value + level * LEVEL_STEP;
            if (value < MIN_GREEN) value = MIN_GREEN;
            if (value > MAX_GREEN) value = MAX_GREEN;
            green_length = value[6:0];
        end
    endfunction

    // 主状态机：普通相位循环运行；紧急请求先安全清空，再获得优先绿灯。
    always @(posedge clk) begin
        if (rst) begin
            // Start with an all-red clearance, then start movement zero.
            movement <= 3;
            stage <= R;
            remaining <= RED_S;
            elapsed <= 0;
            normal_next <= 0;
            req_d <= 0;
            pending <= 0;
            emergency_active <= 0;
            last_grant <= 1;
            urgent_run <= 0;
            for (k = 0; k < 4; k = k + 1)
                plan[k] <= green_length(k[0], 0, 0);
        end else begin
            req_d <= emergency_req;
            pending <= requests;
            if (tick_s) begin
                if (stage == G) begin
                    if (remaining == 1 ||
                        (!emergency_active && requests != 0 &&
                         elapsed + 1 >= MIN_GREEN)) begin
                        stage <= Y;
                        remaining <= YELLOW_S;
                        elapsed <= 0;
                        if (!emergency_active) normal_next <= movement + 2'd1;
                    end else begin
                        remaining <= remaining - 1'b1;
                        elapsed <= elapsed + 1'b1;
                    end
                end else if (remaining > 1) begin
                    remaining <= remaining - 1'b1;
                end else if (stage == Y) begin
                    stage <= R;
                    remaining <= RED_S;
                end else begin
                    stage <= G;
                    elapsed <= 0;
                    // At most two consecutive urgent grants, then a normal phase.
                    if (requests != 0 && urgent_run < 2) begin
                        movement <= grant_ew ? 2'd2 : 2'd0;
                        remaining <= URGENT_S;
                        emergency_active <= 1;
                        pending <= requests & (grant_ew ? 2'b01 : 2'b10);
                        last_grant <= grant_ew;
                        urgent_run <= urgent_run + 1'b1;
                    end else begin
                        movement <= normal_next;
                        emergency_active <= 0;
                        urgent_run <= 0;
                        // 只在一轮普通周期起点更新整套配时，避免周期中途改计划。
                        // Commit a complete plan only at the normal cycle boundary.
                        if (normal_next == 0) begin
                            for (k = 0; k < 4; k = k + 1)
                                plan[k] <= green_length(k[0], demand[k*2 +: 2], adaptive);
                            remaining <= green_length(0, demand[1:0], adaptive);
                        end else remaining <= plan[normal_next];
                    end
                end
            end
        end
    end

    always @* begin
        green = 0;
        yellow = 0;
        if (stage == G) green[movement] = 1'b1;
        if (stage == Y) yellow[movement] = 1'b1;
    end

    // 预测各方向下次绿灯剩余时间。紧急插队后受影响的等待时间无法准确预测，
    // 因此 countdown_valid 会令对应数码管显示横杠。
    // Predict the next green from the committed normal plan. During preemption,
    // affected red countdowns are unavailable; the display must show dashes.
    genvar n;`timescale 1ns/1ps
// 交通控制核心：tick_s 每来一次代表一秒，状态和倒计时在此更新。
// Verilog-2001. All inputs are synchronous to clk; tick_s is a clock enable.
module traffic_core #(
    parameter [6:0] BASE_STRAIGHT = 7'd12,
    parameter [6:0] BASE_LEFT = 7'd6,
    parameter [6:0] LEVEL_STEP = 7'd2,
    parameter [6:0] MIN_GREEN = 7'd3,
    parameter [6:0] MAX_GREEN = 7'd18,
    parameter [6:0] YELLOW = 7'd3,
    parameter [6:0] ALL_RED = 7'd1,
    parameter [6:0] EMERGENCY_GREEN = 7'd8
)(
    input wire clk,
    input wire rst,
    input wire tick_s,
    input wire adaptive,
    input wire [7:0] demand,
    input wire [1:0] emergency_req,
    output reg [1:0] movement,
    output reg [1:0] stage,
    output reg [6:0] remaining,
    output reg [3:0] green,
    output reg [3:0] yellow,
    output wire [3:0] red,
    output wire [3:0] right_green,
    output reg emergency_active,
    output reg [1:0] pending,
    output wire schedule_valid,
    output wire [27:0] countdown,
    output wire [3:0] countdown_valid
);
    // movement：0南北直行，1南北左转，2东西直行，3东西左转。
    // stage：G绿灯，Y黄灯，R全红清空。
    localparam G = 2'd0, Y = 2'd1, R = 2'd2;
    localparam [6:0] YELLOW_S = YELLOW, RED_S = ALL_RED;
    localparam [6:0] URGENT_S = EMERGENCY_GREEN;
    localparam [10:0] TRANSITION_S = {4'b0,YELLOW} + {4'b0,ALL_RED};
    reg [6:0] plan [0:3];
    reg [6:0] elapsed;
    reg [1:0] normal_next;
    reg [1:0] req_d;
    reg last_grant;
    reg [1:0] urgent_run;
    integer k;
    wire [1:0] requests = pending | (emergency_req & ~req_d);
    wire grant_ew = requests[1] && (!requests[0] || !last_grant);
    assign right_green = 4'b1111;
    assign red = ~(green | yellow);
    assign schedule_valid = !emergency_active && (requests == 0);

    function [6:0] green_length;
        input is_left;
        input [1:0] level;
        input use_adaptive;
        integer value;
        begin
            // 基础时长 + 需求档位×步长，再限制在最小/最大绿灯范围内。
            value = is_left ? BASE_LEFT : BASE_STRAIGHT;
            if (use_adaptive) value = value + level * LEVEL_STEP;
            if (value < MIN_GREEN) value = MIN_GREEN;
            if (value > MAX_GREEN) value = MAX_GREEN;
            green_length = value[6:0];
        end
    endfunction

    // 主状态机：普通相位循环运行；紧急请求先安全清空，再获得优先绿灯。
    always @(posedge clk) begin
        if (rst) begin
            // Start with an all-red clearance, then start movement zero.
            movement <= 3;
            stage <= R;
            remaining <= RED_S;
            elapsed <= 0;
            normal_next <= 0;
            req_d <= 0;
            pending <= 0;
            emergency_active <= 0;
            last_grant <= 1;
            urgent_run <= 0;
            for (k = 0; k < 4; k = k + 1)
                plan[k] <= green_length(k[0], 0, 0);
        end else begin
            req_d <= emergency_req;
            pending <= requests;
            if (tick_s) begin
                if (stage == G) begin
                    if (remaining == 1 ||
                        (!emergency_active && requests != 0 &&
                         elapsed + 1 >= MIN_GREEN)) begin
                        stage <= Y;
                        remaining <= YELLOW_S;
                        elapsed <= 0;
                        if (!emergency_active) normal_next <= movement + 2'd1;
                    end else begin
                        remaining <= remaining - 1'b1;
                        elapsed <= elapsed + 1'b1;
                    end
                end else if (remaining > 1) begin
                    remaining <= remaining - 1'b1;
                end else if (stage == Y) begin
                    stage <= R;
                    remaining <= RED_S;
                end else begin
                    stage <= G;
                    elapsed <= 0;
                    // At most two consecutive urgent grants, then a normal phase.
                    if (requests != 0 && urgent_run < 2) begin
                        movement <= grant_ew ? 2'd2 : 2'd0;
                        remaining <= URGENT_S;
                        emergency_active <= 1;
                        pending <= requests & (grant_ew ? 2'b01 : 2'b10);
                        last_grant <= grant_ew;
                        urgent_run <= urgent_run + 1'b1;
                    end else begin
                        movement <= normal_next;
                        emergency_active <= 0;
                        urgent_run <= 0;
                        // 只在一轮普通周期起点更新整套配时，避免周期中途改计划。
                        // Commit a complete plan only at the normal cycle boundary.
                        if (normal_next == 0) begin
                            for (k = 0; k < 4; k = k + 1)
                                plan[k] <= green_length(k[0], demand[k*2 +: 2], adaptive);
                            remaining <= green_length(0, demand[1:0], adaptive);
                        end else remaining <= plan[normal_next];
                    end
                end
            end
        end
    end

    always @* begin
        green = 0;
        yellow = 0;
        if (stage == G) green[movement] = 1'b1;
        if (stage == Y) yellow[movement] = 1'b1;
    end

    // 预测各方向下次绿灯剩余时间。紧急插队后受影响的等待时间无法准确预测，
    // 因此 countdown_valid 会令对应数码管显示横杠。
    // Predict the next green from the committed normal plan. During preemption,
    // affected red countdowns are unavailable; the display must show dashes.
    genvar n;
    generate for (n = 0; n < 4; n = n + 1) begin : counters
        localparam [1:0] SELF = n[1:0], P1 = SELF+2'd1, P2 = SELF+2'd2, P3 = SELF+2'd3;
        reg [10:0] sum;
        reg [6:0] seconds;
        reg valid;
        always @* begin
            sum = remaining;
            if (stage == G && movement == n) begin
                seconds = remaining;
                if (!emergency_active && requests != 0) begin
                    if (elapsed >= MIN_GREEN) seconds = 1;
                    else if (MIN_GREEN - elapsed < remaining)
                        seconds = MIN_GREEN[6:0] - elapsed;
                end
                valid = 1;
            end else if (stage == Y && movement == n) begin
                seconds = remaining;
                valid = 1;
            end else begin
                if (stage == G) sum = sum + YELLOW + ALL_RED;
                if (stage == Y) sum = sum + ALL_RED;
                case (movement)
                    SELF: sum = sum + plan[P1] + plan[P2] + plan[P3] + 11'd3*TRANSITION_S;
                    P1: sum = sum + plan[P2] + plan[P3] + 11'd2*TRANSITION_S;
                    P2: sum = sum + plan[P3] + TRANSITION_S;
                    default: sum = sum;
                endcase
                seconds = (sum > 99) ? 7'd99 : sum[6:0];
                valid = schedule_valid && sum <= 99;
                // The next cycle's demand has not been committed yet. A changed
                // mode/level makes countdowns crossing that boundary unavailable.
                if ((adaptive && demand != 0) || plan[0] != BASE_STRAIGHT ||
                    plan[1] != BASE_LEFT || plan[2] != BASE_STRAIGHT ||
                    plan[3] != BASE_LEFT) begin
                    if (n <= movement) valid = 0;
                end
            end
        end
        assign countdown[n*7 +: 7] = seconds;
        assign countdown_valid[n] = valid;
    end endgenerate
endmodule`timescale 1ns/1ps
// 交通控制核心：tick_s 每来一次代表一秒，状态和倒计时在此更新。
// Verilog-2001. All inputs are synchronous to clk; tick_s is a clock enable.
module traffic_core #(
    parameter [6:0] BASE_STRAIGHT = 7'd12,
    parameter [6:0] BASE_LEFT = 7'd6,
    parameter [6:0] LEVEL_STEP = 7'd2,
    parameter [6:0] MIN_GREEN = 7'd3,
    parameter [6:0] MAX_GREEN = 7'd18,
    parameter [6:0] YELLOW = 7'd3,
    parameter [6:0] ALL_RED = 7'd1,
    parameter [6:0] EMERGENCY_GREEN = 7'd8
)(
    input wire clk,
    input wire rst,
    input wire tick_s,
    input wire adaptive,
    input wire [7:0] demand,
    input wire [1:0] emergency_req,
    output reg [1:0] movement,
    output reg [1:0] stage,
    output reg [6:0] remaining,
    output reg [3:0] green,
    output reg [3:0] yellow,
    output wire [3:0] red,
    output wire [3:0] right_green,
    output reg emergency_active,
    output reg [1:0] pending,
    output wire schedule_valid,
    output wire [27:0] countdown,
    output wire [3:0] countdown_valid
);
    // movement：0南北直行，1南北左转，2东西直行，3东西左转。
    // stage：G绿灯，Y黄灯，R全红清空。
    localparam G = 2'd0, Y = 2'd1, R = 2'd2;
    localparam [6:0] YELLOW_S = YELLOW, RED_S = ALL_RED;
    localparam [6:0] URGENT_S = EMERGENCY_GREEN;
    localparam [10:0] TRANSITION_S = {4'b0,YELLOW} + {4'b0,ALL_RED};
    reg [6:0] plan [0:3];
    reg [6:0] elapsed;
    reg [1:0] normal_next;
    reg [1:0] req_d;
    reg last_grant;
    reg [1:0] urgent_run;
    integer k;
    wire [1:0] requests = pending | (emergency_req & ~req_d);
    wire grant_ew = requests[1] && (!requests[0] || !last_grant);
    assign right_green = 4'b1111;
    assign red = ~(green | yellow);
    assign schedule_valid = !emergency_active && (requests == 0);

    function [6:0] green_length;
        input is_left;
        input [1:0] level;
        input use_adaptive;
        integer value;
        begin
            // 基础时长 + 需求档位×步长，再限制在最小/最大绿灯范围内。
            value = is_left ? BASE_LEFT : BASE_STRAIGHT;
            if (use_adaptive) value = value + level * LEVEL_STEP;
            if (value < MIN_GREEN) value = MIN_GREEN;
            if (value > MAX_GREEN) value = MAX_GREEN;
            green_length = value[6:0];
        end
    endfunction

    // 主状态机：普通相位循环运行；紧急请求先安全清空，再获得优先绿灯。
    always @(posedge clk) begin
        if (rst) begin
            // Start with an all-red clearance, then start movement zero.
            movement <= 3;
            stage <= R;
            remaining <= RED_S;
            elapsed <= 0;
            normal_next <= 0;
            req_d <= 0;
            pending <= 0;
            emergency_active <= 0;
            last_grant <= 1;
            urgent_run <= 0;
            for (k = 0; k < 4; k = k + 1)
                plan[k] <= green_length(k[0], 0, 0);
        end else begin
            req_d <= emergency_req;
            pending <= requests;
            if (tick_s) begin
                if (stage == G) begin
                    if (remaining == 1 ||
                        (!emergency_active && requests != 0 &&
                         elapsed + 1 >= MIN_GREEN)) begin
                        stage <= Y;
                        remaining <= YELLOW_S;
                        elapsed <= 0;
                        if (!emergency_active) normal_next <= movement + 2'd1;
                    end else begin
                        remaining <= remaining - 1'b1;
                        elapsed <= elapsed + 1'b1;
                    end
                end else if (remaining > 1) begin
                    remaining <= remaining - 1'b1;
                end else if (stage == Y) begin
                    stage <= R;
                    remaining <= RED_S;
                end else begin
                    stage <= G;
                    elapsed <= 0;
                    // At most two consecutive urgent grants, then a normal phase.
                    if (requests != 0 && urgent_run < 2) begin
                        movement <= grant_ew ? 2'd2 : 2'd0;
                        remaining <= URGENT_S;
                        emergency_active <= 1;
                        pending <= requests & (grant_ew ? 2'b01 : 2'b10);
                        last_grant <= grant_ew;
                        urgent_run <= urgent_run + 1'b1;
                    end else begin
                        movement <= normal_next;
                        emergency_active <= 0;
                        urgent_run <= 0;
                        // 只在一轮普通周期起点更新整套配时，避免周期中途改计划。
                        // Commit a complete plan only at the normal cycle boundary.
                        if (normal_next == 0) begin
                            for (k = 0; k < 4; k = k + 1)
                                plan[k] <= green_length(k[0], demand[k*2 +: 2], adaptive);
                            remaining <= green_length(0, demand[1:0], adaptive);
                        end else remaining <= plan[normal_next];
                    end
                end
            end
        end
    end

    always @* begin
        green = 0;
        yellow = 0;
        if (stage == G) green[movement] = 1'b1;
        if (stage == Y) yellow[movement] = 1'b1;
    end

    // 预测各方向下次绿灯剩余时间。紧急插队后受影响的等待时间无法准确预测，
    // 因此 countdown_valid 会令对应数码管显示横杠。
    // Predict the next green from the committed normal plan. During preemption,
    // affected red countdowns are unavailable; the display must show dashes.
    genvar n;
    generate for (n = 0; n < 4; n = n + 1) begin : counters
        localparam [1:0] SELF = n[1:0], P1 = SELF+2'd1, P2 = SELF+2'd2, P3 = SELF+2'd3;
        reg [10:0] sum;
        reg [6:0] seconds;
        reg valid;
        always @* begin
            sum = remaining;
            if (stage == G && movement == n) begin
                seconds = remaining;
                if (!emergency_active && requests != 0) begin
                    if (elapsed >= MIN_GREEN) seconds = 1;
                    else if (MIN_GREEN - elapsed < remaining)
                        seconds = MIN_GREEN[6:0] - elapsed;
                end
                valid = 1;
            end else if (stage == Y && movement == n) begin
                seconds = remaining;
                valid = 1;
            end else begin
                if (stage == G) sum = sum + YELLOW + ALL_RED;
                if (stage == Y) sum = sum + ALL_RED;
                case (movement)
                    SELF: sum = sum + plan[P1] + plan[P2] + plan[P3] + 11'd3*TRANSITION_S;
                    P1: sum = sum + plan[P2] + plan[P3] + 11'd2*TRANSITION_S;
                    P2: sum = sum + plan[P3] + TRANSITION_S;
                    default: sum = sum;
                endcase
                seconds = (sum > 99) ? 7'd99 : sum[6:0];
                valid = schedule_valid && sum <= 99;
                // The next cycle's demand has not been committed yet. A changed
                // mode/level makes countdowns crossing that boundary unavailable.
                if ((adaptive && demand != 0) || plan[0] != BASE_STRAIGHT ||
                    plan[1] != BASE_LEFT || plan[2] != BASE_STRAIGHT ||
                    plan[3] != BASE_LEFT) begin
                    if (n <= movement) valid = 0;
                end
            end
        end
        assign countdown[n*7 +: 7] = seconds;
        assign countdown_valid[n] = valid;
    end endgenerate
endmodule`timescale 1ns/1ps
// 交通控制核心：tick_s 每来一次代表一秒，状态和倒计时在此更新。
// Verilog-2001. All inputs are synchronous to clk; tick_s is a clock enable.
module traffic_core #(
    parameter [6:0] BASE_STRAIGHT = 7'd12,
    parameter [6:0] BASE_LEFT = 7'd6,
    parameter [6:0] LEVEL_STEP = 7'd2,
    parameter [6:0] MIN_GREEN = 7'd3,
    parameter [6:0] MAX_GREEN = 7'd18,
    parameter [6:0] YELLOW = 7'd3,
    parameter [6:0] ALL_RED = 7'd1,
    parameter [6:0] EMERGENCY_GREEN = 7'd8
)(
    input wire clk,
    input wire rst,
    input wire tick_s,
    input wire adaptive,
    input wire [7:0] demand,
    input wire [1:0] emergency_req,
    output reg [1:0] movement,
    output reg [1:0] stage,
    output reg [6:0] remaining,
    output reg [3:0] green,
    output reg [3:0] yellow,
    output wire [3:0] red,
    output wire [3:0] right_green,
    output reg emergency_active,
    output reg [1:0] pending,
    output wire schedule_valid,
    output wire [27:0] countdown,
    output wire [3:0] countdown_valid
);
    // movement：0南北直行，1南北左转，2东西直行，3东西左转。
    // stage：G绿灯，Y黄灯，R全红清空。
    localparam G = 2'd0, Y = 2'd1, R = 2'd2;
    localparam [6:0] YELLOW_S = YELLOW, RED_S = ALL_RED;
    localparam [6:0] URGENT_S = EMERGENCY_GREEN;
    localparam [10:0] TRANSITION_S = {4'b0,YELLOW} + {4'b0,ALL_RED};
    reg [6:0] plan [0:3];
    reg [6:0] elapsed;
    reg [1:0] normal_next;
    reg [1:0] req_d;
    reg last_grant;
    reg [1:0] urgent_run;
    integer k;
    wire [1:0] requests = pending | (emergency_req & ~req_d);
    wire grant_ew = requests[1] && (!requests[0] || !last_grant);
    assign right_green = 4'b1111;
    assign red = ~(green | yellow);
    assign schedule_valid = !emergency_active && (requests == 0);

    function [6:0] green_length;
        input is_left;
        input [1:0] level;
        input use_adaptive;
        integer value;
        begin
            // 基础时长 + 需求档位×步长，再限制在最小/最大绿灯范围内。
            value = is_left ? BASE_LEFT : BASE_STRAIGHT;
            if (use_adaptive) value = value + level * LEVEL_STEP;
            if (value < MIN_GREEN) value = MIN_GREEN;
            if (value > MAX_GREEN) value = MAX_GREEN;
            green_length = value[6:0];
        end
    endfunction

    // 主状态机：普通相位循环运行；紧急请求先安全清空，再获得优先绿灯。
    always @(posedge clk) begin
        if (rst) begin
            // Start with an all-red clearance, then start movement zero.
            movement <= 3;
            stage <= R;
            remaining <= RED_S;
            elapsed <= 0;
            normal_next <= 0;
            req_d <= 0;
            pending <= 0;
            emergency_active <= 0;
            last_grant <= 1;
            urgent_run <= 0;
            for (k = 0; k < 4; k = k + 1)
                plan[k] <= green_length(k[0], 0, 0);
        end else begin
            req_d <= emergency_req;
            pending <= requests;
            if (tick_s) begin
                if (stage == G) begin
                    if (remaining == 1 ||
                        (!emergency_active && requests != 0 &&
                         elapsed + 1 >= MIN_GREEN)) begin
                        stage <= Y;
                        remaining <= YELLOW_S;
                        elapsed <= 0;
                        if (!emergency_active) normal_next <= movement + 2'd1;
                    end else begin
                        remaining <= remaining - 1'b1;
                        elapsed <= elapsed + 1'b1;
                    end
                end else if (remaining > 1) begin
                    remaining <= remaining - 1'b1;
                end else if (stage == Y) begin
                    stage <= R;
                    remaining <= RED_S;
                end else begin
                    stage <= G;
                    elapsed <= 0;
                    // At most two consecutive urgent grants, then a normal phase.
                    if (requests != 0 && urgent_run < 2) begin
                        movement <= grant_ew ? 2'd2 : 2'd0;
                        remaining <= URGENT_S;
                        emergency_active <= 1;
                        pending <= requests & (grant_ew ? 2'b01 : 2'b10);
                        last_grant <= grant_ew;
                        urgent_run <= urgent_run + 1'b1;
                    end else begin
                        movement <= normal_next;
                        emergency_active <= 0;
                        urgent_run <= 0;
                        // 只在一轮普通周期起点更新整套配时，避免周期中途改计划。
                        // Commit a complete plan only at the normal cycle boundary.
                        if (normal_next == 0) begin
                            for (k = 0; k < 4; k = k + 1)
                                plan[k] <= green_length(k[0], demand[k*2 +: 2], adaptive);
                            remaining <= green_length(0, demand[1:0], adaptive);
                        end else remaining <= plan[normal_next];
                    end
                end
            end
        end
    end

    always @* begin
        green = 0;
        yellow = 0;
        if (stage == G) green[movement] = 1'b1;
        if (stage == Y) yellow[movement] = 1'b1;
    end

    // 预测各方向下次绿灯剩余时间。紧急插队后受影响的等待时间无法准确预测，
    // 因此 countdown_valid 会令对应数码管显示横杠。
    // Predict the next green from the committed normal plan. During preemption,
    // affected red countdowns are unavailable; the display must show dashes.
    genvar n;
    generate for (n = 0; n < 4; n = n + 1) begin : counters
        localparam [1:0] SELF = n[1:0], P1 = SELF+2'd1, P2 = SELF+2'd2, P3 = SELF+2'd3;
        reg [10:0] sum;
        reg [6:0] seconds;
        reg valid;
        always @* begin
            sum = remaining;
            if (stage == G && movement == n) begin
                seconds = remaining;
                if (!emergency_active && requests != 0) begin
                    if (elapsed >= MIN_GREEN) seconds = 1;
                    else if (MIN_GREEN - elapsed < remaining)
                        seconds = MIN_GREEN[6:0] - elapsed;
                end
                valid = 1;
            end else if (stage == Y && movement == n) begin
                seconds = remaining;
                valid = 1;
            end else begin
                if (stage == G) sum = sum + YELLOW + ALL_RED;
                if (stage == Y) sum = sum + ALL_RED;
                case (movement)
                    SELF: sum = sum + plan[P1] + plan[P2] + plan[P3] + 11'd3*TRANSITION_S;
                    P1: sum = sum + plan[P2] + plan[P3] + 11'd2*TRANSITION_S;
                    P2: sum = sum + plan[P3] + TRANSITION_S;
                    default: sum = sum;
                endcase
                seconds = (sum > 99) ? 7'd99 : sum[6:0];
                valid = schedule_valid && sum <= 99;
                // The next cycle's demand has not been committed yet. A changed
                // mode/level makes countdowns crossing that boundary unavailable.
                if ((adaptive && demand != 0) || plan[0] != BASE_STRAIGHT ||
                    plan[1] != BASE_LEFT || plan[2] != BASE_STRAIGHT ||
                    plan[3] != BASE_LEFT) begin
                    if (n <= movement) valid = 0;
                end
            end
        end
        assign countdown[n*7 +: 7] = seconds;
        assign countdown_valid[n] = valid;
    end endgenerate
endmodule`timescale 1ns/1ps
// 交通控制核心：tick_s 每来一次代表一秒，状态和倒计时在此更新。
// Verilog-2001. All inputs are synchronous to clk; tick_s is a clock enable.
module traffic_core #(
    parameter [6:0] BASE_STRAIGHT = 7'd12,
    parameter [6:0] BASE_LEFT = 7'd6,
    parameter [6:0] LEVEL_STEP = 7'd2,
    parameter [6:0] MIN_GREEN = 7'd3,
    parameter [6:0] MAX_GREEN = 7'd18,
    parameter [6:0] YELLOW = 7'd3,
    parameter [6:0] ALL_RED = 7'd1,
    parameter [6:0] EMERGENCY_GREEN = 7'd8
)(
    input wire clk,
    input wire rst,
    input wire tick_s,
    input wire adaptive,
    input wire [7:0] demand,
    input wire [1:0] emergency_req,
    output reg [1:0] movement,
    output reg [1:0] stage,
    output reg [6:0] remaining,
    output reg [3:0] green,
    output reg [3:0] yellow,
    output wire [3:0] red,
    output wire [3:0] right_green,
    output reg emergency_active,
    output reg [1:0] pending,
    output wire schedule_valid,
    output wire [27:0] countdown,
    output wire [3:0] countdown_valid
);
    // movement：0南北直行，1南北左转，2东西直行，3东西左转。
    // stage：G绿灯，Y黄灯，R全红清空。
    localparam G = 2'd0, Y = 2'd1, R = 2'd2;
    localparam [6:0] YELLOW_S = YELLOW, RED_S = ALL_RED;
    localparam [6:0] URGENT_S = EMERGENCY_GREEN;
    localparam [10:0] TRANSITION_S = {4'b0,YELLOW} + {4'b0,ALL_RED};
    reg [6:0] plan [0:3];
    reg [6:0] elapsed;
    reg [1:0] normal_next;
    reg [1:0] req_d;
    reg last_grant;
    reg [1:0] urgent_run;
    integer k;
    wire [1:0] requests = pending | (emergency_req & ~req_d);
    wire grant_ew = requests[1] && (!requests[0] || !last_grant);
    assign right_green = 4'b1111;
    assign red = ~(green | yellow);
    assign schedule_valid = !emergency_active && (requests == 0);

    function [6:0] green_length;
        input is_left;
        input [1:0] level;
        input use_adaptive;
        integer value;
        begin
            // 基础时长 + 需求档位×步长，再限制在最小/最大绿灯范围内。
            value = is_left ? BASE_LEFT : BASE_STRAIGHT;
            if (use_adaptive) value = value + level * LEVEL_STEP;
            if (value < MIN_GREEN) value = MIN_GREEN;
            if (value > MAX_GREEN) value = MAX_GREEN;
            green_length = value[6:0];
        end
    endfunction

    // 主状态机：普通相位循环运行；紧急请求先安全清空，再获得优先绿灯。
    always @(posedge clk) begin
        if (rst) begin
            // Start with an all-red clearance, then start movement zero.
            movement <= 3;
            stage <= R;
            remaining <= RED_S;
            elapsed <= 0;
            normal_next <= 0;
            req_d <= 0;
            pending <= 0;
            emergency_active <= 0;
            last_grant <= 1;
            urgent_run <= 0;
            for (k = 0; k < 4; k = k + 1)
                plan[k] <= green_length(k[0], 0, 0);
        end else begin
            req_d <= emergency_req;
            pending <= requests;
            if (tick_s) begin
                if (stage == G) begin
                    if (remaining == 1 ||
                        (!emergency_active && requests != 0 &&
                         elapsed + 1 >= MIN_GREEN)) begin
                        stage <= Y;
                        remaining <= YELLOW_S;
                        elapsed <= 0;
                        if (!emergency_active) normal_next <= movement + 2'd1;
                    end else begin
                        remaining <= remaining - 1'b1;
                        elapsed <= elapsed + 1'b1;
                    end
                end else if (remaining > 1) begin
                    remaining <= remaining - 1'b1;
                end else if (stage == Y) begin
                    stage <= R;
                    remaining <= RED_S;
                end else begin
                    stage <= G;
                    elapsed <= 0;
                    // At most two consecutive urgent grants, then a normal phase.
                    if (requests != 0 && urgent_run < 2) begin
                        movement <= grant_ew ? 2'd2 : 2'd0;
                        remaining <= URGENT_S;
                        emergency_active <= 1;
                        pending <= requests & (grant_ew ? 2'b01 : 2'b10);
                        last_grant <= grant_ew;
                        urgent_run <= urgent_run + 1'b1;
                    end else begin
                        movement <= normal_next;
                        emergency_active <= 0;
                        urgent_run <= 0;
                        // 只在一轮普通周期起点更新整套配时，避免周期中途改计划。
                        // Commit a complete plan only at the normal cycle boundary.
                        if (normal_next == 0) begin
                            for (k = 0; k < 4; k = k + 1)
                                plan[k] <= green_length(k[0], demand[k*2 +: 2], adaptive);
                            remaining <= green_length(0, demand[1:0], adaptive);
                        end else remaining <= plan[normal_next];
                    end
                end
            end
        end
    end

    always @* begin
        green = 0;
        yellow = 0;
        if (stage == G) green[movement] = 1'b1;
        if (stage == Y) yellow[movement] = 1'b1;
    end

    // 预测各方向下次绿灯剩余时间。紧急插队后受影响的等待时间无法准确预测，
    // 因此 countdown_valid 会令对应数码管显示横杠。
    // Predict the next green from the committed normal plan. During preemption,
    // affected red countdowns are unavailable; the display must show dashes.
    genvar n;
    generate for (n = 0; n < 4; n = n + 1) begin : counters
        localparam [1:0] SELF = n[1:0], P1 = SELF+2'd1, P2 = SELF+2'd2, P3 = SELF+2'd3;
        reg [10:0] sum;
        reg [6:0] seconds;
        reg valid;
        always @* begin
            sum = remaining;
            if (stage == G && movement == n) begin
                seconds = remaining;
                if (!emergency_active && requests != 0) begin
                    if (elapsed >= MIN_GREEN) seconds = 1;
                    else if (MIN_GREEN - elapsed < remaining)
                        seconds = MIN_GREEN[6:0] - elapsed;
                end
                valid = 1;
            end else if (stage == Y && movement == n) begin
                seconds = remaining;
                valid = 1;
            end else begin
                if (stage == G) sum = sum + YELLOW + ALL_RED;
                if (stage == Y) sum = sum + ALL_RED;
                case (movement)
                    SELF: sum = sum + plan[P1] + plan[P2] + plan[P3] + 11'd3*TRANSITION_S;
                    P1: sum = sum + plan[P2] + plan[P3] + 11'd2*TRANSITION_S;
                    P2: sum = sum + plan[P3] + TRANSITION_S;
                    default: sum = sum;
                endcase
                seconds = (sum > 99) ? 7'd99 : sum[6:0];
                valid = schedule_valid && sum <= 99;
                // The next cycle's demand has not been committed yet. A changed
                // mode/level makes countdowns crossing that boundary unavailable.
                if ((adaptive && demand != 0) || plan[0] != BASE_STRAIGHT ||
                    plan[1] != BASE_LEFT || plan[2] != BASE_STRAIGHT ||
                    plan[3] != BASE_LEFT) begin
                    if (n <= movement) valid = 0;
                end
            end
        end
        assign countdown[n*7 +: 7] = seconds;
        assign countdown_valid[n] = valid;
    end endgenerate
endmodule
    generate for (n = 0; n < 4; n = n + 1) begin : counters
        localparam [1:0] SELF = n[1:0], P1 = SELF+2'd1, P2 = SELF+2'd2, P3 = SELF+2'd3;
        reg [10:0] sum;
        reg [6:0] seconds;
        reg valid;
        always @* begin
            sum = remaining;
            if (stage == G && movement == n) begin
                seconds = remaining;
                if (!emergency_active && requests != 0) begin
                    if (elapsed >= MIN_GREEN) seconds = 1;
                    else if (MIN_GREEN - elapsed < remaining)
                        seconds = MIN_GREEN[6:0] - elapsed;
                end
                valid = 1;
            end else if (stage == Y && movement == n) begin
                seconds = remaining;
                valid = 1;
            end else begin
                if (stage == G) sum = sum + YELLOW + ALL_RED;
                if (stage == Y) sum = sum + ALL_RED;
                case (movement)
                    SELF: sum = sum + plan[P1] + plan[P2] + plan[P3] + 11'd3*TRANSITION_S;
                    P1: sum = sum + plan[P2] + plan[P3] + 11'd2*TRANSITION_S;
                    P2: sum = sum + plan[P3] + TRANSITION_S;
                    default: sum = sum;
                endcase
                seconds = (sum > 99) ? 7'd99 : sum[6:0];
                valid = schedule_valid && sum <= 99;
                // The next cycle's demand has not been committed yet. A changed
                // mode/level makes countdowns crossing that boundary unavailable.
                if ((adaptive && demand != 0) || plan[0] != BASE_STRAIGHT ||
                    plan[1] != BASE_LEFT || plan[2] != BASE_STRAIGHT ||
                    plan[3] != BASE_LEFT) begin
                    if (n <= movement) valid = 0;
                end
            end
        end
        assign countdown[n*7 +: 7] = seconds;
        assign countdown_valid[n] = valid;
    end endgenerate
endmodule