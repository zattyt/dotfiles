#!/usr/bin/env bash
# Kali-compatible wordlist layout using data from official packaging sources.
# No Kali APT repositories, binaries or package maintainer scripts are installed.
set -euo pipefail

if (( EUID == 0 )); then
  echo 'Run as your regular desktop user; sudo is requested only to install data.' >&2
  exit 1
fi

dest=/usr/share/wordlists
base=https://gitlab.com/kalilinux/packages
tmp="$(mktemp -d)"
trap 'rm -rf -- "$tmp"' EXIT
sudo mkdir -p "$dest"

exists() { [[ -e "$1" || -L "$1" ]]; }
link_if_available() {
  local source="$1" name="$2"
  if [[ -e "$source" ]] && ! exists "$dest/$name"; then
    sudo ln -s -- "$source" "$dest/$name"
  fi
}
install_file() {
  local source="$1" relative="$2"
  if ! exists "$dest/$relative"; then
    sudo install -D -m 0644 -- "$source" "$dest/$relative"
  fi
}
fetch_file() {
  local repo="$1" path="$2" relative="$3"
  if ! exists "$dest/$relative"; then
    printf 'Installing wordlist: %s\n' "$relative"
    curl -fsSL --retry 2 "$base/$repo/-/raw/kali/master/$path" -o "$tmp/download"
    install_file "$tmp/download" "$relative"
  fi
}

# RockYou as distributed by Kali, and a decompressed copy for existing Ares usage.
if ! exists "$dest/rockyou.txt.gz"; then
  if [[ -f "$dest/rockyou.txt" ]]; then
    gzip -c "$dest/rockyou.txt" > "$tmp/rockyou.txt.gz"
  else
    curl -fsSL --retry 2 "$base/wordlists/-/raw/kali/master/rockyou.txt.gz" -o "$tmp/rockyou.txt.gz"
  fi
  gzip -t "$tmp/rockyou.txt.gz"
  install_file "$tmp/rockyou.txt.gz" rockyou.txt.gz
fi
if ! exists "$dest/rockyou.txt"; then
  gzip -dc "$dest/rockyou.txt.gz" > "$tmp/rockyou.txt"
  install_file "$tmp/rockyou.txt" rockyou.txt
fi

# Keep the existing SecLists directory and expose its Kali-style lowercase alias.
if ! exists "$dest/SecLists" && ! exists "$dest/seclists"; then
  git clone --depth 1 https://github.com/danielmiessler/SecLists.git "$tmp/SecLists"
  sudo mv -- "$tmp/SecLists" "$dest/SecLists"
  sudo chown -R root:root "$dest/SecLists"
fi
link_if_available "$dest/SecLists" seclists
link_if_available "$dest/seclists" SecLists

# Prefer data already supplied by installed packages; fetch only missing data.
link_if_available /usr/share/dirb/wordlists dirb
if [[ ! -L "$dest/dirb" && ! -f "$dest/.ares-dirb-installed" ]]; then
  git clone --depth 1 --branch kali/master --filter=blob:none --sparse "$base/dirb.git" "$tmp/dirb"
  git -C "$tmp/dirb" sparse-checkout set wordlists
  [[ -f "$tmp/dirb/wordlists/common.txt" ]]
  while IFS= read -r -d '' file; do
    install_file "$file" "dirb/${file#"$tmp/dirb/wordlists/"}"
  done < <(find "$tmp/dirb/wordlists" -type f -print0)
  sudo touch "$dest/.ares-dirb-installed"
fi

link_if_available /usr/share/dirbuster/wordlists dirbuster
if [[ ! -L "$dest/dirbuster" ]]; then
  for file in apache-user-enum-1.0.txt apache-user-enum-2.0.txt directories.jbrofuzz directory-list-1.0.txt \
  directory-list-2.3-medium.txt directory-list-2.3-small.txt directory-list-lowercase-2.3-medium.txt directory-list-lowercase-2.3-small.txt; do
    fetch_file dirbuster "$file" "dirbuster/$file"
  done
fi

link_if_available /usr/share/dnsmap/wordlist_TLAs.txt dnsmap.txt
fetch_file dnsmap wordlist_TLAs.txt dnsmap.txt
link_if_available /usr/share/set/src/fasttrack/wordlist.txt fasttrack.txt
fetch_file set src/fasttrack/wordlist.txt fasttrack.txt
link_if_available /usr/share/fern-wifi-cracker/extras/wordlists fern-wifi
if [[ ! -L "$dest/fern-wifi" ]]; then
  fetch_file fern-wifi-cracker Fern-Wifi-Cracker/extras/wordlists/common.txt fern-wifi/common.txt
fi

# Recreate Kali's links when the corresponding data is actually present.
link_if_available /usr/share/nmap/nselib/data/passwords.lst nmap.lst
link_if_available /usr/share/john/password.lst john.lst
link_if_available /usr/share/metasploit-framework/data/wordlists metasploit
if ! exists "$dest/metasploit" && [[ -d /opt/metasploit-framework ]]; then
  msf="$(find /opt/metasploit-framework -type d -path '*/data/wordlists' -print -quit 2>/dev/null || true)"
  if [[ -n "$msf" ]]; then link_if_available "$msf" metasploit; fi
fi
link_if_available /opt/metasploit/apps/pro/data/wordlists metasploit-pro
link_if_available /usr/share/amass/wordlists amass
link_if_available /usr/share/brutespray/wordlist brutespray
link_if_available /usr/share/dict/wordlist-probable.txt wifite.txt
link_if_available /usr/share/legion/wordlists legion
link_if_available /usr/share/wfuzz/wordlist wfuzz
link_if_available /usr/share/sqlmap/data/txt/wordlist.txt sqlmap.txt
if ! exists "$dest/sqlmap.txt" && [[ -f /usr/share/sqlmap/data/txt/wordlist.tx_ ]]; then
  unzip -p /usr/share/sqlmap/data/txt/wordlist.tx_ wordlist.txt > "$tmp/sqlmap.txt"
  [[ -s "$tmp/sqlmap.txt" ]]
  install_file "$tmp/sqlmap.txt" sqlmap.txt
fi

printf 'Wordlist data available in %s. Existing custom lists were left in place.\n' "$dest"
