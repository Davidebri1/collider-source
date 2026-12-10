"""Say what each remaining conflict is actually about, in product terms.

Before capturing anything, it is worth being clear that these are not five
text conflicts. Each is two different screens competing for the same file, so
what the user needs to see is the screen, not the diff.
"""
import os, re, subprocess

REPO = r"C:\Users\D\Documents\mavis"
FILES = {
    "source/lib/main.dart": "app shell",
    "source/lib/features/market/screens/market_screen.dart": "Discover Market",
    "source/lib/features/browser/screens/in_app_browser_sheet.dart": "in-app browser",
    "source/lib/features/apps/apps_popup_pane.dart": "Apps platter",
    "source/lib/features/wallpaper/widgets/windowless_theme_scroller.dart": "Theme Gallery",
}

BLOCK = re.compile(r"<<<<<<<[^\n]*\n(.*?)\n?=======\n(.*?)>>>>>>>[^\n]*", re.S)


def summarise(block):
    """Pull out the identifiers a reader would care about."""
    words = set(re.findall(r"\b(?:[A-Z][a-z]+[A-Za-z]*|[a-z]+_[a-z_]+)\b", block))
    stop = {"Widget", "BuildContext", "const", "final", "return", "void", "String",
            "double", "bool", "int", "null", "true", "false", "this", "super",
            "key", "child", "children", "size", "width", "height", "padding",
            "edge", "insets", "only", "from", "import", "package", "flutter",
            "material", "dart", "ui", "source", "features", "core", "lib"}
    interesting = [w for w in sorted(words) if w not in stop and len(w) > 4]
    return interesting[:14]


for rel, screen in FILES.items():
    p = os.path.join(REPO, rel)
    if not os.path.exists(p):
        continue
    text = open(p, encoding="utf-8", errors="replace").read()
    hunks = BLOCK.findall(text)
    print("=" * 74)
    print(f"{os.path.basename(rel)}  --  {screen}   ({len(hunks)} contested blocks)")
    print("=" * 74)
    for i, (mine, theirs) in enumerate(hunks, 1):
        a = summarise(mine)
        b = summarise(theirs)
        print(f"\n  block {i}:  rebuild {len(mine.splitlines()):>4} lines   "
              f"main {len(theirs.splitlines()):>4} lines")
        print(f"    rebuild brings: {', '.join(a) if a else '(nothing new)'}")
        print(f"    main brings:    {', '.join(b) if b else '(nothing new)'}")
    print()