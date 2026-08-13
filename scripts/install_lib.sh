#!/usr/bin/env bash
set -euo pipefail

VERSION="${CURL_IMPERSONATE_VERSION:-v2.1.0}"
DEST="${1:-vendor}"
REPO="https://github.com/lexiforest/curl-impersonate/releases/download"

os="$(uname -s)"
arch="$(uname -m)"

case "$os" in
  Darwin) platform="macos" ;;
  Linux)  platform="linux-gnu" ;;
  *) echo "unsupported OS: $os" >&2; exit 1 ;;
esac

case "$arch" in
  arm64|aarch64) cpu="arm64" ;;
  x86_64|amd64)  cpu="x86_64" ;;
  *) echo "unsupported arch: $arch" >&2; exit 1 ;;
esac

if [ "$platform" = "linux-gnu" ] && [ "$cpu" = "arm64" ]; then
  cpu="aarch64"
fi

asset="libcurl-impersonate-${VERSION}.${cpu}-${platform}.tar.gz"
url="${REPO}/${VERSION}/${asset}"

mkdir -p "$DEST"
echo "downloading ${asset}"
curl -fsSL "$url" -o "${DEST}/${asset}"
tar -xzf "${DEST}/${asset}" -C "$DEST"
rm -f "${DEST}/${asset}"

abs="$(cd "$DEST" && pwd)"
echo
echo "installed into ${abs}"
echo
echo "add these to your shell before building or running:"
if [ "$os" = "Darwin" ]; then
  echo "  export LIBRARY_PATH=\"${abs}:\$LIBRARY_PATH\""
  echo "  export DYLD_FALLBACK_LIBRARY_PATH=\"${abs}:\$DYLD_FALLBACK_LIBRARY_PATH\""
else
  echo "  export LIBRARY_PATH=\"${abs}:\$LIBRARY_PATH\""
  echo "  export LD_LIBRARY_PATH=\"${abs}:\$LD_LIBRARY_PATH\""
fi
