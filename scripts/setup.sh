#!/usr/bin/env bash
# Gets what the app is built with: Blood 0.0.26, and on Linux what its `ui` package links with.
#
#   scripts/setup.sh [folder]    # ~/.local/blood when no folder is given
#
# Works on macOS with Apple silicon, Ubuntu 24.04 or newer, and Windows (Git Bash, with LLVM).
# A Mac needs Xcode's command line tools as well.
set -euo pipefail

version=0.0.26
wgpu=v29.0.1.1
to="${1:-$HOME/.local/blood}"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

get() { # address file sha256
  curl -fsSL --retry 3 -o "$2" "$1"
  if command -v sha256sum > /dev/null; then echo "$3  $2" | sha256sum -c - > /dev/null; else echo "$3  $2" | shasum -a 256 -c - > /dev/null; fi
}
# Later steps of a workflow see these. A person is told them.
use_path() { if [ -n "${GITHUB_PATH:-}" ]; then echo "$1" >> "$GITHUB_PATH"; else echo "Add to PATH: $1"; fi; }
use_env() { if [ -n "${GITHUB_ENV:-}" ]; then echo "$1=$2" >> "$GITHUB_ENV"; else echo "Set: $1=$2"; fi; }

case "$(uname -s)/$(uname -m)" in
  Darwin/arm64) file="blood-$version-macos-arm64.tar.gz" sum=d057a989731a975d68da322a5cee546b72dff5a0553ae9a7df0bf3cdbe2bf028 ;;
  Linux/x86_64) file="blood-$version-linux-x86_64.tar.gz" sum=48d8559540831112ae35d5699db990eec5176566eee8e3ac29505fd34e62c1e6 ;;
  Linux/aarch64) file="blood-$version-linux-arm64.tar.gz" sum=5dfb7513c951b806aa32caf6c2bfedefd07e509571634624f5f27062ad219870 ;;
  MINGW*/x86_64 | MSYS*/x86_64) file="blood-$version-windows-x86_64.zip" sum=99ce754484151e748bb0a02d67c5e2889c25ba56f1b1a805a28bc4d96d3f3cbb ;;
  *) echo "setup.sh: $(uname -s) on $(uname -m) isn't supported" >&2; exit 2 ;;
esac

if [ -e "$to/blood" ] || [ -e "$to/bin/blood.exe" ]; then
  echo "Blood is already in $to"
else
  get "https://github.com/anomalyco/blood/releases/download/v$version/$file" "$work/$file" "$sum"
  mkdir -p "$to"
  case "$file" in
    *.zip) /c/Windows/System32/tar.exe -xf "$(cygpath -w "$work/$file")" -C "$(cygpath -w "$to")" ;; # Git Bash has no unzip
    *) tar -xzf "$work/$file" -C "$to" ;;
  esac
fi

case "$(uname -s)" in
  Darwin) use_path "$to" ;;
  Linux)
    use_path "$to"
    sudo apt-get update -q
    sudo apt-get install -qy --no-install-recommends clang-19 lld-19 pkg-config unzip libwayland-dev libxkbcommon-dev libxcb1-dev \
      libxcb-randr0-dev libfreetype-dev libharfbuzz-dev libfontconfig-dev libdbus-1-dev
    use_env BLOOD_CC /usr/bin/clang-19
    # Only the static library, so that the app carries it.
    case "$(uname -m)" in
      x86_64) sum=95a4d90c071005a98d03eab348beaa6b07e16eb00d1dcdb9f8348f75eb97ec5a ;;
      aarch64) sum=015fcdf1dbae82e614a783cc38017e5399ae0927a889fe9b69c9b664bc61b47a ;;
    esac
    get "https://github.com/gfx-rs/wgpu-native/releases/download/$wgpu/wgpu-linux-$(uname -m)-release.zip" "$work/wgpu.zip" "$sum"
    unzip -q "$work/wgpu.zip" -d "$work/wgpu"
    sudo mkdir -p /usr/local/include /usr/local/lib
    sudo cp -r "$work/wgpu/include/webgpu" /usr/local/include/
    sudo cp "$work/wgpu/lib/libwgpu_native.a" /usr/local/lib/
    ;;
  *)
    use_path "$(cygpath -w "$to/bin")"
    llvm="/c/Program Files/LLVM/bin"
    [ -x "$llvm/clang.exe" ] && [ -x "$llvm/lld-link.exe" ] || { echo "setup.sh: LLVM isn't in C:\\Program Files\\LLVM. Get it with: winget install LLVM.LLVM" >&2; exit 1; }
    use_path "$(cygpath -w "$llvm")"
    use_env BLOOD_CC "$(cygpath -w "$llvm/clang.exe")"
    ;;
esac
