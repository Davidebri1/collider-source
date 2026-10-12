"""Apply resolutions to the twelve rename/content conflicts.

Two files are settled without judgement: I moved music_collection_drawer by 8
lines and smartgen_screen by 13, while origin/main rewrote them by 569 and
1294. Those take main's version. Everything else gets a three-way merge
against the common ancestor, which is clean for most of them because one side
barely moved.

Output goes to the new source/lib/ path and the old lib/ path is removed, which
is what origin/main intended; leaving both would give the build two copies of
every screen.
"""
import os, shutil, subprocess

REPO = r"C:\Users\D\Documents\mavis"
BASE = subprocess.run(["git", "merge-base", "origin/main", "HEAD"],
                      cwd=REPO, capture_output=True, text=True).stdout.strip()
WORK = os.path.join(REPO, ".mergework")
os.makedirs(WORK, exist_ok=True)

# main rewrote these outright; my edits were a lint sweep
TAKE_MAIN = [
    "lib/features/drawers/music_collection_drawer.dart",
    "lib/features/smartgen/screens/smartgen_screen.dart",
]

THREE_WAY = [
    "lib/features/browser/screens/in_app_browser_sheet.dart",
    "lib/features/files/widgets/video_player_view.dart",
    "lib/features/market/screens/market_screen.dart",
    "lib/features/wallpaper/widgets/windowless_theme_scroller.dart",
    "lib/features/apps/apps_popup_pane.dart",
    "lib/features/browser/web_frame_native.dart",
    "lib/features/browser/web_frame_web.dart",
    "lib/features/nav/side_nav_rail.dart",
    "lib/features/theme/premium_theme_market_view.dart",
    "lib/main.dart",
]

# I created ticker_sheet during the rebuild; main moved the directory it lives in
TICKER_OLD = "lib/features/ticker/widgets/ticker_sheet.dart"
TICKER_NEW = "source/lib/features/ticker/widgets/ticker_sheet.dart"


def blob(rev, path):
    r = subprocess.run(["git", "show", f"{rev}:{path}"], cwd=REPO,
                       capture_output=True, timeout=300)
    return None if r.returncode else r.stdout


def stage(path):
    subprocess.run(["git", "add", path], cwd=REPO, capture_output=True)


def drop(path):
    subprocess.run(["git", "rm", "-q", "--cached", "--ignore-unmatch", path],
                   cwd=REPO, capture_output=True)


clean, conflicted = [], []

for old in TAKE_MAIN:
    new = old.replace("lib/", "source/lib/", 1)
    data = blob("origin/main", new)
    if data is None:
        print(f"  !! main has no {new}")
        continue
    with open(os.path.join(REPO, new), "wb") as f:
        f.write(data)
    drop(old)
    stage(new)
    print(f"TAKE MAIN  {os.path.basename(old)}")

for old in THREE_WAY:
    new = old.replace("lib/", "source/lib/", 1)
    base, mine, theirs = blob(BASE, old), blob("HEAD", old), blob("origin/main", new)
    if base is None or mine is None or theirs is None:
        print(f"  SKIP {old}")
        continue
    bp, mp, tp = (os.path.join(WORK, n) for n in ("b", "m", "t"))
    for p, d in ((bp, base), (mp, mine), (tp, theirs)):
        with open(p, "wb") as f:
            f.write(d)
    out = subprocess.run(["git", "merge-file", "-p", mp, bp, tp],
                         cwd=WORK, capture_output=True, timeout=300).stdout
    is_clean = b"<<<<<<<" not in out
    with open(os.path.join(REPO, new), "wb") as f:
        f.write(out)
    drop(old)
    stage(new)
    (clean if is_clean else conflicted).append(new)
    print(f"{'merged   ' if is_clean else 'CONFLICT '} {os.path.basename(old):<42} "
          f"hunks={out.count(b'<<<<<<<')}")

# ticker_sheet: mine, at the new path
tdata = blob("HEAD", TICKER_OLD)
if tdata:
    with open(os.path.join(REPO, TICKER_NEW), "wb") as f:
        f.write(tdata)
    drop(TICKER_OLD)
    stage(TICKER_NEW)
    print("TAKE MINE  ticker_sheet.dart -> " + TICKER_NEW)

print(f"\nclean: {len(clean)}   still conflicted: {len(conflicted)}")
for c in conflicted:
    print("  ", os.path.relpath(os.path.join(REPO, c), REPO))