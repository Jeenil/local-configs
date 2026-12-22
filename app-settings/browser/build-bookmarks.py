#!/usr/bin/env python3
"""Convert a bookmarks JSON file into a Netscape bookmarks HTML file.

Chrome and Edge both import this format (Bookmarks manager > Import).

JSON shape: {"Folder": {"Subfolder": {"Name": "https://url"}}}

Usage: build-bookmarks.py bookmarks.chrome.local.json [out.html]
"""
import html
import json
import sys
from pathlib import Path


def render(node, depth=1):
    pad = "    " * depth
    lines = []
    for name, value in node.items():
        if isinstance(value, dict):
            lines.append(f"{pad}<DT><H3>{html.escape(name)}</H3>")
            lines.append(f"{pad}<DL><p>")
            lines.extend(render(value, depth + 1))
            lines.append(f"{pad}</DL><p>")
        else:
            lines.append(
                f'{pad}<DT><A HREF="{html.escape(value, quote=True)}">{html.escape(name)}</A>'
            )
    return lines


def main():
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    src = Path(sys.argv[1])
    out = Path(sys.argv[2]) if len(sys.argv) > 2 else src.with_suffix(".html")
    tree = json.loads(src.read_text(encoding="utf-8"))
    body = "\n".join(render(tree))
    out.write_text(
        "<!DOCTYPE NETSCAPE-Bookmark-file-1>\n"
        '<META HTTP-EQUIV="Content-Type" CONTENT="text/html; charset=UTF-8">\n'
        "<TITLE>Bookmarks</TITLE>\n<H1>Bookmarks</H1>\n<DL><p>\n"
        f"{body}\n</DL><p>\n",
        encoding="utf-8",
    )
    print(out)


if __name__ == "__main__":
    main()
