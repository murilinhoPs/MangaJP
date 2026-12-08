#!/usr/bin/env python3
"""Smoke-check the kanjivg.sqlite converter on a synthetic fixture."""

from __future__ import annotations

import json
import sqlite3
import sys
import tempfile
import unittest
from pathlib import Path

TOOL_DIR = Path(__file__).resolve().parent
sys.path.insert(0, str(TOOL_DIR))

import build_kanjivg_sqlite as builder  # noqa: E402

FIXTURE = TOOL_DIR / "testdata"


class KanjivgSqliteSmoke(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls._tmp = tempfile.TemporaryDirectory(prefix="kanjivg-smoke-")
        cls.db_path = Path(cls._tmp.name) / "kanjivg.sqlite"
        cls.count = builder.build(cls.db_path, FIXTURE)
        cls.con = sqlite3.connect(f"file:{cls.db_path}?mode=ro", uri=True)

    @classmethod
    def tearDownClass(cls) -> None:
        cls.con.close()
        cls._tmp.cleanup()

    def paths(self, character: str) -> list[str]:
        row = self.con.execute(
            "SELECT paths_json FROM strokes WHERE character = ?", (character,)
        ).fetchone()
        self.assertIsNotNone(row)
        return json.loads(row[0])

    def test_orders_strokes_by_number_not_document_order(self) -> None:
        paths = self.paths("先")
        self.assertEqual(len(paths), 6)
        self.assertEqual(paths[0], "M10,10C20,20,30,30,40,40")
        self.assertEqual(paths[1], "M20,20c10,0,20,0,30,0")
        self.assertEqual(paths[5], "M60,55c0,10,0,20,0,30s10,10,30,0")

    def test_skips_variants(self) -> None:
        self.assertEqual(self.count, 2)
        self.assertEqual(len(self.paths("一")), 1)

    def test_meta_carries_attribution(self) -> None:
        meta = dict(self.con.execute("SELECT key, value FROM meta"))
        self.assertEqual(meta["license"], "CC BY-SA 3.0")
        self.assertEqual(meta["copyright"], "© Ulrich Apel")
        self.assertEqual(meta["release"], builder.KANJIVG_RELEASE)


if __name__ == "__main__":
    unittest.main()
