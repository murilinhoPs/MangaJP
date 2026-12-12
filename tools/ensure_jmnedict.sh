#!/usr/bin/env bash
# Bake the full JMnedict asset when this checkout does not already have one.
# Android, iOS, macOS and Linux builds run this before Flutter bundles assets.
# The sqlite stays gitignored.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
output="${JMNEDICT_OUTPUT:-$root/assets/dict/jmnedict.sqlite}"
# A full bake on 2026-12-10 was 89 MiB (743703 entries). A smaller
# file is a fixture or a leftover.
min_bytes="${JMNEDICT_MIN_BYTES:-41943040}"

if ! command -v python3 >/dev/null 2>&1; then
  echo "error: python3 is required to bake $output" >&2
  exit 1
fi

if [[ -f "$output" ]]; then
  size="$(wc -c < "$output" | tr -d '[:space:]')"
  if [[ "$size" -ge "$min_bytes" ]]; then
    echo "jmnedict.sqlite already present ($size bytes)"
    python3 "$root/tools/build_jmnedict_sqlite/build_jmnedict_sqlite.py" \
      --ensure-index \
      --output "$output"
    exit 0
  fi
  echo "jmnedict.sqlite is $size bytes; rebuilding the full name dictionary" >&2
fi

exec python3 "$root/tools/build_jmnedict_sqlite/build_jmnedict_sqlite.py" \
  --output "$output"
