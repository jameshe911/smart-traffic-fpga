# SmartTraffic-FPGA 设计说明

> 本文的接口、参数、行为与数据全部取自仓库内 RTL、testbench、脚本与验证记录；缺失信息以「待补充」标注。

## 1. 设计目标与约束

- **目标器件**：Altera FLEX 10K `EPF10K20TC144-3`（EDA-I 教学板）。
- **工具链**：Quartus II 9.0 Build 132、Icarus Verilog 12、Python 3（`vcdvcd`、`matplotlib`）。
- **语言**：Verilog-2001，可综合 RTL 与自校验 testbench 分离。
- **功能范围**：四相位直行/左转控制、右转常绿、八位数码管倒计时；扩展动态配时、紧急车辆优先、预测倒计时。
- **设计原则**：单时钟域；`tick_s` 仅作时钟使能；异步输入统一同步；配时与仲裁确定、可核查；倒计时不给出不可靠预测；参数化可配置。
- **非目标**：不包含行人/非机动车/右转让行规则；不接入真实传感器；不记录车辆队列数量。

## 2. 模块划分与接口

| 模块 | 职责 | 文件 |
| --- | --- | --- |
| `input_filter` | 多路异步输入两级同步、共享采样分频、稳定计数消抖 | `rtl/input_filter.v` |
| `traffic_core` | 四相位状态机、秒级计时、周期计划、紧急仲裁、倒计时预测 | `rtl/traffic_core.v` |
| `traffic_top` | 复位同步释放、秒/闪烁分频、LED 映射、段码译码、八位扫描 | `rtl/traffic_top.v` |

### 2.1 顶层接口（`traffic_top`）

| 信号 | 方向 | 位宽 | 说明 |
| --- | --- | --- | --- |
| `clk` | in | 1 | 系统时钟 |
| `reset_n` | in | 1 | 低有效复位输入（内部异步置位、同步释放） |
| `emergency_keys` | in | 2 | 南北/东西直行紧急按键，默认低有效 |
| `adaptive_switch` | in | 1 | 动态配时使能 |
| `left_display_switch` | in | 1 | 数码管左转倒计时视图 |
| `demand_switches` | in | 8 | 四相位需求等级，每 2 bit 一组 |
| `leds` | out | 12 | 四方向 × 直行/左转/右转；亮=停车，灭=通行，黄灯闪烁 |
| `segments` | out | 8 | 段码 `{DP,G,F,E,D,C,B,A}` |
| `digit_select` | out | 8 | 八位数码管独热位选 |

顶层参数：`CLOCK_HZ=6000000`、`DEBOUNCE_CYCLES=120000`、`SCAN_DIV=6000`、`LED_ACTIVE_LOW=0`、`SEG_ACTIVE_LOW=0`、`DIGIT_ACTIVE_LOW=0`、`KEY_ACTIVE_LOW=1`。

### 2.2 控制核心接口（`traffic_core`）

| 信号 | 方向 | 位宽 | 说明 |
| --- | --- | --- | --- |
| `clk` / `rst` | in | 1 / 1 | 系统时钟 / 同步高有效复位 |
| `tick_s` | in | 1 | 秒使能（每 `CLOCK_HZ` 个时钟一个脉冲） |
| `adaptive` | in | 1 | 动态配时使能 |
| `demand` | in | 8 | `[7:6]` 东西左转、`[5:4]` 东西直行、`[3:2]` 南北左转、`[1:0]` 南北直行，等级 0～3 |
| `emergency_req` | in | 2 | `[0]` 南北直行、`[1]` 东西直行紧急请求（上升沿有效） |
| `movement` | out | 2 | 0 南北直行 / 1 南北左转 / 2 东西直行 / 3 东西左转 |
| `stage` | out | 2 | 0 绿灯 / 1 黄灯 / 2 全红 |
| `remaining` | out | 7 | 当前阶段剩余整秒数（序列 N…1，不显示多余的 0） |
| `green` / `yellow` | out | 4 / 4 | 各相位绿灯/黄灯指示（独热或全 0） |
| `red` | out | 4 | 组合逻辑 `~(green | yellow)` |
| `right_green` | out | 4 | 常量 `4'b1111`（右转常绿） |
| `emergency_active` | out | 1 | 当前处于紧急相位 |
| `pending` | out | 2 | 已锁存待处理的紧急请求 |
| `schedule_valid` | out | 1 | 非紧急且无待处理请求时为 1 |
| `countdown` | out | 28 | 4 × 7-bit 下次绿灯倒计时预测 |
| `countdown_valid` | out | 4 | 每相位预测有效标志（无效时显示 `--`） |

核心参数（默认值，单位秒）：`BASE_STRAIGHT=12`、`BASE_LEFT=6`、`LEVEL_STEP=2`、`MIN_GREEN=3`、`MAX_GREEN=18`、`YELLOW=3`、`ALL_RED=1`、`EMERGENCY_GREEN=8`，均为 7-bit。

### 2.3 输入滤波接口（`input_filter`）

参数：`WIDTH=1`、`STABLE_CYCLES=20000`、`SAMPLE_DIV=1`；端口：`clk`、`rst`、`raw[WIDTH-1:0]`、`filtered[WIDTH-1:0]`。顶层以 `WIDTH=12` 实例化，`FILTER_DIV = CLOCK_HZ/1000`（6 MHz 下 1 ms 采样节拍），`FILTER_STABLE = ceil(DEBOUNCE_CYCLES/FILTER_DIV)`（默认 120000 个 6 MHz 周期 ≈ 20 ms 稳定时间）。

### 2.4 顶层内部信号映射

- `controls[1:0]` = 紧急键（低有效经取反），`controls[2]` = 动态配时，`controls[3]` = 左转视图，`controls[11:4]` = 四组需求等级。
- `tick_s = (second_count == CLOCK_HZ-1)`，`blink = (second_count < CLOCK_HZ/2)`；`second_count` 在 `rst` 或 `tick_s` 时清零。
- `stop = red | (yellow & {4{blink}})`；`leds` 在点亮逻辑上取反由 `LED_ACTIVE_LOW` 控制，右转灯位固定不亮（常绿）。
- 扫描状态机：`scan_count` 计满 `SCAN_DIV-1` 切换下一位并置 `blank=1`；`scan_count==0` 更新 `segment_on`，`==1` 解除消隐后再开位选，实现「先关位选 → 更新段码 → 开新位」。

## 3. 控制核心状态转移

`stage` 与 `movement` 共同描述状态；下图给出 `stage` 维度的转移，进入 `GREEN` 时再决定 `movement` 与绿灯时长。

```mermaid
stateDiagram-v2
    [*] --> ALL_RED : rst 有效（movement=3，remaining=1）
    ALL_RED --> GREEN : tick_s 且 remaining==1
    GREEN --> YELLOW : tick_s 且 remaining==1
    GREEN --> YELLOW : tick_s 且 非紧急 且 requests!=0 且 elapsed+1>=MIN_GREEN
    YELLOW --> ALL_RED : tick_s 且 remaining==1
```

进入状态时的动作（均只在 `tick_s` 有效时执行）：

- **GREEN**：若 `requests!=0` 且 `urgent_run<2`，进入紧急相位（`movement = grant_ew ? 2 : 0`，`remaining=EMERGENCY_GREEN`，`emergency_active=1`，`urgent_run+1`，`pending` 仅保留未获授权一侧，`last_grant` 记录本次方向）；否则进入普通相位（`movement=normal_next`，`emergency_active=0`，`urgent_run=0`）。当 `normal_next==0` 时，在此时按 `demand` 与 `adaptive` 一次提交 `plan[0:3]`，`remaining` 取 `green_length(0, demand[1:0], adaptive)`；其余普通相位取已提交的 `plan[normal_next]`。
- **GREEN → YELLOW**：`remaining=YELLOW`，`elapsed=0`；若当前不是紧急相位，则 `normal_next = movement + 1`（被中断的普通运动下一相位作为恢复点）。
- **YELLOW → ALL_RED**：`remaining=ALL_RED`；**ALL_RED → GREEN** 时清零 `elapsed`。
- **`requests`**：`pending | (emergency_req & ~req_d)`，即上升沿锁存 + 已挂起请求；`req_d <= emergency_req` 用于边沿检测，持续按住不会重复触发。
- **`grant_ew`**：`requests[1] && (!requests[0] || !last_grant)`；两方向同时请求时按上次授权方向交替。

复位初值：`movement=3`、`stage=R`、`remaining=ALL_RED`、`elapsed=0`、`normal_next=0`、`req_d=0`、`pending=0`、`emergency_active=0`、`last_grant=1`、`urgent_run=0`，`plan` 以 `adaptive=0, level=0` 的默认配时初始化。复位释放后的第一个 `tick_s` 由全红转入 `movement=0` 的普通绿灯。

## 4. 配时、仲裁与倒计时预测

**绿灯时长**：`green_length(is_left, level, use_adaptive) = clamp((is_left ? BASE_LEFT : BASE_STRAIGHT) + (use_adaptive ? level*LEVEL_STEP : 0), MIN_GREEN, MAX_GREEN)`。默认直行 12 s、左转 6 s，动态模式每级 +2 s，上限 18 s；例如 `demand=8'b11_10_01_11` 时四相位计划为 18/8/16/12 s。普通周期总长 52 s：直行绿 12 + 黄 3 + 全红 1，左转绿 6 + 黄 3 + 全红 1，四相位依次为 0/16/26/42 s 起绿。

**周期边界提交**：`plan[0:3]` 只在普通周期起点（`normal_next==0` 的绿灯进入时刻）整体更新，保证运行中的周期不被打断，也使倒计时预测有确定的计划依据。代价是需求变化最多延迟一个周期生效。

**紧急优先**：请求在系统时钟域上升沿锁存；当前普通绿灯在 `!emergency_active && requests!=0 && elapsed+1>=MIN_GREEN` 时可提前结束，随后仍完整经历黄灯与全红；紧急绿灯固定 `EMERGENCY_GREEN` 后同样经黄灯、全红退出并恢复被中断普通运动的下一相位。连续紧急授权受 `urgent_run<2` 限制，之后必安排一个普通相位；该普通相位仍可能在满足最短绿后被新请求抢占（有界但不保证零抢占，这是设计的明确权衡）。`pending` 每个方向仅 1 bit，同方向多个事件合并，不建模真实队列。

**倒计时预测**：四个 `generate` 计数器分别计算每个运动的下次绿灯等待。自运动自身：绿灯显示 `remaining`（若有待处理请求且非紧急，按最短绿边界修正），黄灯显示 `remaining`，全红按灯色补足；其他运动把自身剩余、中间黄灯/全红以及按 40 s 循环顺序的 `plan` 之和相加，超过 99 s 则无效。`valid` 还要求 `schedule_valid`；当动态模式可能改变未来计划（`adaptive && demand!=0` 或已提交计划偏离默认值）且等待跨过周期边界（`n <= movement`）时，预测判为无效。无效预测段码显示 `0x40`（`--`），避免提供虚假精确度。

## 5. 复位、同步与时钟策略

- **输入同步**：每路原始输入经 `sync1`、`sync2` 两级寄存器同步到 `clk`，再在 `sample_tick` 下比较 `sync2` 与当前输出；连续不一致计数达到 `STABLE_CYCLES` 才更新 `filtered`，一致则清零。这同时抑制亚稳态传播与按键/拨码抖动。
- **复位**：顶层 `reset_pipe` 在 `reset_n` 低时异步置 `2'b11`，释放后经两级移位同步撤销，输出 `rst=reset_pipe[1]`；核心与滤波器使用同步 `rst`。低有效复位输入与内部高有效逻辑解耦。
- **时钟**：全设计只有 `clk` 一个时钟；秒节拍与黄灯闪烁由计数器产生使能/电平，不产生分频时钟，避免多时钟域与门控时钟问题。

## 6. 综合与时序结果（Quartus II 9.0 Build 132，EPF10K20TC144-3）

| 工程 | 逻辑单元 | 引脚 | 编译结果 |
| --- | --- | --- | --- |
| `traffic_core` | 515 / 1,152（45%） | 77 / 102 | 0 errors，66 warnings |
| `traffic_top` | 972 / 1,152（84%） | 42 / 102 | 0 errors，66 warnings |

- 未加约束布局布线的内部 fmax：`traffic_core` 31.65 MHz、`traffic_top` 8.17 MHz；这**不是**时序收敛结论。
- 警告主要来自常量右转输出、`CARRY_SUM` 原语映射与缺少时钟约束；实板工程按 6 MHz 配置，实际输入时钟频率待精确校准。
- 功能仿真在时钟上升沿后 2 ns 比较 12 项输出，共 88,272 次输出比较全部通过；Quartus 工具内部覆盖率 56.50%，不代表需求覆盖率。

## 7. 验证策略与结果

| 层级 | 方法 | 结果 |
| --- | --- | --- |
| 核心 RTL | 自动断言：互斥/一致性/范围/右转常绿；独立 52 s 倒计时时间表；周期边界配时；双向紧急、按住去重、紧急复位、持续请求防饥饿；固定种子 2000 次随机压力 | 17,911 次断言检查通过（2,489 次等效秒使能） |
| 顶层集成 | 以 `CLOCK_HZ=80, DEBOUNCE_CYCLES=3, SCAN_DIV=4` 参数化编译：秒使能周期、八位扫描与切位消隐、黄色闪烁映射、按键抖动过滤、紧急通路、左转视图小数点、集成复位 | 2,188 次断言检查通过 |
| Quartus 功能仿真 | 真实 VWF 激励驱动综合网表，对比 RTL 与网表 VCD 的 12 项输出 | 88,272 次输出比较通过 |
| 实板 | EPF10K20TC144-3 + USB-Blaster；49 个显式管脚；2026-12-07 配置成功 | 0 errors / 0 warnings；9 项确认通过、1 项初步符合、0 项确认功能错误 |

局限性：断言检查次数不等于独立用例数量，也不构成形式证明；功能仿真不等同于带布线延迟的时序仿真；实板时钟秒长与完整提交证据待补充。

## 8. 设计权衡与已知限制

1. **单时钟 + 时钟使能 vs 分频时钟**：换取同步设计、可预测的综合与时序分析；代价是所有计时逻辑需以 `tick_s` 节拍推进，秒长取决于 `CLOCK_HZ` 标定。
2. **周期起点整体提交计划**：换取当前周期稳定与预测一致；代价是需求变化响应最多延迟一轮（52 s 默认周期）。
3. **有界紧急仲裁**：最多连续 2 次紧急后安排 1 次普通相位，换取普通交通有界等待；普通相位仍可被新请求在最短绿后抢占。
4. **1-bit 待处理标志**：节省寄存器与逻辑，代价是无法表示多车排队与优先级。
5. **宁缺毋假的倒计时**：紧急或跨周期动态变化时输出 `--`，信息量下降但避免误导驾驶员。
6. **共享采样 + 稳定计数消抖**：按 1 ms 采样、约 20 ms 稳定窗口过滤抖动，响应有约 20 ms 级延迟（由参数决定）。
7. **切位消隐扫描**：先关位选再更新段码后开新位，降低重影；代价是一位短暂全灭、平均亮度略降。
8. **未完成项**：精确时钟频率标定、数码管实际左右顺序/极性实板核对、完整时序约束与带延迟时序仿真、行人/非机动车/右转让行规则均待补充。
