#!/usr/bin/env bash
# Verify a built archive from a fresh extraction.
set -euo pipefail

archive="${1:?usage: verify_release.sh <archive.tar> <sha256>}"
expected="${2:?usage: verify_release.sh <archive.tar> <sha256>}"

actual="$(sha256sum "$archive" | cut -d' ' -f1)"
if [ "$actual" != "$expected" ]; then
  echo "verify=failed reason=digest archive=$archive expected=$expected actual=$actual" >&2
  exit 1
fi

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
tar -xf "$archive" -C "$work"

version="$(cat "$work/src/version.txt")"
if [ -z "$version" ]; then
  echo "verify=failed reason=version" >&2
  exit 1
fi
if [ ! -x "$work/src/app.sh" ] && [ ! -f "$work/src/app.sh" ]; then
  echo "verify=failed reason=missing-payload" >&2
  exit 1
fi

echo "verify=ok archive=$(basename "$archive") version=$version sha256=$actual"
