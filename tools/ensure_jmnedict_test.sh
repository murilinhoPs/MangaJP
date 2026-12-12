#!/usr/bin/env bash
# Skip path and rebuild path of tools/ensure_jmnedict.sh. No network.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

mkdir -p "$tmp/bin"
cat > "$tmp/bin/python3" << 'EOF'
#!/bin/sh
case "$1" in
  */dictionary_manifest.py) exec /usr/bin/python3 "$@" ;;
esac
echo called > "$JMNEDICT_TEST_MARK"
exit 1
EOF
chmod +x "$tmp/bin/python3"

out="$tmp/jmnedict.sqlite"
mark="$tmp/called"

printf '0123456789abcdef' > "$out"
JMNEDICT_MIN_BYTES=10 JMNEDICT_OUTPUT="$out" JMNEDICT_TEST_MARK="$mark" \
  PATH="$tmp/bin:$PATH" bash "$root/tools/ensure_jmnedict.sh"
if [[ -f "$mark" ]]; then
  echo "error: baker ran even though the sqlite was large enough" >&2
  exit 1
fi

printf 'tiny' > "$out"
set +e
JMNEDICT_MIN_BYTES=10 JMNEDICT_OUTPUT="$out" JMNEDICT_TEST_MARK="$mark" \
  PATH="$tmp/bin:$PATH" bash "$root/tools/ensure_jmnedict.sh"
status=$?
set -e
if [[ "$status" -eq 0 || ! -f "$mark" ]]; then
  echo "error: a short sqlite did not attempt a rebuild (status $status)" >&2
  exit 1
fi

printf 'tiny' > "$out"
rm -f "$mark"
phase="$tmp/continued"
set +e
/bin/sh -c '
  JMNEDICT_MIN_BYTES=10 JMNEDICT_OUTPUT="$1" JMNEDICT_TEST_MARK="$2" PATH="$3:$PATH" \
    /bin/bash "$4" || exit 1
  echo continued > "$5"
' _ "$out" "$mark" "$tmp/bin" "$root/tools/ensure_jmnedict.sh" "$phase"
status=$?
set -e
if [[ "$status" -eq 0 || -f "$phase" ]]; then
  echo "error: a failing bake did not stop the Xcode-style shell phase" >&2
  exit 1
fi

for proj in \
  "$root/ios/Runner.xcodeproj/project.pbxproj" \
  "$root/macos/Runner.xcodeproj/project.pbxproj"
do
  if ! grep -F 'ensure_jmnedict.sh\" || exit 1' "$proj" >/dev/null; then
    echo "error: $proj does not fail the build when the name bake fails" >&2
    exit 1
  fi
done

echo "ensure_jmnedict_test ok"
