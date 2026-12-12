#!/usr/bin/env python3
"""Fail native builds with a clear recovery command when kanjivg.sqlite is missing or stale."""
from __future__ import annotations

import hashlib
import json
import os
from pathlib import Path
import re
import sqlite3
import sys

BAKE_COMMAND = "python3 tools/build_kanjivg_sqlite/build_kanjivg_sqlite.py"


def repo_root() -> Path:
    return Path(__file__).resolve().parents[1]


def default_output() -> Path:
    override = os.environ.get("KANJIVG_OUTPUT")
    if override:
        return Path(override)
    return repo_root() / "assets" / "dict" / "kanjivg.sqlite"


def _fail(reason: str) -> int:
    print(
        f"error: {reason}\n"
        f"Generate the KanjiVG stroke-order asset before building:\n"
        f"  {BAKE_COMMAND}",
        file=sys.stderr,
    )
    return 1


def check_kanjivg(asset: Path) -> int:
    if not asset.is_file():
        return _fail(f"missing KanjiVG asset at {asset}.")
    asset = asset.resolve()
    try:
        size = asset.stat().st_size
    except OSError as exc:
        return _fail(f"cannot stat KanjiVG asset {asset}: {exc}.")
    if size <= 0:
        return _fail(f"KanjiVG asset {asset} is empty.")

    manifest_path = Path(str(asset) + ".manifest.json")
    if not manifest_path.is_file():
        return _fail(f"missing KanjiVG manifest at {manifest_path}.")
    try:
        manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    except (OSError, ValueError) as exc:
        return _fail(f"invalid KanjiVG manifest {manifest_path}: {exc}.")
    if not isinstance(manifest, dict):
        return _fail(f"invalid KanjiVG manifest {manifest_path}: expected JSON object.")

    expected_sha = manifest.get("sha256")
    expected_size = manifest.get("size")
    if (
        not isinstance(expected_sha, str)
        or not re.fullmatch(r"[a-f0-9]{64}", expected_sha)
        or type(expected_size) is not int
        or expected_size <= 0
    ):
        return _fail(
            f"invalid KanjiVG manifest {manifest_path}: missing valid sha256 or size."
        )

    if expected_size != size:
        return _fail(
            f"KanjiVG asset size mismatch for {asset} "
            f"(file has {size} bytes, manifest expects {expected_size})."
        )

    digest = hashlib.sha256()
    try:
        with asset.open("rb") as source:
            for chunk in iter(lambda: source.read(1024 * 1024), b""):
                digest.update(chunk)
    except OSError as exc:
        return _fail(f"cannot read KanjiVG asset {asset}: {exc}.")
    actual_sha = digest.hexdigest()
    if actual_sha != expected_sha:
        return _fail(
            f"KanjiVG asset checksum mismatch for {asset} "
            f"(file is {actual_sha}, manifest expects {expected_sha})."
        )

    uri = f"{asset.as_uri()}?mode=ro"
    try:
        con = sqlite3.connect(uri, uri=True)
        try:
            tables = {
                row[0]
                for row in con.execute(
                    "SELECT name FROM sqlite_master WHERE type = 'table'"
                )
            }
            if not {"strokes", "meta"}.issubset(tables):
                return _fail(f"KanjiVG asset {asset} is missing strokes/meta tables.")
            has_stroke = con.execute("SELECT 1 FROM strokes LIMIT 1").fetchone()
            has_meta = con.execute("SELECT 1 FROM meta LIMIT 1").fetchone()
            if has_stroke is None or has_meta is None:
                return _fail(f"KanjiVG asset {asset} has empty strokes/meta data.")
        finally:
            con.close()
    except sqlite3.Error as exc:
        return _fail(f"KanjiVG asset {asset} is not a valid SQLite database: {exc}.")

    return 0


def main(argv: list[str] | None = None) -> int:
    args = sys.argv[1:] if argv is None else argv
    if len(args) > 1:
        print("usage: check_kanjivg.py [path/to/kanjivg.sqlite]", file=sys.stderr)
        return 2
    target = Path(args[0]) if args else default_output()
    return check_kanjivg(target)


if __name__ == "__main__":
    raise SystemExit(main())
