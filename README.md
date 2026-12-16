# FPGA 智能交通信号灯

基于 Verilog-2001 的 FPGA 智能交通信号灯控制设计，面向 Altera EDA-I 开发板（EPF10K20TC144-3）。项目包含 RTL 源码、自动校验测试平台、Quartus II 9.0 工程、仿真验证脚本与实板验收记录。

![正常四相位循环 RTL 波形](evidence/normal_cycle.png)

## 功能

- **四相位控制**：南北直行、南北左转、东西直行、东西左转依次循环，每个相位均包含绿灯、黄灯、全红。
- **动态绿灯**：根据 `demand` 需求等级（0～3）在基础绿灯上增加 0～6 秒，每轮开始时锁定整轮计划，最大绿灯 18 秒。
- **紧急请求**：`emergency_req` 支持南北/东西直行紧急抢占，紧急绿灯固定 8 秒；需经过最短绿灯、黄灯和全红保护，同到请求交替优先，并保证普通相位不被永久饿死。
- **倒计时显示**：两位数码管默认显示直行状态倒计时，可切换到左转；红灯时显示到下次绿灯的可预测时间，无法预测时显示 `--`。
- **右转常绿**：按课程要求实现。

## 硬件与工具

| 项目 | 说明 |
| --- | --- |
| 开发板 | Altera EDA-I，FPGA 型号 EPF10K20TC144-3 |
| 设计语言 | Verilog-2001 |
| 开发工具 | Quartus II 9.0、Icarus Verilog（RTL 仿真）、Python（自动验证脚本） |
| 实板时钟 | 按 6 MHz 配置（实际频率待精确校准） |

## 目录结构

| 路径 | 说明 |
| --- | --- |
| `rtl/` | 可综合 RTL：`traffic_core.v` 核心、`traffic_top.v` 顶层、`input_filter.v` 输入滤波 |
| `sim/` | 自动校验 testbench：`tb_traffic_core.v`、`tb_traffic_top.v` |
| `scripts/` | 仿真、Quartus 仿真对比与证据绘图脚本 |
| `quartus/` | Quartus II 9.0 逻辑验证工程 |
| `board_diag/` | 板卡诊断工程 |
| `board_live/` | 实板烧录工程与验收证据 |
| `evidence/` | 命令日志、波形、结果对比图与历史运行记录 |
| `验收矩阵.md` | 需求与验证结果对照 |
| `实板验收记录.md` | 实板逐步观察记录 |
| `设计报告草稿.md` / `.docx` | 设计报告 |
| `结果总览.md` | 关键结果汇总 |
| `现场演示方案.md` | 实板演示流程 |
| `板卡照片核对.md` | 引脚与接线核对 |
| `交通灯项目汇报与答辩准备.docx` | 汇报与答辩材料 |

## 验证结果

- RTL 核心 testbench：17,911 次断言全部通过
- 外围 testbench：2,188 次断言全部通过
- Quartus 功能仿真：88,272 次输出比较全部通过
- 逻辑验证顶层资源占用：972 / 1152 LE（84%）
- 实板：2026-12-07 经 USB-Blaster 成功烧录，现场确认 9 项、初步符合 1 项、功能错误 0 项

## 运行验证

环境：Python 3、Quartus II 9.0、WSL Ubuntu + Icarus Verilog 12。在当前工程目录执行：

```powershell
python -m pip install -r scripts/requirements.txt
python scripts/run_verify.py --quartus-bin <Quartus安装目录>/bin --distro <WSL发行版名>
```

流程依次执行 RTL 仿真、生成两套 Quartus 逻辑工程、全编译、生成 VWF、生成综合网表、Quartus 功能仿真、输出比较和绘图；任一步骤失败即以非零退出码结束。每次结果写入 `evidence/runs/<时间戳>/`。

## 参数与约束

- 计时参数范围为 1～99 秒，最短绿灯不得大于各绿灯时长。
- `CLOCK_HZ >= 2`、`SCAN_DIV >= 3`、`DEBOUNCE_CYCLES >= 1`。
- 更换参数或有效电平后需重新验证并编译。
- 本模型不包含行人、非机动车及真实道路右转让行规则。

## 文档

更详细的设计说明与验证证据见 [设计报告草稿.md](设计报告草稿.md)、[验收矩阵.md](验收矩阵.md) 和 [实板验收记录.md](实板验收记录.md)。
