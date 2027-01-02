#!/usr/bin/env bash
# Native 1Password installation from vendor-signed stable packages.
set -euo pipefail
if (( EUID == 0 )); then
  printf '%s\n' 'Run as your normal desktop user, not sudo.' >&2
  exit 1
fi
if command -v 1password >/dev/null; then
  printf '%s\n' '1Password is already installed.'
  exit 0
fi
arch=$(dpkg --print-architecture)
case "$arch" in
  amd64|arm64) ;;
  *) printf 'Unsupported 1Password architecture: %s\n' "$arch" >&2; exit 1 ;;
esac
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
vendor=https://downloads.1password.com/linux
fingerprint=3FEF9748469ADBE15DA7CA80AC2D62742012EA22
mkdir -m 700 "$tmp/gnupg"
curl -fsSL --retry 2 "$vendor/keys/1password.asc" -o "$tmp/key.asc"
gpg --batch --homedir "$tmp/gnupg" --import "$tmp/key.asc"
# Export only the documented vendor key, never arbitrary keys from the response.
gpg --batch --homedir "$tmp/gnupg" --export "$fingerprint" > "$tmp/keyring.gpg"
if [[ ! -s "$tmp/keyring.gpg" ]]; then
  printf '%s\n' '1Password signing key fingerprint did not match.' >&2
  exit 1
fi
if [[ "$arch" == amd64 ]]; then
  sudo install -m 644 "$tmp/keyring.gpg" /usr/share/keyrings/1password-archive-keyring.gpg
  printf '%s\n' 'deb [arch=amd64 signed-by=/usr/share/keyrings/1password-archive-keyring.gpg] https://downloads.1password.com/linux/debian/amd64 stable main' > "$tmp/1password.list"
  sudo install -m 644 "$tmp/1password.list" /etc/apt/sources.list.d/1password.list
  curl -fsSL --retry 2 "$vendor/debian/debsig/1password.pol" -o "$tmp/1password.pol"
  sudo install -d /etc/debsig/policies/AC2D62742012EA22 /usr/share/debsig/keyrings/AC2D62742012EA22
  sudo install -m 644 "$tmp/1password.pol" /etc/debsig/policies/AC2D62742012EA22/1password.pol
  sudo install -m 644 "$tmp/keyring.gpg" /usr/share/debsig/keyrings/AC2D62742012EA22/debsig.gpg
  sudo apt-get update
  sudo apt-get install -y 1password
else
  release="$vendor/tar/stable/aarch64/1password-latest.tar.gz"
  curl -fsSL --retry 2 "$release" -o "$tmp/1password.tar.gz"
  curl -fsSL --retry 2 "$release.sig" -o "$tmp/1password.tar.gz.sig"
  gpgv --keyring "$tmp/keyring.gpg" "$tmp/1password.tar.gz.sig" "$tmp/1password.tar.gz"
  mkdir "$tmp/unpacked"
  tar -xzf "$tmp/1password.tar.gz" -C "$tmp/unpacked"
  installer=$(find "$tmp/unpacked" -maxdepth 2 -type f -name after-install.sh -print -quit)
  if [[ -z "$installer" || ! -x "$(dirname -- "$installer")/1password" ]]; then
    printf '%s\n' 'Unexpected 1Password archive layout.' >&2
    exit 1
  fi
  sudo install -d -m 755 /opt/1Password
  sudo cp -R --no-preserve=ownership "$(dirname -- "$installer")/." /opt/1Password/
  sudo chown -hR root:root /opt/1Password
  sudo /opt/1Password/after-install.sh
fi
command -v 1password >/dev/null
printf '%s\n' '1Password installed; sign in manually.'
