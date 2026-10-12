"""Work out who actually changed what, so each conflict gets a defensible answer.

Six files were reported as modify/delete because origin/main moved lib/ to
source/lib/ while I had edits on them. Underneath that bookkeeping there are
three different situations and they do not have the same answer:

  I barely touched it, main rewrote it   -> take main
  I rewrote it, main barely touched it   -> take mine
  both rewrote it                        -> merge for real

Deciding by guessing wastes effort on files where one side barely moved.
Measure how far each side travelled from the common ancestor and let that
drive the resolution.
"""
import os, subprocess

REPO = r"C:\Users\D\Documents\mavis"
BASE = subprocess.run(["git", "merge-base", "origin/main", "HEAD"],
                      cwd=REPO, capture_output=True, text=True).stdout.strip()

FILES = [
    "lib/features/browser/screens/in_app_browser_sheet.dart",
    "lib/features/drawers/music_collection_drawer.dart",
    "lib/features/files/widgets/video_player_view.dart",
    "lib/features/market/screens/market_screen.dart",
    "lib/features/smartgen/screens/smartgen_screen.dart",
    "lib/features/wallpaper/widgets/windowless_theme_scroller.dart",
    "lib/features/apps/apps_popup_pane.dart",
    "lib/features/browser/web_frame_native.dart",
    "lib/features/browser/web_frame_web.dart",
    "lib/features/nav/side_nav_rail.dart",
    "lib/features/theme/premium_theme_market_view.dart",
    "lib/main.dart",
]


def lines(rev, path):
    r = subprocess.run(["git", "show", f"{rev}:{path}"], cwd=REPO,
                       capture_output=True, timeout=300)
    if r.returncode != 0:
        return None
    return r.stdout.count(b"\n")


def changed(rev_a, path_a, rev_b, path_b):
    """Lines added+removed going from a to b."""
    r = subprocess.run(["git", "diff", "--numstat", rev_a, rev_b, "--", path_a],
                       cwd=REPO, capture_output=True, text=True, timeout=300)
    if r.stdout.strip():
        p = r.stdout.split("\t")
        return int(p[0]) + int(p[1])
    return 0


print(f"{'file':<46}{'base':>6}{'mine':>7}{'main':>7}{'mine chg':>10}{'main chg':>10}  call")
print("-" * 96)
rows = []
for f in FILES:
    new = f.replace("lib/", "source/lib/", 1) if f.startswith("lib/") else f
    b = lines(BASE, f)
    m = lines("HEAD", f)
    t = lines("origin/main", new)
    if b is None:
        print(f"{f:<46}{'n/a':>6}  (not in base - added by one side)")
        continue
    mine_chg = changed(BASE, f, "HEAD", f)
    main_chg = changed(BASE, f, "origin/main", new)
    if main_chg > 400 and mine_chg < 40:
        call = "TAKE MAIN"
    elif mine_chg > 400 and main_chg < 40:
        call = "TAKE MINE"
    else:
        call = "MERGE BY HAND"
    rows.append((f, new, b, m, t, mine_chg, main_chg, call))
    print(f"{os.path.basename(f):<46}{b:>6}{m:>7}{t:>7}{mine_chg:>10}{main_chg:>10}  {call}")