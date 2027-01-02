#!/usr/bin/env bash
set -euo pipefail

LOCAL_BIN="$HOME/.local/bin"
log()  { printf "[+] %s\n" "$1"; }
warn() { printf "[!] %s\n" "$1"; }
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

# Upstream release filenames can change capitalization or punctuation.
gh_latest_asset() {
  curl -fsSL "https://api.github.com/repos/$1/releases/latest" |
    jq -er --arg pattern "$2" --arg repo "$1" '
      [.assets[] | select(.name | test($pattern; "i")) | .browser_download_url] |
      if length == 1 then .[0]
      else error("Expected one matching asset for " + $repo + ": " + $pattern)
      end'
}

# The caller runs in the guest. Never install host virtualization software.
guest_integration() {
  local vm pkg
  local -a wanted=() available=()
  vm=$(systemd-detect-virt --vm 2>/dev/null || true)
  case "$vm" in
    vmware) wanted=(open-vm-tools-desktop) ;;
    oracle) wanted=(virtualbox-guest-utils virtualbox-guest-x11) ;;
    kvm|qemu|apple) wanted=(spice-vdagent qemu-guest-agent) ;;
    parallels) warn "Parallels detected. Use the host's Install Parallels Tools action."; return 0 ;;
    none|"") log "No supported VM detected. Skipping guest packages."; return 0 ;;
    *) warn "No guest package profile for $vm. Leaving integration unchanged."; return 0 ;;
  esac
  for pkg in "${wanted[@]}"; do
    if LC_ALL=C apt-cache policy "$pkg" | grep -E 'Candidate: [0-9]' >/dev/null; then
      available+=("$pkg")
    else
      warn "$pkg is unavailable on this guest. Skipping it."
    fi
  done
  if (( ${#available[@]} )); then
    log "Installing $vm guest integration: ${available[*]}"
    sudo apt-get install -y "${available[@]}"
  fi
  case "$vm" in
    kvm|qemu|apple)
      if [[ -e /dev/virtio-ports/org.qemu.guest_agent.0 ]]; then
        sudo systemctl start qemu-guest-agent.service || warn "Check the QEMU guest agent after reboot."
      else
        warn "No QEMU agent channel detected. Guest management depends on host support."
      fi
      if [[ ! -e /dev/virtio-ports/com.redhat.spice.0 ]]; then
        warn "No SPICE channel detected. Clipboard and display resizing depend on the VM display backend."
      fi ;;
  esac
}

ares_hostname() {
  local old
  old=$(hostnamectl --static) || old=$(hostname)
  if [[ "$old" != ares ]]; then
    log "Setting Ubuntu hostname to ares"
    # Preserve unrelated aliases and comments on Ubuntu's local hostname line.
    sudo /usr/bin/python3 - "$old" <<'PY'
import pathlib,sys,re
p=pathlib.Path('/etc/hosts')
old=sys.argv[1]
text=p.read_text()
lines=text.splitlines(keepends=True)
for i,line in enumerate(lines):
    fields,sep,comment=line.partition('#')
    if not re.match(r'^\s*127\.0\.1\.1\s+',fields): continue
    names=fields.split()[1:]
    if 'ares' not in names:
        if old and old in names:
            fields=re.sub(r'(?<!\S)'+re.escape(old)+r'(?!\S)','ares',fields,count=1)
        else:
            fields=fields.replace('127.0.1.1','127.0.1.1\tares',1)
        lines[i]=fields+sep+comment
    break
else:
    lines.append(('' if text.endswith('\n') else '\n')+'127.0.1.1\tares\n')
if text!=''.join(lines): p.write_text(''.join(lines))
PY
    sudo hostnamectl set-hostname ares
  fi
}

# --- 1. Base System, Runtimes & Compilers -------------------------------------
install_base() {
  local -a multilib=()
  local existing_containerd=false
  if systemctl cat containerd.service >/dev/null 2>&1; then existing_containerd=true; fi
  if [[ "$(dpkg --print-architecture)" == amd64 ]]; then
    multilib=(gcc-multilib)
  fi
  log "Installing Base System, Runtimes & Compilers..."
  apt_update_once
  sudo apt-get install -y \
    git curl wget zsh tmux jq ca-certificates gnupg lsb-release \
    openssh-client rlwrap \
    wl-clipboard xdg-utils unzip 7zip \
    python3 python3-pip python3-venv pipx golang ruby-full nodejs npm default-jdk \
    docker.io docker-compose-v2 \
    build-essential "${multilib[@]}" mingw-w64 nasm gdb cmake libgtest-dev shellcheck

  pipx ensurepath || true
  # Socket activation takes effect at the next boot. Do not stop running workloads.
  sudo systemctl enable --now docker.socket
  sudo systemctl disable docker.service
  if ! $existing_containerd; then sudo systemctl disable containerd.service; fi
  guest_integration
  if ! $keep_hostname; then ares_hostname; fi
  sudo usermod -aG docker "$(id -un)"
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
    local lazygit_url
    log "Installing LazyGit ($release_arch)..."
    lazygit_url="$(gh_latest_asset jesseduffield/lazygit "^lazygit_[^/]+_linux_${release_arch}[.]tar[.]gz$")"
    curl -fsSL "$lazygit_url" | tar -xz -C "$LOCAL_BIN" lazygit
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
  bash "$(dirname -- "${BASH_SOURCE[0]}")/install-tree-sitter.sh"
  bash "$(dirname -- "${BASH_SOURCE[0]}")/install-1password.sh"

  local font_dir="$HOME/.local/share/fonts/GoMono"
  if [[ ! -d "$font_dir" ]] || [[ -z "$(find "$font_dir" -type f -iname '*.ttf' -print -quit)" ]]; then
    local font_url
    log "Installing Go Mono Nerd Font..."
    font_url="$(gh_latest_asset ryanoasis/nerd-fonts '^go-?mono[.]zip$')"
    curl -fsSL "$font_url" -o /tmp/GoMono.zip
    mkdir -p "$font_dir"
    unzip -qo /tmp/GoMono.zip -d "$font_dir"
    rm -f /tmp/GoMono.zip
  fi

  # Refresh just this font directory, including on retries after extraction.
  if ! fc-cache -f "$font_dir" >/dev/null; then
    warn "Fontconfig could not refresh the Go Mono cache. Check ownership and write access to ${XDG_CACHE_HOME:-$HOME/.cache}/fontconfig, then retry."
    return 1
  fi

  warn "Next, run style-ubuntu.sh from the Ares quickstart directory."
}

# Standalone workstation subset. Choose one or both profiles.
base=false
dotfiles=false
keep_hostname=false
for arg in "$@"; do
  case "$arg" in
    --base) base=true ;;
    --keep-hostname) keep_hostname=true ;;
    --dotfiles) dotfiles=true ;;
    --all) base=true; dotfiles=true ;;
    -h|--help) echo "Usage: $0 [--base] [--dotfiles] [--all] [--keep-hostname]"; exit 0 ;;
    *) echo "Unsupported option: $arg" >&2; exit 2 ;;
  esac
done
if ! $base && ! $dotfiles; then echo "Usage: $0 [--base] [--dotfiles] [--all] [--keep-hostname]"; exit 0; fi
mkdir -p "$LOCAL_BIN" "$HOME/.local/share/fonts" "$HOME/go/bin"
export PATH="$LOCAL_BIN:$HOME/go/bin:$HOME/.cargo/bin:/opt/nvim/bin:$PATH"
art="$(dirname -- "${BASH_SOURCE[0]}")/startup/branding.py"
if [[ -t 1 && -f $art && -x /usr/bin/python3 ]]; then /usr/bin/python3 "$art"; fi
total=1
if $base && $dotfiles; then total=2; fi
if $base; then
  printf '\n[1/%d]  Ubuntu packages and VM integration\n' "$total"
  install_base
fi
if $dotfiles; then
  printf '\n[%d/%d]  Workstation and dotfiles\n' "$total" "$total"
  install_dotfiles
fi
