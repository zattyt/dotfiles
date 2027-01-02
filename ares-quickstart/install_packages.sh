#!/usr/bin/env bash
set -euo pipefail

# ==============================================================================
# Modular Ubuntu Pentest & Workstation Bootstrap Script
# Covers: Base, Dotfiles (dependencies.json), Browser (Xen + Kali),
#         OSCP/OSEP (incl. Burp & BloodHound CE), hacking-lab, OSWP, Reversing
# ==============================================================================

OPT_DIR="/opt/tools"
TRANSFER_DIR="/opt/transfer"
WORDLIST_DIR="/usr/share/wordlists"
LOCAL_BIN="$HOME/.local/bin"
XEN_HOMEPAGE_DIR="$HOME/.local/share/xen-homepage"

DO_BASE=false
DO_DOTFILES=false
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

Options:
  --all           Install everything
  --base          Base system, runtimes, compilers, Docker
  --dotfiles      Personal workstation & CLI tools (dependencies.json profile)
  --browser       Firefox setup: Xen (hacking-lab) homepage + Kali bookmarks
  --oscp          OSCP & OSEP stack (incl. Burp Suite, BloodHound CE, wordlists, transfer binaries)
  --hacking-lab   Modern web, API & cloud tools from haccer/hacking-lab
  --oswp          Wireless auditing tools (local hardware practice)
  --reversing     Ghidra, pwndbg, pwntools, and mobile reversing tools
  -h, --help      Show this help message

Example:
  $0 --base --dotfiles --browser --oscp
EOF
  exit 0
}

ensure_dirs() {
  mkdir -p "$LOCAL_BIN" "$HOME/.local/share/fonts" "$HOME/go/bin"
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

# --- 1. Base System, Runtimes & Compilers -------------------------------------
install_base() {
  local -a multilib=()
  if [[ "$(dpkg --print-architecture)" == amd64 ]]; then
    multilib=(gcc-multilib)
  fi
  log "Installing Base System, Runtimes & Compilers..."
  apt_update_once
  sudo apt-get install -y \
    git curl wget zsh tmux jq ca-certificates gnupg lsb-release \
    openvpn openssh-client freerdp2-x11 rlwrap socat netcat-traditional \
    proxychains4 sshuttle wl-clipboard xdg-utils unzip p7zip-full \
    python3 python3-pip python3-venv pipx golang ruby-full nodejs npm default-jdk \
    docker.io docker-compose-v2 \
    build-essential "${multilib[@]}" mingw-w64 nasm gdb cmake libgtest-dev shellcheck

  pipx ensurepath || true
  sudo systemctl enable --now docker || true
  sudo usermod -aG docker "$USER" || true
}

# --- 2. Dotfiles & Workstation Profile (dependencies.json) --------------------
install_dotfiles() {
  local deb_arch release_arch
  deb_arch="$(dpkg --print-architecture)"
  case "$deb_arch" in
    amd64) release_arch=x86_64 ;;
    arm64) release_arch=arm64 ;;
    *) warn "Unsupported workstation architecture: $deb_arch"; return 1 ;;
  esac
  log "Installing Dotfiles & Workstation Tools..."
  apt_update_once

  sudo apt-get install -y stow fzf fd-find ripgrep bat zoxide btop

  ln -sf "$(command -v fdfind)" "$LOCAL_BIN/fd"
  ln -sf "$(command -v batcat)" "$LOCAL_BIN/bat"

  UBUNTU_VER="$(lsb_release -rs)"
  if [[ "${UBUNTU_VER%%.*}" -lt 25 ]]; then
    sudo apt-get install -y software-properties-common
    sudo add-apt-repository -y ppa:zhangsongcui3371/fastfetch
    sudo add-apt-repository -y ppa:mkasberg/ghostty-ubuntu
    sudo apt-get update -y
  fi
  sudo apt-get install -y fastfetch ghostty

  if ! command -v eza &>/dev/null; then
    sudo mkdir -p /etc/apt/keyrings
    wget -qO- https://raw.githubusercontent.com/eza-community/eza/main/deb.asc \
      | sudo gpg --dearmor -o /etc/apt/keyrings/gierens.gpg
    echo "deb [signed-by=/etc/apt/keyrings/gierens.gpg] http://deb.gierens.de stable main" \
      | sudo tee /etc/apt/sources.list.d/gierens.list >/dev/null
    sudo apt-get update -y && sudo apt-get install -y eza
  fi

  if ! command -v nvim &>/dev/null; then
    curl -fsSL "https://github.com/neovim/neovim/releases/latest/download/nvim-linux-${release_arch}.tar.gz" \
      -o /tmp/nvim.tar.gz
    sudo rm -rf /opt/nvim && sudo mkdir -p /opt/nvim
    sudo tar -C /opt/nvim --strip-components=1 -xzf /tmp/nvim.tar.gz
    ln -sf /opt/nvim/bin/nvim "$LOCAL_BIN/nvim"
    rm -f /tmp/nvim.tar.gz
  fi

  command -v starship &>/dev/null || curl -sS https://starship.rs/install.sh | sh -s -- -y
  command -v uv &>/dev/null       || curl -LsSf https://astral.sh/uv/install.sh | sh
  go install github.com/joshmedeski/sesh/v2@latest

  if ! command -v yq &>/dev/null; then
    curl -fsSL "https://github.com/mikefarah/yq/releases/latest/download/yq_linux_${deb_arch}" \
      -o "$LOCAL_BIN/yq" && chmod +x "$LOCAL_BIN/yq"
  fi

  if ! command -v lazygit &>/dev/null; then
    LG_VER="$(gh_latest_tag jesseduffield/lazygit | sed 's/^v//')"
    curl -fsSL "https://github.com/jesseduffield/lazygit/releases/download/v${LG_VER}/lazygit_${LG_VER}_Linux_${release_arch}.tar.gz" \
      | tar -xz -C "$LOCAL_BIN" lazygit
  fi

  if ! command -v delta &>/dev/null; then
    DELTA_VER="$(gh_latest_tag dandavison/delta)"
    curl -fsSL "https://github.com/dandavison/delta/releases/download/${DELTA_VER}/git-delta_${DELTA_VER}_${deb_arch}.deb" \
      -o /tmp/git-delta.deb && sudo dpkg -i /tmp/git-delta.deb && rm -f /tmp/git-delta.deb
  fi

  if ! command -v k9s &>/dev/null; then
    curl -fsSL "https://github.com/derailed/k9s/releases/latest/download/k9s_Linux_${deb_arch}.tar.gz" \
      | tar -xz -C "$LOCAL_BIN" k9s
  fi

  if ! command -v cargo &>/dev/null; then
    curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh -s -- -y
    # shellcheck source=/dev/null
    source "$HOME/.cargo/env"
  fi
  if ! command -v cargo-binstall &>/dev/null; then
    curl -L --proto '=https' --tlsv1.2 -sSf \
      https://raw.githubusercontent.com/cargo-bins/cargo-binstall/main/install-from-binstall-release.sh | bash
  fi
  cargo binstall -y yazi-fm yazi-cli difftastic du-dust navi tealdeer ripgrep_all watchexec-cli

  if [[ ! -d "$HOME/.local/share/fonts/GoMono" ]]; then
    mkdir -p "$HOME/.local/share/fonts/GoMono"
    curl -fsSL https://github.com/ryanoasis/nerd-fonts/releases/latest/download/GoMono.zip \
      -o /tmp/GoMono.zip
    unzip -qo /tmp/GoMono.zip -d "$HOME/.local/share/fonts/GoMono"
    rm -f /tmp/GoMono.zip
    fc-cache -fv >/dev/null
  fi

  warn "Run your dotfiles setup.sh to stow configs and install pinned Zsh plugins."
}

# --- 3. Firefox: Xen Homepage + Kali Bookmarks --------------------------------
install_browser_config() {
  log "Configuring Firefox with Xen (hacking-lab) homepage and Kali bookmarks..."

  # 1) Sparse-clone Xen's theme directory into $HOME so Snap Firefox can read file://
  rm -rf "$XEN_HOMEPAGE_DIR"
  git clone --depth 1 --filter=blob:none --sparse \
    https://github.com/haccer/hacking-lab.git "$XEN_HOMEPAGE_DIR"
  (cd "$XEN_HOMEPAGE_DIR" && git sparse-checkout set theme)

  HOMEPAGE_FILE="$(find "$XEN_HOMEPAGE_DIR/theme" -maxdepth 3 -type f -name '*.html' | head -n 1 || true)"
  if [[ -z "$HOMEPAGE_FILE" ]]; then
    warn "Could not locate HTML file in haccer/hacking-lab/theme; falling back to about:blank."
    HOMEPAGE_URL="about:blank"
  else
    HOMEPAGE_URL="file://${HOMEPAGE_FILE}"
    log "Found Xen homepage: $HOMEPAGE_URL"
  fi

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

# --- 4. OSCP & OSEP Stack (incl. Burp Suite & BloodHound CE) ------------------
install_oscp_osep() {
  log "Installing OSCP & OSEP Pentesting Stack..."
  apt_update_once

  sudo apt-get install -y \
    nmap masscan wireshark tshark tcpdump smbclient ldap-utils snmp \
    dnsutils nikto sqlmap hydra john hashcat gobuster

  # Metasploit Framework
  if ! command -v msfconsole &>/dev/null; then
    curl -fsSL https://raw.githubusercontent.com/rapid7/metasploit-omnibus/master/config/templates/metasploit-framework-wrappers/msfupdate.erb \
      -o /tmp/msfinstall && chmod 755 /tmp/msfinstall && sudo /tmp/msfinstall && rm -f /tmp/msfinstall
  fi

  # Burp Suite Community (unattended install)
  if [[ ! -d "/usr/local/BurpSuiteCommunity" ]]; then
    log "Downloading and installing Burp Suite Community..."
    curl -fsSL "https://portswigger-cdn.net/burp/releases/download?product=community&type=Linux" \
      -o /tmp/burpsuite_community.sh
    chmod +x /tmp/burpsuite_community.sh
    sudo /tmp/burpsuite_community.sh -q
    rm -f /tmp/burpsuite_community.sh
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
    curl -fsSL "https://github.com/nicocha30/ligolo-ng/releases/download/v${LIG_VER}/ligolo-ng_proxy_${LIG_VER}_linux_amd64.tar.gz" \
      | tar -xz -C "$OPT_DIR/ligolo-ng"
    curl -fsSL "https://github.com/nicocha30/ligolo-ng/releases/download/v${LIG_VER}/ligolo-ng_agent_${LIG_VER}_linux_amd64.tar.gz" \
      | tar -xz -C "$TRANSFER_DIR"
    curl -fsSL "https://github.com/nicocha30/ligolo-ng/releases/download/v${LIG_VER}/ligolo-ng_agent_${LIG_VER}_windows_amd64.zip" \
      -o /tmp/ligolo-win.zip && unzip -qo /tmp/ligolo-win.zip -d "$TRANSFER_DIR" && rm -f /tmp/ligolo-win.zip
    ln -sf "$OPT_DIR/ligolo-ng/proxy" "$LOCAL_BIN/ligolo-proxy"
  fi

  if ! command -v chisel &>/dev/null; then
    CHISEL_VER="$(gh_latest_tag jpillora/chisel | sed 's/^v//')"
    curl -fsSL "https://github.com/jpillora/chisel/releases/download/v${CHISEL_VER}/chisel_${CHISEL_VER}_linux_amd64.gz" \
      | gunzip > "$LOCAL_BIN/chisel" && chmod +x "$LOCAL_BIN/chisel"
    cp "$LOCAL_BIN/chisel" "$TRANSFER_DIR/chisel_linux_amd64"
    curl -fsSL "https://github.com/jpillora/chisel/releases/download/v${CHISEL_VER}/chisel_${CHISEL_VER}_windows_amd64.gz" \
      | gunzip > "$TRANSFER_DIR/chisel_windows_amd64.exe"
  fi

  # Active Directory & Red Team (pipx)
  for pkg in impacket netexec certipy-ad bloodhound coercer manspider enum4linux-ng; do
    pipx install "$pkg" || pipx upgrade "$pkg"
  done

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
  sudo systemctl enable --now docker || true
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

  # Wordlists (SecLists + rockyou)
  if [[ ! -d "$WORDLIST_DIR/SecLists" ]]; then
    sudo git clone --depth 1 https://github.com/danielmiessler/SecLists.git "$WORDLIST_DIR/SecLists"
  fi
  if [[ ! -f "$WORDLIST_DIR/rockyou.txt" ]]; then
    sudo curl -fsSL https://github.com/brannondorsey/naive-hashcat/releases/download/data/rockyou.txt \
      -o "$WORDLIST_DIR/rockyou.txt"
  fi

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

# --- 5. Modern Web, API & Cloud (haccer/hacking-lab) --------------------------
install_hacking_lab() {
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
    curl -fsSL "https://github.com/SpecterOps/AzureHound/releases/download/${AZ_VER}/azurehound-linux-amd64.zip" \
      -o /tmp/azhound.zip && unzip -qo /tmp/azhound.zip -d "$LOCAL_BIN" && rm -f /tmp/azhound.zip
  fi
}

# --- 6. Wireless / OSWP -------------------------------------------------------
install_oswp() {
  log "Installing Wireless / OSWP Tools..."
  apt_update_once
  sudo apt-get install -y \
    aircrack-ng kismet hostapd-wpe hcxdumptool hcxtools \
    macchanger reaver asleap iw wireless-tools
}

# --- 7. Reversing, Binary Exploitation & Mobile -------------------------------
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
    --all)         DO_BASE=true; DO_DOTFILES=true; DO_BROWSER=true; DO_OSCP=true; DO_HACKING_LAB=true; DO_OSWP=true; DO_REVERSING=true ;;
    --base)        DO_BASE=true ;;
    --dotfiles)    DO_DOTFILES=true ;;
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

ensure_dirs
$DO_BASE        && install_base
$DO_DOTFILES    && install_dotfiles
$DO_BROWSER     && install_browser_config
$DO_OSCP        && install_oscp_osep
$DO_HACKING_LAB && install_hacking_lab
$DO_OSWP        && install_oswp
$DO_REVERSING   && install_reversing

log "Done! Log out/in for Docker group membership, restart Firefox, and verify PATH includes:"
echo '  export PATH="$HOME/.local/bin:$HOME/go/bin:$HOME/.cargo/bin:$PATH"'