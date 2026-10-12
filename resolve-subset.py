"""Resolve the conflicts where one side is a strict subset of the other.

web_frame_web and web_frame_native: origin/main's constructors are
`({key, url})`; mine add zoom, findRequests and clearRequests for the browser
rail. Main's is a strict subset, so taking mine loses nothing of main's and
keeps the rail working.

premium_theme_market_view: mine dropped _kActionHeight, _kNoSongsGap and
_kCapsuleHeight, but _kLabelsBlockHeight still references _kActionHeight just
below the conflict. Taking mine would not compile. Take main's constants and
keep my comment, which records where the numbers came from.
"""
import os, subprocess

REPO = r"C:\Users\D\Documents\mavis"

KEEP_MINE = [
    "source/lib/features/browser/web_frame_web.dart",
    "source/lib/features/browser/web_frame_native.dart",
]
KEEP_THEIRS = [
    "source/lib/features/theme/premium_theme_market_view.dart",
]


def blob(rev, path):
    r = subprocess.run(["git", "show", f"{rev}:{path}"], cwd=REPO,
                       capture_output=True, timeout=300)
    return None if r.returncode else r.stdout


def clean_markers(path):
    """Take the 'ours' side of every marker block."""
    text = open(path, encoding="utf-8", errors="replace").read()
    out, state = [], "normal"
    for line in text.split("\n"):
        if line.startswith("<<<<<<<"):
            state = "ours"
        elif line.startswith("=======") and state == "ours":
            state = "theirs"
        elif line.startswith(">>>>>>>"):
            state = "normal"
        elif state == "ours":
            out.append(line)
        elif state == "theirs":
            pass
    open(path, "w", encoding="utf-8", newline="\n").write("\n".join(out))
    return "<<<<<<<" not in "\n".join(out)


for rel in KEEP_MINE:
    data = blob("HEAD", rel)
    if data:
        open(os.path.join(REPO, rel), "wb").write(data)
    ok = clean_markers(os.path.join(REPO, rel))
    print(f"KEPT MINE    {os.path.basename(rel):<40} markers_left={not ok}")

for rel in KEEP_THEIRS:
    ok = clean_markers(os.path.join(REPO, rel))
    # my comment is worth keeping; splice it above main's constants
    text = open(os.path.join(REPO, rel), encoding="utf-8", errors="replace").read()
    if "v8.4 (Figma 1:11): p8, heading 28" not in text:
        anchor = "const double _kActionHeight"
        note = ("// v8.4 (Figma 1:11): p8, heading 28, +8 subtitle 24, +4 line 20, +16 player\n"
                "// 80 (+ the theme's songs when it has any).\n")
        if anchor in text:
            text = text.replace(anchor, note + anchor, 1)
            open(os.path.join(REPO, rel), "w", encoding="utf-8", newline="\n").write(text)
    print(f"KEPT THEIRS  {os.path.basename(rel):<40} markers_left={not ok}")
    subprocess.run(["git", "add", os.path.join(REPO, rel)], cwd=REPO, capture_output=True)
for rel in KEEP_MINE:
    subprocess.run(["git", "add", os.path.join(REPO, rel)], cwd=REPO, capture_output=True)

left = subprocess.run(["git", "diff", "--name-only", "--diff-filter=U"],
                      cwd=REPO, capture_output=True, text=True).stdout.split()
print(f"\nremaining conflicts: {len(left)}")
for f in left:
    print("  ", f)