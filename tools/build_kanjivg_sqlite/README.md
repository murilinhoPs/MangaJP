# build_kanjivg_sqlite

Builds `assets/dict/kanjivg.sqlite`, the read-only stroke-order data for the
kanji ficha ([#153](https://github.com/murilinhoPs/MangaJP/issues/153),
[ADR-0007](../../docs/adr/0007-ordem-de-tracos-kanjivg.md)).

```bash
python3 tools/build_kanjivg_sqlite/build_kanjivg_sqlite.py
# or from a local zip / folder of SVGs:
python3 tools/build_kanjivg_sqlite/build_kanjivg_sqlite.py --input kanjivg-20260714-main.zip
```

- Source: KanjiVG release `r20260714`, file `kanjivg-20260714-main.zip`
  (12 650 667 bytes, sha256 `b5df6cd2…d1a7fc`, checked on download). Cached in
  `tools/build_kanjivg_sqlite/.cache/` (gitignored).
- Only the main files (`kanji/05148.svg`); variant files are skipped. No stroke
  numbers.
- Output (gitignored, like `jmdict.sqlite`): 6 703 characters,
  **7 831 552 bytes** (2 733 681 bytes gzip), measured 2026-12-08.

## Schema

```sql
strokes(character TEXT PRIMARY KEY, paths_json TEXT NOT NULL)
meta(key TEXT PRIMARY KEY, value TEXT NOT NULL)
```

`paths_json` is a JSON array of SVG path `d` strings sorted by the KanjiVG
stroke number (`kvg:05148-s1`, `-s2`, …), in the 109×109 viewBox. `meta` keeps
the source, release, copyright and license.

## License

KanjiVG © Ulrich Apel, [CC BY-SA 3.0](https://creativecommons.org/licenses/by-sa/3.0/),
<https://kanjivg.tagaini.net>. The converted `kanjivg.sqlite` stays CC BY-SA 3.0
and ships as a separate asset; no stroke path is copied into the app code
(GPL-3.0). Credit and notice are in Ajustes › Sobre / Fontes.

## Tests

`python3 tools/build_kanjivg_sqlite/test_smoke.py` uses invented SVGs in
`testdata/` (same file layout, not KanjiVG data).
