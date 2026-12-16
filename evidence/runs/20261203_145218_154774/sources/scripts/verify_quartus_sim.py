"""Replay RTL stimulus in Quartus, then compare stable output samples."""
import argparse
from bisect import bisect_right
from pathlib import Path

from vcdvcd import VCDVCD

ROOT = Path(__file__).resolve().parents[1]
EVIDENCE = ROOT / "evidence"
INPUTS = {"clk": 1, "rst": 1, "tick_s": 1, "adaptive": 1,
          "demand": 8, "emergency_req": 2}
OUTPUTS = {"movement": 2, "stage": 2, "remaining": 7, "green": 4,
           "yellow": 4, "red": 4, "right_green": 4, "emergency_active": 1,
           "pending": 2, "schedule_valid": 1, "countdown": 28,
           "countdown_valid": 4}


def rtl_signal(vcd, port, width):
    suffix = f"[{width-1}:0]" if width > 1 else ""
    return vcd[f"tb_traffic_core.dut.{port}{suffix}"]


def make_vectors():
    vcd = VCDVCD(str(EVIDENCE / "traffic_core.vcd"))
    ns_per_unit = float(vcd.timescale["timescale"]) * 1e9
    end = vcd.endtime * ns_per_unit + 10
    lines = [f"HEADER {{ VERSION = 1; TIME_UNIT = ns; DATA_OFFSET = 0.0; "
             f"DATA_DURATION = {end:.3f}; SIMULATION_TIME = 0.0; "
             "GRID_PHASE = 0.0; GRID_PERIOD = 10.0; GRID_DUTY_CYCLE = 50; }"]
    channels = []
    for direction, ports in (("INPUT", INPUTS), ("OUTPUT", OUTPUTS)):
        for port, width in ports.items():
            for bit in range(width):
                name = f"{port}[{bit}]" if width > 1 else port
                channels.append(name)
                lines.append(f'SIGNAL("{name}") {{ VALUE_TYPE = NINE_LEVEL_BIT; '
                             f'SIGNAL_TYPE = SINGLE_BIT; WIDTH = 1; LSB_INDEX = -1; '
                             f'DIRECTION = {direction}; PARENT = ""; }}')
                transitions = [(0.0, "X")]
                if direction == "INPUT":
                    transitions = []
                    for time, value in rtl_signal(vcd, port, width).tv:
                        level = value.zfill(width)[width - 1 - bit].upper()
                        if not transitions or level != transitions[-1][1]:
                            transitions.append((time * ns_per_unit, level))
                lines.append(f'TRANSITION_LIST("{name}") {{ NODE {{ REPEAT = 1;')
                for index, (time, level) in enumerate(transitions):
                    until = transitions[index+1][0] if index+1 < len(transitions) else end
                    if until > time:
                        lines.append(f"LEVEL {level} FOR {until-time:.3f};")
                lines.append("} }")
    for index, name in enumerate(channels):
        lines.append(f'DISPLAY_LINE {{ CHANNEL = "{name}"; EXPAND_STATUS = COLLAPSED; '
                     f'RADIX = Binary; TREE_INDEX = {index}; TREE_LEVEL = 0; }}')
    path = EVIDENCE / "core_stimulus.vwf"
    path.write_text("\n".join(lines) + "\n", encoding="ascii")
    print(f"Wrote {path.name}: {len(channels)} channels, duration {end:.3f} ns")


def compare(result):
    expected = VCDVCD(str(EVIDENCE / "traffic_core.vcd"))
    actual = VCDVCD(str(result))
    # Quartus names each port bit separately. Match the leaf name without
    # depending on the scope name emitted by this installation.
    by_name = {}
    for reference in actual.signals:
        leaf = reference.rsplit(".", 1)[-1].rsplit("|", 1)[-1]
        by_name[leaf] = actual[reference]
    def at(signal, tick):
        items = signal.tv
        pos = bisect_right(items, (tick, "~")) - 1
        return items[pos][1].lower() if pos >= 0 else "x"
    checks = 0
    unit_expected = float(expected.timescale["timescale"])
    unit_actual = float(actual.timescale["timescale"])
    for time, value in rtl_signal(expected, "clk", 1).tv:
        if value != "1":
            continue
        # Sampling 2 ns after a clock avoids zero-delay delta ordering effects.
        sample = time * unit_expected + 2e-9
        for port, width in OUTPUTS.items():
            want = at(rtl_signal(expected, port, width), round(sample/unit_expected)).zfill(width)
            got = "".join(at(by_name[f"{port}[{bit}]" if width > 1 else port],
                             round(sample/unit_actual))[-1]
                          for bit in reversed(range(width)))
            if got != want:
                raise AssertionError(f"{sample*1e9:.3f}ns {port}: RTL={want} Quartus={got}")
            checks += 1
    print(f"ALL PASS Quartus functional equivalence checks={checks}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--compare", type=Path)
    options = parser.parse_args()
    if options.compare:
        compare(options.compare)
    else:
        make_vectors()
