# JMnedict sqlite

Read-only proper-name dictionary (JMnedict, EDRDG, CC BY-SA 4.0). Not committed.

Native builds (Android, including the emulator, plus iOS, macOS and Linux) run `tools/ensure_jmnedict.sh` before Flutter bundles assets. That script bakes `assets/dict/jmnedict.sqlite` when it is missing or under 40 MiB, and fails the build if generation fails. Chrome has no such hook.

Measured 2026-12-10: 743703 entries, 89 MiB. One indexed lookup in that file was about 0.01 ms. That is the database, not a tap on a device.

```bash
bash tools/ensure_jmnedict.sh
```

Source: `http://ftp.edrdg.org/pub/Nihongo/JMnedict.xml.gz`. A download cut off in the middle is discarded and fetched again. English `trans_det` is not stored.

Schema: `names(seq, types, readings)` and `name_forms(text, seq)`. `types` and `readings` are JSON arrays. Entity names (`surname`, `fem`, `place`, …) are kept, not the English expansions.

Fixture smoke (no download):

```bash
python3 tools/build_jmnedict_sqlite/test_smoke.py
bash tools/ensure_jmnedict_test.sh
```
