#!/usr/bin/env bash
# Installs rustyfiles on Linux for the current user, from this source tree (no root needed). For distributions the .deb and .rpm do
# not cover, such as Arch, and for running your own build.
#   scripts/install.sh              builds, then installs into ~/.local
#   scripts/install.sh --no-build   installs the target/release/rustyfiles that is already there
#   scripts/install.sh --uninstall  removes it again; settings stay
set -euo pipefail

ROOT="$(cd "$(dirname "$(readlink -f "$0")")/.." && pwd)"
DATA="${XDG_DATA_HOME:-$HOME/.local/share}"
CONFIG="${XDG_CONFIG_HOME:-$HOME/.config}"
BIN="$HOME/.local/bin/rustyfiles"
# The name the program looks for (rf-linux default_fm::DESKTOP_ID): under another one, "Set as default file manager" in Settings
# would write a second entry and rustyfiles would be in the app menu twice.
ID=com.rustyfiles.linux.desktop
ENTRY="$DATA/applications/$ID"
PNG="$DATA/icons/hicolor/256x256/apps/rustyfiles.png"
SVG="$DATA/icons/hicolor/scalable/apps/rustyfiles.svg"
SERVICE="$DATA/dbus-1/services/org.rustyfiles.FileManager1.service"

refresh_menu() {
  if command -v update-desktop-database >/dev/null; then update-desktop-database -q "$DATA/applications" || true; fi
}

check_tools() {
  local missing=() lib
  command -v cargo >/dev/null || { echo "Rust is missing: install it from https://rustup.rs" >&2; exit 1; }
  command -v cc >/dev/null || missing+=("a C compiler")
  if command -v pkg-config >/dev/null; then
    for lib in xcb xkbcommon xkbcommon-x11 freetype2 fontconfig; do
      pkg-config --exists "$lib" || missing+=("$lib")
    done
  else
    missing+=(pkg-config)
  fi
  [ ${#missing[@]} -eq 0 ] && return
  echo "Missing for the build: ${missing[*]}. Install with:" >&2
  if command -v pacman >/dev/null; then
    echo "  sudo pacman -S --needed base-devel libxcb libxkbcommon libxkbcommon-x11 freetype2 fontconfig vulkan-icd-loader" >&2
  elif command -v apt-get >/dev/null; then
    echo "  sudo apt-get install build-essential pkg-config libxcb1-dev libxkbcommon-dev libxkbcommon-x11-dev libfreetype-dev libfontconfig1-dev libvulkan1 mesa-vulkan-drivers" >&2
  elif command -v dnf >/dev/null; then
    echo "  sudo dnf install gcc gcc-c++ make pkgconf-pkg-config libxcb-devel libxkbcommon-devel libxkbcommon-x11-devel freetype-devel fontconfig-devel vulkan-loader mesa-vulkan-drivers" >&2
  else
    echo "  your package manager (the development packages of these libraries)" >&2
  fi
  exit 1
}

uninstall() {
  rm -f "$BIN" "$ENTRY" "$PNG" "$SVG"
  # Settings > Set as default file manager leaves these two; folders must keep opening after the uninstall
  if [ -f "$SERVICE" ] && grep -qF "$BIN" "$SERVICE"; then rm -f "$SERVICE"; fi
  if [ -f "$CONFIG/mimeapps.list" ]; then
    sed -i --follow-symlinks -E "/^inode\/directory=/{s/(=|;)${ID//./\\.};?/\1/;/=$/d}" "$CONFIG/mimeapps.list"
  fi
  refresh_menu
  echo "rustyfiles was removed. Its settings were kept."
}

build=1
case "${1:-}" in
  "") ;;
  --no-build) build=0 ;;
  --uninstall) uninstall; exit ;;
  *) echo "Usage: scripts/install.sh [--no-build | --uninstall]" >&2; exit 2 ;;
esac

cd "$ROOT"
if [ "$build" = 1 ]; then
  check_tools
  cargo build --release --locked -p rf-app --bin rustyfiles
fi
[ -f target/release/rustyfiles ] || { echo "Not found: target/release/rustyfiles (run without --no-build)" >&2; exit 1; }

install -Dm755 target/release/rustyfiles "$BIN"
install -Dm644 crates/rf-app/assets/rustyfiles.png "$PNG"
install -Dm644 crates/rf-app/assets/rustyfiles.svg "$SVG"
mkdir -p "$DATA/applications"
{ grep -v '^Exec=' packaging/linux/rustyfiles.desktop; printf 'Exec="%s" %%U\n' "$BIN"; } > "$ENTRY"
refresh_menu

echo "Installed to $BIN. Start rustyfiles from the app menu."
case ":$PATH:" in *":$HOME/.local/bin:"*) ;; *) echo "To start it by name in a terminal, add ~/.local/bin to PATH." ;; esac
