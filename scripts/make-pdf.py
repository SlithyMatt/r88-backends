#!/usr/bin/env python3
"""Print a Markdown document to PDF, as the MiSTeRocket repository's
tools/make_docs.py does: Markdown to HTML, then headless Chrome.

    python3 scripts/make-pdf.py [--subtitle TEXT] INPUT.md OUTPUT.pdf

Links to headings in the document stay links in the PDF, with GitHub's
anchors. --subtitle adds a line under the title (a version, say).

Needs the Python package markdown and Google Chrome or Chromium: $CHROME,
or found where it is usually installed, or on PATH.
"""
import argparse
import html
import os
import re
import shutil
import subprocess
import sys
import tempfile

import markdown

CSS = """
body { font-family: -apple-system, "Segoe UI", Helvetica, Arial, sans-serif; font-size: 10.5pt;
       line-height: 1.45; color: #222; max-width: 100%; }
h1 { font-size: 20pt; border-bottom: 1px solid #ccc; padding-bottom: 4px; margin-bottom: 2px; }
h2 { font-size: 15pt; border-bottom: 1px solid #ddd; padding-bottom: 3px; margin-top: 1.4em; }
h3 { font-size: 12.5pt; margin-top: 1.2em; }
h2, h3 { break-after: avoid; }
code { font-family: Menlo, Consolas, "DejaVu Sans Mono", monospace; font-size: 9pt;
       background: #f3f3f3; padding: 0 2px; }
pre { background: #f5f5f5; border: 1px solid #ddd; padding: 6px 8px; overflow-x: hidden;
      white-space: pre-wrap; word-break: break-all; break-inside: avoid; }
pre code { background: none; padding: 0; }
table { border-collapse: collapse; margin: 0.6em 0; font-size: 9.5pt; }
th, td { border: 1px solid #ccc; padding: 3px 6px; vertical-align: top; }
th { background: #f0f0f0; }
tr { break-inside: avoid; }
td:first-child code { white-space: nowrap; }
a { color: #0550ae; text-decoration: none; }
.subtitle { color: #666; font-size: 9.5pt; margin-bottom: 1.4em; }
@page { margin: 16mm 14mm; }
"""

CHROMES = [
    "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome",
    "/Applications/Chromium.app/Contents/MacOS/Chromium",
    r"C:\Program Files\Google\Chrome\Application\chrome.exe",
    r"C:\Program Files (x86)\Google\Chrome\Application\chrome.exe",
]


def find_chrome():
    if os.environ.get("CHROME"):
        return os.environ["CHROME"]
    for path in CHROMES:
        if os.path.exists(path):
            return path
    for name in ("google-chrome", "google-chrome-stable", "chromium", "chromium-browser", "chrome"):
        path = shutil.which(name)
        if path:
            return path
    sys.exit("make-pdf: can't find Chrome or Chromium (set CHROME)")


def slugify(text, sep):
    """GitHub's heading anchors: lower case, punctuation dropped, spaces to -"""
    text = html.unescape(re.sub(r"<[^>]+>", "", text)).lower()
    text = re.sub(r"[^\w\- ]", "", text)
    return text.replace(" ", sep)


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("input")
    ap.add_argument("output")
    ap.add_argument("--subtitle")
    args = ap.parse_args()

    with open(args.input, encoding="utf-8") as f:
        text = f.read()
    body = markdown.markdown(text, extensions=["tables", "fenced_code", "toc"],
                             extension_configs={"toc": {"slugify": slugify}})
    # A | in a table cell is written \|; in a code span, markdown keeps the \
    body = body.replace("\\|", "|")
    title = re.search(r"^# (.+)$", text, re.M)
    title = title.group(1) if title else os.path.basename(args.input)
    if args.subtitle:
        body = re.sub(r"(</h1>)", r'\1<p class="subtitle">%s</p>' % html.escape(args.subtitle),
                      body, count=1)
    page = ('<!DOCTYPE html><html><head><meta charset="utf-8"><title>%s</title>'
            "<style>%s</style></head><body>%s</body></html>" % (html.escape(title), CSS, body))

    out = os.path.abspath(args.output)
    os.makedirs(os.path.dirname(out), exist_ok=True)
    with tempfile.TemporaryDirectory() as tmp:
        page_path = os.path.join(tmp, "page.html")
        with open(page_path, "w", encoding="utf-8") as f:
            f.write(page)
        cmd = [find_chrome(), "--headless", "--disable-gpu", "--no-sandbox",
               "--no-pdf-header-footer", "--user-data-dir=" + os.path.join(tmp, "profile"),
               "--print-to-pdf=" + out, "file://" + page_path.replace(os.sep, "/")]
        r = subprocess.run(cmd, capture_output=True, text=True, timeout=120)
    if r.returncode != 0 or not os.path.exists(out):
        sys.exit("make-pdf: Chrome failed:\n" + r.stderr)
    print("wrote", out)


if __name__ == "__main__":
    main()
