#!/bin/sh
# RTL simulation entry point (requires Icarus Verilog on PATH).
set -eu
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
mkdir -p "$ROOT/evidence"
cd "$ROOT/evidence"

iverilog -g2012 -Wall -s tb_traffic_core -o traffic_core.vvp \
    ../rtl/traffic_core.v ../sim/tb_traffic_core.v
vvp traffic_core.vvp

iverilog -g2012 -Wall -s tb_traffic_top -o traffic_top.vvp \
    ../rtl/*.v ../sim/tb_traffic_top.v
vvp traffic_top.vvp
