#!/bin/sh
set -eu
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
TOOLS="$ROOT/../../work/linux_tools/runtime/usr"
if command -v iverilog >/dev/null 2>&1; then
    IVERILOG=iverilog
    VVP=vvp
    LIB=""
else
    IVERILOG="$TOOLS/bin/iverilog"
    VVP="$TOOLS/bin/vvp"
    LIB="$TOOLS/lib/x86_64-linux-gnu/ivl"
fi
mkdir -p "$ROOT/evidence"
cd "$ROOT/evidence"
if [ -n "$LIB" ]; then
    "$IVERILOG" -B "$LIB" -g2012 -Wall -s tb_traffic_core -o traffic_core.vvp ../rtl/traffic_core.v ../sim/tb_traffic_core.v
else
    "$IVERILOG" -g2012 -Wall -s tb_traffic_core -o traffic_core.vvp ../rtl/traffic_core.v ../sim/tb_traffic_core.v
fi
"$VVP" traffic_core.vvp
if [ -n "$LIB" ]; then
    "$IVERILOG" -B "$LIB" -g2012 -Wall -s tb_traffic_top -o traffic_top.vvp ../rtl/*.v ../sim/tb_traffic_top.v
else
    "$IVERILOG" -g2012 -Wall -s tb_traffic_top -o traffic_top.vvp ../rtl/*.v ../sim/tb_traffic_top.v
fi
"$VVP" traffic_top.vvp
