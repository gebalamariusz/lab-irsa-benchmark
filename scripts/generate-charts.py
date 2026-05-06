"""
Generate blog post charts from benchmark CSV data.
Output: PNG files w Website/public/images/blog/
"""
import csv
import os
from pathlib import Path

import matplotlib.pyplot as plt
import matplotlib.patches as patches
import numpy as np

# Paths
LAB = Path(__file__).resolve().parent.parent
WEB_IMAGES = LAB.parent / "Website" / "public" / "images" / "blog"
WEB_IMAGES.mkdir(parents=True, exist_ok=True)

# Data from benchmarks
data = {
    "A\nInstance Profile": {"median": 3.37, "p95": 4.75, "mean": 3.12, "color": "#3b82f6"},
    "B\nIRSA-S3 (public)": {"median": 2.62, "p95": 3.69, "mean": 2.88, "color": "#10b981"},
    "C\nIRSA-CloudFront": {"median": 4.01, "p95": 13.68, "mean": 5.69, "color": "#f97316"},
    "D\nRoles Anywhere": {"median": 6.24, "p95": 8.08, "mean": 6.27, "color": "#a855f7"},
}

# ============================================================
# Chart 1: Cold start benchmark (median, p95, mean side-by-side)
# ============================================================
fig, ax = plt.subplots(figsize=(11, 6.5))
fig.patch.set_facecolor("#0f172a")
ax.set_facecolor("#0f172a")

setups = list(data.keys())
medians = [data[s]["median"] for s in setups]
p95s = [data[s]["p95"] for s in setups]
means = [data[s]["mean"] for s in setups]
colors = [data[s]["color"] for s in setups]

x = np.arange(len(setups))
width = 0.27

b1 = ax.bar(x - width, medians, width, label="Median", color=colors, edgecolor="white", linewidth=0.5)
b2 = ax.bar(x, means, width, label="Mean", color=colors, alpha=0.65, edgecolor="white", linewidth=0.5)
b3 = ax.bar(x + width, p95s, width, label="p95", color=colors, alpha=0.4, edgecolor="white", linewidth=0.5)

for bars in (b1, b2, b3):
    for bar in bars:
        h = bar.get_height()
        ax.text(bar.get_x() + bar.get_width() / 2, h + 0.15, f"{h:.2f}s",
                ha="center", va="bottom", fontsize=9, color="white")

ax.set_xticks(x)
ax.set_xticklabels(setups, color="white", fontsize=11)
ax.set_ylabel("Cold start (seconds)", color="white", fontsize=12)
ax.set_title("K3s pod cold start: kubectl apply → first sts:GetCallerIdentity OK\n10 runs per setup, median / mean / p95",
             color="white", fontsize=13, pad=15)
ax.set_ylim(0, 16)
ax.grid(axis="y", linestyle="--", alpha=0.2, color="white")
ax.spines["bottom"].set_color("white")
ax.spines["left"].set_color("white")
ax.spines["top"].set_visible(False)
ax.spines["right"].set_visible(False)
ax.tick_params(colors="white")

ax.legend(facecolor="#1e293b", edgecolor="white", labelcolor="white", loc="upper left",
          framealpha=0.9, fontsize=10)

# Annotation for Setup C bimodal
ax.annotate("Setup C bimodal: CF cold cache\n2/10 runs hit ~13.5s",
            xy=(2 + width, 13.68), xytext=(2.3, 14.5),
            color="#fbbf24", fontsize=9,
            arrowprops=dict(arrowstyle="->", color="#fbbf24", lw=1))

plt.tight_layout()
out = WEB_IMAGES / "k3s-aws-auth-cold-start-benchmark.png"
plt.savefig(out, dpi=150, facecolor="#0f172a", bbox_inches="tight")
print(f"[+] {out}")
plt.close()


# ============================================================
# Chart 2: Architecture diagram (4 setups schematic)
# ============================================================
fig, ax = plt.subplots(figsize=(13, 8))
fig.patch.set_facecolor("#0f172a")
ax.set_facecolor("#0f172a")
ax.set_xlim(0, 100)
ax.set_ylim(0, 100)
ax.axis("off")

ax.text(50, 96, "K3s pod → AWS auth: 4 architectures",
        ha="center", color="white", fontsize=15, fontweight="bold")
ax.text(50, 92, "All four end at AWS STS. The difference is what STS validates.",
        ha="center", color="#94a3b8", fontsize=11, style="italic")

# Helper: draw box
def box(x, y, w, h, label, color="#1e293b", border="#475569", text_color="white", fontsize=10):
    rect = patches.FancyBboxPatch((x, y), w, h,
                                    boxstyle="round,pad=0.5",
                                    linewidth=1.5,
                                    edgecolor=border, facecolor=color)
    ax.add_patch(rect)
    ax.text(x + w / 2, y + h / 2, label,
            ha="center", va="center", color=text_color, fontsize=fontsize)

def arrow(x1, y1, x2, y2, color="#64748b", label=""):
    ax.annotate("",
                xy=(x2, y2), xytext=(x1, y1),
                arrowprops=dict(arrowstyle="->", color=color, lw=1.5))
    if label:
        ax.text((x1 + x2) / 2, (y1 + y2) / 2 + 0.5, label,
                ha="center", color="#94a3b8", fontsize=8)

# Layout: 4 columns, 4 rows from pod → AWS STS
# Each column = one setup
# Common: top "Pod" label, bottom "AWS STS" label

cols = [
    {"x": 5, "title": "A: Instance Profile", "color": "#3b82f6"},
    {"x": 28, "title": "B: IRSA via S3", "color": "#10b981"},
    {"x": 51, "title": "C: IRSA via CloudFront", "color": "#f97316"},
    {"x": 74, "title": "D: Roles Anywhere", "color": "#a855f7"},
]

for c in cols:
    x = c["x"]
    box(x, 78, 22, 8, c["title"], color=c["color"], border="white",
        text_color="white", fontsize=11)

# Pod row
for c in cols:
    x = c["x"]
    box(x, 65, 22, 7, "Pod\n(aws-cli)", color="#1e293b", border="#94a3b8")

# Auth method row
auth_methods = [
    {"text": "IMDSv2\n(EC2 metadata)", "color": "#1e293b"},
    {"text": "Projected SA Token\n→ S3 public bucket\n(JWKS)", "color": "#1e293b"},
    {"text": "Projected SA Token\n→ CloudFront\n→ S3 private", "color": "#1e293b"},
    {"text": "Sidecar\n(aws_signing_helper)\n→ X.509 cert", "color": "#1e293b"},
]

for c, am in zip(cols, auth_methods):
    x = c["x"]
    box(x, 45, 22, 14, am["text"], color=am["color"], border=c["color"], fontsize=9)

# AWS STS validation row
validations = [
    "STS validates\nIMDSv2 token",
    "STS fetches JWKS\nfrom S3, validates JWT",
    "STS fetches JWKS\nvia CloudFront,\nvalidates JWT",
    "Roles Anywhere\nCreateSession,\nvalidates X.509",
]

for c, v in zip(cols, validations):
    x = c["x"]
    box(x, 25, 22, 13, v, color="#1e293b", border=c["color"], fontsize=9)

# Final row: temp creds
for c in cols:
    x = c["x"]
    box(x, 10, 22, 7, "AWS temp creds\n(1h TTL)", color="#15803d", border="white",
        text_color="white", fontsize=9)

# Arrows top → bottom inside each column
for c in cols:
    x = c["x"] + 11
    arrow(x, 65, x, 60)
    arrow(x, 45, x, 39)
    arrow(x, 25, x, 18)

# Bottom note
ax.text(50, 4,
        "Per-pod identity: Setup B/C/D ✓  │  Per-node only: Setup A  │  No K3s OIDC: Setup D",
        ha="center", color="#cbd5e1", fontsize=10)

plt.tight_layout()
out = WEB_IMAGES / "k3s-aws-auth-architecture.png"
plt.savefig(out, dpi=150, facecolor="#0f172a", bbox_inches="tight")
print(f"[+] {out}")
plt.close()

print("\n[*] Done.")
