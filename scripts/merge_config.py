# /// script
# requires-python = ">=3.11"
# dependencies = ["tomlkit"]
# ///
"""Merge a repository settings file (JSON or TOML) into a tool's own.

Usage: merge_config.py SRC DEST

A missing or empty DEST becomes a copy of SRC. Otherwise SRC's keys are set in DEST and DEST's
other keys, comments and layout stay: tables merge deeply, arrays keep DEST's entries and add
SRC's, and each `mcp_servers.<name>` in SRC replaces DEST's whole entry. A symlinked DEST
updates its target; the result keeps DEST's mode and replaces it atomically.
"""

import json
import os
import sys
import tempfile
from collections.abc import Mapping

import tomlkit


def merge(dest, src, path=()):
    for key, value in src.items():
        if (
            isinstance(value, Mapping)
            and isinstance(dest.get(key), Mapping)
            and path != ("mcp_servers",)
        ):
            merge(dest[key], value, path + (key,))
        elif isinstance(value, list) and isinstance(dest.get(key), list):
            dest[key] = dest[key] + [item for item in value if item not in dest[key]]
        else:
            dest[key] = value


def main():
    src, dest = sys.argv[1:]
    fmt = json if src.endswith(".json") else tomlkit
    with open(src) as f:
        text = f.read()
    target = os.path.realpath(dest)
    os.makedirs(os.path.dirname(target), exist_ok=True)
    mode = 0o600
    if os.path.exists(target) and os.path.getsize(target) > 0:
        mode = os.stat(target).st_mode & 0o7777
        with open(target) as f:
            merged = fmt.load(f)
        merge(merged, fmt.loads(text))
        if fmt is json:
            text = json.dumps(merged, indent=2, ensure_ascii=False) + "\n"
        else:
            text = tomlkit.dumps(merged)
        fmt.loads(text)
    fd, tmp = tempfile.mkstemp(dir=os.path.dirname(target), prefix=os.path.basename(target) + ".")
    try:
        with os.fdopen(fd, "w") as f:
            f.write(text)
        os.chmod(tmp, mode)
        os.replace(tmp, target)
    except BaseException:
        os.unlink(tmp)
        raise


if __name__ == "__main__":
    main()
