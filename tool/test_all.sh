#!/usr/bin/env bash
# Runs the tests of every package (workspace members and mock_gateway).
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
status=0
for dir in "$root"/packages/* "$root"/example/*; do
  if [ -d "$dir/test" ]; then
    echo "::group::flutter test ${dir#"$root"/}"
    (cd "$dir" && flutter test) || status=1
    echo "::endgroup::"
  fi
done
exit $status
