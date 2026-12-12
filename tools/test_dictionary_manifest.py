#!/usr/bin/env python3
"""Checks dictionary identity generation without downloading dictionaries."""
import hashlib
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

from dictionary_manifest import write_manifest


class ManifestTest(unittest.TestCase):
    def test_hash_and_size_match_asset(self):
        with tempfile.TemporaryDirectory() as tmp:
            asset = Path(tmp) / "jmdict.sqlite"
            data = b"dictionary" * 200000
            asset.write_bytes(data)
            write_manifest(asset)
            value = json.loads(Path(str(asset) + ".manifest.json").read_text())
            self.assertEqual(value["sha256"], hashlib.sha256(data).hexdigest())
            self.assertEqual(value["size"], len(data))

    def test_unchanged_build_does_not_open_database(self):
        with tempfile.TemporaryDirectory() as tmp:
            asset = Path(tmp) / "jmdict.sqlite"
            asset.write_bytes(b"dictionary")
            write_manifest(asset)
            original = Path.open

            def guarded(path, *args, **kwargs):
                if path == asset:
                    raise AssertionError("unchanged database was read")
                return original(path, *args, **kwargs)

            with patch.object(Path, "open", guarded):
                write_manifest(asset)

    def test_changed_asset_and_broken_manifest_are_rebuilt(self):
        with tempfile.TemporaryDirectory() as tmp:
            asset = Path(tmp) / "jmdict.sqlite"
            asset.write_bytes(b"old")
            write_manifest(asset)
            asset.write_bytes(b"new dictionary")
            write_manifest(asset)
            target = Path(str(asset) + ".manifest.json")
            expected = json.loads(target.read_text())
            self.assertEqual(expected["sha256"], hashlib.sha256(asset.read_bytes()).hexdigest())
            target.write_text("interrupted")
            write_manifest(asset)
            self.assertEqual(json.loads(target.read_text()), expected)


if __name__ == "__main__":
    unittest.main(verbosity=2)
