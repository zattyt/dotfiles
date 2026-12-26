# Personal workstation profiles

The combined baseline is zattyt/dotfiles at 1c382d8ff6bb. Keep both profiles on one branch once reviewed. Use separate checkouts per machine. No work RHEL profile is included.

## Existing machines

Run sh setup.sh mac doctor or sh setup.sh cachy doctor in the checkout you actually use. A second worktree has different absolute paths and is only suitable for sandbox tests. Doctor reports missing tools and links without failing on alternate installations. A Stow directory link that resolves to the same source counts as installed. Keep existing Stow ownership. Do not run wildcard Stow, adopt files or move live links to a temporary worktree.

The patch affects live symlinked files only once merged into the checkout they point to. The Mac watcher uses a relative link into the combined checkout. For existing Mac setups where ~/.local/bin is a real directory and watch-tests is missing, link just that file from the permanent repository root with

    ln -s "$PWD/mac/zsh/.local/bin/watch-tests" "$HOME/.local/bin/watch-tests"

Skip if already linked. If ~/.local/bin is a Stow-managed directory link, inspect it before adding any file. Leave Git includes and plugin data in place on working machines.

## Fresh personal install

1. Install Git and Python 3.10+ and check out the reviewed combined commit at its permanent path. On macOS install the command line developer tools and Homebrew. On CachyOS start with an existing Hyprland desktop.
2. Run sh setup.sh mac plan or sh setup.sh cachy plan. Use sandbox to test fresh relative links in an empty temporary home. Plan reports every conflict and changes nothing.
3. Use the doctor output to select missing tools. Suggested package lists below are starting points. Check availability on the target release. Do not mix Homebrew and pacman commands.

### Apple silicon Mac

    brew install git stow starship fastfetch neovim tmux sesh fzf fd ripgrep eza bat zoxide yazi lazygit git-delta difftastic btop dust navi tealdeer ripgrep-all jq yq uv cmake googletest watchexec shellcheck
    brew install --cask ghostty font-go-mono-nerd-font

Use the system Zsh. Check for existing Ghostty settings under Library/Application Support/com.mitchellh.ghostty and ~/.config/ghostty/config.ghostty before relying on the Mac config file. Confirm the effective font and theme in Ghostty. Ensure the editor uses the default nvim profile.

### CachyOS

    sudo pacman -S --needed git stow base-devel zsh ghostty starship fastfetch neovim tmux fzf fd ripgrep eza bat zoxide yazi lazygit git-delta difftastic btop dust navi tealdeer ripgrep-all jq go-yq uv cmake gtest watchexec shellcheck wl-clipboard xdg-utils ttf-go-nerd

Use the configured repositories on an updated system. Review any unavailable names locally. Install sesh separately if needed, previously sesh-bin. Preserve cachyos-zsh-config dependencies. No changes to login shell, Noctalia, Hyprland, Fish, system packages or desktop shortcuts are made by setup. The application profile expects /usr/bin/zsh. Check that Super+Return opens Ghostty separately. Ignore the generated themes/noctalia file locally if it appears in status.

### Both

4. Replace PROFILE with mac or cachy. Review the five plugin repositories in workstation.py. Run sh setup.sh PROFILE plugins to clone only missing Zinit repositories at their current default branches. No existing clones are updated. The bootstrap does not pin system tools or Zsh plugins.
5. Run sh setup.sh PROFILE plan and then sh setup.sh PROFILE install as a regular user. This explicit link installer handles selected files only. It does not run Stow or take over conflicting files. Use one link manager per destination. Save the plan to identify newly created links. To undo, unlink only entries from that plan after checking each target with readlink. Keep plugin caches and the checkout until verified.
6. Open a new Zsh session. Run bat cache --build and tldr --update. For a new Mac only, check git config --global --get-all include.path and add the following once if missing.

    git config --global --add include.path "$HOME/.config/git/workstation.inc"

7. Launch nvim with network access for the first plugin installation. Use a Neovim build with vim.pack, the supplied lockfile and :checkhealth. CachyOS uses NVIM_APPNAME=workstation-nvim and creates fresh data in its normal location. Its historical preview data link and rollback journals are not required. Check language servers and parsers separately. Project virtual environments, Kubernetes access, personal Git identity and AI providers are outside this setup.
8. Run sh setup.sh PROFILE doctor and verify git config --get core.pager, bat --list-themes, keys watch-tests, and tmux. From a configured CMake project run watch-tests cpp. From a uv project with pytest run watch-tests python.

## Maintenance

Run sh setup.sh mac parity after changing a shared config. It compares 16 pairs, including the linked watcher. Existing duplicated configs stay in their current locations to preserve working links. The check does not compare every keybinding or rendered color. Neovim uses linux/nvim/.config/nvim on both systems. Keep pbcopy on Mac, wl-copy on CachyOS, and platform-specific browser launchers and cache paths. Do not stage generated wallpaper colors or personal state.
