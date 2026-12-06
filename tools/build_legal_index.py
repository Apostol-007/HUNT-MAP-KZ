#!/usr/bin/env python3
"""Index original PDF text by page without modifying source documents."""
import json
import pathlib
import subprocess
import sys
source, target = map(pathlib.Path, sys.argv[1:])
rows = []
for file in sorted(source.glob("*.pdf")):
    raw = subprocess.check_output(["pdftotext", "-layout", "-enc", "UTF-8", str(file), "-"], timeout=60).decode("utf-8")
    pages = raw.split("\f")
    if pages and not pages[-1].strip(): pages.pop()
    rows.extend({"id": file.stem, "page": i+1, "text": " ".join(page.split())} for i, page in enumerate(pages))
if not rows or not any(r["text"] for r in rows): raise SystemExit("No PDF text extracted")
target.write_text(json.dumps(rows, ensure_ascii=False), encoding="utf-8")
