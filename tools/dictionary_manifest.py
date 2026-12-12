#!/usr/bin/env python3
"""Generate the small identity bundled with a read-only dictionary asset."""
import hashlib
import json
import os
import re
from pathlib import Path
import sys
import tempfile


def write_manifest(asset: Path, *, force: bool = False) -> None:
    asset = asset.resolve()
    target = Path(str(asset) + ".manifest.json")
    stat = asset.stat()
    # Build hooks run often. Rehash only if the baked file changed.
    stamp = {"size": stat.st_size, "mtime_ns": stat.st_mtime_ns}
    if not force:
        try:
            current = json.loads(target.read_text())
            if (isinstance(current, dict)
                    and all(current.get(k) == v for k, v in stamp.items())
                    and isinstance(current.get("sha256"), str)
                    and re.fullmatch(r"[a-f0-9]{64}", current["sha256"])):
                return
        except (OSError, ValueError, KeyError, TypeError):
            pass
    digest = hashlib.sha256()
    with asset.open("rb") as source:
        for chunk in iter(lambda: source.read(1024 * 1024), b""):
            digest.update(chunk)
    payload = {**stamp, "sha256": digest.hexdigest()}
    temporary = None
    try:
        with tempfile.NamedTemporaryFile(mode="w", dir=asset.parent, delete=False) as out:
            temporary = Path(out.name)
            json.dump(payload, out, sort_keys=True)
            out.write("\n")
            out.flush()
            os.fsync(out.fileno())
        temporary.replace(target)
    finally:
        if temporary is not None:
            temporary.unlink(missing_ok=True)


if __name__ == "__main__":
    write_manifest(Path(sys.argv[1]))
