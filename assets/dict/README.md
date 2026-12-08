# jmdict.sqlite

Read-only JMdict asset for lookup (PRD §9.2). **Not committed** — `*.sqlite` is gitignored.

Android, iOS, macOS and Linux builds generate it when the file is missing
(`tools/ensure_jmdict.sh`). Chrome does not. To bake by hand:

```bash
bash tools/ensure_jmdict.sh
```

See `tools/build_jmdict_sqlite/README.md` for flags, schema, fixtures, and EDRDG attribution.

After baking, the file is included via `pubspec.yaml` `assets/dict/`. Native copies it out of the Flutter bundle (`ensureJmdictFile` in `jmdict_open_io.dart`) because sqlite needs a real filesystem path. Flutter web loads `web/sqlite3.wasm` and opens the asset bytes in an in-memory VFS (`jmdict_open_web.dart`).

# kanjivg.sqlite

Read-only stroke-order data (KanjiVG, ADR-0007). **Not committed** either.

```bash
python3 tools/build_kanjivg_sqlite/build_kanjivg_sqlite.py
```

Without it the app still runs: the kanji ficha just hides the stroke-order
play button. Release builds must bake it. See
`tools/build_kanjivg_sqlite/README.md` for schema, size, and the CC BY-SA 3.0
notice.
