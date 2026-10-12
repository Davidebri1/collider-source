"""Resolve the rename conflicts with a real three-way merge.

origin/main moved lib/ to source/lib/. Six files I had edited were moved by
main and changed by main as well, so git could not join "I edited this" with
"main moved this" into one operation and reported a modify/delete instead.

That is a git bookkeeping limitation, not a real disagreement, so resolve it
the way git would have if it had connected the rename: three-way merge with
the common ancestor, my version, and main's version at the new path.
"""
import os, subprocess, sys

REPO = r"C:\Users\D\Documents\mavis"
BASE = subprocess.run(["git", "merge-base", "origin/main", "HEAD"],
                      cwd=REPO, capture_output=True, text=True).stdout.strip()

MOVED = [
    "lib/features/browser/screens/in_app_browser_sheet.dart",
    "lib/features/drawers/music_collection_drawer.dart",
    "lib/features/files/widgets/video_player_view.dart",
    "lib/features/market/screens/market_screen.dart",
    "lib/features/smartgen/screens/smartgen_screen.dart",
    "lib/features/wallpaper/widgets/windowless_theme_scroller.dart",
]

WORK = r"C:\Users\D\Documents\mavis\.mergework"
os.makedirs(WORK, exist_ok=True)


def blob(rev, path):
    r = subprocess.run(["git", "show", f"{rev}:{path}"], cwd=REPO,
                       capture_output=True, timeout=300)
    if r.returncode != 0:
        return None
    return r.stdout


def main():
    for old in MOVED:
        new = old.replace("lib/", "source/lib/", 1)
        base = blob(BASE, old)
        mine = blob("HEAD", old)
        theirs = blob("origin/main", new)
        if base is None or mine is None or theirs is None:
            print(f"  SKIP {old}  base={base is not None} mine={mine is not None} theirs={theirs is not None}")
            continue

        bp = os.path.join(WORK, "base")
        mp = os.path.join(WORK, "mine")
        tp = os.path.join(WORK, "theirs")
        for path, data in ((bp, base), (mp, mine), (tp, theirs)):
            with open(path, "wb") as f:
                f.write(data)

        merged = subprocess.run(
            ["git", "merge-file", "-p", "--diff3", mp, bp, tp],
            cwd=WORK, capture_output=True, timeout=300)
        text = merged.stdout
        clean = b"<<<<<<<" not in text
        print(f"{'CLEAN' if clean else 'CONFLICT':<10} {os.path.basename(old):<38} "
              f"base={len(base):>6} mine={len(mine):>6} theirs={len(theirs):>6}")
        if not clean:
            dest = os.path.join(WORK, os.path.basename(old) + ".merged")
            with open(dest, "wb") as f:
                f.write(text)
            print(f"           -> {dest}")


if __name__ == "__main__":
    main()