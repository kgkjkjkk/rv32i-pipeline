# RV32I · 五级流水线与参考核

Verilog CPU cores with a self-checking load-use and forwarding regression.

[流水线核](rtl/pipeline/rv32i_pipeline_core.v) · [参考核](rtl/single_cycle/rv32i_reference_core.v) · [冒险单元](rtl/pipeline/rv32i_hazard_unit.v) · [测试台](tb/tb_rv32i_hazard_unit.v)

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

## 范围

本仓库选取原工程的两个核、公共模块、级间寄存器和冒险单元测试台。单元测试只验证冒险逻辑。完整指令流、实现后时序和 Basys 3 上板验收需要单独的测试证据。
