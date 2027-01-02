#!/usr/bin/env bash
# Install a current Tree-sitter CLI for nvim-treesitter's main branch.
set -euo pipefail
export PATH="$HOME/.local/bin:$HOME/.cargo/bin:$PATH"
minimum=0.26.1
supported() {
  local version
  version="$("$1" --version | awk 'NR == 1 {print $2}')" || return 1
  [[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || return 1
  [[ "$(printf '%s\n' "$minimum" "$version" | sort -V | head -n1)" == "$minimum" ]]
}
if command -v tree-sitter >/dev/null && supported "$(command -v tree-sitter)"; then
  tree-sitter --version
  exit 0
fi
if ! command -v cargo-binstall >/dev/null; then
  printf '%s\n' 'Cargo binstall is required; run the workstation setup first.' >&2
  exit 1
fi
cargo binstall -y --force tree-sitter-cli
installed="${CARGO_INSTALL_ROOT:-${CARGO_HOME:-$HOME/.cargo}}/bin/tree-sitter"
if ! supported "$installed"; then
  printf '%s\n' "Tree-sitter CLI >= $minimum not found after installation." >&2
  exit 1
fi
mkdir -p "$HOME/.local/bin"
ln -sf "$installed" "$HOME/.local/bin/tree-sitter"
"$HOME/.local/bin/tree-sitter" --version
