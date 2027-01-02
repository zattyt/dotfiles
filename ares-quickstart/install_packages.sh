#!/usr/bin/env bash
set -euo pipefail

# ==============================================================================
# Modular Ubuntu Lab Package Setup
# Run install-ubuntu-workstation.sh --all first for shared dependencies.
# Covers: Additional base packages, desktop apps, Browser (Ares + Kali),
#         OSCP/OSEP (incl. Burp & BloodHound CE), hacking-lab, OSWP, Reversing
# ==============================================================================

OPT_DIR="/opt/tools"
TRANSFER_DIR="/opt/transfer"
WORDLIST_DIR="/usr/share/wordlists"
LOCAL_BIN="$HOME/.local/bin"
HOMEPAGE_DIR="$HOME/Documents/Ares/Firefox"
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
STATE_FILE="${XDG_STATE_HOME:-$HOME/.local/state}/ares/lab-next-stage"

DO_BASE=false
DO_DESKTOP_APPS=false
DO_BROWSER=false
DO_OSCP=false
DO_HACKING_LAB=false
DO_OSWP=false
DO_REVERSING=false

# --- Helpers ------------------------------------------------------------------
log()  { printf "\n\033[1;34m[+]\033[0m %s\n" "$1"; }
warn() { printf "\n\033[1;33m[!]\033[0m %s\n" "$1"; }

usage() {
  cat <<EOF
Usage: $0 [OPTIONS]

Prerequisite: install-ubuntu-workstation.sh --all

Options:
  --all           Install all remaining packages and browser configuration (checkpoints each stage)
  --resume        Resume a previously checkpointed full installation
  --resume-from STAGE  Start from a named stage, then continue through remaining stages
  --plan          Show the selected stages without installing or changing anything
  --desktop-apps  Install Tree-sitter CLI and native 1Password
  --base          Additional base packages (shared dependencies are in the workstation script)
  --dotfiles      Deprecated no-op; use the workstation script instead
  --browser       Firefox setup: Ares homepage + icon toolbar and categorized bookmarks
  --reset-browser-bookmarks  Clear only policy-generated bookmarks on next Firefox start
  --oscp          OSCP & OSEP stack (incl. Burp Suite, BloodHound CE, wordlists, transfer binaries)
  --hacking-lab   Modern web, API & cloud tools from haccer/hacking-lab
  --oswp          Wireless auditing tools (local hardware practice)
  --reversing     Ghidra, pwndbg, pwntools, and mobile reversing tools
  -h, --help      Show this help message

Example:
  $0 --base --desktop-apps --browser --oscp
  $0 --resume-from oscp-ruby --plan
  $0 --resume-from oscp-ruby

Stages: base, desktop-apps, browser, oscp-core, oscp-ruby, oscp-extras,
        oscp-bloodhound, oscp-wordlists, oscp-transfer, hacking-lab, oswp, reversing
EOF
  exit 0
}

ensure_dirs() {
  mkdir -p "$LOCAL_BIN" "$HOME/go/bin"
  sudo mkdir -p "$OPT_DIR" "$TRANSFER_DIR" "$WORDLIST_DIR"
  sudo chown -R "$USER:$USER" "$OPT_DIR" "$TRANSFER_DIR"
  export PATH="$LOCAL_BIN:$HOME/go/bin:$HOME/.cargo/bin:/opt/nvim/bin:$PATH"
}

apt_update_once() {
  if [[ -z "${APT_UPDATED:-}" ]]; then
    log "Updating apt package index..."
    sudo apt-get update -y
    APT_UPDATED=1
  fi
}

gh_latest_tag() {
  local repo="$1" tag url prefix
  if tag="$(curl -fsSL "https://api.github.com/repos/$repo/releases/latest" | jq -er '.tag_name | strings | select(length > 0)')"; then
    printf '%s\n' "$tag"
    return 0
  fi

  # The unauthenticated API can return 403/429; use GitHub's official latest-release redirect.
  printf 'GitHub API release lookup failed for %s; trying the release page.\n' "$repo" >&2
  prefix="https://github.com/$repo/releases/tag/"
  url="$(curl -fsSL -o /dev/null -w '%{url_effective}' "https://github.com/$repo/releases/latest")" || return 1
  tag="${url#"$prefix"}"
  if [[ "$url" != "$prefix"* || ! "$tag" =~ ^[a-zA-Z0-9._+-]+$ ]]; then
    printf 'Unable to determine the latest release tag for %s (redirect: %s).\n' "$repo" "$url" >&2
    return 1
  fi
  printf '%s\n' "$tag"
}

# --- 1. Additional Base Packages ---------------------------------------------
install_base() {
  log "Installing additional base packages..."
  apt_update_once

  # Ubuntu 26.04 uses freerdp-x11; older Ubuntu releases use versioned names.
  local rdp_package="" candidate
  for candidate in freerdp-x11 freerdp3-x11 freerdp2-x11; do
    if LC_ALL=C apt-cache policy "$candidate" | grep -E 'Candidate: [0-9]' >/dev/null; then
      rdp_package="$candidate"
      break
    fi
  done
  if [[ -z "$rdp_package" ]]; then
    warn "No FreeRDP X11 package is available. Check that the Ubuntu universe repository is enabled."
    return 1
  fi
  log "Using FreeRDP package: $rdp_package"
  sudo apt-get install -y \
    openvpn "$rdp_package" socat netcat-traditional proxychains4 sshuttle
}

# --- Desktop applications ----------------------------------------------------
install_desktop_apps() {
  log "Installing Tree-sitter CLI and 1Password..."
  bash "$SCRIPT_DIR/install-tree-sitter.sh"
  bash "$SCRIPT_DIR/install-1password.sh"
}

# --- 2. Firefox: Ares homepage and bookmarks ---------------------------------
install_browser_config() {
  log "Configuring Firefox with the Ares homepage and categorized bookmarks..."

  # Build a local page in a non-hidden directory readable by Firefox Snap.
  local HOMEPAGE_URL build_dir wallpaper emblem ARES_BOOKMARKS
  mkdir -p "$HOMEPAGE_DIR"
  build_dir="$(mktemp -d)"
  wallpaper="$SCRIPT_DIR/../personal-design/examples/Last-Train.png"
  if [[ ! -f "$wallpaper" ]]; then
    wallpaper="${XDG_DATA_HOME:-$HOME/.local/share}/backgrounds/personal-design/Last-Train.png"
  fi
  emblem="$SCRIPT_DIR/startup/medallion.png"
  if ! python3 -B "$SCRIPT_DIR/homepage/build.py" --output "$build_dir" --wallpaper "$wallpaper" --emblem "$emblem"; then
    rm -rf -- "$build_dir"
    warn "Could not generate Ares homepage; keeping existing Firefox policy."
    return 1
  fi
  install -m 0644 "$build_dir/home.html" "$HOMEPAGE_DIR/home.html"
  for asset in last-train.png ares.png; do
    if [[ -f "$build_dir/$asset" ]]; then install -m 0644 "$build_dir/$asset" "$HOMEPAGE_DIR/$asset"; fi
  done
  ARES_BOOKMARKS="$(cat "$build_dir/bookmarks.json")"
  rm -rf -- "$build_dir"
  HOMEPAGE_URL="$(python3 -c 'from pathlib import Path; import sys; print(Path(sys.argv[1]).as_uri())' "$HOMEPAGE_DIR/home.html")"
  log "Installed Ares homepage: $HOMEPAGE_URL"

  # 2) Fetch Kali's official Firefox policies.json bookmarks (with fallback)
  KALI_POLICIES_TMP="/tmp/kali-policies.json"
  if curl -fsSL "https://gitlab.com/kalilinux/packages/kali-defaults/-/raw/kali/master/etc/firefox-esr/policies/policies.json" \
      -o "$KALI_POLICIES_TMP" && jq -e '.policies.Bookmarks' "$KALI_POLICIES_TMP" >/dev/null 2>&1; then
    KALI_BOOKMARKS="$(jq '.policies.Bookmarks' "$KALI_POLICIES_TMP")"
  else
    warn "Could not fetch upstream Kali policies.json; using built-in Kali/Pentest bookmarks."
    KALI_BOOKMARKS='[
      {"Title":"Kali Linux","URL":"https://www.kali.org/","Placement":"toolbar","Folder":"Kali"},
      {"Title":"Kali Tools","URL":"https://www.kali.org/tools/","Placement":"toolbar","Folder":"Kali"},
      {"Title":"Kali Docs","URL":"https://www.kali.org/docs/","Placement":"toolbar","Folder":"Kali"},
      {"Title":"Exploit-DB","URL":"https://www.exploit-db.com/","Placement":"toolbar","Folder":"Exploitation"},
      {"Title":"OffSec","URL":"https://www.offsec.com/","Placement":"toolbar","Folder":"Exploitation"},
      {"Title":"HackTricks","URL":"https://book.hacktricks.wiki/","Placement":"toolbar","Folder":"Cheatsheets"},
      {"Title":"GTFOBins","URL":"https://gtfobins.github.io/","Placement":"toolbar","Folder":"Cheatsheets"},
      {"Title":"LOLBAS","URL":"https://lolbas-project.github.io/","Placement":"toolbar","Folder":"Cheatsheets"},
      {"Title":"RevShells","URL":"https://www.revshells.com/","Placement":"toolbar","Folder":"Cheatsheets"},
      {"Title":"CyberChef","URL":"https://gchq.github.io/CyberChef/","Placement":"toolbar","Folder":"Cheatsheets"}
    ]'
  fi
  rm -f "$KALI_POLICIES_TMP"

  # 3) Write merged policies.json (read by both Snap Firefox and .deb Firefox)
  sudo mkdir -p /etc/firefox/policies
  jq -n \
    --arg url "$HOMEPAGE_URL" \
    --argjson bookmarks "$KALI_BOOKMARKS" \
    --argjson ares "$ARES_BOOKMARKS" \
    '{
      policies: {
        Homepage: {
          URL: $url,
          Locked: false,
          StartPage: "homepage"
        },
        DisplayBookmarksToolbar: "always",
        Bookmarks: (($ares + ($bookmarks | map(.Placement = "menu"))) |
          reduce .[] as $entry ([]; if any(.[]; (.URL | if test("^https?://[^/?#]+$") then . + "/" else . end) ==
            ($entry.URL | if test("^https?://[^/?#]+$") then . + "/" else . end)) then . else . + [$entry] end))
      }
    }' | sudo tee /etc/firefox/policies/policies.json >/dev/null

  log "Firefox policy written to /etc/firefox/policies/policies.json. Restart Firefox to apply."
}

# --- 3. OSCP & OSEP Stack (incl. Burp Suite & BloodHound CE) ------------------
install_oscp_osep() {
  local deb_arch burp_type
  deb_arch="$(dpkg --print-architecture)"
  case "$deb_arch" in
    amd64) burp_type=Linux ;;
    arm64) burp_type=LinuxArm64 ;;
    *) warn "Unsupported lab architecture: $deb_arch"; return 1 ;;
  esac
  log "Installing OSCP & OSEP Pentesting Stack..."
  apt_update_once

  sudo apt-get install -y \
    nmap masscan wireshark tshark tcpdump smbclient ldap-utils snmp \
    bind9-dnsutils nikto sqlmap hydra john hashcat gobuster

  # Metasploit Framework
  if ! command -v msfconsole &>/dev/null; then
    curl -fsSL https://raw.githubusercontent.com/rapid7/metasploit-omnibus/master/config/templates/metasploit-framework-wrappers/msfupdate.erb \
      -o /tmp/msfinstall && chmod 755 /tmp/msfinstall && sudo /tmp/msfinstall && rm -f /tmp/msfinstall
  fi

  # The unified installer replaced the legacy Community and Professional installers.
  # Do not skip an upgrade merely because a legacy Community directory exists.
  if [[ ! -f "$OPT_DIR/.burp-desktop-installed" ]]; then
    local burp_installer burp_status=0
    log "Downloading the latest Burp Suite Desktop ($deb_arch)..."
    burp_installer="$(mktemp --suffix=.sh)"
    curl -fsSL "https://portswigger.net/burp/releases/download?product=desktop&type=$burp_type" \
      -o "$burp_installer" || burp_status=$?
    if (( burp_status == 0 )); then
      chmod +x "$burp_installer"
      log "Select Community Edition in the Burp installer. Existing settings can be migrated."
      sudo "$burp_installer" -c || burp_status=$?
    fi
    rm -f "$burp_installer"
    if (( burp_status != 0 )); then
      warn "Burp Suite Desktop installation did not complete."
      return "$burp_status"
    fi
    touch "$OPT_DIR/.burp-desktop-installed"
  fi

  # ExploitDB / searchsploit
  if [[ ! -d "$OPT_DIR/exploitdb" ]]; then
    git clone --depth 1 https://gitlab.com/exploit-database/exploitdb.git "$OPT_DIR/exploitdb"
    sudo ln -sf "$OPT_DIR/exploitdb/searchsploit" /usr/local/bin/searchsploit
  fi

  # Web fuzzing
  go install github.com/ffuf/ffuf/v2@latest
  if ! command -v feroxbuster &>/dev/null; then
    curl -sL https://raw.githubusercontent.com/epi052/feroxbuster/main/install-nix.sh | bash -s "$LOCAL_BIN"
  fi

  # Pivoting: Ligolo-ng & Chisel
  if [[ ! -d "$OPT_DIR/ligolo-ng" ]]; then
    mkdir -p "$OPT_DIR/ligolo-ng"
    LIG_VER="$(gh_latest_tag nicocha30/ligolo-ng | sed 's/^v//')"
    curl -fsSL "https://github.com/nicocha30/ligolo-ng/releases/download/v${LIG_VER}/ligolo-ng_proxy_${LIG_VER}_linux_${deb_arch}.tar.gz" \
      | tar -xz -C "$OPT_DIR/ligolo-ng"
    curl -fsSL "https://github.com/nicocha30/ligolo-ng/releases/download/v${LIG_VER}/ligolo-ng_agent_${LIG_VER}_linux_amd64.tar.gz" \
      | tar -xz -C "$TRANSFER_DIR"
    curl -fsSL "https://github.com/nicocha30/ligolo-ng/releases/download/v${LIG_VER}/ligolo-ng_agent_${LIG_VER}_windows_amd64.zip" \
      -o /tmp/ligolo-win.zip && unzip -qo /tmp/ligolo-win.zip -d "$TRANSFER_DIR" && rm -f /tmp/ligolo-win.zip
    ln -sf "$OPT_DIR/ligolo-ng/proxy" "$LOCAL_BIN/ligolo-proxy"
  fi

  if ! command -v chisel &>/dev/null; then
    CHISEL_VER="$(gh_latest_tag jpillora/chisel | sed 's/^v//')"
    curl -fsSL "https://github.com/jpillora/chisel/releases/download/v${CHISEL_VER}/chisel_${CHISEL_VER}_linux_${deb_arch}.gz" \
      | gunzip > "$LOCAL_BIN/chisel" && chmod +x "$LOCAL_BIN/chisel"
    if [[ "$deb_arch" == amd64 ]]; then
      cp "$LOCAL_BIN/chisel" "$TRANSFER_DIR/chisel_linux_amd64"
    else
      curl -fsSL "https://github.com/jpillora/chisel/releases/download/v${CHISEL_VER}/chisel_${CHISEL_VER}_linux_amd64.gz" \
        | gunzip > "$TRANSFER_DIR/chisel_linux_amd64"
    fi
    local chisel_win_zip
    chisel_win_zip="$(mktemp)"
    curl -fsSL "https://github.com/jpillora/chisel/releases/download/v${CHISEL_VER}/chisel_${CHISEL_VER}_windows_amd64.zip" -o "$chisel_win_zip"
    unzip -p "$chisel_win_zip" '*.exe' > "$TRANSFER_DIR/chisel_windows_amd64.exe"
    rm -f "$chisel_win_zip"
  fi

  # Active Directory & Red Team (pipx).
  # The bloodhound-ce distribution provides the bloodhound-ce-python executable.
  for pkg in impacket certipy-ad bloodhound-ce coercer bloodyAD; do
    pipx install "$pkg" || pipx upgrade "$pkg"
  done
  # MANSPIDER's upstream documents installation from Git; its distribution is man-spider.
  pipx install git+https://github.com/blacklanternsecurity/MANSPIDER || pipx upgrade man-spider
  # These projects are not distributed under their names on PyPI.
  pipx install git+https://github.com/Pennyw0rth/NetExec || pipx upgrade netexec
  pipx install git+https://github.com/cddmp/enum4linux-ng || pipx upgrade enum4linux-ng

  # NTHSec's nxcspray is a standalone shell application; NetExec is installed above.
  if ! command -v nxcspray &>/dev/null; then
    [[ -d "$OPT_DIR/nxcspray" ]] || git clone --depth 1 https://github.com/NTHSec/nxcspray.git "$OPT_DIR/nxcspray"
    bash -n "$OPT_DIR/nxcspray/nxcspray"
    install -m 0755 "$OPT_DIR/nxcspray/nxcspray" "$LOCAL_BIN/nxcspray"
  fi

}

# Separate resume boundary: the preceding core packages are already installed.
install_oscp_ruby() {
  log "Installing missing Ruby gem applications..."
  local gem_name
  for gem_name in evil-winrm wpscan; do
    if command -v "$gem_name" >/dev/null; then
      log "$gem_name already available; skipping."
    else
      # readline-ext needs the GNU Readline headers to build its native extension.
      if [[ "$(dpkg-query -W -f='${Status}' libreadline-dev 2>/dev/null || true)" != "install ok installed" ]]; then
        apt_update_once
        sudo apt-get install -y libreadline-dev
      fi
      sudo gem install "$gem_name" --no-document
    fi
  done
}

install_oscp_extras() {
  # Responder, krbrelayx, Donut, Sliver
  [[ -d "$OPT_DIR/Responder" ]] || git clone --depth 1 https://github.com/lgandx/Responder.git "$OPT_DIR/Responder"
  [[ -d "$OPT_DIR/krbrelayx" ]] || git clone --depth 1 https://github.com/dirkjanm/krbrelayx.git "$OPT_DIR/krbrelayx"
  # Upstream's native build links a bundled x86-64 library.
  if [[ "$(dpkg --print-architecture)" == amd64 ]]; then
    if [[ ! -d "$OPT_DIR/donut" ]]; then
      git clone --depth 1 https://github.com/TheWover/donut.git "$OPT_DIR/donut"
      make -C "$OPT_DIR/donut" && ln -sf "$OPT_DIR/donut/donut" "$LOCAL_BIN/donut"
    fi
  else
    warn "Donut: upstream native build is amd64-only; skipping on this architecture."
  fi
  if ! command -v sliver-server &>/dev/null; then
    curl -fsSL https://sliver.sh/install | sudo bash
  fi

}

install_oscp_bloodhound() {
  # BloodHound CE: download, start, capture initial password, add 'bhce' helper
  log "Setting up BloodHound CE via Docker Compose..."
  mkdir -p "$OPT_DIR/bloodhound-ce"
  if [[ ! -f "$OPT_DIR/bloodhound-ce/docker-compose.yml" ]]; then
    curl -fsSL https://ghst.ly/getbhce -o "$OPT_DIR/bloodhound-ce/docker-compose.yml"
  fi
  # Docker startup policy is managed by the workstation script.
  sudo docker compose -f "$OPT_DIR/bloodhound-ce/docker-compose.yml" up -d
  sleep 8
  BH_PASS="$(sudo docker compose -f "$OPT_DIR/bloodhound-ce/docker-compose.yml" logs bloodhound 2>/dev/null \
    | grep -i "Initial Password Set To:" | tail -n 1 || true)"
  if [[ -n "$BH_PASS" ]]; then
    echo "$BH_PASS" > "$OPT_DIR/bloodhound-ce/INITIAL_PASSWORD.txt"
    log "BloodHound CE running at http://127.0.0.1:8080 (admin) -> $BH_PASS"
  fi

  cat <<'EOF' > "$LOCAL_BIN/bhce"
#!/usr/bin/env bash
COMPOSE="/opt/tools/bloodhound-ce/docker-compose.yml"
case "${1:-up}" in
  up)   docker compose -f "$COMPOSE" up -d && echo "BloodHound CE: http://127.0.0.1:8080" ;;
  down) docker compose -f "$COMPOSE" down ;;
  pass) cat /opt/tools/bloodhound-ce/INITIAL_PASSWORD.txt 2>/dev/null || docker compose -f "$COMPOSE" logs bloodhound | grep -i "Initial Password" ;;
  *)    echo "Usage: bhce {up|down|pass}" ;;
esac
EOF
  chmod +x "$LOCAL_BIN/bhce"
  bash "$SCRIPT_DIR/bloodhound/install-launcher.sh"

}

install_oscp_wordlists() {
  # Kali-style wordlist data; no Kali binary packages or APT sources.
  bash "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/wordlists/install.sh"

}

install_oscp_transfer() {
  # Target-Side Transfer Binaries (/opt/transfer)
  log "Downloading target-side PrivEsc & AD binaries to $TRANSFER_DIR..."
  curl -fsSL https://github.com/peass-ng/PEASS-ng/releases/latest/download/linpeas.sh -o "$TRANSFER_DIR/linpeas.sh"
  curl -fsSL https://github.com/peass-ng/PEASS-ng/releases/latest/download/winPEASx64.exe -o "$TRANSFER_DIR/winPEASx64.exe"
  curl -fsSL https://github.com/DominicBreuker/pspy/releases/latest/download/pspy64 -o "$TRANSFER_DIR/pspy64"
  curl -fsSL https://raw.githubusercontent.com/mzet-/linux-exploit-suggester/master/linux-exploit-suggester.sh -o "$TRANSFER_DIR/les.sh"
  curl -fsSL https://github.com/itm4n/PrintSpoofer/releases/latest/download/PrintSpoofer64.exe -o "$TRANSFER_DIR/PrintSpoofer64.exe"
  curl -fsSL https://github.com/BeichenDream/GodPotato/releases/latest/download/GodPotato-NET4.exe -o "$TRANSFER_DIR/GodPotato-NET4.exe"
  [[ -d "$TRANSFER_DIR/SharpCollection" ]] || git clone --depth 1 https://github.com/Flangvik/SharpCollection.git "$TRANSFER_DIR/SharpCollection"
  [[ -d "$TRANSFER_DIR/PowerSploit" ]]     || git clone --depth 1 https://github.com/PowerShellMafia/PowerSploit.git "$TRANSFER_DIR/PowerSploit"
  [[ -d "$TRANSFER_DIR/PowerUpSQL" ]]      || git clone --depth 1 https://github.com/NetSPI/PowerUpSQL.git "$TRANSFER_DIR/PowerUpSQL"
  [[ -d "$TRANSFER_DIR/Inveigh" ]]         || git clone --depth 1 https://github.com/Kevin-Robertson/Inveigh.git "$TRANSFER_DIR/Inveigh"
}

# --- 4. Modern Web, API & Cloud (haccer/hacking-lab) --------------------------
install_hacking_lab() {
  local deb_arch
  deb_arch="$(dpkg --print-architecture)"
  case "$deb_arch" in
    amd64|arm64) ;;
    *) warn "Unsupported lab architecture: $deb_arch"; return 1 ;;
  esac
  log "Installing Modern Web, API & Cloud Tools (hacking-lab)..."

  go install -v github.com/projectdiscovery/subfinder/v2/cmd/subfinder@latest
  go install -v github.com/projectdiscovery/httpx/cmd/httpx@latest
  go install -v github.com/projectdiscovery/katana/cmd/katana@latest
  go install -v github.com/projectdiscovery/nuclei/v3/cmd/nuclei@latest
  go install -v github.com/hakluke/hakoriginfinder@latest
  go install -v github.com/BishopFox/cloudfox@latest

  for pkg in badsecrets schemathesis clairvoyance pacu; do
    pipx install "$pkg" || pipx upgrade "$pkg"
  done

  [[ -d "$OPT_DIR/SSRFmap" ]]  || git clone --depth 1 https://github.com/swisskyrepo/SSRFmap.git "$OPT_DIR/SSRFmap"
  [[ -d "$OPT_DIR/phpggc" ]]   || git clone --depth 1 https://github.com/ambionics/phpggc.git "$OPT_DIR/phpggc"
  [[ -d "$OPT_DIR/H2SpaceX" ]] || git clone --depth 1 https://github.com/nxenon/h2spacex.git "$OPT_DIR/H2SpaceX"
  [[ -d "$OPT_DIR/gato-x" ]]   || git clone --depth 1 https://github.com/AdnaneKhan/Gato-X.git "$OPT_DIR/gato-x"

  if [[ ! -f "$OPT_DIR/ysoserial.jar" ]]; then
    curl -fsSL https://github.com/frohoff/ysoserial/releases/latest/download/ysoserial-all.jar \
      -o "$OPT_DIR/ysoserial.jar"
  fi

  if ! command -v azurehound &>/dev/null; then
    AZ_VER="$(gh_latest_tag SpecterOps/AzureHound)"
    curl -fsSL "https://github.com/SpecterOps/AzureHound/releases/download/${AZ_VER}/AzureHound_${AZ_VER}_linux_${deb_arch}.zip" \
      -o /tmp/azhound.zip && unzip -qo /tmp/azhound.zip -d "$LOCAL_BIN" && rm -f /tmp/azhound.zip
  fi
}

# --- 5. Wireless / OSWP -------------------------------------------------------
install_oswp() {
  log "Installing Wireless / OSWP Tools..."
  apt_update_once
  local pkg
  local -a available=() unavailable=()
  for pkg in aircrack-ng hcxdumptool hcxtools macchanger reaver iw; do
    if LC_ALL=C apt-cache policy "$pkg" | grep -E 'Candidate: [0-9]' >/dev/null; then
      available+=("$pkg")
    else
      unavailable+=("$pkg")
    fi
  done
  if (( ${#unavailable[@]} )); then
    warn "Wireless packages unavailable from the configured Ubuntu repositories (not installed): ${unavailable[*]}"
  fi
  if (( ${#available[@]} )); then
    sudo apt-get install -y "${available[@]}"
  fi

  local wireless_dir
  wireless_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/wireless" && pwd)"
  if ! bash "$wireless_dir/install-kismet.sh"; then
    warn "Kismet setup failed. Retry wireless/install-kismet.sh after checking the error."
  fi
  # The source builds are explicit so their untested legacy dependencies do not
  # stop first boot or unexpectedly install a legacy SSL library on the host.
  for pkg in asleap hostapd-wpe; do
    if ! dpkg-query -W -f='${Status}' "$pkg" 2>/dev/null | grep -Fxq 'install ok installed'; then
      warn "$pkg is a separate native build: bash $wireless_dir/build-$pkg.sh --install"
    fi
  done
}

# --- 6. Reversing, Binary Exploitation & Mobile -------------------------------
install_reversing() {
  log "Installing Reversing, Binary Exploitation & Mobile Tools..."
  pipx install pwntools || true
  pipx install frida-tools || true
  pipx install objection || true

  if [[ ! -d "$OPT_DIR/pwndbg" ]]; then
    git clone --depth 1 https://github.com/pwndbg/pwndbg.git "$OPT_DIR/pwndbg"
    (cd "$OPT_DIR/pwndbg" && ./setup.sh)
  fi

  if ! command -v jadx &>/dev/null; then
    JADX_VER="$(gh_latest_tag skylot/jadx | sed 's/^v//')"
    curl -fsSL "https://github.com/skylot/jadx/releases/download/v${JADX_VER}/jadx-${JADX_VER}.zip" \
      -o /tmp/jadx.zip && mkdir -p "$OPT_DIR/jadx" && unzip -qo /tmp/jadx.zip -d "$OPT_DIR/jadx"
    ln -sf "$OPT_DIR/jadx/bin/jadx" "$LOCAL_BIN/jadx"
    ln -sf "$OPT_DIR/jadx/bin/jadx-gui" "$LOCAL_BIN/jadx-gui"
    rm -f /tmp/jadx.zip
  fi

  warn "Ghidra: download the latest ZIP from https://github.com/NationalSecurityAgency/ghidra/releases into $OPT_DIR/ghidra."
  warn "MobSF: run via Docker -> docker run -it --rm -p 8000:8000 opensecurity/mobile-security-framework-mobsf:latest"
}

# --- Argument Parsing and checkpointed stages --------------------------------
[[ $# -eq 0 ]] && usage

all=false
resume=false
reset_bookmarks=false
plan_only=false
resume_from=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --all) all=true ;;
    --resume) resume=true ;;
    --resume-from)
      if [[ $# -lt 2 || "$2" == --* || -z "$2" ]]; then warn "--resume-from needs a stage name"; exit 2; fi
      resume_from="$2"; shift ;;
    --plan) plan_only=true ;;
    --base) DO_BASE=true ;;
    --desktop-apps) DO_DESKTOP_APPS=true ;;
    --dotfiles) warn "Dotfiles dependencies are now installed by install-ubuntu-workstation.sh --all." ;;
    --browser) DO_BROWSER=true ;;
    --reset-browser-bookmarks) reset_bookmarks=true ;;
    --oscp) DO_OSCP=true ;;
    --hacking-lab) DO_HACKING_LAB=true ;;
    --oswp) DO_OSWP=true ;;
    --reversing) DO_REVERSING=true ;;
    -h|--help) usage ;;
    *) warn "Unknown option: $1"; exit 2 ;;
  esac
  shift
done

if $reset_bookmarks; then
  if $all || $resume || [[ -n "$resume_from" ]] || $DO_BASE || $DO_DESKTOP_APPS || $DO_BROWSER || $DO_OSCP || $DO_HACKING_LAB || $DO_OSWP || $DO_REVERSING; then
    warn "Run --reset-browser-bookmarks separately."; exit 2
  fi
  if $plan_only; then printf '%s\n' "Clear policy-managed bookmarks only; Firefox must restart once."; exit 0; fi
  policy=/etc/firefox/policies/policies.json
  if [[ ! -r "$policy" ]]; then warn "No readable Firefox policy to reset."; exit 1; fi
  # Mozilla removes prior policy bookmarks and their policy-created folders.
  # Personal bookmarks placed inside those folders can also be affected.
  warn "Move any personal bookmarks out of the old policy-created folders (or export a backup) before continuing."
  if [[ ! -t 0 ]]; then warn "The bookmark reset requires interactive confirmation."; exit 1; fi
  read -r -p "Type RESET to clear the old generated bookmarks: " answer
  if [[ "$answer" != RESET ]]; then printf '%s\n' "Bookmark reset cancelled."; exit 0; fi
  # Never write directly to the Firefox profile database.
  updated="$(jq -e 'if (.policies | type) == "object" then .policies.Bookmarks = [] else error("Invalid Firefox policy") end' "$policy")"
  printf '%s\n' "$updated" | sudo tee "$policy" >/dev/null
  printf '%s\n' "Fully quit and reopen Firefox once to apply the reset, then run --browser and restart Firefox again."
  exit 0
fi

stages=(base desktop-apps browser oscp-core oscp-ruby oscp-extras oscp-bloodhound oscp-wordlists oscp-transfer hacking-lab oswp reversing)
functions=(install_base install_desktop_apps install_browser_config install_oscp_osep install_oscp_ruby install_oscp_extras install_oscp_bloodhound install_oscp_wordlists install_oscp_transfer install_hacking_lab install_oswp install_reversing)

checkpoint=false
if $all || $resume || [[ -n "$resume_from" ]]; then
  if { $all && { $resume || [[ -n "$resume_from" ]]; }; } || { $resume && [[ -n "$resume_from" ]]; } ||
     $DO_BASE || $DO_DESKTOP_APPS || $DO_BROWSER || $DO_OSCP || $DO_HACKING_LAB || $DO_OSWP || $DO_REVERSING; then
    warn "Use --all, --resume, or --resume-from alone (optionally with --plan)."
    exit 2
  fi
  checkpoint=true
  if $resume; then
    if [[ ! -s "$STATE_FILE" ]]; then warn "No checkpoint found. Use --resume-from STAGE for older interrupted installs."; exit 1; fi
    read -r resume_from < "$STATE_FILE"
  fi
  if $all; then resume_from=base; fi
fi

selected=()
if $checkpoint; then
  found=false
  for idx in "${!stages[@]}"; do
    if [[ "${stages[idx]}" == "$resume_from" ]]; then found=true; fi
    if $found; then selected+=("$idx"); fi
  done
  if ! $found; then warn "Unknown resume stage: $resume_from"; exit 2; fi
else
  for idx in "${!stages[@]}"; do
    case "${stages[idx]}" in
      base) if $DO_BASE; then selected+=("$idx"); fi ;;
      desktop-apps) if $DO_DESKTOP_APPS; then selected+=("$idx"); fi ;;
      browser) if $DO_BROWSER; then selected+=("$idx"); fi ;;
      oscp-*) if $DO_OSCP; then selected+=("$idx"); fi ;;
      hacking-lab) if $DO_HACKING_LAB; then selected+=("$idx"); fi ;;
      oswp) if $DO_OSWP; then selected+=("$idx"); fi ;;
      reversing) if $DO_REVERSING; then selected+=("$idx"); fi ;;
    esac
  done
fi
if (( ${#selected[@]} == 0 )); then exit 0; fi
printf 'Selected stages:\n'
for idx in "${selected[@]}"; do printf '  %s\n' "${stages[idx]}"; done
if $plan_only; then exit 0; fi

ensure_dirs
# A stage is recorded before it runs. A failed or interrupted stage is retried,
# while every earlier stage is skipped. Individual profiles do not replace an
# existing full-install checkpoint.
write_checkpoint() {
  local stage="$1" temp
  mkdir -p "$(dirname -- "$STATE_FILE")"
  temp="$(mktemp "$(dirname -- "$STATE_FILE")/.lab-next.XXXXXXXX")"
  printf '%s\n' "$stage" > "$temp"
  mv -f -- "$temp" "$STATE_FILE"
}
current_stage=""
set -E
trap 'rc=$?; printf "\nStage %s failed at line %s (exit %s).\n" "$current_stage" "$LINENO" "$rc" >&2; if $checkpoint; then printf "Resume with: bash %s --resume\n" "$0" >&2; fi; exit "$rc"' ERR
for idx in "${selected[@]}"; do
  current_stage="${stages[idx]}"
  if $checkpoint; then write_checkpoint "$current_stage"; fi
  log "Stage: $current_stage"
  "${functions[idx]}"
  log "Completed: $current_stage"
done
trap - ERR
if $checkpoint; then rm -f -- "$STATE_FILE"; fi
log "Done! Log out/in for Docker group membership, restart Firefox, and verify PATH includes:"
echo '  export PATH="$HOME/.local/bin:$HOME/go/bin:$HOME/.cargo/bin:$PATH"'
