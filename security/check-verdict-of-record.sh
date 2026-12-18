#!/usr/bin/env bash
# check-verdict-of-record.sh - enforce Rattle/AnTT's own verdict-of-record procedure.
#
# Upstream guidance (antt/docs/overview.md, rattle/docs/THREAT_MODEL.md):
#  - Stale AnTT/Bazel caches have accepted false statements. For a verdict of
#    record use an empty cache folder of its own (ANTT_CACHE_DIR, absolute
#    path; never a folder that holds sources, since a check deletes there),
#    or --no-cache.
#  - Interface files from different builds can prove false together unless
#    --recheck-links is on.
#  - Do not edit sources while a check runs; a save during a build can get a
#    verdict for its earlier text.
#  - As a final check, recheck important theorems with a fresh cache and the
#    slow kernel via antt-core --show NAME.
#  - Never share AnTT's or Bazel's cache with people or jobs you do not trust.
#
# Usage:
#   ANTT=/path/to/antt ANTT_CORE=/path/to/antt-core \
#     ./check-verdict-of-record.sh <src-dir> [fully-qualified-name ...]
#
# Exit codes: 0 = all checks passed, 2 = usage / unsafe setup refused,
#             1 = a check failed.
set -euo pipefail

SRC="${1:-}"
if [ -z "$SRC" ] || [ ! -d "$SRC" ]; then
  echo "usage: $0 <src-dir> [fully-qualified-name ...]" >&2
  exit 2
fi
shift || true

ANTT_BIN="${ANTT:-antt}"
ANTT_CORE_BIN="${ANTT_CORE:-antt-core}"

# Refuse a cache dir that is relative, inside the source tree, or non-empty.
CACHE_DIR="$(mktemp -d /tmp/antt-verdict-cache.XXXXXX)"
case "$CACHE_DIR" in
  /*) : ;;
  *) echo "refusing: cache dir is not absolute: $CACHE_DIR" >&2; exit 2 ;;
esac
SRC_ABS="$(cd "$SRC" && pwd)"
case "$CACHE_DIR" in
  "$SRC_ABS"|"$SRC_ABS"/*) echo "refusing: cache dir inside source tree" >&2; exit 2 ;;
esac
if [ -n "$(ls -A "$CACHE_DIR" 2>/dev/null)" ]; then
  echo "refusing: cache dir is not empty: $CACHE_DIR" >&2; exit 2
fi
export ANTT_CACHE_DIR="$CACHE_DIR"
echo "Verdict-of-record check: src=$SRC_ABS cache=$ANTT_CACHE_DIR"

# Snapshot source hashes so an edit during the run is detected.
SNAP_BEFORE="$(find "$SRC_ABS" -type f -print0 | sort -z | xargs -0 sha256sum | sha256sum | cut -d' ' -f1)"

"$ANTT_BIN" check --recheck-links "$SRC_ABS"

SNAP_AFTER="$(find "$SRC_ABS" -type f -print0 | sort -z | xargs -0 sha256sum | sha256sum | cut -d' ' -f1)"
if [ "$SNAP_BEFORE" != "$SNAP_AFTER" ]; then
  echo "refusing verdict: sources changed during the check; delete outputs/caches and rerun" >&2
  exit 1
fi

# Final recheck of named theorems with the slow kernel (antt-core), fresh cache.
for name in "$@"; do
  echo "Rechecking with slow kernel: $name"
  "$ANTT_CORE_BIN" --show "$name" "$ANTT_CACHE_DIR"
done

echo "OK: verdict-of-record check passed (fresh cache, --recheck-links, sources unchanged)"
