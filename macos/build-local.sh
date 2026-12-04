#!/bin/bash
# Build mkxp-z for macOS on this Mac, with the same steps as the CI workflow
# (.github/workflows/macos.yml). Use it when GitHub's macOS runners are busy.
#
# Usage:   macos/build-local.sh [arm64|x86_64]    (default: this Mac's CPU)
# Result:  build/macos-<arch>/artifact-bundle/mkxp-z.<cpu>.app
#          Copy it next to your game files and rename it to Game.app.
#
# Needs:
#   - Xcode (the full app from the App Store; the build uses ibtool).
#     Open it once to accept the license, then:
#       sudo xcode-select -s /Applications/Xcode.app
#   - Homebrew (https://brew.sh)
#
# The first build downloads and compiles every dependency, so it takes a while.
# Later builds reuse build/macos-<arch>/ and the ccache/ folder and are much faster.
set -euo pipefail

arch="${1:-$(uname -m)}"
case "$arch" in
  arm64|x86_64) ;;
  *) echo "usage: $0 [arm64|x86_64]" >&2; exit 1 ;;
esac

cd "$(dirname "$0")/.."
root="$(pwd)"
build="build/macos-$arch"

if ! command -v brew >/dev/null 2>&1; then
  echo "Homebrew is required: https://brew.sh" >&2
  exit 1
fi
if ! xcrun --find ibtool >/dev/null 2>&1; then
  echo "Xcode is required (ibtool not found)." >&2
  echo "Install Xcode from the App Store, open it once, then run:" >&2
  echo "  sudo xcode-select -s /Applications/Xcode.app" >&2
  exit 1
fi

echo "==> Installing build tools with Homebrew"
brew install -q bison ccache cmake diffutils git make meson ruby
# Homebrew's bison and ruby are "keg-only"; make sure the build finds them
# instead of the much older copies that ship with macOS.
bison_bin="$(brew --prefix bison)/bin"
ruby_bin="$(brew --prefix ruby)/bin"
export PATH="$bison_bin:$ruby_bin:$PATH"

# Keep the compiler cache inside this checkout (doesn't touch your global ccache settings)
export CCACHE_DIR="$root/ccache"
export CCACHE_COMPILERCHECK=content
export CCACHE_MAXSIZE=4G

if [ ! -f "$build/build.ninja" ]; then
  echo "==> Configuring $arch build in $build/"
  meson setup --prefix "$root/$build/artifact" --cross-file "macos/meson-$arch.txt" \
    --buildtype release -Dstrip=true -Db_lto=true "$build"
fi

echo "==> Building ($arch)"
ninja -C "$build"

echo "==> Packaging"
rm -rf "$build/artifact" "$build/artifact-bundle"
meson install -C "$build" --no-rebuild --tags mkxp-z-bundle
mv "$build/artifact" "$build/artifact-bundle"
meson install -C "$build" --no-rebuild --tags mkxp-z

app="$(find "$build/artifact-bundle" -maxdepth 1 -name '*.app' -print -quit 2>/dev/null)"
if [ -z "$app" ]; then
  echo "Build finished but no .app was found in $build/artifact-bundle" >&2
  exit 1
fi
echo
echo "Done: $root/$app"
echo "Copy it next to your game files and rename it to Game.app."
