#!/usr/bin/env bash
set -euo pipefail

# ==============================================================================
# Modular Ubuntu Lab Package Setup
# Run install-ubuntu-workstation.sh --all first for shared dependencies.
# Covers: Additional base packages, Browser (Xen + Kali),
#         OSCP/OSEP (incl. Burp & BloodHound CE), hacking-lab, OSWP, Reversing
# ==============================================================================

OPT_DIR="/opt/tools"
TRANSFER_DIR="/opt/transfer"
WORDLIST_DIR="/usr/share/wordlists"
LOCAL_BIN="$HOME/.local/bin"
XEN_HOMEPAGE_DIR="$HOME/Documents/Ares/Firefox"

DO_BASE=false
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
  --all           Install all remaining lab packages and browser configuration
  --base          Additional base packages (shared dependencies are in the workstation script)
  --dotfiles      Deprecated no-op; use the workstation script instead
  --browser       Firefox setup: Xen (hacking-lab) homepage + Kali bookmarks
  --oscp          OSCP & OSEP stack (incl. Burp Suite, BloodHound CE, wordlists, transfer binaries)
  --hacking-lab   Modern web, API & cloud tools from haccer/hacking-lab
  --oswp          Wireless auditing tools (local hardware practice)
  --reversing     Ghidra, pwndbg, pwntools, and mobile reversing tools
  -h, --help      Show this help message

Example:
  $0 --base --browser --oscp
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
  curl -fsSL "https://api.github.com/repos/$1/releases/latest" | jq -r '.tag_name'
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

# --- 2. Firefox: Xen Homepage + Kali Bookmarks --------------------------------
install_browser_config() {
  log "Configuring Firefox with Xen (hacking-lab) homepage and Kali bookmarks..."

  # 1) Install the exact upstream page in a non-hidden home directory.
  # Strictly confined Firefox Snap cannot normally read ~/.local/share.
  local HOMEPAGE_FILE HOMEPAGE_URL page_tmp
  mkdir -p "$XEN_HOMEPAGE_DIR"
  HOMEPAGE_FILE="$XEN_HOMEPAGE_DIR/home.html"
  page_tmp="$(mktemp "$XEN_HOMEPAGE_DIR/.home.XXXXXXXX")"
  if ! curl -fsSL --retry 2 https://raw.githubusercontent.com/haccer/hacking-lab/main/theme/home.html -o "$page_tmp"; then
    rm -f "$page_tmp"
    warn "Could not download Xen homepage; keeping existing Firefox policy."
    return 1
  fi
  if ! HOMEPAGE_URL="$(python3 - "$page_tmp" "$HOMEPAGE_FILE" <<'PY'
from pathlib import Path
import sys
source, target = map(Path, sys.argv[1:])
html = source.read_text()
if "<html" not in html.lower():
    sys.exit("Unexpected homepage response")
source.write_text(html.replace("__HOME__", str(Path.home())))
source.replace(target)
print(target.as_uri())
PY
  )"; then
    rm -f "$page_tmp"
    return 1
  fi
  log "Installed Xen homepage: $HOMEPAGE_URL"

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
    '{
      policies: {
        Homepage: {
          URL: $url,
          Locked: false,
          StartPage: "homepage"
        },
        DisplayBookmarksToolbar: "always",
        Bookmarks: $bookmarks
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
  # The bloodhound distribution provides the bloodhound-python executable.
  for pkg in impacket certipy-ad bloodhound coercer bloodyAD; do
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

  # Ruby gems
  sudo gem install evil-winrm wpscan

  # Responder, krbrelayx, Donut, Sliver
  [[ -d "$OPT_DIR/Responder" ]] || git clone --depth 1 https://github.com/lgandx/Responder.git "$OPT_DIR/Responder"
  [[ -d "$OPT_DIR/krbrelayx" ]] || git clone --depth 1 https://github.com/dirkjanm/krbrelayx.git "$OPT_DIR/krbrelayx"
  if [[ ! -d "$OPT_DIR/donut" ]]; then
    git clone --depth 1 https://github.com/TheWover/donut.git "$OPT_DIR/donut"
    make -C "$OPT_DIR/donut" && ln -sf "$OPT_DIR/donut/donut" "$LOCAL_BIN/donut"
  fi
  if ! command -v sliver-server &>/dev/null; then
    curl -fsSL https://sliver.sh/install | sudo bash
  fi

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

  # Kali-style wordlist data; no Kali binary packages or APT sources.
  bash "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/wordlists/install.sh"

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

# --- Argument Parsing ---------------------------------------------------------
[[ $# -eq 0 ]] && usage

while [[ $# -gt 0 ]]; do
  case "$1" in
    --all)         DO_BASE=true; DO_BROWSER=true; DO_OSCP=true; DO_HACKING_LAB=true; DO_OSWP=true; DO_REVERSING=true ;;
    --base)        DO_BASE=true ;;
    --dotfiles)    warn "Dotfiles dependencies are now installed by install-ubuntu-workstation.sh --all." ;;
    --browser)     DO_BROWSER=true ;;
    --oscp)        DO_OSCP=true ;;
    --hacking-lab) DO_HACKING_LAB=true ;;
    --oswp)        DO_OSWP=true ;;
    --reversing)   DO_REVERSING=true ;;
    -h|--help)     usage ;;
    *)             echo "Unknown option: $1"; usage ;;
  esac
  shift
done

if ! $DO_BASE && ! $DO_BROWSER && ! $DO_OSCP && ! $DO_HACKING_LAB && ! $DO_OSWP && ! $DO_REVERSING; then
  exit 0
fi

ensure_dirs
$DO_BASE        && install_base
$DO_BROWSER     && install_browser_config
$DO_OSCP        && install_oscp_osep
$DO_HACKING_LAB && install_hacking_lab
$DO_OSWP        && install_oswp
$DO_REVERSING   && install_reversing

log "Done! Log out/in for Docker group membership, restart Firefox, and verify PATH includes:"
echo '  export PATH="$HOME/.local/bin:$HOME/go/bin:$HOME/.cargo/bin:$PATH"'