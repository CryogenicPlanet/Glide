#!/bin/bash
# Installs the latest Glide: curl -fsSL https://glide.slop.cryo.wtf/install | bash
# It downloads the app from GitHub releases, checks its SHA-256, and puts it in /Applications. It needs no sudo
# and doesn't open the app: write ~/.config/glide/config.json first. Set GLIDE_APP_DIR to install elsewhere.
set -euo pipefail

# Wrapped in a function so that a download cut short runs nothing.
main() {
  local base="${GLIDE_RELEASE:-https://github.com/CryogenicPlanet/Glide/releases/latest/download}"
  local dir="${GLIDE_APP_DIR:-/Applications}" running expected actual
  fail() { printf '%s\n' "$*" >&2; exit 1; }

  [ "$(uname -s)" = Darwin ] || fail "Glide works only on macOS."
  [ "$(sw_vers -productVersion | cut -d. -f1)" -ge 14 ] ||
    fail "Glide needs macOS 14 or later, and this Mac has $(sw_vers -productVersion)."
  [ -w "$dir" ] || fail "You can't write to $dir. Set GLIDE_APP_DIR to a folder you own, such as ~/Applications."
  local app="$dir/Glide.app"

  # Two copies would fight over the same shortcut, and replacing a running one would break it.
  running="$(ps -axo comm= | grep '/Glide.app/Contents/MacOS/Glide$' | head -1 || true)"
  [ -z "$running" ] || fail "Glide is running from ${running%/Contents/*}. Ask the user to quit it, then try again."

  work="$(mktemp -d)"
  trap 'hdiutil detach -quiet "$work/image" 2>/dev/null || true; rm -rf "$work"' EXIT

  echo "Downloading Glide…"
  curl -fsSL -o "$work/Glide.dmg" "$base/Glide.dmg" || fail "The download failed, so nothing was installed."
  curl -fsSL -o "$work/sha256" "$base/Glide.dmg.sha256" || fail "The download failed, so nothing was installed."
  expected="$(awk '{print $1}' "$work/sha256")"
  actual="$(shasum -a 256 "$work/Glide.dmg" | awk '{print $1}')"
  [ -n "$expected" ] && [ "$expected" = "$actual" ] || fail "The download doesn't match its checksum, so nothing was installed."

  mkdir "$work/image"
  hdiutil attach -quiet -nobrowse -readonly -mountpoint "$work/image" "$work/Glide.dmg"
  ditto "$work/image/Glide.app" "$work/Glide.app"
  codesign --verify --strict "$work/Glide.app" || fail "The app is damaged, so nothing was installed."
  rm -rf "$app"
  mv "$work/Glide.app" "$app"
  echo "Installed Glide in $dir. Write ~/.config/glide/config.json, then check it with:"
  echo "  \"$app/Contents/MacOS/Glide\" --check-config"
}

main "$@"
