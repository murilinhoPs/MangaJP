#!/usr/bin/env bash
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
destination="$root/assets/dict/ipadic.zip"
tmp="$(mktemp)"
trap 'rm -f "$tmp"' EXIT
curl --fail --location --silent --show-error \
  'https://github.com/dariyooo/mecab_for_dart/releases/download/d2.0.0/ipadic.zip' \
  --output "$tmp"
echo 'bdc75127d31495df76c9c977e6e5d1f4e74ca186041dd95311e5bc477f661ab0  '"$tmp" | shasum -a 256 --check
mkdir -p "$(dirname "$destination")"
mv "$tmp" "$destination"
