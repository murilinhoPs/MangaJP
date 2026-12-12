#!/usr/bin/env python3
"""Exercise native asset preparation with real files, without network."""
import hashlib
import json
import os
from pathlib import Path
import sqlite3
import subprocess
import sys
import tempfile
import unittest

from build_kanjivg_sqlite.build_kanjivg_sqlite import build

ROOT = Path(__file__).resolve().parents[1]
BAKER = "python3 tools/build_kanjivg_sqlite/build_kanjivg_sqlite.py"


class BuildAssetsTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.asset = Path(self.tmp.name) / "kanjivg.sqlite"

    def check_kanjivg(self):
        return subprocess.run(
            [sys.executable, str(ROOT / "tools/check_kanjivg.py"), str(self.asset)],
            capture_output=True, text=True,
        )

    def bake(self):
        build(self.asset, ROOT / "tools/build_kanjivg_sqlite/testdata")

    def assert_rejected(self):
        result = self.check_kanjivg()
        self.assertNotEqual(result.returncode, 0)
        self.assertIn(BAKER, result.stderr)

    def test_missing_asset_fails_with_recovery_command(self):
        self.assert_rejected()
        self.assertFalse(self.asset.exists())

    def test_generated_asset_passes_without_rewriting_files(self):
        self.bake()
        files = [self.asset, Path(str(self.asset) + ".manifest.json")]
        before = [(p.read_bytes(), p.stat().st_mtime_ns) for p in files]
        result = self.check_kanjivg()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(before, [(p.read_bytes(), p.stat().st_mtime_ns) for p in files])

    def test_missing_manifest_fails(self):
        self.bake()
        Path(str(self.asset) + ".manifest.json").unlink()
        self.assert_rejected()

    def test_invalid_manifest_fails(self):
        self.bake()
        manifest = Path(str(self.asset) + ".manifest.json")
        for value in ["broken", "[]", '{"sha256":"bad","size":1}']:
            with self.subTest(value=value):
                manifest.write_text(value)
                self.assert_rejected()

    def test_changed_asset_fails_even_with_same_size_and_mtime(self):
        self.bake()
        stamp = self.asset.stat()
        data = bytearray(self.asset.read_bytes())
        data[-1] ^= 1
        self.asset.write_bytes(data)
        os.utime(self.asset, ns=(stamp.st_atime_ns, stamp.st_mtime_ns))
        self.assert_rejected()

    def test_existing_jmnedict_gains_index_and_manifest_once(self):
        asset = Path(self.tmp.name) / "jmnedict.sqlite"
        with sqlite3.connect(asset) as con:
            con.executescript("""
                CREATE TABLE names(seq INTEGER PRIMARY KEY, types TEXT, readings TEXT);
                CREATE TABLE name_forms(text TEXT, seq INTEGER);
                INSERT INTO names VALUES (100, '["fem"]', '["ことゆき"]');
                INSERT INTO name_forms VALUES ('琴雪', 100), ('ことゆき', 100);
            """)
        env = {**os.environ, "JMNEDICT_OUTPUT": str(asset), "JMNEDICT_MIN_BYTES": "1"}
        command = ["bash", str(ROOT / "tools/ensure_jmnedict.sh")]
        result = subprocess.run(command, env=env, capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stderr)
        with sqlite3.connect(asset) as con:
            self.assertEqual(con.execute("PRAGMA index_info(idx_name_forms_seq)").fetchall(),
                             [(0, 1, "seq")])
            self.assertEqual(con.execute("SELECT * FROM names").fetchall(),
                             [(100, '["fem"]', '["ことゆき"]')])
            self.assertEqual(con.execute("SELECT * FROM name_forms ORDER BY rowid").fetchall(),
                             [('琴雪', 100), ('ことゆき', 100)])
            plan = con.execute("EXPLAIN QUERY PLAN SELECT text FROM name_forms WHERE seq IN (?) ORDER BY rowid", (100,)).fetchall()
            self.assertIn("idx_name_forms_seq", str(plan))
        manifest = Path(str(asset) + ".manifest.json")
        payload = json.loads(manifest.read_text())
        self.assertEqual(payload["sha256"], hashlib.sha256(asset.read_bytes()).hexdigest())
        self.assertEqual(payload["size"], asset.stat().st_size)
        self.assertEqual(payload["mtime_ns"], asset.stat().st_mtime_ns)
        before = [(p.read_bytes(), p.stat().st_mtime_ns) for p in [asset, manifest]]
        result = subprocess.run(command, env=env, capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(before, [(p.read_bytes(), p.stat().st_mtime_ns) for p in [asset, manifest]])

    def test_non_kanjivg_sqlite_with_matching_manifest_fails(self):
        with sqlite3.connect(self.asset) as con:
            con.execute("CREATE TABLE other(id INTEGER PRIMARY KEY)")
            con.execute("INSERT INTO other VALUES (1)")
        subprocess.run(
            [sys.executable, str(ROOT / "tools/dictionary_manifest.py"), str(self.asset)],
            check=True,
        )
        self.assert_rejected()

    def test_existing_jmnedict_with_prior_manifest_refreshes_manifest_after_indexing(self):
        asset = Path(self.tmp.name) / "jmnedict.sqlite"
        with sqlite3.connect(asset) as con:
            con.executescript("""
                CREATE TABLE names(seq INTEGER PRIMARY KEY, types TEXT, readings TEXT);
                CREATE TABLE name_forms(text TEXT, seq INTEGER);
                INSERT INTO names VALUES (100, '["fem"]', '["ことゆき"]'), (200, '["fem"]', '["ことゆき"]');
                INSERT INTO name_forms VALUES ('琴雪', 100), ('事行', 200), ('ことゆき', 100), ('ことゆき', 200);
            """)
        subprocess.run(
            [sys.executable, str(ROOT / "tools/dictionary_manifest.py"), str(asset)],
            check=True,
        )
        manifest = Path(str(asset) + ".manifest.json")
        old_payload = json.loads(manifest.read_text())
        env = {**os.environ, "JMNEDICT_OUTPUT": str(asset), "JMNEDICT_MIN_BYTES": "1"}
        command = ["bash", str(ROOT / "tools/ensure_jmnedict.sh")]
        result = subprocess.run(command, env=env, capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stderr)
        new_payload = json.loads(manifest.read_text())
        self.assertNotEqual(old_payload["sha256"], new_payload["sha256"])
        self.assertEqual(new_payload["sha256"], hashlib.sha256(asset.read_bytes()).hexdigest())
        self.assertEqual(new_payload["size"], asset.stat().st_size)
        before = [(p.read_bytes(), p.stat().st_mtime_ns) for p in [asset, manifest]]
        result = subprocess.run(command, env=env, capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(before, [(p.read_bytes(), p.stat().st_mtime_ns) for p in [asset, manifest]])

    def test_ensure_index_cleans_stale_idx_tmp_even_when_already_indexed(self):
        dict_dir = Path(self.tmp.name) / "dict"
        dict_dir.mkdir()
        asset = dict_dir / "jmnedict.sqlite"
        with sqlite3.connect(asset) as con:
            con.executescript("""
                CREATE TABLE names(seq INTEGER PRIMARY KEY, types TEXT, readings TEXT);
                CREATE TABLE name_forms(text TEXT, seq INTEGER);
                CREATE INDEX idx_name_forms_seq ON name_forms(seq);
                INSERT INTO names VALUES (100, '["fem"]', '["ことゆき"]');
                INSERT INTO name_forms VALUES ('琴雪', 100), ('ことゆき', 100);
            """)
        subprocess.run(
            [sys.executable, str(ROOT / "tools/dictionary_manifest.py"), str(asset)],
            check=True,
        )
        manifest = Path(str(asset) + ".manifest.json")
        before = [(p.read_bytes(), p.stat().st_mtime_ns) for p in [asset, manifest]]
        stale_tmp = Path(str(asset) + ".idx.tmp")
        stale_journal = Path(str(stale_tmp) + "-journal")
        stale_tmp.write_bytes(b"stale temp payload")
        stale_journal.write_bytes(b"stale journal")

        env = {**os.environ, "JMNEDICT_OUTPUT": str(asset), "JMNEDICT_MIN_BYTES": "1"}
        result = subprocess.run(
            ["bash", str(ROOT / "tools/ensure_jmnedict.sh")],
            env=env,
            capture_output=True,
            text=True,
        )
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertFalse(stale_tmp.exists())
        self.assertFalse(stale_journal.exists())
        self.assertEqual(before, [(p.read_bytes(), p.stat().st_mtime_ns) for p in [asset, manifest]])
        self.assertEqual(
            sorted(p.name for p in dict_dir.iterdir()),
            ["jmnedict.sqlite", "jmnedict.sqlite.manifest.json"],
        )

    def test_ensure_index_stages_temp_file_outside_asset_dir(self):
        from unittest import mock
        from build_jmnedict_sqlite import build_jmnedict_sqlite as jmnedict

        dict_dir = Path(self.tmp.name) / "dict"
        dict_dir.mkdir()
        asset = dict_dir / "jmnedict.sqlite"
        with sqlite3.connect(asset) as con:
            con.executescript("""
                CREATE TABLE names(seq INTEGER PRIMARY KEY, types TEXT, readings TEXT);
                CREATE TABLE name_forms(text TEXT, seq INTEGER);
                INSERT INTO names VALUES (100, '["fem"]', '["ことゆき"]');
                INSERT INTO name_forms VALUES ('琴雪', 100), ('ことゆき', 100);
            """)

        staged_paths = []
        real_replace = Path.replace

        def record_replace(path_self, target):
            if Path(target).resolve() == asset.resolve():
                staged_paths.append(path_self)
            return real_replace(path_self, target)

        with mock.patch.object(Path, "replace", record_replace):
            changed = jmnedict.ensure_index(asset)

        self.assertTrue(changed)
        self.assertEqual(len(staged_paths), 1)
        staged = staged_paths[0]
        self.assertNotEqual(staged.parent.resolve(), dict_dir.resolve())
        self.assertEqual(staged.parent.stat().st_dev, dict_dir.stat().st_dev)
        self.assertFalse(staged.exists())
        self.assertEqual(
            sorted(p.name for p in dict_dir.iterdir()),
            ["jmnedict.sqlite", "jmnedict.sqlite.manifest.json"],
        )

    def test_native_hooks_check_before_flutter_bundles(self):
        for platform in ["ios", "macos"]:
            text = (ROOT / platform / "Runner.xcodeproj/project.pbxproj").read_text()
            phase = next(line for line in text.splitlines() if "ensure_jmnedict.sh" in line)
            self.assertIn('check_kanjivg.py', phase)
            self.assertLess(phase.index('check_kanjivg.py'), phase.index('ensure_jmdict.sh'))
            self.assertIn('check_kanjivg.py\\\" || exit 1', phase)
        android = (ROOT / "android/app/build.gradle.kts").read_text()
        self.assertIn('dependsOn(checkKanjivg, ensureJmdict, ensureJmnedict)', android)
        linux = (ROOT / "linux/CMakeLists.txt").read_text()
        self.assertIn('add_dependencies(flutter_assemble check_kanjivg)', linux)


if __name__ == "__main__":
    unittest.main()
