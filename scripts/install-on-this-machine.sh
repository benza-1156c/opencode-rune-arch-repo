#!/usr/bin/env bash
set -euo pipefail

REPO_URL="${REPO_URL:-https://benza-1156c.github.io/opencode-rune-arch-repo}"
REPO_NAME='opencode-rune'
PACKAGE_NAME='opencode-rune-bin'

tmpdir="$(mktemp -d)"
trap 'rm -rf "$tmpdir"' EXIT

printf 'Downloading repository key from %s\n' "$REPO_URL"
curl -fsSL "$REPO_URL/opencode-rune-repo.asc" -o "$tmpdir/repo.asc"
curl -fsSL "$REPO_URL/FINGERPRINT" -o "$tmpdir/FINGERPRINT"
expected_fingerprint="$(tr -d '[:space:]' < "$tmpdir/FINGERPRINT")"
actual_fingerprint="$(
  gpg --show-keys --with-colons "$tmpdir/repo.asc" 2>/dev/null \
    | awk -F: '$1 == "fpr" { print $10; exit }'
)"
[[ "$actual_fingerprint" == "$expected_fingerprint" ]] \
  || { echo 'error: repository key fingerprint mismatch' >&2; exit 1; }
printf 'Repository key fingerprint: %s\n' "$actual_fingerprint"

backup="/etc/pacman.conf.bak-opencode-rune-$(date +%Y%m%d%H%M%S)"
printf 'Backing up pacman.conf to %s\n' "$backup"
sudo cp /etc/pacman.conf "$backup"

sudo pacman-key --add "$tmpdir/repo.asc"
sudo pacman-key --lsign-key "$actual_fingerprint"

if grep -q '^\[opencode-rune\]' /etc/pacman.conf; then
  printf 'Repository already present in pacman.conf; keeping existing section.\n'
else
  printf 'Adding [%s] repository to pacman.conf\n' "$REPO_NAME"
  sudo awk -v url="$REPO_URL" '
    BEGIN { inserted = 0 }
    /^\[options\]/ { options_seen = 1; print; next }
    /^\[/ && options_seen && !inserted {
      print "[opencode-rune]"
      print "SigLevel = Required"
      print "Server = " url "/$arch"
      print ""
      inserted = 1
    }
    { print }
    END {
      if (!inserted) {
        print "[opencode-rune]"
        print "SigLevel = Required"
        print "Server = " url "/$arch"
      }
    }
  ' /etc/pacman.conf > "$tmpdir/pacman.conf.new"
  sudo cp "$tmpdir/pacman.conf.new" /etc/pacman.conf
fi

printf 'Syncing package databases and installing %s from the personal repo\n' "$PACKAGE_NAME"
sudo pacman -Sy --noconfirm
sudo pacman -S --noconfirm --needed "$PACKAGE_NAME"

printf '\nInstalled package:\n'
pacman -Q "$PACKAGE_NAME"
printf 'Installed from: '
pacman -Qi "$PACKAGE_NAME" | awk -F: '/^Installed From/ { sub(/^[ \t]+/, "", $2); print $2 }'
opencode-rune --version || true
