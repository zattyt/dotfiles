#!/usr/bin/env bash
# Official Kismet release repository for Ubuntu 26.04.
set -euo pipefail

if (( EUID == 0 )); then
  echo 'Run as your desktop user; the script requests sudo when needed.' >&2
  exit 1
fi
source /etc/os-release
arch="$(dpkg --print-architecture)"
if [[ "$ID" != ubuntu || "${VERSION_CODENAME:-}" != resolute || ! "$arch" =~ ^(amd64|arm64)$ ]]; then
  echo 'This Kismet repository setup targets Ubuntu 26.04 (amd64 or arm64).' >&2
  exit 1
fi

keyring=/usr/share/keyrings/kismet-archive-keyring.gpg
list=/etc/apt/sources.list.d/kismet.list
entry="deb [signed-by=$keyring] https://www.kismetwireless.net/repos/apt/release/resolute resolute main"
expected=ADA09A0E9B80ACCCE8FE6BB65345B8BF43403B93

if [[ -e "$list" ]] && ! grep -Fxq "$entry" "$list"; then
  printf 'Existing Kismet source differs from the expected release source: %s\n' "$list" >&2
  echo 'Review it manually rather than overwriting your repository settings.' >&2
  exit 1
fi

tmp="$(mktemp -d)"
trap 'rm -rf -- "$tmp"' EXIT
curl -fsSL https://www.kismetwireless.net/repos/kismet-release.gpg.key -o "$tmp/key.asc"
fingerprints="$(gpg --batch --show-keys --with-colons "$tmp/key.asc" |
  awk -F: '$1 == "pub" { primary=1; next } primary && $1 == "fpr" { print $10; primary=0 }')"
if [[ "$fingerprints" != "$expected" ]]; then
  echo 'Unexpected Kismet signing key; verify any upstream key rotation before continuing.' >&2
  exit 1
fi
gpg --batch --dearmor -o "$tmp/key.gpg" "$tmp/key.asc"
sudo install -m 0644 "$tmp/key.gpg" "$keyring"
if [[ ! -e "$list" ]]; then
  printf '%s\n' "$entry" | sudo tee "$list" >/dev/null
fi
sudo apt-get update
echo 'Kismet may ask how to configure capture privileges; choose according to your lab requirements.'
sudo apt-get install -y kismet
