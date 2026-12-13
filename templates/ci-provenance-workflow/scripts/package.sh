#!/usr/bin/env bash
# Build a byte-deterministic tar from a fixed file list.
#
# Determinism comes from: sorted entry order, a fixed mtime, numeric owner and
# group 0, the GNU tar format, and no compression metadata. GNU tar is required;
# BSD tar needs different flags and will not match this digest.
set -euo pipefail

cd "$(dirname "$0")/.."
version="$(cat src/version.txt)"
rm -rf dist
mkdir -p dist

tar \
  --format=gnu \
  --sort=name \
  --mtime=@1700000000 \
  --owner=0 \
  --group=0 \
  --numeric-owner \
  -cf "dist/release-${version}.tar" \
  src/app.sh src/version.txt

sha256sum "dist/release-${version}.tar" | sed "s#  dist/#  dist/#" > dist/release.sha256

echo "artifact=built name=release-${version}.tar bytes=$(stat -c %s "dist/release-${version}.tar")"
echo "build_sha256=$(cut -d' ' -f1 dist/release.sha256)"
