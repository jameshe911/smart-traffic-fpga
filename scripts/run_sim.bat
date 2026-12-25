@echo off
rem Native Windows runner for RTL self-checking simulations (no WSL needed).
rem Requires iverilog.exe and vvp.exe in PATH.
setlocal
cd /d "%~dp0\.."
if not exist evidence mkdir evidence
cd evidence

echo === [1/2] traffic_core unit and stress tests ===
iverilog -g2012 -s tb_traffic_core -o traffic_core.vvp ..\rtl\traffic_core.v ..\sim\tb_traffic_core.v || exit /b 1
vvp traffic_core.vvp || exit /b 1

echo === [2/2] traffic_top peripheral tests ===
iverilog -g2012 -s tb_traffic_top -o traffic_top.vvp ..\rtl\input_filter.v ..\rtl\traffic_core.v ..\rtl\traffic_top.v ..\sim\tb_traffic_top.v || exit /b 1
vvp traffic_top.vvp || exit /b 1

echo === ALL RTL SIMULATION SUITES PASSED ===
endlocal
