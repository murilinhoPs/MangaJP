#!/usr/bin/env python3
"""Build read-only jmnedict.sqlite from JMnedict XML.

Schema:
  names(seq, types, readings)   -- types and readings are JSON arrays
  name_forms(text, seq)         -- every kanji and kana writing

Stdlib only. English trans_det is not stored. See README.md.
"""

from __future__ import annotations

import argparse
import importlib.util
import json
import os
import sqlite3
import sys
import tempfile
from pathlib import Path
from xml.etree import ElementTree as ET

JMNEDICT_URL = "http://ftp.edrdg.org/pub/Nihongo/JMnedict.xml.gz"

SCHEMA_SQL = """
CREATE TABLE names (
  seq INTEGER PRIMARY KEY,
  types TEXT NOT NULL,
  readings TEXT NOT NULL
);

CREATE TABLE name_forms (
  text TEXT NOT NULL,
  seq INTEGER NOT NULL
);
"""

INDEX_SQL = """
CREATE INDEX idx_name_forms_text ON name_forms(text);
CREATE INDEX idx_name_forms_seq ON name_forms(seq);
"""


def _jmdict():
    path = (
        Path(__file__).resolve().parents[1]
        / "build_jmdict_sqlite"
        / "build_jmdict_sqlite.py"
    )
    spec = importlib.util.spec_from_file_location("build_jmdict_sqlite", path)
    if spec is None or spec.loader is None:
        raise RuntimeError(f"cannot load {path}")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def repo_root() -> Path:
    return Path(__file__).resolve().parents[2]


def default_output() -> Path:
    return repo_root() / "assets" / "dict" / "jmnedict.sqlite"


def default_cache_dir() -> Path:
    return Path(__file__).resolve().parent / ".cache"


def local(tag: str) -> str:
    return tag.rsplit("}", 1)[-1]


def entry_row(elem: ET.Element) -> tuple[int, list[str], list[str], list[str]] | None:
    seq: int | None = None
    kebs: list[str] = []
    rebs: list[str] = []
    types: list[str] = []
    for child in elem:
        name = local(child.tag)
        if name == "ent_seq" and child.text and child.text.strip():
            seq = int(child.text.strip())
        elif name == "k_ele":
            for sub in child:
                if local(sub.tag) == "keb" and sub.text and sub.text.strip():
                    kebs.append(sub.text.strip())
        elif name == "r_ele":
            for sub in child:
                if local(sub.tag) == "reb" and sub.text and sub.text.strip():
                    rebs.append(sub.text.strip())
        elif name == "trans":
            for sub in child:
                if local(sub.tag) != "name_type":
                    continue
                if not sub.text or not sub.text.strip():
                    continue
                raw = sub.text.strip()
                if raw not in types:
                    types.append(raw)
    if seq is None:
        return None
    forms = kebs + rebs
    if not forms:
        return None
    return seq, forms, rebs, types


def build(
    *,
    output: Path,
    input_path: Path | None,
    url: str,
    cache_dir: Path,
    download_source: bool,
) -> Path:
    jm = _jmdict()
    output = output.resolve()
    output.parent.mkdir(parents=True, exist_ok=True)
    tmp_out = output.with_suffix(output.suffix + ".tmp")
    if tmp_out.exists():
        tmp_out.unlink()

    source = jm.resolve_input(input_path, url, cache_dir, download_source)
    count = 0
    con = sqlite3.connect(tmp_out)
    try:
        con.executescript(SCHEMA_SQL)
        with tempfile.TemporaryDirectory(prefix="jmnedict-build-") as tmp:
            rewritten, _entities = jm.prepare_xml(source, Path(tmp))
            batch_names: list[tuple[int, str, str]] = []
            batch_forms: list[tuple[str, int]] = []
            for _event, elem in ET.iterparse(rewritten, events=("end",)):
                if local(elem.tag) != "entry":
                    continue
                row = entry_row(elem)
                elem.clear()
                if row is None:
                    continue
                seq, forms, rebs, types = row
                batch_names.append(
                    (
                        seq,
                        json.dumps(types, ensure_ascii=False),
                        json.dumps(rebs, ensure_ascii=False),
                    )
                )
                batch_forms.extend((text, seq) for text in forms)
                count += 1
                if len(batch_names) >= 2000:
                    _flush(con, batch_names, batch_forms)
                    batch_names.clear()
                    batch_forms.clear()
            _flush(con, batch_names, batch_forms)
        con.executescript(INDEX_SQL)
        con.execute("PRAGMA journal_mode = DELETE;")
        con.commit()
        con.execute("VACUUM;")
    finally:
        con.close()
    tmp_out.replace(output)
    # The manifest is a build artifact, shipped beside the sqlite asset.
    sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
    from dictionary_manifest import write_manifest
    write_manifest(output)
    print(f"Wrote {count} names to {output}", file=sys.stderr)
    return output


def _flush(
    con: sqlite3.Connection,
    names: list[tuple[int, str, str]],
    forms: list[tuple[str, int]],
) -> None:
    if not names:
        return
    con.executemany("INSERT INTO names(seq, types, readings) VALUES (?, ?, ?)", names)
    con.executemany("INSERT INTO name_forms(text, seq) VALUES (?, ?)", forms)
    con.commit()


def _index_temp_dir(output: Path) -> Path:
    """Return a writable directory outside output.parent on the same volume."""
    out_dir = output.parent
    out_dev = out_dir.stat().st_dev
    candidates: list[Path] = []
    root = repo_root()
    if output.is_relative_to(root):
        candidates.append(root / "build")
    candidates.append(out_dir.parent)
    for candidate in candidates:
        if candidate.resolve() == out_dir.resolve():
            continue
        try:
            candidate.mkdir(parents=True, exist_ok=True)
            if candidate.stat().st_dev == out_dev and os.access(candidate, os.W_OK):
                return candidate
        except OSError:
            continue
    return out_dir


def ensure_index(output: Path) -> bool:
    """Ensure idx_name_forms_seq exists on an already-baked jmnedict.sqlite."""
    output = output.resolve()
    sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
    from dictionary_manifest import write_manifest

    legacy_tmp = output.with_suffix(output.suffix + ".idx.tmp")
    legacy_tmp.unlink(missing_ok=True)
    Path(f"{legacy_tmp}-journal").unlink(missing_ok=True)

    uri = f"{output.as_uri()}?mode=ro"
    source = sqlite3.connect(uri, uri=True)
    try:
        tables = {
            row[0]
            for row in source.execute(
                "SELECT name FROM sqlite_master WHERE type = 'table'"
            )
        }
        if not {"names", "name_forms"}.issubset(tables):
            raise RuntimeError(f"{output} is missing names/name_forms tables")
        target = source.execute(
            "SELECT tbl_name FROM sqlite_master "
            "WHERE type = 'index' AND name = 'idx_name_forms_seq'"
        ).fetchone()
        cols = [
            row[2]
            for row in source.execute("PRAGMA index_info(idx_name_forms_seq)")
        ]
        if target == ("name_forms",) and cols == ["seq"]:
            source.close()
            write_manifest(output)
            return False

        tmp_dir = _index_temp_dir(output)
        fd, raw_tmp = tempfile.mkstemp(
            dir=tmp_dir,
            prefix=f".{output.name}.",
            suffix=".idx.tmp",
        )
        os.close(fd)
        tmp_out = Path(raw_tmp)
        tmp_journal = Path(f"{tmp_out}-journal")
        try:
            dest = sqlite3.connect(tmp_out)
            try:
                source.backup(dest)
                dest.execute("PRAGMA journal_mode = DELETE;")
                dest.execute("DROP INDEX IF EXISTS idx_name_forms_seq;")
                dest.execute(
                    "CREATE INDEX idx_name_forms_seq ON name_forms(seq);"
                )
                dest.commit()
            finally:
                dest.close()
            source.close()
            os.chmod(tmp_out, output.stat().st_mode & 0o777)
            tmp_out.replace(output)
        finally:
            tmp_out.unlink(missing_ok=True)
            tmp_journal.unlink(missing_ok=True)
    finally:
        source.close()

    write_manifest(output, force=True)
    print(f"Indexed name_forms(seq) in {output}", file=sys.stderr)
    return True


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, default=default_output())
    parser.add_argument("--input", type=Path, default=None)
    parser.add_argument("--url", default=JMNEDICT_URL)
    parser.add_argument("--cache-dir", type=Path, default=default_cache_dir())
    parser.add_argument("--no-download", action="store_true")
    parser.add_argument(
        "--ensure-index",
        action="store_true",
        help="Ensure idx_name_forms_seq and manifest on an existing sqlite.",
    )
    args = parser.parse_args(argv)
    if args.ensure_index:
        ensure_index(args.output)
        return 0
    build(
        output=args.output,
        input_path=args.input,
        url=args.url,
        cache_dir=args.cache_dir,
        download_source=not args.no_download,
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
