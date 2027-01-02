# Ares Quickstart

These are **first-boot scripts for a fresh Ubuntu Desktop installation**. They set up a personal development workstation and a GNOME desktop. Run them manually after signing in to Ubuntu for the first time.

Target Ubuntu Desktop 26.04 LTS with GNOME Shell 50 on ARM64 or x86-64. Use the normal desktop account with sudo access and an internet connection. Close Obsidian before starting. If this is a VM, take a clean snapshot first.

## First boot

Keep the dotfiles checkout in a permanent location. The installer links configuration files into it. The private personal-design submodule supplies the wallpaper and Obsidian snippets, so Git needs access to both repositories.

If you already have the checkout, skip the clone and run the remaining steps from its root.

```bash
sudo apt-get update
sudo apt-get install -y git
git clone https://github.com/zattyt/dotfiles.git ~/dotfiles
cd ~/dotfiles
git submodule update --init -- personal-design
```

Run these commands in a terminal inside the GNOME session. Run each script as yourself and let it request sudo when needed. Stop if a step reports a failure.

```bash
export DOTFILES_DIR="$PWD"
export PERSONAL_DESIGN_DIR="$PWD/personal-design"
bash ares-quickstart/install-ubuntu-workstation.sh --all
bash ares-quickstart/style-ubuntu.sh --preview
bash ares-quickstart/style-ubuntu.sh
```

The preview covers only the styling script. The workstation step has already installed packages at that point. Use the styling script for the Ubuntu configuration step even if the workstation script mentions the root setup script.

**Reboot the guest after first boot.** Open Ghostty and launch Neovim online once to initialize its plugins. Check that Obsidian opens `~/Documents/localVault`.

## What changes

| Script | Scope |
| --- | --- |
| [install-ubuntu-workstation.sh](install-ubuntu-workstation.sh) | `--base` installs compilers, runtimes and Docker. `--dotfiles` installs command-line dependencies and fonts. `--all` runs both in order. |
| [style-ubuntu.sh](style-ubuntu.sh) | Installs desktop dependencies, links personal configs, sets Ghostty as the terminal and Zsh as the login shell, installs pinned shell plugins, and configures the local Obsidian vault. Applies dark mode, Fastfetch artwork, wallpaper, a GNOME launcher and window tiling. |

The base step adds your account to the Docker group, which grants root-level access. The scripts download third-party releases and run upstream installers. Review them before running, especially on an existing machine. Replaced user configuration files may be moved under `~/.local/state/last-train/backups/`.

## Ares machine defaults

- **Hostname** — Both `--base` and `--all` set the Ubuntu hostname to `ares` and update the local hostname entry in `/etc/hosts`. Append `--keep-hostname` to retain the current name, for example if both VMs share a network.
- **Guest integration** — The base script detects VMware, VirtualBox, KVM, QEMU and Apple virtualization. It requests available guest packages for the detected platform. Parallels uses its host-provided Tools installer. Clipboard sharing, display resizing, GPU acceleration and scaling depend on the VM backend and host settings. Ares leaves display scaling and host sharing permissions alone.
- **Performance** — Ares disables desktop animations and enables Docker socket activation. On a fresh install, Docker and its containerd dependency wait for a client after reboot. The installer leaves an existing containerd service's boot policy alone. Running workloads are never stopped by the configuration step. The first Docker request can start the daemon, which may stay running afterward.
- **Dock** — Ghostty, Firefox, Obsidian, Files and Settings are pinned in that order when their desktop entries exist. The dock uses Papirus Dark and auto-hides on the left.
- **Scrolling** — Mouse and touchpad both default to natural scrolling. Pass `--mouse-scroll traditional --touchpad-scroll natural` to the styling script for a conventional wheel and Mac-like trackpad. Either flag accepts `keep` to leave that device unchanged.
- **Wallpapers** — Open Settings → Appearance for Last Train, Ferry Lights and Winter Bell, including both ultrawide variants. Pass `--refresh` to the styling script to refresh all five cached images. Reopen Settings if the list was already open.

## Desktop presets

Last Train is the default. Use `carbonfox` or `kanagawa` for the other presets. After the full setup, switch styles from the repository root without repeating shell or vault setup.

```bash
bash ares-quickstart/style-ubuntu.sh --desktop-only --identity last-train
bash ares-quickstart/style-ubuntu.sh --shortcuts
```

Sign out and back in to reload the extension. Use Super + / for the launcher and Super + T to toggle tiling.

## Recovery

Disable the custom GNOME extension from a terminal if it interferes with the desktop.

```bash
gnome-extensions disable last-train@zattyt.local
```

Run `bash ares-quickstart/style-ubuntu.sh --undo` to restore saved GNOME preferences. This leaves the hostname, Docker policy, installed software, login shell, dotfile links, generated files and vault data in place. To return the entire VM to its first-boot state, restore your snapshot.
