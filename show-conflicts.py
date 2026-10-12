"""Show what is actually contested in each remaining conflict."""
import os, re, subprocess

REPO = r"C:\Users\D\Documents\mavis"
FILES = [
    "source/lib/features/browser/web_frame_web.dart",
    "source/lib/features/browser/web_frame_native.dart",
    "source/lib/features/theme/premium_theme_market_view.dart",
    "source/lib/features/apps/apps_popup_pane.dart",
    "source/lib/features/nav/side_nav_rail.dart",
    "source/lib/features/wallpaper/widgets/windowless_theme_scroller.dart",
    "source/lib/features/browser/screens/in_app_browser_sheet.dart",
]
for rel in FILES:
    p = os.path.join(REPO, rel)
    if not os.path.exists(p):
        continue
    lines = open(p, encoding="utf-8", errors="replace").read().split("\n")
    print("=" * 78)
    print(rel, f"({len(lines)} lines)")
    print("=" * 78)
    i, n = 0, 0
    while i < len(lines):
        if lines[i].startswith("<<<<<<<"):
            n += 1
            start = max(0, i - 3)
            j = i
            while j < len(lines) and not lines[j].startswith(">>>>>>>"):
                j += 1
            end = min(len(lines), j + 4)
            print(f"\n--- hunk {n}, lines {i+1}-{j+1} ---")
            for k in range(start, end):
                mark = "  " if start <= i <= k <= j else ".."
                print(f"{mark}{k+1:5d}| {lines[k][:150]}")
            i = j
        i += 1
    print()