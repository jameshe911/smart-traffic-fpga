<div align="center">

<img src="docs/assets/banner.svg" alt="SmartTraffic-FPGA banner" width="100%">

# SmartTraffic-FPGA

**四相位自适应交通信号控制器** · 从 RTL 到实板的全链路开源实现

*Demand-aware, safety-bounded traffic signal control on FPGA.*

[![License: MIT](https://img.shields.io/badge/License-MIT-3DA639?style=for-the-badge&logo=opensourceinitiative&logoColor=white)](LICENSE)
[![HDL: Verilog-2001](https://img.shields.io/badge/HDL-Verilog--2001-1f6feb?style=for-the-badge)](rtl/)
[![FPGA: Altera FLEX 10K](https://img.shields.io/badge/FPGA-Altera%20FLEX%2010K-0e7490?style=for-the-badge)](board_live/)
[![Quartus II 9.0](https://img.shields.io/badge/Quartus%20II-9.0-E46F00?style=for-the-badge)](quartus/)
[![RTL assertion checks](https://img.shields.io/badge/RTL%20assertion%20checks-20%2C099%20passed-16a34a?style=for-the-badge)](#-结果展示)
[![Quartus functional sim](https://img.shields.io/badge/Quartus%20functional%20sim-88%2C272%20checks-16a34a?style=for-the-badge)](#-结果展示)
[![GitHub Actions CI](https://github.com/jameshe911/smart-traffic-fpga/actions/workflows/ci.yml/badge.svg)](https://github.com/jameshe911/smart-traffic-fpga/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/jameshe911/smart-traffic-fpga?style=flat)](https://github.com/jameshe911/smart-traffic-fpga/releases)

</div>

> **一句话价值主张**：在单时钟 + 秒使能的确定性架构上，把四相位控制、需求感知动态配时、紧急车辆优先与可预测倒计时收敛进一个 185 行 Verilog-2001 核心，并以 20,099 次 RTL 断言、88,272 次 Quartus 功能仿真输出比对和 EPF10K20TC144-3 实板验收完成闭环。

## ✨ 核心特性

- **四相位互斥放行** —— 南北直行 → 南北左转 → 东西直行 → 东西左转；每个相位完整经历 绿灯 → 黄灯 → 全红，绿灯/黄灯互斥，右转按简化模型常绿。
- **需求感知动态配时** —— 4 组 2-bit 需求等级（0～3）对应四相位，绿灯时长 = `clamp(基础时长 + 2 s × 等级, 3 s, 18 s)`；整套计划仅在普通周期起点提交，运行中拨码变化不会破坏当前周期。
- **紧急优先与有界仲裁** —— 2 路紧急请求边沿锁存、双向交替；先满足最短绿 3 s、黄灯 3 s、全红 1 s 安全清空，再发放 8 s 紧急绿灯；最多连续 2 次紧急相位后强制安排普通相位，避免普通交通饥饿。
- **不提供虚假精度的倒计时** —— 4 路 7-bit 倒计时由已提交计划推导（含绿灯、黄灯、全红）；紧急抢占或跨周期动态计划尚未提交时，`countdown_valid` 拉低，数码管显示 `--`。
- **可综合的工程化 RTL** —— 单时钟 + `tick_s` 时钟使能（不造分频时钟）；输入两级同步 + 稳定计数消抖；异步置位、同步释放复位；显式位宽与可配置参数。
- **八位数码管动态扫描** —— 段码译码 + 位选扫描，切位消隐降低重影；左转视图以小数点标识；段码/位选/按键/LED 有效电平均可参数化。

## 🎬 场景视角：这套控制器在路口里做什么？

把抽象参数放回真实路口，更能看出这套 RTL 和“四个灯轮流闪”的课程小实验之间的区别——**下面每一个行为都对应 `rtl/traffic_core.v` 里的具体分支，且已被自动化测试覆盖**：

### 🚑 场景一：救护车连闯两单，也不能让社会车辆“饿死”

深夜救护车疾驰而来。简单粗暴的“紧急优先”遇到按键就直接切绿灯，或者反过来，救护车一辆接一辆把正常车流彻底堵死。本设计的解法是**有界紧急仲裁**：

1. **先守最短绿灯底线**：当前普通绿灯若未满 3 s（`MIN_GREEN`）不“急刹”，满 3 s 后才允许提前切入黄灯；
2. **安全清空再发放路权**：完整走完 3 s 黄灯 + 1 s 全红清空后，才给紧急方向 8 s 绿灯（南北请求映射 `movement=0`，东西请求映射 `movement=2`）；两个方向同时求助时通过 `last_grant` 轮流交替；
3. **数学上限锁死饥饿风险**：`urgent_run` 计数器限制**最多连续 2 次紧急放行**后强制安排普通相位，把正常交通的最长等待边界焊死在逻辑里。

### 🌆 场景二：早晚高峰的潮汐车流 —— 像“发布时刻表”一样改配时

四个相位（南北直行、南北左转、东西直行、东西左转）各自带 0～3 级的需求档位，绿灯时长按 `clamp(基础 + 2 s × 等级, 3 s, 18 s)` 计算（直行基础 12 s、左转基础 6 s）。它不像普通控制器那样拨一下开关立刻跳秒，而是像公交系统发布运行图：**一整套四相位配时计划只在普通周期回到相位 0 的边界统一提交**。中途改需求等级，当前周期稳稳跑完既定计划。

### 🤝 场景三：倒计时宁可显示 `--`，也不给驾驶人假数字

在普通周期里，控制器能基于已提交的计划精确推算四个方向下一次绿灯前的等待时间（测试里用独立的 52 秒日历表逐秒核对）。但紧急车辆一旦插队，后续排队的等待时间就被打乱了——此时 `schedule_valid` / `countdown_valid` 主动失效，让受影响的数码管显示 **`--`**。在工程伦理上，**承认“当前不可精确预测”远比显示一个错误秒数安全**。

### 核心状态与配时流程（对照 `traffic_core.v`）

```mermaid
flowchart TD
    RST["rst=1 复位"] --> AR["stage=R 全红 1s（初始清空）"]
    AR -->|tick_s| NG["普通相位绿灯 G<br/>movement = normal_next<br/>时长来自已提交 plan"]
    NG --> C{"tick_s 且满足以下任一？<br/>remaining==1<br/>或 非紧急中且收到请求且已满最短绿"}
    C -->|否，递减计时| NG
    C -->|是| Y["stage=Y 黄灯 3s"]
    Y -->|tick_s 数到1| R["stage=R 全红 1s 安全清空"]
    R -->|tick_s 调度判断| EM{"有挂起紧急请求<br/>且 urgent_run < 2 ？"}
    EM -->|是：发放紧急绿灯| EG["紧急绿灯 G 8s<br/>南北 movement=0 或 东西 movement=2<br/>双向请求交替，urgent_run+1"]
    EG --> Y
    EM -->|否：urgent_run 归零| PLAN["回到 normal_next 普通相位<br/>若 normal_next==0：统一提交新一轮配时计划"]
    PLAN --> NG
```

---

## 🏗️ 系统架构

信号路径：**外部按键/拨码 → 双级同步与消抖 → `traffic_core` → LED 映射、十进制译码与八位扫描**。所有时序逻辑工作在同一 `clk` 域，`tick_s` 仅作为秒时钟使能。

```mermaid
flowchart LR
    RST["reset_n"] --> RS["复位同步<br/>异步置位 · 同步释放"]
    IN["按键 / 拨码<br/>紧急键 · 动态配时 · 左转视图 · 需求等级"] --> FLT["input_filter<br/>2 级同步 · 采样分频 · 稳定计数消抖"]
    FLT -- "controls[11:0]" --> CORE["traffic_core<br/>四相位状态机 · 动态配时<br/>紧急仲裁 · 倒计时预测"]
    DIV["秒使能分频<br/>tick_s · blink"] --> CORE
    CORE --> TOP["traffic_top<br/>LED 映射 · 段码译码 · 动态扫描"]
    TOP --> LED["12 路方向灯<br/>4 方向 × 直行/左转/右转"]
    TOP --> SEG["8 位数码管<br/>segments[7:0] · digit_select[7:0]"]
    RS --> FLT
    RS --> DIV
    RS --> CORE
    RS --> TOP
```

- `traffic_core` 参数：`BASE_STRAIGHT=12`、`BASE_LEFT=6`、`LEVEL_STEP=2`、`MIN_GREEN=3`、`MAX_GREEN=18`、`YELLOW=3`、`ALL_RED=1`、`EMERGENCY_GREEN=8`（单位：秒）。
- `traffic_top` 默认：`CLOCK_HZ=6,000,000`、`DEBOUNCE_CYCLES=120,000`、`SCAN_DIV=6,000`；`controls = {demand[7:0], left_display, adaptive, emergency_keys[1:0]}`。
- 编码约定：`movement` 0/1/2/3 = 南北直行/南北左转/东西直行/东西左转；`stage` 0/1/2 = 绿/黄/全红。

## 📁 目录结构

```text
.
├── rtl/            # 可综合 RTL：traffic_core.v · traffic_top.v · input_filter.v
├── sim/            # 自动断言 testbench：tb_traffic_core.v · tb_traffic_top.v
├── scripts/        # 仿真（.sh/.bat）、Quartus 功能仿真比对与证据绘图脚本
├── .github/workflows/ci.yml  # GitHub Actions 自动 RTL 回归（push/PR 触发）
├── quartus/        # Quartus II 9.0 逻辑验证工程（traffic_core / traffic_top）
├── board_live/     # EPF10K20TC144-3 实板工程（49 个显式管脚）
├── evidence/       # 精选证据：波形对比图、CSV 轨迹、实板验证拼板
├── docs/           # 设计说明 DESIGN.md 与 README 视觉资源
├── archive/        # 归档：原始验证日志、波形、报告与板卡诊断工程
├── LICENSE
└── README.md
```

## 🧪 验证方法

三层验证：**RTL 自动断言（Icarus Verilog 12）→ Quartus II 9.0 功能仿真输出比对 → EPF10K20TC144-3 实板验收**。

**1. RTL 自动断言**（`sim/tb_traffic_core.v`、`sim/tb_traffic_top.v`）

- 核心 testbench 在每个 `tick_s` 后检查：绿灯/黄灯互斥、状态与颜色一致、剩余秒数 1～99、右转常绿、全红期间无灯亮。
- 用独立 52 秒时间表逐秒核对四路红灯倒计时，而不是用同一实现的推导结果自证。
- 定向场景：完整普通周期回绕、周期边界动态配时提交、双向同时紧急请求、按住去重、紧急中复位、持续请求下的有界紧急服务。
- 固定种子（1923）随机压力：2,000 次秒使能随机化请求与需求，并检查所有普通相位均获得服务；仿真看门狗超时即失败。
- 结果：核心 **17,911** 次断言、外围 **2,188** 次断言全部通过（断言检查执行次数，不等于独立用例数）。

**2. 综合与功能仿真**

- Quartus II 9.0 完整编译：核心 515 / 1,152 LE（45%），顶层 972 / 1,152 LE（84%），0 errors（66 warnings）。
- 功能仿真：真实 VWF 激励 → 综合网表 VCD，在时钟上升沿后 2 ns 比较 12 项输出，**88,272** 次输出比较全部通过；工具内部覆盖率 56.50%，不代表需求覆盖率。
- 时序：未加约束的布局布线内部 fmax 为核心 31.65 MHz、顶层 8.17 MHz，**不作为时序收敛结论**；实板按 6 MHz 配置，实际输入时钟频率尚未精确校准。

**3. 一键复现完整链路**（Windows + WSL + Quartus II 9.0）

```powershell
python -m pip install -r scripts/requirements.txt
python scripts/run_verify.py --quartus-bin E:/quartus/bin --distro Ubuntu-24.04
```

依次执行 RTL 仿真、生成两套 Quartus 工程、全编译、生成 VWF、生成功能网表、Quartus 功能仿真、输出比对与绘图；任一步非零退出即判定失败。每次运行在 `evidence/runs/<时间戳>/` 留存源码快照、SHA256、命令、退出码与日志。

## 📊 结果展示

![普通四相位循环：实际 RTL 轨迹](evidence/normal_cycle.png)

*普通四相位循环（来源 `evidence/traffic_trace.csv`）：上为四相位时序，中为两方向直行倒计时，下为紧急/挂起状态。*

![双向紧急请求与恢复：实际 RTL 轨迹](evidence/emergency_cycle.png)

*双向紧急请求：最短绿保护 → 黄灯 → 全红清空 → 南北紧急 → 东西紧急 → 恢复普通服务；倒计时曲线空白对应 `--` 不可预测区。*

![实板验证视频抽帧拼板](evidence/board_contact_sheet.jpg)

*实板验证：EPF10K20TC144-3 数码管倒计时抽帧拼板（原视频 3.99 s）。2026-12-07 经 USB-Blaster 配置成功（0 errors / 0 warnings），已记录 9 项确认通过、1 项初步符合、0 项确认功能错误。*

## 🚀 快速开始

| 依赖 | 版本 / 说明 |
| --- | --- |
| Icarus Verilog | 12 或更新版本（已在 **Icarus 13.0** 实测通过；仅 RTL 仿真时需要） |
| Quartus II | 9.0 Build 132（综合、功能仿真、烧录） |
| Python | 3（`vcdvcd==2.6.0`、`matplotlib==3.11.2`） |
| WSL Ubuntu | 仅 `scripts/run_verify.py` 在 Windows 上驱动 RTL 仿真时需要 |
| 开发板 | Altera EDA-I，EPF10K20TC144-3，USB-Blaster |

```bash
# 方式 A：Linux / macOS / Git Bash —— 仅 RTL 自检仿真（Icarus Verilog 在 PATH 中即可，无需 WSL / Quartus）
sh scripts/run_sim.sh
```

```bat
:: 方式 B：Windows CMD 原生运行（无需 WSL；Icarus Verilog 的 bin 目录已加入 PATH）
scripts\run_sim.bat
```

运行成功会打印核心 `ALL PASS checks=17911`、外围 `ALL PASS top checks=2188`（合计 **20,099** 次断言）。每次 `push` 与 `pull_request` 也会自动触发 GitHub Actions CI 跑同一套 `sh scripts/run_sim.sh` 回归。

> **跨平台可移植性说明**：为兼容新版 Icarus Verilog（13.0）对 task 内变量声明顺序的检查，我们将 `tb_traffic_core.v` 中的文件句柄声明 `integer trace;` 前移至声明区（纯声明位置调整，不改变任何测试逻辑与激励顺序）。同时补充了 Windows 原生 `run_sim.bat` 脚本。

```powershell
# 完整验证链路（Windows + WSL + Quartus II 9.0）
python -m pip install -r scripts/requirements.txt
python scripts/run_verify.py --quartus-bin E:/quartus/bin --distro Ubuntu-24.04
```

```text
# 实板下载
用 Quartus II Programmer 打开 board_live/traffic_board.qpf 生成的 .sof，
经 USB-Blaster 下载到 EPF10K20TC144-3；引脚约束见 board_live/traffic_board.qsf。
```

## 📚 文档

- [docs/DESIGN.md](docs/DESIGN.md) —— 模块接口、状态机、配时与仲裁决策、复位/同步策略、验证方法与设计权衡。
- [archive/](archive/) —— 原始验证运行记录、历史报告与板卡诊断工程（保留备查，不参与主流程）。

## ⚠️ 已知限制

- 右转常绿为课程简化模型，不包含行人、非机动车及真实道路右转让行规则。
- 车流需求由拨码等级模拟，未接入真实传感器，不宣称提升真实道路通行效率。
- 实板输入时钟频率尚未精确校准；未添加完整时序约束，功能仿真不等同于时序仿真。
- 更换参数或有效电平后需重新验证并编译；当前数据针对默认参数。
- 左转倒计时视图切换、数码管实际左右顺序与有效电平仍以实板核对为准。

## 📄 License & Author

MIT License © 2026 [James He](https://github.com/jameshe911) · 详见 [LICENSE](LICENSE)
