#!/usr/bin/env bash
# The version lives in project.yml.
#   scripts/version.sh               print it
#   scripts/version.sh 0.2.0         set it, and raise the build number
#   scripts/version.sh --check 0.2.0 fail unless it matches
set -euo pipefail
file="$(cd "$(dirname "$0")/.." && pwd)/project.yml"
current="$(sed -n 's/^ *MARKETING_VERSION: *//p' "$file")"

valid() { [[ "$1" =~ ^[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.]+)?$ ]] || { echo "not a version: $1" >&2; exit 1; }; }
case "${1:-}" in
  "") echo "$current" ;;
  --check)
    [[ "$current" == "${2:?usage: version.sh --check <version>}" ]] || { echo "project.yml has $current, not $2" >&2; exit 1; } ;;
  *)
    valid "$1"
    build="$(sed -n 's/^ *CURRENT_PROJECT_VERSION: *//p' "$file")"
    V="$1" B="$((build + 1))" perl -pi -e 's/^( *MARKETING_VERSION: ).*/$1$ENV{V}/; s/^( *CURRENT_PROJECT_VERSION: ).*/$1$ENV{B}/' "$file"
    echo "$current -> $1" ;;
esac
