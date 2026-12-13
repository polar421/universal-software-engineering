#!/usr/bin/env sh
# Replace this payload with your application.
set -eu
version="$(cat "$(dirname "$0")/version.txt")"
printf 'template-app version=%s\n' "$version"
