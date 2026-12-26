# RV32I · 参考核与五级流水线

[![RTL](https://github.com/kgkjkjkk/rv32i-pipeline/actions/workflows/rtl.yml/badge.svg)](https://github.com/kgkjkjkk/rv32i-pipeline/actions/workflows/rtl.yml)　[逐条回放](https://kgkjkjkk.github.io/#lab) · [测试程序](tb/program.py) · [双核测试台](tb/cores.v) · [参考核](rtl/single_cycle/rv32i_reference_core.v) · [流水核](rtl/pipeline/rv32i_pipeline_core.v)

Two Verilog cores checked against the same expected instruction trace. The public directed suite is separate from the archived Vivado regressions.

## 两颗核如何对照

```mermaid
flowchart TD
    P["定向程序与预期提交记录"] --> R["参考核"]
    P --> F["IF 取指"]
    F --> D["ID 译码"]
    D --> E["EX 执行"]
    E --> M["MEM 访存"]
    M --> W["WB 写回"]
    M -->|"就绪时前递"| E
    W -->|"前递"| E
    R --> T["检查 PC、指令、写回和终止异常"]
    W --> T
```

用 Bash、Python 3 与 Icarus Verilog 在根目录执行。

```bash
bash tb/run.sh
gtkwave build/ecall-pipeline.vcd
```

[公开回归](https://github.com/kgkjkjkk/rv32i-pipeline/actions/runs/51969624699) 共运行两颗核 × 两种终止指令。每次检查 44 条正常退休记录，含 38 种指令，最后检查 ECALL 或 EBREAK、异常 PC 和 RAM 签名。参考核 285 周期，流水核 163 周期，均计入异常报告。CI 产物 core-traces 包含四份 VCD 和日志。该程序未穷举全部指令编码及异常组合。

## 历史压力测试与实现

在仓库根目录执行 `python evidence/compare.py`，按[冻结记录](evidence/g5-summary.json)的 128 个相同种子汇总，按总指令数加权。

```text
seeds=128 retired/core=65861
reference=1059802 CPI=16.091
pipeline=834993 CPI=12.678
cycle reduction=21.21%
```

这个比较只反映指定存储背压条件下的模拟周期。G5 总表的 69,301 次正常退休还包含定向测试。周期下降比例无法直接换算为实板速度提升。

[原工程 G6 时序和资源节选](evidence/g6-routed.txt) · Basys 3 Rev C，CPU 25 MHz，建立裕量 +20.756 ns，保持裕量 +0.023 ns，LUT 2,180，寄存器 1,991，BRAM 12。原工程含板级封装，当前公开测试只需核心 RTL。

**G7 待实测**　冷启动记录完整 LED 签名，温复位记录 LD0 的高低高跳变与最终 0x600D，同步保留位流哈希、波形和板卡视频。只拍最终灯态无法证明程序重新执行。

## 为什么不能只挑一个已就绪的值？

假设两条指令依次写 x5，第三条要读 x5。较早的写入已到 WB，较新的加载仍在 MEM 等待数据。如果直接使用 WB 的值，程序会读到过期数据。

[resolve_source](rtl/pipeline/rv32i_hazard_unit.v) 先判断源寄存器是否使用，再处理 x0。MEM 命中时优先于 WB，即使 MEM 数据尚未就绪，也要等待。测试台用按寄存器编号索引的记分板独立计算期望值。

## 复现冒险单元测试

在仓库根目录使用 Icarus Verilog 和 Bash。

```bash
iverilog -g2012 -I rtl/common -s tb_rv32i_hazard_unit -o hazard rtl/*/*.v tb/tb_rv32i_hazard_unit.v
vvp hazard
```

使用 Vivado Simulator 时，先加载 Vivado 的 settings64 环境，再运行 `python test.py`。该脚本将每次的构建产物隔离到 build 下，要求仿真输出包含 HAZARD_UNIT_PASS 且没有失败标记。

| 历史 XSim 单元回归 | 数量 |
| --- | ---: |
| 译码与 load-use | 2,048 |
| 前递选择与就绪状态 | 262,144 |
| 固定种子随机输入 | 8,192 |

[2026-12-04 原工程 XSim 日志节选](evidence/xsim-2026-12-04.txt) 记录了冒险单元通过的结果。新增的 Python 启动脚本仍待在可用的 Vivado 环境中验证。

