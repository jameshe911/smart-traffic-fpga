"""Plot actual sampled RTL data; no synthetic signal values are added."""
import csv
from pathlib import Path

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
from matplotlib.patches import Patch

ROOT = Path(__file__).resolve().parents[1]
with (ROOT / "evidence" / "traffic_trace.csv").open(newline="") as stream:
    DATA = list(csv.DictReader(stream))
NAMES = ["NS straight", "NS left", "EW straight", "EW left"]
COLORS = ["#dc5555", "#299d68", "#e9ba31"]


def figure(rows, title, filename):
    fig, axes = plt.subplots(3, 1, figsize=(10, 6), sharex=True,
                             gridspec_kw={"height_ratios": [2.0, 1.2, 0.7]})
    origin = int(rows[0]["tick"])
    times = [int(row["tick"])-origin for row in rows]
    for row, time in zip(rows, times):
        for lane in range(4):
            color = 1 if int(row["green"], 2) & (1 << lane) else (
                2 if int(row["yellow"], 2) & (1 << lane) else 0)
            axes[0].broken_barh([(time, 1)], (3-lane-0.32, 0.64), facecolors=COLORS[color])
    axes[0].set_yticks(range(4), list(reversed(NAMES)))
    axes[0].set_ylim(-0.6, 3.6)
    axes[0].legend(handles=[Patch(color=COLORS[i], label=label)
                           for i, label in enumerate(["Red", "Green", "Yellow"])],
                   loc="upper right", ncol=3, bbox_to_anchor=(1, 1.27), frameon=False)
    for lane, color in ((0, "#126e98"), (2, "#a04d87")):
        vals = [int(row[f"c{lane}"]) if int(row["valid"], 16) & (1 << lane)
                else float("nan") for row in rows]
        axes[1].step(times, vals, where="post", label=NAMES[lane], color=color)
    axes[1].set_ylabel("Countdown (s)")
    axes[1].legend(loc="upper center", bbox_to_anchor=(0.5, 1.27), frameon=False, ncol=2)
    axes[2].step(times, [int(row["urgent"]) for row in rows], where="post",
                 color="#a04d87", label="Emergency active")
    axes[2].step(times, [int(row["pending"], 16) for row in rows], where="post",
                 color="#126e98", label="Pending mask")
    axes[2].set_yticks([0, 1, 2, 3])
    axes[2].legend(loc="upper right", frameon=False, ncol=2)
    axes[2].set_xlabel(f"Equivalent elapsed seconds (trace tick {origin} = 0 s)")
    for ax in axes:
        ax.grid(axis="x", alpha=0.2)
        ax.set_xlim(0, len(rows))
        ax.spines[["top", "right"]].set_visible(False)
    fig.suptitle(title, x=0.02, ha="left", fontsize=15)
    fig.text(0.02, 0.015, "Source: evidence/traffic_trace.csv. Countdown gaps mean invalid prediction (--).",
             fontsize=9)
    fig.tight_layout(rect=(0, 0.035, 1, 0.95))
    output = ROOT / "evidence" / filename
    fig.savefig(output, dpi=170)
    plt.close(fig)
    print(f"Wrote {filename} from trace ticks {rows[0]['tick']}..{rows[-1]['tick']}")


figure(DATA[:52], "Normal four-movement cycle | actual RTL trace", "normal_cycle.png")
first_urgent = next(index for index, row in enumerate(DATA) if row["urgent"] == "1")
# This directed case contains seven clearance seconds before the first urgent
# grant and ends at normal resume. The next row starts a separate reset test.
figure(DATA[first_urgent-7:first_urgent+25], "Emergency priority and normal resume | actual RTL trace",
       "emergency_cycle.png")
