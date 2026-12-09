#!/bin/sh
# Builds dist/LastCast-<version>.zip with a single top-level LastCast/ folder,
# containing only the files the game needs plus README, CHANGELOG and LICENSE.
# The version is read from LastCast.toc.
set -eu

cd "$(dirname "$0")"
VERSION=$(sed -n 's/^## Version: *//p' LastCast.toc | tr -d '\r')
[ -n "$VERSION" ] || { echo "No version in LastCast.toc" >&2; exit 1; }

STAGE=$(mktemp -d)
trap 'rm -rf "$STAGE"' EXIT
mkdir -p "$STAGE/LastCast" dist

cp LastCast.toc LastCast.lua README.md CHANGELOG.md LICENSE "$STAGE/LastCast/"
cp -R Libs Fonts Media "$STAGE/LastCast/"
find "$STAGE" -name '.DS_Store' -delete

ZIP="$PWD/dist/LastCast-$VERSION.zip"
rm -f "$ZIP"
(cd "$STAGE" && zip -qr -X "$ZIP" LastCast)
echo "Built $ZIP"
unzip -l "$ZIP"
