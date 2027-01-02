#!/usr/bin/env bash
set -euo pipefail

LOCAL_BIN="$HOME/.local/bin"
log()  { printf "\n\033[1;34m[+]\033[0m %s\n" "$1"; }
warn() { printf "\033[1;33m[!]\033[0m %s\n" "$1"; }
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
    openssh-client rlwrap \
    wl-clipboard xdg-utils unzip p7zip-full \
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

# Standalone workstation subset. Choose one or both profiles.
base=false
dotfiles=false
for arg in "$@"; do
  case "$arg" in
    --base) base=true ;;
    --dotfiles) dotfiles=true ;;
    --all) base=true; dotfiles=true ;;
    -h|--help) echo "Usage: $0 [--base] [--dotfiles] [--all]"; exit 0 ;;
    *) echo "Unsupported option: $arg" >&2; exit 2 ;;
  esac
done
if [[ $# -eq 0 ]]; then echo "Usage: $0 [--base] [--dotfiles] [--all]"; exit 0; fi
mkdir -p "$LOCAL_BIN" "$HOME/.local/share/fonts" "$HOME/go/bin"
export PATH="$LOCAL_BIN:$HOME/go/bin:$HOME/.cargo/bin:/opt/nvim/bin:$PATH"
if $base; then install_base; fi
if $dotfiles; then install_dotfiles; fi
