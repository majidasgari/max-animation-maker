#!/usr/bin/env bash
# Build standalone release packages for Linux, Windows Desktop and macOS.
# Usage: tools/build_release.sh [linux|windows|macos|all]
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
GODOT="${GODOT:-godot4}"
TARGET="${1:-linux}"
DIST="$ROOT/dist"
APP_NAME="MaxAnimationMaker"
APP_TITLE="Max Animation Maker"
CATALOG_CLI="$ROOT/tools/catalog/catalog_cli.py"
CATALOG_SEED="$ROOT/assets/catalog/starter_catalog.json"
MCP_BRIDGE="$ROOT/tools/mcp_stdio_bridge/bridge.py"

if [[ ! -x "$(command -v "$GODOT" || true)" && ! -f "$GODOT" ]]; then
  echo "Godot executable not found: $GODOT (set GODOT=/path/to/godot4)" >&2
  exit 1
fi

if [[ ! -f "$CATALOG_CLI" || ! -f "$CATALOG_SEED" || ! -f "$MCP_BRIDGE" ]]; then
  echo "Required runtime helper files are missing (catalog_cli.py, starter_catalog.json, bridge.py)." >&2
  exit 1
fi

mkdir -p "$DIST"
touch "$DIST/.gdignore"

run_import() {
  echo "== Importing project resources =="
  "$GODOT" --headless --path "$ROOT" --import --quit
}

copy_runtime_helpers() {
  local dest="$1"
  mkdir -p "$dest/tools/catalog" "$dest/tools/mcp_stdio_bridge" "$dest/assets/catalog"
  cp "$CATALOG_CLI" "$dest/tools/catalog/catalog_cli.py"
  cp "$CATALOG_SEED" "$dest/assets/catalog/starter_catalog.json"
  cp "$MCP_BRIDGE" "$dest/tools/mcp_stdio_bridge/bridge.py"
  cp "$ROOT/THIRD_PARTY_NOTICES.md" "$dest/THIRD_PARTY_NOTICES.md"
}

copy_humanizer_packs() {
  local dest="$1"
  if compgen -G "$ROOT/assets/humanizer_data/*.zip" > /dev/null; then
    mkdir -p "$dest/humanizer_data"
    cp "$ROOT"/assets/humanizer_data/*.zip "$dest/humanizer_data/"
    echo "Copied $(find "$dest/humanizer_data" -maxdepth 1 -name '*.zip' | wc -l) Humanizer CC0 asset packs next to the binary."
  else
    echo "WARNING: assets/humanizer_data/*.zip not found; the package will miss the CC0 humanizer asset packs." >&2
  fi
}


copy_linux_ffmpeg() {
  local dest="$1"
  local source=""
  if [[ -x "$ROOT/tools/ffmpeg/ffmpeg" ]]; then
    source="$ROOT/tools/ffmpeg/ffmpeg"
  elif [[ -x /usr/bin/ffmpeg ]]; then
    source="/usr/bin/ffmpeg"
  elif command -v ffmpeg >/dev/null 2>&1; then
    source="$(command -v ffmpeg)"
  fi
  if [[ -z "$source" ]]; then
    echo "WARNING: ffmpeg was not found; the Linux package will use a system ffmpeg at runtime." >&2
    return 0
  fi
  cp "$source" "$dest/ffmpeg"
  chmod +x "$dest/ffmpeg"
}

copy_windows_ffmpeg() {
  local dest="$1"
  local source=""
  if [[ -f "$ROOT/tools/ffmpeg/ffmpeg.exe" ]]; then
    source="$ROOT/tools/ffmpeg/ffmpeg.exe"
  elif [[ -f /usr/bin/ffmpeg.exe ]]; then
    source="/usr/bin/ffmpeg.exe"
  fi
  if [[ -z "$source" ]]; then
    echo "NOTE: no Windows ffmpeg.exe bundle found; Windows users must install ffmpeg or place ffmpeg.exe next to MaxAnimationMaker.exe." >&2
    return 0
  fi
  cp "$source" "$dest/ffmpeg.exe"
}

build_linux() {
  local out_dir="$DIST/linux"
  rm -rf "$out_dir"
  mkdir -p "$out_dir"
  run_import
  echo "== Exporting Linux release =="
  "$GODOT" --headless --path "$ROOT" --export-release "Linux" "$out_dir/$APP_NAME.x86_64"
  copy_runtime_helpers "$out_dir"
  copy_humanizer_packs "$out_dir"
  copy_linux_ffmpeg "$out_dir"
  cp "$ROOT/icon.svg" "$out_dir/icon.svg"

  cat > "$out_dir/run.sh" <<'RUNEOF'
#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
exec ./MaxAnimationMaker.x86_64 "$@"
RUNEOF
  chmod +x "$out_dir/run.sh"

  cat > "$out_dir/MaxAnimationMaker.desktop" <<'DESKTOPEOF'
[Desktop Entry]
Type=Application
Name=Max Animation Maker
Comment=Standalone 3D Animation Studio with AI & MCP
Exec=sh -c "cd \\$(dirname \\"%k\\") && exec ./MaxAnimationMaker.x86_64"
Icon=applications-graphics
Terminal=false
Categories=Graphics;3DGraphics;
DESKTOPEOF

  echo "== Creating Linux tarball =="
  tar -czf "$DIST/MaxAnimationMaker-linux-x86_64.tar.gz" -C "$DIST" linux
  echo "Linux artifacts:"
  ls -lh "$out_dir" "$DIST/MaxAnimationMaker-linux-x86_64.tar.gz"
}

build_windows() {
  local out_dir="$DIST/windows"
  rm -rf "$out_dir"
  mkdir -p "$out_dir"
  run_import
  echo "== Exporting Windows Desktop release =="
  "$GODOT" --headless --path "$ROOT" --export-release "Windows Desktop" "$out_dir/$APP_NAME.exe"
  copy_runtime_helpers "$out_dir"
  copy_humanizer_packs "$out_dir"
  copy_windows_ffmpeg "$out_dir"
  if command -v zip >/dev/null 2>&1; then
    (cd "$DIST" && zip -qr "MaxAnimationMaker-windows-x86_64.zip" windows)
    echo "Windows artifacts:"
    ls -lh "$out_dir" "$DIST/MaxAnimationMaker-windows-x86_64.zip"
  else
    echo "Windows artifacts:"
    ls -lh "$out_dir"
  fi
}

build_macos() {
  local out_dir="$DIST/macos"
  rm -rf "$out_dir"
  mkdir -p "$out_dir"
  run_import
  echo "== Exporting macOS release =="
  "$GODOT" --headless --path "$ROOT" --export-release "macOS" "$out_dir/$APP_NAME.zip"
  if command -v unzip >/dev/null 2>&1 && command -v zip >/dev/null 2>&1; then
    local staging="$out_dir/staging"
    mkdir -p "$staging"
    unzip -q "$out_dir/$APP_NAME.zip" -d "$staging"
    local app_bundle
    app_bundle="$(find "$staging" -maxdepth 2 -name '*.app' -type d | head -n 1 || true)"
    if [[ -n "$app_bundle" && -d "$app_bundle/Contents/MacOS" ]]; then
      copy_runtime_helpers "$app_bundle/Contents/MacOS"
      copy_humanizer_packs "$app_bundle/Contents/MacOS"
      rm -f "$out_dir/$APP_NAME.zip"
      (cd "$staging" && zip -qry "$out_dir/$APP_NAME.zip" .)
      echo "Copied catalog/bridge helpers into the macOS app bundle (no macOS ffmpeg binary is available on this host)."
    else
      echo "NOTE: macOS app bundle layout was not found; helper files were left outside the zip." >&2
    fi
    rm -rf "$staging"
  else
    echo "NOTE: unzip/zip are unavailable; the macOS zip was not augmented with helper scripts." >&2
  fi
  echo "macOS artifacts:"
  ls -lh "$out_dir"
}

case "$TARGET" in
  linux) build_linux ;;
  windows) build_windows ;;
  macos) build_macos ;;
  all)
    build_linux
    build_windows
    build_macos
    ;;
  *)
    echo "Usage: $0 [linux|windows|macos|all]" >&2
    exit 2
    ;;
esac
