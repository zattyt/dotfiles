#!/usr/bin/env bash
# Downloadable Ares first-boot entry point. Keep the checkout after installation.
set -euo pipefail

main() {
  local repository='https://github.com/zattyt/dotfiles.git'
  local ref=main destination="$HOME/dotfiles" preview=false
  local desktop=${XDG_CURRENT_DESKTOP:-}
  local -a setup_args=() missing=()

  while (( $# )); do
    case "$1" in
      --ref|--dir)
        if (( $# < 2 )) || [[ -z "$2" || "$2" == --* ]]; then
          printf 'Missing value for %s\n' "$1" >&2
          return 2
        fi
        if [[ "$1" == --ref ]]; then ref="$2"; else destination="$2"; fi
        shift 2 ;;
      --with-preview) preview=true; shift ;;
      -h|--help)
        printf '%s\n' 'Usage: bootstrap.sh [--ref BRANCH] [--dir PATH] [--with-preview]'
        printf '%s\n' 'Defaults: main, ~/dotfiles. Existing checkouts are never switched or updated.'
        return 0 ;;
      *) printf 'Unknown option: %s\n' "$1" >&2; return 2 ;;
    esac
  done

  if (( EUID == 0 )); then
    printf 'Run bootstrap as your regular desktop user, without sudo.\n' >&2
    return 1
  fi
  if [[ -z "${DBUS_SESSION_BUS_ADDRESS:-}" || "${desktop,,}" != *gnome* ]]; then
    printf 'Run bootstrap from a terminal in your GNOME desktop session.\n' >&2
    return 1
  fi

  # When piped from curl, reserve the terminal for sudo, GitHub login and installers.
  if ! { true </dev/tty; } 2>/dev/null; then
    printf 'An interactive terminal is required for first-boot setup.\n' >&2
    return 1
  fi
  exec </dev/tty

  destination="$(realpath -m -- "$destination")"
  command -v git >/dev/null || missing+=(git)
  if [[ ! -f "$destination/personal-design/obsidian/snippets/Note-Layout.css" ]]; then
    command -v gh >/dev/null || missing+=(gh)
  fi
  if (( ${#missing[@]} )); then
    printf 'Installing bootstrap prerequisites: %s\n' "${missing[*]}"
    sudo apt-get update
    sudo apt-get install -y "${missing[@]}"
  fi
  if ! git check-ref-format --branch "$ref" >/dev/null 2>&1 || [[ "$ref" == -* || "$ref" == @\{* ]]; then
    printf 'Invalid branch name: %s\n' "$ref" >&2
    return 2
  fi

  if [[ -e "$destination" || -L "$destination" ]]; then
    local root origin current_branch
    root="$(git -C "$destination" rev-parse --show-toplevel 2>/dev/null)" || root=''
    if [[ "$root" != "$destination" ]]; then
      printf 'Destination is not a standalone Git checkout: %s\n' "$destination" >&2
      return 1
    fi
    origin="$(git -C "$destination" remote get-url origin 2>/dev/null)" || origin=''
    case "$origin" in
      https://github.com/zattyt/dotfiles|https://github.com/zattyt/dotfiles.git|git@github.com:zattyt/dotfiles.git|ssh://git@github.com/zattyt/dotfiles.git) ;;
      *) printf 'Existing checkout has an unexpected origin: %s\n' "$origin" >&2; return 1 ;;
    esac
    current_branch="$(git -C "$destination" branch --show-current)"
    if [[ "$current_branch" != "$ref" ]]; then
      printf 'Existing checkout is not on %s. Switch branches manually or use another --dir.\n' "$ref" >&2
      return 1
    fi
    printf 'Using existing checkout: %s (no automatic update)\n' "$destination"
  else
    printf 'Cloning dotfiles (%s) into %s...\n' "$ref" "$destination"
    mkdir -p -- "$(dirname -- "$destination")"
    git clone --branch "$ref" -- "$repository" "$destination"
  fi

  if [[ ! -r "$destination/ares-quickstart/setup.sh" ]]; then
    printf 'Ares setup not found in this checkout. Verify or update the selected branch manually.\n' >&2
    return 1
  fi

  if [[ ! -f "$destination/personal-design/obsidian/snippets/Note-Layout.css" ]]; then
    if ! gh auth status --hostname github.com >/dev/null 2>&1; then
      printf 'Sign in to GitHub with an account that can access personal-design.\n'
      gh auth login --hostname github.com --git-protocol https --web
    fi
    printf 'Initializing the private personal-design submodule...\n'
    # Scope the HTTPS credential helper to this Git invocation only.
    if ! GIT_TERMINAL_PROMPT=0 git -C "$destination" \
      -c credential.helper= -c 'credential.helper=!gh auth git-credential' \
      submodule update --init -- personal-design; then
      printf 'Could not initialize personal-design. Verify GitHub access and the configured submodule URL.\n' >&2
      return 1
    fi
  fi

  if [[ ! -f "$destination/personal-design/obsidian/snippets/Note-Layout.css" ]]; then
    printf 'Personal-design assets are missing after submodule initialization.\n' >&2
    return 1
  fi

  if $preview; then setup_args+=(--with-preview); fi
  cd -- "$destination"
  exec bash "$destination/ares-quickstart/setup.sh" "${setup_args[@]}"
}

# Define the whole program before any installation work begins, including when piped.
main "$@"
