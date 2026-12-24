#!/usr/bin/env python3
"""Decode assets/*.png.b64 back to PNG files.

The logo PNGs are stored in the repo as base64 text so the project can be
uploaded through tools that only accept text files. The GitHub Actions
builder runs this automatically before building Android and Windows.
For local builds run:  python3 tools/decode_assets.py assets
"""
import base64
import pathlib
import sys

folder = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else "assets")
for b64_file in sorted(folder.glob("*.b64")):
    out = folder / b64_file.name[:-4]  # strip .b64
    out.write_bytes(base64.b64decode(b64_file.read_text()))
    print(f"decoded {b64_file.name} -> {out.name}")
