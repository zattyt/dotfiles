#!/usr/bin/env bash
# First-boot entry point for a fresh Ubuntu GNOME desktop.
set -euo pipefail

preview=false
for arg in "$@"; do
  case "$arg" in
    --with-preview) preview=true ;;
    -h|--help)
      printf 'Usage: %s [--with-preview]\n' "$0"
      printf 'Run the workstation, lab package and desktop installers in order.\n'
      printf 'Pass --with-preview to display desktop settings before applying them.\n'
      exit 0 ;;
    *) printf 'Unknown option: %s\n' "$arg" >&2; exit 2 ;;
  esac
done

if (( EUID == 0 )); then
  printf 'Run setup as your regular desktop user, without sudo.\n' >&2
  exit 1
fi
desktop=${XDG_CURRENT_DESKTOP:-}
if [[ -z "${DBUS_SESSION_BUS_ADDRESS:-}" || "${desktop,,}" != *gnome* ]]; then
  printf 'Run setup from a terminal in your GNOME desktop session.\n' >&2
  exit 1
fi

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
export DOTFILES_DIR="$(cd -- "$script_dir/.." && pwd)"
export PERSONAL_DESIGN_DIR="$DOTFILES_DIR/personal-design"
cd -- "$DOTFILES_DIR"

for script in install-ubuntu-workstation.sh install_packages.sh style-ubuntu.sh; do
  if [[ ! -r "$script_dir/$script" ]]; then
    printf 'Missing installer: %s\n' "$script_dir/$script" >&2
    exit 1
  fi
done

if [[ ! -f "$PERSONAL_DESIGN_DIR/obsidian/snippets/Note-Layout.css" ]]; then
  printf 'Initializing the personal-design submodule...\n'
  git submodule update --init -- personal-design
fi
if [[ ! -f "$PERSONAL_DESIGN_DIR/obsidian/snippets/Note-Layout.css" ]]; then
  printf 'Personal-design assets are missing. Check the private submodule checkout.\n' >&2
  exit 1
fi

run_step() {
  local label="$1"
  shift
  printf '\n%s\n' "$label"
  local status=0
  local script="$1"
  shift
  bash "$script_dir/$script" "$@" || status=$?
  if (( status != 0 )); then
    printf 'Setup stopped: %s failed (exit %s).\n' "$script" "$status" >&2
    exit "$status"
  fi
}

run_step '[1/3] Installing workstation dependencies' install-ubuntu-workstation.sh --all
run_step '[2/3] Installing remaining lab packages' install_packages.sh --all
if $preview; then
  run_step 'Previewing desktop settings' style-ubuntu.sh --preview
fi
run_step '[3/3] Applying Ares desktop settings' style-ubuntu.sh

printf '\nAres setup complete. Save your work and reboot Ubuntu.\n'
