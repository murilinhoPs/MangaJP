#!/usr/bin/env bash
# Bake the full JMdict asset when this checkout does not already have one.
# Android, iOS, macOS and Linux builds run this before Flutter bundles assets.
# The sqlite stays gitignored (same rule as a hand-baked assets/dict/jmdict.sqlite).
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
output="${JMDICT_OUTPUT:-$root/assets/dict/jmdict.sqlite}"
# Full bake measured 2026-11-03: about 105 MiB with KANJIDIC2. The baker
# publishes the final file only after VACUUM, so a smaller file is a fixture
# or a leftover, not a dictionary the app can ship.
min_bytes="${JMDICT_MIN_BYTES:-52428800}"

if [[ -f "$output" ]]; then
  size="$(wc -c < "$output" | tr -d '[:space:]')"
  if [[ "$size" -ge "$min_bytes" ]]; then
    echo "jmdict.sqlite already present ($size bytes)"
    python3 "$root/tools/dictionary_manifest.py" "$output"
    exit 0
  fi
  echo "jmdict.sqlite is $size bytes; rebuilding the full dictionary" >&2
fi

if ! command -v python3 >/dev/null 2>&1; then
  echo "error: python3 is required to bake $output" >&2
  exit 1
fi

exec python3 "$root/tools/build_jmdict_sqlite/build_jmdict_sqlite.py" \
  --output "$output" \
  --with-kanji
