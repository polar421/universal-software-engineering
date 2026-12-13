#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
out="$(sh src/app.sh)"
version="$(cat src/version.txt)"
[ "$out" = "template-app version=$version" ] || { echo "test=failed out=$out" >&2; exit 1; }
echo "test=ok version=$version"
