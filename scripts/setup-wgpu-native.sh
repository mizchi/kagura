#!/usr/bin/env bash
# Install what native builds need beyond the MoonBit packages.
#
# Linux and macOS: GLFW. wgpu-native comes from Milky2018/wgpu_mbt, which
# downloads and links the static library on the first native build.
# Windows: also the wgpu-native DLL, as the static library needs the Vulkan SDK
# to link.
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"

# The version that wgpu_mbt binds to. Change both together.
WGPU_VERSION=v29.0.1.1
WGPU_ZIP=wgpu-windows-x86_64-msvc-release.zip
WGPU_SHA256=7e67d7445c42aeb85e30f88930fd8d7d83ee769e3390aeb1ada75ebf3cf78132

case "$(uname -s | tr '[:upper:]' '[:lower:]')" in
  darwin*)
    if command -v brew >/dev/null 2>&1; then
      brew list glfw >/dev/null 2>&1 || brew install glfw
    else
      echo "brew not found: install GLFW 3.4 manually" >&2
    fi
    ;;
  linux*)
    if command -v pkg-config >/dev/null 2>&1 && pkg-config --exists glfw3; then
      :
    elif command -v apt-get >/dev/null 2>&1; then
      if [ "$(id -u)" -eq 0 ]; then
        apt-get update && apt-get install -y libglfw3-dev
      elif command -v sudo >/dev/null 2>&1; then
        sudo apt-get update && sudo apt-get install -y libglfw3-dev
      else
        echo "install GLFW manually (ex: libglfw3-dev)" >&2
      fi
    else
      echo "install GLFW manually for your distro" >&2
    fi
    ;;
  mingw*|msys*|cygwin*)
    if [ "$(uname -m)" != "x86_64" ]; then
      echo "unsupported Windows arch: $(uname -m)" >&2
      exit 1
    fi
    WGPU_DIR="$ROOT_DIR/deps/wgpu-native/$WGPU_VERSION"
    if [ ! -f "$WGPU_DIR/lib/wgpu_native.dll" ]; then
      mkdir -p "$WGPU_DIR"
      curl -fL "https://github.com/gfx-rs/wgpu-native/releases/download/$WGPU_VERSION/$WGPU_ZIP" -o "$WGPU_DIR/$WGPU_ZIP"
      if [ "$(sha256sum <"$WGPU_DIR/$WGPU_ZIP" | cut -d ' ' -f 1)" != "$WGPU_SHA256" ]; then
        rm -f "$WGPU_DIR/$WGPU_ZIP"
        echo "$WGPU_ZIP does not have the expected checksum" >&2
        exit 1
      fi
      if command -v unzip >/dev/null 2>&1; then
        unzip -qo "$WGPU_DIR/$WGPU_ZIP" -d "$WGPU_DIR"
      else
        # Git Bash on windows-latest no longer bundles unzip.
        python -m zipfile -e "$WGPU_DIR/$WGPU_ZIP" "$WGPU_DIR"
      fi
      rm -f "$WGPU_DIR/$WGPU_ZIP"
    fi
    WGPU_LIB="$(cygpath -w "$WGPU_DIR/lib/wgpu_native.dll")"
    echo "Set these for every build, and MBT_WGPU_NATIVE_LIB also to run a game:"
    echo "  MBT_WGPU_LINK_MODE=dynamic"
    echo "  MBT_WGPU_NATIVE_LIB=$WGPU_LIB"
    if [ -n "${GITHUB_ENV:-}" ]; then
      echo "MBT_WGPU_LINK_MODE=dynamic" >>"$GITHUB_ENV"
      echo "MBT_WGPU_NATIVE_LIB=$WGPU_LIB" >>"$GITHUB_ENV"
    fi
    if command -v pacman >/dev/null 2>&1; then
      pacman -S --noconfirm --needed mingw-w64-x86_64-glfw || true
    else
      echo "install GLFW with vcpkg: vcpkg install glfw3:x64-windows-static"
    fi
    ;;
  *)
    echo "unsupported OS: $(uname -s)" >&2
    exit 1
    ;;
esac

echo "done"
echo "- run: (cd examples/smoke/native_triangle && moon run . --target native)"
