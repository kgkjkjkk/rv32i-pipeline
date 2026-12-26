#!/usr/bin/env bash
set -euo pipefail
mkdir -p build
for mode in ecall ebreak; do
  cause=4
  if [[ $mode == ebreak ]]; then cause=5; fi
  python3 tb/program.py "$mode"
  for core in reference pipeline; do
    iverilog -g2012 -I rtl/common -DCORE=rv32i_${core}_core -DCAUSE=$cause -s cores -o build/sim rtl/*/*.v tb/cores.v
    echo "$mode $core"
    vvp build/sim | tee build/$mode-$core.log
    grep -q '^CORE_PASS' build/$mode-$core.log
    mv trace.vcd build/$mode-$core.vcd
  done
done
