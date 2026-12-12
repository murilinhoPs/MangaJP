# jmdict.sqlite

Read-only JMdict asset for lookup (PRD §9.2). **Not committed** — `*.sqlite` is gitignored.

Android, iOS, macOS and Linux builds generate it when the file is missing
(`tools/ensure_jmdict.sh`). Chrome does not. To bake by hand:

```bash
bash tools/ensure_jmdict.sh
```

See `tools/build_jmdict_sqlite/README.md` for flags, schema, fixtures, and EDRDG attribution.

# jmnedict.sqlite

Read-only JMnedict asset (proper names). **Not committed** either.

The same native builds generate it when the file is missing or under 40 MiB
(`tools/ensure_jmnedict.sh`), ensure `idx_name_forms_seq` and its `.manifest.json`
when the file already exists, and fail the build if that step fails. Chrome
does not. The app copies it on the first name lookup, not at launch. Without
the file, lookup stays on JMdict and does not crash.

```bash
bash tools/ensure_jmnedict.sh
```

See `tools/build_jmnedict_sqlite/README.md`. Attribution in the app:
«JMnedict © EDRDG, CC BY-SA 4.0».

After baking, the file is included via `pubspec.yaml` `assets/dict/`. Native copies it out of the Flutter bundle (`ensureJmdictFile` in `jmdict_open_io.dart`) because sqlite needs a real filesystem path. Flutter web loads `web/sqlite3.wasm` and opens the asset bytes in an in-memory VFS (`jmdict_open_web.dart`).

# kanjivg.sqlite

Read-only stroke-order data (KanjiVG, ADR-0007). **Not committed** either.

```bash
python3 tools/build_kanjivg_sqlite/build_kanjivg_sqlite.py
```

Native builds (`android`, `ios`, `macos`, `linux`) run `tools/check_kanjivg.py`
and stop with an error if `kanjivg.sqlite` or `kanjivg.sqlite.manifest.json` is
missing or out of sync. On targets without the native hook (such as web), the
kanji ficha hides the stroke-order play button when the asset is absent. See
`tools/build_kanjivg_sqlite/README.md` for schema, size, and the CC BY-SA 3.0
notice.
