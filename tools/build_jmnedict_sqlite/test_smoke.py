#!/usr/bin/env python3
"""Fixture smoke for the JMnedict baker. No network."""

from __future__ import annotations

import gzip
import sqlite3
import tempfile
from pathlib import Path

from build_jmnedict_sqlite import build

ROOT = Path(__file__).resolve().parent
FIXTURE = ROOT / "testdata" / "fixture.xml"


def main() -> None:
    with tempfile.TemporaryDirectory() as tmp:
        out = Path(tmp) / "jmnedict.sqlite"
        build(
            output=out,
            input_path=FIXTURE,
            url="http://example.invalid/JMnedict.xml.gz",
            cache_dir=Path(tmp) / "cache",
            download_source=False,
        )
        con = sqlite3.connect(out)
        kotoyuki = con.execute(
            """
            SELECT n.seq, n.types, n.readings
            FROM name_forms f
            JOIN names n ON n.seq = f.seq
            WHERE f.text = ?
            ORDER BY n.seq
            """,
            ("ことゆき",),
        ).fetchall()
        assert kotoyuki == [(100, '["fem"]', '["ことゆき"]')], kotoyuki
        hashi = [
            row[0]
            for row in con.execute(
                """
                SELECT n.seq FROM name_forms f
                JOIN names n ON n.seq = f.seq
                WHERE f.text = ?
                ORDER BY n.seq
                """,
                ("橋",),
            )
        ]
        assert hashi == [150, 300], hashi
        missing = con.execute(
            "SELECT COUNT(*) FROM name_forms WHERE text = ?",
            ("千鶴屋",),
        ).fetchone()
        assert missing == (0,), missing
        # English glosses are not stored.
        blob = con.execute("SELECT types, readings FROM names").fetchall()
        assert all("Kotoyuki" not in types and "Kotoyuki" not in readings for types, readings in blob)
        con.close()

        # A cut-off gzip is not a complete cache (same helper as the baker).
        import importlib.util

        baker = (
            ROOT.parent / "build_jmdict_sqlite" / "build_jmdict_sqlite.py"
        )
        spec = importlib.util.spec_from_file_location("build_jmdict_sqlite", baker)
        assert spec and spec.loader
        module = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(module)
        cut = Path(tmp) / "cut.gz"
        raw = gzip.compress(b"<JMnedict></JMnedict>")
        cut.write_bytes(raw[:8])
        assert module.gzip_is_complete(cut) is False
    print("jmnedict smoke ok")


if __name__ == "__main__":
    main()
