# /// script
# requires-python = ">=3.11"
# dependencies = ["matplotlib>=3.9", "numpy>=2.0"]
# ///
import re
import sys
from pathlib import Path

import matplotlib.pyplot as plt
import numpy as np

SCREEN_DIR = Path(sys.argv[1] if len(sys.argv) > 1 else "results/liang-pgc/fastq_screen")
OUT_FILE = Path(sys.argv[2] if len(sys.argv) > 2 else "results/liang-pgc/fastq_screen_stacked.png")
HUMAN_GENOME = "human_v49"
YEAST_GENOME = "yeast_R64"
RENAME = {"PSRT57": "batch1", "W6VTKX": "batch2"}
CATEGORIES = ["Human only", "Yeast only", "Human + yeast", "No hit"]
COLORS = ["#2a78d6", "#eb6834", "#1baf7a", "#b4b2a9"]
SURFACE = "#fcfcfb"
TEXT_PRIMARY = "#0b0b0b"
TEXT_SECONDARY = "#52514e"
GRID = "#e4e3df"
FIG_SIZE = (11, 5.5)
DPI = 200
BAR_WIDTH = 0.72
SEGMENT_GAP = 0.6
LABEL_YEAST = True
TITLE = "FastQ Screen: share of reads by genome (100k-read subset per sample)"


def parse(path):
    rows = {}
    no_hit = None
    for line in path.read_text().splitlines():
        if line.startswith("%Hit_no_genomes"):
            no_hit = float(line.split(":")[1])
            continue
        fields = line.split("\t")
        if fields[0] in (HUMAN_GENOME, YEAST_GENOME):
            rows[fields[0]] = [float(x) for x in fields[1:]]
    human, yeast = rows[HUMAN_GENOME], rows[YEAST_GENOME]
    human_only = human[4] + human[6]
    yeast_only = yeast[4] + yeast[6]
    both = human[8] + human[10]
    return [human_only, yeast_only, both, no_hit]


def label(path):
    name = re.sub(r"(\.fastp)?_screen\.txt$", "", path.name)
    for old, new in RENAME.items():
        name = name.replace(old, new, 1)
    return name


files = sorted(SCREEN_DIR.glob("*_screen.txt"), key=label)
if not files:
    sys.exit(f"no *_screen.txt in {SCREEN_DIR}")
samples = [label(f) for f in files]
values = np.array([parse(f) for f in files], dtype=np.float64)

fig, ax = plt.subplots(figsize=FIG_SIZE, facecolor=SURFACE)
ax.set_facecolor(SURFACE)
x = np.arange(len(samples))
bottom = np.zeros(len(samples), dtype=np.float64)
for i, (cat, color) in enumerate(zip(CATEGORIES, COLORS)):
    ax.bar(x, values[:, i], BAR_WIDTH, bottom=bottom, color=color, label=cat,
           edgecolor=SURFACE, linewidth=SEGMENT_GAP, zorder=3)
    bottom += values[:, i]

if LABEL_YEAST:
    for xi, (yeast, both) in enumerate(values[:, 1:3]):
        ax.text(xi, 101.5, f"{yeast:.2f}%\n({both:.2f}%)", ha="center", va="bottom",
                fontsize=7, color=TEXT_SECONDARY)
    ax.text(-0.9, 101.5, "yeast only\n(both)", ha="right", va="bottom", fontsize=7, color=TEXT_SECONDARY)

ax.set_xticks(x, samples, rotation=45, ha="right", fontsize=8, color=TEXT_PRIMARY)
ax.set_ylim(0, 112)
ax.set_yticks(range(0, 101, 20))
ax.set_ylabel("% of screened reads", color=TEXT_SECONDARY)
ax.tick_params(axis="y", colors=TEXT_SECONDARY, labelsize=8)
ax.grid(axis="y", color=GRID, linewidth=0.6, zorder=0)
for side in ("top", "right", "left"):
    ax.spines[side].set_visible(False)
ax.spines["bottom"].set_color(GRID)
ax.set_title(TITLE, loc="left", fontsize=11, color=TEXT_PRIMARY, pad=28)
ax.legend(ncol=4, loc="lower left", bbox_to_anchor=(0, 1.0), frameon=False, fontsize=8,
          labelcolor=TEXT_PRIMARY)
fig.tight_layout()
OUT_FILE.parent.mkdir(parents=True, exist_ok=True)
fig.savefig(OUT_FILE, dpi=DPI, facecolor=SURFACE)
print(f"wrote {OUT_FILE}")
for s, v in zip(samples, values):
    print(f"{s:28s} human={v[0]:6.2f} yeast={v[1]:6.2f} both={v[2]:5.2f} none={v[3]:5.2f}")
