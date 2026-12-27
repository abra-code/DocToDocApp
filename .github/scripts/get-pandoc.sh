#!/bin/bash
# Puts pandoc into DocToDoc.app/Contents/Helpers: its Linux build is one static program. Only bin/pandoc
# goes into the bundle (pandoc-lua and pandoc-server are links to it, and DocToDoc runs neither).
#
# Usage: get-pandoc.sh <path/to/DocToDoc.app>
# Environment: ARCH (x86_64 or aarch64), PANDOC_VERSION, PANDOC_SHA256_X86_64, PANDOC_SHA256_AARCH64,
#   RUNNER_TEMP.

helpers="$1/Contents/Helpers"

case "$ARCH" in
    x86_64) pandoc_arch=amd64; expected="$PANDOC_SHA256_X86_64" ;;
    aarch64) pandoc_arch=arm64; expected="$PANDOC_SHA256_AARCH64" ;;
    *) echo "::error::unknown architecture $ARCH"; exit 1 ;;
esac
name="pandoc-$PANDOC_VERSION-linux-$pandoc_arch"
archive="$RUNNER_TEMP/$name.tar.gz"
url="https://github.com/jgm/pandoc/releases/download/$PANDOC_VERSION/$name.tar.gz"
/usr/bin/curl --fail --location --proto '=https' --tlsv1.2 --silent --show-error --output "$archive" "$url" || exit 1
sum="$(/usr/bin/sha256sum "$archive" | /usr/bin/cut -d ' ' -f 1)"
if [ "$sum" != "$expected" ]; then
    echo "::error::$name.tar.gz has SHA-256 $sum, not the pinned $expected"
    exit 1
fi

/bin/mkdir -p "$RUNNER_TEMP/pandoc" "$helpers" || exit 1
/usr/bin/tar -xzf "$archive" -C "$RUNNER_TEMP/pandoc" || exit 1
/bin/cp "$RUNNER_TEMP/pandoc/pandoc-$PANDOC_VERSION/bin/pandoc" "$helpers/pandoc" || exit 1
/bin/chmod 755 "$helpers/pandoc" || exit 1
read_version="$("$helpers/pandoc" --version | /usr/bin/head -n 1)"
if [ "$read_version" != "pandoc $PANDOC_VERSION" ]; then
    echo "::error::the bundled pandoc reports '$read_version', expected 'pandoc $PANDOC_VERSION'"
    exit 1
fi
echo "$read_version in $helpers"
