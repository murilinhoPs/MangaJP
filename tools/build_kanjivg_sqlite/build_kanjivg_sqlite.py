#!/usr/bin/env python3
"""Build read-only kanjivg.sqlite (ADR-0007) from a pinned KanjiVG release.

Schema:
  strokes(character TEXT PRIMARY KEY, paths_json TEXT NOT NULL)
      paths_json = JSON array of SVG path `d` strings, in stroke order
      (KanjiVG ids `kvg:XXXXX-sN`, sorted by N). Coordinates use the
      KanjiVG 109x109 viewBox. Standard forms only, no stroke numbers.
  meta(key TEXT PRIMARY KEY, value TEXT NOT NULL)

The converted data stays CC BY-SA 3.0 (© Ulrich Apel, KanjiVG). It is shipped
as a separate asset, never copied into the app's GPL code.

Stdlib only. See README.md.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import re
import sqlite3
import sys
import tempfile
import urllib.request
import zipfile
from pathlib import Path
from typing import Iterable, Iterator
from xml.etree import ElementTree as ET

KANJIVG_RELEASE = "r20260714"
KANJIVG_URL = (
    "https://github.com/KanjiVG/kanjivg/releases/download/"
    f"{KANJIVG_RELEASE}/kanjivg-20260714-main.zip"
)
KANJIVG_SHA256 = "b5df6cd2bc249dd49b8041eb99e38ba9f8dc6b9ea57962a80084b4a315d1a7fc"

USER_AGENT = "MangaJP-build_kanjivg_sqlite/1.0 (+https://github.com/murilinhoPs/MangaJP)"

SVG_NS = "{http://www.w3.org/2000/svg}"
# Main-file names are the code point in hex, e.g. kanji/05148.svg. Variant
# files (05148-Kaisho.svg) are skipped: standard forms only.
FILE_NAME = re.compile(r"(?:^|/)([0-9a-f]{5})\.svg$")
STROKE_ID = re.compile(r"-s(\d+)$")

SCHEMA_SQL = """
CREATE TABLE strokes (
  character TEXT PRIMARY KEY NOT NULL,
  paths_json TEXT NOT NULL
);
CREATE TABLE meta (
  key TEXT PRIMARY KEY NOT NULL,
  value TEXT NOT NULL
);
"""

META = {
    "source": "KanjiVG",
    "release": KANJIVG_RELEASE,
    "copyright": "© Ulrich Apel",
    "license": "CC BY-SA 3.0",
    "license_url": "https://creativecommons.org/licenses/by-sa/3.0/",
    "project_url": "https://kanjivg.tagaini.net",
    "notice": "Dados convertidos de SVG para SQLite.",
}


def repo_root() -> Path:
    return Path(__file__).resolve().parents[2]


def default_output() -> Path:
    return repo_root() / "assets" / "dict" / "kanjivg.sqlite"


def default_cache_dir() -> Path:
    return Path(__file__).resolve().parent / ".cache"


def download(url: str, dest: Path, sha256: str | None) -> Path:
    if dest.exists() and (sha256 is None or file_sha256(dest) == sha256):
        return dest
    dest.parent.mkdir(parents=True, exist_ok=True)
    req = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
    tmp = dest.with_suffix(".part")
    with urllib.request.urlopen(req, timeout=120) as resp, tmp.open("wb") as out:
        while chunk := resp.read(1 << 20):
            out.write(chunk)
    if sha256 is not None and file_sha256(tmp) != sha256:
        tmp.unlink()
        raise SystemExit(f"checksum mismatch for {url}")
    tmp.rename(dest)
    return dest


def file_sha256(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        while chunk := f.read(1 << 20):
            h.update(chunk)
    return h.hexdigest()


def stroke_paths(svg: bytes) -> list[str]:
    """Returns the `d` of each stroke path, sorted by its `-sN` number."""
    root = ET.fromstring(svg)
    numbered: list[tuple[int, str]] = []
    for path in root.iter(f"{SVG_NS}path"):
        match = STROKE_ID.search(path.get("id", ""))
        d = (path.get("d") or "").strip()
        if match and d:
            numbered.append((int(match.group(1)), d))
    numbered.sort(key=lambda item: item[0])
    return [d for _, d in numbered]


def iter_svgs(source: Path) -> Iterator[tuple[str, bytes]]:
    """Yields (name, bytes) from a release zip or a directory of SVGs."""
    if source.is_dir():
        for path in sorted(source.rglob("*.svg")):
            yield path.name, path.read_bytes()
        return
    with zipfile.ZipFile(source) as archive:
        for name in sorted(archive.namelist()):
            if name.endswith(".svg"):
                yield name, archive.read(name)


def rows(svgs: Iterable[tuple[str, bytes]]) -> Iterator[tuple[str, str]]:
    for name, data in svgs:
        match = FILE_NAME.search(name)
        if not match:
            continue
        paths = stroke_paths(data)
        if not paths:
            continue
        character = chr(int(match.group(1), 16))
        yield character, json.dumps(paths, ensure_ascii=False, separators=(",", ":"))


def build(output: Path, source: Path) -> int:
    output.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=output.parent) as tmp:
        staged = Path(tmp) / output.name
        con = sqlite3.connect(staged)
        try:
            con.executescript(SCHEMA_SQL)
            count = 0
            for row in rows(iter_svgs(source)):
                con.execute("INSERT INTO strokes VALUES (?, ?)", row)
                count += 1
            con.executemany("INSERT INTO meta VALUES (?, ?)", sorted(META.items()))
            con.commit()
            con.execute("VACUUM")
        finally:
            con.close()
        staged.replace(output)
    sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
    from dictionary_manifest import write_manifest
    write_manifest(output)
    return count


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--output", type=Path, default=default_output())
    parser.add_argument(
        "--input",
        type=Path,
        help="Local KanjiVG zip or directory of SVGs (skips the download).",
    )
    parser.add_argument("--cache-dir", type=Path, default=default_cache_dir())
    args = parser.parse_args(argv)

    source = args.input
    if source is None:
        source = download(
            KANJIVG_URL,
            args.cache_dir / Path(KANJIVG_URL).name,
            KANJIVG_SHA256,
        )
    count = build(args.output, source)
    size = args.output.stat().st_size
    print(f"wrote {args.output} ({count} characters, {size} bytes)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
